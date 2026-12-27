import Foundation
import AVFoundation
import CoreImage
import CoreVideo
import CoreGraphics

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
        let sourceTime=timeOverride ?? c.videoTime(frame)
        var raw=try bank.fetch(c,time:sourceTime,token:token,exact:original)
        if original {return effects.frame(raw,clip:c,u:u,point:nil,stabilization:XY(0,0),bypass:true)}
        if c.mask == .subject {
            var matte=try MotionWarp.subject(raw)
            if c.invert {matte=matte.applyingFilter("CIColorInvert")}
            matte=matte.softened(min(raw.extent.width,raw.extent.height)*c.get("feather",u)*0.12)
            raw=raw.applyingFilter("CIBlendWithMask",parameters:["inputBackgroundImage":CIImage(color:.clear).cropped(to:raw.extent),"inputMaskImage":matte])
        }
        let p=analysis.point(c,sourceTime)
        let stabilize=c.get("stabilize",u)>0 ? analysis.antiShake(c,sourceTime):XY(0,0)
        var result=effects.frame(raw,clip:c,u:u,point:p,stabilization:stabilize,bypass:false)
        result=try grade.grade(result,c,u,lut:table(c))
        var ghost:CIImage?
        if c.get("trail",u)>0,frame>c.start {
            let older=max(c.start,frame-max(1,m.fps/12)),t=c.videoTime(older)
            let previous=try bank.fetch(c,time:t,token:trailSeed,exact:true)
            let past=c.phase(older)
            let correction=c.get("stabilize",past)>0 ? analysis.antiShake(c,t):XY(0,0)
            ghost=effects.frame(previous,clip:c,u:past,point:analysis.point(c,t),stabilization:correction,bypass:false)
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
        // Cut boundaries are exclusive. Never decode the next shot as a transition handle.
        let at=outgoing.videoTime(outgoing.end-1)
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
