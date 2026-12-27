import Foundation
import AVFoundation
import AudioToolbox
import CoreML
import CoreMedia

enum PCMStore {
    static let settings:[String:Any]=[
        AVFormatIDKey:kAudioFormatLinearPCM,AVSampleRateKey:Double(mixRate),AVNumberOfChannelsKey:2,
        AVLinearPCMBitDepthKey:32,AVLinearPCMIsFloatKey:true,AVLinearPCMIsBigEndianKey:false,
        AVLinearPCMIsNonInterleaved:false
    ]
    // Decode at the track's PTS, filling real gaps and discarding priming overlap.
    static func cache(_ source:inout Source,in project:UUID,depot:Depot,measure:Bool=false)throws->URL {
        let dst=depot.scratch(project,source,"pcm")
        if !measure && FileManager.default.fileExists(atPath:dst.path) {return dst}
        let asset=AVURLAsset(url:depot.original(project,source))
        guard let track=asset.tracks(withMediaType:.audio).first else{throw Issue("No decodable audio track")}
        let reader=try AVAssetReader(asset:asset)
        let output=AVAssetReaderAudioMixOutput(audioTracks:[track],audioSettings:settings)
        output.alwaysCopiesSampleData=false
        guard reader.canAdd(output) else {throw Issue("Audio conversion unavailable")}
        reader.add(output)
        guard reader.startReading() else{throw reader.error ?? Issue("Audio reader failed")}
        let tmp=dst.appendingPathExtension(UUID().uuidString)
        let fm=FileManager.default
        defer{if reader.status == .reading {reader.cancelReading()};try? fm.removeItem(at:tmp)}
        guard fm.createFile(atPath:tmp.path,contents:nil) else{throw Issue("Unable to create an audio cache")}
        let handle=try FileHandle(forWritingTo:tmp)
        defer{try? handle.close()}
        var written=0,meter=EnergyGrid()
        let padding=Data(repeating:0,count:8*8192)
        while let packet=output.copyNextSampleBuffer() {
            try Task.checkCancellation()
            try autoreleasepool {
                guard let format=CMSampleBufferGetFormatDescription(packet),
                      let asbd=CMAudioFormatDescriptionGetStreamBasicDescription(format)?.pointee,
                      asbd.mChannelsPerFrame==2,Int(asbd.mSampleRate)==mixRate,asbd.mBytesPerFrame==8,
                      let data=CMSampleBufferGetDataBuffer(packet) else{throw Issue("Stereo conversion failed")}
                let t=CMSampleBufferGetPresentationTimeStamp(packet).seconds-source.firstPTS
                guard t.isFinite,abs(t)<86401 else{throw Issue("Invalid audio timestamp")}
                let sample=Int((t*Double(mixRate)).rounded())
                while written<sample {
                    let advance=min(8192,sample-written)
                    try handle.write(contentsOf:padding.prefix(advance*8))
                    if measure {for _ in 0..<advance {meter.add(0,0)}}
                    written+=advance
                }
                let bytes=CMBlockBufferGetDataLength(data)
                let skip=max(0,written-sample)*8
                if skip>=bytes {return}
                guard bytes%8==0 else{throw Issue("Incomplete PCM sample")}
                var floats=[Float](repeating:0,count:(bytes-skip)/4)
                let status=floats.withUnsafeMutableBytes{ptr in
                    CMBlockBufferCopyDataBytes(data,atOffset:skip,dataLength:bytes-skip,destination:ptr.baseAddress!)
                }
                guard status==noErr else{throw Issue("Cannot read PCM")}
                if measure {for i in stride(from:0,to:floats.count,by:2) {meter.add(floats[i],floats[i+1])}}
                try floats.withUnsafeBytes{try handle.write(contentsOf:Data($0))}
                written+=floats.count/2
            }
        }
        guard reader.status == .completed,written>0 else{throw reader.error ?? Issue("Empty audio stream")}
        if measure {meter.finish(&source)}
        try handle.synchronize()
        if fm.fileExists(atPath:dst.path){try fm.removeItem(at:dst)}
        try fm.moveItem(at:tmp,to:dst)
        return dst
    }
}

