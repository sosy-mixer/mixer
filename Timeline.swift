import Foundation

// One mutation is applied to a value copy. All invariants, including the lock
// snapshot, are checked before the caller saves or previews the replacement.
enum Action {
    case split(UUID,Int), trim(UUID,Int,Int,Bool), del(Set<UUID>,Bool), slip(UUID,Int), slide(UUID,Int), roll(UUID,Int)
    case move(Set<UUID>,Int), reorder(UUID,UUID), copy(UUID), replace(UUID,UUID), group(Set<UUID>,Bool)
    case duration(UUID,Int), reverse(UUID), hold(UUID,Int,Int), velocity(UUID,[Key]), detach(UUID)
    case key(UUID,String,Key), changeFPS(Int)
}
extension MovieProject {
    func projected(_ op:Action)throws->MovieProject {
        var p=self
        try p.perform(op)
        try p.check(self)
        return p
    }
    mutating func change(_ id:UUID,_ block:(inout Clip)throws->Void)throws {
        guard let i=clips.firstIndex(where:{$0.id==id}),!locked(clips[i]) else{throw Issue("Clip is locked or missing")}
        try block(&clips[i])
    }
    func require(_ id:UUID)throws->Clip {
        guard let c=clip(id),!locked(c) else{throw Issue("Clip is locked or missing")}
        return c
    }
    func expanded(_ ids:Set<UUID>)->Set<UUID> {
        let groups=Set(clips.filter{ids.contains($0.id)}.compactMap{$0.group})
        return ids.union(clips.filter{c in c.group.map{groups.contains($0)} ?? false}.map{$0.id})
    }
    mutating func shiftTail(_ end:Int,_ delta:Int,around c:Clip)throws {
        if delta==0 {return}
        let followers=clips.filter{$0.start>=end && $0.lane==c.lane && $0.id != c.id}
        let all=expanded(Set(followers.map{$0.id})).subtracting([c.id])
        for id in all {try change(id){$0.start+=delta}}
    }
    mutating func perform(_ op:Action)throws {
        let prior=self
        try performSingle(op)
        try reconcileLinkedAudio(from:prior,operation:op)
        if let id=rhythm.source,let before=prior.clip(id){
            if let after=clip(id) {
                if (before.start != after.start || before.frames != after.frames || before.map != after.map || before.asset != after.asset) && prior.fps == fps {setRhythm(after)}
            }else{rhythm=Rhythm()}
        }
    }
    private mutating func reconcileLinkedAudio(from old:MovieProject,operation op:Action)throws {
        let paired=Dictionary(grouping:old.clips.filter{$0.audioLink != nil},by:{$0.audioLink!})
        if paired.isEmpty {return}
        func same(_ a:Clip,_ b:Clip)->Bool{a.start==b.start && a.frames==b.frames && a.map==b.map && a.asset==b.asset}
        for (link,pair) in paired where pair.count==2 {
            guard let a=clip(pair[0].id),let b=clip(pair[1].id),a.audioLink==link,b.audioLink==link else{continue}
            if !same(a,b){
                let leftChanged = !same(a,pair[0])
                let src=leftChanged ? a:b
                let dst=leftChanged ? b:a
                guard src.asset==dst.asset else {throw Issue("Ungroup linked audio before replacing a source")}
                try change(dst.id){c in
                    c.start=src.start;c.frames=src.frames;c.map=src.map
                    if case .split=op {c.sound.fadeOut=0}
                }
            }
            // Split, copy and freeze can create pieces on just one side of a link.
            let new=clips.filter{$0.audioLink==link && old.clip($0.id)==nil}
            for shot in new {
                guard let other=pair.first(where:{$0.lane != shot.lane}) else{continue}
                let group=UUID()
                var twin=other
                twin.id=UUID();twin.group=group;twin.audioLink=group
                twin.start=shot.start;twin.frames=shot.frames;twin.map=shot.map
                if case .split=op {twin.sound.fadeIn=0}
                if shot.map.first?.v==shot.map.last?.v {twin.sound.mute=true}
                try change(shot.id){$0.group=group;$0.audioLink=group}
                clips.append(twin)
            }
        }
    }
    private mutating func performSingle(_ op:Action)throws {
        switch op {
        case let .split(id,t):
            let c=try require(id)
            guard t>c.start,t<c.end else{throw Issue("Place the playhead inside the clip")}
            var right=c.cropped(t,c.end)
            right.id=UUID();right.group=nil;right.sound.fadeIn=0
            try change(id){$0=c.cropped(c.start,t);$0.sound.fadeOut=0}
            clips.append(right)
        case let .trim(id,from,to,ripple):
            let c=try require(id)
            guard c.start<=from,from<to,c.end>=to else{throw Issue("Invalid trim range")}
            if ripple {try shiftTail(c.end,to-from-c.frames,around:c)}
            try change(id){$0=c.cropped(from,to);if ripple {$0.start=c.start}}
        case let .del(ids,ripple):
            let targets=expanded(ids)
            let removed=try targets.map{try require($0)}
            clips.removeAll{targets.contains($0.id)}
            if ripple {
                for item in removed.sorted(by:{$0.start>$1.start}) {
                    let following=clips.filter{$0.lane==item.lane && $0.start>=item.end}.map{$0.id}
                    for id in following {try change(id){$0.start-=item.frames}}
                }
            }
        case let .slip(id,delta):
            let offset=Double(delta)/Double(fps)
            guard !(try require(id)).map.isEmpty else {throw Issue("Select a media clip")}
            try change(id){c in for i in c.map.indices {c.map[i].v+=offset}}
        case let .slide(id,delta):
            let c=try require(id)
            guard let a=clips.first(where:{$0.lane==c.lane && $0.end==c.start}),
                  let b=clips.first(where:{$0.lane==c.lane && $0.start==c.end}),
                  a.frames+delta>0,b.frames-delta>0 else{throw Issue("Slide needs adjacent clips with enough handles")}
            try change(a.id){$0.setSpan(a.start,a.end+delta)}
            try change(b.id){$0.setSpan(b.start+delta,b.end)}
            try change(id){$0.start+=delta}
        case let .roll(id,delta):
            let c=try require(id)
            guard let b=clips.first(where:{$0.lane==c.lane && $0.start==c.end}),
                  c.frames+delta>0,b.frames-delta>0 else{throw Issue("Roll needs the next adjacent clip")}
            try change(id){$0.setSpan(c.start,c.end+delta)}
            try change(b.id){$0.setSpan(b.start+delta,b.end)}
        case let .move(ids,delta):
            for id in expanded(ids) {try change(id){$0.start+=delta}}
        case let .reorder(id,target):
            let c=try require(id),b=try require(target)
            guard id != target,c.lane==b.lane,c.group==nil,b.group==nil else{throw Issue("Ungroup before reordering")}
            let forward=b.start>c.start
            let others=clips.filter{$0.lane==c.lane && $0.id != id && (forward ? ($0.start>c.start && $0.start<=b.start):($0.start<c.start && $0.start>=b.start))}
            let delta=forward ? -c.frames:c.frames
            guard others.allSatisfy({$0.group==nil}) else{throw Issue("Ungroup before reordering")}
            for item in others {try change(item.id){$0.start+=delta}}
            try change(id){$0.start=forward ? b.end-c.frames:b.start}
        case .copy(let id):
            var c=try require(id)
            try shiftTail(c.end,c.frames,around:c)
            c.id=UUID();c.group=nil;c.start+=c.frames;clips.append(c)
        case let .replace(id,asset):
            guard let media=source(asset) else{throw Issue("Missing media")}
            let c=try require(id)
            let end=media.kind == .photo ? 0:min(media.duration,Double(c.frames)/Double(fps))
            try change(id){$0.asset=asset;$0.map=[Key(0,0),Key(1,end)];$0.label=media.label;$0.autoReason=""}
        case let .group(ids,flag):
            guard !flag || ids.count>1 else{throw Issue("Select at least two clips")}
            let group=flag ? UUID():nil
            for id in expanded(ids) {try change(id){$0.group=group;if !flag {$0.audioLink=nil}}}
        case let .duration(id,length):
            let c=try require(id)
            guard length>0,length<=5_184_000 else{throw Issue("Invalid duration")}
            try shiftTail(c.end,length-c.frames,around:c)
            try change(id){$0.frames=length;$0.transition.frames=min(length,$0.transition.frames)}
        case .reverse(let id):
            try change(id){c in
                let old=c.map
                guard old.count>1 else{throw Issue("Select a media clip")}
                c.map=old.indices.reversed().map{i in
                    let rule=old[max(0,i-1)].curve
                    let (a,b)=rule.controls
                    let flipped:Curve
                    switch rule.type{
                    case .linear,.smooth:flipped=rule
                    case .easeIn:flipped=Curve(type:.easeOut)
                    case .easeOut:flipped=Curve(type:.easeIn)
                    case .bezier:flipped=Curve(type:.bezier,a:XY(1-b.x,1-b.y),b:XY(1-a.x,1-a.y))
                    }
                    return Key(1-old[i].u,old[i].v,flipped)
                }
            }
        case let .hold(id,t,n):
            let c=try require(id)
            guard c.active(t),n>0,n<5_184_000 else{throw Issue("Place the playhead on the frame to hold")}
            try shiftTail(c.end,n,around:c)
            var still=c.cropped(t,t+1)
            still.id=UUID();still.group=nil;still.frames=n;still.map=[Key(0,c.time(t)),Key(1,c.time(t))]
            still.sound.mute=true;still.transition.kind = .cut
            if t>c.start {
                try change(id){$0=c.cropped(c.start,t)}
                var right=c.cropped(t,c.end);right.id=UUID();right.start+=n;right.group=nil
                clips.append(right)
            } else {try change(id){$0.start+=n}}
            clips.append(still)
        case let .velocity(id,map):
            guard map.wellFormed,map.count>=2 else{throw Issue("Invalid time curve")}
            try change(id){$0.map=map}
        case .detach(let id):
            var copy=try require(id)
            guard row(copy.lane)?.role == .picture,source(copy.asset)?.sound==true else{throw Issue("No source audio")}
            let lane=room(.audio,start:copy.start,end:copy.end)
            guard copy.audioLink==nil else{throw Issue("Already linked to a separate audio track")}
            let group=copy.group ?? UUID(),link=UUID()
            copy.audioLink=link
            copy.id=UUID();copy.lane=lane;copy.group=group;copy.sound.mute=false
            copy.values=[:];copy.tracks=[:];copy.transition=Crossing()
            try change(id){$0.sound.mute=true;$0.group=group;$0.audioLink=link}
            clips.append(copy)
        case let .key(id,name,k):
            try change(id){$0.set(name,k.v,k.u,k.curve)}
        case .changeFPS(let next):
            guard [24,25,30,60].contains(next) else{throw Issue("Unsupported FPS")}
            let old=fps
            func rescale(_ f:Int)->Int {Int((Double(f)*Double(next)/Double(old)).rounded())}
            func adjusted(_ c:Clip)->Clip {
                var r=c;r.start=rescale(c.start);r.frames=max(1,rescale(c.end)-r.start)
                r.transition.frames=max(1,rescale(c.transition.frames));return r
            }
            clips=clips.map(adjusted)
            for i in options.indices {options[i].clips=options[i].clips.map(adjusted)}
            rhythm.beats=rhythm.beats.map(rescale);rhythm.bass=rhythm.bass.map(rescale);rhythm.drops=rhythm.drops.map(rescale)
            lastFrame=rescale(lastFrame);fps=next
        }
    }
    mutating func room(_ role:Role,start:Int,end:Int,new:Bool=false)->UUID {
        if !new,let track=lanes.first(where:{l in
            l.role==role && !l.locked && !l.hidden && !clips.contains{$0.lane==l.id && $0.start<end && $0.end>start}
        }) {return track.id}
        let label:[Role:String]=[.picture:"V",.text:"T",.audio:"A",.effect:"FX"]
        let prefix=label[role] ?? "L"
        var index=1
        while lanes.contains(where:{$0.name==prefix+String(index)}){index+=1}
        let lane=Lane(role:role,name:prefix+String(index))
        lanes.append(lane)
        return lane.id
    }
    mutating func place(_ asset:UUID,at start:Int?=nil,overlay:Bool=false)throws->UUID {
        guard let m=source(asset),[.video,.photo,.audio].contains(m.kind) else{throw Issue("Select playable media")}
        let role:Role=m.kind == .audio ? .audio:.picture
        let primary=lanes.first{$0.role==role && !$0.locked && !$0.hidden}
        let start=start ?? (primary.flatMap{ordered($0.id).last?.end} ?? 0)
        let n=max(1,frame(m.kind == .photo ? 3:m.duration))
        let l=room(role,start:start,end:start+n,new:overlay)
        var c=Clip(lane:l,asset:asset,start:start,frames:n,label:m.label)
        c.map=[Key(0,0),Key(1,m.kind == .photo ? 0:m.duration)]
        if overlay && role == .picture {
            c.fit=true;c.set("scale",0.4);c.set("x",0.25);c.set("y",0.26)
        }
        clips.append(c)
        if role == .audio && rhythm.source==nil {setRhythm(c)}
        return c.id
    }
    mutating func setRhythm(_ c:Clip) {
        guard let m=source(c.asset) else{return}
        let rate=fps
        func align(_ times:[Double])->[Int] {
            guard c.map.count>=2 else{return []}
            var positions=[Int]()
            for i in 1..<c.map.count {
                let a=c.map[i-1],b=c.map[i]
                if a.v==b.v {continue}
                for t in times where t>=min(a.v,b.v) && t<=max(a.v,b.v) {
                    let fraction=(t-a.v)/(b.v-a.v)
                    var left=0.0,right=1.0
                    for _ in 0..<16 {let u=(left+right)/2;if a.curve.value(u)<fraction {left=u}else{right=u}}
                    let u=a.u+(b.u-a.u)*(left+right)*0.5
                    positions.append(c.start+Int((Double(c.frames)*u).rounded()))
                }
            }
            return Array(Set(positions)).sorted()
        }
        let base=abs((c.map.last?.v ?? 0)-(c.map.first?.v ?? 0))
        rhythm=Rhythm(beats:align(m.beats),drops:align(m.drops),bass:align(m.bass),bpm:m.bpm*base*Double(rate)/Double(c.frames),source:c.id)
    }
    func snapped(_ f:Int,except ids:Set<UUID>,threshold:Int)->Int {
        var points=[0]+rhythm.beats
        for c in clips where !ids.contains(c.id) {points.append(c.start);points.append(c.end)}
        guard let result=points.min(by:{abs($0-f)<abs($1-f)}),abs(result-f)<=threshold else{return max(0,f)}
        return max(0,result)
    }
    mutating func captions(_ cues:[CaptionCue],locale:String,karaoke:Bool,replace:Bool=true) throws {
        if replace {
            let pinned=Set(lanes.filter{$0.locked}.map{$0.id})
            clips.removeAll{$0.words.isCaption && $0.words.language==locale && !$0.locked && !pinned.contains($0.lane)}
        }
        guard !cues.isEmpty else {throw Issue("No timed text found")}
        let reusable=lanes.first{l in l.role == .text && !l.locked && !l.hidden && !clips.contains(where:{$0.lane==l.id})}
        let id=reusable?.id ?? room(.text,start:0,end:duration,new:true)
        var edge=0
        let groups=karaoke ? CaptionText.group(cues,compact:locale.hasPrefix("ja")):cues
        for line in groups.prefix(6000) where line.end>line.start {
            let start=max(edge,frame(line.start)),end=max(start+1,frame(line.end))
            var item=Clip(lane:id,start:start,frames:end-start,label:line.text)
            item.words.string=line.text;item.words.language=locale;item.words.isCaption=true
            if profile.enabled && profile.text != .karaoke {item.words.motion=profile.text}
            item.set("y",-0.28)
            if karaoke {
                item.words.motion = .karaoke
                for w in cues where w.start>=line.start-0.00001 && w.start<line.end-0.00001 {
                    let lo=((w.start*Double(fps)-Double(start))/Double(end-start)).clamped(0,1)
                    let hi=((w.end*Double(fps)-Double(start))/Double(end-start)).clamped(0,1)
                    if hi>lo {item.words.tokens.append(Spoken(t:lo,end:hi,text:w.text))}
                }
            }
            clips.append(item);edge=end
        }
    }
    func subtitleList(_ language:String)->[CaptionCue] {
        clips.filter{$0.words.isCaption && $0.words.language==language}.sorted{$0.start<$1.start}.map{
            CaptionCue(start:Double($0.start)/Double(fps),end:Double($0.end)/Double(fps),text:$0.words.string)
        }
    }
}

