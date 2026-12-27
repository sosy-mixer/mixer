import Foundation

struct Issue: LocalizedError {
    let text: String
    init(_ text: String) { self.text = text }
    var errorDescription: String? { text }
}
extension Comparable {
    func clamped(_ lo: Self, _ hi: Self) -> Self { min(max(self,lo),max(lo,hi)) }
}
enum Kind: String, Codable, CaseIterable { case video, photo, audio, reference, font, cube, captions }
enum Role: String, Codable, CaseIterable { case picture, audio, text, effect }
enum Format: String, Codable, CaseIterable {
    case vertical="9:16", landscape="16:9", square="1:1", post="4:5"
    var ratio: Double {
        switch self {case .vertical:return 9.0/16; case .landscape:return 16.0/9; case .square:return 1; case .post:return 0.8}
    }
    func canvas(_ short: Int) -> (Int,Int) {
        func even(_ x:Double)->Int {Int((x/2).rounded())*2}
        return ratio>1 ? (even(Double(short)*ratio),short):(short,even(Double(short)/ratio))
    }
}
enum Interpolation: String, Codable, CaseIterable { case sample, blend, flow }
enum Matte: String, Codable, CaseIterable { case off, rectangle, circle, linear, freeform, chroma, subject }
enum Compositing: String, Codable, CaseIterable { case normal, screen, multiply, overlay, add, lighten, darken, difference, softLight }
enum Join: String, Codable, CaseIterable { case cut, dissolve, black, flash, whip, zoom, spin, blur, glitch, reveal, match }
enum TypeMotion: String, Codable, CaseIterable { case still, typewriter, kinetic, karaoke }
enum Easing: String, Codable, CaseIterable { case linear, easeIn, easeOut, smooth, bezier }
struct XY: Codable, Equatable {
    var x: Double
    var y: Double
    init(_ x:Double,_ y:Double){self.x=x;self.y=y}
    func mix(_ b:XY,_ t:Double)->XY { XY(x+(b.x-x)*t,y+(b.y-y)*t) }
    var normalized:Bool { (0...1).contains(x) && (0...1).contains(y) }
}
struct Curve: Codable, Equatable {
    var type:Easing = .linear
    var a=XY(0.22,0.12)
    var b=XY(0.72,0.94)
    var controls:(XY,XY) {
        switch type {
        case .linear:return (XY(0,0),XY(1,1))
        case .easeIn:return (XY(0.42,0),XY(1,1))
        case .easeOut:return (XY(0,0),XY(0.58,1))
        case .smooth:return (XY(0.42,0),XY(0.58,1))
        case .bezier:return (a,b)
        }
    }
    func parameter(_ u:Double)->Double {
        let (a,b)=controls
        var lo=0.0,hi=1.0
        for _ in 0..<32 {
            let t=(lo+hi)*0.5, r=1-t
            let x=3*r*r*t*a.x + 3*r*t*t*b.x + t*t*t
            if x<u {lo=t} else {hi=t}
        }
        return (lo+hi)/2
    }
    func value(_ u:Double)->Double {
        if type == .linear || u<=0 || u>=1 {return u.clamped(0,1)}
        let (a,b)=controls,t=parameter(u),r=1-t
        return 3*r*r*t*a.y + 3*r*t*t*b.y + t*t*t
    }
    // Split the cubic exactly so cropping a clip never re-eases its first or last interval.
    func split(_ u:Double)->(Curve,Curve) {
        if type == .linear || u<=0 || u>=1 {return (self,self)}
        let (a,b)=controls, t=parameter(u),zero=XY(0,0),one=XY(1,1)
        let p=zero.mix(a,t),q=a.mix(b,t),r=b.mix(one,t),s=p.mix(q,t),w=q.mix(r,t)
        let z=s.mix(w,t)
        func scale(_ p:XY, _ from:XY, _ to:XY)->XY {
            XY(((p.x-from.x)/max(1e-12,to.x-from.x)).clamped(0,1),((p.y-from.y)/max(1e-12,to.y-from.y)).clamped(0,1))
        }
        return (Curve(type:.bezier,a:scale(p,zero,z),b:scale(s,zero,z)),
                Curve(type:.bezier,a:scale(w,z,one),b:scale(r,z,one)))
    }
}
struct Key: Codable, Equatable {
    var u:Double
    var v:Double
    var curve:Curve
    init(_ u:Double,_ v:Double,_ curve:Curve=Curve()){self.u=u;self.v=v;self.curve=curve}
}
extension Array where Element==Key {
    func insertion(_ u:Double)->Int {
        var lo=0,hi=count
        while lo<hi {let i=(lo+hi)/2;if self[i].u<u {lo=i+1}else{hi=i}}
        return lo
    }
    func at(_ u:Double,default fallback:Double=0)->Double {
        if isEmpty {return fallback}
        let i=insertion(u)
        if i==0 {return self[0].v}
        if i==count {return self[i-1].v}
        let a=self[i-1],b=self[i]
        let phase=(u-a.u)/Swift.max(1e-12,b.u-a.u)
        return a.v+(b.v-a.v)*a.curve.value(phase)
    }
    mutating func upsert(_ k:Key,within tolerance:Double=0.0000001) {
        removeAll{abs($0.u-k.u)<=tolerance}
        insert(k,at:insertion(k.u))
    }
    func portion(_ start:Double,_ end:Double)->[Key] {
        if isEmpty || end<=start {return []}
        var all=self
        for edge in [start,end] {
            let i=all.insertion(edge)
            if i<all.count && abs(all[i].u-edge)<0.000000001 {continue}
            var fresh=Key(edge,all.at(edge))
            if i>0 && i<all.count {
                let before=all[i-1]
                let halves=before.curve.split((edge-before.u)/(all[i].u-before.u))
                all[i-1].curve=halves.0;fresh.curve=halves.1
            }
            all.insert(fresh,at:i)
        }
        return all.filter{$0.u>=start && $0.u<=end}.map{Key(($0.u-start)/(end-start),$0.v,$0.curve)}
    }
    var wellFormed:Bool {
        var previous = -1.0
        for k in self {
            if !(0...1).contains(k.u) || !k.v.isFinite || k.u<=previous || !k.curve.a.normalized || !k.curve.b.normalized {return false}
            previous=k.u
        }
        return true
    }
}

