import Foundation
import CoreGraphics
import CoreImage

struct CanvasFX {
    let rect:CGRect
    var center:CGPoint {CGPoint(x:rect.midX,y:rect.midY)}
    var w:CGFloat {rect.width}
    var h:CGFloat {rect.height}
    var unit:CGFloat {min(w,h)}
    var clear:CIImage {CIImage(color:.clear).cropped(to:rect)}
    var black:CIImage {CIImage(color:.black).cropped(to:rect)}
    func merge(_ foreground:CIImage,_ back:CIImage,mode:Compositing)->CIImage {
        let base=foreground.cropped(to:rect)
        if mode == .normal {return base.composited(over:back).cropped(to:rect)}
        let name:String
        switch mode {
        case .screen:name="CIScreenBlendMode"
        case .multiply:name="CIMultiplyBlendMode"
        case .overlay:name="CIOverlayBlendMode"
        case .add:name="CIAdditionCompositing"
        case .lighten:name="CILightenBlendMode"
        case .darken:name="CIDarkenBlendMode"
        case .difference:name="CIDifferenceBlendMode"
        case .softLight:name="CISoftLightBlendMode"
        case .normal:name="CISourceOverCompositing"
        }
        return base.applyingFilter(name,parameters:["inputBackgroundImage":back]).cropped(to:rect)
    }
    func masked(_ front:CIImage,_ back:CIImage,_ mask:CIImage)->CIImage {
        front.applyingFilter("CIBlendWithMask",parameters:["inputBackgroundImage":back,"inputMaskImage":mask]).cropped(to:rect)
    }
    func gradient(_ start:CGPoint,_ end:CGPoint)->CIImage {
        CIFilter(name:"CILinearGradient",parameters:[
            "inputPoint0":CIVector(cgPoint:start),"inputPoint1":CIVector(cgPoint:end),
            "inputColor0":CIColor.white,"inputColor1":CIColor.black])!.outputImage!.cropped(to:rect)
    }
    func mask(_ image:CIImage,clip c:Clip,u:Double)throws->CIImage {
        func v(_ k:String)->CGFloat {CGFloat(c.get(k,u))}
        if [.off,.chroma,.subject].contains(c.mask) {return image}
        let p=CGPoint(x:w*v("maskX"),y:h*v("maskY"))
        let size=CGSize(width:w*v("maskW"),height:h*v("maskH"))
        let box=CGRect(x:p.x-size.width*0.5,y:p.y-size.height*0.5,width:size.width,height:size.height)
        let radians=v("angle") * .pi/180
        let soft=unit*v("feather")*0.2
        let field:CIImage
        if c.mask == .linear {
            let delta=max(1,soft*2),x=cos(radians)*delta,y=sin(radians)*delta
            field=gradient(CGPoint(x:p.x-x,y:p.y-y),CGPoint(x:p.x+x,y:p.y+y))
        }else {
            if c.mask == .freeform && c.path.count<3 {throw Issue("Draw at least three mask points")}
            let img=try makeImage(Int(w),Int(h)){ctx in
                ctx.setFillColor(CGColor(gray:0,alpha:1));ctx.fill(rect)
                ctx.translateBy(x:p.x,y:p.y);ctx.rotate(by:radians);ctx.translateBy(x:-p.x,y:-p.y)
                ctx.setFillColor(CGColor(gray:1,alpha:1))
                if c.mask == .circle {ctx.fillEllipse(in:box)}
                else if c.mask == .freeform {
                    let points=c.path.map{CGPoint(x:($0.x+v("maskX")-0.5)*w,y:($0.y+v("maskY")-0.5)*h)}
                    ctx.addLines(between:points);ctx.closePath();ctx.fillPath()
                }else{ctx.fill(box)}
            }
            field=img.softened(soft)
        }
        return masked(image,clear,c.invert ? field.applyingFilter("CIColorInvert"):field)
    }
    func frame(_ original:CIImage,clip c:Clip,u:Double,point:SamplePoint?,stabilization:XY,bypass:Bool)->CIImage {
        let e=original.extent
        let cw=e.width*(bypass ? 1:c.get("cropW",u)),ch=e.height*(bypass ? 1:c.get("cropH",u))
        let cx=(e.width*c.get("cropX",u)-cw/2).clamped(0,e.width-cw)
        let cy=(e.height*c.get("cropY",u)-ch/2).clamped(0,e.height-ch)
        let crop=CGRect(x:e.minX+cx,y:e.minY+cy,width:cw,height:ch)
        var image=original.cropped(to:crop).local()
        let fit=c.fit || bypass
        let stable=bypass ? 0:c.get("stabilize",u)
        let ratio=(fit ? min(w/cw,h/ch):max(w/cw,h/ch))*(1.0+stable*0.13)
        if ratio>1.001 && c.get("upscale",u)>0 && !bypass {
            image=image.applyingFilter("CILanczosScaleTransform",parameters:["inputScale":ratio,"inputAspectRatio":1])
            image=image.applyingFilter("CISharpenLuminance",parameters:["inputSharpness":c.get("upscale",u)*0.17])
        }else {image=image.transformed(by:CGAffineTransform(scaleX:ratio,y:ratio))}
        let x=c.trackSubject && !bypass ? CGFloat(point?.x ?? 0.5):0.5
        let y=c.trackSubject && !bypass ? CGFloat(point?.y ?? 0.5):0.5
        let sx=stable*stabilization.x*image.extent.width,sy=stable*stabilization.y*image.extent.height
        let tx=fit ? (w-image.extent.width)/2:(w/2-(e.width*x-cx)*ratio+sx).clamped(w-image.extent.width,0)
        let ty=fit ? (h-image.extent.height)/2:(h/2-(e.height*y-cy)*ratio+sy).clamped(h-image.extent.height,0)
        image=image.positioned(tx,ty)
        if bypass {return image.cropped(to:rect)}
        let scale=c.get("scale",u)*(1+0.32*c.get("punch",u))
        return image.scaled(scale,around:center)
            .rotated(c.get("rotation",u)*Double.pi/180,around:center)
            .positioned(w*c.get("x",u),h*c.get("y",u)).cropped(to:rect)
    }
    func channelSeparation(_ img:CIImage,_ r:CGFloat,_ aberration:CGFloat)->CIImage {
        func peel(_ v:CIVector,_ k:CGFloat,_ shift:CGFloat)->CIImage {
            let zero=CIVector(x:0,y:0,z:0,w:0)
            let moved=img.clampedToExtent().positioned(shift,0).scaled(1+k,around:center)
            return moved.applyingFilter("CIColorMatrix",parameters:[
                "inputRVector":v.x>0 ? v:zero,"inputGVector":v.y>0 ? v:zero,"inputBVector":v.z>0 ? v:zero,
                "inputAVector":CIVector(x:0,y:0,z:0,w:1.0/3)]).cropped(to:rect)
        }
        let a=peel(CIVector(x:3,y:0,z:0,w:0),aberration,r)
        let b=peel(CIVector(x:0,y:3,z:0,w:0),0,0)
        let c=peel(CIVector(x:0,y:0,z:3,w:0),-aberration,-r)
        return a.applyingFilter("CIAdditionCompositing",parameters:["inputBackgroundImage":b])
            .applyingFilter("CIAdditionCompositing",parameters:["inputBackgroundImage":c]).cropped(to:rect)
    }
    func apply(_ base:CIImage,clip c:Clip,u:Double,frame:Int,dim:Bool,trail:CIImage?)throws->CIImage {
        var img=base.cropped(to:rect)
        func v(_ k:String)->CGFloat {CGFloat(c.get(k,u))}
        let t=Double(frame)
        if v("denoise")>0 {img=img.applyingFilter("CINoiseReduction",parameters:["inputNoiseLevel":0.012+0.08*v("denoise"),"inputSharpness":0.25])}
        if v("sharp")>0 {img=img.applyingFilter("CISharpenLuminance",parameters:["inputSharpness":0.7*v("sharp")])}
        if v("trail")>0,let prev=trail {img=img.dissolve(prev,0.40*v("trail"))}
        if v("shake")>0 {
            let distance=unit*0.042*v("shake")
            img=img.scaled(1+v("shake")*0.12,around:center).positioned(sin(t*1.71)*distance,cos(t*2.31)*distance).cropped(to:rect)
        }
        if v("lens") != 0 {img=img.applyingFilter("CIBumpDistortion",parameters:["inputCenter":CIVector(cgPoint:center),"inputScale":v("lens")*0.52,"inputRadius":unit*0.63])}
        if v("motion")>0 {
            img=img.clampedToExtent().applyingFilter("CIMotionBlur",parameters:["inputRadius":unit*0.047*v("motion"),"inputAngle":v("angle") * .pi/180]).cropped(to:rect)
        }
        if v("rgb")+v("aberration")>0 {img=channelSeparation(img,unit*0.019*v("rgb"),0.042*v("aberration"))}
        if v("glow")>0 {
            let highlights=img.applyingFilter("CIColorControls",parameters:["inputBrightness":-0.25,"inputContrast":1.38])
                .applyingFilter("CIColorClamp",parameters:["inputMinComponents":CIVector(x:0,y:0,z:0,w:0)])
                .softened(unit*0.046)
            img=img.dissolve(merge(highlights,img,mode:.screen),v("glow")*0.93)
        }
        if v("bloom")>0 {img=img.applyingFilter("CIBloom",parameters:["inputIntensity":v("bloom"),"inputRadius":unit*0.021]).cropped(to:rect)}
        if v("manga")>0 {
            let ink=img.applyingFilter("CIComicEffect").applyingFilter("CIPhotoEffectNoir")
            let panel=ink.applyingFilter("CIDotScreen",parameters:["inputWidth":max(2.8,unit*0.006),"inputSharpness":0.34])
            img=img.dissolve(ink.dissolve(panel,0.26),v("manga"))
        }
        if !dim,v("impact")>0 {
            let impact=img.applyingFilter("CIPhotoEffectNoir").applyingFilter("CIColorControls",parameters:["inputContrast":2.6])
            img=img.dissolve(impact,v("impact"))
        }
        if v("lines")>0 {
            let lines=try makeImage(Int(w),Int(h)){ctx in
                for n in 0..<93 {
                    let k=Double(n),angle=k*2.39996+0.026*sin(t*0.9+k*3.1)
                    let dx=cos(angle),dy=sin(angle)
                    let r=unit*(0.32+0.15*sin(k*13.18+t*0.45)),out=hypot(w,h)
                    let a=unit*0.003*(1.4+sin(k*8))
                    ctx.setFillColor(CGColor(gray:1,alpha:v("lines")*(0.45+0.28*cos(k))))
                    ctx.move(to:CGPoint(x:center.x+r*dx,y:center.y+r*dy))
                    ctx.addLine(to:CGPoint(x:center.x+out*dx-dy*a,y:center.y+out*dy+dx*a))
                    ctx.addLine(to:CGPoint(x:center.x+out*dx+dy*a,y:center.y+out*dy-dx*a))
                    ctx.closePath();ctx.fillPath()
                }
            }
            img=lines.composited(over:img)
        }
        if v("grain")>0,let noise=CIFilter(name:"CIRandomGenerator")?.outputImage {
            let texture=noise.cropped(to:rect.offsetBy(dx:t*3,dy:t*5)).local().applyingFilter("CIColorControls",parameters:["inputSaturation":0])
            img=img.dissolve(merge(texture,img,mode:.overlay),v("grain")*0.45)
        }
        if v("vignette")>0 {img=img.applyingFilter("CIVignette",parameters:["inputIntensity":v("vignette")*2,"inputRadius":1.2])}
        if !dim,v("flash")>0 {img=img.dissolve(CIImage(color:.white).cropped(to:rect),0.82*v("flash"))}
        return img.cropped(to:rect)
    }
}

