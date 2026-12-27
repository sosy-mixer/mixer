import Foundation
#if canImport(FoundationModels) && os(iOS)
import FoundationModels
#endif

enum Template: String, Codable, CaseIterable, Identifiable {
    case rage="Rage",phonk="Phonk",velocity="Velocity",emotional="Emotional AMV",cinema="Cinematic AMV"
    case aura="Dark Aura",manga="Manga Panel",impact="Impact Frames",lines="Speed Lines",loop="Loop"
    var id:String{rawValue}
    struct Recipe {
        let index:Int
        let pace:CutMode
        let speed:Double
        let join:Join
        let color:[String:Double]
        let peaks:[String:Double]
        init(_ index:Int,_ mode:CutMode,_ rate:Double,_ join:Join,_ color:[String:Double],_ peaks:[String:Double]){
            self.index=index;pace=mode;speed=rate;self.join=join;self.color=color;self.peaks=peaks
        }
    }
    var recipe:Recipe {
        switch self {
        case .rage:return Recipe(0,.action,1.17,.whip,["contrast":1.26,"saturation":1.19,"temp":0.18],["shake":0.86,"punch":0.72,"rgb":0.42,"impact":0.5])
        case .phonk:return Recipe(2,.action,1.04,.glitch,["contrast":1.19,"temp":-0.18,"tint":0.26,"grain":0.09],["shake":0.56,"punch":0.9,"aberration":0.49])
        case .velocity:return Recipe(1,.balanced,1.22,.zoom,["exposure":0.12,"saturation":1.12,"contrast":1.13],["motion":0.93,"punch":0.63,"glow":0.33])
        case .emotional:return Recipe(3,.story,0.84,.dissolve,["temp":0.24,"contrast":0.88,"vignette":0.25,"bloom":0.18],["glow":0.35,"trail":0.32])
        case .cinema:return Recipe(5,.story,0.96,.black,["saturation":0.82,"contrast":1.15,"blue":0.56,"red":0.53,"grain":0.14],["motion":0.38,"punch":0.24])
        case .aura:return Recipe(6,.balanced,0.94,.blur,["exposure":-0.45,"temp":-0.34,"vignette":0.57,"contrast":1.28],["glow":0.78,"trail":0.45,"rgb":0.17])
        case .manga:return Recipe(4,.balanced,0.98,.reveal,["saturation":0,"contrast":1.41,"manga":0.8],["impact":0.56,"lines":0.48])
        case .impact:return Recipe(0,.action,1.25,.flash,["saturation":0.90,"contrast":1.36,"sharp":0.24],["impact":0.95,"punch":0.89,"shake":0.36])
        case .lines:return Recipe(2,.action,1.28,.spin,["temp":-0.1,"contrast":1.12,"saturation":1.14],["lines":0.9,"motion":0.63,"punch":0.5])
        case .loop:return Recipe(7,.balanced,1,.match,["contrast":1.06,"saturation":0.97],["glow":0.19,"punch":0.18])
        }
    }
}

