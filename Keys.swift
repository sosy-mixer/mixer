import SwiftUI

private let names:[String:(String,String)]=[
    "x":("Konum X","Position X"),"y":("Konum Y","Position Y"),"scale":("Ölçek","Scale"),"rotation":("Döndür","Rotation"),
    "opacity":("Opaklık","Opacity"),"cropX":("Kırp X","Crop X"),"cropY":("Kırp Y","Crop Y"),
    "cropW":("Kırpma eni","Crop width"),"cropH":("Kırpma boyu","Crop height"),
    "motion":("Hareket bulanıklığı","Motion blur"),"glow":("Parıltı","Glow"),"bloom":("Işık yayılımı","Bloom"),
    "rgb":("RGB ayrımı","RGB split"),"aberration":("Renk sapması","Chromatic aberration"),"shake":("Sarsıntı","Shake"),
    "lens":("Lens bozulması","Lens distortion"),"grain":("Gren","Film grain"),"vignette":("Vinyet","Vignette"),
    "trail":("Hayalet iz","Ghost trail"),"flash":("Flaş","Flash"),"punch":("Ani zoom","Punch zoom"),"impact":("Darbe","Impact"),
    "lines":("Hız çizgileri","Speed lines"),"manga":("Manga","Manga"),"exposure":("Pozlama","Exposure"),
    "contrast":("Kontrast","Contrast"),"saturation":("Doygunluk","Saturation"),"highlights":("Parlak alanlar","Highlights"),
    "shadows":("Gölgeler","Shadows"),"temp":("Sıcaklık","Temperature"),"tint":("Renk tonu","Tint"),
    "hueTarget":("Hedef ton","Target hue"),"hueWidth":("Ton aralığı","Hue width"),"hue":("HSL ton","HSL hue"),
    "hslS":("HSL doygunluk","HSL saturation"),"hslL":("HSL parlaklık","HSL lightness"),
    "red":("Kırmızı eğri","Red curve"),"green":("Yeşil eğri","Green curve"),"blue":("Mavi eğri","Blue curve"),
    "master":("Ana eğri","Master curve"),"lutMix":("LUT karışımı","LUT mix"),"maskX":("Maske X","Mask X"),
    "maskY":("Maske Y","Mask Y"),"maskW":("Maske eni","Mask width"),"maskH":("Maske boyu","Mask height"),
    "angle":("Açı","Angle"),"feather":("Kenar yumuşatma","Feather"),"tolerance":("Tolerans","Tolerance"),
    "spill":("Renk sızıntısı","Spill"),"stabilize":("Sabitleme","Stabilization"),"sharp":("Keskinlik","Sharpness"),
    "denoise":("Gürültü azaltma","Denoise"),"upscale":("Büyütme ayrıntısı","Upscale detail"),"size":("Boyut","Size"),
    "spacing":("Harf aralığı","Letter spacing"),"stroke":("Kontur","Stroke"),"shadow":("Gölge","Shadow"),
    "linear":("Doğrusal","Linear"),"easeIn":("Yavaş başla","Ease in"),"easeOut":("Yavaş bitir","Ease out"),
    "smooth":("Yumuşak","Smooth"),"bezier":("Bézier","Bézier"),"cut":("Kes","Cut"),"dissolve":("Çözünme","Dissolve"),
    "black":("Karartma","Dip to black"),"whip":("Kaydır","Whip pan"),"zoom":("Yakınlaş","Zoom"),"spin":("Dönüş","Spin"),
    "blur":("Bulanık","Blur"),"glitch":("Parazit","Glitch"),"reveal":("Maske açılımı","Reveal"),"match":("Eşlemeli","Match cut"),
    "rectangle":("Dikdörtgen","Rectangle"),"circle":("Daire","Circle"),"freeform":("Serbest","Freeform"),
    "chroma":("Renk anahtarı","Chroma key"),"subject":("Özne","Subject"),"off":("Kapalı","Off"),
    "normal":("Normal","Normal"),"screen":("Ekran","Screen"),"multiply":("Çarp","Multiply"),"overlay":("Kaplama","Overlay"),
    "add":("Ekle","Add"),"lighten":("Aç","Lighten"),"darken":("Koyulaştır","Darken"),"difference":("Fark","Difference"),
    "softLight":("Yumuşak ışık","Soft light"),"still":("Sabit","Still"),"typewriter":("Daktilo","Typewriter"),
    "kinetic":("Kinetik","Kinetic"),"karaoke":("Karaoke","Karaoke")
]
func titleOf(_ key:String)->String {
    if let v=names[key]{return L(v.0,v.1)}
    if key.hasSuffix("_black"){return L("Siyah","Black")}
    if key.hasSuffix("_white"){return L("Beyaz","White")}
    if key.hasSuffix("_low"){return L("Koyu","Low")}
    if key.hasSuffix("_high"){return L("Açık","High")}
    return key
}

