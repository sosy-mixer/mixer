import Foundation

enum CutMode:String,CaseIterable,Codable,Identifiable {
    case balanced="Dengeli",action="Aksiyon",story="Hikâye"
    var id:String{rawValue}
    var explanation:String {
        switch self {
        case .balanced:return "Güçlü anlarla kısa tepkileri dengeler."
        case .action:return "Hızlı hareketi ve vuruşları öne çıkarır, duraklamaları kısaltır."
        case .story:return "Kaynak sırasını, bakışları ve sesli sahneleri korur."
        }
    }
    var hold:Double {self == .action ? 0.67:(self == .story ? 2.2:1.14)}
    var minimum:Double {self == .action ? 0.24:(self == .story ? 0.55:0.36)}
    var context:Double {self == .action ? 0.23:(self == .story ? 0.46:0.33)}
}
struct SelectionRules:Codable,Equatable {
    var mode=CutMode.balanced
    var ignoreTitles=true
    var skipDuplicates=true
    var keepSound=true
    var hook=true
    var chronological=false
    var protectQuiet=true
    var ordered:Bool {chronological || mode == .story}
}
enum Removal:String,Codable,CaseIterable,Identifiable {
    case empty="Boş görüntü"
    case credits="Jenerik veya yazı kartı"
    case hold="Uzun duraklama"
    case blur="Netlik düşük"
    case fragment="Çok kısa parça"
    case repeatShot="Tekrar"
    case manual="Sen çıkardın"
    var id:String {rawValue}
}
struct Piece:Codable,Hashable,Identifiable {
    let source:Int
    let start:Double
    let end:Double
    var id:String {"\(source)-\(start)-\(end)"}
    var length:Double {max(0,end-start)}
    func intersects(_ other:Piece)->Bool {
        source==other.source && min(end,other.end)-max(start,other.start)>0.00001
    }
    func minus(_ other:Piece)->[Piece] {
        guard intersects(other) else {return [self]}
        var left=[Piece]()
        if start<other.start {left.append(Piece(source:source,start:start,end:other.start))}
        if end>other.end {left.append(Piece(source:source,start:other.end,end:end))}
        return left
    }
}
struct Omitted:Codable,Identifiable {
    let piece:Piece
    let cause:Removal
    var id:String {piece.id+"-"+cause.rawValue}
}
struct SceneReview:Codable {
    var accepted=[Piece]()
    var omitted=[Omitted]()
    var usable:Double {accepted.reduce(0){$0+$1.length}}
    func duration(_ kind:Removal)->Double {omitted.reduce(0){$0+($1.cause==kind ? $1.piece.length:0)}}
    func reason(_ slot:Int,_ t:Double)->Removal? {
        omitted.first{$0.piece.source==slot && $0.piece.start<=t && $0.piece.end>t}?.cause
    }
}

extension SamplePoint {
    var activity:Double {
        if cut || m.flash != 0 {return 0}
        let move=abs(m.dx)+abs(m.dy)+abs(m.zoom)
        return min(1,max(0,m.difference*5.6+move*6.0+m.residual*1.55))
    }
    var texture:Double {
        min(1,m.sharpness*11)*0.36+min(1,m.contrast*4.4)*0.39+min(1,m.detailArea*1.35)*0.25
    }
    var flat:Bool {
        if m.contrast<0.022 && m.sharpness<0.008 {return true}
        return (m.luma<0.042 || m.luma>0.955) && m.contrast<0.073 && m.sharpness<0.014
    }
    var crowd:Bool {
        if textLines<3,let y=textY,(y<0.25 || y>0.84),textArea<0.18 {return false}
        return textLines>=6 || textArea>0.24 || (textLines>=3 && textArea>0.10)
    }
    var quality:Double {
        let contrast=1.0-min(1,abs(m.luma-0.47)*1.68)
        let subject=min(1,confidence*0.6+min(0.40,boxHeight))
        return max(0,min(1,texture*0.49+contrast*0.19+subject*0.18+min(1,m.saturation*2.5)*0.14))
    }
    func importance(_ rules:SelectionRules,_ match:SamplePoint?)->Double {
        if flat || m.flash != 0 {return 0}
        let movement=activity
        let motionWeight=rules.mode == .action ? 0.52:(rules.mode == .story ? 0.18:0.36)
        var score=quality*(0.83-motionWeight)+motionWeight*movement
        score+=rules.keepSound ? min(1,volume)*0.12:0
        score+=min(0.08,boxHeight*0.13)
        if cut {score*=0.62}
        if rules.ignoreTitles && crowd {score*=0.45}
        if let ref=match {
            let color=abs(m.luma-ref.m.luma)+abs(m.saturation-ref.m.saturation)
            let framing=abs(boxHeight-ref.boxHeight)+abs(x-ref.x)*0.45
            score+=max(-0.3,0.35-color*0.4-framing*0.23-abs(activity-ref.activity)*0.27)
        }
        return max(0,min(1,score))
    }
}

