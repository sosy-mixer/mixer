import Foundation
enum ModelChecks {
    static func exercise()throws {
        var movie=MovieProject(name:"Local proof")
        let v=Source(kind:.video,label:"Video",name:UUID().uuidString+".mov",duration:12,sound:true)
        let a=Source(kind:.audio,label:"Music",name:UUID().uuidString+".caf",duration:12,sound:true,beats:(0..<24).map{Double($0)/2},drops:[1,3],bpm:120)
        movie.sources=[v,a]
        let audio=try movie.place(a.id)
        var pin=Clip(lane:movie.lanes[0].id,asset:v.id,start:155,frames:6,label:"pin")
        pin.map=[Key(0,11.8),Key(1,12)];pin.locked=true
        movie.clips.append(pin)
        try movie.check()
        let footage=CheckTiming.clip("private.mov",duration:12,changes:[2,4,6,8,10],flash:60)
        let board=try SceneBoard.prepare(movie,inputs:[v.id:footage],style:.rage,seconds:10,keepSound:false)
        let packet=board.packet("Drop geldiğinde zoom ve flash kullan")
        precondition(!packet.text.contains("private.mov") && !packet.text.contains(v.name))
        precondition(board.choices.count>=4)
        print("PASS measured candidates from 720 decoded fixture samples, no file paths in model context")
        // Recorded output from Qwen3 4B. Kept in the test target only.
        let json=#"[{"order":[0,1,2],"speed":100,"beats":12,"effect":"zoomFlash","on":"drop","power":90,"transition":"cut","grade":"vivid","move":"push"},{"order":[1,3,2],"speed":115,"beats":12,"effect":"zoomFlash","on":"drop","power":85,"transition":"flash","grade":"vivid","move":"pull"},{"order":[2,3,0],"speed":75,"beats":12,"effect":"zoomFlash","on":"drop","power":55,"transition":"dissolve","grade":"dark","move":"tilt"}]"#
        let (cuts,report)=try board.decode(json)
        let command=Plan(instruction:"Proof",generate:true,style:.rage,engine:ModelSource.pro.title)
        let proposal=LocalProposal(model:.pro,plan:command,report:report,variants:cuts,epoch:0,
            sources:[v.id],selection:[],project:movie.id,length:10,keepSound:false)
        let before=movie
        for idx in 0..<3 {
            let copy=try proposal.projectCopy(movie,variant:idx,trimMusic:false)
            precondition(copy.clip(pin.id)==pin && copy.clip(audio)==before.clip(audio) && copy.choice==idx)
            precondition(copy.options[idx].clips.allSatisfy{$0.sound.mute && $0.trackSubject})
            let expectedTrack=cuts[idx].move=="tilt" ? "rotation":"scale"
            precondition(copy.options[idx].clips.first?.tracks[expectedTrack]?.count==2)
        }
        precondition(movie==before)
        let result=try proposal.projectCopy(movie,variant:0,trimMusic:false)
        let impact=result.at(30,.picture)[0]
        precondition(impact.get("punch",impact.phase(30))>0.7 && impact.get("flash",impact.phase(30))>0.7)
        print("PASS three Qwen proposals round-trip, manual approval, V1 pin and A1 protection, real drop keyframes")
        TestSuite.assertThrows{_=try board.decode(json.replacingOccurrences(of:"[0,1,2]",with:"[999]"))}
        TestSuite.assertThrows{_=try board.decode("[]")}
        TestSuite.assertThrows{_=try ModelChange.plan(#"[{"op":"remove","key":"saturation","value":0}]"#,request:"Sarsıntıyı kaldır",model:"test")}
        print("PASS malformed, unrelated and out-of-range model operations rejected")
    }
}
