import Foundation

enum Regression {
    static func run()throws{
        let v=Source(kind:.video,label:"test",name:UUID().uuidString+".mov",duration:3,sound:true)
        var base=MovieProject(name:"Timing")
        base.sources=[v]
        let id=try base.place(v.id)
        var project=try base.projected(.detach(id))
        let audio=project.clips.last!.id
        let split=try project.projected(.split(id,29))
        precondition(split.clips.count==4)
        let lhs=split.ordered(split.lanes[0].id),rhs=split.ordered(split.lanes[1].id)
        precondition(lhs.count==2 && rhs.count==2)
        for n in 0...1 {precondition(lhs[n].map==rhs[n].map && lhs[n].group==rhs[n].group)}
        let changed=try split.projected(.duration(lhs[0].id,14))
        precondition(changed.ordered(changed.lanes[1].id)[1].start==14)
        let reversed=try project.projected(.reverse(audio))
        precondition(reversed.clip(id)!.map==reversed.clip(audio)!.map)
        for f in 0..<90 {
            let t=reversed.clip(id)!.videoTime(f)
            precondition(abs(t-Double(89-f)/30)<0.000001)
        }
        let held=try project.projected(.hold(id,15,9))
        precondition(held.clips.count==6 && held.ordered(held.lanes[1].id)[1].sound.mute)
        let trim=try project.projected(.trim(id,21,66,true))
        precondition(trim.clip(audio)?.frames==45 && trim.clip(audio)?.map==trim.clip(id)?.map)
        let twice=try project.projected(.copy(id))
        precondition(twice.clips.count==4 && twice.duration==180)
        try project.change(audio){$0.locked=true}
        TestSuite.assertThrows{_=try project.projected(.duration(id,56))}
        print("PASS all 90 reverse samples inside trim, linked picture/audio split, freeze, ripple, retime, copy and lock rejection")

        var grid=base
        grid.sources[0].beats=[0.5,1,1.5,2,2.5]
        grid.sources[0].drops=[2]
        grid.sources[0].bpm=120
        grid.setRhythm(grid.clip(id)!)
        let short=try grid.projected(.duration(id,45))
        precondition(short.rhythm.bpm==240 && short.rhythm.drops==[30])
        let shifted=try short.projected(.move([id],6))
        precondition(shifted.rhythm.drops==[36])
        let empty=try short.projected(.del([id],false))
        precondition(empty.rhythm.beats.isEmpty && empty.rhythm.source==nil)
        let cues=[CaptionCue(start:0.1,end:0.3,text:"One"),CaptionCue(start:0.5,end:0.7,text:"Two")]
        for _ in 0..<120 {try grid.captions(cues,locale:"en-US",karaoke:true)}
        try grid.check()
        precondition(grid.lanes.count==4)
        let c=grid.clips.last!
        grid.lanes[2].locked=true
        try grid.captions(cues,locale:"en-US",karaoke:false)
        precondition(grid.clip(c.id)==c)
        print("PASS beat remapping, 120 subtitle replacements without leaking tracks and protection of locked text")

        var d=base
        d.profile.enabled=true;d.profile.text = .typewriter
        try d.directorCaptions(cues,locale:"en-US")
        guard let initial=d.clips.first(where:{$0.words.isCaption}) else{throw Issue("Auto captions missing")}
        precondition(initial.words.tokens.count==2 && initial.words.motion == .typewriter && d.directorLanguage=="en-US")
        try d.change(initial.id){$0.locked=true}
        try d.directorCaptions(cues+[CaptionCue(start:2.52,end:2.97,text:"Next")],locale:"en-US")
        precondition(d.clips.filter{$0.words.isCaption}.count==2)
        d.clearDirectorCaptions()
        precondition(d.clips.filter{$0.words.isCaption}.map{$0.id}==[initial.id])
        try d.check()
        var dual=base
        var another=v;another.id=UUID();another.name=UUID().uuidString+".mov"
        dual.sources.append(another)
        let cut=try dual.place(another.id)
        try dual.change(cut){$0.transition.kind = .match}
        precondition(dual.analysisSources==Set([v.id,another.id]))
        let linked=try base.projected(.detach(id))
        var soundSelected=linked
        TestSuite.assertThrows{try soundSelected.apply(Plan.parse("zoom"),selected:[linked.clips.last!.id])}
        precondition(soundSelected==linked)
        print("PASS timed Director captions, pinned-line preservation, two-source match handles and visual-only command scope")

        var graded=base.clips[0]
        for channel in ToneCurve.channels {
            let neutral=ToneCurve(graded,channel:channel,phase:0)
            for i in 0...1024 {
                let x=Double(i)/1024
                precondition(abs(neutral.value(x)-x)<0.000001)
            }
            for key in ToneCurve.fields(channel){graded.set(key,Param.initial(key),0)}
            graded.set(channel+"_low",0.08,1)
            graded.set(channel+"_high",0.94,1)
            let last=ToneCurve(graded,channel:channel,phase:1)
            let mid=ToneCurve(graded,channel:channel,phase:0.5)
            precondition(abs(mid.value(0.25)-0.165)<0.000001)
            precondition(abs(last.value(0.75)-0.94)<0.000001)
            var prev=0.0
            for n in 0...4096 {
                let y=last.value(Double(n)/4096)
                precondition(y>=prev && y<=1);prev=y
            }
        }
        var colorTest=base;colorTest.clips=[graded]
        try colorTest.check()
        let reloaded=try JSONDecoder().decode(MovieProject.self,from:JSONEncoder().encode(colorTest))
        precondition(reloaded.clips==colorTest.clips)
        print("PASS four five-knot curves, identity, monotone segments, animated control points and project persistence")

        var song=Source(kind:.audio,label:"Measurement",name:UUID().uuidString+".caf",duration:8,sound:true)
        var meter=EnergyGrid()
        var samples=[Float]()
        for i in 0..<(8*mixRate) {
            let n=i%24000
            let level:Float = i<4*mixRate ? 0.09:0.84
            let x:Float=n>=9600 && n<14400 ? level*Float(sin(Double(n-9600)*0.012)):0
            meter.add(x,x);samples.append(x);samples.append(x)
        }
        meter.finish(&song)
        precondition(song.wave.count==400 && song.peak>0.83 && !song.bass.isEmpty)
        precondition(song.beats.count>=12 && abs(song.bpm-120)<3 && !song.drops.isEmpty)
        var config=Sound()
        config.bands=[5,2,3,-2,1,-4,1,2,-3,2];config.bass=0.38;config.noise=0.25;config.compressor=0.7
        config.ceiling = -6;config.normalize=true;config.fadeIn=0.1;config.fadeOut=0.1
        var bus=Dynamics(config,peak:song.peak)
        let changedSamples=samples.prefix(100000).enumerated().map{bus.process($0.element,seconds:Double($0.offset)/96000,length:1.03)}
        precondition(changedSamples.allSatisfy{abs($0)<0.503 && $0.isFinite})
        precondition(changedSamples.contains(where:{abs($0)>0.02}))
        let snd=Clip(lane:UUID(),start:0,frames:120,map:[Key(0,0),Key(1,8)])
        var clock=SampleClock(snd,fps:30)
        var peak:Float=0
        samples.withUnsafeBufferPointer{pcm in
            for i in 0..<(4*mixRate){
                let pair=clock.stereo(i,pcm)
                precondition(pair.0.isFinite && pair.0==pair.1)
                peak=max(peak,abs(pair.0))
            }
        }
        precondition(peak>0.1)
        print("PASS 48 kHz stereo, \(song.beats.count) onsets, \(song.bpm) BPM, \(song.drops.count) drops, EQ, dynamics and nonzero synchronized retime")
        var bad=base;bad.sources[0].waveStep=1e-99
        TestSuite.assertThrows{try bad.check()}
        bad=base;bad.rhythm.beats=[Int.min];TestSuite.assertThrows{try bad.check()}
        bad=base;bad.sources[0].name=UUID().uuidString+".mp4\0";TestSuite.assertThrows{try bad.check()}
        bad=base;bad.clips[0].transition.direction=1e100;TestSuite.assertThrows{try bad.check()}
        print("PASS rejected invalid project ranges and unsafe paths")
    }
}