struct Crossing: Codable, Equatable {
    var kind:Join = .cut
    var frames:Int=7
    var direction:Double=0
    var amount:Double=1
    var curve=Curve(type:.smooth)
}
struct Spoken: Codable, Equatable, Identifiable {
    var id=UUID()
    var t:Double
    var end:Double
    var text:String
}
struct Words: Codable, Equatable {
    var string=""
    var family=""
    var faceID:UUID?
    var color="FFFFFF"
    var accent="FFE855"
    var border="15141B"
    var gradient=false
    var shadow=true
    var motion:TypeMotion = .still
    var tokens=[Spoken]()
    var language="tr-TR"
    var isCaption=false
}
struct Sound: Codable, Equatable {
    var mute=false
    var volume=1.0
    var fadeIn=0.0
    var fadeOut=0.0
    var bands=Array(repeating:0.0,count:10)
    var bass=0.0
    var compressor=0.0
    var ceiling=0.0
    var noise=0.0
    var iso=false
    var normalize=false
    var preservePitch=true
}
struct Source: Codable, Equatable, Identifiable {
    var id=UUID()
    var kind:Kind
    var label:String
    var name:String
    var duration:Double=0
    var firstPTS=0.0
    var sound=false
    var favorite=false
    var wave=[Float]()
    var peak=0.0
    var waveStep=0.02
    var beats=[Double]()
    var drops=[Double]()
    var bass=[Double]()
    var bpm=0.0
    var pixelsX=0
    var pixelsY=0
}
struct Lane: Codable, Equatable, Identifiable {
    var id=UUID()
    var role:Role
    var name:String
    var locked=false
    var muted=false
    var hidden=false
}
enum Param {
    static let motion=["x","y","scale","rotation","opacity","cropX","cropY","cropW","cropH"]
    static let fx=["motion","glow","bloom","rgb","aberration","shake","lens","grain","vignette","trail","flash","punch","impact","lines","manga"]
    static let color=["exposure","contrast","saturation","highlights","shadows","temp","tint","hue","hslS","hslL","hueTarget","hueWidth","red","green","blue","master","lutMix"]
    static let mask=["maskX","maskY","maskW","maskH","angle","feather","tolerance","spill"]
    static let enhance=["stabilize","sharp","denoise","upscale"]
    static let type=["size","spacing","stroke","shadow"]
    static let all=Set(motion+fx+color+mask+enhance+type+ToneCurve.allKeys)
    static func initial(_ key:String)->Double {
        switch key {
        case "scale","opacity","cropW","cropH","contrast","saturation","lutMix":return 1
        case _ where key.hasSuffix("_white"):return 1
        case _ where key.hasSuffix("_low"):return 0.25
        case _ where key.hasSuffix("_high"):return 0.75
        case "red","green","blue","master","maskX","maskY","cropX","cropY":return 0.5
        case "maskW","maskH":return 0.6
        case "feather":return 0.04
        case "hueWidth":return 0.17
        case "spill":return 0.3
        case "tolerance":return 0.24
        case "size":return 0.068
        case "shadow":return 0.65
        default:return 0
        }
    }
    static func bounds(_ name:String)->ClosedRange<Double> {
        switch name {
        case "x","y":return -1.5...1.5
        case "scale":return 0.02...5
        case "cropW","cropH","maskW","maskH":return 0.01...1
        case "rotation","angle":return -360...360
        case "contrast","saturation":return 0...2
        case "exposure":return -3...3
        case "lens","temp","tint","hue","hslS","hslL","shadows","highlights":return -1...1
        case "hueWidth":return 0.01...0.5
        case "size":return 0.014...0.25
        case "spacing":return -0.05...0.16
        case "stroke":return 0...14
        default:return 0...1
        }
    }
}
struct Clip: Codable, Equatable, Identifiable {
    var id=UUID()
    var lane:UUID
    var asset:UUID?
    var start:Int
    var frames:Int
    var label=""
    var locked=false
    var group:UUID?
    var audioLink:UUID?
    var map=[Key]()
    var values=[String:Double]()
    var tracks=[String:[Key]]()
    var sound=Sound()
    var words=Words()
    var transition=Crossing()
    var interpolation:Interpolation = .sample
    var mask:Matte = .off
    var path=[XY]()
    var invert=false
    var keyColor="00FF00"
    var blend:Compositing = .normal
    var lut:UUID?
    var fit=false
    var trackSubject=false
    var autoReason=""
    var autoRating=0.0
    var tag=""
    var end:Int { start+frames }
    func active(_ f:Int)->Bool { start<=f && f<end }
    func phase(_ f:Int)->Double { (Double(f-start)/Double(max(1,frames))).clamped(0,1) }
    func time(_ f:Int)->Double {map.at(phase(f))}
    // Source ranges are half-open. On a reverse shot, frame zero is the last
    // chosen source frame instead of the frame just outside the trim.
    func videoTime(_ f:Int)->Double {
        let t=time(f)
        if map.count<2 || f>=end{return t}
        return min(t,time(f+1))
    }
    func get(_ key:String,_ u:Double=0)->Double {
        tracks[key]?.at(u,default:values[key] ?? Param.initial(key)) ?? values[key] ?? Param.initial(key)
    }
    mutating func set(_ key:String,_ value:Double,_ u:Double?=nil,_ curve:Curve?=nil) {
        let range=Param.bounds(key),v=value.clamped(range.lowerBound,range.upperBound)
        if let u {
            var t=tracks[key] ?? []
            let k=Key(u.clamped(0,1),v,curve ?? t.first(where:{abs($0.u-u)<0.00001})?.curve ?? Curve())
            t.upsert(k)
            tracks[key]=t
        } else {values[key]=v;tracks[key]=nil}
    }
    func cropped(_ from:Int,_ until:Int)->Clip {
        var c=self
        let a=Double(from-start)/Double(frames),b=Double(until-start)/Double(frames)
        c.start=from;c.frames=until-from
        c.map=map.portion(a,b)
        c.tracks=tracks.mapValues{$0.portion(a,b)}
        if from>start {c.transition.kind = .cut}
        c.transition.frames=min(c.frames,c.transition.frames)
        c.words.tokens=words.tokens.compactMap {w in
            let l=max(w.t,a),r=min(w.end,b)
            guard r>l else{return nil}
            var copy=w;copy.t=(l-a)/(b-a);copy.end=(r-a)/(b-a);return copy
        }
        if !words.tokens.isEmpty {c.words.string=c.words.tokens.map{$0.text}.joined(separator:" ")}
        return c
    }
    mutating func setSpan(_ newStart:Int,_ newEnd:Int) {
        let previous=self
        let lo=max(start,newStart),hi=min(end,newEnd)
        let cropped=lo<hi ? self.cropped(lo,hi):self
        self=cropped
        if !map.isEmpty {
            func slope(_ a:Key,_ b:Key)->Double{ (b.v-a.v)/max(0.000001,(b.u-a.u)*Double(previous.frames)) }
            var points=map.map {Key((Double(cropped.start-newStart)+$0.u*Double(cropped.frames))/Double(newEnd-newStart),$0.v,$0.curve)}
            if newStart<lo && previous.map.count>1 {
                let delta=Double(newStart-previous.start)*slope(previous.map[0],previous.map[1])
                points.insert(Key(0,previous.map[0].v+delta),at:0)
            }
            if newEnd>hi && previous.map.count>1 {
                let last=previous.map.count-1
                let delta=Double(newEnd-previous.end)*slope(previous.map[last-1],previous.map[last])
                points.append(Key(1,previous.map[last].v+delta))
            }
            map=points
        }
        start=newStart;frames=newEnd-newStart
    }
}
struct Rhythm: Codable, Equatable {
    var beats=[Int]()
    var drops=[Int]()
    var bass=[Int]()
    var bpm=0.0
    var source:UUID?
}
struct Profile: Codable, Equatable {
    var reference:UUID?
    var cuts=[Double]()
    var zoom=[Double]()
    var shakes=[Double]()
    var speed=[Double]()
    var tone=1.0
    var saturation=1.0
    var warmth=0.0
    var join:Join = .cut
    var text:TypeMotion = .still
    var beatAgreement=0.0
    var pace=1.0
    var amplitude=1.0
    var enabled=false
}
struct Arrangement: Codable, Equatable, Identifiable {
    var id=UUID()
    var name:String
    var clips:[Clip]
    var style:String
}
struct Audit: Codable, Equatable, Identifiable {
    var id=UUID()
    var date=Date()
    var title:String
    var changes:[UUID]
}
struct MovieProject: Codable, Equatable, Identifiable {
    var id=UUID()
    var name:String
    var folder=""
    var modified=Date()
    var fps=30
    var format:Format = .vertical
    var sources=[Source]()
    var lanes=[Lane(role:.picture,name:"V1"),Lane(role:.audio,name:"A1"),Lane(role:.text,name:"T1"),Lane(role:.effect,name:"FX1")]
    var clips=[Clip]()
    var rhythm=Rhythm()
    var profile=Profile()
    var options=[Arrangement]()
    var choice:Int?
    var log=[Audit]()
    var loop=false
    var style="Manual"
    var lastFrame:Int=0
    var duration:Int {clips.map{$0.end}.max() ?? 0}
    var seconds:Double {Double(duration)/Double(fps)}
    func source(_ id:UUID?)->Source? {sources.first{$0.id==id}}
    func row(_ id:UUID)->Lane? {lanes.first{$0.id==id}}
    func locked(_ c:Clip)->Bool {c.locked || row(c.lane)?.locked==true}
    func ordered(_ lane:UUID)->[Clip] {clips.filter{$0.lane==lane}.sorted{$0.start<$1.start}}
    func clip(_ id:UUID?)->Clip? {clips.first{$0.id==id}}
    func at(_ f:Int,_ role:Role)->[Clip] {
        lanes.filter{$0.role==role && !$0.hidden}.compactMap{row in clips.first{$0.lane==row.id && $0.active(f)}}
    }
    var analysisSources:Set<UUID> {
        var required=Set(clips.filter{$0.trackSubject || $0.get("stabilize")>0 || $0.tracks["stabilize"] != nil}.compactMap{$0.asset})
        // Match cuts need feature coordinates from both sides of a cut.
        for lane in lanes where lane.role == .picture {
            let items=ordered(lane.id)
            for i in items.indices where i>0 && items[i].transition.kind == .match && items[i-1].end==items[i].start {
                for c in [items[i-1],items[i]] {if let id=c.asset {required.insert(id)}}
            }
        }
        return required
    }
    func frame(_ t:Double)->Int {Int((t*Double(fps)).rounded())}
    func check(_ prior:MovieProject?=nil,allowLocks:Bool=false)throws {
        guard [24,25,30,60].contains(fps),name.count<=160,folder.count<=100,sources.count<=600,
              lanes.count<=80,clips.count<=12000,options.count<=3,Set(sources.map{$0.id}).count==sources.count,
              Set(lanes.map{$0.id}).count==lanes.count,Set(clips.map{$0.id}).count==clips.count,
              lanes.contains(where:{$0.role == .picture}),lastFrame>=0,lastFrame<=10_368_000,
              log.count<=1000,Set(options.map{$0.id}).count==options.count,Set(lanes.map{$0.name}).count==lanes.count,
              lanes.allSatisfy({!$0.name.isEmpty && $0.name.count<64}),
              (rhythm.beats+rhythm.bass+rhythm.drops).allSatisfy({(0...10_368_000).contains($0)}),
              (0...100_000).contains(rhythm.bpm),(0.1...5).contains(profile.pace),(0...4).contains(profile.amplitude),
              (0...4).contains(profile.tone),(0...4).contains(profile.saturation),abs(profile.warmth)<=4 else{throw Issue("Invalid project structure")}
        for m in sources {
            guard m.duration.isFinite,m.duration>=0,m.duration<=86400,m.name==URL(fileURLWithPath:m.name).lastPathComponent,
                  UUID(uuidString:(m.name as NSString).deletingPathExtension) != nil,!m.name.contains("\\"),!m.name.contains("/"),
                  !m.name.contains("\u{0}"),m.name.utf8.count<128,m.label.count<=1024,m.waveStep>=0.000001,
                  (0...65536).contains(m.pixelsX),(0...65536).contains(m.pixelsY),abs(m.firstPTS)<1_000_000,
                  (0...10000).contains(m.bpm),m.peak>=0,m.peak<1e5,m.wave.allSatisfy({$0>=0 && $0<=1}),
                  (m.beats+m.bass+m.drops).allSatisfy({$0>=0 && $0<=86402}) else {throw Issue("Invalid local asset")}
        }
        for c in clips {
            guard let row=row(c.lane),c.start>=0,c.start<=5_184_000,c.frames>0,c.frames<=5_184_000,
                  c.transition.frames>=0,c.transition.frames<=5_184_000,c.transition.amount>=0,c.transition.amount<=1,
                  c.map.wellFormed,c.sound.bands.count==10,c.sound.bands.allSatisfy({abs($0)<=24}),c.sound.volume>=0,c.sound.volume<=4,
                  abs(c.transition.direction)<=360,c.transition.curve.a.normalized,c.transition.curve.b.normalized,
                  [c.sound.bass,c.sound.compressor,c.sound.noise].allSatisfy({(0...1).contains($0)}),
                  (-48...0).contains(c.sound.ceiling),[c.sound.fadeIn,c.sound.fadeOut].allSatisfy({(0...500000).contains($0)}),
                  c.words.string.count<20000,c.words.tokens.count<=6000,c.path.count<=5000,c.path.allSatisfy({$0.normalized}),
                  c.words.tokens.allSatisfy({$0.t>=0 && $0.end<=1 && $0.t<$0.end && $0.text.count<=4000}),
                  Set(c.words.tokens.map{$0.id}).count==c.words.tokens.count,c.words.family.count<=240,c.words.language.count<=48,
                  c.words.color.count<=12,c.words.accent.count<=12,c.words.border.count<=12,c.keyColor.count<=12,
                  c.tracks.allSatisfy({(key,t) in Param.all.contains(key) && t.wellFormed && t.allSatisfy{Param.bounds(key).contains($0.v)}}),
                  c.values.allSatisfy({Param.all.contains($0.key) && Param.bounds($0.key).contains($0.value)}) else{throw Issue("Invalid clip parameters")}
            if row.role == .picture || row.role == .audio {
                guard let m=source(c.asset),
                      (row.role == .picture ? [.photo,.video].contains(m.kind):m.sound && [.video,.audio].contains(m.kind)),
                      c.map.count>=2,c.map.first?.u==0,c.map.last?.u==1,
                      c.map.allSatisfy({$0.v >= -0.000001 && $0.v<=m.duration+0.0001}) else{throw Issue("Insufficient source handles or missing media")}
            }
            if let lut=c.lut,source(lut)?.kind != .cube {throw Issue("LUT missing")}
            if let font=c.words.faceID,source(font)?.kind != .font {throw Issue("Font missing")}
        }
        let pairs=Dictionary(grouping:clips.filter{$0.audioLink != nil},by:{$0.audioLink!})
        for group in pairs.values {
            guard group.count==2,group[0].lane != group[1].lane,group[0].group==group[1].group,group[0].group != nil,
                  group[0].start==group[1].start,group[0].frames==group[1].frames,
                  group[0].map==group[1].map,group[0].asset==group[1].asset else{throw Issue("Linked audio is out of sync")}
        }
        for lane in lanes {
            let items=ordered(lane.id)
            for (a,b) in zip(items,items.dropFirst()) where a.end>b.start {throw Issue("Clips overlap on "+lane.name)}
        }
        if let prior,!allowLocks {
            for l in prior.lanes where l.locked {guard row(l.id)==l else{throw Issue("Locked track")}}
            for c in prior.clips where prior.locked(c) {
                guard self.clip(c.id)==c else{throw Issue("Locked clip")}
            }
            for c in clips where prior.row(c.lane)?.locked==true && prior.clip(c.id)==nil {throw Issue("Locked track")}
        }
    }
}

