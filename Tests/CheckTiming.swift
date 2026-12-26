import Foundation

enum Issue:Error {
    case problem(String)
    init(_ message:String){self = .problem(message)}
}
@main enum CheckTiming {
    static func clip(_ name:String,duration:Int,changes:[Double],flash:Int) -> Footage {
        var points=[SamplePoint]()
        for i in 0..<(60*duration){
            let t=Double(i)/60
            var m=AFMetrics()
            m.energy=i%60>=45 ? 0.92:0.12
            m.luma=0.45;m.sharpness=0.08;m.contrast=0.25;m.saturation=0.30
            m.flash=i==flash ? 1:0
            m.dy=i%2==0 ? 0.03: -0.03
            let cut=changes.contains(t)
            points.append(SamplePoint(t:t,m:m,cut:cut,x:0.5,y:0.55,boxHeight:0.33,textY:nil,saliencyOK:false,textOK:false))
        }
        return Footage(url:URL(fileURLWithPath:"/"+name),origin:1,length:Double(duration),expected:points.count,points:points,
            beats:[],cuts:changes,visionFrames:0,textFrames:0,detectedText:0,flashes:flash<0 ? 0:1,zooms:0,shakes:4,
            blur:0,glow:0,beatMatches:0,contrast:0.25,color:0.30,warmth:0,energy:0.3)
    }
    static func main() throws {
        try testCuration()
        try testTimeline()
        let ref=clip("reference",duration:6,changes:[1,2,3,4,5],flash:75)
        let template=Inspiration(ref)
        precondition(template.traces.count==6)
        precondition(template.traces.reduce(0){$0+$1.frameCount}==360)
        precondition(template.traces[1].flashPositions==[0.25])
        precondition(template.traces[1].widths[3]>template.traces[1].widths[0])
        for trace in template.traces {precondition(abs(trace.widths.reduce(0,+)-1)<0.000001)}
        let a=clip("a",duration:9,changes:[],flash: -1)
        let b=clip("b",duration:7,changes:[],flash: -1)
        precondition(Inspiration(a).traces.reduce(0){$0+$1.frameCount}==540)
        var s=Score(media:[a,b],music:nil,shots:[])
        s.beats=[0.96,2.01,3.06,4,5.12,5.5]
        let plans=try DirectorCut.options(s,seconds:6,look:1,reference:ref,match:nil)
        precondition(plans.count==3 && plans[0].shots.count==6)
        precondition(abs(plans[0].shots[0].duration-0.96)<0.001)
        for plan in plans {
            precondition(abs(plan.total-6)<0.16)
            precondition(plan.media.allSatisfy{$0.url != ref.url})
            precondition(Set(plan.shots.map{$0.source}).count==2)
            for shot in plan.shots {
                precondition(shot.start>=0 && shot.start+shot.length<=plan.media[shot.source].length+0.000001)
                precondition(shot.trace != nil && shot.duration>0)
            }
        }
        var prior = -1.0
        let marks=MotionTrace.flashes([0.1,0.2,0.6,0.81],start:0,duration:1,last:&prior)
        precondition(marks==[0.1,0.6])
        precondition(MotionTrace.impulses(marks,at:0.05,falloff:0.1)==0)
        precondition(MotionTrace.impulses(marks,at:0.6,falloff:0.1)==1)
        let hits=AudioPulse.peaks((0..<220).map{i in (Double(i)*0.015,[40,80,120,160].contains(i) ? 1.0:0.0)})
        precondition(hits.count==4)
        let short=try DirectorCut.options(s,seconds:0.18,look:7,reference:nil,match:nil)
        precondition(short.allSatisfy{!$0.shots.isEmpty && $0.total<=0.181})
        print("PASS reference 360/360, 960 source frames, motion curves, beat placement, flash spacing, three independent edits")
    }
}