extension MovieProject {
    static var directorTag:String {"sosy:director-caption"}
    var directorLanguage:String? {
        clips.first{$0.words.isCaption && $0.tag==Self.directorTag && !locked($0)}?.words.language
    }
    mutating func clearDirectorCaptions(){
        let removable=Set(clips.filter{$0.words.isCaption && $0.tag==Self.directorTag && !locked($0)}.map{$0.id})
        clips.removeAll{removable.contains($0.id)}
    }
    mutating func directorCaptions(_ cues:[CaptionCue],locale:String)throws{
        clearDirectorCaptions()
        let existing=Set(clips.map{$0.id})
        try captions(cues,locale:locale,karaoke:true,replace:false)
        let pinned=clips.filter{existing.contains($0.id) && $0.words.isCaption && $0.words.language==locale}
        let movement=profile.enabled && profile.text != .still ? profile.text:.karaoke
        // A hand-edited or pinned line wins any conflict with generated speech.
        clips.removeAll{item in
            !existing.contains(item.id) && pinned.contains{$0.start<item.end && item.start<$0.end}
        }
        for i in clips.indices where !existing.contains(clips[i].id) {
            clips[i].tag=Self.directorTag
            clips[i].words.motion=movement
        }
    }
}

extension MovieProject {
    mutating func matchAudioLength()throws{
        guard let id=rhythm.source,let c=clip(id),!locked(c),c.group==nil,row(c.lane)?.role == .audio,
              let lane=lanes.first(where:{$0.role == .picture}),let end=ordered(lane.id).last?.end,end>c.start,
              let media=source(c.asset),c.map.count==2,c.map[1].v>c.map[0].v else{return}
        let rate=(c.map[1].v-c.map[0].v)/Double(c.frames)
        let maxFrames=Int(((media.duration-c.map[0].v)/max(rate,0.000001)).rounded())
        let amount=min(maxFrames,end-c.start)
        guard amount>0 else{return}
        try change(id){v in v.frames=amount;v.map[1].v=min(media.duration,v.map[0].v+Double(amount)*rate)}
        if let item=clip(id){setRhythm(item)}
    }
}
