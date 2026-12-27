import Foundation
enum TestSuite {
    static func assertThrows(_ block:() throws->Void) {
        do {try block();preconditionFailure("Expected a rejection")}catch{}
    }
    static func run()throws {
        try ModelChecks.exercise()
        try Regression.run()
        try FeatureChecks.exercise()
        let m=Source(kind:.video,label:"Fixture",name:UUID().uuidString+".mov",duration:12,sound:true)
        var p=MovieProject(name:"Studio")
        p.sources=[m]
        let l=p.lanes[0].id
        for n in 0..<3 {
            var c=Clip(lane:l,asset:m.id,start:n*60,frames:60)
            let t=Double(n*3+1)
            c.map=[Key(0,t),Key(1,t+2)]
            c.set("scale",1,0,Curve(type:.bezier,a:XY(0.18,0.05),b:XY(0.63,0.92)))
            c.set("scale",2,1)
            p.clips.append(c)
        }
        try p.check()
        let a=p.clips[0],b=p.clips[1],z=p.clips[2]
        var q=try p.projected(.split(a.id,27))
        let items=q.ordered(l)
        precondition(items.count==4 && q.duration==180 && items[1].start==27)
        for f in 0..<60 {
            let c=f<27 ? items[0]:items[1]
            precondition(abs(c.time(f)-a.time(f))<0.0001)
            precondition(abs(c.get("scale",c.phase(f))-a.get("scale",a.phase(f)))<0.00005)
        }
        q=try p.projected(.trim(b.id,65,115,true));precondition(q.duration==170 && q.clip(z.id)?.start==110)
        q=try p.projected(.roll(a.id,6));precondition(q.clip(b.id)?.start==66 && q.duration==180)
        q=try p.projected(.slide(b.id,-4));precondition(q.clip(b.id)?.start==56 && q.clip(z.id)?.start==116)
        q=try p.projected(.slip(b.id,15));precondition(q.clip(b.id)?.map.first?.v==4.5)
        q=try p.projected(.reorder(a.id,z.id));precondition(q.ordered(l).last?.id==a.id)
        q=try p.projected(.copy(b.id));precondition(q.duration==240)
        q=try p.projected(.del([a.id],true));precondition(q.duration==120 && q.ordered(l).first?.id==b.id)
        q=try p.projected(.duration(a.id,90));precondition(q.duration==210)
        q=try p.projected(.reverse(a.id));precondition(q.clip(a.id)?.time(0)==3)
        q=try p.projected(.hold(a.id,20,30));precondition(q.duration==210 && q.ordered(l)[1].sound.mute)
        q=try p.projected(.detach(b.id))
        let member=q.clips.last!
        precondition(member.lane != l && member.group != nil)
        q=try q.projected(.move([b.id],0))
        assertThrows{_=try q.projected(.move([b.id],22))}
        q=try p.projected(.group([a.id,b.id],true))
        q=try q.projected(.del([b.id],true));precondition(q.duration==60)
        var locked=p;locked.clips[1].locked=true
        assertThrows{_=try locked.projected(.del([a.id],true))}
        assertThrows{_=try locked.projected(.slip(b.id,2))}
        assertThrows{_=try p.projected(.slip(a.id,-99))}
        var invalid=p;invalid.sources[0].name="../x.mov"
        assertThrows{try invalid.check()}
        for fps in [24,25,30,60] {
            q=try p.projected(.changeFPS(fps));precondition(abs(q.seconds-6)<0.001)
        }
        precondition(Format.vertical.canvas(1080)==(1080,1920))
        precondition(Format.post.canvas(1080)==(1080,1350))
        precondition(Format.landscape.canvas(2160)==(3840,2160))
        precondition(Format.square.canvas(720)==(720,720))
        print("PASS integer timeline: split, Bezier continuity, ripple, roll, slip, slide, reorder, group, lock, reverse, hold, extract, canvas and FPS")
        let words=[CaptionCue(start:0.2,end:0.53,text:"Test"),CaptionCue(start:0.55,end:0.83,text:"iki")]
        try q.captions(words,locale:"tr-TR",karaoke:true)
        precondition(q.clips.last!.words.tokens.count==2)
        let parsed=try CaptionText.parse(CaptionText.srt(q.subtitleList("tr-TR")),limit:q.seconds)
        precondition(parsed.first?.text=="Test iki")
        let fixture=CheckTiming.clip("local",duration:12,changes:[1,2,3,4,5,6,7,8,9,10,11],flash:38)
        var seed=p
        seed.clips[2].locked=true
        let plan=Plan.parse("Bana agresif bir anime edit yap, drop geldiğinde zoom ve flash kullan")
        try plan.validate()
        precondition(plan.generate && plan.style == .rage && plan.beat["flash"] != nil && plan.beat["punch"] != nil)
        seed.rhythm=Rhythm(beats:[5,15,30,45],drops:[5],bass:[5],bpm:120)
        for style in Template.allCases {
            var edit=seed
            let report=try Montage.generate(edit,inputs:[m.id:fixture],style:style,seconds:6)
            precondition(report.options.count==3)
            let cmd=style == .rage ? plan:Plan(instruction:"Auto",generate:true,style:style)
            try edit.apply(cmd,selected:[],edits:report)
            try edit.check(seed)
            if style == .rage {
                let first=edit.ordered(l).first!
                precondition(first.get("flash",first.phase(5))>0.75 && first.get("punch",first.phase(5))>0.7)
            }
            for i in 0..<3 {try edit.pick(i);try edit.check(seed);precondition(edit.clip(z.id)==seed.clip(z.id))}
        }
        var tweak=seed
        try tweak.apply(Plan.parse("shake ekle"),selected:[b.id])
        precondition(tweak.clip(a.id)==a && tweak.clip(b.id)?.get("shake")==0.7)
        precondition(AssistantEngine.available==false || !Template.allCases.isEmpty)
        print("PASS word timings, SRT, 10 templates x 3 variants, exact Turkish command, drop actions, scoped revision and locked item")
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer{try? FileManager.default.removeItem(at:root)}
        let depot=Depot(root:root.appendingPathComponent("p"),cache:root.appendingPathComponent("c"))
        try depot.prepare(p.id)
        let bytes=Data(repeating:123,count:1536023)
        try bytes.write(to:depot.original(p.id,m))
        try depot.save(p)
        try depot.snapshot(p,note:"A")
        try depot.trash(p.id,deleted:true)
        let deleted=try depot.list()
        precondition(deleted.first?.archived==true)
        try depot.trash(p.id,deleted:false)
        let clone=try depot.duplicate(p.id)
        precondition(clone.id != p.id)
        let output=root.appendingPathComponent("Export.sosyedit")
        try depot.pack(p,to:output)
        let restored=try depot.unpack(output)
        let mediaBytes=try Data(contentsOf:depot.original(restored.id,m))
        let versions=try depot.history(p.id)
        precondition(restored.clips==p.clips && bytes==mediaBytes && versions.count==1)
        let broken=try Data(contentsOf:output).dropLast()
        try broken.write(to:output)
        assertThrows{_=try depot.unpack(output)}
        print("PASS local archives, undo deletion, manual checkpoint, clone, streaming media package and truncated-package rejection")
    }
}