struct VoiceModel {
    let model:MLModel
    let input:String
    let output:String
    let samples:Int
    let shape:[NSNumber]
    let type:MLMultiArrayDataType
    static func location(_ depot:Depot)->URL {depot.root.appendingPathComponent("Vocal.mlmodelc",isDirectory:true)}
    static func available(_ depot:Depot)->Bool {FileManager.default.fileExists(atPath:location(depot).path)}
    init(url:URL)throws {
        let loaded=try MLModel(contentsOf:url)
        let d=loaded.modelDescription
        guard d.inputDescriptionsByName.count==1,let desc=d.inputDescriptionsByName.first,
              let constraint=desc.value.multiArrayConstraint,
              let result=d.outputDescriptionsByName.first(where:{$0.key.lowercased().contains("vocal")}) ?? (d.outputDescriptionsByName.count==1 ? d.outputDescriptionsByName.first:nil),
              let out=result.value.multiArrayConstraint,
              constraint.shape==out.shape,constraint.shape.count==3,
              constraint.shape[0].intValue==1,constraint.shape[1].intValue==2,
              [MLMultiArrayDataType.float32,.double,.float16].contains(constraint.dataType),
              (2048...960000).contains(constraint.shape[2].intValue) else{
            throw Issue("Model must accept and return [1, 2, N] stereo PCM at 48 kHz (vocals)")
        }
        model=loaded;input=desc.key;output=result.key;shape=constraint.shape;samples=shape[2].intValue;type=constraint.dataType
    }
    static func install(_ url:URL,depot:Depot)throws {
        let compiled=try MLModel.compileModel(at:url)
        let fm=FileManager.default
        defer{try? fm.removeItem(at:compiled)}
        _=try VoiceModel(url:compiled)
        try fm.createDirectory(at:depot.root,withIntermediateDirectories:true)
        let target=location(depot)
        if available(depot){_=try fm.replaceItemAt(target,withItemAt:compiled)}
        else {try fm.copyItem(at:compiled,to:target)}
    }
    func separate(_ url:URL,to out:URL)throws {
        let data=try Data(contentsOf:url,options:.alwaysMapped)
        let scratch=out.appendingPathExtension(UUID().uuidString)
        let fm=FileManager.default
        guard fm.createFile(atPath:scratch.path,contents:nil) else{throw Issue("Vocal cache unavailable")}
        let file=try FileHandle(forWritingTo:scratch)
        defer{try? file.close();try? fm.removeItem(at:scratch)}
        try data.withUnsafeBytes{raw in
            let p=raw.bindMemory(to:Float.self)
            let overlap=min(2048,samples/8),step=samples-overlap
            var tail=[Float](repeating:0,count:overlap*2)
            for start in stride(from:0,to:p.count/2,by:step){
                try Task.checkCancellation()
                try autoreleasepool {
                    let inputTensor=try MLMultiArray(shape:shape,dataType:type)
                    for c in 0..<2 {for n in 0..<samples {
                        let i=2*(start+n)+c
                        inputTensor[c*samples+n]=NSNumber(value:i<p.count ? p[i]:0)
                    }}
                    let features=try MLDictionaryFeatureProvider(dictionary:[input:MLFeatureValue(multiArray:inputTensor)])
                    let prediction=try model.prediction(from:features)
                    guard let y=prediction.featureValue(for:output)?.multiArrayValue,y.shape==shape else{throw Issue("No vocal stem returned")}
                    let count=min(step,p.count/2-start)
                    var result=[Float](repeating:0,count:count*2)
                    for c in 0..<2 {
                        for n in 0..<count {
                            let v=y[c*samples+n].floatValue
                            guard v.isFinite else{throw Issue("Non-finite stem")}
                            let u=(n>=overlap || start==0) ? 1:Float(n)/Float(overlap)
                            result[2*n+c]=(u==1 ? v:tail[2*n+c]*(1-u)+v*u).clamped(-1,1)
                        }
                        for n in 0..<overlap {tail[2*n+c]=y[c*samples+step+n].floatValue}
                    }
                    try result.withUnsafeBytes{try file.write(contentsOf:Data($0))}
                }
            }
        }
        try file.synchronize()
        if fm.fileExists(atPath:out.path){try fm.removeItem(at:out)}
        try fm.moveItem(at:scratch,to:out)
    }
}

