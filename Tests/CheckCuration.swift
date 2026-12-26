import Foundation

extension CheckTiming {
    static func footage(_ name:String,_ seconds:Int,fps:Int=30,change:(Int,Double,inout AFMetrics,inout SamplePoint)->Void)->Footage {
        var points=[SamplePoint](),cuts=[Double]()
        for i in 0..<(seconds*fps){
            let t=Double(i)/Double(fps)
            var m=AFMetrics()
            m.luma=0.5;m.sharpness=0.06;m.contrast=0.28;m.detailArea=0.5;m.saturation=0.36
            m.difference=0.065;m.energy=0.65
            var p=SamplePoint(t:t,m:m,cut:false,x:0.44,y:0.68,boxHeight:0.0,textY:nil,saliencyOK:true,textOK:true)
            change(i,t,&m,&p)
            let cut=m.cut != 0
            if cut {cuts.append(t)}
            points.append(SamplePoint(t:t,m:m,cut:cut,x:p.x,y:p.y,boxHeight:p.boxHeight,textY:p.textY,saliencyOK:true,textOK:true,
                                    textArea:p.textArea,textLines:p.textLines,volume:p.volume,confidence:p.confidence))
        }
        return Footage(url:URL(fileURLWithPath:"/"+name),origin:0,length:Double(seconds),expected:points.count,points:points,
                       beats:[],cuts:cuts,visionFrames:points.count,textFrames:points.count,detectedText:0,flashes:0,zooms:0,
                       shakes:0,blur:0,glow:0,beatMatches:0,contrast:0.28,color:0.36,warmth:0.0,energy:0.35)
    }
    static func testCuration()throws {
        let white=footage("blank",4){_,_,m,_ in m=AFMetrics();m.luma=1}
        let busy=footage("moving",10){i,t,m,p in
            if t<1 || t>=9 {m=AFMetrics()}
            else if t<2 {p.textLines=8;p.textArea=0.36;m.difference=0.002}
            else if t>=4 && t<6 {m.difference=0;m.energy=0}
            if i==90 || i==210 {m.cut=1}
        }
        var job=Score(media:[white,busy],music:nil,shots:[])
        job.blocked=[Piece(source:1,start:7.10,end:7.82)]
        let variants=try DirectorCut.options(job,seconds:30,look:1,reference:nil,match:nil)
        for edit in variants {
            precondition(!edit.shots.isEmpty && edit.total<8)
            let stats=edit.review
            precondition(stats.duration(.empty)>5.90 && stats.duration(.hold)>1.65)
            precondition(stats.duration(.credits)>0.96 && stats.duration(.manual)>0.70)
            for (i,shot) in edit.shots.enumerated() {
                precondition(shot.source==1 && shot.start>=2-0.0001 && shot.start+shot.length<=9.0001)
                precondition(!job.blocked.contains{$0.intersects(shot.region)})
                precondition(!edit.shots.prefix(i).contains{$0.region.intersects(shot.region)})
                precondition(!stats.omitted.contains{$0.piece.intersects(shot.region)})
                precondition(!busy.cuts.contains{$0>shot.start+0.0001 && $0<shot.start+shot.length-0.0001})
            }
        }
        let nothing=try DirectorCut.options(Score(media:[white],music:nil,shots:[]),seconds:30,look:0,reference:nil,match:nil)
        precondition(nothing.allSatisfy{$0.shots.isEmpty && $0.total==0})
        let clone=footage("copy",8){i,_,m,_ in m.signature=UInt64(0xAAA0FFA100410010)+UInt64(i)}
        let duplicate=try SceneFilter.inspect([clone,clone],rules:SelectionRules(),forbidden:[])
        precondition(duplicate.duration(.repeatShot)==8)
        let dialogue=footage("dialogue",5){i,t,m,p in
            m.difference=0.001;p.volume=0.80;p.textLines=1;p.textArea=0.05
            if t>=3 {m.difference=0.08}
        }
        var story=SelectionRules();story.mode = .story
        var action=story;action.mode = .action
        let gentle=try SceneFilter.inspect([dialogue],rules:story,forbidden:[])
        let intense=try SceneFilter.inspect([dialogue],rules:action,forbidden:[])
        precondition(gentle.duration(.hold)==0 && intense.duration(.hold)>2.7)
        let mixed=footage("action",16){i,t,m,p in
            m.difference=(t>=9 && t<11) ? 0.2:0.025
            if i==240 {m.cut=1}
        }
        var base=Score(media:[mixed],music:nil,shots:[])
        let pick=try DirectorCut.options(base,seconds:4.0,look:1,reference:nil,match:nil)[0]
        precondition(!pick.shots.isEmpty && pick.shots[0].start>7.9)
        let alt=try HighlightBank(pick,match:nil).replacement(pick,at:0)
        precondition(abs(alt.duration-pick.shots[0].duration)<0.001 && !pick.shots.contains{$0.region.intersects(alt.region)})
        var pinned=pick.shots[0];pinned.pinned=true;pinned.title="keep";base.shots=[pinned]
        let changes=try DirectorCut.options(base,seconds:8,look:7,reference:nil,match:nil)
        precondition(changes.allSatisfy{$0.shots.filter{$0.id==pinned.id && $0.pinned && $0.title=="keep"}.count==1})
        var original=pick
        original.shots[0]=pinned
        let lock=changes[1].carryingLocks(from:original)
        precondition(lock.shots.first?.id==pinned.id && lock.shots.filter{$0.pinned}.count==1)
        precondition(lock.shots.dropFirst().allSatisfy{!$0.region.intersects(pinned.region)})
        original.shots[0].pinned=false
        precondition(!lock.carryingLocks(from:original).shots.contains{$0.pinned})
        var again=variants[0]
        var chosen=Shot(source:0,start:1,length:1)
        chosen.pinned=true;again.shots.append(chosen)
        let visible=again.reviewed
        precondition(visible.reason(0,1.1)==nil && visible.reason(0,2.1) == .empty)
        precondition(abs(visible.usable-again.review.usable-1)<0.001)
        print("PASS manual override reporting, cross-variant lock, unlock and overlap rejection")
        let profile=AudioPulse.profile((0..<180).map{i in (Double(i)*0.015,i==44 ? 0.88:0.002)},rms:[(0.1,0.03),(0.15,0.5)])
        precondition(profile.accents.count==1)
        var cache=0
        precondition(profile.level(around:0.15,cursor:&cache)>0.9 && profile.level(around:1,cursor:&cache)==0)
        for hz in [24,30,60,120] {
            let frozen=footage("frozen",3,fps:hz){_,t,m,_ in if t<1.5 {m.difference=0} }
            let map=try SceneFilter.inspect([frozen],rules:SelectionRules(),forbidden:[])
            precondition(abs(map.duration(.hold)-1.38)<0.051)
        }
        print("PASS blanks, cards, freeze cadence, cuts, manual rejects, deduplication, speech cues, hook, locks, replacement and no filler")
    }
}
