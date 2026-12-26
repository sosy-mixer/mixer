import Foundation

// Integrate over presentation time, not frame count. Variable-rate holds and
// short bursts affect a selection in proportion to the time on screen.
private struct MomentIndex {
    struct Marker {let index:Int;let value:Double}
    let media:Footage
    let ranks:[Double]
    let mass:[Double]
    let marks:[Marker]
    init(_ video:Footage,_ rules:SelectionRules,_ match:SamplePoint?)throws {
        media=video
        var weighted=[0.0],weights=[Double](),bank=[Marker]()
        weighted.reserveCapacity(video.count+1);weights.reserveCapacity(video.count)
        var bucket = -1, best:Marker?
        for i in video.points.indices {
            if i%512==0 {try Task.checkCancellation()}
            let p=video.points[i]
            let time=p.t
            let end=i+1<video.count ? min(video.length,video.points[i+1].t):video.length
            let value=p.importance(rules,match)
            weights.append(value)
            weighted.append(weighted[i]+max(0,end-time)*value)
            let bin=Int(time*6)
            if bin != bucket {
                if let a=best {bank.append(a)}
                best=nil;bucket=bin
            }
            if best==nil || value>(best?.value ?? 0) {best=Marker(index:i,value:value)}
        }
        if let a=best {bank.append(a)}
        ranks=weights;mass=weighted;marks=bank
    }
    func integrated(_ t:Double)->Double {
        guard !media.points.isEmpty else{return 0}
        if t>=media.length {return mass.last ?? 0}
        let i=media.pointIndex(t)
        return mass[i]+max(0,t-media.points[i].t)*ranks[i]
    }
    func average(_ a:Double,_ b:Double)->Double {
        guard b>a else{return 0}
        return min(1,max(0,(integrated(b)-integrated(a))/(b-a)))
    }
    func position(_ t:Double)->Int {
        var lo=0,hi=marks.count
        while lo<hi {
            let mid=(lo+hi)/2
            if media.points[marks[mid].index].t<t {lo=mid+1} else {hi=mid}
        }
        return lo
    }
    func markers(_ piece:Piece)->[Marker] {
        let a=position(piece.start),b=position(piece.end)
        if a==b {
            let i=media.pointIndex(piece.start+piece.length*0.5)
            return [Marker(index:i,value:ranks[i])]
        }
        if b-a<=24 {return Array(marks[a..<b])}
        // Keep an anchor for each part of a long scene; regenerate after a split.
        var sorted=[Marker]()
        for i in 0..<24 {
            let first=a+(b-a)*i/24,last=a+(b-a)*(i+1)/24
            if let m=marks[first..<last].max(by:{$0.value<$1.value}) {sorted.append(m)}
        }
        return sorted
    }
}

private struct Zone {
    let part:Piece
    let marks:[MomentIndex.Marker]
}
private struct RankedTake {
    var score:Double
    var take:Shot
}
private struct Layout {
    var zones=[Zone]()
    var signatures=[VisualSequence]()
    var uses=[Int]()
    var last:Int?
    var head:Piece?
}

