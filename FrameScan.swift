import Foundation
#if canImport(AVFoundation)
import CoreImage
import CoreMedia
import CoreVideo
import CoreGraphics
import AVFoundation
import Vision
#endif

struct ScanPulse: Sendable {
    var title = ""
    var current = 0
    var expected = 0
    var cuts = 0
    var flashes = 0
    var beats = 0
    var fraction: Double { expected > 0 ? Double(current)/Double(expected) : 0 }
}

struct SamplePoint {
    let t: Double
    let m: AFMetrics
    let cut: Bool
    var x: Double
    var y: Double
    let boxHeight: Double
    let textY: Double?
    let saliencyOK: Bool
    let textOK: Bool
    var textArea=0.0
    var textLines=0
    var volume=0.0
    var confidence=0.0
    var faceHeight=0.0
    var followed=false
    var value: Double {
        let light = min(m.luma,1-m.luma)*2
        let edges = min(1,m.sharpness*9)
        return light*0.23 + edges*0.24 + min(1,m.contrast*4)*0.22 + m.energy*0.31
    }
}

struct Footage: Codable {
    var url: URL
    let origin: Double
    let length: Double
    let expected: Int
    let points: [SamplePoint]
    let beats: [Double]
    let cuts: [Double]
    let visionFrames: Int
    let textFrames: Int
    let detectedText: Int
    let flashes: Int
    let zooms: Int
    let shakes: Int
    let blur: Int
    let glow: Int
    let beatMatches: Int
    let contrast: Double
    let color: Double
    let warmth: Double
    let energy: Double
    var accents=[Double]()
    var hasSound=false
    var pace: Double { length/Double(cuts.count+1) }
    var count: Int { points.count }
    func point(_ t: Double) -> SamplePoint {points[pointIndex(t)]}
    func pointIndex(_ t:Double)->Int {
        var lo=0,hi=points.count
        while lo < hi {
            let mid=(lo+hi)/2
            if points[mid].t <= t {lo=mid+1} else {hi=mid}
        }
        return max(0,lo-1)
    }
}


#if canImport(AVFoundation)
func orientedFrame(_ image: CIImage, _ t: CGAffineTransform) -> CIImage {
    // The video track matrix uses a top-left origin. Core Image uses the bottom left.
    let matrix = CGAffineTransform(a:t.a,b: -t.b,c: -t.c,d:t.d,tx:0,ty:0)
    let r=image.transformed(by:matrix)
    return r.transformed(by:CGAffineTransform(translationX: -r.extent.minX,y: -r.extent.minY))
}

enum FrameScan {
    typealias Signal = (ScanPulse) -> Void

    static func count(_ asset: AVAsset, _ track: AVAssetTrack) throws -> Int {
        let reader=try AVAssetReader(asset:asset)
        let out=AVAssetReaderTrackOutput(track:track,outputSettings:nil)
        out.alwaysCopiesSampleData=false
        guard reader.canAdd(out) else {throw Issue("Video kareleri sayılamadı.")}
        reader.add(out)
        guard reader.startReading() else {throw reader.error ?? Issue("Video açılamadı.")}
        defer {if reader.status == .reading {reader.cancelReading()}}
        var n=0
        while let packet=out.copyNextSampleBuffer() {
            try Task.checkCancellation()
            n += Int(af_visible_samples(packet))
        }
        guard reader.status == .completed, n > 0 else {throw reader.error ?? Issue("Kare sayımı yarıda kaldı.")}
        return n
    }

