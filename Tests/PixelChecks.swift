import Foundation
import CoreImage
import CoreGraphics
import AVFoundation

// Render to CPU-readable bytes, not just a lazily evaluated filter graph.
// The fixture has saturated edges, neutral grays, skin-independent greens and a different second frame.
enum PixelChecks {
    static func run(_ directory:URL)throws {
        let w=192,h=256,box=CGRect(x:0,y:0,width:192,height:256)
        let one=try makeImage(w,h){g in
            for i in 0..<12 {for j in 0..<16{
                let r=Double((i*5+j*2)%13)/12.0
                let b=Double((j*5+i*9)%11)/10.0
                let green=Double((i*j+3)%9)/8.0
                g.setFillColor(CGColor(red:r,green:green,blue:b,alpha:1))
                g.fill(CGRect(x:i*16,y:j*16,width:16,height:16))
            }}
            g.setFillColor(CGColor(red:0,green:1,blue:0,alpha:1))
            g.fillEllipse(in:CGRect(x:26,y:142,width:102,height:86))
            g.setFillColor(CGColor(gray:1,alpha:1))
            g.fill(CGRect(x:120,y:53,width:30,height:25))
        }
        let two=one.applyingFilter("CIColorInvert")
        let context=renderingContext(),fx=CanvasFX(rect:box),colors=GradeBook()
        func bytes(_ image:CIImage)->[UInt8]{
            var data=[UInt8](repeating:0,count:w*h*4)
            data.withUnsafeMutableBytes { raw in
                context.render(image,toBitmap:raw.baseAddress!,rowBytes:w*4,bounds:box,format:.RGBA8,colorSpace:renderSpace)
            }
            return data
        }
        let base=bytes(one),other=bytes(two)
        guard base != other,base.max()==255 else{throw Issue("Bad pixel fixture")}
        var failed=[String]()
        func measure(_ title:String,_ image:CIImage,_ reference:[UInt8]?=nil) {
            let pixels=bytes(image)
            var changed=0
            let ref=reference ?? base
            for i in pixels.indices {if abs(Int(pixels[i])-Int(ref[i]))>2 {changed+=1}}
            if changed<64 {failed.append(title)}
        }
        let plain=Clip(lane:UUID(),start:0,frames:30)
        for name in Param.motion+["punch","upscale","stabilize"] {
            var c=plain
            if name=="cropX" || name=="cropY" {c.set("cropW",0.48);c.set("cropH",0.48)}
            if name=="upscale"{c.set("cropW",0.55);c.set("cropH",0.55)}
            let before=fx.frame(one,clip:c,u:0,point:nil,stabilization:XY(0.013,0),bypass:false).opacity(c.get("opacity"))
            c.set(name,Param.initial(name),0)
            c.set(name,name=="rotation" ? 31:0.71,0.7)
            let image=fx.frame(one,clip:c,u:0.7,point:nil,stabilization:XY(0.013,0),bypass:false).opacity(c.get("opacity",0.7))
            measure(name,image,bytes(before))
        }
        for t in Join.allCases where t != .cut {
            let rule=Crossing(kind:t,frames:12,direction:37,amount:0.86,curve:Curve(type:.easeOut))
            let pass=fx.join(one,two,rule:rule,progress:0.32,dim:false,delta:XY(0.15,0.09))
            measure(t.rawValue,pass)
            measure(t.rawValue+" incoming",pass,other)
        }
        for name in Param.fx.filter({$0 != "punch"})+["sharp","denoise"] {
            var c=plain;c.set(name,0,0);c.set(name,0.87,0.6)
            let changed=try fx.apply(one,clip:c,u:0.6,frame:16,dim:false,trail:two)
            measure(name,changed)
        }
        for name in ["exposure","contrast","saturation","highlights","shadows","temp","tint","hue","hslS","hslL","red","green","blue","master","red_low","blue_high","master_black","green_white"] {
            var c=plain
            if name.hasPrefix("h") {c.set("hueWidth",0.45)}
            c.set(name,name=="highlights" ? -0.7:0.8)
            let graded=try colors.grade(one,c,0,lut:nil)
            measure(name,graded)
        }
        let path=directory.appendingPathComponent("invert.cube")
        let data="LUT_3D_SIZE 2\n1 1 1\n0 1 1\n1 0 1\n0 0 1\n1 1 0\n0 1 0\n1 0 0\n0 0 0\n"
        try data.write(to:path,atomically:true,encoding:.utf8)
        measure("cube",try colors.grade(one,plain,0,lut:path))
        for type in [Matte.circle,.rectangle,.linear,.freeform,.chroma]{
            var c=plain;c.mask=type
            c.path=[XY(0.1,0.14),XY(0.9,0.1),XY(0.5,0.86)]
            let first=try fx.mask(colors.grade(one,c,0,lut:nil),clip:c,u:0)
            let pixels=bytes(first)
            let visible=stride(from:3,to:pixels.count,by:4).filter{pixels[$0]>200}.count
            if visible==0 || visible>=w*h {failed.append(type.rawValue+" alpha")}
            if type == .circle {
                var feathered=c
                feathered.set("feather",0.8)
                measure("mask soft edge",try fx.mask(colors.grade(one,feathered,0,lut:nil),clip:feathered,u:0),pixels)
            }
            c.invert=true
            let second=try fx.mask(colors.grade(one,c,0,lut:nil),clip:c,u:0)
            measure(type.rawValue+" inverted",second,pixels)
        }
        for mode in Compositing.allCases {
            let overlay=two.opacity(0.6)
            measure("blend "+mode.rawValue,fx.merge(overlay,one,mode:mode))
        }
        let type=Typography()
        var caption=plain
        caption.words.string="A B"
        caption.set("size",0.19)
        let normal=bytes(try type.draw(caption,u:0.5,canvas:box))
        guard (normal.max() ?? 0) > 0 else{throw Issue("Text missing")}
        for key in ["spacing","stroke","shadow"] {
            var t=caption
            t.set(key,key=="stroke" ? 8:key=="shadow" ? 0:0.15)
            measure("type "+key,try type.draw(t,u:0.5,canvas:box),normal)
        }
        var alternate=caption
        alternate.words.family="Courier"
        measure("selected font",try type.draw(alternate,u:0.5,canvas:box),normal)
        caption.words.gradient=true
        measure("type gradient",try type.draw(caption,u:0.5,canvas:box),normal)
        caption.words.gradient=false
        caption.words.motion = .kinetic
        measure("kinetic",try type.draw(caption,u:0.035,canvas:box),normal)
        caption.words.motion = .typewriter
        measure("typewriter",try type.draw(caption,u:0.08,canvas:box),normal)
        caption.words.motion = .karaoke
        caption.words.tokens=[Spoken(t:0,end:0.5,text:"A"),Spoken(t:0.5,end:1,text:"B")]
        let initial=bytes(try type.draw(caption,u:0.2,canvas:box))
        measure("karaoke",try type.draw(caption,u:0.64,canvas:box),initial)
        if !failed.isEmpty {throw Issue("No measurable pixel response in "+failed.joined(separator:", "))}
        print("PASS circular mask feather and alternate Core Text font both changed the rendered pixels")
        print("PASS pixel response for transform keys, 10 transitions, 15 FX, enhancement, color, cube, masks, 9 blend modes, Core Text and timed highlights")
    }
}