private final class AudioStrip {
    let data:Data
    let start:Int
    let count:Int
    var a:Dynamics
    var b:Dynamics
    var clock:SampleClock
    init(_ clip:Clip,_ source:Source,_ pcm:Data,_ fps:Int) {
        data=pcm;start=clip.start*mixRate/fps;count=clip.frames*mixRate/fps
        a=Dynamics(clip.sound,peak:source.peak);b=a
        clock=SampleClock(clip,fps:fps)
    }
    func mix(_ offset:Int,_ n:Int,_ left:UnsafeMutablePointer<Float>,_ right:UnsafeMutablePointer<Float>) {
        let from=max(0,start-offset),to=min(n,start+count-offset)
        if to<=from {return}
        let duration=Double(count)/Double(mixRate)
        data.withUnsafeBytes { raw in
            let samples=raw.bindMemory(to:Float.self)
            for i in from..<to {
                let local=offset+i-start
                let seconds=Double(local)/Double(mixRate)
                let v=clock.stereo(local,samples)
                left[i]+=a.process(v.0,seconds:seconds,length:duration)
                right[i]+=b.process(v.1,seconds:seconds,length:duration)
            }
        }
    }
}
enum AudioBus {
    static func audible(_ m:MovieProject)->[Clip] {
        m.clips.filter{c in
            guard let l=m.row(c.lane),!l.muted,!c.sound.mute,c.sound.volume>0,m.source(c.asset)?.sound==true else{return false}
            return l.role == .picture || l.role == .audio
        }
    }
    static func mix(_ m:MovieProject,depot:Depot,out:URL,progress:(Double)->Void)throws {
        try m.check()
        guard m.duration>0 else {throw Issue("Empty timeline")}
        var sources=[String:Data](),strips=[AudioStrip]()
        var model:VoiceModel?
        for c in audible(m) {
            try Task.checkCancellation()
            guard var source=m.source(c.asset) else{continue}
            let key=source.name+(c.sound.iso ? ".vocals":"")
            if sources[key]==nil {
                var url=try PCMStore.cache(&source,in:m.id,depot:depot)
                if c.sound.iso {
                    if model==nil {model=try VoiceModel(url:VoiceModel.location(depot))}
                    let path=depot.scratch(m.id,source,"vocals")
                    let stamp=(try? VoiceModel.location(depot).resourceValues(forKeys:[.contentModificationDateKey]).contentModificationDate) ?? .distantFuture
                    let created=(try? path.resourceValues(forKeys:[.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                    if stamp>=created {try model?.separate(url,to:path)}
                    url=path
                }
                sources[key]=try Data(contentsOf:url,options:.alwaysMapped)
            }
            guard let data=sources[key] else{throw Issue("PCM cache missing")}
            strips.append(AudioStrip(c,source,data,m.fps))
        }
        guard let fmt=AVAudioFormat(standardFormatWithSampleRate:Double(mixRate),channels:2),
              let buffer=AVAudioPCMBuffer(pcmFormat:fmt,frameCapacity:4096),let planes=buffer.floatChannelData else{throw Issue("No stereo buffer")}
        let file=try AVAudioFile(forWriting:out,settings:fmt.settings)
        let samples=m.duration*mixRate/m.fps
        for start in stride(from:0,to:samples,by:4096) {
            try Task.checkCancellation()
            let n=min(4096,samples-start)
            buffer.frameLength=AVAudioFrameCount(n)
            planes[0].update(repeating:0,count:n);planes[1].update(repeating:0,count:n)
            for stream in strips where stream.start<start+n && stream.start+stream.count>start {
                stream.mix(start,n,planes[0],planes[1])
            }
            for i in 0..<n {
                for channel in 0..<2 {
                    let x=planes[channel][i]
                    planes[channel][i]=x.isFinite ? x.clamped(-0.997,0.997):0
                }
            }
            try file.write(from:buffer)
            if start%(4096*8)==0 {progress(Double(start+n)/Double(samples))}
        }
        progress(1)
    }
}
