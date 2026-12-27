import Foundation

// These checks target the editable model and measurements. No UI or ML result is simulated.
enum FeatureChecks {
    static func exercise()throws {
        try files()
        try layers()
        try reference()
        try measurement()
        cutBoundaries()
        cameraPath()
        framing()
        try directorDetails()
    }

    static func directorDetails()throws {
        let video=Source(kind:.video,label:"Input",name:UUID().uuidString+".mov",duration:12,pixelsX:1920,pixelsY:1080)
        var p=MovieProject(name:"Focus and timing",fps:30,format:.vertical)
        p.sources=[video]
        let id=try p.place(video.id)
        var c=p.clip(id)!
        c.trackSubject=true
        for i in 0...40 {
            let x=0.25+Double(i)/80.0
            let point=SamplePoint(t:Double(i)/30,m:AFMetrics(),cut:false,x:x,y:0.5,boxHeight:0.42,
                                  textY:nil,saliencyOK:true,textOK:false)
            let center=c.projectPoint(XY(x,0.5),at:c.phase(i),source:video,size:p.format.canvas(1080),point:point,stability:XY(0,0))
            precondition(abs(center.x-0.5)<1e-8 && abs(center.y-0.5)<1e-8)
        }
        print("PASS smart 9:16 crop kept 41 supplied focus coordinates centred")

        let marks=[6,22,40,60,80,110,158,194,225,279]
        p.rhythm=Rhythm(beats:marks,drops:[40,194],bass:[22,158],bpm:116)
        var change=Plan(instruction:"Shake on drops",beat:["shake":0.86],atDrop:true)
        try change.validate()
        try p.apply(change,selected:[id])
        let result=p.clip(id)!
        for n in marks {
            let expected:Double=p.rhythm.drops.contains(n) ? 0.86:0
            precondition(abs(result.get("shake",result.phase(n))-expected)<1e-8)
        }
        var none=p;none.rhythm.drops=[]
        TestSuite.assertThrows{try none.apply(change,selected:[id])}
        change.beat=["shake":100]
        TestSuite.assertThrows{try change.validate()}
        print("PASS beat shake scoped to 2 selected drops in 10 marks, missing drops and invalid magnitudes rejected")

        var seen=Set<String>()
        for style in Template.allCases {
            var trial=c
            trial.start=1
            let recipe=style.recipe
            trial.stylize(style,beats:marks,fps:30,rank:2)
            precondition(trial.transition.kind==recipe.join && !recipe.peaks.isEmpty)
            for (key,value) in recipe.peaks {
                precondition(abs(trial.get(key,trial.phase(40))-value)<1e-7)
            }
            let signature=recipe.join.rawValue+"-"+recipe.peaks.keys.sorted().joined(separator:",")
            seen.insert(signature)
        }
        precondition(seen.count==10)
        let input=CheckTiming.clip("clip",duration:12,changes:[1,2,3,4,5,6,7,8,9,10,11],flash: -1)
        let soft=try Montage.generate(p,inputs:[video.id:input],style:.emotional,seconds:8)
        let shots=soft.options[0].clips
        guard let first=shots.first,shots.count>=3 else {throw Issue("Missing emotional cuts")}
        precondition(first.frames<=90 && first.autoRating==shots.map{$0.autoRating}.max())
        let tail=shots.dropFirst().map{$0.autoRating}
        precondition(tail==tail.sorted())
        precondition(Template.emotional.recipe.speed<Template.rage.recipe.speed)
        print("PASS all 10 template suggestions applied, emotional opening and intensity order on test footage")
    }
    static func framing() {
        let video=Source(kind:.video,label:"Target",name:"asset.mp4",duration:2,pixelsX:1920,pixelsY:1080)
        var clip=Clip(lane:UUID(),asset:video.id,start:0,frames:60)
        let still=XY(0.5,0.5),shift=XY(0.01,-0.012)
        let moved=XY(still.x+shift.x,still.y+shift.y)
        clip.set("stabilize",1)
        for fit in [false,true] {
            clip.fit=fit
            for format in Format.allCases {
                for width in [1.0,0.62] {
                    clip.set("cropW",width)
                    clip.set("cropH",width)
                    let size=format.canvas(1080)
                    let tracked=clip.projectPoint(moved,at:0.5,source:video,size:size,point:nil,stability:XY(-shift.x,-shift.y))
                    precondition(abs(tracked.x-0.5)+abs(tracked.y-0.5)<1e-8)
                    let center=XY(Double(size.0),Double(size.1))
                    let box=CameraFrame(clip,phase:0.5,source:XY(1920,1080),canvas:center,focus:nil,offset:XY(0.055,-0.055))
                    precondition(box.x<=(center.x-box.matteW)*0.5+1e-6 && box.y<=(center.y-box.matteH)*0.5+1e-6)
                    precondition(box.x+box.cropW*box.ratio>=(center.x+box.matteW)/2-1e-6)
                    precondition(box.y+box.cropH*box.ratio>=(center.y+box.matteH)/2-1e-6)
                }
            }
        }
        print("PASS 16 canvas, fit and crop combinations, stabilized feature projection and matte coverage")
    }