struct CurveChart:View{
    let keys:[Key]
    let value:Double
    let range:ClosedRange<Double>
    let at:Double
    var body:some View{
        Canvas{ctx,size in
            let w=size.width,h=size.height
            func y(_ v:Double)->Double{h-(v-range.lowerBound)/max(0.000001,range.upperBound-range.lowerBound)*h}
            for n in 1...3 {
                let x=Double(n)*0.25
                ctx.fill(Path(CGRect(x:x*w,y:0,width:0.6,height:h)),with:.color(.secondary.opacity(0.2)))
                ctx.fill(Path(CGRect(x:0,y:x*h,width:w,height:0.6)),with:.color(.secondary.opacity(0.2)))
            }
            var path=Path()
            for i in 0...192{
                let u=Double(i)/192,point=CGPoint(x:w*u,y:y(keys.at(u,default:value)))
                if i==0 {path.move(to:point)}else{path.addLine(to:point)}
            }
            ctx.stroke(path,with:.color(.iris),style:StrokeStyle(lineWidth:2.1,lineCap:.round))
            for k in keys.prefix(1200) {ctx.fill(Path(ellipseIn:CGRect(x:k.u*w-3.25,y:y(k.v)-3.25,width:6.5,height:6.5)),with:.color(.iris))}
            ctx.fill(Path(CGRect(x:at*w,y:0,width:1.4,height:h)),with:.color(.primary.opacity(0.72)))
        }.frame(height:82).padding(10).background(Color.secondary.opacity(0.056),in:RoundedRectangle(cornerRadius:13))
    }
}
struct GraphEditor:View{
    @Binding var curve:Curve
    @State private var active:Int?
    var body:some View{
        SelectBar(Easing.allCases,$curve.type){titleOf($0.rawValue)}
        if curve.type == .bezier {
            GeometryReader {geo in
                let w=geo.size.width,h=geo.size.height
                let a=CGPoint(x:curve.a.x*w,y:(1-curve.a.y)*h),b=CGPoint(x:curve.b.x*w,y:(1-curve.b.y)*h)
                let start=CGPoint(x:0,y:h),end=CGPoint(x:w,y:0)
                ZStack(alignment:.topLeading){
                    Path{p in p.move(to:start);p.addLine(to:a);p.move(to:end);p.addLine(to:b)}
                        .stroke(.secondary,style:StrokeStyle(lineWidth:1,dash:[4,3]))
                    Path{p in p.move(to:start);p.addCurve(to:end,control1:a,control2:b)}.stroke(Color.iris,lineWidth:2.4)
                    ForEach(0..<2,id:\.self){i in
                        Circle().fill(Color.white).overlay(Circle().strokeBorder(Color.iris,lineWidth:2)).frame(width:19,height:19)
                            .shadow(color:.black.opacity(0.15),radius:3).position(i==0 ? a:b)
                            .accessibilityLabel(L("Kontrol noktası","Control point")+" \(i+1)")
                    }
                }.contentShape(Rectangle()).gesture(DragGesture(minimumDistance:0).onChanged{d in
                    if active==nil {active=hypot(d.location.x-a.x,d.location.y-a.y)<hypot(d.location.x-b.x,d.location.y-b.y) ? 0:1}
                    let v=XY((d.location.x/max(1,w)).clamped(0,1),(1-d.location.y/max(1,h)).clamped(0,1))
                    var next=curve
                    if active==0 {next.a=XY(min(v.x,curve.b.x),min(v.y,curve.b.y))}
                    else {next.b=XY(max(v.x,curve.a.x),max(v.y,curve.a.y))}
                    curve=next
                }.onEnded{_ in active=nil})
            }.frame(height:122).padding(16).background(Color.secondary.opacity(0.055),in:RoundedRectangle(cornerRadius:16))
        }
    }
}
struct ParameterPad:View{
    @EnvironmentObject var s:Studio
    @ObservedObject var player:Transport
    let names:[String]
    @State private var selected:String
    init(_ fields:[String],_ player:Transport){names=fields;self.player=player;_selected=State(initialValue:fields.first ?? "opacity")}
    var body:some View{
        if let c=s.focused,!names.isEmpty {
            let key=names.contains(selected) ? selected:names[0]
            let phase=c.phase(player.frame)
            let curve=c.tracks[key] ?? []
            let value=c.get(key,phase)
            let range=Param.bounds(key)
            VStack(alignment:.leading,spacing:12){
                SelectBar(names,Binding(get:{key},set:{selected=$0})){titleOf($0)}
                AtFrame(player:player,c:c,fps:s.project.fps)
                Measure(titleOf(key),Binding(get:{value},set:{v in
                    s.alter(titleOf(key),merge:key){$0.set(key,v,curve.isEmpty ? nil:phase)}
                }),range,step:range.upperBound>10 ? 0.5:0.001,digits:3)
                HStack{
                    let on=curve.contains{abs($0.u-phase)<0.000001}
                    Button{
                        s.alter(titleOf(key)){item in
                            if on {item.tracks[key]?.removeAll{abs($0.u-phase)<0.000001};if item.tracks[key]?.isEmpty==true {item.set(key,value)}}
                            else {item.set(key,value,phase)}
                        }
                    }label:{Label(on ? L("Noktayı sil","Remove key"):L("Anahtar kare","Keyframe"),systemImage:on ? "diamond.fill":"diamond")}
                    Spacer()
                    Button{ s.clipboard=CopiedTrack(key:key,keys:curve,value:value);feedback() }label:{Image(systemName:"doc.on.doc")}.accessibilityLabel(L("Kopyala","Copy"))
                    Button{
                        if let copy=s.clipboard {
                            let from=Param.bounds(copy.key)
                            func adapt(_ v:Double)->Double{range.lowerBound+(v-from.lowerBound)/(from.upperBound-from.lowerBound)*(range.upperBound-range.lowerBound)}
                            s.alter(L("Anahtar kareleri yapıştır","Paste keyframes")){item in
                                item.set(key,adapt(copy.value))
                                for k in copy.keys {item.set(key,adapt(k.v),k.u,k.curve)}
                            }
                        }
                    }label:{Image(systemName:"clipboard")}.disabled(s.clipboard==nil).accessibilityLabel(L("Yapıştır","Paste"))
                    Button{s.alter(L("Sıfırla","Reset")){$0.set(key,Param.initial(key))}}label:{Image(systemName:"arrow.counterclockwise")}.accessibilityLabel(L("Sıfırla","Reset"))
                }.buttonStyle(.glass).font(.subheadline)
                if !curve.isEmpty {graph(c,key,curve,phase)}
            }.block()
        }
    }
    @ViewBuilder func graph(_ c:Clip,_ name:String,_ keys:[Key],_ u:Double)->some View {
        CurveChart(keys:keys,value:c.get(name,u),range:Param.bounds(name),at:u)
        let prev=keys.last{$0.u<u-0.00001},next=keys.first{$0.u>u+0.00001}
        HStack{
            Button{if let t=prev?.u{seek(t,c)}}label:{Image(systemName:"chevron.backward")}.disabled(prev==nil)
            Spacer();Text("\(keys.count) "+L("nokta","points")).micro();Spacer()
            Button{if let t=next?.u{seek(t,c)}}label:{Image(systemName:"chevron.forward")}.disabled(next==nil)
        }
        if keys.count>=2 {
            let i=(keys.insertion(u+0.000001)-1).clamped(0,keys.count-2)
            let point=keys[i]
            GraphEditor(curve:Binding(get:{point.curve},set:{v in
                s.alter(L("Eğri","Curve"),merge:name+".curve"){$0.set(name,point.v,point.u,v)}
            }))
        }
    }
    func seek(_ u:Double,_ c:Clip){player.seek(min(c.end-1,c.start+Int((u*Double(c.frames)).rounded())))}
}
struct ParameterView:View {
    @EnvironmentObject var s:Studio
    let tool:Tray
    let c:Clip
    var body:some View{
        switch tool {
        case .motion:
            ParameterPad(s.role == .text ? Array(Param.motion.prefix(5)):Param.motion,s.player)
            if s.role == .picture {Toggle(L("Kareye sığdır","Fit inside canvas"),isOn:s.clipBinding(\.fit,false,L("Sığdır","Fit"))).block()}
            Picker(L("Karışım","Blend"),selection:s.clipBinding(\.blend,.normal,L("Karışım","Blend"))){
                ForEach(Compositing.allCases,id:\.self){Text(titleOf($0.rawValue)).tag($0)}
            }.block()
        case .color:
            ParameterPad(Param.color.filter{!ToneCurve.channels.contains($0)},s.player)
            ToneEditor(c:c,player:s.player)
            VStack(alignment:.leading,spacing:12){
                Picker("LUT",selection:s.clipBinding(\.lut,nil,"LUT")){
                    Text(L("Yok","None")).tag(nil as UUID?)
                    ForEach(s.project.sources.filter{$0.kind == .cube}){m in Text(m.label).tag(Optional(m.id))}
                }
                FileButton(.cube){Label(L("LUT içe aktar","Import LUT")+" · .cube",systemImage:"cube")}.buttonStyle(.glass)
            }.block()
        case .enhance:
            if s.project.source(c.asset)?.kind == .video {
                Button{
                    let wanted = !c.trackSubject
                    if wanted,let id=c.asset,s.scans[id]==nil{
                        s.run(L("Özne taranıyor","Tracking subject")){signal in
                            try await s.collect([id],report:signal)
                            s.alter(L("Akıllı kadraj","Smart framing")){$0.trackSubject=true;$0.fit=false}
                        }
                    }else{s.alter(L("Akıllı kadraj","Smart framing")){$0.trackSubject=wanted;if wanted{$0.fit=false}}}
                }label:{Label(L("Özneyi ortala","Center subject"),systemImage:c.trackSubject ? "checkmark.circle.fill":"viewfinder")}.buttonStyle(.glass)
                if let id=c.asset,s.scans[id]==nil {
                    Primary(L("Sabitleme için analiz et","Analyze for stabilization"),"scope"){s.analyze([id],showAfter:false)}
                }
            }
            ParameterPad(s.scans[c.asset ?? UUID()] == nil ? Array(Param.enhance.dropFirst()):Param.enhance,s.player)
                .id(s.scans.count)
            Text(L("Büyütme, gerektiğinde Lanczos örnekleme ve düşük yoğunluklu keskinleştirme uygular.","When scaling up, enhancement uses Lanczos resampling and mild sharpening.")).micro()
        default:
            ParameterPad(s.role == .effect ? Param.fx.filter{!["trail","punch"].contains($0)}+["opacity"]:Param.fx,s.player)
        }
    }
}
struct JoinPanel:View {
    @EnvironmentObject var s:Studio
    let c:Clip
    var body:some View{
        if let previous=s.project.ordered(c.lane).first(where:{$0.end==c.start}){
            VStack(alignment:.leading,spacing:14){
                Text(previous.label+"  →  "+c.label).micro().lineLimit(2)
                SelectBar(Join.allCases,s.clipBinding(\.transition.kind,.cut,L("Geçiş","Transition"))){titleOf($0.rawValue)}
                if c.transition.kind != .cut {
                    let maxFrames=min(c.frames,previous.frames)
                    let amount=c.transition.frames.clamped(1,maxFrames)
                    Stepper(L("Süre","Duration")+" · \(amount) f",value:Binding(get:{amount},set:{v in
                        s.alter(L("Geçiş süresi","Length"),merge:"transitionDuration"){$0.transition.frames=v}
                    }),in:1...max(1,maxFrames))
                    Measure(L("Şiddet","Intensity"),s.clipBinding(\.transition.amount,1,L("Şiddet","Intensity")))
                    Measure(L("Yön","Direction"),s.clipBinding(\.transition.direction,0,L("Yön","Direction")),-180...180,step:1,unit:"°",digits:0)
                    GraphEditor(curve:s.clipBinding(\.transition.curve,Curve(),L("Geçiş eğrisi","Transition curve")))
                    Button(L("Geçişi oynat","Play transition")){s.tray=nil;s.player.seek(max(0,c.start-s.project.fps/2));s.player.toggle()}.buttonStyle(.glass)
                }
            }.block()
        }else {Text(L("Önceki kliple bitişik olan ikinci klibi seç.","Select the incoming clip at a cut between two adjacent clips.")).block()}
    }
}

