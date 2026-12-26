import Foundation
#if canImport(UIKit)
import AVFoundation
import UIKit
#endif

let looks=["Rage","AMV","Phonk","Emotional","Manga","Cinematic","Dark Aura","Clean"]
let effects=["Speed Ramp","Motion Blur","Beat Shake","RGB Split","Flash","Glow","Velocity","Manga Panel","3D Zoom","Impact","Glitch","VHS","Mask"]
let defaultsFX:[[Int]]=[[0,2,9],[1,5,8],[2,3,6,10],[5],[7,9,12],[1,8],[3,5,11],[]]

struct Shot:Identifiable {
    var id=UUID()
    var source:Int
    var start:Double
    var length:Double
    var rate=1.0
    var focus=0.5
    var pan=0.5
    var title=""
    #if canImport(UIKit)
    var image:UIImage?
    #endif
    var offset=0.0
    var zoom=false
    var dim=false
    var trace:MotionTrace?
    var duration:Double {length/max(0.1,rate)}
}

struct ColorMatch {
    var contrast=1.0
    var saturation=1.0
    var warmth=0.0
    var captions=0.11
}

struct Score {
    var media:[Footage]
    var music:URL?
    var shots:[Shot]
    var look=1
    var fx=Set(defaultsFX[1])
    var strength=0.65
    var original:Float=1
    var backing:Float=0.8
    var beats=[Double]()
    var grade=ColorMatch()
    var variant=0
    var loop=false
    var total:Double {shots.reduce(0){$0+$1.duration}}
}

struct Inspiration {
    var spans=[Double]()
    var motion=[Double]()
    var traces=[MotionTrace]()
    var extra=Set<Int>()
    var grade=ColorMatch()
    var power=0.6
    var suggested=1
    init(_ f:Footage) {
        traces=MotionTrace.intervals(duration:f.length,cuts:f.cuts)
        var cursor=0
        for point in f.points where !traces.isEmpty {
            while cursor+1<traces.count && point.t>=traces[cursor+1].start {cursor+=1}
            let m=point.m
            traces[cursor].record(point.t,energy:m.energy,zoom:m.zoom,dx:m.dx,dy:m.dy,flash:m.flash != 0)
        }
        spans=traces.map{$0.span}
        motion=traces.map{$0.mean}
        let denominator=Double(max(1,f.count))
        if f.shakes>0 && Double(f.shakes)/f.length>0.25 {extra.insert(2)}
        if f.flashes>0 {extra.insert(4)}
        if Double(f.glow)/denominator>0.10 {extra.insert(5)}
        if Double(f.zooms)/denominator>0.025 {extra.insert(8)}
        if Double(f.blur)/denominator>0.035 {extra.insert(1)}
        if traces.contains(where:{trace in trace.widths.contains(where:{abs($0-0.25)>0.065})}) {extra.insert(0)}
        grade.contrast=min(1.32,max(0.85,0.82+f.contrast))
        grade.saturation=min(1.28,max(0.68,0.73+f.color*1.3))
        grade.warmth=max(-0.07,min(0.07,f.warmth*0.4))
        let text=f.points.compactMap{$0.textY}
        if !text.isEmpty {
            grade.captions=min(0.72,max(0.08,text.reduce(0,+)/Double(text.count)-0.1))
        }
        power=min(0.97,max(0.25,0.27+f.energy*1.4+Double(extra.count)*0.035))
        suggested=DirectorCut.bestLook(f)
    }
}

