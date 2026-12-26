import Foundation

struct SpeedSlice:Codable {
    let image:Double
    let output:Double
    static let identity=SpeedSlice(image:1,output:1)
}

extension Shot {
    func curve(_ fx:Set<Int>)->[SpeedSlice] {
        if let customCurve,!customCurve.isEmpty {return customCurve}
        if noRetime || noEffects || length<0.35 || (!fx.contains(0) && !fx.contains(6)){return [.identity]}
        if let trace {return trace.widths.map{SpeedSlice(image:$0,output:0.25)}}
        let times=fx.contains(0) ? [0.15,0.25,0.40,0.20]:[0.33,0.17,0.17,0.33]
        return times.map{SpeedSlice(image:0.25,output:$0)}
    }
    var captions:[CaptionCue] {
        if !dynamicTitles.isEmpty{return dynamicTitles}
        return title.isEmpty ? []:[CaptionCue(start:0,end:1,text:title)]
    }
    // A split uses the same source mapping as AVMutableComposition, even during a speed ramp.
    func portion(_ from:Double,_ until:Double,fx:Set<Int>)->Shot? {
        let a=min(1,max(0,from)),b=min(1,max(0,until))
        guard b>a, duration*(b-a)>=0.10 else{return nil}
        var prior=0.0,x0=0.0,segments=[SpeedSlice](),span=0.0
        for s in curve(fx) where s.output>0 && s.image>0 {
            let end=prior+s.output
            x0+=min(1,max(0,(a-prior)/s.output))*s.image
            let dt=min(b,end)-max(a,prior)
            if dt>0.000001 {
                let width=dt*s.image/s.output
                span+=width;segments.append(SpeedSlice(image:width,output:dt))
            }
            prior=end
        }
        guard length*span>=0.06 else{return nil}
        var part=self
        part.id=UUID();part.start=start+length*x0;part.length=length*span
        part.rate=part.length/(duration*(b-a))
        part.customCurve=segments.map{SpeedSlice(image:$0.image/span,output:$0.output/(b-a))}
        part.dynamicTitles=dynamicTitles.compactMap{cue in
            let l=max(cue.start,a),r=min(b,cue.end)
            guard r>l else{return nil}
            return CaptionCue(start:(l-a)/(b-a),end:(r-a)/(b-a),text:cue.text)
        }
        if !dynamicTitles.isEmpty {part.title=part.dynamicTitles.map{$0.text}.joined(separator:" ")}
        if var tr=trace {
            tr.flashPositions=tr.flashPositions.filter{$0>=a && $0<b}.map{($0-a)/(b-a)}
            tr.shakePositions=tr.shakePositions.filter{$0>=a && $0<b}.map{($0-a)/(b-a)}
            part.trace=tr
        }
        #if canImport(UIKit)
        part.image=nil
        #endif
        part.pinned=true;part.explanation="Elle bölündü"
        return part
    }
}

extension Score {
    mutating func shiftMusic(to requested:Double) {
        musicStart=max(0,min(requested,max(0,musicDuration-0.15)))
        let offset=musicStart
        beats=allBeats.filter{$0>=offset}.map{$0-offset}
        accents=allAccents.filter{$0>=offset}.map{$0-offset}
    }
    var titlesOnTimeline:[CaptionCue] {
        var start=0.0,items=[CaptionCue]()
        for shot in shots {
            for cue in shot.captions {
                let t=start+shot.duration*cue.start,e=start+shot.duration*cue.end
                if var last=items.last,last.text==cue.text,abs(t-last.end)<0.002 {
                    last.end=e;items[items.count-1]=last
                }else{items.append(CaptionCue(start:t,end:e,text:cue.text))}
            }
            start+=shot.duration
        }
        return items
    }
    mutating func applyCaptions(_ timeline:[CaptionCue]) {
        var start=0.0,first=0
        for i in shots.indices {
            let duration=shots[i].duration
            let end=start+duration
            while first<timeline.count && timeline[first].end<=start {first+=1}
            var j=first,cues=[CaptionCue]()
            while j<timeline.count && timeline[j].start<end {
                let cue=timeline[j]
                let l=max(start,cue.start),r=min(end,cue.end)
                if r-l>=0.001 {
                    cues.append(CaptionCue(start:(l-start)/duration,end:(r-start)/duration,text:cue.text))
                }
                j+=1
            }
            shots[i].dynamicTitles=cues
            shots[i].title=cues.map{$0.text}.joined(separator:" ")
            start=end
        }
    }

