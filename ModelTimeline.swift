import Foundation

// A proposal is a value snapshot. Decoding, checking and rendering the proposal
// never edit the open document. Only the user's explicit Apply action commits it.
struct LocalProposal:Identifiable {
    let id=UUID()
    let model:ModelSource
    let plan:Plan
    let report:CutReport?
    let variants:[ModelCut]
    let epoch:Int
    let sources:Set<UUID>
    let selection:Set<UUID>
    let project:UUID
    let length:Double
    let keepSound:Bool
    func projectCopy(_ movie:MovieProject,variant:Int,trimMusic:Bool)throws->MovieProject {
        guard project==movie.id, variant>=0,variant<(report?.options.count ?? 1) else{throw Issue("Invalid proposal")}
        var copy=movie
        try copy.apply(plan,selected:selection,edits:report)
        if plan.generate {
            if variant != 0 {try copy.pick(variant)}
            if trimMusic {try copy.matchAudioLength()}
            copy.clearDirectorCaptions()
        }
        try copy.check(movie)
        return copy
    }
}

struct MeasuredShot {
    let piece:Piece
    let peak:Double
    let score:Double
    let values:[Int]
    func describe(_ index:Int)->String {
        let seconds=String(format:"%.2f",locale:Locale(identifier:"en_US_POSIX"),piece.length)
        return "\(index) \(piece.source+1) "+seconds+" "+values.map{String($0)}.joined(separator:" ")
    }
}

struct SceneBoard {
    let files:[Source]
    let choices:[MeasuredShot]
    let review:SceneReview
    let locked:[Clip]
    let lane:UUID
    let limit:Int
    let style:Template
    let music:[Int]
    let drops:[Int]
    let fps:Int
    let bpm:Double
    let profile:Profile
    let keepSound:Bool