extension Profile {
    static func estimate(_ analysis:Footage,_ sound:[Double]=[])->Profile {
        var result=Profile()
        let sample=Inspiration(analysis)
        result.cuts=analysis.cuts;result.enabled=true
        result.shakes=sample.traces.flatMap{t in t.shakePositions.map{t.start+$0*t.span}}
        result.zoom=sample.traces.map{$0.zoom}
        result.speed=sample.traces.flatMap{$0.widths}
        result.tone=sample.grade.contrast;result.saturation=sample.grade.saturation;result.warmth=sample.grade.warmth
        result.beatAgreement=Double(analysis.beatMatches)/Double(max(1,analysis.cuts.count))
        if analysis.flashes>0 {result.join = .flash}
        else if analysis.zooms>analysis.count/14 {result.join = .zoom}
        else if analysis.shakes>1 {result.join = .whip}
        else if analysis.blur>analysis.count/12 {result.join = .blur}
        else if analysis.pace>2.1 {result.join = .dissolve}
        var moving=0,growth=0,prior:SamplePoint?
        for f in analysis.points {
            if let old=prior,let a=old.textY,let b=f.textY,!f.cut {
                if abs(b-a)>0.02 {moving+=1}
                if f.textArea>old.textArea*1.17 && old.textLines==f.textLines {growth+=1}
            }
            prior=f
        }
        if moving>max(1,analysis.detectedText/12) {result.text = .kinetic}
        else if growth>max(1,analysis.detectedText/10) {result.text = .typewriter}
        return result
    }
}
struct Plan:Codable,Equatable,Identifiable {
    var id=UUID()
    var instruction:String
    var generate:Bool=false
    var style:Template?
    var keys=[String:Double]()
    var join:Join?
    var beat=[String:Double]()
    var atDrop=false
    var speed:Double?
    var remove=[String]()
    var loop:Bool?
    var engine="Local rules"
    func validate() throws {
        guard generate || style != nil || !keys.isEmpty || join != nil || !beat.isEmpty || speed != nil || !remove.isEmpty || loop != nil else {throw Issue("No supported edit was detected")}
        if let speed,!(0.25...4.0).contains(speed) {throw Issue("Invalid speed")}
        for (name,v) in Array(keys)+Array(beat) {
            guard Param.all.contains(name),Param.bounds(name).contains(v) else {throw Issue("Invalid edit value")}
        }
        guard remove.allSatisfy({Param.all.contains($0)}) else{throw Issue("Unknown property")}
    }
    static func parse(_ prompt:String)->Plan {
        let q=prompt.lowercased(with:Locale(identifier:"tr_TR")).folding(options:.diacriticInsensitive,locale:Locale(identifier:"en_US")).replacingOccurrences(of:"ı",with:"i")
        func has(_ terms:String...)->Bool {terms.contains{q.contains($0)}}
        var p=Plan(instruction:prompt)
        p.generate=has("montaj yap","edit yap","otomatik kurgu","tekrar sec","yeni kurgu","make an edit","recut","yeniden kur","create an edit")
        if has("agresif","aggress","rage","ofke") {p.style = .rage}
        if has("phonk"){p.style = .phonk}
        if has("velocity","hiz ramp"){p.style = .velocity}
        if has("duygusal","emotional"){p.style = .emotional}
        if has("sinematik","cinematic"){p.style = .cinema}
        if has("dark aura","karanlik"){p.style = .aura}
        if has("manga"){p.style = .manga}
        if has("impact","darbe karesi"){p.style = .impact}
        if has("speed line","hiz cizgi"){p.style = .lines}
        if has("loop","dongu"){p.loop = !has("donguyu kapat","loop off","no loop","remove loop","donguyu kaldir")}
        if has("hizlandir","speed up","faster"){p.speed=1.33}
        if has("yavaslat","slow motion","slower"){p.speed=0.75}
        if has("crossfade","dissolve","yumusak gecis"){p.join = .dissolve}
        if has("glitch"){p.join = .glitch}
        if has("spin","donus gecisi"){p.join = .spin}
        if has("karartma","dip to black"){p.join = .black}
        if has("whip"){p.join = .whip}
        if has("daha sicak","warmer"){p.keys["temp"]=0.28}
        if has("siyah beyaz","monochrome","black and white"){p.keys["saturation"]=0}
        if has("daha parlak","brighter"){p.keys["exposure"]=0.35}
        p.atDrop=has("drop","patlama ani","nakarat")
        let onBeat=p.atDrop || has("beat","vurus","ritim","ritme")
        let items:[(String,[String],Double)]=[("shake",["sars","shake","titres"],0.7),("punch",["zoom","yaklas"],0.8),("flash",["flas","flash"],0.82),("glow",["parlama","glow"],0.55),("rgb",["rgb"],0.52),("bloom",["bloom"],0.58),("motion",["motion blur","hareket bulanik"],0.64),("lines",["speed lines","hiz cizgi"],0.74),("vignette",["vinyet","vignette"],0.43)]
        let off=has("kaldir","kapat","remove","sil ","disable","no flash","flassiz","kullanma")
        for (k,names,value) in items where names.contains(where:{q.contains($0)}) {
            if off {p.remove.append(k)}
            else if onBeat {p.beat[k]=value}
            else {p.keys[k]=has("azalt","reduce","light","hafif") ? value*0.35:value}
        }
        if has("tum efektleri kaldir","remove all effects") {p.remove=Param.fx}
        return p
    }
}
enum AssistantEngine {
    static func resolve(_ prompt:String,usingModel:Bool)async throws->Plan {
        let local=Plan.parse(prompt)
        if (try? local.validate()) != nil {return local}
        #if canImport(FoundationModels) && os(iOS)
        if usingModel,case .available=SystemLanguageModel.default.availability {
            let rules="""
            Translate only explicit requested edits into JSON. Do not include commentary. Optional keys are style (exactly one of \(Template.allCases.map{$0.rawValue})), generate (bool, only for a fresh montage), keys (dictionary String:Double with keys \(Param.fx+Param.color)), beat (same type on music beats), atDrop (bool), speed (0.25 to 4), join (one of \(Join.allCases.map{$0.rawValue})), remove (array of property names), loop (bool). Only include requested changes. Never return code, URLs, media or file paths. If unsure return {}.
            """
            let session=LanguageModelSession(instructions:rules)
            let answer=try await session.respond(to:String(prompt.prefix(900)))
            let t=answer.content
            if let l=t.firstIndex(of:"{"),let r=t.lastIndex(of:"}"),r>l {
                struct Proposed:Decodable {
                    var style:Template?;var generate:Bool?;var keys:[String:Double]?;var beat:[String:Double]?
                    var atDrop:Bool?;var speed:Double?;var join:Join?;var remove:[String]?;var loop:Bool?
                }
                let m=try JSONDecoder().decode(Proposed.self,from:Data(t[l...r].utf8))
                let p=Plan(instruction:prompt,generate:m.generate ?? false,style:m.style,keys:m.keys ?? [:],join:m.join,beat:m.beat ?? [:],atDrop:m.atDrop ?? false,speed:m.speed,remove:m.remove ?? [],loop:m.loop,engine:"Apple Intelligence")
                try p.validate();return p
            }
        }
        #endif
        throw Issue("Use a supported edit command or enable an available on-device language model.")
    }
    static var available:Bool {
        #if canImport(FoundationModels) && os(iOS)
        if case .available=SystemLanguageModel.default.availability {return true}
        #endif
        return false
    }
}
extension Clip {
    mutating func pulses(_ values:[String:Double],marks:[Int],fps:Int) {
        let framesOnClip=marks.filter{active($0)}.sorted()
        guard !framesOnClip.isEmpty else{return}
        for (key,v) in values {
            var list=[Key](),previous = -fps*2
            list.upsert(Key(0,0));list.upsert(Key(1,0))
            for f in framesOnClip {
                if key=="flash" && f-previous<Int(ceil(0.36*Double(fps))) {continue}
                let u=phase(f)
                if f>start && f-previous>3 {list.upsert(Key(phase(f-1),0))}
                list.upsert(Key(u,v,Curve(type:.easeOut)))
                list.upsert(Key(min(1,u+(key=="flash" ? 0.115:0.22)*Double(fps)/Double(frames)),0))
                previous=f
            }
            tracks[key]=list
        }
    }
    mutating func stylize(_ template:Template,beats:[Int],fps:Int,rank:Int,weight:Double=1) {
        let r=template.recipe
        for (property,value) in r.color {set(property,value)}
        let duration=min(frames,max(2,Int(Double(fps)*(r.pace == .action ? 0.12:0.3))))
        transition=Crossing(kind:start==0 ? .cut:r.join,frames:duration,direction:Double(rank%4)*90,amount:0.8,curve:Curve(type:.smooth))
        let local=beats.filter{active($0)}
        let accents=local.isEmpty ? [start]:local
        pulses(r.peaks.mapValues{($0*weight).clamped(0,1)},marks:accents,fps:fps)
        let strength=(template == .emotional || template == .cinema) ? 0.055:0.12
        let front=rank%2==0
        tracks["scale"]=[Key(0,front ? 1:1+strength,Curve(type:.smooth)),Key(1,front ? 1+strength:1)]
        if template == .velocity || template == .phonk || template == .lines {
            let a=map.at(0),b=map.at(1)
            map=[Key(0,a,Curve(type:.smooth)),Key(0.22,a+(b-a)*0.42),Key(0.77,a+(b-a)*0.63,Curve(type:.easeIn)),Key(1,b)]
        }
    }
}

