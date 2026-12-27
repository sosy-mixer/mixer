import Foundation
import CoreImage
import CoreGraphics

struct CubeLUT {
    let size:Int
    let bytes:Data
    init(size:Int,bytes:Data){self.size=size;self.bytes=bytes}
    init(file:URL)throws {
        let values=try file.resourceValues(forKeys:[.fileSizeKey])
        guard let length=values.fileSize,length>0,length<=48_000_000 else{throw Issue("LUT too large")}
        let raw=try String(contentsOf:file,encoding:.utf8)
        var size=0,entries=[Float]()
        for line in raw.split(whereSeparator:{$0.isNewline}) {
            let fields=line.prefix(while:{$0 != "#"}).split(whereSeparator:{$0.isWhitespace})
            guard let first=fields.first else{continue}
            if first=="TITLE" {continue}
            if first=="LUT_3D_SIZE" {
                guard size==0,fields.count==2,let n=Int(fields[1]),(2...65).contains(n) else{throw Issue("Expected a 2–65 point 3D .cube LUT")}
                size=n;entries.reserveCapacity(n*n*n*4);continue
            }
            if first=="DOMAIN_MIN" || first=="DOMAIN_MAX" {
                guard fields.count==4,fields.dropFirst().allSatisfy({Float($0)==(first=="DOMAIN_MIN" ? 0:1)}) else{throw Issue("Only normalized LUT domains are supported")}
                continue
            }
            guard size>0,fields.count==3,entries.count<size*size*size*4 else{throw Issue("Invalid LUT row")}
            for value in fields {
                guard let number=Float(value),number.isFinite,abs(number)<1000 else{throw Issue("Invalid LUT coordinate")}
                entries.append(number)
            }
            entries.append(1)
        }
        guard size>0,entries.count==size*size*size*4 else{throw Issue("LUT is incomplete")}
        self.size=size;bytes=entries.withUnsafeBytes{Data($0)}
    }
    func apply(_ image:CIImage)->CIImage {
        image.applyingFilter("CIColorCube",parameters:["inputCubeDimension":size,"inputCubeData":bytes])
    }
}

struct RGB {
    var r,g,b:Double
    init(_ r:Double,_ g:Double,_ b:Double){self.r=r;self.g=g;self.b=b}
    init(_ hex:String) {
        let n=UInt32(hex.trimmingCharacters(in:CharacterSet(charactersIn:"#")),radix:16) ?? 0
        self.init(Double((n>>16)&255)/255,Double((n>>8)&255)/255,Double(n&255)/255)
    }
    var color:CGColor {CGColor(red:r,green:g,blue:b,alpha:1)}
    var hsl:(Double,Double,Double) {
        let v=max(r,g,b),lo=min(r,g,b),d=v-lo,l=(v+lo)*0.5
        guard d>0.000001 else{return (0,0,l)}
        let s=d/(1-abs(2*l-1))
        var hue:Double
        if v==r {hue=(g-b)/d}
        else if v==g {hue=(b-r)/d+2}
        else {hue=(r-g)/d+4}
        hue/=6
        return (hue-floor(hue),s,l)
    }
    static func fromHSL(_ h:Double,_ s:Double,_ l:Double)->RGB {
        let a=s*min(l,1-l)
        func value(_ n:Double)->Double {
            let k=(n+12*(h-floor(h))).truncatingRemainder(dividingBy:12)
            return l-a*max(-1,min(k-3,9-k,1))
        }
        return RGB(value(0),value(8),value(4))
    }
}

