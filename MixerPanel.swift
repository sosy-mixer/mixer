import SwiftUI

struct SoundPanel:View {
    @EnvironmentObject var s:Studio
    let c:Clip
    @State private var band=4
    var body:some View {
        let duration=Double(c.frames)/Double(s.project.fps)
        if let m=s.project.source(c.asset),m.sound{
            VStack(spacing:13){
                GroupTitle(c.label,number(duration,2)+" s")
                Waveform(clip:c,source:m,low:0,high:1,tint:.teal).frame(height:56)
                Toggle(L("Sustur","Mute"),isOn:s.sound(\.mute,false,L("Sustur","Mute")))
                Measure(L("Seviye","Level"),s.sound(\.volume,1,L("Ses düzeyi","Gain")),0...4,unit:"×")
                Measure(L("Giriş","Fade in"),s.sound(\.fadeIn,0,"Fade in"),0...max(duration,0.01),unit:" s")
                Measure(L("Çıkış","Fade out"),s.sound(\.fadeOut,0,"Fade out"),0...max(duration,0.01),unit:" s")
                HStack{
                    Button{ s.edit(L("Ritim kaynağı","Beat source")){$0.setRhythm(c)};s.show(.beats) }label:{Label(L("Ritmi kullan","Use beats"),systemImage:"metronome")}
                    if s.role == .picture {
                        Button(L("Sesi ayır","Detach")){s.action(.detach(c.id),L("Sesi ayır","Detach audio"))}
                    }
                }.buttonStyle(.glass)
            }.block()
            VStack(spacing:13){
                GroupTitle(L("10 bant ekolayzer","10-band EQ"))
                HStack(alignment:.center,spacing:4){
                    ForEach(0..<10,id:\.self){i in
                        let db=c.sound.bands[i]
                        Button{band=i}label:{
                            VStack(spacing:5){
                                ZStack{
                                    Capsule().fill(Color.secondary.opacity(0.09)).frame(width:6,height:78)
                                    Capsule().fill(i==band ? Color.iris:Color.teal).frame(width:6,height:max(2,abs(db)*2.0)).offset(y:-db)
                                    Circle().fill(i==band ? Color.iris:Color.teal).frame(width:11,height:11).offset(y:-db*2)
                                }
                                Text(["31","62","125","250","500","1k","2k","4k","8k","16k"][i]).font(.system(size:10,weight:.medium,design:.rounded)).minimumScaleFactor(0.6)
                            }.frame(maxWidth:.infinity).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }
                }
                Measure(number(Dynamics.centers[band],band<2 ? 1:0)+" Hz",Binding(get:{c.sound.bands[band]},set:{value in
                    s.alter("EQ",merge:"eq"+String(band)){$0.sound.bands[band]=value}
                }),-18...18,step:0.5,unit:" dB",digits:1)
                Button(L("Ekolayzeri sıfırla","Reset EQ")){s.alter("EQ"){$0.sound.bands=Sound().bands}}
            }.block()
            VStack(spacing:13){
                Measure(L("Bas güçlendirme","Bass boost"),s.sound(\.bass,0,L("Bas","Bass")))
                Measure(L("Kompresör","Compressor"),s.sound(\.compressor,0,"Compressor"))
                Measure(L("Sınırlayıcı","Limiter ceiling"),s.sound(\.ceiling,0,"Limiter"),-24...0,step:0.25,unit:" dB")
                Measure(L("Gürültü azaltma","Noise reduction"),s.sound(\.noise,0,L("Gürültü","Noise")))
                Toggle(L("Tepe seviyesini normalleştir","Normalize source peak"),isOn:s.sound(\.normalize,false,L("Normalleştirme","Normalize")))
                Toggle(L("Vokali ayır","Isolate vocals"),isOn:s.sound(\.iso,false,L("Vokal","Vocals"))).disabled(!s.voiceInstalled && !c.sound.iso)
                if !s.voiceInstalled{MenuLine(L("Uygun Core ML modeli gerekli","Compatible Core ML model required"),"cpu"){s.show(.settings)}}
                Primary(L("Miksi dinle","Play mix"),"play.fill"){s.tray=nil;s.player.seek(c.start);s.player.toggle()}
            }.block()
        }
    }
}
struct BeatPanel:View {
    @EnvironmentObject var s:Studio
    @ObservedObject var player:Transport
    @State private var which=0
    @State private var every=2
    @State private var bpm=120.0
    @State private var shift=0
    @State private var strength=0.6
    @State private var selected="shake"
    @State private var marker:Int?
    var path:WritableKeyPath<Rhythm,[Int]> {which==1 ? \.drops:which==2 ? \.bass:\.beats}
    var list:[Int] {s.project.rhythm[keyPath:path]}
    var labels:[String]{[L("Vuruş","Beat"),"Drop",L("Bas","Bass")]}
    var body:some View{
        let rhythm=s.project.rhythm
        VStack(alignment:.leading,spacing:13){
            GroupTitle(L("Ritim haritası","Beat grid"),rhythm.bpm>0 ? number(rhythm.bpm,1)+" BPM":"—")
            Menu{
                ForEach(s.project.clips.filter{s.project.source($0.asset)?.sound==true}){c in
                    Button(c.label+" · "+code(c.start,s.project.fps)){s.edit(L("Ritim kaynağı","Beat source")){$0.setRhythm(c)};bpm=s.project.rhythm.bpm.clamped(40,240)}
                }
            }label:{Label(s.project.clip(rhythm.source)?.label ?? L("Ses kaynağını seç","Select audio source"),systemImage:"waveform")}
            SelectBar([0,1,2],$which){labels[$0]}
            AtFrame(player:player,c:Clip(lane:UUID(),start:0,frames:max(1,s.project.duration)),fps:s.project.fps)
            HStack{
                Button(list.contains(player.frame) ? L("İşareti sil","Remove marker"):L("İşaret ekle","Add marker")){
                    let t=player.frame
                    s.edit(L("Ritim işareti","Beat marker")){p in
                        var values=p.rhythm[keyPath:path]
                        if values.contains(t){values.removeAll{$0==t}}else{values.append(t)}
                        p.rhythm[keyPath:path]=values.sorted()
                    }
                }
                Spacer();Text("\(list.count)").micro()
                Button{if let t=list.last(where:{$0<player.frame}){player.seek(t)}}label:{Image(systemName:"backward.end.fill")}.disabled((list.first ?? Int.max) >= player.frame)
                Button{if let t=list.first(where:{$0>player.frame}){player.seek(t)}}label:{Image(systemName:"forward.end.fill")}.disabled((list.last ?? -1)<=player.frame)
            }.buttonStyle(.glass)
            Stepper(L("Kaydır","Offset")+" · \(shift) f",value:$shift,in:-1200...1200)
            Button(L("İşaretleri kaydır","Shift markers")){
                s.edit(L("İşaretleri kaydır","Shift markers")){p in
                    let values=p.rhythm[keyPath:path].map{$0+shift}.filter{$0>=0 && $0<p.duration}
                    p.rhythm[keyPath:path]=values
                };shift=0
            }.disabled(shift==0 || list.isEmpty)
        }.block()
        VStack(alignment:.leading,spacing:14){
            Measure(L("Tempo","Tempo"),$bpm,40...240,step:0.5,unit:" BPM",digits:1)
            Button(L("Bu kareden vuruş üret","Build beats from here")){
                let f=player.frame
                s.edit(L("Vuruş aralığı","Beat spacing")){p in
                    let step=Double(p.fps)*60/bpm
                    p.rhythm.beats=stride(from:Double(f),to:Double(p.duration),by:step).map{Int($0.rounded())}
                    p.rhythm.bpm=bpm
                };which=0
            }
            Divider()
            Stepper(L("Her N işarette kes","Cut every N markers")+" · \(every)",value:$every,in:1...32)
            Button(L("Seçili video kliplerini böl","Split selected video clips")){
                let points=list.enumerated().filter{$0.offset%every==0}.map{$0.element}
                s.edit(L("Ritmik kesimler","Beat cuts")){p in
                    let clips=p.clips.filter{s.selection.contains($0.id) && p.row($0.lane)?.role == .picture && !p.locked($0)}
                    var count=0
                    for c in clips {
                        for f in points.reversed() where f>c.start && f<c.end {
                            try p.perform(.split(c.id,f));count+=1
                        }
                    }
                    if count==0 {throw Issue(L("Seçimde kesişen işaret yok","No marker intersects the selection"))}
                }
            }.disabled(s.selection.isEmpty || list.isEmpty)
            SelectBar(["shake","punch","flash"],$selected){titleOf($0)}
            Measure(L("Vurgu","Intensity"),$strength)
            Primary(L("Vurguları uygula","Apply accents"),"waveform.path"){
                let points=list
                s.edit(L("Müzik vurguları","Beat effects")){p in
                    let ids=p.clips.filter{!p.locked($0) && p.row($0.lane)?.role == .picture && points.contains(where:$0.active)}.map{$0.id}
                    guard !ids.isEmpty else{throw Issue(L("Vuruşlarla çakışan video yok","No overlapping video"))}
                    let fps=p.fps
                    for id in ids {try p.change(id){$0.pulses([selected:strength],marks:points,fps:fps)}}
                }
            }.disabled(list.isEmpty)
        }.block().onAppear{if rhythm.bpm>0 {bpm=rhythm.bpm.clamped(40,240)}}
    }
}