    static func analyze(_ url:URL, label:String, progress:Signal) throws -> Footage {
        let asset=AVURLAsset(url:url,options:[AVURLAssetPreferPreciseDurationAndTimingKey:true])
        guard let track=asset.tracks(withMediaType:.video).first else {throw Issue("Video kanalı bulunamadı.")}
        let start=track.timeRange.start.seconds, duration=track.timeRange.duration.seconds
        guard start.isFinite,duration.isFinite,duration>=0.18 else {throw Issue("En az 0,18 saniyelik geçerli bir video seç.")}
        progress(ScanPulse(title:label+" · Kareler sayılıyor"))
        let expected=try count(asset,track)
        let budget=min(420_000,Int(ProcessInfo.processInfo.physicalMemory/12000))
        guard expected<=budget else{throw Issue("Analysis memory limit. Split the input into shorter videos.")}
        try Task.checkCancellation()
        var pulse=ScanPulse(title:label,current:0,expected:expected)
        progress(pulse)
        let transform=track.preferredTransform
        let natural=CGRect(origin:.zero,size:track.naturalSize).applying(transform).standardized.size
        guard natural.width>0,natural.height>0 else {throw Issue("Geçersiz video boyutu.")}
        let scale=192/max(natural.width,natural.height)
        let w=max(24,min(192,Int((natural.width*scale).rounded())))
        let h=max(24,min(192,Int((natural.height*scale).rounded())))
        let reader=try AVAssetReader(asset:asset)
        let settings:[String:Any]=[kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA]
        let out=AVAssetReaderTrackOutput(track:track,outputSettings:settings)
        out.alwaysCopiesSampleData=false
        guard reader.canAdd(out) else {throw Issue("Video kodlaması desteklenmiyor.")}
        reader.add(out)
        guard reader.startReading() else {throw reader.error ?? Issue("Kod çözücü başlatılamadı.")}
        defer {if reader.status == .reading {reader.cancelReading()}}
        let ci=CIContext(options:[.cacheIntermediates:false])
        let space=CGColorSpaceCreateDeviceRGB()
        var pixels=[UInt8](repeating:0,count:w*h*4)
        var gray=[UInt8](repeating:0,count:w*h), prev=gray
        var points=[SamplePoint](), cuts=[Double]()
        points.reserveCapacity(min(100_000,expected))
        var visionFrames=0, textFrames=0, captions=0, zooms=0, shakes=0, blur=0, glow=0
        var contrast=0.0,color=0.0,warmth=0.0,energy=0.0
        var lastUpdate=ProcessInfo.processInfo.systemUptime
        var tracker:VNTrackObjectRequest?
        var sequence=VNSequenceRequestHandler()
        var trackingFace=false
        var prevShake=0.0, flashAt = -1.0, preFlashLight=0.0
        while let packet=out.copyNextSampleBuffer() {
            try Task.checkCancellation()
            #if os(iOS)
            if points.count%90==0 && ProcessInfo.processInfo.thermalState == .critical {throw Issue("Device too hot. Resume analysis after cooling.")}
            #endif
            let shown=Int(af_visible_samples(packet))
            if shown==0 {continue}
            try autoreleasepool {
                guard shown==1,let buffer=CMSampleBufferGetImageBuffer(packet) else {
                    throw Issue("Görüntü verisi eksik. Analiz durduruldu.")
                }
                let pts=CMSampleBufferGetPresentationTimeStamp(packet).seconds-start
                guard pts.isFinite,pts >= (points.last?.t ?? -1)-0.0001 else {
                    throw Issue("Karelerin zaman sırası okunamadı.")
                }
                let time=max(0,pts), prevPoint=points.last
                let input=orientedFrame(CIImage(cvPixelBuffer:buffer),transform)
                let sx=CGFloat(w)/input.extent.width,sy=CGFloat(h)/input.extent.height
                let preview=input.transformed(by:CGAffineTransform(scaleX:sx,y:sy))
                let bounds=CGRect(x:0,y:0,width:CGFloat(w),height:CGFloat(h))
                pixels.withUnsafeMutableBytes { bytes in
                    ci.render(preview,toBitmap:bytes.baseAddress!,rowBytes:w*4,bounds:bounds,format:.BGRA8,colorSpace:space)
                }
                let met:AFMetrics=pixels.withUnsafeBufferPointer { pix in
                    gray.withUnsafeMutableBufferPointer { dst in
                        prev.withUnsafeBufferPointer { old in
                            af_measure(pix.baseAddress,Int32(w),Int32(h),Int32(w*4),dst.baseAddress,
                                       prevPoint==nil ? nil:old.baseAddress,prevPoint?.m.luma ?? 0)
                        }
                    }
                }
                swap(&prev,&gray)
                // Geometry uses every decoded image, including identical and adjacent frames.
                let attention=VNGenerateAttentionBasedSaliencyImageRequest()
                let words=VNDetectTextRectanglesRequest()
                words.reportCharacterBoxes=false
                let handler=VNImageRequestHandler(ciImage:preview,options:[:])
                var visionOK=false, textOK=false
                do {try handler.perform([attention,words]);visionOK=true;textOK=true}
                catch {
                    // Older devices may not support both requests together.
                    do {try handler.perform([attention]);visionOK=true} catch {}
                    do {try handler.perform([words]);textOK=true} catch {}
                }
                if visionOK {visionFrames+=1}
                if textOK {textFrames+=1}
                let map=attention.results?.first as? VNSaliencyImageObservation
                let subject=map?.salientObjects?.max(by:{$0.confidence<$1.confidence})
                var region=subject?.boundingBox
                var following=false
                if met.cut != 0 || points.count%15==0 {
                    tracker=nil;trackingFace=false
                    sequence=VNSequenceRequestHandler()
                }
                if let current=tracker {
                    do {
                        try sequence.perform([current],on:preview)
                        if let obj=current.results?.first as? VNDetectedObjectObservation,obj.confidence>0.42 {
                            region=obj.boundingBox;following=true;current.inputObservation=obj
                        }else{tracker=nil;trackingFace=false}
                    }catch{tracker=nil;trackingFace=false}
                }
                if tracker==nil {
                    let faces=VNDetectFaceRectanglesRequest()
                    if (try? handler.perform([faces])) != nil,
                       let face=faces.results?.max(by:{$0.boundingBox.width<$1.boundingBox.width}) {
                        region=face.boundingBox;trackingFace=true
                    }
                    if let focus=region,focus.width>0.035,focus.height>0.035,
                       focus.width<0.97,focus.height<0.97 {
                        let tr=VNTrackObjectRequest(detectedObjectObservation:VNDetectedObjectObservation(boundingBox:focus))
                        tr.trackingLevel = .fast;tracker=tr
                    }
                }
                let rects=words.results ?? []
                let title=rects.max(by:{$0.boundingBox.width<$1.boundingBox.width})?.boundingBox
                let ty=title.map {Double($0.midY)}
                if ty != nil {captions+=1}
                var cx=region.map{Double($0.midX)} ?? met.attentionX
                var cy=region.map{Double($0.midY)} ?? met.attentionY
                let box=region.map{Double($0.height)} ?? 0
                let hard=af_accept_cut(met,time,duration,cuts.last ?? 0,flashAt,preFlashLight) != 0
                if hard {cuts.append(time)}
                if met.flash != 0 {
                    flashAt=time;preFlashLight=prevPoint?.m.luma ?? 0
                    pulse.flashes+=1
                }
                if let last=prevPoint,!hard {
                    let dt=max(0,time-last.t)
                    let blend=min(1,max(0.035,1-exp(-dt*9.5)))
                    // Suppress small crop oscillations, hold through a strobe, limit pan speed.
                    let budget=max(0.005,dt*0.96)
                    func stable(_ prior:Double,_ goal:Double)->Double{
                        let d=goal-prior
                        if met.flash != 0 || abs(d)<0.019 {return prior}
                        return min(1,max(0,prior+min(budget,max(-budget,d*blend))))
                    }
                    cx=stable(last.x,cx);cy=stable(last.y,cy)
                    if abs(met.zoom)>0.035 || (box>0 && last.boxHeight>0 && abs(box-last.boxHeight)>0.065) {zooms+=1}
                    if last.m.dx*met.dx < -0.00022 || last.m.dy*met.dy < -0.00022 {
                        if time-prevShake>0.09 {shakes+=1;prevShake=time}
                    }
                    if met.sharpness<last.m.sharpness*0.68 && met.energy>0.22 {blur+=1}
                }
                if met.highlights>0.07 && met.highlights<0.65 && met.sharpness<0.09 {glow+=1}
                contrast+=met.contrast;color+=met.saturation;warmth+=met.warmth;energy+=met.energy
                var point=SamplePoint(t:time,m:met,cut:hard,x:cx,y:cy,boxHeight:box,textY:ty,saliencyOK:visionOK,textOK:textOK)
                point.followed=following;point.faceHeight=trackingFace ? box:0
                point.textLines=rects.count
                point.textArea=min(1,rects.reduce(0.0){$0+Double($1.boundingBox.width*$1.boundingBox.height)})
                point.confidence=Double(subject?.confidence ?? 0)
                points.append(point)
            }
            let now=ProcessInfo.processInfo.systemUptime
            if now-lastUpdate>=0.085 || points.count==expected {
                pulse.current=points.count;pulse.cuts=cuts.count;progress(pulse);lastUpdate=now
            }
        }
        guard reader.status == .completed else {throw reader.error ?? Issue("Video çözümlemesi yarıda kaldı.")}
        guard !points.isEmpty,points.count==expected else {
            throw Issue("Beklenen \(expected) kareden \(points.count) tanesi işlendi. Eksik kurguyu kaydetmedim.")
        }
        try Task.checkCancellation()
        pulse.title=label+" · Ses analizi";progress(pulse)
        let audio=try AudioPulse.analyze(url,origin:start)
        let beats=audio.beats
        var audioCursor=0
        for i in points.indices {
            if i%512==0 {try Task.checkCancellation()}
            let pt=points[i].t
            points[i].volume=audio.level(around:pt,cursor:&audioCursor)
        }
        var near=0,j=0
        for t in cuts {
            while j<beats.count && beats[j]<t-0.08 {j+=1}
            if j<beats.count && abs(beats[j]-t)<=0.08 {near+=1}
        }
        pulse.beats=beats.count;progress(pulse)
        let n=Double(points.count)
        return Footage(url:url,origin:start,length:duration,expected:expected,points:points,beats:beats,cuts:cuts,
                       visionFrames:visionFrames,textFrames:textFrames,detectedText:captions,flashes:pulse.flashes,
                       zooms:zooms,shakes:shakes,blur:blur,glow:glow,beatMatches:near,
                       contrast:contrast/n,color:color/n,warmth:warmth/n,energy:energy/n,
                       accents:audio.accents,hasSound:!audio.windows.isEmpty)
    }
}