final class GradeBook {
    private var tables=[String:CubeLUT]()
    private var keys=[String]()
    private func cached(_ key:String,make:()throws->CubeLUT)rethrows->CubeLUT {
        if let value=tables[key] {return value}
        if keys.count>=6 {tables[keys.removeFirst()]=nil}
        let value=try make()
        keys.append(key);tables[key]=value;return value
    }
    private func cube(_ input:CIImage,_ c:Clip,_ u:Double,chroma:Bool)->CIImage {
        let names=["hue","hslS","hslL","hueTarget","hueWidth","red","green","blue","master","tolerance","spill","feather"]
        let props=names.map{c.get($0,u)}
        let knots=ToneCurve.allKeys.map{c.get($0,u)}
        let key=(props+knots).map{String(Int(($0*1000).rounded()))}.joined(separator:"/")+(chroma ? "_"+c.keyColor+String(c.invert):"")
        let lut=cached(key) {
            let n=33,color=RGB(c.keyColor)
            let master=ToneCurve(c,channel:"master",phase:u)
            let red=ToneCurve(c,channel:"red",phase:u)
            let green=ToneCurve(c,channel:"green",phase:u)
            let blue=ToneCurve(c,channel:"blue",phase:u)
            var table=[Float]()
            table.reserveCapacity(n*n*n*4)
            for i in 0..<(n*n*n) {
                var rgb=RGB(Double(i%n)/32,Double(i/n%n)/32,Double(i/n/n)/32)
                var alpha=1.0
                if chroma {
                    let r=rgb.r-color.r,g=rgb.g-color.g,b=rgb.b-color.b
                    let delta=sqrt(r*r+g*g+b*b)
                    let t=((delta-props[9])/max(0.012,props[11])).clamped(0,1)
                    alpha=t*t*(3-2*t);if c.invert {alpha=1-alpha}
                    let remove=(1-alpha)*props[10]
                    rgb.r=max(0,rgb.r-color.r*remove)
                    rgb.g=max(0,rgb.g-color.g*remove)
                    rgb.b=max(0,rgb.b-color.b*remove)
                }
                let (h,s,l)=rgb.hsl
                if s>0.000001 {
                    let distance=abs(h-props[3])
                    let z=(1-min(distance,1-distance)/props[4]).clamped(0,1)
                    let w=z*z*(3-2*z)
                    rgb=RGB.fromHSL(h+w*props[0]*0.5,(s+w*props[1]).clamped(0,1),(l+w*props[2]).clamped(0,1))
                }
                table.append(Float(master.value(red.value(rgb.r))*alpha))
                table.append(Float(master.value(green.value(rgb.g))*alpha))
                table.append(Float(master.value(blue.value(rgb.b))*alpha))
                table.append(Float(alpha))
            }
            return CubeLUT(size:n,bytes:table.withUnsafeBytes{Data($0)})
        }
        return lut.apply(input)
    }
    func grade(_ input:CIImage,_ c:Clip,_ u:Double,lut:URL?)throws->CIImage {
        func v(_ k:String)->Double {c.get(k,u)}
        var img=input
        if c.mask == .chroma || (["hue","hslS","hslL"]+ToneCurve.allKeys).contains(where:{abs(v($0)-Param.initial($0))>0.0001}) {
            img=cube(img,c,u,chroma:c.mask == .chroma)
        }
        if v("exposure") != 0 {img=img.applyingFilter("CIExposureAdjust",parameters:["inputEV":v("exposure")])}
        if v("contrast") != 1 || v("saturation") != 1 {
            img=img.applyingFilter("CIColorControls",parameters:["inputContrast":v("contrast"),"inputSaturation":v("saturation")])
        }
        if v("shadows") != 0 || v("highlights") != 0 {
            img=img.applyingFilter("CIHighlightShadowAdjust",parameters:["inputShadowAmount":v("shadows"),"inputHighlightAmount":1+v("highlights")])
        }
        if v("temp") != 0 || v("tint") != 0 {
            img=img.applyingFilter("CITemperatureAndTint",parameters:["inputNeutral":CIVector(x:6500+v("temp")*3000,y:v("tint")*160),"inputTargetNeutral":CIVector(x:6500,y:0)])
        }
        if let lut,v("lutMix")>0 {
            let table=try cached(lut.path){try CubeLUT(file:lut)}
            img=img.dissolve(table.apply(img),v("lutMix"))
        }
        return img
    }
}