    func musicEnvelope(upTo end:Double)->[(t:Double,level:Float)] {
        guard end>0 else{return []}
        var spans=[(Double,Double)](),cursor=0.0
        for shot in shots {
            defer{cursor+=shot.duration}
            if !ducking || original<=0.01 || shot.muted || !media[shot.source].hasSound {continue}
            if !shot.captions.isEmpty {
                for cue in shot.captions {
                    spans.append((cursor+cue.start*shot.duration,cursor+cue.end*shot.duration))
                }
            } else {
                let source=media[shot.source]
                let level=[0.15,0.40,0.72].reduce(0.0){$0+source.point(shot.start+$1*shot.length).volume}/3
                if level>0.60 && shot.emphasis<0.55 {spans.append((cursor,cursor+shot.duration))}
            }
        }
        var merged=[(Double,Double)]()
        for (a,b) in spans where a<end && b>a {
            if let x=merged.last,x.1+0.30>=a {merged[merged.count-1]=(x.0,max(x.1,min(end,b)))}
            else {merged.append((a,min(end,b)))}
        }
        var points=[(t:Double,level:Float)]()
        let tail=max(0,end-min(0.34,end*0.22))
        func append(_ time:Double,_ fraction:Float) {
            let value=backing*fraction
            let t=min(tail,max(0,time))
            if let p=points.last,t-p.t<0.0001 {points[points.count-1]=(p.t,value)}
            else {points.append((t,value))}
        }
        append(0,1)
        let dim:Float=max(0.26,0.54-original*0.24)
        for (a,b) in merged where a<tail {
            append(a-0.10,1)
            append(a,dim)
            append(b,dim)
            if b+0.19<tail {append(b+0.19,1)}
        }
        if let last=points.last,tail-last.t>0.004 {points.append((tail,last.level))}
        points.append((end,0));return points
    }
}

enum CaptionText {
    static func stamp(_ t:Double)->String {
        let ms=Int((max(0,t)*1000).rounded())
        return String(format:"%02d:%02d:%02d,%03d",ms/3600000,(ms/60000)%60,(ms/1000)%60,ms%1000)
    }
    static func srt(_ cues:[CaptionCue])->String {
        cues.enumerated().map{index,item in
            "\(index+1)\n\(stamp(item.start)) --> \(stamp(item.end))\n\(item.text)\n"
        }.joined(separator:"\n")
    }
    static func parse(_ raw:String,limit:Double)throws->[CaptionCue] {
        func secs(_ raw:String)->Double? {
            guard let str=raw.split(whereSeparator:{$0.isWhitespace}).first else{return nil}
            let bits=String(str).replacingOccurrences(of:",",with:".").split(separator:":")
            guard (2...3).contains(bits.count) else{return nil}
            var t=0.0
            for item in bits {
                guard let part=Double(item),part>=0,part.isFinite else{return nil}
                t=t*60+part
            }
            return t.isFinite ? t:nil
        }
        let str=raw.replacingOccurrences(of:"\r\n",with:"\n").replacingOccurrences(of:"\r",with:"\n")
        guard str.utf8.count<=2_000_000 else{throw Issue("Altyazı dosyası 2 MB sınırını aşıyor.")}
        var result=[CaptionCue]()
        for paragraph in str.components(separatedBy:"\n\n") {
            let lines=paragraph.components(separatedBy:"\n")
            guard let i=lines.firstIndex(where:{$0.contains("-->")}) else{continue}
            let pair=lines[i].components(separatedBy:"-->")
            guard pair.count==2,let a=secs(pair[0]),let b=secs(pair[1]),b>a,a<limit else{continue}
            let content=lines.dropFirst(i+1).joined(separator:"\n").trimmingCharacters(in:.whitespacesAndNewlines)
            if !content.isEmpty {result.append(CaptionCue(start:a,end:min(b,limit),text:String(content.prefix(280))))}
            if result.count>4000 {throw Issue("Tek seferde en fazla 4.000 altyazı içe aktarılabilir.")}
        }
        result.sort{$0.start<$1.start}
        for i in result.indices.dropLast() {result[i].end=min(result[i].end,result[i+1].start)}
        result.removeAll{$0.end-$0.start<0.02}
        guard !result.isEmpty else{throw Issue("Kurguyla eşleşen SRT veya WebVTT satırı bulunamadı.")}
        return result
    }
    static func group(_ words:[CaptionCue],compact:Bool)->[CaptionCue] {
        var out=[CaptionCue]()
        for w in words where w.end>w.start && !w.text.isEmpty {
            if var last=out.last,w.start-last.end<=0.36,w.end-last.start<=2.15,
               last.text.count+w.text.count<(compact ? 17:32),
               !(last.text.last.map{".!?。？！".contains($0)} ?? false) {
                last.text+=(compact ? "":" ")+w.text;last.end=w.end;out[out.count-1]=last
            } else {out.append(w)}
        }
        for i in out.indices {
            let next=i+1<out.count ? out[i+1].start:Double.infinity
            out[i].end=min(next,max(out[i].end+0.065,out[i].start+0.28))
        }
        return out
    }
}
