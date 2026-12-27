import Foundation
import CoreVideo
import AVFoundation
import CoreGraphics
import CoreImage

@main enum EndToEnd {
    static func fixture(_ url:URL)async throws {
        let writer=try AVAssetWriter(outputURL:url,fileType:.mov)
        let settings:[String:Any]=[AVVideoCodecKey:AVVideoCodecType.h264,AVVideoWidthKey:192,AVVideoHeightKey:128,
                                    AVVideoCompressionPropertiesKey:[AVVideoAllowFrameReorderingKey:false]]
        let input=AVAssetWriterInput(mediaType:.video,outputSettings:settings)
        let props:[String:Any]=[kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA,
                                kCVPixelBufferWidthKey as String:192,kCVPixelBufferHeightKey as String:128]
        let adaptor=AVAssetWriterInputPixelBufferAdaptor(assetWriterInput:input,sourcePixelBufferAttributes:props)
        input.mediaTimeScale=600
        writer.add(input)
        guard writer.startWriting() else {throw writer.error ?? Issue("start")}
        writer.startSession(atSourceTime:.zero)
        var pts=[Double](),tick:Int64=0
        for j in 0..<120 {
            while !input.isReadyForMoreMediaData {
                if writer.status == .failed {throw writer.error ?? Issue("writer")}
                try await Task.sleep(nanoseconds:1_000_000)
            }
            var buffer:CVPixelBuffer?
            guard let pool=adaptor.pixelBufferPool,
                  CVPixelBufferPoolCreatePixelBuffer(nil,pool,&buffer)==kCVReturnSuccess,let pixel=buffer else{throw Issue("pool")}
            CVPixelBufferLockBaseAddress(pixel,[])
            let ptr=CVPixelBufferGetBaseAddress(pixel)!.assumingMemoryBound(to:UInt8.self)
            let pitch=CVPixelBufferGetBytesPerRow(pixel)
            for y in 0..<128 {
                for x in 0..<192 {
                    let k=y*pitch+x*4
                    let shade=UInt8((x*3+y+j*5)%229+10)
                    ptr[k]=shade;ptr[k+1]=UInt8((x+j*4)%210+20);ptr[k+2]=UInt8((y+j*3)%208+14);ptr[k+3]=255
                }
            }
            CVPixelBufferUnlockBaseAddress(pixel,[])
            let time=CMTime(value:tick,timescale:600)
            guard adaptor.append(pixel,withPresentationTime:time) else {throw writer.error ?? Issue("append")}
            pts.append(time.seconds)
            tick += 20
        }
        input.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed else{throw writer.error ?? Issue("finish")}
    }
    // Isolated measurement pulses only. No soundtrack or third-party media.
    static func audio(_ url:URL)throws {
        let fmt=AVAudioFormat(standardFormatWithSampleRate:Double(mixRate),channels:2)!
        let file=try AVAudioFile(forWriting:url,settings:fmt.settings)
        let buf=AVAudioPCMBuffer(pcmFormat:fmt,frameCapacity:AVAudioFrameCount(4*mixRate))!
        buf.frameLength=buf.frameCapacity
        for i in 0..<(4*mixRate) {
            let u=i%24000
            let value:Float=u>=4800 && u<6240 ? Float(0.45*sin(Double(u-4800)*0.012)):0.002
            buf.floatChannelData![0][i]=value;buf.floatChannelData![1][i]=value
        }
        try file.write(from:buf)
    }
    static func main() async {
        do {try await exercise()}catch{
            print("ERROR: \(error.localizedDescription) • \(error)")
            exit(1)
        }
    }
    static func exercise() async throws {
        let tmp=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let depot=Depot(root:tmp.appendingPathComponent("source"),cache:tmp.appendingPathComponent("cache"))
        defer{try? FileManager.default.removeItem(at:tmp)}
        var p=MovieProject(name:"Encoder integration")
        try depot.prepare(p.id)
        #if !SOSY_SMOKE
        var pixelFailure:Error?
        do{try PixelChecks.run(tmp)}catch{print("Pixel checks failed: "+error.localizedDescription);pixelFailure=error}
        #endif
        let source=Source(kind:.video,label:"Chart",name:UUID().uuidString+".mov",duration:4)
        var track=Source(kind:.audio,label:"Measurement",name:UUID().uuidString+".caf",duration:4,sound:true)
        let url=depot.original(p.id,source)
        try await fixture(url);try audio(depot.original(p.id,track))
        #if !SOSY_SMOKE
        try MoreExportChecks.frames(url,context:renderingContext())
        #endif
        _=try PCMStore.cache(&track,in:p.id,depot:depot,measure:true)
        guard track.peak>0.2,track.beats.count>=4,!track.bass.isEmpty else{throw Issue("Audio analysis failed")}
        print("PASS PCM import: \(track.beats.count) onsets • \(track.bass.count) bass peaks • \(track.bpm) BPM")
        var progress=0
        let scan=try FrameScan.analyze(url,label:"Motion fixture"){q in progress=max(progress,q.current)}
        guard progress==120,scan.count==120 else{throw Issue("Missing source frames")}
        p.sources=[source,track]
        _=try p.place(source.id)
        _=try p.place(track.id)
        let scans=[source.id:scan]
        let report=try Montage.generate(p,inputs:scans,style:.velocity,seconds:3)
        let plan=Plan(instruction:"Velocity",generate:true,style:.velocity)
        try p.apply(plan,selected:[],edits:report)
        try p.check()
        let video=p.ordered(p.lanes[0].id)
        guard let first=video.first else{throw Issue("No candidate footage")}
        print("PASS \(progress) frames, \(p.options.count) proposals, \(video.count) selected clips")
        let audioID=p.clips.first(where:{$0.asset==track.id})!.id
        let cap=min(33,p.ordered(p.lanes[0].id).last!.end)
        p.clips=p.clips.compactMap{c in
            if c.start>=cap {return nil}
            return c.end>cap ? c.cropped(c.start,cap):c
        }
        try p.change(audioID){c in c.sound.fadeIn=0.02;c.sound.bands[2]=3;c.sound.bass=0.4;c.sound.compressor=0.5;c.sound.ceiling = -1;c.sound.normalize=true}
        var extra=first.cropped(0,min(first.end,cap))
        extra.id=UUID();extra.lane=p.room(.picture,start:0,end:cap,new:true)
        extra.set("scale",0.34);extra.mask = .circle;extra.fit=true;extra.set("x",0.23)
        p.clips.append(extra)
        var fx=Clip(lane:p.room(.effect,start:0,end:cap),start:0,frames:cap)
        fx.set("vignette",0.5);fx.set("hue",0.18)
        p.clips.append(fx)
        try p.captions([CaptionCue(start:0,end:0.18,text:"Frame"),CaptionCue(start:0.2,end:0.50,text:"Sample")],locale:"en-US",karaoke:true)
        try depot.save(p)
        let portable=tmp.appendingPathComponent("sample.sosyedit")
        try depot.pack(p,to:portable)
        let restored=try depot.unpack(portable)
        guard restored.clips==p.clips else{throw Issue("Package restore failed")}
        let artist=try Renderer(project:restored,depot:depot,scans:scans,size:(270,480),proxy:false,dim:false)
        let preview=try artist.preview(3)
        let before=try artist.preview(3,original:true)
        guard preview.width==270,let lhs=preview.dataProvider?.data,let rhs=before.dataProvider?.data, !CFEqual(lhs,rhs) else{throw Issue("No pixel change")}
        print("PASS restored portable project, preview pixels changed, PiP, text, grade and audio")
        let mp4=tmp.appendingPathComponent("integration.mp4")
        var finalCount=0
        let proof=try await Delivery.export(restored,depot:depot,scans:scans,spec:OutputSpec(edge:720,mbps:5),url:mp4,dim:false){_,n in finalCount=n}
        let measured=try AudioPulse.analyze(mp4)
        guard finalCount==p.duration,measured.windows.contains(where:{$0.v>0.01}) else{throw Issue("Silent output or progress mismatch")}
        print("PASS MP4 \(proof.width)x\(proof.height) \(proof.fps)fps \(proof.codec) frames=\(proof.frames) duration=\(proof.seconds) audio=AAC signal present kbps=\(proof.audioBitrate/1000)")
        #if !SOSY_SMOKE
        try await MoreExportChecks.run(restored,store:depot,scans:scans,temporary:tmp)
        if let pixelFailure {throw pixelFailure}
        #endif
    }
}
