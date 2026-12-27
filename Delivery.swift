import Foundation
import CoreVideo
import AVFoundation
import CoreMedia
import AudioToolbox

struct OutputSpec:Equatable {
    var edge=1080
    var hevc=false
    var mbps=16
    var audioKbps=256
    var codec:AVVideoCodecType {hevc ? .hevc:.h264}
    var subtype:FourCharCode {hevc ? kCMVideoCodecType_HEVC:kCMVideoCodecType_H264}
    func bytes(_ m:MovieProject)->Int64 {
        Int64(ceil(m.seconds*(Double(mbps)*1_000_000+Double(audioKbps)*1000)/8))
    }
}
struct RenderProof {
    let url:URL
    let frames:Int
    let seconds:Double
    let width:Int
    let height:Int
    let fps:Double
    let videoBitrate:Double
    let audioBitrate:Double
    let codec:String
    let soundExpected:Bool
}
enum Delivery {
    static func verify(_ path:URL,project m:MovieProject,spec:OutputSpec)throws->RenderProof {
        let asset=AVURLAsset(url:path,options:[AVURLAssetPreferPreciseDurationAndTimingKey:true])
        let (w,h)=m.format.canvas(spec.edge)
        guard let v=asset.tracks(withMediaType:.video).first,let a=asset.tracks(withMediaType:.audio).first,
              a.timeRange.duration.seconds>0,abs(a.timeRange.duration.seconds-m.seconds)<0.12,
              Int(v.naturalSize.width)==w,Int(v.naturalSize.height)==h,
              abs(v.timeRange.duration.seconds-m.seconds)<max(0.035,1.1/Double(m.fps)),
              abs(Double(v.nominalFrameRate)-Double(m.fps))<0.51 else{throw Issue("Export did not meet video or audio requirements")}
        let formats=v.formatDescriptions as! [CMFormatDescription]
        let sound=a.formatDescriptions as! [CMFormatDescription]
        guard let vf=formats.first,let af=sound.first,CMFormatDescriptionGetMediaSubType(vf)==spec.subtype,
              CMFormatDescriptionGetMediaSubType(af)==kAudioFormatMPEG4AAC else{throw Issue("Wrong output codec")}
        let count=try FrameScan.count(asset,v)
        guard count==m.duration else{throw Issue("Unexpected output frame count")}
        let proof=RenderProof(url:path,frames:count,seconds:asset.duration.seconds,width:w,height:h,
                              fps:Double(v.nominalFrameRate),videoBitrate:Double(v.estimatedDataRate),audioBitrate:Double(a.estimatedDataRate),
                              codec:spec.hevc ? "HEVC":"H.264",soundExpected:!AudioBus.audible(m).isEmpty)
        return proof
    }
    static func export(_ m:MovieProject,depot:Depot,scans:[UUID:Footage],spec:OutputSpec,url:URL,dim:Bool,
                       progress:@escaping (Double,Int)->Void) async throws->RenderProof {
        try m.check()
        guard m.duration>0,m.clips.contains(where:{m.row($0.lane)?.role == .picture}),
              [720,1080,2160].contains(spec.edge),(1...150).contains(spec.mbps),
              [128,192,256,320].contains(spec.audioKbps) else{throw Issue("Check output settings and video tracks")}
        let disk=try depot.capacity(m.id)
        let minimum=spec.bytes(m)+Int64(m.seconds*Double(mixRate)*8)+48*1024*1024
        guard disk>minimum else{throw Issue("Insufficient space. Clear cache or choose a lower bitrate.")}
        let fm=FileManager.default
        guard !fm.fileExists(atPath:url.path) else{throw Issue("Destination exists")}
        let mix=depot.temp(m.id).appendingPathComponent(UUID().uuidString+".caf")
        var done=false
        defer{try? fm.removeItem(at:mix);if !done {try? fm.removeItem(at:url)}}
        let (w,h)=m.format.canvas(spec.edge)
        let artist=try Renderer(project:m,depot:depot,scans:scans,size:(w,h),proxy:false,dim:dim)
        let writer=try AVAssetWriter(outputURL:url,fileType:.mp4)
        writer.shouldOptimizeForNetworkUse=true
        let compression:[String:Any]=[AVVideoAverageBitRateKey:spec.mbps*1_000_000,
                                       AVVideoExpectedSourceFrameRateKey:m.fps,AVVideoMaxKeyFrameIntervalKey:m.fps*2,
                                       AVVideoAllowFrameReorderingKey:false]
        let colors:[String:Any]=[AVVideoColorPrimariesKey:AVVideoColorPrimaries_ITU_R_709_2,
                                  AVVideoTransferFunctionKey:AVVideoTransferFunction_ITU_R_709_2,
                                  AVVideoYCbCrMatrixKey:AVVideoYCbCrMatrix_ITU_R_709_2]
        let settings:[String:Any]=[AVVideoWidthKey:w,AVVideoHeightKey:h,AVVideoCodecKey:spec.codec,
                                    AVVideoCompressionPropertiesKey:compression,AVVideoColorPropertiesKey:colors]
        let audioConfig:[String:Any]=[AVFormatIDKey:kAudioFormatMPEG4AAC,AVSampleRateKey:Double(mixRate),
                                       AVNumberOfChannelsKey:2,AVEncoderBitRateKey:spec.audioKbps*1000]
        guard writer.canApply(outputSettings:settings,forMediaType:.video),
              writer.canApply(outputSettings:audioConfig,forMediaType:.audio) else{throw Issue("Encoder configuration is unavailable on this device")}
        let v=AVAssetWriterInput(mediaType:.video,outputSettings:settings)
        let a=AVAssetWriterInput(mediaType:.audio,outputSettings:audioConfig)
        v.expectsMediaDataInRealTime=false;a.expectsMediaDataInRealTime=false
        v.mediaTimeScale=60000
        let attrs:[String:Any]=[
            kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String:w,kCVPixelBufferHeightKey as String:h,
            kCVPixelBufferMetalCompatibilityKey as String:true,
            kCVPixelBufferIOSurfacePropertiesKey as String:[:]
        ]
        let adapter=AVAssetWriterInputPixelBufferAdaptor(assetWriterInput:v,sourcePixelBufferAttributes:attrs)
        guard writer.canAdd(v),writer.canAdd(a) else{throw Issue("Unable to add media tracks")}
        writer.add(v);writer.add(a)
        try AudioBus.mix(m,depot:depot,out:mix){x in progress(x*0.12,0)}
        try Task.checkCancellation()
        let mixed=AVURLAsset(url:mix)
        guard let sound=mixed.tracks(withMediaType:.audio).first else{throw Issue("Audio mix is empty")}
        let audioReader=try AVAssetReader(asset:mixed)
        let readerOutput=AVAssetReaderTrackOutput(track:sound,outputSettings:PCMStore.settings)
        readerOutput.alwaysCopiesSampleData=false
        guard audioReader.canAdd(readerOutput) else{throw Issue("Unsupported audio reader")}
        audioReader.add(readerOutput)
        guard audioReader.startReading() else{throw audioReader.error ?? Issue("Could not read mix")}
        defer{
            if audioReader.status == .reading {audioReader.cancelReading()}
            if writer.status == .writing {writer.cancelWriting()}
        }
        guard writer.startWriting() else{throw writer.error ?? Issue("Encoder refused requested quality")}
        writer.startSession(atSourceTime:.zero)
        var i=0,hasVideo=true,hasAudio=true,audioPosition=0.0
        var last=ProcessInfo.processInfo.systemUptime
        var lastProgress=0.0
        while hasVideo || hasAudio {
            try Task.checkCancellation()
            guard writer.status == .writing else{throw writer.error ?? Issue("Writer stopped unexpectedly")}
            var changed=false
            if hasAudio,a.isReadyForMoreMediaData,(!hasVideo || audioPosition<Double(i)/Double(m.fps)+0.45 || !v.isReadyForMoreMediaData) {
                if let packet=readerOutput.copyNextSampleBuffer() {
                    audioPosition=packet.presentationTimeStamp.seconds
                    guard a.append(packet) else{throw writer.error ?? Issue("AAC encoding failed")}
                }else{
                    guard audioReader.status == .completed else{throw audioReader.error ?? Issue("Audio decoding failed")}
                    a.markAsFinished();hasAudio=false
                }
                changed=true
            }
            if hasVideo,v.isReadyForMoreMediaData {
                #if os(iOS)
                if ProcessInfo.processInfo.thermalState == .critical {throw Issue("Device too hot. Cool down before exporting again.")}
                #endif
                try autoreleasepool {
                    guard let pool=adapter.pixelBufferPool else{throw Issue("Video buffer pool unavailable")}
                    var frame:CVPixelBuffer?
                    let constraint=[kCVPixelBufferPoolAllocationThresholdKey as String:10] as CFDictionary
                    let result=CVPixelBufferPoolCreatePixelBufferWithAuxAttributes(nil,pool,constraint,&frame)
                    if result==kCVReturnWouldExceedAllocationThreshold {return}
                    guard result==kCVReturnSuccess,let pixel=frame else{throw Issue("Insufficient video memory")}
                    try artist.draw(i,into:pixel)
                    let pts=CMTime(value:CMTimeValue(i),timescale:CMTimeScale(m.fps))
                    guard adapter.append(pixel,withPresentationTime:pts) else{throw writer.error ?? Issue("A video frame was rejected")}
                    i+=1;changed=true
                    if i==m.duration {hasVideo=false;v.markAsFinished()}
                }
            }
            let now=ProcessInfo.processInfo.systemUptime
            if changed {
                last=now
                if now-lastProgress>0.12 || i==m.duration {
                    progress(min(0.985,0.12+Double(i)/Double(m.duration)*0.86),i);lastProgress=now
                }
            }else{
                if now-last>45 {throw Issue("Encoder stalled at the selected settings")}
                try await Task.sleep(nanoseconds:2_000_000)
            }
        }
        writer.endSession(atSourceTime:CMTime(value:CMTimeValue(m.duration),timescale:CMTimeScale(m.fps)))
        await writer.finishWriting()
        try Task.checkCancellation()
        guard writer.status == .completed else {throw writer.error ?? Issue("MP4 could not be finalized")}
        let proof=try verify(url,project:m,spec:spec)
        try Task.checkCancellation()
        done=true;progress(1,m.duration)
        return proof
    }
}
