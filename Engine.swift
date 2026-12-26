import Foundation
import UIKit
import AVFoundation
import CoreImage
import CoreVideo

struct Issue:LocalizedError {
    let text:String
    init(_ text:String){self.text=text}
    var errorDescription:String?{text}
}
func mediaTime(_ seconds:Double)->CMTime {CMTime(seconds:seconds,preferredTimescale:60000)}

struct Render {
    let comp:AVMutableComposition
    let video:AVMutableVideoComposition
    let audio:AVMutableAudioMix
}

struct SourceSegment {
    let time:Double
    let outputDuration:Double
    let start:Double
    let length:Double
}
struct Layer {
    let start:Double
    let end:Double
    let transform:CGAffineTransform
    let segments:[SourceSegment]
    let flashTimes:[Double]
    let shakeTimes:[Double]
    let dimFlashes:Bool
    let shot:Shot
    func sample(_ t:Double,in media:Footage)->SamplePoint {
        let piece=segments.first(where:{$0.time+$0.outputDuration>t}) ?? segments[segments.count-1]
        let u=min(1,max(0,(t-piece.time)/max(0.0001,piece.outputDuration)))
        return media.point(piece.start+u*piece.length)
    }
}
final class FlowInstruction:NSObject,AVVideoCompositionInstructionProtocol {
    let timeRange:CMTimeRange
    let enablePostProcessing=false
    let containsTweening=true
    var requiredSourceTrackIDs:[NSValue]? { [NSNumber(value:trackID)] }
    let passthroughTrackID:CMPersistentTrackID=kCMPersistentTrackID_Invalid
    let trackID:CMPersistentTrackID
    let layer:Layer
    let score:Score
    let tail:CIImage?
    init(_ range:CMTimeRange,_ id:CMPersistentTrackID,_ layer:Layer,_ score:Score,_ tail:CIImage?) {
        timeRange=range;trackID=id
        self.layer=layer;self.score=score;self.tail=tail
        super.init()
    }
}

final class FlowCompositor:NSObject, AVVideoCompositing {
    private let context=CIContext(options:[.cacheIntermediates:false])
    private let queue=DispatchQueue(label:"com.sosymixer.animeflow.frames",qos:.userInitiated)
    private let lock=NSLock()
    private var token=0
    // Render a caption only when it appears. Do not retain full-width bitmaps per shot.
    private let labels:NSCache<NSString,CIImage>={
        let cache=NSCache<NSString,CIImage>()
        cache.countLimit=6;cache.totalCostLimit=25_000_000
        return cache
    }()
    private func overlay(_ layer:Layer,at t:Double,width:CGFloat,score:Score)->CIImage? {
        let u=(t-layer.start)/max(0.001,layer.end-layer.start)
        guard let text=layer.shot.captions.first(where:{$0.start<=u && u<$0.end})?.text else{return nil}
        let key=("\(Int(width))/\(score.captionType)/\(score.captionScale)/"+text) as NSString
        if let im=labels.object(forKey:key){return im}
        guard let im=Engine.caption(text,width,style:score.captionType,scale:score.captionScale) else{return nil}
        labels.setObject(im,forKey:key,cost:Int(im.extent.width*im.extent.height)*4)
        return im
    }
    var sourcePixelBufferAttributes:[String: any Sendable]? {
        [kCVPixelBufferPixelFormatTypeKey as String:[kCVPixelFormatType_32BGRA,
          kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,kCVPixelFormatType_420YpCbCr8BiPlanarFullRange]]
    }
    var requiredPixelBufferAttributesForRenderContext:[String: any Sendable] {
        [kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA]
    }
    func renderContextChanged(_ newRenderContext:AVVideoCompositionRenderContext) {}
    private func generation()->Int {lock.lock();defer{lock.unlock()};return token}
    func cancelAllPendingVideoCompositionRequests(){lock.lock();token+=1;lock.unlock()}
    func startRequest(_ request:AVAsynchronousVideoCompositionRequest) {
        let mine=generation()
        queue.async {
            autoreleasepool {
                guard mine==self.generation() else {request.finishCancelledRequest();return}
                guard let info=request.videoCompositionInstruction as? FlowInstruction,
                      let src=request.sourceFrame(byTrackID:info.trackID),
                      let dst=request.renderContext.newPixelBuffer() else {
                    request.finish(with:Issue("Bir çıktı karesi oluşturulamadı."));return
                }
                let source=orientedFrame(CIImage(cvPixelBuffer:src),info.layer.transform)
                let w=CGFloat(CVPixelBufferGetWidth(dst)),h=CGFloat(CVPixelBufferGetHeight(dst))
                let t=request.compositionTime.seconds
                let text=self.overlay(info.layer,at:t,width:w,score:info.score)
                let image=Engine.paint(source,t,info.layer,info.score,w,h,info.tail,text)
                self.context.render(image,to:dst,bounds:CGRect(x:0,y:0,width:w,height:h),colorSpace:CGColorSpaceCreateDeviceRGB())
                if mine != self.generation() {request.finishCancelledRequest()}
                else {request.finish(withComposedVideoFrame:dst)}
            }
        }
    }
}

