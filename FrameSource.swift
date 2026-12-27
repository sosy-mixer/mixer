import Foundation
import CoreImage
import CoreVideo
import AVFoundation
import Vision
import Metal
import ImageIO

let renderSpace=CGColorSpace(name:CGColorSpace.sRGB)!
func timeStamp(_ t:Double)->CMTime {CMTime(seconds:t,preferredTimescale:60000)}
func renderingContext()->CIContext {
    let options:[CIContextOption:Any]=[.cacheIntermediates:false,.workingColorSpace:renderSpace,.outputColorSpace:renderSpace]
    if let device=MTLCreateSystemDefaultDevice() {return CIContext(mtlDevice:device,options:options)}
    return CIContext(options:options)
}
extension CIImage {
    func positioned(_ x:CGFloat,_ y:CGFloat)->CIImage {transformed(by:CGAffineTransform(translationX:x,y:y))}
    func local()->CIImage {positioned(-extent.minX,-extent.minY)}
    func scaled(_ scale:CGFloat,around p:CGPoint)->CIImage {
        positioned(-p.x,-p.y).transformed(by:CGAffineTransform(scaleX:scale,y:scale)).positioned(p.x,p.y)
    }
    func rotated(_ radians:CGFloat,around p:CGPoint)->CIImage {
        positioned(-p.x,-p.y).transformed(by:CGAffineTransform(rotationAngle:radians)).positioned(p.x,p.y)
    }
    func opacity(_ v:Double)->CIImage {
        if v>=0.99999 {return self}
        return applyingFilter("CIColorMatrix",parameters:["inputAVector":CIVector(x:0,y:0,z:0,w:CGFloat(v.clamped(0,1)))])
    }
    func dissolve(_ other:CIImage,_ t:Double)->CIImage {
        if t<=0{return self}
        if t>=1{return other}
        return applyingFilter("CIDissolveTransition",parameters:["inputTargetImage":other,"inputTime":t])
    }
    func softened(_ n:CGFloat)->CIImage {
        n<=0 ? self:clampedToExtent().applyingFilter("CIGaussianBlur",parameters:["inputRadius":n]).cropped(to:extent)
    }
    var midpoint:CGPoint{CGPoint(x:extent.midX,y:extent.midY)}
}
func makeImage(_ width:Int,_ height:Int,_ paint:(CGContext)->Void)throws->CIImage {
    guard width>0,height>0,width<=8192,height<=8192,
          let ctx=CGContext(data:nil,width:width,height:height,bitsPerComponent:8,bytesPerRow:0,space:renderSpace,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)
          else{throw Issue("Graphics memory is full")}
    paint(ctx)
    guard let rendered=ctx.makeImage() else {throw Issue("Cannot draw layer")}
    return CIImage(cgImage:rendered)
}

