import Foundation
#if canImport(AVFoundation)
import AVFoundation
import CoreMedia
import AudioToolbox
#endif

struct AudioProfile {
    var beats=[Double]()
    var accents=[Double]()
    var windows=[(t:Double,v:Double)]()
    var baseline=0.02
    // Volume is a relevance cue, not evidence of speech.
    func level(around t:Double,cursor:inout Int)->Double {
        while cursor<windows.count && windows[cursor].t<t-0.065 {cursor+=1}
        var peak=0.0,index=cursor
        while index<windows.count && windows[index].t<=t+0.045 {
            peak=max(peak,windows[index].v);index+=1
        }
        return min(1,peak/max(0.018,baseline))
    }
}

// Only envelope values and onsets are retained. No reference audio is used in an edit.
enum AudioPulse {
    #if canImport(AVFoundation)
    static func detect(_ url:URL,origin:Double?=nil) throws -> [Double] {
        try analyze(url,origin:origin).beats
    }
    static func analyze(_ url:URL,origin:Double?=nil) throws -> AudioProfile {
        let asset=AVURLAsset(url:url)
        guard let track=asset.tracks(withMediaType:.audio).first else {return AudioProfile()}
        let offset=origin ?? track.timeRange.start.seconds
        let reader=try AVAssetReader(asset:asset)
        let opts:[String:Any]=[
            AVFormatIDKey:kAudioFormatLinearPCM, AVLinearPCMIsFloatKey:true,
            AVLinearPCMBitDepthKey:32, AVLinearPCMIsBigEndianKey:false,
            AVLinearPCMIsNonInterleaved:false
        ]
        let out=AVAssetReaderTrackOutput(track:track,outputSettings:opts)
        out.alwaysCopiesSampleData=false
        guard reader.canAdd(out) else {throw Issue("Ses biçimi desteklenmiyor.")}
        reader.add(out)
        guard reader.startReading() else {throw reader.error ?? Issue("Ses açılamadı.")}
        defer {if reader.status == .reading {reader.cancelReading()}}
        var windows=[(t:Double,v:Double)](), energy=0.0, previous=0.0, start=0.0, lastValue=0.0
        var count=0
        var rms=[(t:Double,v:Double)]()
        while let packet=out.copyNextSampleBuffer() {
            try Task.checkCancellation()
            try autoreleasepool {
                guard let fmt=CMSampleBufferGetFormatDescription(packet),
                      let d=CMAudioFormatDescriptionGetStreamBasicDescription(fmt)?.pointee,
                      d.mSampleRate>0, d.mChannelsPerFrame>0,
                      let block=CMSampleBufferGetDataBuffer(packet) else {throw Issue("Ses paketi çözülemedi.")}
                let n=CMBlockBufferGetDataLength(block)
                let channels=Int(d.mChannelsPerFrame)
                let span=max(1,Int(d.mSampleRate*0.015))
                var floats=[Float](repeating:0,count:n/4)
                guard n>0,n%4==0,floats.count%channels==0 else {throw Issue("Geçersiz ses verisi.")}
                let status=floats.withUnsafeMutableBytes{raw in
                    CMBlockBufferCopyDataBytes(block,atOffset:0,dataLength:n,destination:raw.baseAddress!)
                }
                guard status==kCMBlockBufferNoErr else {throw Issue("Ses okunamadı.")}
                let pts=CMSampleBufferGetPresentationTimeStamp(packet).seconds-offset
                for i in stride(from:0,to:floats.count,by:channels) {
                    if count==0 {start=pts+Double(i/channels)/d.mSampleRate}
                    var power=0.0
                    for k in 0..<channels {let f=Double(floats[i+k]);power+=f*f}
                    let mono=Double(floats[i])
                    let high=mono-lastValue;lastValue=mono
                    energy+=power/Double(channels)+high*high*0.6;count+=1
                    if count>=span {
                        let level=sqrt(energy/Double(count))
                        if start.isFinite,level.isFinite {
                            windows.append((start,max(0,level-previous)))
                            rms.append((start,level))
                        }
                        previous=level;count=0;energy=0
                    }
                }
            }
        }
        guard reader.status == .completed else {throw reader.error ?? Issue("Ses analizi yarıda kaldı.")}
        return profile(windows,rms:rms)
    }
    #endif
    static func profile(_ bins:[(t:Double,v:Double)],rms:[(t:Double,v:Double)])->AudioProfile {
        let hits=peaks(bins)
        guard !rms.isEmpty else{return AudioProfile(beats:hits)}
        var levels=rms.map{$0.v}
        levels.sort()
        let base=levels[min(levels.count-1,Int(Double(levels.count)*0.85))]
        var index=0, attack=[Double]()
        for hit in hits {
            while index<bins.count && bins[index].t<hit-0.001 {index+=1}
            attack.append(index<bins.count ? bins[index].v:0)
        }
        let sorted=attack.sorted()
        let limit=sorted.isEmpty ? Double.infinity:sorted[min(sorted.count-1,Int(Double(sorted.count)*0.70))]
        var strong=[Double]()
        for i in hits.indices where attack[i]>=limit && hits[i]-(strong.last ?? -1)>0.42 {strong.append(hits[i])}
        return AudioProfile(beats:hits,accents:strong,windows:rms,baseline:max(0.018,base))
    }
    static func peaks(_ bins:[(t:Double,v:Double)]) -> [Double] {
        guard bins.count>2 else {return []}
        var prefix=[0.0]
        for p in bins {prefix.append(prefix.last!+p.v)}
        var hits=[(t:Double,v:Double)]()
        for i in 1..<(bins.count-1) {
            let p=bins[i],a=max(0,i-20),b=min(bins.count,i+21)
            let mean=(prefix[b]-prefix[a])/Double(b-a)
            guard p.t>=0,p.t.isFinite,p.v>max(0.004,mean*2.0),p.v>=bins[i-1].v,p.v>bins[i+1].v else {continue}
            if let last=hits.last,p.t-last.t<0.18 {
                if p.v>last.v {hits[hits.count-1]=p}
            } else {hits.append(p)}
        }
        return hits.map{$0.t}
    }
}
