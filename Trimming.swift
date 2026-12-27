import SwiftUI

extension Studio{
    func clipBinding<T>(_ path:WritableKeyPath<Clip,T>,_ fallback:T,_ label:String)->Binding<T>{
        Binding(get:{self.focused?[keyPath:path] ?? fallback},set:{ v in
            self.alter(label,merge:label){$0[keyPath:path]=v}
        })
    }
    func binding<T>(_ path:WritableKeyPath<MovieProject,T>,_ label:String)->Binding<T>{
        Binding(get:{self.project[keyPath:path]},set:{ value in
            self.edit(label,merge:label){$0[keyPath:path]=value}
        })
    }
    func sound<T>(_ path:WritableKeyPath<Sound,T>,_ initial:T,_ label:String)->Binding<T>{
        clipBinding((\Clip.sound).appending(path:path),initial,label)
    }
    func title<T>(_ path:WritableKeyPath<Words,T>,_ initial:T,_ label:String)->Binding<T>{
        clipBinding((\Clip.words).appending(path:path),initial,label)
    }
    func fps(_ value:Int){
        if value != project.fps{
            let n=Int((Double(frame)*Double(value)/Double(project.fps)).rounded())
            edit("FPS",at:n){p in try p.perform(.changeFPS(value))}
        }
    }
}
struct CanvasPanel:View {
    @EnvironmentObject var s:Studio
    var body:some View{
        VStack(alignment:.leading,spacing:16){
            GroupTitle(L("En boy oranı","Aspect ratio"))
            RatioChooser(value:s.binding(\.format,L("Kadraj","Canvas")))
            GroupTitle(L("Kare hızı","Frame rate"))
            Picker("FPS",selection:Binding(get:{s.project.fps},set:s.fps)){
                ForEach([24,25,30,60],id:\.self){n in Text("\(n) fps").tag(n)}
            }.pickerStyle(.segmented)
            Toggle(L("Döngü sonu","Loop ending"),isOn:s.binding(\.loop,L("Döngü","Loop")))
        }.block()
        if s.role == .picture{
            Toggle(L("Görüntüyü sığdır","Fit entire image"),isOn:s.clipBinding(\.fit,false,L("Sığdır","Fit"))).block()
        }
    }
}
struct AtFrame:View{
    @ObservedObject var player:Transport
    let c:Clip
    let fps:Int
    var body:some View{
        HStack(spacing:10){
            Button{player.seek(max(c.start,player.frame-1))}label:{Image(systemName:"chevron.left").frame(width:24,height:32)}
            VStack(spacing:0){
                Text(code(player.frame,fps)).font(.caption.monospacedDigit())
                Slider(value:Binding(get:{Double(player.frame.clamped(c.start,c.end-1))},set:{player.seek(Int($0.rounded()))}),in:Double(c.start)...Double(max(c.end-1,c.start+1)),step:1)
                    .disabled(c.frames<2).accessibilityLabel(L("Oynatma kafası","Playhead"))
            }
            Button{player.seek(min(c.end-1,player.frame+1))}label:{Image(systemName:"chevron.right").frame(width:24,height:32)}
        }
    }
}
struct CutPanel:View{
    @EnvironmentObject var s:Studio
    let c:Clip
    @State private var ripple=true
    @State private var delta=1
    @ObservedObject var player:Transport
    var body:some View{
        VStack(spacing:12){
            GroupTitle(c.label,"\(c.frames) f")
            AtFrame(player:player,c:c,fps:s.project.fps)
            HStack{
                Button(L("Başı kes","Trim start")){s.action(.trim(c.id,player.frame,c.end,ripple),L("Başı kes","Trim start"))}.disabled(player.frame<=c.start || player.frame>=c.end)
                Button(L("Böl","Split")){s.action(.split(c.id,player.frame),L("Böl","Split"))}.disabled(player.frame<=c.start || player.frame>=c.end)
                Button(L("Sonu kes","Trim end")){s.action(.trim(c.id,c.start,player.frame+1,ripple),L("Sonu kes","Trim end"))}.disabled(player.frame<c.start || player.frame>=c.end-1)
            }.buttonStyle(.glass).font(.subheadline)
            Toggle(L("Boşluğu kapat","Ripple"),isOn:$ripple)
            Button(L("Seçimi sil","Delete selection"),role:.destructive){s.action(.del(s.selection,ripple),L("Sil","Delete"))}.frame(maxWidth:.infinity,alignment:.leading)
        }.block()
        VStack(spacing:13){
            Stepper("\(delta>0 ? "+":"")\(delta) "+L("kare","frames"),value:$delta,in:-6000...6000)
            MenuLine("Roll","arrow.left.and.right",L("Sonraki kliple sınırı taşı","Move the cut to the next clip")){s.action(.roll(c.id,delta),"Roll")}
            MenuLine("Slide","arrow.left.and.right.square",L("Komşuları kırparak kaydır","Shift and trim neighbors")){s.action(.slide(c.id,delta),"Slide")}
            if c.asset != nil {MenuLine("Slip","film",L("Kaynak içeriğini kaydır","Shift source within the cut")){s.action(.slip(c.id,delta),"Slip")}}
        }.block()
    }
}
struct MovePanel:View{
    @EnvironmentObject var s:Studio
    let c:Clip
    @State private var delta=0
    @State private var length=1
    var body:some View{
        VStack(alignment:.leading,spacing:14){
            GroupTitle(L("Seçilen klipler","Selected clips"),"\(s.selection.count)")
            Stepper("\(delta>0 ? "+":"")\(delta) "+L("kare","frames"),value:$delta,in:-s.project.duration...5_184_000)
            HStack{
                Button(L("Taşı","Move")){s.action(.move(s.selection,delta),L("Taşı","Move"))}.disabled(delta==0)
                Button(L("Grupla","Group")){s.action(.group(s.selection,true),L("Grupla","Group"))}.disabled(s.selection.count<2)
                Button(L("Ayır","Ungroup")){s.action(.group(s.selection,false),L("Grubu çöz","Ungroup"))}.disabled(c.group==nil)
            }.buttonStyle(.glass)
            Text(L("Seçili bir klibi boşluğa taşı veya aynı sıradaki başka bir klibin üzerine bırakarak sırala.","Drag a selected clip into a gap or over another clip on the same track to reorder.")).micro()
        }.block()
        if let role=s.role {
            VStack(alignment:.leading,spacing:14){
                GroupTitle(L("Katman","Track"))
                HStack{
                    ForEach(s.project.lanes.filter{$0.role==role && !$0.locked},id:\.id){l in
                        Button(l.name){s.alter(L("Katmanı değiştir","Move to track")){$0.lane=l.id}}.disabled(l.id==c.lane)
                    }
                    Button{_ = s.edit(L("Yeni katman","New track")){p in
                        let lane=p.room(role,start:c.start,end:c.end,new:true)
                        try p.change(c.id){$0.lane=lane}
                    }}label:{Image(systemName:"plus")}
                }.buttonStyle(.glass)
                if role == .text || role == .effect || s.project.source(c.asset)?.kind == .photo {
                    Stepper("\(length) f · "+clock(Double(length)/Double(s.project.fps)),value:$length,in:1...5_184_000)
                    Button(L("Süreyi uygula","Apply duration")){s.action(.duration(c.id,length),L("Süreyi değiştir","Duration"))}.disabled(length==c.frames)
                }
                if role == .picture || role == .audio {
                    Menu(L("Medyayı değiştir","Replace media")){
                        ForEach(s.project.sources.filter{role == .picture ? [.photo,.video].contains($0.kind):($0.sound && $0.kind != .reference)}){m in
                            Button(m.label){s.action(.replace(c.id,m.id),L("Değiştir","Replace"))}
                        }
                    }
                }
            }.block().onAppear{length=c.frames}
        }
    }
}
struct SpeedPanel:View{
    @EnvironmentObject var s:Studio
    let c:Clip
    @ObservedObject var player:Transport
    @State private var rate=1.0
    @State private var still=15
    @State private var source=0.0
    @State private var selected=0
    var body:some View{
        if let m=s.project.source(c.asset),m.kind != .photo {
            VStack(alignment:.leading,spacing:13){
                Measure(L("Göreli hız","Relative speed"),$rate,0.1...8,step:0.05,unit:"×")
                HStack{
                    Button(L("Uygula","Apply")){s.action(.duration(c.id,max(1,Int((Double(c.frames)/rate).rounded()))),L("Hız","Speed"))}.disabled(abs(rate-1)<0.001)
                    Button(L("Ters çevir","Reverse")){s.action(.reverse(c.id),L("Ters çevir","Reverse"))}
                }.buttonStyle(.glass)
                if m.sound {Toggle(L("Ses perdesini koru","Preserve pitch"),isOn:s.sound(\.preservePitch,true,L("Perde","Pitch")))}
                if s.role == .picture{
                    Picker(L("Ara kare","Interpolation"),selection:s.clipBinding(\.interpolation,.sample,L("Ara kare","Interpolation"))){
                        Text(L("Kaynak","Sample")).tag(Interpolation.sample)
                        Text(L("Karıştır","Blend")).tag(Interpolation.blend)
                        Text("Optical Flow").tag(Interpolation.flow)
                    }.pickerStyle(.segmented)
                    Text(L("Optik akış Vision desteği gerektirir. Hatalarda sessizce başka yönteme geçilmez.","Optical Flow requires Vision support. A failure is reported without automatic substitution.")).micro()
                }
            }.block()
            if s.role == .picture {
                VStack{
                    Stepper(L("Dondur","Freeze")+" · \(still) f",value:$still,in:1...3600)
                    Button(L("Bu kareyi dondur","Freeze this frame")){s.action(.hold(c.id,player.frame,still),L("Dondur","Freeze frame"))}
                }.block()
            }
            VStack(alignment:.leading,spacing:14){
                GroupTitle(L("Zaman eşleme","Time remapping"),L("Kaynak","Source")+" · "+number(c.time(player.frame))+" s")
                AtFrame(player:player,c:c,fps:s.project.fps)
                let first=c.map.first?.v ?? 0,last=c.map.last?.v ?? m.duration
                HStack{
                    Button(L("Doğrusal","Linear")){s.action(.velocity(c.id,[Key(0,first),Key(1,last)]),"1×",stay:true)}
                    Button(L("Hız rampası","Ramp")){
                        let d=last-first
                        let keys=[Key(0,first,Curve(type:.easeIn)),Key(0.3,first+d*0.46),Key(0.72,first+d*0.59,Curve(type:.easeOut)),Key(1,last)]
                        s.action(.velocity(c.id,keys),L("Hız rampası","Speed ramp"),stay:true)
                    }
                }.buttonStyle(.glass)
                CurveChart(keys:c.map,value:0,range:0...max(0.01,m.duration),at:c.phase(player.frame))
                SelectBar(Array(c.map.indices),$selected){i in number(c.map[i].u*100,1)+"%"}
                Measure(L("Kaynak zamanı","Source time"),$source,0...max(0.001,m.duration),step:0.001,unit:" s",digits:3)
                Button(L("Oynatma kafasına düğüm ekle","Set point at playhead")){
                    var map=c.map
                    map.upsert(Key(c.phase(player.frame),source))
                    s.action(.velocity(c.id,map),L("Zaman noktası","Time point"),stay:true)
                }
                if c.map.indices.contains(selected) {
                    let knot=c.map[selected]
                    HStack{
                        Button(L("Noktaya git","Go to point")){source=knot.v;player.seek(min(c.end-1,c.start+Int((knot.u*Double(c.frames)).rounded())))}
                        if knot.u>0 && knot.u<1 {
                            Button(L("Kaldır","Remove"),role:.destructive){
                                var map=c.map;map.remove(at:selected);selected=0;s.action(.velocity(c.id,map),L("Noktayı kaldır","Remove point"),stay:true)
                            }
                        }
                    }.buttonStyle(.glass)
                    if selected<c.map.count-1{
                        GraphEditor(curve:Binding(get:{knot.curve},set:{v in
                            s.alter(L("Hız eğrisi","Velocity curve"),merge:"velocity"){item in if item.map.indices.contains(selected){item.map[selected].curve=v}}
                        }))
                    }
                }
            }.block().onAppear{source=c.time(player.frame).clamped(0,m.duration)}
        }else {Text(L("Fotoğraf süresi Katman panelinden ayarlanır.","Change photo duration in Layer.")).micro()}
    }
}