    static func cameraPath() {
        var t=0.0
        var points=[SamplePoint]()
        for i in 0..<120 {
            let dt=i%3==0 ? 1.0/24:1.0/48
            var m=AFMetrics()
            t+=dt
            m.dx=i==60 ? 0.62:dt*0.20
            m.dy=i==60 ? -0.71:dt*(-0.14)
            points.append(SamplePoint(t:t,m:m,cut:i==60,x:0.5,y:0.5,boxHeight:0.23,
                                      textY:nil,saliencyOK:false,textOK:false))
        }
        for i in points.indices {
            let q=FrameAnalysis.displacement(points,at:i)
            precondition(abs(q.x)<1e-8 && abs(q.y)<1e-8,"Drift across pan or cut")
        }
        let source=CheckTiming.clip("probe",duration:2,changes:[1],flash:40)
        var left=0.0,right=0.0
        for i in 10..<110 where abs(i-40)>14 && abs(i-60)>10 {
            let v=FrameAnalysis.displacement(source.points,at:i)
            let original=i%2==0 ? 0.015: -0.015
            let residual=original+v.y
            left+=abs(original);right+=abs(residual)
        }
        let pause=FrameAnalysis.displacement(source.points,at:40)
        precondition(left>0 && right<left*0.18 && pause.y==0)
        print("PASS VFR constant pan at 120 frame positions, cut and flash boundaries, corrected jitter ratio \(right/left)")
    }
    static func cutBoundaries() {
        let first=mixRate/4,last=3*mixRate/4
        let beforeAfter=(0..<mixRate*2).map {i->Float in
            i/2<first || i/2>=last ? 0.85:0
        }
        beforeAfter.withUnsafeBufferPointer{pcm in
            for reversed in [true,false] {
                let a=reversed ? 0.75:0.25,b=1-a
                for frames in [8,15,26] {
                    for pitch in [true,false] {
                        var c=Clip(lane:UUID(),start:0,frames:frames,map:[Key(0,a),Key(1,b)])
                        c.sound.preservePitch=pitch
                        var clock=SampleClock(c,fps:30)
                        for i in 0..<clock.length {
                            let v=clock.stereo(i,pcm)
                            precondition(v.0==0 && v.1==0,"Sound from outside the selected range")
                        }
                    }
                }
            }
        }
        print("PASS 12 trim isolation cases: reverse, variable speeds and pitch protection")
    }
    // Isolated test signal checking frequency preservation and noise suppression.
    static func measurement()throws {
        var configuration=Sound()
        configuration.noise=0.91
        var strip=Dynamics(configuration)
        var a=0.0,b=0.0,c=0.0,d=0.0
        var state:UInt32=71821
        var probe=[Float]()
        for n in 0..<mixRate*2 {
            state=state &* 1664525 &+ 1013904223
            let noise=0.011*(Double(state)/Double(UInt32.max)-0.5)
            let sine=0.19*sin(2*Double.pi*440*Double(n)/Double(mixRate))
            let sample=noise+(n>=mixRate ? sine:0)
            probe.append(Float(sine));probe.append(Float(sine))
            let y=Double(strip.process(Float(sample),seconds:Double(n)/Double(mixRate),length:2))
            if n>mixRate/2 && n<mixRate {a+=sample*sample;b+=y*y}
            if n>mixRate+mixRate/4 {c+=sine*sine;d+=y*y}
        }
        precondition(b/a<0.43 && d/c>0.91 && d/c<1.08)
        var clip=Clip(lane:UUID(),start:0,frames:30,map:[Key(0,0),Key(1,2)])
        func measure(_ clip:Clip)->Int {
            var clock=SampleClock(clip,fps:30)
            var count=0,old:Float=0
            probe.withUnsafeBufferPointer{ptr in
                for n in 0..<mixRate{
                    let pair=clock.stereo(n,ptr)
                    precondition(pair.0==pair.1)
                    if old<0 && pair.0>=0 {count+=1}
                    old=pair.0
                }
            }
            return count
        }
        let fixed=measure(clip)
        clip.sound.preservePitch=false
        let natural=measure(clip)
        precondition(abs(fixed-440)<12 && abs(natural-880)<3)
        let reduction=10*log10(b/a)
        print("PASS 2x pitch test: protected \(fixed) and unprotected \(natural) cycles, stationary noise change \(reduction) dB, active probe power ratio \(d/c)")
    }
    static func files()throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:root)}
        let db=Depot(root:root.appendingPathComponent("projects"),cache:root.appendingPathComponent("cache"))
        var p=MovieProject(name:"First")
        try db.save(p)
        let old=p
        p.name="Second";p.folder="Amaç"
        var m=Source(kind:.photo,label:"Chart",name:UUID().uuidString+".png",duration:3)
        m.favorite=true;p.sources=[m]
        _=try p.place(m.id)
        let bytes=Data(repeating:42,count:64*1024)
        try bytes.write(to:db.original(p.id,m))
        try db.save(p,prior:old,note:"Rename")
        let q=try db.read(p.id)
        let h=try db.history(p.id)
        precondition(q.name=="Second" && q.folder=="Amaç" && q.sources[0].favorite && q.duration==90 && h[0].project.name=="First")
        let copy=try db.duplicate(q.id)
        let cards=try db.list()
        precondition(cards.count==2 && cards.allSatisfy{$0.folder=="Amaç"})
        TestSuite.assertThrows{try db.emptyTrash(q.id)}
        try bytes.write(to:db.scratch(q.id,m,"thumb"))
        precondition(db.bytes(db.temp(q.id))==Int64(bytes.count))
        try db.flush(q.id)
        precondition(db.bytes(db.temp(q.id))==0 && db.bytes(db.dir(q.id))>Int64(bytes.count))
        let original=try Data(contentsOf:db.original(q.id,m))
        precondition(original==bytes)
        try db.trash(copy.id,deleted:true)
        try db.emptyTrash(copy.id)
        let retained=try db.list()
        precondition(retained.count==1 && retained[0].id==q.id)
        print("PASS project list, rename and folder, automatic revision, favorite, cache byte count and purge without modifying source")
    }
    static func layers()throws {
        var p=MovieProject(name:"Studio")
        let a=Source(kind:.video,label:"A",name:UUID().uuidString+".mov",duration:2,sound:true)
        let b=Source(kind:.video,label:"B",name:UUID().uuidString+".mov",duration:4,sound:true)
        let music=Source(kind:.audio,label:"Pulses",name:UUID().uuidString+".caf",duration:4,sound:true)
        p.sources=[a,b,music]
        let first=try p.place(a.id)
        let second=try p.place(b.id,at:7,overlay:true)
        _=try p.place(music.id)
        _=try p.place(a.id,at:12,overlay:true)
        let snd=try p.place(music.id,at:0,overlay:true)
        var grade=Clip(lane:p.room(.effect,start:2,end:48),start:2,frames:46)
        grade.set("exposure",0.2)
        p.clips.append(grade)
        try p.check()
        precondition(p.at(12,.picture).count==3 && p.at(12,.audio).count==2 && p.at(12,.effect).first?.get("exposure")==0.2)
        precondition(p.clip(second)!.fit && p.clip(second)!.get("scale")==0.4)
        let offset=try p.projected(.move([second,snd],8))
        precondition(offset.clip(second)?.start==15 && offset.clip(snd)?.start==8)
        let grouped=try p.projected(.group([second,snd],true))
        let moved=try grouped.projected(.move([snd],8))
        precondition(moved.clip(second)?.start==15 && moved.clip(snd)?.start==8)
        let replaced=try p.projected(.replace(first,b.id))
        precondition(replaced.clip(first)?.asset==b.id && replaced.clip(first)?.frames==60 && replaced.clip(first)!.map[1].v==2)
        p.rhythm.beats=[33,77]
        precondition(p.snapped(32,except:[],threshold:2)==33)
        precondition(p.snapped(58,except:[],threshold:2)==60)
        try p.perform(.velocity(first,[Key(0,0),Key(0.25,0.9),Key(0.75,1.2),Key(1,2)]))
        precondition(abs(p.clip(first)!.time(15)-0.9)<0.00001 && abs(p.clip(first)!.time(30)-1.05)<0.00001)
        for name in Param.motion+Param.fx {
            try p.change(first){c in c.set(name,Param.initial(name),0,Curve(type:.easeIn));c.set(name,0.77,1)}
        }
        let curve=Curve(type:.easeIn),back=Curve(type:.easeOut)
        precondition(curve.value(0.4)<0.4 && back.value(0.4)>0.4)
        let orig=p.clip(first)!
        for name in Param.motion+Param.fx {
            let delta=orig.get(name,0.55)-Param.initial(name)
            precondition(abs(delta)>0.00001)
        }
        try p.change(second){$0.tracks["rotation"]=orig.tracks["rotation"]}
        precondition(p.clip(second)!.get("rotation",0.55)==orig.get("rotation",0.55))
        try p.check()
        let words=[CaptionCue(start:0,end:1,text:"Bir"),CaptionCue(start:1,end:1.5,text:"İki")]
        try p.captions(words,locale:"tr-TR",karaoke:false)
        try p.captions(words,locale:"en-US",karaoke:false)
        precondition(p.at(0,.text).count==2 && p.subtitleList("tr-TR").count==2)
        let token=p.clips.last!.id
        try p.change(token){$0.words.string="Changed";$0.frames=12;$0.words.motion = .kinetic}
        let adjusted=p.subtitleList("en-US")
        precondition(adjusted.last?.text=="Changed" && adjusted.last?.end==1.4)
        try p.check()
        print("PASS stacked visual, audio and grading layers, PiP, snap, group movement, replace, velocity, all animated motion and FX keys, easing and two subtitle tracks")
    }
    static func reference()throws {
        var frames=[SamplePoint]()
        for n in 0..<120 {
            var m=AFMetrics()
            m.luma=0.43;m.sharpness=n<10 ? 0:0.25
            m.energy=n%60<40 ? 0.2:0.87;m.contrast=0.32
            m.zoom=n<60 ? 0.001: -0.0008
            m.dx=n%2==0 ? 0.03: -0.03
            let f=SamplePoint(t:Double(n)/60,m:m,cut:n==60,x:0.4,y:0.48,boxHeight:0.36,
                              textY:n%2==0 ? 0.25:0.43,saliencyOK:true,textOK:true)
            frames.append(f)
        }
        let raw=Footage(url:URL(fileURLWithPath:"/tmp/probe.mov"),origin:0,length:2,expected:120,points:frames,
            beats:[1],cuts:[1],visionFrames:120,textFrames:120,detectedText:120,flashes:0,zooms:70,shakes:14,blur:4,
            glow:3,beatMatches:1,contrast:0.3,color:0.27,warmth:0.08,energy:0.37)
        let data=try JSONEncoder().encode(raw)
        let cached=try JSONDecoder().decode(Footage.self,from:data)
        precondition(cached.count==120 && cached.point(1).cut && cached.point(0.24).value>cached.point(0.01).value)
        let profile=Profile.estimate(cached)
        precondition(profile.join == .zoom && profile.text == .kinetic && profile.beatAgreement==1)
        precondition(profile.zoom.count==2 && profile.zoom[0]>0.04 && profile.zoom[1] < -0.04)
        precondition(profile.tone>1.1 && profile.saturation>1.06 && profile.warmth>0.02)
        precondition(profile.shakes.count>2 && profile.speed.count==8)
        let asset=Source(kind:.video,label:"Input",name:UUID().uuidString+".mov",duration:8)
        let reference=Source(kind:.reference,label:"Reference",name:UUID().uuidString+".mov",duration:2)
        var p=MovieProject(name:"References")
        p.sources=[asset,reference];p.profile=profile;p.profile.reference=reference.id
        p.profile.tone=1.23;p.profile.join = .spin
        let motion=CheckTiming.clip("clip",duration:8,changes:[1,2,3,4,5,6,7],flash: -1)
        let report=try Montage.generate(p,inputs:[asset.id:motion,reference.id:cached],style:.emotional,seconds:2)
        precondition(report.options.count==3 && report.options.flatMap{$0.clips}.allSatisfy{$0.asset==asset.id})
        let first=report.options[0].clips.first!
        precondition(first.trackSubject && first.get("contrast")==1.23)
        precondition(report.options[0].clips.count>1 && report.options[0].clips[1].transition.kind == .spin)
        try p.apply(Plan(instruction:"New edit",generate:true,style:.emotional),selected:[],edits:report)
        try p.check()
        print("PASS cached 120 time-stamped measurements, sharpness, zoom, shake, color, text motion and beat estimates, profile overrides and reference exclusion")
    }
}