struct HighlightBank {
    let report:SceneReview
    private let index:[MomentIndex]
    private let rules:SelectionRules
    private let hasMatch:Bool
    init(_ base:Score,match:SamplePoint?)throws {
        let rules=base.rules
        self.rules=rules
        hasMatch=match != nil
        report=try SceneFilter.inspect(base.media,rules:rules,forbidden:base.blocked)
        index=try base.media.map{try MomentIndex($0,rules,match)}
    }
    private func zone(_ part:Piece)->Zone {
        Zone(part:part,marks:index[part.source].markers(part))
    }
    private func prepare(_ pins:[Shot])throws->Layout {
        var state=Layout()
        state.uses=[Int](repeating:0,count:index.count)
        for (i,region) in report.accepted.enumerated() {
            if i%256==0 {try Task.checkCancellation()}
            state.zones.append(zone(region))
        }
        for pin in pins where index.indices.contains(pin.source) {reserve(pin,in:&state)}
        state.head=nil;state.last=nil
        return state
    }
    private func reserve(_ shot:Shot,in state:inout Layout) {
        let piece=shot.region,clip=index[shot.source].media
        state.uses[shot.source]+=1
        if rules.skipDuplicates {state.signatures.append(VisualSequence(clip,piece))}
        var replacement=[Zone]()
        for z in state.zones {
            if !z.part.intersects(piece){replacement.append(z);continue}
            for rest in z.part.minus(piece) where rest.length>=rules.mode.minimum {
                replacement.append(zone(rest))
            }
        }
        state.zones=replacement
        state.last=shot.source
        state.head=piece
    }
    private func conforms(_ p:Piece,_ state:Layout)->Bool {
        if !rules.ordered {return true}
        guard let last=state.head else{return true}
        return p.source>last.source || (p.source==last.source && p.start>=last.end-0.00001)
    }
    private func scoreZone(_ z:Zone,_ state:Layout,length desired:Double,variant:Int,
                           target:Double,hook:Bool,accent:Bool,exactRate:Bool) -> RankedTake? {
        let part=z.part,slot=part.source
        let map=index[slot],clip=map.media
        let speed=variant==1 ? 1.08:(variant==2 ? 0.91:1.0)
        let length=min(part.length,desired*speed)
        let ratio=length/desired
        if length<0.125 || (exactRate && ratio<0.76) {return nil}
        let rate=ratio<0.75 ? 1.0:ratio
        let context=rules.mode.context+(variant==2 ? 0.065:0)
        var best:RankedTake?
        for marker in z.marks {
            let peak=clip.points[marker.index]
            var start=min(part.end-length,max(part.start,peak.t-length*context))
            let excess=part.end-(start+length)
            if start-part.start<0.085 {start=part.start}
            else if excess<0.085 {start=part.end-length}
            let end=start+length
            let bulk=map.average(start,end)
            let lead=map.average(start,min(end,start+0.20))
            let trail=map.average(max(start,end-0.18),end)
            let before=clip.point(start),after=clip.point(max(start,end-0.015))
            let movement=peak.activity
            let near=map.average(max(start,peak.t-0.115),min(end,peak.t+0.115))
            let confidence=min(1,max(0,bulk*0.53+near*0.24+marker.value*0.15+min(lead,trail)*0.08))
            var rank=confidence
            if hook {
                rank+=0.15*lead+0.12*movement
            } else if accent {
                rank+=0.20*movement+0.06*marker.value
            } else {
                rank+=0.055*(1-abs(target-movement))
            }
            if rate<0.9 && variant==0 {rank-=0.035}
            if ratio<0.75 {rank-=0.12+0.09*(1-ratio)}
            if before.flat || before.m.flash != 0 {rank-=0.16}
            if after.flat {rank-=0.08}
            if length>0.55 && (peak.t<start+0.075 || peak.t>end-0.08) {rank-=0.07}
            if rules.ordered {
                rank-=0.065*Double(slot)+0.12*start/max(0.1,clip.length)
            } else {
                rank-=min(0.085,0.031*Double(state.uses[slot]))
                if state.last==slot && index.count>1 {rank-=0.065}
            }
            if rank<=(best?.score ?? -1e6) {continue}
            var shot=Shot(source:slot,start:start,length:length,rate:rate,focus:before.x,pan:after.x)
            shot.confidence=confidence
            let quiet=movement<0.14 && peak.volume>0.21 && rules.keepSound
            let reason:String
            if hasMatch {reason="Benzer kadraj"}
            else if quiet {reason="Sesli tepki"}
            else if hook && movement>=0.17 {reason="Güçlü açılış"}
            else if accent && movement>0.15 {reason="Vuruşta hareket"}
            else if movement>=0.34 {reason="Aksiyon zirvesi"}
            else if peak.boxHeight>0.24 {reason="Belirgin konu"}
            else {reason="Net görüntü"}
            shot.explanation=reason
            if rules.protectQuiet {
                shot.emphasis=quiet ? 0.27:min(1,max(0.42,0.38+movement*0.62+(accent ? 0.15:0)))
                shot.noRetime=quiet || (rules.mode == .story && movement<0.17)
            }
            best=RankedTake(score:rank,take:shot)
        }
        return best
    }

