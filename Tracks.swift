import SwiftUI
extension Role {
    var tint:Color{
        switch self{case .picture:return .iris;case .text:return Color(red:0.78,green:0.41,blue:0.15);case .effect:return .purple;case .audio:return .teal}
    }
    var symbol:String {
        switch self{case .picture:return "film";case .text:return "textformat";case .effect:return "wand.and.stars";case .audio:return "waveform"}
    }
}
struct Waveform:View {
    let clip:Clip
    let source:Source
    let low:Double
    let high:Double
    let tint:Color
    var body:some View{
        Canvas {context,size in
            guard source.waveStep>0,!source.wave.isEmpty else{return}
            var path=Path()
            let samples=Int(max(1,min(1100,size.width/2.9)))
            let center=size.height*0.5
            for n in 0..<samples {
                let fraction=Double(n)/Double(samples)
                let t=clip.map.at(low+(high-low)*fraction)
                let index=Int(t/source.waveStep).clamped(0,source.wave.count-1)
                let a=min(1.0,sqrt(max(0,Double(source.wave[index]))))
                let h=max(0.75,center*a)
                let x=fraction*size.width+1
                path.move(to:CGPoint(x:x,y:center-h));path.addLine(to:CGPoint(x:x,y:center+h))
            }
            context.stroke(path,with:.color(tint),style:StrokeStyle(lineWidth:1.9,lineCap:.round))
        }
    }
}
struct TimeScale:View {
    let at:Int
    let px:Double
    let p:MovieProject
    var body:some View{
        Canvas {ctx,size in
            let x=size.width/2
            let fps=p.fps
            var strideFrames=max(1,fps/10)
            for step in [1,2,3,5,6,10,12,15,24,25,30,60,120,240,600] where Double(step)*px>=48 {strideFrames=step;break}
            let first=max(0,at-Int(x/px)-strideFrames)/strideFrames*strideFrames
            let end=min(p.duration+fps,at+Int(x/px)+strideFrames)
            if end>=first{
                for f in stride(from:first,through:end,by:strideFrames) {
                    let left=x+Double(f-at)*px
                    let label=strideFrames<fps ? code(f,fps):clock(Double(f)/Double(fps))
                    let letter=Text(label).font(.system(size:9,weight:.medium,design:.monospaced)).foregroundColor(.secondary)
                    ctx.draw(letter,at:CGPoint(x:left,y:7))
                    ctx.fill(Path(CGRect(x:left,y:15,width:1,height:4)),with:.color(.secondary.opacity(0.45)))
                    for i in 1...3 {
                        let pos=left+Double(i*strideFrames)*px*0.25
                        ctx.fill(Path(CGRect(x:pos,y:17,width:1,height:2)),with:.color(.secondary.opacity(0.24)))
                    }
                }
            }
            for (index,list) in [p.rhythm.beats,p.rhythm.bass,p.rhythm.drops].enumerated(){
                for mark in list {
                    let left=x+Double(mark-at)*px
                    if left<0 || left>size.width {continue}
                    let tint:[Color]=[.mint,.orange,.pink]
                    ctx.fill(Path(CGRect(x:left-0.5,y:20,width:index==2 ? 2:1,height:size.height-20)),with:.color(tint[index].opacity(index==2 ? 0.8:0.44)))
                }
            }
        }.allowsHitTesting(false)
    }
}
private struct ClipStrip:View {
    @EnvironmentObject var s:Studio
    let clip:Clip
    let lane:Lane
    let px:Double
    let fraction:ClosedRange<Double>
    let selected:Bool
    let height:CGFloat
    let width:Double
    let source:Source?
    var body:some View{
        let tint=lane.role.tint
        let shape=RoundedRectangle(cornerRadius:7)
        ZStack(alignment:.leading){
            shape.fill(tint.opacity(selected ? 0.22:0.105))
            if let src=source {
                if lane.role == .picture && width>20 {
                    HStack(spacing:1){
                        let n=max(1,min(9,Int(width/51)))
                        ForEach(0..<n,id:\.self){j in
                            let u=fraction.lowerBound+Double(j)*(fraction.upperBound-fraction.lowerBound)/Double(n)
                            let bucket=(clip.map.at(u)*2).rounded()/2
                            Thumb(url:s.depot.original(s.project.id,src),at:src.firstPTS+bucket,limit:128)
                        }
                    }.overlay(Color.black.opacity(0.20))
                }
                if src.sound && !clip.sound.mute {
                    Waveform(clip:clip,source:src,low:fraction.lowerBound,high:fraction.upperBound,tint:lane.role == .picture ? Color.white.opacity(0.86):tint)
                        .frame(height:lane.role == .picture ? 12:height-10).frame(maxHeight:.infinity,alignment:lane.role == .picture ? .bottom:.center).padding(.horizontal,2)
                }
            }
            if width>27 {
                HStack(spacing:4){
                    if clip.locked || lane.locked {Image(systemName:"lock.fill")}
                    else if clip.group != nil {Image(systemName:"link")}
                    if clip.transition.kind != .cut {Image(systemName:"rectangle.split.2x1.fill")}
                    if width>51 && lane.role != .audio {Text(clip.label).lineLimit(1)}
                }.font(.system(size:10,weight:.semibold))
                    .foregroundStyle(lane.role == .picture ? Color.white:tint).padding(.horizontal,6)
                    .frame(maxHeight:.infinity,alignment:lane.role == .picture ? .topLeading:.leading).padding(.top,lane.role == .picture ? 4:0)
            }
            if selected {
                Canvas{ctx,size in
                    let all=Set(clip.tracks.values.flatMap{$0.map{$0.u}})
                    for u in all where fraction.contains(u){
                        let x=(u-fraction.lowerBound)*px*Double(clip.frames)
                        let y=size.height*0.5
                        var path=Path()
                        path.move(to:CGPoint(x:x,y:y-4));path.addLine(to:CGPoint(x:x+4,y:y))
                        path.addLine(to:CGPoint(x:x,y:y+4));path.addLine(to:CGPoint(x:x-4,y:y));path.closeSubpath()
                        ctx.fill(path,with:.color(.white));ctx.stroke(path,with:.color(.iris),lineWidth:1.5)
                    }
                }
            }
        }.frame(width:max(1,width-1),height:height-4).clipShape(shape)
            .overlay(shape.strokeBorder(selected ? Color.iris:tint.opacity(0.18),lineWidth:selected ? 2:0.7))
            .opacity(lane.hidden || (lane.muted && lane.role == .audio) ? 0.46:1)
    }
}
struct Tracks:View {
    @EnvironmentObject var s:Studio
    @ObservedObject var player:Transport
    @State private var scrubStart:Int?
    @State private var moving=Set<UUID>()
    @State private var offset=0
    @State private var zoomBase:Double?
    let header=53.0
    var unit:Double{s.zoom/Double(s.project.fps)}
    func height(_ lane:Lane)->Double{lane.role == .picture ? 50:38}
    var body:some View{
        GeometryReader {g in
            let w=max(1,g.size.width-header)
            let p=s.project
            ZStack(alignment:.topLeading){
                TimeScale(at:player.frame,px:unit,p:p).frame(width:w,height:g.size.height).clipped().offset(x:header)
                HStack(spacing:0){
                    Button{s.snap.toggle();feedback()}label:{
                        Image(systemName:"arrow.left.and.right.righttriangle.left.righttriangle.right").font(.caption.bold()).frame(width:header,height:21).foregroundStyle(s.snap ? Color.iris:Color.secondary)
                    }.buttonStyle(.plain).accessibilityLabel(L("Hizala","Snap"))
                    Color.clear.frame(width:w,height:23).contentShape(Rectangle()).gesture(scrub)
                }
                ScrollView(.vertical,showsIndicators:false){
                    LazyVStack(spacing:0){
                        ForEach(p.lanes){lane in
                            HStack(spacing:0){
                                label(lane).frame(width:header,height:height(lane))
                                clips(lane,w).frame(width:w,height:height(lane)).clipped()
                            }
                        }
                    }
                }.scrollDisabled(moving.count>0 || scrubStart != nil).padding(.top,23).scrollBounceBehavior(.basedOnSize)
                ZStack(alignment:.top){
                    Rectangle().fill(Color.primary.opacity(0.84)).frame(width:1.4)
                    RoundedRectangle(cornerRadius:3).fill(Color.primary).frame(width:10,height:7)
                }.offset(x:header+w*0.5-5).allowsHitTesting(false)
            }.simultaneousGesture(MagnifyGesture().onChanged{value in
                if zoomBase==nil {zoomBase=s.zoom}
                s.zoom=((zoomBase ?? s.zoom)*value.magnification).clamped(8,720)
            }.onEnded{_ in zoomBase=nil})
        }
    }
    var scrub:some Gesture {
        DragGesture(minimumDistance:2).onChanged{v in
            if scrubStart==nil{scrubStart=player.frame;player.pause()}
            let f=(scrubStart ?? 0)-Int((v.translation.width/unit).rounded())
            player.seek(f)
        }.onEnded{_ in scrubStart=nil}
    }
    func label(_ lane:Lane)->some View{
        Menu{
            Button(lane.locked ? L("Kilidi aç","Unlock track"):L("Katmanı kilitle","Lock track"),systemImage:lane.locked ? "lock.open":"lock"){toggle(lane,\Lane.locked)}
            if lane.role != .audio {Button(lane.hidden ? L("Göster","Show"):L("Gizle","Hide"),systemImage:"eye"){toggle(lane,\Lane.hidden)}.disabled(lane.locked)}
            if lane.role == .picture || lane.role == .audio {Button(lane.muted ? L("Sesi aç","Unmute"):L("Sustur","Mute"),systemImage:"speaker.slash"){toggle(lane,\Lane.muted)}.disabled(lane.locked)}
            if s.project.ordered(lane.id).isEmpty && s.project.lanes.filter({$0.role==lane.role}).count>1 {
                Button(L("Boş katmanı sil","Remove empty track"),role:.destructive){s.edit(L("Katmanı sil","Remove track")){$0.lanes.removeAll{$0.id==lane.id}}}.disabled(lane.locked)
            }
        }label:{
            HStack(spacing:4){
                Image(systemName:lane.locked ? "lock.fill":lane.hidden ? "eye.slash":lane.muted ? "speaker.slash":lane.role.symbol)
                Text(lane.name).lineLimit(1)
            }.font(.system(size:10,weight:.semibold)).foregroundStyle(lane.role.tint).frame(width:header-2,height:height(lane)).contentShape(Rectangle())
        }
    }
    func toggle(_ l:Lane,_ key:WritableKeyPath<Lane,Bool>){
        _=s.edit(l.name,locks:key == \Lane.locked){p in if let i=p.lanes.firstIndex(where:{$0.id==l.id}) {p.lanes[i][keyPath:key].toggle()}}
    }
    func clips(_ lane:Lane,_ width:Double)->some View{
        let f=player.frame
        let step=unit
        let visible=s.project.ordered(lane.id).filter{clip in
            (Double(clip.end-f)*step > -width/2 && Double(clip.start-f)*step<width/2) || moving.contains(clip.id)
        }
        return ZStack(alignment:.leading){
            RoundedRectangle(cornerRadius:8).fill(Color.secondary.opacity(0.045)).padding(.vertical,2)
                .contentShape(Rectangle()).gesture(scrub)
                .onTapGesture{point in player.pause();player.seek(f+Int(((point.x-width/2)/step).rounded()));s.choose(nil)}
            ForEach(visible){clip in
                strip(clip,lane,width)
            }
        }
    }
    func strip(_ clip:Clip,_ lane:Lane,_ width:Double)->some View {
        let left=width/2+Double(clip.start-player.frame+(moving.contains(clip.id) ? offset:0))*unit
        let total=Double(clip.frames)*unit
        let a=max(0,left),b=max(a,min(width,left+total))
        let low=((a-left)/total).clamped(0,1),high=((b-left)/total).clamped(low,1)
        return ClipStrip(clip:clip,lane:lane,px:unit,fraction:low...high,selected:s.selection.contains(clip.id),height:height(lane),width:b-a,source:s.project.source(clip.asset))
            .frame(width:b-a).contentShape(Rectangle())
            .onTapGesture{player.pause();s.choose(clip.id,extend:s.multiple,seek:!s.multiple);feedback()}
            .gesture(drag(clip)).offset(x:a).zIndex(moving.contains(clip.id) ? 2:1)
            .accessibilityElement(children:.ignore).accessibilityLabel(clip.label+" "+code(clip.start,s.project.fps))
            .accessibilityAddTraits(s.selection.contains(clip.id) ? .isSelected:[])
    }
    func drag(_ c:Clip)->some Gesture {
        DragGesture(minimumDistance:5,coordinateSpace:.global).onChanged{v in
            guard zoomBase==nil,abs(v.translation.width)>abs(v.translation.height) else{return}
            if !s.selection.contains(c.id) || s.project.locked(c){
                if scrubStart==nil{player.pause();scrubStart=player.frame}
                player.seek((scrubStart ?? player.frame)-Int((v.translation.width/unit).rounded()));return
            }
            if moving.isEmpty{player.pause();moving=s.project.expanded(s.selection);feedback(.medium)}
            let d=Int((v.translation.width/unit).rounded())
            let threshold=max(1,Int(7/unit))
            let left=s.project.snapped(c.start+d,except:moving,threshold:threshold)-c.start
            let right=s.project.snapped(c.end+d,except:moving,threshold:threshold)-c.end
            offset=s.snap ? (left != d ? left:right):d
        }.onEnded{_ in
            defer{offset=0;moving=[];scrubStart=nil}
            guard !moving.isEmpty,offset != 0 else{return}
            if moving.count==1,c.group==nil,let target=s.project.ordered(c.lane).first(where:{$0.id != c.id && $0.active(c.start+offset+c.frames/2)}) {
                s.action(.reorder(c.id,target.id),L("Sırala","Reorder"))
            }else{s.action(.move(moving,offset),L("Taşı","Move"))}
            if let start=s.project.clip(c.id)?.start {player.seek(start)}
        }
    }
}