extension CanvasFX {
    func join(_ a:CIImage,_ b:CIImage,rule:Crossing,progress:Double,dim:Bool,delta:XY=XY(0,0))->CIImage {
        let k=rule.curve.value(progress),intensity=rule.amount
        let angle=rule.direction * Double.pi/180
        let dx=cos(angle),dy=sin(angle)
        let weight=sin(k*Double.pi)*intensity
        func swipe(_ img:CIImage,_ distance:Double)->CIImage {
            img.clampedToExtent().positioned(dx*w*distance,dy*h*distance).cropped(to:rect)
        }
        if k>=1 || rule.kind == .cut {return b}
        // Direction also biases the front of a soft transition. Its weight
        // disappears at the endpoints so exact first and last pixels survive.
        func blend(_ source:CIImage,_ target:CIImage,_ t:Double)->CIImage {
            let base=source.dissolve(target,t)
            if weight<0.0001 || t<=0 || t>=1{return base}
            let distance=(abs(w*dx)+abs(h*dy))*0.5
            let leading=CGPoint(x:center.x-distance*dx,y:center.y-distance*dy)
            let trailing=CGPoint(x:center.x+distance*dx,y:center.y+distance*dy)
            let tint=gradient(leading,trailing)
            let range=0.23*weight
            let front=source.dissolve(target,min(1,t+range))
            let tail=source.dissolve(target,max(0,t-range))
            return masked(front,tail,tint)
        }
        let mix=blend(a,b,k)
        switch rule.kind {
        case .cut:return b
        case .dissolve:
            let eased=0.5-0.5*cos(k*Double.pi)
            return blend(a,b,k+(eased-k)*intensity)
        case .black:return mix.dissolve(black,weight)
        case .flash:return dim ? mix:mix.dissolve(CIImage(color:.white).cropped(to:rect),weight)
        case .whip:
            let first=swipe(a,-k*intensity)
            let next=swipe(b,(1-k)*intensity)
            return first.dissolve(next,k).applyingFilter("CIMotionBlur",parameters:["inputAngle":angle,"inputRadius":unit*weight*0.05]).cropped(to:rect)
        case .zoom:
            let focus=CGPoint(x:center.x+w*dx*0.14,y:center.y+h*dy*0.14)
            return mix.scaled(1+weight*0.65,around:focus).cropped(to:rect)
        case .spin:
            let direction=cos(angle)>=0 ? 1.0: -1.0
            return mix.clampedToExtent().scaled(1+0.74*weight,around:center).rotated(weight*direction*1.42,around:center).cropped(to:rect)
        case .blur:return mix.softened(weight*unit*0.041)
        case .glitch:
            let noise=sin((progress*23).rounded()*8.20465)
            var glitched=channelSeparation(mix,noise*weight*unit*0.03,0)
            let wave=swipe(glitched,weight*noise*0.11)
            for i in 0..<6 {
                let y=abs(sin(Double(i)*0.55+noise*8.3))*h
                glitched=wave.cropped(to:CGRect(x:0,y:y,width:w,height:h*0.042)).composited(over:glitched)
            }
            return glitched.cropped(to:rect)
        case .reveal:
            let span=abs(w*dx)+abs(h*dy),p=(k-0.5)*(span+0.15*unit)
            let softness=unit*0.064
            let first=CGPoint(x:center.x+dx*(p-softness),y:center.y+dy*(p-softness))
            let last=CGPoint(x:center.x+dx*(p+softness),y:center.y+dy*(p+softness))
            return mix.dissolve(masked(b,a,gradient(first,last)),intensity)
        case .match:
            let x=delta.x*w*intensity,y=delta.y*h*intensity
            let prev=a.clampedToExtent().positioned(-k*x,-k*y).cropped(to:rect)
            let next=b.clampedToExtent().positioned((1-k)*x,(1-k)*y).cropped(to:rect)
            return blend(prev,next,(0.5+(k-0.5)*7).clamped(0,1))
        }
    }
}