    private func choose(_ state:Layout,duration:Double,variant:Int,target:Double,
                        hook:Bool,accent:Bool,exactRate:Bool=false)throws->Shot? {
        var winner:RankedTake?
        for (i,z) in state.zones.enumerated() {
            if i%64==0 {try Task.checkCancellation()}
            guard conforms(z.part,state) else{continue}
            guard let candidate=scoreZone(z,state,length:duration,variant:variant,target:target,
                                        hook:hook,accent:accent,exactRate:exactRate),
                  candidate.score>(winner?.score ?? -1e6) else{continue}
            let take=candidate.take
            if rules.skipDuplicates && !state.signatures.isEmpty {
                let signature=VisualSequence(index[take.source].media,take.region)
                if state.signatures.contains(where:{$0.resembles(signature)}) {continue}
            }
            winner=candidate
        }
        return winner?.take
    }

    func arrange(_ edit:Score,seconds:Double,reference:Inspiration?)throws->[Shot] {
        let pins=edit.shots.enumerated().filter{$0.element.pinned}
        var layout=try prepare(pins.map{$0.element})
        let budget=max(0.18,min(seconds,180))
        var reserved=pins.reduce(0.0){$0+$1.element.duration}
        var output=[Shot](),cursor=0.0,pinIndex=0
        let variant=edit.variant
        let style=[1.05,2.1,1.2,3.75,1.8,3.4,2.15,2.65][edit.look]
        let defaultTarget=[0.78,0.44,0.67,0.14,0.5,0.2,0.36,0.24][edit.look]
        let minimum=min(rules.mode.minimum,budget)
        let modeFactor=rules.mode == .action ? 0.76:(rules.mode == .story ? 1.32:1.0)
        while budget-cursor-reserved>=minimum-0.00001 || pinIndex<pins.count {
            try Task.checkCancellation()
            let remain=budget-cursor-reserved
            let i=output.count
            if pinIndex<pins.count && (i>=pins[pinIndex].offset || remain<minimum || layout.zones.isEmpty) {
                let fixed=pins[pinIndex].element
                output.append(fixed);cursor+=fixed.duration;reserved-=fixed.duration
                layout.head=fixed.region;layout.last=fixed.source;pinIndex+=1
                continue
            }
            if layout.zones.isEmpty || remain<minimum-0.00001 {break}
            let k=i%max(1,reference?.traces.count ?? 0)
            var pace=style,target=defaultTarget
            if let input=reference,input.traces.indices.contains(k) {pace=input.spans[k];target=input.motion[k]}
            pace*=modeFactor*[1.0,0.79,1.25][variant]
            if reference==nil && i==0 && rules.hook && !rules.ordered {pace=min(1.62,pace)}
            pace=min(5.4,max(minimum,pace))
            let aim=cursor+min(remain,pace)
            var end=DirectorCut.snap(aim,after:cursor,beats:edit.beats,margin:min(0.18,pace*0.23))
            if !edit.accents.isEmpty {
                end=DirectorCut.snap(end,after:cursor,beats:edit.accents,margin:min(0.08,pace*0.10))
            }
            var intended=min(remain,max(minimum,end-cursor))
            if remain-intended<minimum {intended=remain}
            let strong=edit.accents.contains{abs($0-cursor)<0.085}
            let opens=i==0 && rules.hook && !rules.ordered
            guard var shot=try choose(layout,duration:intended,variant:variant,target:target,hook:opens,accent:strong) else{
                if pinIndex<pins.count {layout.zones.removeAll();continue}
                break
            }
            if let ref=reference,ref.traces.indices.contains(k) {shot.trace=ref.traces[k]}
            output.append(shot);cursor+=shot.duration
            reserve(shot,in:&layout)
        }
        return output
    }
    func replacement(_ edit:Score,at selected:Int)throws->Shot {
        guard edit.shots.indices.contains(selected),!edit.shots[selected].pinned else{throw Issue("Önce sahnenin kilidini aç.")}
        let original=edit.shots[selected]
        var layout=try prepare(edit.shots)
        if selected>0 {layout.last=edit.shots[selected-1].source;layout.head=edit.shots[selected-1].region}
        if rules.ordered && selected+1<edit.shots.count {
            let next=edit.shots[selected+1]
            layout.zones.removeAll{z in z.part.source>next.source || (z.part.source==next.source && z.part.end>next.start+0.0001)}
        }
        guard var new=try choose(layout,duration:original.duration,variant:edit.variant,target:0.6,
                                 hook:selected==0,accent:false,exactRate:true)
        else{throw Issue("Aynı süreye uyan kullanılmamış sahne yok. Yeni bir klip ekleyebilirsin.")}
        new.trace=original.trace
        return new
    }
}
