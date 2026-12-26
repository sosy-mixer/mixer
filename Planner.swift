import Foundation
#if canImport(UIKit)
import AVFoundation
import UIKit
#endif

let looks=["Rage","AMV","Phonk","Emotional","Manga","Cinematic","Dark Aura","Clean"]
let effects=["Speed Ramp","Motion Blur","Beat Shake","RGB Split","Flash","Glow","Velocity","Manga Panel","3D Zoom","Impact","Glitch","VHS","Mask"]
let defaultsFX:[[Int]]=[[0,2,9],[1,5,8],[2,3,6,10],[5],[7,9,12],[1,8],[3,5,11],[]]

struct CaptionCue:Codable {
    var start:Double
    var end:Double
    var text:String
}
struct Shot:Identifiable,Codable {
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
    var pinned=false
    var confidence=0.0
    var explanation="Elle seçildi"
    var emphasis=1.0
    var strengthOverride:Double?
    var focusY=0.0
    var muted=false
    var noRetime=false
    var noEffects=false
    var dynamicTitles=[CaptionCue]()
    var customCurve:[SpeedSlice]?
    var region:Piece {Piece(source:source,start:start,end:start+length)}
    private enum CodingKeys:String,CodingKey {
        case id,source,start,length,rate,focus,pan,title,offset,zoom,dim,trace,pinned,confidence,explanation
        case emphasis,strengthOverride,focusY,muted,noRetime,noEffects,dynamicTitles,customCurve
    }
    var duration:Double {length/max(0.1,rate)}
}

struct ColorMatch:Codable {
    var contrast=1.0
    var saturation=1.0
    var warmth=0.0
    var captions=0.11
}

struct Score:Codable {
    var media:[Footage]=[]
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
    var rules=SelectionRules()
    var blocked=[Piece]()
    var review=SceneReview()
    var accents=[Double]()
    var ducking=true
    var allBeats=[Double]()
    var allAccents=[Double]()
    var musicStart=0.0
    var musicDuration=0.0
    var captionScale=1.0
    var manualCaptionHeight:Double?
    var captionType=0
    var framing=0
    var transition=0
    var exposure=0.0
    var vibrance=1.0
    var temperature=0.0
    var clarity=0.0
    var vignette=0.0
    // The document stores media once and restores the derived analysis separately.
    private enum CodingKeys:String,CodingKey {
        case shots,look,fx,strength,original,backing,beats,grade,variant,loop,rules,blocked,accents,ducking
        case allBeats,allAccents,musicStart,musicDuration,captionScale,manualCaptionHeight,captionType
        case framing,transition,exposure,vibrance,temperature,clarity,vignette
    }
    var hasCaptions:Bool {shots.contains{!$0.title.isEmpty || !$0.dynamicTitles.isEmpty}}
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
    static func bestLook(_ f:Footage)->Int {
        if f.color<0.045 && f.contrast>0.23 {return 4}
        if f.pace<0.75 && f.energy>0.24 {return 0}
        if f.shakes>2 && f.pace<1.9 {return 2}
        if (f.points.first?.m.luma ?? 1) < 0.21 && f.energy>0.11 {return 6}
        if f.energy<0.09 && f.pace>3 {return 3}
        if f.contrast<0.19 && f.pace>2.4 {return 5}
        return f.energy<0.14 ? 7:1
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
        guard !base.media.isEmpty,looks.indices.contains(look),seconds.isFinite else {throw Issue("Önce klip ekle.")}
        let template=reference.map{Inspiration($0)}
        let library=try HighlightBank(base,match:match)
        var versions=[Score]()
        for i in 0..<3 {
            try Task.checkCancellation()
            var edit=base
            edit.look=look
            edit.variant=i
            edit.review=library.report
            edit.fx=Set(defaultsFX[look])
            if let r=template {
                edit.fx.formUnion(r.extra);edit.grade=r.grade;edit.strength=r.power
            } else {edit.grade=ColorMatch()}
            if i==1 {edit.fx.insert(8);edit.strength=min(1,edit.strength+0.10)}
            if i==2 {edit.fx.remove(2);edit.fx.remove(9);edit.strength=max(0.12,edit.strength-0.16)}
            if base.rules.mode == .story && base.rules.protectQuiet {
                edit.fx.subtract([4,9,10]);edit.strength=min(0.68,edit.strength)
            }
            edit.shots=try library.arrange(edit,seconds:seconds,reference:template)
            versions.append(edit)
        }
        return versions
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