struct ToneEditor:View {
    @EnvironmentObject var s:Studio
    let c:Clip
    @ObservedObject var player:Transport
    @State private var channel="master"
    private var stroke:Color {
        switch channel {
        case "red":return .red
        case "green":return .green
        case "blue":return .blue
        default:return .primary
        }
    }
    var body:some View {
        let keys=ToneCurve.fields(channel)
        let phase=c.phase(player.frame)
        let curve=ToneCurve(c,channel:channel,phase:phase)
        VStack(alignment:.leading,spacing:12){
            HStack {
                Text(L("RGB eğrileri","RGB curves")).font(.headline)
                Spacer()
                Button {
                    s.alter(L("Eğriyi sıfırla","Reset curve")){piece in
                        for key in keys {piece.set(key,Param.initial(key))}
                    }
                }label:{Image(systemName:"arrow.counterclockwise").frame(width:36,height:36)}
                .accessibilityLabel(L("Kanalı sıfırla","Reset channel"))
            }
            Picker(L("Kanal","Channel"),selection:$channel) {
                ForEach(ToneCurve.channels,id:\.self){name in Text(name=="master" ? "RGB":String(name.prefix(1)).uppercased()).tag(name)}
            }.pickerStyle(.segmented)
            let color=stroke
            Canvas {ctx,size in
                let w=size.width,h=size.height
                var grid=Path()
                for i in 0...4 {
                    let t=CGFloat(i)/4
                    grid.move(to:CGPoint(x:w*t,y:0));grid.addLine(to:CGPoint(x:w*t,y:h))
                    grid.move(to:CGPoint(x:0,y:t*h));grid.addLine(to:CGPoint(x:w,y:t*h))
                }
                grid.move(to:CGPoint(x:0,y:h));grid.addLine(to:CGPoint(x:w,y:0))
                ctx.stroke(grid,with:.color(.secondary.opacity(0.25)),lineWidth:0.7)
                var line=Path()
                for n in 0...160 {
                    let x=Double(n)/160
                    let point=CGPoint(x:x*w,y:h*(1-curve.value(x)))
                    if n==0 {line.move(to:point)} else {line.addLine(to:point)}
                }
                ctx.stroke(line,with:.color(color),style:StrokeStyle(lineWidth:2.2,lineCap:.round))
                for n in 0...4 {
                    let p=CGRect(x:CGFloat(n)*w/4-6,y:h*(1-curve.values[n])-6,width:12,height:12)
                    let dot=Path(ellipseIn:p)
                    ctx.fill(dot,with:.color(Color(uiColor:.systemBackground)))
                    ctx.stroke(dot,with:.color(color),lineWidth:2.2)
                }
            }
            .frame(height:150).contentShape(Rectangle())
            .overlay {
                GeometryReader{g in
                    Color.clear.contentShape(Rectangle()).gesture(DragGesture(minimumDistance:0).onChanged{e in
                        let i=Int((4*e.startLocation.x/max(1,g.size.width)).rounded()).clamped(0,4)
                        let key=keys[i]
                        let v=Double(1-e.location.y/max(1,g.size.height)).clamped(0,1)
                        s.alter(titleOf(channel),merge:key){piece in
                            piece.set(key,v,piece.tracks[key]?.isEmpty==false ? phase:nil)
                        }
                    })
                }
            }
            .padding(8)
        }.block()
        ParameterPad(keys,player).id(channel)
    }
}
