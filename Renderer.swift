import Foundation
import AVFoundation
import CoreImage
import CoreVideo
import CoreGraphics

struct FrameAnalysis {
    let scans:[UUID:Footage]
    func point(_ clip:Clip,_ time:Double)->SamplePoint? {
        guard let id=clip.asset,let track=scans[id],!track.points.isEmpty else{return nil}
        return track.point(time)
    }
    // Remove high-frequency displacement relative to a short local camera path.
    func antiShake(_ clip:Clip,_ time:Double)->XY {
        guard let id=clip.asset,let track=scans[id],!track.points.isEmpty else{return XY(0,0)}
        let i=track.pointIndex(time)
        var x=0.0,y=0.0,weight=0.0
        for sign in [-1,1] {
            var a=0.0,b=0.0
            for k in 1...10 {
                let n=i+k*sign
                guard track.points.indices.contains(n) else{break}
                let f=track.points[sign>0 ? n:n+1]
                if f.cut || abs(track.points[n].t-time)>0.28 {break}
                a+=f.m.dx*Double(sign);b+=f.m.dy*Double(sign)
                let w=exp(-Double(k*k)/32)
                x+=a*w;y+=b*w;weight+=w
            }
        }
        return XY((x/max(1,weight)).clamped(-0.06,0.06),(y/max(1,weight)).clamped(-0.06,0.06))
    }
}
final class Renderer {
    let m:MovieProject
    let analysis:FrameAnalysis
    let bank:FrameBank
    let effects:CanvasFX
    let typography=Typography()
    let grade=GradeBook()
    let context:CIContext
    let dim:Bool
    let rows:[(Lane,[Clip])]
    let trailSeed=UUID()
    let loopSeed=UUID()
    var canvas:CGRect {effects.rect}
    init(project:MovieProject,depot:Depot,scans:[UUID:Footage],size:(Int,Int),proxy:Bool,dim:Bool,context:CIContext?=nil)throws {
        try project.check()
        m=project;analysis=FrameAnalysis(scans:scans)
        effects=CanvasFX(rect:CGRect(x:0,y:0,width:size.0,height:size.1))
        bank=FrameBank(project:project,depot:depot,proxies:proxy)
        self.dim=dim
        self.context=context ?? renderingContext()
        // Layer order is stable. Effects above footage and below typography never blur subtitles.
        let order:[Role]=[.picture,.effect,.text]
        rows=order.flatMap{role in project.lanes.filter{$0.role==role && !$0.hidden}.map{($0,project.ordered($0.id))}}
        for file in project.sources where file.kind == .font && project.clips.contains(where:{$0.words.faceID==file.id}) {
            _=try TypeCatalog.register(depot.original(project.id,file))
        }
    }
    private func table(_ c:Clip)->URL? {m.source(c.lut).map{bank.depot.original(m.id,$0)}}
    private func image(_ c:Clip,at frame:Int,original:Bool=false,token:UUID?=nil,timeOverride:Double?=nil)throws->CIImage {
        let u=c.phase(frame)
        let sourceTime=timeOverride ?? c.time(frame)
        var raw=try bank.fetch(c,time:sourceTime,token:token,exact:original)
        if original {return effects.frame(raw,clip:c,u:u,point:nil,stabilization:XY(0,0),bypass:true)}
        if c.mask == .subject {
            var matte=try MotionWarp.subject(raw)
            if c.invert {matte=matte.applyingFilter("CIColorInvert")}
            matte=matte.softened(min(raw.extent.width,raw.extent.height)*c.get("feather",u)*0.12)
            raw=raw.applyingFilter("CIBlendWithMask",parameters:["inputBackgroundImage":CIImage(color:.clear).cropped(to:raw.extent),"inputMaskImage":matte])
        }
        let p=analysis.point(c,sourceTime),stabilize=analysis.antiShake(c,sourceTime)
        var result=effects.frame(raw,clip:c,u:u,point:p,stabilization:stabilize,bypass:false)
        result=try grade.grade(result,c,u,lut:table(c))
        var ghost:CIImage?
        if c.get("trail",u)>0,frame>c.start {
            let older=max(c.start,frame-max(1,m.fps/12)),t=c.time(older)
            let previous=try bank.fetch(c,time:t,token:trailSeed,exact:true)
            ghost=effects.frame(previous,clip:c,u:c.phase(older),point:analysis.point(c,t),stabilization:stabilize,bypass:false)
        }
        result=try effects.apply(result,clip:c,u:u,frame:frame,dim:dim,trail:ghost)
        result=try effects.mask(result,clip:c,u:u)
        return result.opacity(c.get("opacity",u))
    }
    private func prepared(_ items:[Clip],_ i:Int,_ frame:Int,original:Bool)throws->CIImage {
        let c=items[i]
        let incoming=try image(c,at:frame,original:original)
        guard !original,i>0,c.transition.kind != .cut,items[i-1].end==c.start else{return incoming}
        let outgoing=items[i-1],len=min(c.transition.frames,c.frames,outgoing.frames)
        guard len>0,frame-c.start<len else{return incoming}
        let progress=Double(frame-c.start+1)/Double(len+1)
        let aEnd=outgoing.time(outgoing.end-1)
        let delta=aEnd-outgoing.time(max(outgoing.start,outgoing.end-2))
        let bound=m.source(outgoing.asset)?.duration ?? aEnd
        // Use only selected material. If no overlap handles exist, hold the last selected frame.
        let at=(aEnd+delta*Double(frame-c.start+1)).clamped(outgoing.map.map{$0.v}.min() ?? 0,min(bound,outgoing.map.map{$0.v}.max() ?? bound))
        let previous=try image(outgoing,at:outgoing.end-1,timeOverride:at)
        let a=analysis.point(outgoing,at),b=analysis.point(c,c.time(frame))
        let shift=XY((a?.x ?? 0.5)-(b?.x ?? 0.5),(a?.y ?? 0.5)-(b?.y ?? 0.5))
        return effects.join(previous,incoming,rule:c.transition,progress:progress,dim:dim,delta:shift)
    }
    func image(at requested:Int,original:Bool=false)throws->CIImage {
        defer{bank.endFrame()}
        let f=requested.clamped(0,max(0,m.duration-1))
        var output=effects.black
        var main=true
        for (track,items) in rows {
            guard let i=items.firstIndex(where:{$0.active(f)}) else{continue}
            let c=items[i],u=c.phase(f)
            if original && (track.role != .picture || !main) {continue}
            switch track.role {
            case .picture:
                var pic=try prepared(items,i,f,original:original)
                if main,m.loop,!original,let first=items.first,let last=items.last,c.id==last.id {
                    let n=min(last.frames,first.frames,max(2,m.fps/4))
                    if last.end-f<=n {
                        let opening=try image(first,at:first.start,token:loopSeed)
                        pic=pic.dissolve(opening,Curve(type:.smooth).value(Double(n-(last.end-f)+1)/Double(n)))
                    }
                }
                output=effects.merge(pic,output,mode:original ? .normal:c.blend);main=false
            case .effect:
                let color=try grade.grade(output,c,u,lut:table(c))
                let affected=try effects.apply(color,clip:c,u:u,frame:f,dim:dim,trail:nil)
                output=output.dissolve(affected,c.get("opacity",u))
            case .text:
                let text=try typography.draw(c,u:u,canvas:canvas)
                output=effects.merge(text,output,mode:c.blend)
            case .audio:break
            }
        }
        return output.cropped(to:canvas)
    }
    func preview(_ f:Int,original:Bool=false)throws->CGImage {
        let surface=try image(at:f,original:original)
        guard let out=context.createCGImage(surface,from:canvas,format:.BGRA8,colorSpace:renderSpace) else {throw Issue("Failed to render preview")}
        return out
    }
    func draw(_ f:Int,into buffer:CVPixelBuffer)throws {
        let result=try image(at:f)
        context.render(result,to:buffer,bounds:canvas,colorSpace:renderSpace)
    }
}