#endif

// Stable typed fields keep the cache independent of C padding, word size and OS.
extension SamplePoint:Codable {
    func encode(to encoder:Encoder)throws {
        var c=encoder.unkeyedContainer()
        try c.encode(t)
        try c.encode(x)
        try c.encode(y)
        try c.encode(boxHeight)
        try c.encode(textY)
        try c.encode(saliencyOK)
        try c.encode(textOK)
        try c.encode(cut)
        try c.encode(textArea)
        try c.encode(textLines)
        try c.encode(volume)
        try c.encode(confidence)
        try c.encode(faceHeight);try c.encode(followed)
        try c.encode(m.luma)
        try c.encode(m.contrast)
        try c.encode(m.saturation)
        try c.encode(m.warmth)
        try c.encode(m.energy)
        try c.encode(m.sharpness)
        try c.encode(m.highlights)
        try c.encode(m.dx)
        try c.encode(m.dy)
        try c.encode(m.zoom)
        try c.encode(m.difference)
        try c.encode(m.residual)
        try c.encode(m.attentionX)
        try c.encode(m.attentionY)
        try c.encode(m.attentionWeight)
        try c.encode(m.detailArea)
        try c.encode(m.cut);try c.encode(m.flash);try c.encode(m.signature)
    }
    init(from decoder:Decoder)throws {
        var c=try decoder.unkeyedContainer()
        t=try c.decode(Double.self)
        x=try c.decode(Double.self)
        y=try c.decode(Double.self)
        boxHeight=try c.decode(Double.self)
        textY=try c.decode(Double?.self)
        saliencyOK=try c.decode(Bool.self)
        textOK=try c.decode(Bool.self)
        cut=try c.decode(Bool.self)
        textArea=try c.decode(Double.self)
        textLines=try c.decode(Int.self)
        volume=try c.decode(Double.self)
        confidence=try c.decode(Double.self)
        faceHeight=try c.decode(Double.self);followed=try c.decode(Bool.self)
        var a=AFMetrics()
        a.luma=try c.decode(Double.self)
        a.contrast=try c.decode(Double.self)
        a.saturation=try c.decode(Double.self)
        a.warmth=try c.decode(Double.self)
        a.energy=try c.decode(Double.self)
        a.sharpness=try c.decode(Double.self)
        a.highlights=try c.decode(Double.self)
        a.dx=try c.decode(Double.self)
        a.dy=try c.decode(Double.self)
        a.zoom=try c.decode(Double.self)
        a.difference=try c.decode(Double.self)
        a.residual=try c.decode(Double.self)
        a.attentionX=try c.decode(Double.self)
        a.attentionY=try c.decode(Double.self)
        a.attentionWeight=try c.decode(Double.self)
        a.detailArea=try c.decode(Double.self)
        a.cut=try c.decode(Int32.self);a.flash=try c.decode(Int32.self)
        a.signature=try c.decode(UInt64.self)
        m=a
    }
}