enum Engine {
 static func caption(_ text:String,_ w:CGFloat,style:Int,scale:Double)->CIImage?{
  if text.isEmpty{return nil}
  let fmt=UIGraphicsImageRendererFormat();fmt.scale=1
  let size=CGSize(width:w,height:w*0.31)
  let img=UIGraphicsImageRenderer(size:size,format:fmt).image{_ in
   let p=NSMutableParagraphStyle();p.alignment = .center;p.lineBreakMode = .byWordWrapping
   let shadow=NSShadow();shadow.shadowColor=UIColor.black;shadow.shadowBlurRadius=w*0.009
   let color=style==1 ? UIColor(red:1,green:0.86,blue:0.25,alpha:1):UIColor.white
   let font=UIFont.systemFont(ofSize:w*0.055*CGFloat(scale),weight:style==2 ? .semibold:.heavy)
   let attrs:[NSAttributedString.Key:Any]=[.paragraphStyle:p,.font:font,.foregroundColor:color,
             .strokeWidth:style==2 ? 0:-3,.strokeColor:UIColor.black,.shadow:shadow]
   let options:NSStringDrawingOptions=[.usesLineFragmentOrigin,.usesFontLeading,.truncatesLastVisibleLine]
   let bounds=(text as NSString).boundingRect(with:CGSize(width:w*0.86,height:size.height-w*0.04),options:options,attributes:attrs,context:nil)
   let height=min(size.height-w*0.04,ceil(bounds.height)+w*0.012)
   let rect=CGRect(x:w*0.07,y:(size.height-height)*0.5,width:w*0.86,height:height)
   if style==2 {
     let width=min(w*0.93,ceil(bounds.width)+0.06*w)
     let bg=CGRect(x:(w-width)/2,y:rect.minY-w*0.01,width:width,height:rect.height+w*0.02)
     UIColor.black.withAlphaComponent(0.68).setFill()
     UIBezierPath(roundedRect:bg,cornerRadius:w*0.022).fill()
   }
   (text as NSString).draw(with:rect,options:options,attributes:attrs,context:nil)
  }
  return img.cgImage.map{CIImage(cgImage:$0)}
 }
    static func make(_ score:Score,width:Int,fps:Int=30,dimFlashes:Bool=false)throws->Render {
        let comp=AVMutableComposition()
        guard let track=comp.addMutableTrack(withMediaType:.video,preferredTrackID:kCMPersistentTrackID_Invalid),
              !score.shots.isEmpty else {throw Issue("Klip seçilmedi.")}
        let sources=score.media.map{AVURLAsset(url:$0.url,options:[AVURLAssetPreferPreciseDurationAndTimingKey:true])}
        let videos=sources.map{$0.tracks(withMediaType:.video).first}
        let sounds=sources.map{$0.tracks(withMediaType:.audio).first}
        let sound=comp.addMutableTrack(withMediaType:.audio,preferredTrackID:kCMPersistentTrackID_Invalid)
        var hasAudio=false
        var instructions=[AVVideoCompositionInstructionProtocol]()
        let w=CGFloat(width),h=w*16/9
        var at=CMTime.zero
        var lastFlash = -1.0
        var loopImage:CIImage?
        if score.loop,let first=score.shots.first,score.media.indices.contains(first.source) {
            let gen=AVAssetImageGenerator(asset:sources[first.source])
            gen.appliesPreferredTrackTransform=true
            gen.maximumSize=CGSize(width:max(w,h),height:max(w,h))
            let t=score.media[first.source].origin+first.start
            if let cg=try? gen.copyCGImage(at:mediaTime(t),actualTime:nil) {loopImage=CIImage(cgImage:cg)}
        }
        for (j,shot) in score.shots.enumerated() {
            guard sources.indices.contains(shot.source),let src=videos[shot.source],shot.length>0,
                  shot.start>=0,shot.rate>0 else {throw Issue("Klip kaynağı eksik.")}
            let item=score.media[shot.source]
            let start=at
            let curve=shot.curve(score.fx)
            var segments=[SourceSegment]()
            var consumed=0.0
            for step in curve {
                let piece=shot.length*step.image
                let from=shot.start+consumed
                consumed+=piece
                let first=max(src.timeRange.start,mediaTime(item.origin+from))
                let last=min(CMTimeRangeGetEnd(src.timeRange),mediaTime(item.origin+from+piece))
                guard last>first else {throw Issue("Klip video süresini aşıyor.")}
                let range=CMTimeRange(start:first,end:last)
                let time=mediaTime(shot.duration*step.output)
                let placed=CMTimeRange(start:at,duration:range.duration)
                try track.insertTimeRange(range,of:src,at:at)
                track.scaleTimeRange(placed,toDuration:time)
                if let original=sounds[shot.source],let sound,score.original>0,!shot.muted {
                    let a=max(original.timeRange.start,first)
                    let b=min(CMTimeRangeGetEnd(original.timeRange),last)
                    if b>a {
                        let relative=CMTimeSubtract(a,first).seconds/range.duration.seconds
                        let audioAt=CMTimeAdd(at,mediaTime(time.seconds*relative))
                        let audible=CMTimeRange(start:a,end:b)
                        let audioEnd=hasAudio ? CMTimeRangeGetEnd(sound.timeRange):CMTime.zero
                        if audioEnd.isNumeric && audioEnd<audioAt {
                            sound.insertEmptyTimeRange(CMTimeRange(start:audioEnd,end:audioAt))
                        }
                        try sound.insertTimeRange(audible,of:original,at:audioAt)
                        let stretch=mediaTime(max(1.0/60000,time.seconds*audible.duration.seconds/range.duration.seconds))
                        sound.scaleTimeRange(CMTimeRange(start:audioAt,duration:audible.duration),toDuration:stretch)
                        hasAudio=true
                    }
                }
                segments.append(SourceSegment(time:at.seconds,outputDuration:time.seconds,start:from,length:piece))
                at=CMTimeAdd(at,time)
            }
            let duration=at.seconds-start.seconds
            let flashCues=shot.trace?.flashPositions ?? [0]
            let flashes=MotionTrace.flashes(flashCues,start:start.seconds,duration:duration,last:&lastFlash)
            let shakes=(shot.trace?.shakePositions ?? [0]).map{$0*duration}
            let layer=Layer(start:start.seconds,end:at.seconds,transform:src.preferredTransform,
                            segments:segments,flashTimes:flashes,shakeTimes:shakes,dimFlashes:dimFlashes,
                            shot:shot)
            let range=CMTimeRange(start:start,end:at)
            let tail=j==score.shots.count-1 ? loopImage:nil
            instructions.append(FlowInstruction(range,track.trackID,layer,score,tail))
        }
        let mix=AVMutableAudioMix()
        var params=[AVAudioMixInputParameters]()
        if let sound {
            if hasAudio {
                let p=AVMutableAudioMixInputParameters(track:sound)
                p.setVolume(score.original,at:.zero)
                p.audioTimePitchAlgorithm = .spectral
                params.append(p)
            } else {comp.removeTrack(sound)}
        }
        if let url=score.music,score.backing>0 {
            let music=AVURLAsset(url:url)
            guard let src=music.tracks(withMediaType:.audio).first,
                  let dest=comp.addMutableTrack(withMediaType:.audio,preferredTrackID:kCMPersistentTrackID_Invalid)
                  else {throw Issue("Müzik dosyası açılamadı.")}
            let offset=mediaTime(score.musicStart)
            let duration=min(at,CMTimeSubtract(src.timeRange.duration,offset))
            guard duration.seconds>0 else {throw Issue("Müzik başlangıcını dosyanın içine taşı.")}
            let musicAt=CMTimeAdd(src.timeRange.start,offset)
            try dest.insertTimeRange(CMTimeRange(start:musicAt,duration:duration),of:src,at:.zero)
            let p=AVMutableAudioMixInputParameters(track:dest)
            let envelope=score.musicEnvelope(upTo:duration.seconds)
            if let initial=envelope.first {p.setVolume(initial.level,at:.zero)}
            for i in envelope.indices.dropFirst() {
                let a=envelope[i-1],b=envelope[i]
                let left=mediaTime(a.t),right=min(duration,mediaTime(b.t))
                guard right>left else{continue}
                p.setVolumeRamp(fromStartVolume:a.level,toEndVolume:b.level,timeRange:CMTimeRange(start:left,end:right))
            }
            params.append(p)
        }
        mix.inputParameters=params
        let video=AVMutableVideoComposition()
        video.customVideoCompositorClass=FlowCompositor.self
        video.renderSize=CGSize(width:w,height:h)
        video.frameDuration=CMTime(value:1,timescale:Int32(fps==60 ? 60:30))
        video.instructions=instructions
        return Render(comp:comp,video:video,audio:mix)
    }
 static func paint(_ source:CIImage,_ time:Double,_ layer:Layer,_ s:Score,_ w:CGFloat,_ h:CGFloat,_ tail:CIImage?,_ text:CIImage?)->CIImage{
  let rect=CGRect(x:0,y:0,width:w,height:h)
  let e=source.extent
  let u=CGFloat(max(0,min(1,(time-layer.start)/max(0.01,layer.end-layer.start))))
  let weight=layer.shot.strengthOverride ?? (s.strength*layer.shot.emphasis)
  let a=CGFloat(layer.shot.noEffects ? 0:weight)
  let fx:Set<Int>=a<0.001 ? []:s.fx
  let delta=time-layer.start
  let media=s.media[layer.shot.source]
  let point=layer.sample(time,in:media)
  let envelope=max(0,1-delta/0.21)
  let hit=CGFloat(envelope)*a
  let follow=CGFloat(point.x+layer.shot.offset)
  var zoom:CGFloat=1
  if layer.shot.zoom{zoom+=0.25*max(0,1-CGFloat(delta/0.35))}
  if fx.contains(8){
   let detected=CGFloat(layer.shot.trace?.zoom ?? 0)
   let push=abs(detected)>0.03 ? abs(detected)*(detected>0 ? u:1-u):0.13*u
   zoom+=(push+0.16*hit)*a
  }
  if fx.contains(2){zoom+=0.1*a}
  let scale=max(w/e.width,h/e.height)*zoom
  let blend:CGFloat=u*u*(3-2*u)
  let first=CGFloat(layer.shot.focus),last=CGFloat(layer.shot.pan)
  let focus:CGFloat=s.framing==1 ? 0.5+CGFloat(layer.shot.offset):follow*0.82+(first+(last-first)*blend)*0.18
  let shake=CGFloat(MotionTrace.impulses(layer.shakeTimes,at:delta,falloff:0.21))*a
  let dx=fx.contains(2) ? sin(CGFloat(time)*118)*w*0.04*shake:0
  let x=min(0,max(w-e.width*scale,w/2-focus*e.width*scale+dx))
  let followY=s.framing==1 ? 0.5:point.y
  let y=min(0,max(h-e.height*scale,h/2-CGFloat(followY+layer.shot.focusY)*e.height*scale))
  var im=source.transformed(by:CGAffineTransform(a:scale,b:0,c:0,d:scale,tx:x-e.minX*scale,ty:y-e.minY*scale)).cropped(to:rect)
  if s.framing==2 {
    let fit=min(w/e.width,h/e.height)
    let original=source.transformed(by:CGAffineTransform(a:fit,b:0,c:0,d:fit,tx:w/2-e.midX*fit,ty:h/2-e.midY*fit))
    let blur=im.clampedToExtent().applyingFilter("CIGaussianBlur",parameters:["inputRadius":w*0.038]).cropped(to:rect)
    im=original.composited(over:blur.applyingFilter("CIExposureAdjust",parameters:["inputEV":-0.85]))
  }
  let contrast=[1.32,1.07,1.22,0.92,1.55,1.15,1.36,1.0][s.look]
  let sat=[1.35,1.2,1.18,0.88,0,0.8,0.7,1.0][s.look]
  im=im.applyingFilter("CIColorControls",parameters:["inputContrast":(1+(contrast-1)*s.strength)*s.grade.contrast,"inputSaturation":(1+(sat-1)*s.strength)*s.grade.saturation*s.vibrance,"inputBrightness":(s.look==6 ? -0.12*s.strength:0)-(layer.shot.dim ? 0.12:0)])
  if abs(s.exposure)>0.002 {im=im.applyingFilter("CIExposureAdjust",parameters:["inputEV":s.exposure])}
  if s.clarity>0.01 {im=im.applyingFilter("CISharpenLuminance",parameters:["inputSharpness":s.clarity*0.8])}
  if s.vignette>0.01 {im=im.applyingFilter("CIVignette",parameters:["inputIntensity":s.vignette*1.5,"inputRadius":1.4])}
  if abs(s.grade.warmth+s.temperature)>0.004{
   let shift=CGFloat(s.grade.warmth+s.temperature)
   im=im.applyingFilter("CIColorMatrix",parameters:["inputBiasVector":CIVector(x:shift,y:0,z: -shift,w:0)])
  }
  if fx.contains(7){im=im.applyingFilter("CIComicEffect").applyingFilter("CIPhotoEffectNoir")}
  if fx.contains(5){im=im.applyingFilter("CIBloom",parameters:["inputRadius":w*0.014,"inputIntensity":a*0.7])}
  if fx.contains(1) && hit>0 {im=im.clampedToExtent().applyingFilter("CIMotionBlur",parameters:["inputRadius":w*hit*0.032,"inputAngle":0.15])}
  if fx.contains(3){
   let split=w*(0.002*a+0.024*hit)
   let zero=CIVector(x:0,y:0,z:0,w:0)
   let r=im.applyingFilter("CIColorMatrix",parameters:["inputGVector":zero,"inputBVector":zero]).transformed(by:CGAffineTransform(translationX:split,y:0))
   let other=im.applyingFilter("CIColorMatrix",parameters:["inputRVector":zero])
   im=r.applyingFilter("CIAdditionCompositing",parameters:[kCIInputBackgroundImageKey:other])
  }
  if fx.contains(10) && hit>0 {
   let band=CGRect(x:0,y:h*(0.46+0.3*sin(CGFloat(time)*92)),width:w,height:h*0.12)
   im=im.transformed(by:CGAffineTransform(translationX:w*0.13*hit,y:0)).cropped(to:band).composited(over:im)
  }
  if fx.contains(11){
   im=im.applyingFilter("CILineScreen",parameters:["inputWidth":w/260,"inputSharpness":0.28,"inputAngle":1.57])
  }
  if fx.contains(9) && !layer.dimFlashes && layer.shot.emphasis>0.48 && delta<0.065{im=im.applyingFilter("CIPhotoEffectNoir").applyingFilter("CIColorInvert")}
  if fx.contains(4) && !layer.dimFlashes {
   let pulse=CGFloat(MotionTrace.impulses(layer.flashTimes,at:delta,falloff:0.105))*a
   if pulse>0 {im=im.applyingFilter("CIExposureAdjust",parameters:["inputEV":pulse*2.1])}
  }
  if fx.contains(12) && delta<0.22 {
   let radius=w*CGFloat(delta/0.21)
   let mask=CIFilter(name:"CIRadialGradient",parameters:["inputCenter":CIVector(x:w/2,y:h/2),"inputRadius0":radius,"inputRadius1":radius+w*0.06,"inputColor0":CIColor.white,"inputColor1":CIColor.black])!.outputImage!
   im=im.applyingFilter("CIBlendWithMask",parameters:["inputMaskImage":mask,kCIInputBackgroundImageKey:CIImage(color:.black)])
  }
  if s.transition != 0 && !layer.shot.noEffects {
   let window=min(0.145,(layer.end-layer.start)*0.29)
   let distance=min(delta,layer.end-time)
   let f=max(0,min(1,1-distance/max(0.01,window)))
   let strength=CGFloat(f*f)*a
   if strength>0 {
    if s.transition==1 {im=im.applyingFilter("CIExposureAdjust",parameters:["inputEV":-3.1*strength])}
    if s.transition==2 {im=im.clampedToExtent().applyingFilter("CIGaussianBlur",parameters:["inputRadius":w*0.036*strength]).cropped(to:rect)}
    if s.transition==3 {
     let offset=w*0.18*strength*(delta<window ? 1:-1)
     im=im.clampedToExtent().transformed(by:CGAffineTransform(translationX:offset,y:0))
       .applyingFilter("CIMotionBlur",parameters:["inputRadius":w*0.055*strength,"inputAngle":0]).cropped(to:rect)
    }
   }
  }
  if let tail,layer.end-time<0.24{
   let te=tail.extent,ratio=max(w/tail.extent.width,h/tail.extent.height)
   let first=tail.transformed(by:CGAffineTransform(a:ratio,b:0,c:0,d:ratio,tx:w/2-te.midX*ratio,ty:h/2-te.midY*ratio)).cropped(to:rect)
   let t=max(0,min(1,1-(layer.end-time)/min(0.24,(layer.end-layer.start)*0.45)))
   im=im.applyingFilter("CIDissolveTransition",parameters:["inputTargetImage":first,"inputTime":t])
  }
  if let text {
   let lift=max(0,1-CGFloat(delta/0.095))*h*0.012
   let captionY=s.manualCaptionHeight ?? min(0.80,max(0.16,s.grade.captions+0.09))
   let baseline=max(h*0.025,min(h-text.extent.height,h*CGFloat(captionY)-text.extent.height*0.5-lift))
   im=text.transformed(by:CGAffineTransform(translationX:0,y:baseline)).composited(over:im)
  }
  return im.cropped(to:rect)
 }
}
