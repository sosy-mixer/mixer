import Foundation
import CoreImage
import CoreGraphics
import AVFoundation
import Vision
import ImageIO
import UniformTypeIdentifiers
import CoreTransferable

struct PickedAsset:Transferable {
    var file:URL
    var kind:Kind
    var originalLabel:String
    static func local(_ url:URL,as kind:Kind)throws->PickedAsset {
        let temp=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension(url.pathExtension)
        try FileManager.default.copyItem(at:url,to:temp)
        return PickedAsset(file:temp,kind:kind,originalLabel:url.lastPathComponent)
    }
    static var transferRepresentation:some TransferRepresentation {
        FileRepresentation(importedContentType:.movie){f in try local(f.file,as:.video)}
        FileRepresentation(importedContentType:.image){f in try local(f.file,as:.photo)}
    }
}
struct Imported {
    var asset:Source
    var analysis:Footage?
}
struct MediaIO {
    let depot:Depot
    let project:UUID
    func scan(_ item:Source,fresh:Bool=false,progress:(ScanPulse)->Void)throws->Footage {
        try depot.prepare(project)
        let cache=depot.scratch(project,item,"frames-v2")
        let source=depot.original(project,item)
        guard FileManager.default.fileExists(atPath:source.path) else{throw Issue("Relink "+item.label)}
        if !fresh,let bytes=try? Data(contentsOf:cache,options:.mappedIfSafe),
           var result=try? JSONDecoder().decode(Footage.self,from:bytes),
           result.expected==result.count,result.count>0,result.url.lastPathComponent==item.name {
            result.url=source
            progress(ScanPulse(title:item.label,current:result.count,expected:result.expected,cuts:result.cuts.count,flashes:result.flashes,beats:result.beats.count))
            return result
        }
        let result=try FrameScan.analyze(source,label:item.label,progress:progress)
        try Task.checkCancellation()
        if result.count<=65000 {
            let encoder=JSONEncoder()
            if let data=try? encoder.encode(result){try? data.write(to:cache,options:.atomic)}
        }
        return result
    }
    func ingest(_ original:URL,_ kind:Kind,label:String?=nil,analyze:Bool=true,progress:(ScanPulse)->Void)throws->Imported {
        let did=original.startAccessingSecurityScopedResource()
        defer{if did{original.stopAccessingSecurityScopedResource()}}
        let url=try depot.copy(original,project:project)
        var accepted=false
        var m=Source(kind:kind,label:String((label ?? original.lastPathComponent).prefix(180)),name:url.lastPathComponent)
        defer{if !accepted {discard(m)}}
        try Task.checkCancellation()
        var analysis:Footage?
        switch kind {
        case .audio,.video,.reference:
            let asset=AVURLAsset(url:url,options:[AVURLAssetPreferPreciseDurationAndTimingKey:true])
            let video=asset.tracks(withMediaType:.video).first
            let audio=asset.tracks(withMediaType:.audio).first
            guard let track=(kind == .audio ? audio:video) else{throw Issue(kind == .audio ? L("Ses kanalı okunamadı. MP3, M4A, WAV veya sesli bir video seç.","No readable audio. Choose an MP3, M4A, WAV or video with sound."):L("Video okunamadı. MP4 veya MOV seç. Müzik için Ses ekle’yi kullan.","Cannot read video. Choose MP4 or MOV. Use Add audio for music."))}
            let t=track.timeRange
            guard t.duration.seconds.isFinite,t.duration.seconds>0,t.duration.seconds<=86400,t.start.seconds.isFinite else{throw Issue("Invalid media length")}
            m.firstPTS=t.start.seconds;m.duration=t.duration.seconds;m.sound=audio != nil
            if let video,kind != .audio {
                let rect=CGRect(origin:.zero,size:video.naturalSize).applying(video.preferredTransform).standardized
                m.pixelsX=Int(rect.width);m.pixelsY=Int(rect.height)
                guard m.pixelsX>0 && m.pixelsY>0 else{throw Issue("Invalid video dimensions")}
                if analyze {analysis=try scan(m,progress:progress)}
            }
            if m.sound && kind != .reference {
                guard (try depot.capacity(project))>Int64(m.duration*Double(mixRate)*8) else{throw Issue("Insufficient PCM storage")}
                _=try PCMStore.cache(&m,in:project,depot:depot,measure:true)
            }
        case .photo:
            guard let image=CIImage(contentsOf:url,options:[.applyOrientationProperty:true]),image.extent.width>0,image.extent.height>0 else{throw Issue("Unsupported image")}
            m.pixelsX=Int(image.extent.width);m.pixelsY=Int(image.extent.height);m.duration=3
        case .font:m.label=try TypeCatalog.register(url)
        case .cube:_=try CubeLUT(file:url)
        case .captions:break
        }
        try Task.checkCancellation()
        accepted=true
        return Imported(asset:m,analysis:analysis)
    }
    func discard(_ asset:Source){
        try? FileManager.default.removeItem(at:depot.original(project,asset))
        for ext in ["pcm","frames-v2","proxy.mp4","vocals"] {try? FileManager.default.removeItem(at:depot.scratch(project,asset,ext))}
    }
    func proxy(_ source:Source)async throws->URL {
        let original=depot.original(project,source)
        guard source.kind == .video else{throw Issue("Choose a video")}
        let asset=AVURLAsset(url:original)
        let path=depot.scratch(project,source,"proxy.mp4")
        if FileManager.default.fileExists(atPath:path.path) {return path}
        let stage=depot.temp(project).appendingPathComponent(UUID().uuidString+".mp4")
        defer{try? FileManager.default.removeItem(at:stage)}
        guard let worker=AVAssetExportSession(asset:asset,presetName:AVAssetExportPreset1280x720) else{throw Issue("Proxy encoder not available")}
        try await worker.export(to:stage,as:.mp4)
        try Task.checkCancellation()
        let result=AVURLAsset(url:stage)
        guard let channel=result.tracks(withMediaType:.video).first,abs(channel.timeRange.duration.seconds-source.duration)<0.15 else{throw Issue("Proxy duration mismatch")}
        try FileManager.default.moveItem(at:stage,to:path)
        return path
    }
    static func inspectFrame(_ url:URL,seconds:Double,limit:Int,exact:Bool=false)async throws->CGImage {
        if let kind=UTType(filenameExtension:url.pathExtension),kind.conforms(to:.image),
           let input=CGImageSourceCreateWithURL(url as CFURL,nil) {
            let opts:[CFString:Any]=[kCGImageSourceCreateThumbnailFromImageAlways:true,
                                     kCGImageSourceCreateThumbnailWithTransform:true,
                                     kCGImageSourceThumbnailMaxPixelSize:limit]
            if let result=CGImageSourceCreateThumbnailAtIndex(input,0,opts as CFDictionary){return result}
        }
        let generator=AVAssetImageGenerator(asset:AVURLAsset(url:url))
        generator.appliesPreferredTrackTransform=true
        generator.maximumSize=CGSize(width:limit,height:limit)
        if exact {generator.requestedTimeToleranceAfter = .zero;generator.requestedTimeToleranceBefore = .zero}
        let (image,_)=try await generator.image(at:timeStamp(max(0,seconds)))
        return image
    }
    // Re-track the actual user-defined rectangle in presentation order.
    func follow(clip:Clip,media:Source,fps:Int,roi:CGRect,progress:(Double)->Void)throws->([Key],[Key]) {
        guard media.kind == .video,roi.width>0.02,roi.height>0.02 else{throw Issue("Select an object in a video")}
        let stream=try SampleStream(depot.original(project,media))
        let handler=VNSequenceRequestHandler()
        let req=VNTrackObjectRequest(detectedObjectObservation:VNDetectedObjectObservation(boundingBox:roi))
        req.trackingLevel = .accurate
        var xs=[Key(0,roi.midX)],ys=[Key(0,roi.midY)]
        var lost=0
        for i in 0..<clip.frames {
            try Task.checkCancellation()
            try autoreleasepool {
                let t=clip.videoTime(clip.start+i)
                let img=try stream.frame(t,method:.sample)
                let ratio=min(1,520.0/max(img.extent.width,img.extent.height))
                let small=img.transformed(by:CGAffineTransform(scaleX:ratio,y:ratio))
                try handler.perform([req],on:small)
                guard let hit=req.results?.first as? VNDetectedObjectObservation,hit.confidence>=0.35 else{
                    lost+=1;if lost>max(4,fps/3) {throw Issue("Tracking lost. Trim the shot or select a clearer object.")};return
                }
                lost=0;req.inputObservation=hit
                let u=Double(i)/Double(clip.frames)
                if i>0 {
                    xs.append(Key(u,Double(hit.boundingBox.midX).clamped(0,1)))
                    ys.append(Key(u,Double(hit.boundingBox.midY).clamped(0,1)))
                }
            }
            if i%4==0 {progress(Double(i+1)/Double(clip.frames))}
        }
        guard xs.count>1 else{throw Issue("Object track unavailable")}
        return (xs,ys)
    }
}
