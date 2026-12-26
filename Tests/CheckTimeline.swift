import Foundation
extension CheckTiming {
 static func testTimeline()throws {
    let file=UUID().uuidString+".mov"
    var src=footage(file,6){_,_,m,_ in m.signature=UInt64.max-17}
    src.hasSound=true
    let data=try JSONEncoder().encode(src)
    let decoded=try JSONDecoder().decode(Footage.self,from:data)
    precondition(decoded.count==src.count && decoded.points[5].m.signature==UInt64.max-17)
    var a=Shot(source:0,start:0.5,length:2.3)
    a.pinned=true;a.title="Sahne"
    var s=Score(media:[src],music:nil,shots:[a,Shot(source:0,start:3,length:2.4)])
    s.fx=[0,1]
    s.allBeats=[0.1,1.2,2.5,3.7];s.allAccents=[1.2,3.7];s.musicDuration=8
    s.shiftMusic(to:1.2)
    precondition(s.beats.count==3 && s.beats.first==0 && s.accents.count==2)
    let raw="1\r\n00:00:00,500 --> 00:00:01,200\r\nİlk satır\r\n\r\n2\r\n00:00:02.100 --> 00:00:03.600\r\nTek cümle\r\n"
    let loaded=try CaptionText.parse(raw,limit:5)
    s.applyCaptions(loaded)
    let rebuilt=s.titlesOnTimeline
    precondition(rebuilt.count==2 && rebuilt[1].text=="Tek cümle")
    precondition(abs(rebuilt[1].start-2.1)<0.0001 && abs(rebuilt[1].end-3.6)<0.0001)
    let roundtrip=try CaptionText.parse(CaptionText.srt(rebuilt),limit:5)
    precondition(roundtrip.count==2 && roundtrip.first?.text=="İlk satır")
    let env=s.musicEnvelope(upTo:s.total)
    precondition(env.first?.t==0 && env.last?.level==0 && env.contains{$0.level>0 && $0.level<0.43})
    for i in env.indices.dropFirst() {precondition(env[i].t>env[i-1].t)}
    let shot=s.shots[0]
    guard let front=shot.portion(0,0.38,fx:s.fx),let back=shot.portion(0.38,1,fx:s.fx) else{preconditionFailure("split")}
    precondition(abs(front.start+front.length-back.start)<0.0001)
    precondition(abs(front.duration+back.duration-shot.duration)<0.0001)
    precondition(abs(front.length+back.length-shot.length)<0.0001)
    precondition(abs(front.length/shot.length-0.48)<0.0001)
    s.shots.replaceSubrange(0...0,with:[front,back])
    precondition(s.titlesOnTimeline.count==2)
    let draft=Draft(id:UUID(),name:"Kurgu",modified:Date(),active:0,alternatives:[s],clips:[file],reference:nil,
                    audio:nil,seconds:15,selected:0,fps:60,locale:"tr-TR",automatic:true)
    try draft.validate()
    let bytes=try JSONEncoder().encode(draft)
    let doc=try JSONDecoder().decode(Draft.self,from:bytes)
    precondition(doc.alternatives[0].media.isEmpty && doc.alternatives[0].shots[1].pinned)
    precondition(abs(doc.length-s.total)<0.00001 && doc.alternatives[0].titlesOnTimeline.count==2)
    precondition(!Vault.permitted("../foo.mov") && !Vault.permitted("test.txt"))
    print("PASS cached frame data, cut inside speed ramp, timed captions, SRT round trip, music offset, ducking, draft restore")
 }
}