    // The feature extractor only describes available footage. It does not
    // choose the sequence, grade, transitions, effects, speed or keyframes.
    static func prepare(_ movie:MovieProject,inputs:[UUID:Footage],style:Template,
                        seconds:Double,keepSound:Bool)throws->SceneBoard {
        let files=movie.sources.filter{$0.kind == .video && inputs[$0.id] != nil}
        let footage=files.compactMap{inputs[$0.id]}
        guard !files.isEmpty else{throw Issue("Önce video ekle. / Add a video first.")}
        guard let lane=movie.lanes.first(where:{$0.role == .picture}),!lane.locked else{
            throw Issue("Önce V1 kilidini aç. / Unlock V1 first.")
        }
        let fixed=movie.ordered(lane.id).filter{$0.locked || $0.group != nil}
        let blocked=fixed.compactMap{ c->Piece? in
            guard let i=files.firstIndex(where:{$0.id==c.asset}),let lo=c.map.map({$0.v}).min(),
                  let hi=c.map.map({$0.v}).max() else{return nil}
            return Piece(source:i,start:max(0,lo-0.03),end:hi+0.03)
        }
        var rules=SelectionRules()
        rules.mode=style.recipe.pace
        rules.keepSound=keepSound
        let review=try SceneFilter.inspect(footage,rules:rules,forbidden:blocked)
        let duration=seconds.clamped(0.2,180)
        let limit=movie.frame(duration)
        let beat=movie.rhythm.beats.filter{$0>=0 && $0<limit}.sorted()
        let drops=movie.rhythm.drops.filter{$0>=0 && $0<limit}.sorted()
        let span=max(3.0,duration/10.0)
        var measured=[MeasuredShot]()
        func quant(_ n:Double)->Int {Int((n.clamped(0,1)*100).rounded())}
        for slice in review.accepted {
            try Task.checkCancellation()
            let media=footage[slice.source]
            let end=min(slice.end,files[slice.source].duration,media.length)
            let count=max(1,Int(ceil((end-slice.start)/span)))
            let width=(end-slice.start)/Double(count)
            guard width>=max(0.12,3/Double(movie.fps)) else{continue}
            for i in 0..<count {
                let a=slice.start+Double(i)*width,b=min(end,a+width)
                let piece=Piece(source:slice.source,start:a,end:b)
                if blocked.contains(where:{$0.intersects(piece)}){continue}
                var best = -1.0,peak=a,activity=0.0,texture=0.0,light=0.0,subject=0.0,impact=0.0
                var samples=0
                for j in media.pointIndex(a)...media.pointIndex(b) {
                    let f=media.points[j]
                    if f.t<a || f.t>=b || f.flat {continue}
                    if j%256==0 {try Task.checkCancellation()}
                    let score=f.importance(rules,nil)
                    if score>best {best=score;peak=f.t}
                    activity+=f.activity;texture+=f.texture;light+=f.m.luma
                    subject=max(subject,f.boxHeight);impact=max(impact,f.m.energy,f.activity)
                    samples+=1
                }
                guard samples>0,best>=0 else{continue}
                let n=Double(samples)
                let nearest=beat.map{abs(Double($0)/Double(movie.fps)-peak)}.min() ?? 9.999
                let ratings=[activity/n,texture/n,light/n,subject,impact,best].map(quant)+[min(9999,Int(nearest*1000))]
                measured.append(MeasuredShot(piece:piece,peak:peak,score:best,values:ratings))
            }
        }
        guard !measured.isEmpty else {
            throw Issue("Kullanılabilir sahne bulunamadı. Farklı bir klip ekle veya kilidi aç. / No usable shots. Add a different clip or unlock a shot.")
        }
        // Bound the prompt, not the frame scan. Keep temporal coverage across sources.
        let slots=min(32,measured.count)
        var choices=[MeasuredShot]()
        for i in 0..<slots {
            let lo=measured.count*i/slots,hi=measured.count*(i+1)/slots
            if let best=measured[lo..<hi].max(by:{$0.score<$1.score}){choices.append(best)}
        }
        return SceneBoard(files:files,choices:choices,review:review,locked:fixed,lane:lane.id,limit:limit,
                          style:style,music:beat,drops:drops,fps:movie.fps,bpm:movie.rhythm.bpm,
                          profile:movie.profile,keepSound:keepSound)
    }
    func packet(_ prompt:String)->LanguagePacket {
        var reference=""
        let p=profile
        if p.enabled,p.reference != nil {
            reference="Reference estimates: \(p.cuts.count) cuts. \(p.join.rawValue) transition. \(p.shakes.count) shakes. "
            reference+="Zoom samples \(p.zoom.prefix(6).map{Int(($0*100).rounded())}). "
            reference+="Speed \(Int(p.pace*100))%. Warmth \(Int(p.warmth*100))%. Contrast \(Int(p.tone*100))%. Saturation \(Int(p.saturation*100))%. Text \(p.text.rawValue)."
        }
        return LanguagePacket.compose(prompt:prompt,look:style,duration:Double(limit)/Double(fps),
            cards:choices.enumerated().map{$0.element.describe($0.offset)},beats:music.count,
            drops:drops.map{Double($0)/Double(fps)},tempo:Int(bpm.rounded()),reference:reference)
    }