enum DirectorCut {
    struct Candidate {
        let slot:Int
        let moment:SamplePoint
        let score:Double
        let focus:Double
    }
    static func bestLook(_ f:Footage)->Int {
        if f.color<0.045 && f.contrast>0.23 {return 4}
        if f.pace<0.75 && f.energy>0.24 {return 0}
        if f.shakes>2 && f.pace<1.9 {return 2}
        if (f.points.first?.m.luma ?? 1) < 0.21 && f.energy>0.11 {return 6}
        if f.energy<0.09 && f.pace>3 {return 3}
        if f.contrast<0.19 && f.pace>2.4 {return 5}
        return f.energy<0.14 ? 7:1
    }
    static func candidates(_ clips:[Footage],_ match:SamplePoint?) throws -> [[Candidate]] {
        var all=[[Candidate]]()
        for (index,c) in clips.enumerated(){
            var picks=[Candidate](),peak:Candidate?,bin = -1
            for (j,f) in c.points.enumerated(){
                if j%256==0 {try Task.checkCancellation()}
                let bucket=Int(f.t*5.0)
                if bucket != bin {
                    if let best=peak {picks.append(best)}
                    peak=nil;bin=bucket
                }
                var quality=f.value
                if f.m.flash != 0 {quality-=0.4}
                if f.cut {quality-=0.22}
                if let a=match {
                    quality -= abs(f.m.luma-a.m.luma)*0.4
                    quality -= abs(f.m.saturation-a.m.saturation)*0.6
                    quality -= abs(f.m.contrast-a.m.contrast)*0.8
                    quality -= abs(f.boxHeight-a.boxHeight)*0.3
                }
                if peak==nil || quality>(peak?.score ?? 0) {peak=Candidate(slot:index,moment:f,score:quality,focus:f.x)}
            }
            if let best=peak {picks.append(best)}
            guard !picks.isEmpty else {throw Issue("Bu klipte kurgu noktası yok.")}
            all.append(picks)
        }
        return all
    }
    static func snap(_ t:Double,after:Double,beats:[Double],margin:Double)->Double {
        var a=0,b=beats.count
        while a<b {let i=(a+b)/2;if beats[i]<t {a=i+1}else{b=i}}
        var picked=t,closer=margin
        for i in [a-1,a] where beats.indices.contains(i) {
            let d=abs(t-beats[i])
            if d<=closer && beats[i]-after>=0.23 {picked=beats[i];closer=d}
        }
        return picked
    }
    static func options(_ base:Score,seconds:Double,look:Int,reference:Footage?,match:SamplePoint?) throws -> [Score] {
        let clips=base.media
        guard !clips.isEmpty,looks.indices.contains(look) else {throw Issue("Önce klip ekle.")}
        let source=reference.map{Inspiration($0)}
        let pools=try candidates(clips,match)
        let totalLength=clips.reduce(0.0){$0+$1.length}
        let goal=min(totalLength,max(0.18,seconds))
        let standard=[1.05,2.1,1.2,3.75,1.8,3.4,2.15,2.65][look]
        var scores=[Score]()
        for variant in 0..<3 {
            var result=[Shot](),cursor=0.0
            var uses=Array(repeating:0,count:clips.count)
            var usage=clips.map{_ in [Range<Double>]()}
            while goal-cursor>=0.15 {
                try Task.checkCancellation()
                let i=result.count,remain=goal-cursor
                let k=i%max(1,source?.spans.count ?? 0)
                var pace=standard
                var target=[0.78,0.44,0.67,0.14,0.5,0.2,0.36,0.24][look]
                if let template=source,!template.spans.isEmpty {
                    pace=template.spans[k]
                    target=template.motion[k]
                }
                pace *= [1.0,0.79,1.25][variant]
                pace=min(5.4,max(0.23,pace))
                if clips.count-i>1 {pace=min(pace,max(0.23,remain/Double(clips.count-i)))}
                let aim=min(goal,cursor+pace)
                var end=snap(aim,after:cursor,beats:base.beats,margin:min(0.20,pace*0.27))
                if goal-end<0.18 || aim>=goal-0.03 {end=goal}
                let intended=min(remain,max(0.15,end-cursor))
                var winner:Shot?,rank = -Double.infinity
                for slot in clips.indices {
                    let c=clips[slot]
                    let avail=c.length
                    let desiredRate=variant==1 ? 1.08:(variant==2 ? 0.91:1.0)
                    let length=min(avail,intended*desiredRate)
                    let rate=length/intended>=0.67 ? length/intended:1.0
                    guard length>=0.14 else {continue}
                    var best:Candidate?
                    var bestStart=0.0
                    var bestScore = -Double.infinity
                    for item in pools[slot] {
                        let mark=item.moment
                        let t=min(avail-length,max(0,mark.t-length*(variant==2 ? 0.45:0.22)))
                        let r=t..<(t+length)
                        var utility=item.score-abs(mark.m.energy-target)*0.7
                        utility+=sin(Double(i+1)*3.87+Double(variant)*5.31+mark.t*1.73)*0.10
                        if usage[slot].contains(where:{$0.overlaps(r)}) {utility-=1.4}
                        if utility>bestScore {bestScore=utility;bestStart=t;best=item}
                    }
                    guard let choice=best else {continue}
                    bestScore-=Double(uses[slot])*0.10
                    if uses[slot]==0 {bestScore+=2.3}
                    if result.last?.source==slot && clips.count>1 {bestScore-=0.2}
                    if length/intended<0.67 {bestScore-=0.38}
                    if bestScore>rank {
                        let finish=c.point(bestStart+length)
                        winner=Shot(source:slot,start:bestStart,length:length,rate:rate,focus:choice.focus,pan:finish.x)
                        rank=bestScore
                    }
                }
                guard var shot=winner,shot.duration.isFinite,shot.duration>0 else {break}
                if let source,source.traces.indices.contains(k) {shot.trace=source.traces[k]}
                result.append(shot);uses[shot.source]+=1
                usage[shot.source].append(shot.start..<(shot.start+shot.length))
                cursor+=shot.duration
            }
            guard !result.isEmpty else {throw Issue("Klipler çok kısa. Daha uzun bir video dene.")}
            var s=base;s.shots=result;s.look=look;s.variant=variant;s.fx=Set(defaultsFX[look])
            if let r=source {
                s.fx.formUnion(r.extra);s.grade=r.grade;s.strength=r.power
            } else {s.grade=ColorMatch()}
            if variant==1 {s.fx.insert(8);s.strength=min(1,s.strength+0.1)}
            if variant==2 {s.fx.remove(2);s.fx.remove(9);s.strength=max(0.12,s.strength-0.16)}
            scores.append(s)
        }
        return scores
    }

    #if canImport(UIKit)
    // Thumbnail requests are only for the timeline after the full analysis is complete.
    static func thumbnails(_ score:Score) throws -> Score {
        var result=score
        let generators=score.media.map{item -> AVAssetImageGenerator in
            let gen=AVAssetImageGenerator(asset:AVURLAsset(url:item.url))
            gen.appliesPreferredTrackTransform=true;gen.maximumSize=CGSize(width:128,height:128)
            return gen
        }
        for i in result.shots.indices {
            try Task.checkCancellation()
            let s=result.shots[i]
            if s.image != nil {continue}
            result.shots[i].image=autoreleasepool {
                let t=result.media[s.source].origin+s.start+min(s.length*0.35,0.25)
                guard let image=try? generators[s.source].copyCGImage(at:mediaTime(t),actualTime:nil) else {return nil as UIImage?}
                return UIImage(cgImage:image)
            }
        }
        return result
    }
    #endif
}