struct CutReport {
    let options:[Arrangement]
    let report:SceneReview
    let mediaIDs:[UUID]
}
enum Montage {
    static func generate(_ movie:MovieProject,inputs:[UUID:Footage],style:Template,seconds:Double,mode:CutMode?=nil)throws->CutReport {
        let files=movie.sources.filter{$0.kind == .video && inputs[$0.id] != nil}
        let footage=files.compactMap{inputs[$0.id]}
        guard !footage.isEmpty else{throw Issue("Add and analyze a video first")}
        guard let lane=movie.lanes.first(where:{$0.role == .picture}),!lane.locked else{throw Issue("Unlock the primary video track")}
        let fixed=movie.ordered(lane.id).filter{$0.locked || $0.group != nil}
        let profile=movie.profile
        let example:Footage?=profile.enabled ? profile.reference.flatMap{inputs[$0]}:nil
        var seed=Score(media:footage,shots:[])
        seed.rules.mode=mode ?? style.recipe.pace
        seed.rules.hook=true;seed.rules.skipDuplicates=true
        seed.beats=movie.rhythm.beats.map{Double($0)/Double(movie.fps)}
        seed.accents=movie.rhythm.drops.map{Double($0)/Double(movie.fps)}
        for c in fixed {
            guard let i=files.firstIndex(where:{$0.id==c.asset}),let lo=c.map.map({$0.v}).min(),let hi=c.map.map({$0.v}).max() else{continue}
            seed.blocked.append(Piece(source:i,start:max(0,lo-0.03),end:hi+0.03))
        }
        let target=seconds.clamped(0.2,180)
        let plans=try DirectorCut.options(seed,seconds:target,look:style.recipe.index,reference:example,match:nil)
        var all=[Arrangement]()
        let fps=movie.fps
        let beatMarks=movie.rhythm.beats, drops=movie.rhythm.drops
        for (i,selection) in plans.enumerated() {
            var generated=[Clip](),position=0
            var shots=selection.shots
            if style == .emotional || style == .cinema {
                let byEnergy=shots.sorted{$0.confidence<$1.confidence}
                if byEnergy.count>2,let top=byEnergy.last {
                    shots=[top]+Array(byEnergy.dropLast())
                }
            }
            // Try the strongest image in the first three seconds even when the video has long quiet sections.
            if !seed.rules.ordered,let idx=shots.indices.max(by:{shots[$0].confidence<shots[$1].confidence}),idx>0,
               shots[idx].confidence>shots[0].confidence+0.16 {shots.swapAt(0,idx)}
            let limit=movie.frame(target)
            for (rank,shot) in shots.enumerated() {
                try Task.checkCancellation()
                for item in fixed where item.start<=position+1 && item.end>position {position=item.end}
                guard position<limit else{break}
                let room=(fixed.first{$0.start>position}?.start ?? limit)-position
                let factor=(example==nil ? 1:profile.pace)*style.recipe.speed
                var frames=min(limit-position,room,max(1,movie.frame(shot.duration/factor)))
                if position==0 {frames=min(frames,3*fps)}
                let aim=position+frames
                let candidates=(drops+beatMarks).filter{$0>position+max(2,fps/6) && $0<=min(limit,position+room) && abs($0-aim)<=max(1,min(fps/5,frames/4))}
                if let snapped=candidates.min(by:{abs($0-aim)<abs($1-aim)}) {frames=snapped-position}
                if frames<1 {continue}
                let file=files[shot.source]
                var c=Clip(lane:lane.id,asset:file.id,start:position,frames:frames,label:file.label)
                c.autoReason=shot.explanation;c.autoRating=shot.confidence;c.trackSubject=true
                let cutLength=min(shot.length,Double(frames)/Double(fps)*max(1.48,shot.rate*factor))
                c.map=[Key(0,shot.start),Key(1,shot.start+cutLength)]
                if !beatMarks.isEmpty {c.sound.volume=0.32}
                c.stylize(style,beats:beatMarks,fps:fps,rank:rank,weight:shot.emphasis)
                if let trace=shot.trace,example != nil {
                    let strength=profile.amplitude
                    let widths=trace.widths
                    var marks=[Key(0,shot.start)],sum=0.0
                    for (n,value) in widths.enumerated() {
                        sum+=value;marks.append(Key(Double(n+1)/Double(widths.count),shot.start+min(1,sum)*cutLength))
                    }
                    if !shot.noRetime {c.map=marks}
                    let magnitude=(trace.zoom*strength).clamped(-0.25,0.25)
                    c.tracks["scale"]=[Key(0,1+max(0,-magnitude)),Key(1,1+max(0,magnitude))]
                    c.set("contrast",profile.tone);c.set("saturation",profile.saturation);c.set("temp",profile.warmth*4)
                    c.transition.kind=position==0 ? .cut:profile.join
                    c.pulses(["shake":min(1,strength*0.68)],marks:trace.shakePositions.map{position+Int($0*Double(frames))},fps:fps)
                    c.pulses(["flash":min(0.76,strength*0.58)],marks:trace.flashPositions.map{position+Int($0*Double(frames))},fps:fps)
                }
                switch i {
                case 1:
                    c.transition.frames=max(1,c.transition.frames/2)
                    c.set("contrast",c.get("contrast")+0.07)
                    c.tracks["rotation"]=[Key(0,rank%2==0 ? -2:2,Curve(type:.easeOut)),Key(0.4,0)]
                case 2:
                    if position>0 && example==nil {c.transition.kind = .dissolve}
                    c.set("glow",0.12);c.set("shake",0);c.set("flash",0);c.set("saturation",c.get("saturation")*0.91)
                default:break
                }
                generated.append(c);position+=frames
            }
            guard !generated.isEmpty else{throw Issue("No suitable shots. Use a different clip or edit manually.")}
            all.append(Arrangement(name:["01","02","03"][i],clips:generated,style:style.rawValue))
        }
        return CutReport(options:all,report:plans[0].review,mediaIDs:files.map{$0.id})
    }
}
extension MovieProject {
    mutating func pick(_ index:Int)throws {
        guard options.indices.contains(index),let l=lanes.first(where:{$0.role == .picture}),!l.locked else{throw Issue("No editable sequence")}
        let pins=ordered(l.id).filter{$0.locked || $0.group != nil}
        let plan=options[index]
        clips.removeAll{$0.lane==l.id && !$0.locked && $0.group==nil}
        for take in plan.clips {
            guard take.lane==l.id else {throw Issue("Wrong destination track")}
            var pieces=[take]
            for pin in pins {
                pieces=pieces.flatMap{c->[Clip] in
                    if c.end<=pin.start || c.start>=pin.end {return [c]}
                    var parts=[Clip]()
                    if c.start<pin.start {parts.append(c.cropped(c.start,pin.start))}
                    if c.end>pin.end {parts.append(c.cropped(pin.end,c.end))}
                    return parts
                }
            }
            for var piece in pieces {
                if clip(piece.id) != nil {piece.id=UUID()}
                clips.append(piece)
            }
        }
        choice=index;style=plan.style;loop=style==Template.loop.rawValue
    }
    mutating func apply(_ plan:Plan,selected:Set<UUID>,edits:CutReport?=nil)throws {
        try plan.validate()
        if plan.generate {
            guard let edits else{throw Issue("Analyze the video before creating an edit")}
            options=edits.options;try pick(0)
        }
        if let loop=plan.loop {self.loop=loop}
        guard let lane=lanes.first(where:{$0.role == .picture}) else{throw Issue("No video track")}
        let useSelection = !plan.generate && !selected.isEmpty
        let targets=clips.filter{c in
            row(c.lane)?.role == .picture && !locked(c) && (useSelection ? selected.contains(c.id):c.lane==lane.id && c.group==nil)
        }.sorted{$0.start<$1.start}
        guard !targets.isEmpty else {throw Issue("Select an unlocked video or photo clip")}
        if let speed=plan.speed {
            for c in targets.reversed() {
                guard c.group==nil else{throw Issue("Ungroup to change duration")}
                try perform(.duration(c.id,max(1,Int((Double(c.frames)/speed).rounded()))))
            }
        }
        let fps=self.fps
        let beats=rhythm.beats
        let marks=plan.atDrop ? rhythm.drops:beats
        if !plan.beat.isEmpty && !targets.contains(where:{c in marks.contains(where:{clip(c.id)?.active($0)==true})}) {
            throw Issue("No matching beat or drop. Add a marker on an editable clip.")
        }
        for (i,target) in targets.enumerated() {
            try change(target.id){c in
                if !plan.generate,let style=plan.style {c.stylize(style,beats:beats,fps:fps,rank:i)}
                for (k,v) in plan.keys {c.set(k,v)}
                for k in plan.remove {c.set(k,Param.initial(k))}
                if let t=plan.join {c.transition.kind=t}
                if !plan.beat.isEmpty {c.pulses(plan.beat,marks:marks,fps:fps)}
            }
        }
        if !plan.generate,let v=plan.style {style=v.rawValue}
        if plan.generate,options.indices.contains(0) {
            options[0].clips=ordered(lane.id).filter{!$0.locked && $0.group==nil}
            for i in options.indices.dropFirst() {
                for k in options[i].clips.indices {
                    if !plan.beat.isEmpty {options[i].clips[k].pulses(plan.beat,marks:marks,fps:fps)}
                    if let t=plan.join {options[i].clips[k].transition.kind=t}
                    for (key,value) in plan.keys {options[i].clips[k].set(key,value)}
                    for key in plan.remove {options[i].clips[k].set(key,Param.initial(key))}
                }
            }
        }
    }
}