    func decode(_ json:String)throws->([ModelCut],CutReport) {
        guard json.utf8.count<16384 else{throw Issue("Invalid model response length")}
        let raw=try JSONDecoder().decode([ModelCut].self,from:Data(json.utf8))
        guard raw.count==3 else{throw Issue("Expected three model proposals")}
        var options=[Arrangement](),variants=[ModelCut]()
        for (i,var cut) in raw.enumerated(){
            try Task.checkCancellation()
            try cut.verify(choices.count)
            var seen=Set<Int>()
            cut.order=cut.order.filter{seen.insert($0).inserted}
            let clips=try compose(cut)
            guard !clips.isEmpty else{throw Issue("V1 üzerinde yer yok. / No space for the proposed sequence.")}
            cut.order=Array(cut.order.prefix(clips.count))
            options.append(Arrangement(name:"0"+String(i+1),clips:clips,style:style.rawValue))
            variants.append(cut)
        }
        let report=CutReport(options:options,report:review,mediaIDs:files.map{$0.id})
        return (variants,report)
    }
    private func compose(_ cut:ModelCut)throws->[Clip] {
        var result=[Clip](),position=0
        let step=Double(fps),rate=Double(cut.speed)/100
        let weight=(Double(cut.power)/100)*(profile.enabled ? profile.amplitude.clamped(0,1):1)
        let pace=profile.enabled ? profile.pace:1
        let beatLength=(bpm>=20 && bpm<=400 ? 60.0/bpm:0.5)/pace
        let firstBeat=music.filter{$0>0}
        for id in cut.order {
            try Task.checkCancellation()
            for c in locked where c.start<=position && c.end>position {position=c.end}
            if position>=limit {break}
            let shot=choices[id],slice=shot.piece
            let available=max(1,Int(floor(slice.length*step/rate+0.00001)))
            let bound=min(limit,locked.first{$0.start>position}?.start ?? limit)
            let room=min(available,bound-position,position==0 ? 3*fps:limit)
            if room<1 {break}
            let beatTarget=max(1,Int((step*beatLength*Double(cut.beats)).rounded()))
            let next=firstBeat.filter{$0>position && $0<=position+room}
            var length=min(beatTarget,room)
            // Never extend past a chosen shot or unlock a protected region to hit a beat.
            if next.count>=cut.beats {
                length=next[cut.beats-1]-position
            }else if let last=next.last,last-position>=max(2,length*2/3) {length=last-position}
            let file=files[slice.source]
            let reach=min(slice.length,Double(length)/step*rate)
            let target=(drops.first{$0>=position && $0<position+length}).map{Double($0-position)/step*rate} ?? reach*0.38
            let start=(shot.peak-target).clamped(slice.start,slice.end-reach)
            var c=Clip(lane:lane,asset:file.id,start:position,frames:length,label:file.label)
            c.map=[Key(0,start),Key(1,min(slice.end,start+reach))]
            c.trackSubject=true
            c.autoRating=shot.score
            c.autoReason="Qwen · #\(id+1) · \(cut.speed)% · \(cut.move)"
            c.sound.mute = !keepSound
            if keepSound && !music.isEmpty {c.sound.volume=0.42}
            c.transition=Crossing(kind:position==0 ? .cut:cut.transition,frames:min(length,max(1,Int(0.21*step))),
                                   direction:0,amount:weight,curve:Curve(type:.smooth))
            cut.style(&c,template:style,profile:profile)
            let fx=Dictionary(uniqueKeysWithValues:cut.effects.map{($0,weight)})
            if cut.on=="all" {for (k,v) in fx {c.set(k,v)}}
            else {
                let events=cut.on=="drop" ? drops:(cut.on=="beat" ? music:[position])
                c.pulses(fx,marks:events,fps:fps)
            }
            result.append(c);position+=length
        }
        return result
    }
}

extension ModelCut {
    func verify(_ count:Int)throws {
        guard !order.isEmpty,order.count<=16,order.allSatisfy({$0>=0 && $0<count}),
              Self.rates.contains(speed),[1,2,3,4,6,8,12,16].contains(beats),
              Self.accents.contains(effect),Self.moments.contains(on),(0...100).contains(power),
              Self.color.contains(grade),Self.moves.contains(move) else{
            throw Issue("Geçersiz model planı. / Invalid model proposal.")
        }
    }
    func style(_ clip:inout Clip,template:Template,profile:Profile) {
        var colors=[String:Double]()
        switch grade {
        case "warm":colors=["temp":0.28,"exposure":0.1,"saturation":1.08]
        case "cold":colors=["temp":-0.28,"contrast":1.12,"blue":0.56]
        case "dark":colors=["exposure":-0.42,"contrast":1.21,"saturation":0.94]
        case "soft":colors=["contrast":0.92,"saturation":0.92,"shadows":0.23]
        case "vivid":colors=["contrast":1.16,"saturation":1.23]
        case "mono":colors=["contrast":1.26,"saturation":0]
        case "style":
            colors=template.recipe.color
            if profile.enabled {
                colors["contrast"]=profile.tone.clamped(0,2)
                colors["saturation"]=profile.saturation.clamped(0,2)
                colors["temp"]=(profile.warmth*4).clamped(-1,1)
            }
        default:break
        }
        for (k,v) in colors{clip.set(k,v)}
        let amplitude=Double(power)*0.0017*(profile.enabled ? profile.amplitude.clamped(0,1.5):1)
        switch move {
        case "push","pull":
            clip.tracks["scale"]=[Key(0,move=="push" ? 1:1+amplitude,Curve(type:.smooth)),Key(1,move=="push" ? 1+amplitude:1)]
        case "tilt":
            clip.set("scale",1+amplitude)
            clip.tracks["rotation"]=[Key(0,amplitude * -18,Curve(type:.smooth)),Key(1,amplitude*18)]
        case "rush","slowIn":
            let a=clip.map.at(0),b=clip.map.at(1)
            let ratio=move=="rush" ? 0.5-amplitude*1.55:0.5+amplitude*1.55
            clip.map=[Key(0,a),Key(0.5,a+(b-a)*ratio),Key(1,b)]
        default:break
        }
    }
}