// Compare a sequence, not a single still. Insufficient texture never removes a clip.
struct VisualSequence {
    struct Key {
        let bits:UInt64
        let light:Double
        let chroma:Double
        let heat:Double
        func resembles(_ b:Key)->Bool {
            (bits ^ b.bits).nonzeroBitCount<=5 && abs(light-b.light)<0.065 &&
                abs(chroma-b.chroma)<0.09 && abs(heat-b.heat)<0.085
        }
    }
    let keys:[Key]
    let length:Double
    init(_ media:Footage,_ slice:Piece,count:Int=5) {
        length=slice.length
        keys=(0..<count).compactMap{ i in
            let p=media.point(slice.start+slice.length*(Double(i)+0.5)/Double(count))
            guard p.m.signature != 0, p.m.signature.nonzeroBitCount>=4, p.m.signature.nonzeroBitCount<=60 else{return nil}
            return Key(bits:p.m.signature,light:p.m.luma,chroma:p.m.saturation,heat:p.m.warmth)
        }
    }
    func resembles(_ other:VisualSequence)->Bool {
        guard keys.count>=4,keys.count==other.keys.count else{return false}
        guard abs(length-other.length)<max(0.15,min(length,other.length)*0.28) else{return false}
        var same=0
        for i in keys.indices where keys[i].resembles(other.keys[i]) {same+=1}
        return same*5>=keys.count*4
    }
}