private struct SourceFrame {
    let image:CIImage
    let time:Double
}
final class SampleStream {
    private let asset:AVURLAsset
    private let track:AVAssetTrack
    private let base:Double
    private let length:Double
    private var reader:AVAssetReader?
    private var output:AVAssetReaderTrackOutput?
    private var prior:SourceFrame?
    private var next:SourceFrame?
    private var ended=false
    private let transform:CGAffineTransform
    init(_ url:URL)throws {
        let a=AVURLAsset(url:url,options:[AVURLAssetPreferPreciseDurationAndTimingKey:true])
        guard let v=a.tracks(withMediaType:.video).first else {throw Issue("Missing video track. Relink source.")}
        asset=a;track=v;base=v.timeRange.start.seconds;length=v.timeRange.duration.seconds
        transform=v.preferredTransform
    }
    deinit {reader?.cancelReading()}
    private func begin(_ time:Double)throws {
        reader?.cancelReading();prior=nil;next=nil;ended=false
        let r=try AVAssetReader(asset:asset)
        let o=AVAssetReaderTrackOutput(track:track,outputSettings:[kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA])
        o.alwaysCopiesSampleData=false
        guard r.canAdd(o) else{throw Issue("Unsupported video pixel format")}
        r.add(o)
        let origin=max(0,time-0.22)
        r.timeRange=CMTimeRange(start:timeStamp(base+origin),duration:timeStamp(max(0.001,length-origin)))
        guard r.startReading() else{throw r.error ?? Issue("Video decoding failed")}
        reader=r;output=o
    }
    private func decode()throws->SourceFrame? {
        while let packet=output?.copyNextSampleBuffer() {
            if af_visible_samples(packet)==0 {continue}
            guard let px=CMSampleBufferGetImageBuffer(packet) else{throw Issue("Missing pixel buffer")}
            let image=orientedFrame(CIImage(cvPixelBuffer:px),transform)
            return SourceFrame(image:image,time:packet.presentationTimeStamp.seconds-base)
        }
        if reader?.status == .failed {throw reader?.error ?? Issue("Source decoding stopped")}
        ended=true;return nil
    }
    func frame(_ time:Double,method:Interpolation)throws->CIImage {
        let requested=time.clamped(0,max(0,length-0.0001))
        if output==nil || requested+0.00001 < (prior?.time ?? 0) || requested>(next?.time ?? prior?.time ?? requested)+0.65 {
            try begin(requested)
        }
        if prior==nil {prior=try decode()}
        if !ended && next==nil {next=try decode()}
        while let b=next,b.time<=requested+0.000001 {
            try Task.checkCancellation()
            prior=b;next=try decode()
        }
        guard let a=prior else {throw Issue("Video has no frame at the requested time")}
        guard let b=next,method != .sample,b.time>a.time else{return a.image}
        let mix=((requested-a.time)/(b.time-a.time)).clamped(0,1)
        if mix<0.001{return a.image}
        if method == .blend {return a.image.dissolve(b.image,mix)}
        return try MotionWarp.between(a.image,b.image,mix)
    }
}
enum MotionWarp {
    // R/G are signed pixel vectors from Vision, not normalized color samples.
    // Convert displacements to CI's inverse sampling convention for both frames.
    static func vector(_ from:CIImage,_ to:CIImage)throws -> CIImage {
        let request=VNGenerateOpticalFlowRequest(targetedCIImage:to,options:[:])
        request.computationAccuracy = .high
        request.outputPixelFormat=kCVPixelFormatType_TwoComponent32Float
        try VNImageRequestHandler(ciImage:from,options:[:]).perform([request])
        guard let flow=request.results?.first as? VNPixelBufferObservation else {throw Issue("Optical Flow unavailable on this device")}
        let field=CIImage(cvPixelBuffer:flow.pixelBuffer,options:[.colorSpace:NSNull()])
        guard field.extent.width>0,field.extent.height>0 else{throw Issue("Invalid motion field")}
        let x=from.extent.width/field.extent.width,y=from.extent.height/field.extent.height
        let resized=field.transformed(by:CGAffineTransform(scaleX:x,y:y))
        return resized.applyingFilter("CIColorMatrix",parameters:[
            "inputRVector":CIVector(x:x/256,y:0,z:0,w:0),"inputGVector":CIVector(x:0,y:-y/256,z:0,w:0),
            "inputBiasVector":CIVector(x:0.5,y:0.5,z:0,w:0)])
    }
    static func between(_ a:CIImage,_ b:CIImage,_ u:Double)throws->CIImage {
        guard MTLCreateSystemDefaultDevice() != nil else{throw Issue("Optical Flow requires Metal and Vision")}
        func warp(_ current:CIImage,_ target:CIImage,_ fraction:Double)throws->CIImage {
            let f=try vector(current,target)
            return current.clampedToExtent().applyingFilter("CIDisplacementDistortion",parameters:[
                "inputDisplacementImage":f,"inputScale":-256*fraction]).cropped(to:current.extent)
        }
        let from=try warp(a,b,u),to=try warp(b,a,1-u)
        return from.dissolve(to,u)
    }
    static func subject(_ image:CIImage)throws->CIImage {
        let handler=VNImageRequestHandler(ciImage:image,options:[:])
        let req=VNGenerateForegroundInstanceMaskRequest()
        try handler.perform([req])
        guard let result=req.results?.first as? VNInstanceMaskObservation,!result.allInstances.isEmpty else{throw Issue("No foreground subject found in this frame")}
        let b=try result.generateScaledMaskForImage(forInstances:result.allInstances,from:handler)
        return CIImage(cvPixelBuffer:b,options:[.colorSpace:NSNull()])
    }
}
final class FrameBank {
    let p:MovieProject
    let depot:Depot
    let proxies:Bool
    // The current frame, a transition handle, a trail and the loop preview may
    // refer to different sources at the same time, including on overlay tracks.
    private struct StreamKey:Hashable {
        let clip:UUID
        let role:UUID?
    }
    private var streams=[StreamKey:SampleStream]()
    private var images=[StreamKey:CIImage]()
    private var used=Set<StreamKey>()
    init(project:MovieProject,depot:Depot,proxies:Bool) {p=project;self.depot=depot;self.proxies=proxies}
    func endFrame() {
        streams=streams.filter{used.contains($0.key)}
        images=images.filter{used.contains($0.key)}
        used.removeAll(keepingCapacity:true)
    }
    func fetch(_ c:Clip,time:Double,token:UUID?=nil,exact:Bool=false)throws->CIImage {
        guard let m=p.source(c.asset) else{throw Issue("Missing asset")}
        let key=StreamKey(clip:c.id,role:token)
        used.insert(key)
        let original=depot.original(p.id,m)
        if m.kind == .photo {
            if let image=images[key] {return image}
            guard let image=CIImage(contentsOf:original,options:[.applyOrientationProperty:true]) else{throw Issue("Cannot read photo")}
            let local=image.local();images[key]=local
            return local
        }
        if streams[key]==nil {
            let proxy=depot.scratch(p.id,m,"proxy.mp4")
            let selected=proxies && FileManager.default.fileExists(atPath:proxy.path) ? proxy:original
            streams[key]=try SampleStream(selected)
        }
        guard let reader=streams[key] else{throw Issue("Track missing")}
        return try reader.frame(time,method:exact ? .sample:c.interpolation)
    }
}