// Five independent luminance knots per curve. A shape-preserving piecewise cubic
// is evaluated by the graph and the color cube so the two cannot drift apart.
struct ToneCurve {
    static let channels=["master","red","green","blue"]
    static func fields(_ channel:String)->[String] { [channel+"_black",channel+"_low",channel,channel+"_high",channel+"_white"] }
    static let allKeys=channels.flatMap{fields($0)}
    let values:[Double]
    private let slopes:[Double]
    init(_ clip:Clip,channel:String,phase:Double){
        let knots=Self.fields(channel).map{clip.get($0,phase)}
        values=knots
        var tangents=[Double]()
        for i in 0..<5 {
            let l=knots[max(1,i)]-knots[max(0,i-1)]
            let r=knots[min(4,i+1)]-knots[min(3,i)]
            tangents.append(l*r<=0 ? 0:2*l*r/(l+r))
        }
        slopes=tangents
    }
    func value(_ input:Double)->Double {
        let x=input.clamped(0,1)*4
        let i=min(3,Int(x)),v=x-Double(i),w=1-v
        let left=values[i]*w*w*(1+2*v)+slopes[i]*v*w*w
        let right=values[i+1]*v*v*(1+2*w)-slopes[i+1]*w*v*v
        return (left+right).clamped(0,1)
    }
}