enum SceneFilter {
    static func inspect(_ media:[Footage],rules:SelectionRules,forbidden:[Piece])throws->SceneReview {
        var report=SceneReview(), seen=[VisualSequence]()
        for (slot,clip) in media.enumerated() {
            try Task.checkCancellation()
            guard !clip.points.isEmpty else{continue}
            let all=Piece(source:slot,start:0,end:clip.length)
            let signature=VisualSequence(clip,all,count:11)
            if rules.skipDuplicates && seen.contains(where:{$0.resembles(signature)}) {
                report.omitted.append(Omitted(piece:all,cause:.repeatShot));continue
            }
            seen.append(signature)
            let frames=clip.points,n=clip.count
            var flags=[Removal?](repeating:nil,count:n)
            func time(_ i:Int)->Double {
                if i<=0 {return 0}
                return i<n ? min(clip.length,max(0,frames[i].t)):clip.length
            }
            func mask(_ kind:Removal,_ minimum:Double,_ padding:Double=0,
                      when test:(SamplePoint)->Bool) throws {
                var i=0
                while i<n {
                    if i%512==0 {try Task.checkCancellation()}
                    if flags[i] != nil || !test(frames[i]) {i+=1;continue}
                    let first=i
                    i+=1
                    while i<n && flags[i]==nil && !frames[i].cut && test(frames[i]) {i+=1}
                    let a=time(first),b=time(i)
                    if b-a+0.000001<minimum {continue}
                    let head=first>0 && !frames[first].cut ? padding:0
                    let tail=i<n && !frames[i].cut ? padding:0
                    for j in first..<i where time(j)>=a+head-0.00001 && time(j+1)<=b-tail+0.00001 {
                        flags[j]=kind
                    }
                }
            }
            try mask(.empty,0.09){$0.flat}
            if rules.ignoreTitles {
                try mask(.credits,0.34){f in
                    f.crowd && (f.activity<0.16 || f.textArea>0.27) && f.boxHeight<0.56
                }
            }
            try mask(.blur,0.48){f in
                f.m.sharpness<0.006 && f.m.contrast<0.087 && f.m.detailArea<0.07 && f.activity<0.12 && f.boxHeight<0.16
            }
            try mask(.hold,rules.mode.hold,rules.mode == .story ? 0.24:0.12){f in
                let sound=rules.keepSound && f.volume>0.24
                let caption=f.textY != nil && !f.crowd
                let expressive=f.boxHeight>0.21 && f.quality>0.44
                if rules.mode == .story && (sound || caption || expressive){return false}
                if rules.mode == .balanced && (sound && (caption || expressive)){return false}
                return f.activity < (rules.mode == .action ? 0.068:0.026)
            }
            if rules.mode == .action {
                try mask(.hold,0.92,0.10){$0.activity<0.115 && $0.volume<0.15 && $0.boxHeight<0.18}
            }
            var i=0
            let banned=forbidden.filter{$0.source==slot && $0.end>$0.start}
            while i<n {
                if i%256==0 {try Task.checkCancellation()}
                let first=i,why=flags[i]
                i+=1
                while i<n && flags[i]==why && (why != nil || !frames[i].cut) {i+=1}
                let p=Piece(source:slot,start:time(first),end:time(i))
                if p.length<0.00001 {continue}
                if let why {report.omitted.append(Omitted(piece:p,cause:why));continue}
                var rest=[p]
                for block in banned {
                    for part in rest where part.intersects(block) {
                        let slice=Piece(source:slot,start:max(part.start,block.start),end:min(part.end,block.end))
                        report.omitted.append(Omitted(piece:slice,cause:.manual))
                    }
                    rest=rest.flatMap{$0.minus(block)}
                }
                for part in rest {
                    let floor=min(clip.length,rules.mode.minimum)
                    if part.length+0.0001<floor {report.omitted.append(Omitted(piece:part,cause:.fragment))}
                    else {report.accepted.append(part)}
                }
            }
        }
        report.omitted.sort{($0.piece.source,$0.piece.start)<($1.piece.source,$1.piece.start)}
        return report
    }
}

// A user's manual choice wins even when it lies inside an automatic rejection.
// Leave the original report intact for the next rebuild or unlock.
extension Score {
    var reviewed:SceneReview {
        var result=review
        for item in shots where item.pinned {
            let p=item.region
            var left=[Omitted]()
            for o in result.omitted {
                if o.piece.intersects(p) {
                    let restored=Piece(source:p.source,start:max(o.piece.start,p.start),end:min(o.piece.end,p.end))
                    result.accepted.append(restored)
                    left.append(contentsOf:o.piece.minus(p).map{Omitted(piece:$0,cause:o.cause)})
                }else{left.append(o)}
            }
            result.omitted=left
        }
        return result
    }
    // Apply current locks to another cut without rebuilding unrelated manual changes.
    func carryingLocks(from active:Score)->Score {
        var next=self
        let pins=active.shots.enumerated().filter{$0.element.pinned}
        let ids=Set(pins.map{$0.element.id})
        next.shots.removeAll{shot in
            ids.contains(shot.id) || pins.contains(where:{$0.element.region.intersects(shot.region)})
        }
        for i in next.shots.indices {next.shots[i].pinned=false}
        for entry in pins {
            next.shots.insert(entry.element,at:min(next.shots.count,entry.offset))
        }
        return next
    }
}
