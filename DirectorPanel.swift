import SwiftUI
import UIKit
import PhotosUI

struct DirectorPanel:View {
    @EnvironmentObject var s:Studio
    @State private var prompt=""
    @State private var generation=true
    @State private var variant=0
    @State private var keepSound=true
    @AppStorage("localModel") private var modelValue=ModelSource.pro.rawValue
    @State private var selectionOnly=false
    @State private var matchDuration=true
    @State private var reference:PhotosPickerItem?
    @State private var autoCaptions=false
    @State private var language=L("tr-TR","en-US")
    var captionLanguage:String? {autoCaptions ? language:nil}
    var videos:[Source]{s.project.sources.filter{$0.kind == .video}}
    var body:some View{
        inputs
        ModelControls()
        assistant
        if generation {styles}
        cuts
    }
    @ViewBuilder private var cuts:some View {
        if !s.project.options.isEmpty {
            VStack(alignment:.leading,spacing:11){
                GroupTitle(L("Kurgular","Cuts"),s.project.style)
                HStack{
                    ForEach(Array(s.project.options.enumerated()),id:\.element.id){i,item in
                        Button{s.option(i,trimMusic:matchDuration,captionLanguage:captionLanguage)}label:{
                            VStack(spacing:6){
                                Text(item.name).font(.headline.monospacedDigit())
                                Text("\(item.clips.count) "+L("plan","shots")).font(.caption)
                            }.frame(maxWidth:.infinity).padding(.vertical,10)
                            .background(s.project.choice==i ? Color.iris.opacity(0.15):Color.secondary.opacity(0.055),in:RoundedRectangle(cornerRadius:14))
                        }.buttonStyle(.plain)
                    }
                }
                if !s.engineReport.isEmpty {Text(s.engineReport).micro()}
            }.block()
        }
    }
    private var inputs:some View {
        VStack(alignment:.leading,spacing:13){
            GroupTitle(L("Kaynaklar","Sources"),"\(s.aiSources.count) / \(videos.count)")
            MediaButtons()
            if let track=s.project.clip(s.project.rhythm.source) {
                HStack {
                    Image(systemName:"waveform").foregroundStyle(Color.iris)
                    Text(track.label).lineLimit(1)
                    Spacer()
                    Text(s.project.row(track.lane)?.name ?? "").monospaced().foregroundStyle(.secondary)
                }.font(.subheadline.weight(.medium))
            }
            if generation && !videos.isEmpty {
                Toggle(L("Videonun kendi sesini koru","Keep original video sound"),isOn:$keepSound).font(.subheadline)
            }
            if !videos.isEmpty {
                ScrollView(.horizontal,showsIndicators:false){
                    LazyHStack(spacing:9){
                        ForEach(videos){m in
                            Button{if s.aiSources.contains(m.id){s.aiSources.remove(m.id)}else{s.aiSources.insert(m.id)}}label:{
                                Thumb(url:s.depot.original(s.project.id,m),at:m.firstPTS+min(0.5,m.duration/3))
                                    .frame(width:87,height:78).clipShape(RoundedRectangle(cornerRadius:14))
                                    .overlay(alignment:.topTrailing){
                                        Image(systemName:s.aiSources.contains(m.id) ? "checkmark.circle.fill":"circle")
                                            .symbolRenderingMode(.palette).foregroundStyle(.white,Color.iris).background(.black.opacity(0.24),in:Circle()).padding(6)
                                    }.overlay(alignment:.bottomLeading){Text(clock(m.duration)).font(.caption2).foregroundStyle(.white).shadow(radius:2).padding(7)}
                            }.buttonStyle(.plain).accessibilityLabel(m.label)
                        }
                    }
                }
            }
            HStack{
                FileButton(.reference){Label(L("Referans","Reference"),systemImage:"folder")}
                PhotosPicker(selection:$reference,matching:.videos,preferredItemEncoding:.current){Image(systemName:"photo.on.rectangle").accessibilityLabel(L("Referans video","Reference video"))}
                    .onChange(of:reference){_,item in if let item {reference=nil;s.loadPhotos([item],reference:true)}}
                Spacer()
                if s.project.profile.reference != nil{Button(L("Profil","Profile")){s.show(.profile)}}
            }.buttonStyle(.glass).font(.subheadline)
            if let source=s.project.clip(s.project.rhythm.source){
                MenuLine(source.label,"waveform",number(s.project.rhythm.bpm,1)+" BPM · \(s.project.rhythm.drops.count) drop"){s.show(.beats)}
                Toggle(L("Müziği kurgu uzunluğuna uyarla","Fit music to picture length"),isOn:$matchDuration).font(.subheadline)
            }
            if !videos.isEmpty {Button(L("Kare analizini aç","Frame analysis")){s.show(.analysis)}.font(.subheadline)}
        }.block()
        .onAppear {
            if let code=s.project.directorLanguage {language=code;autoCaptions=true}
        }
    }
    private var styles:some View {
        VStack(alignment:.leading,spacing:12){
            GroupTitle(L("Stil","Style"),s.template.rawValue)
            ScrollView(.horizontal,showsIndicators:false){
                LazyHStack(spacing:9){
                    ForEach(Template.allCases){item in
                        Button{s.template=item;feedback()}label:{
                            ArtTile(item:item).frame(width:114,height:87)
                                .overlay(RoundedRectangle(cornerRadius:19).strokeBorder(.white.opacity(0.9),lineWidth:item==s.template ? 2:0))
                                .padding(2).overlay(RoundedRectangle(cornerRadius:21).strokeBorder(Color.iris,lineWidth:item==s.template ? 2:0))
                        }.buttonStyle(.plain)
                    }
                }
            }
            Text(L("Stil ve hedef süre modele rehberlik eder. Yeni bir plan istediğinde geçerli olur.","Style and target duration guide the next request to the model.")).micro()
            Measure(L("Hedef süre","Target length"),$s.target,1...180,step:1,unit:" s",digits:0)
            Text(L("V1 üzerindeki kilitli ve gruplu bölümler korunur. Yeterli görüntü yoksa kurgu daha kısa biter.","Locked and grouped shots on V1 are kept. Limited material can produce a shorter edit.")).micro()
            Toggle(L("Klip konuşmalarına altyazı ekle","Caption speech in clips"),isOn:$autoCaptions).font(.subheadline)
            if autoCaptions {
                Picker(L("Konuşma dili","Speech language"),selection:$language){
                    ForEach(Lexicon.locales,id:\.self){code in Text(Lexicon.name(code)).tag(code)}
                }
                Text(L("Ayrı bir cihaz içi konuşma modeli gerekir. Ritim için eklediğin ses tanıma dışında kalır. Her kurgu otomatik satırları yeniler, kilitli satırlar korunur.","Requires a separate on-device speech model. Music is excluded. Each cut replaces generated lines, keeping pinned lines.")).micro()
            }
        }.block()
    }
    var model:ModelSource {ModelSource(rawValue:modelValue) ?? .pro}
    var blocked:Bool {
        if !ModelVault.installed(model) || s.busy != nil || prompt.count>460 {return true}
        if generation {return s.aiSources.isEmpty}
        return prompt.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || (selectionOnly && s.selection.isEmpty)
    }
    private var assistant:some View {
        VStack(alignment:.leading,spacing:13) {
            GroupTitle(L("Kurgu asistanı","Edit assistant"),model.rawValue+"B")
            Picker(L("İşlem","Action"),selection:$generation){
                Text(L("Yeni plan","New edit")).tag(true)
                Text(L("Revizyon","Revision")).tag(false)
            }.pickerStyle(.segmented)
            if !generation {
                Toggle(L("Yalnızca seçilen klipler","Selected clips only"),isOn:$selectionOnly).disabled(s.selection.isEmpty)
                Text(selectionOnly ? L("Görüntü seçimi kullanılır.","Uses selected video clips."):L("V1’de kilitli veya gruplu olmayan klipleri düzenler.","Revises ungrouped, unlocked clips on V1.")).micro()
            }else{
                Text(s.template.rawValue+" · "+number(s.target,0)+" s").micro()
            }
            ForEach(Array(s.project.log.filter{$0.title.contains("Qwen")}.suffix(2))){entry in
                Text(entry.title).font(.caption).frame(maxWidth:.infinity,alignment:.leading).padding(10)
                    .background(Color.iris.opacity(0.06),in:RoundedRectangle(cornerRadius:14))
            }
            TextField(generation ? L("Ör. drop anında zoom ve flaş","Try zoom and flash on the drop"):L("Sarsıntıyı kaldır","Remove the shake"),text:$prompt,axis:.vertical)
                .textFieldStyle(.plain).padding(15).lineLimit(2...5).background(Color.secondary.opacity(0.065),in:RoundedRectangle(cornerRadius:18))
            if prompt.count>460 {Text("\(prompt.count) / 460").foregroundStyle(.red).font(.caption)}
            Primary(generation ? L("Üç plan öner","Propose three edits"):L("Revizyon öner","Propose changes"),"sparkles"){
                variant=0
                UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),to:nil,from:nil,for:nil)
                s.askModel(prompt,generate:generation,onlySelection:selectionOnly,keepSound:keepSound)
            }.disabled(blocked)
            if let ready=s.proposal {
                proposalPanel(ready)
            }else{
                Text(L("Sen Uygula’ya dokunana kadar zaman çizelgesi değişmez.","The timeline stays unchanged until you tap Apply.")).micro()
            }
            if s.canUndo {Button(L("Son değişikliği geri al","Undo last change")){s.travel(true)}.font(.subheadline)}
        }.block()
        .onChange(of:prompt){_,_ in s.proposal=nil}
        .onChange(of:generation){_,_ in s.proposal=nil;variant=0}
        .onChange(of:selectionOnly){_,_ in s.proposal=nil}
        .onChange(of:s.template){_,_ in s.proposal=nil}
        .onChange(of:s.target){_,_ in s.proposal=nil}
        .onChange(of:keepSound){_,_ in s.proposal=nil}
        .onChange(of:s.aiSources){_,_ in s.proposal=nil}
        .onDisappear{if s.tray != .assistant {s.proposal=nil}}
    }
    @ViewBuilder func proposalPanel(_ p:LocalProposal)->some View{
        VStack(alignment:.leading,spacing:12){
            Label(p.model.title,systemImage:"checkmark.shield").font(.subheadline.bold()).foregroundStyle(Color.iris)
            Text(p.plan.instruction).font(.callout)
            if let options=p.report?.options,p.variants.indices.contains(variant),options.indices.contains(variant) {
                Picker(L("Plan","Plan"),selection:$variant){
                    ForEach(options.indices,id:\.self){i in Text(options[i].name).tag(i)}
                }.pickerStyle(.segmented)
                let cut=p.variants[variant],shots=options[variant].clips
                let time=Double(shots.last?.end ?? 0)/Double(s.project.fps)
                Text("\(shots.count) "+L("sahne","shots")+"  ·  "+number(time,1)+" s  ·  \(cut.speed)%").font(.subheadline.bold())
                ScrollView(.horizontal,showsIndicators:false){
                    HStack(spacing:7){
                        ForEach(shots){c in
                            if let m=s.project.source(c.asset) {
                                VStack(alignment:.leading,spacing:4){
                                    Thumb(url:s.depot.original(s.project.id,m),at:m.firstPTS+c.map.at(0.35))
                                        .frame(width:85,height:67).clipShape(RoundedRectangle(cornerRadius:11))
                                    Text(number(Double(c.frames)/Double(s.project.fps),1)+" s").font(.caption2.monospacedDigit())
                                }.accessibilityLabel(m.label)
                            }
                        }
                    }
                }
                let details=[cut.grade,cut.move,cut.transition.rawValue].map{titleOf($0)}
                Text(details.joined(separator:" · ")).font(.subheadline)
                if !cut.effects.isEmpty {
                    let effects=cut.effects.map{titleOf($0)}.joined(separator:" + ")
                    Text(effects+" · "+titleOf(cut.on)+" · \(cut.power)%").font(.subheadline)
                    if (cut.on=="drop" || cut.on=="beat") && !shots.contains(where:{$0.tracks[cut.effects[0]] != nil}) {
                        Text(L("Bu bölümde uygun vurgu yok. Ritim efekti uygulanmayacak.","No matching marker in this section. The timed effect will not be applied.")).micro()
                    }
                }
                Text(L("V1’deki kilitsiz ve grupsuz sahneler değişecek. Kilitli sahneler korunur.","This replaces ungrouped unlocked shots on V1. Locked shots stay in place.")).micro()
            }else{
                Text(description(p.plan)).font(.subheadline)
            }
            HStack(spacing:12){
                Button(L("Vazgeç","Discard")){s.proposal=nil}.buttonStyle(.glass)
                Primary(L("Uygula","Apply"),"checkmark"){
                    s.applyProposal(p,variant:p.plan.generate ? variant:0,trimMusic:matchDuration,captionLanguage:captionLanguage)
                }
            }
        }.padding(13).background(Color.iris.opacity(0.055),in:RoundedRectangle(cornerRadius:20))
    }
    func description(_ p:Plan)->String{
        var parts=[String]()
        if p.generate{parts.append(L("Üç kurgu","Three cuts"))}
        if let style=p.style{parts.append(style.rawValue)}
        if let j=p.join {parts.append(titleOf(j.rawValue))}
        if let speed=p.speed{parts.append(number(speed)+"×")}
        if let loop=p.loop{parts.append(loop ? "Loop +":"Loop −")}
        for (k,v) in p.keys.sorted(by:{$0.key<$1.key}){parts.append(titleOf(k)+" "+number(v))}
        for (k,v) in p.beat.sorted(by:{$0.key<$1.key}){parts.append((p.atDrop ? "Drop":"Beat")+" · "+titleOf(k)+" "+number(v))}
        parts.append(contentsOf:p.remove.map{"− "+titleOf($0)})
        return parts.joined(separator:"  ·  ")
    }
}
struct AnalysisPanel:View {
    @EnvironmentObject var s:Studio
    var body:some View{
        let media=s.project.sources.filter{$0.kind == .video || $0.kind == .reference}
        Primary(L("Tüm kareleri analiz et","Analyze all frames"),"viewfinder"){s.analyze()}.disabled(media.isEmpty)
        if media.isEmpty {Button(L("Video ekle","Add video")){s.show(.media)}}
        ForEach(media){item in
            VStack(alignment:.leading,spacing:10){
                Text(item.label).font(.headline).lineLimit(2)
                if let scan=s.scans[item.id]{
                    GroupTitle(L("İşlenen kare","Processed frames"),"\(scan.count) / \(scan.expected)")
                    let count=max(1,scan.count)
                    Canvas{ctx,size in
                        let strideSize=max(1,count/280)
                        for i in stride(from:0,to:count,by:strideSize) {
                            let point=scan.points[i]
                            let h=size.height*point.value.clamped(0,1)
                            ctx.fill(Path(CGRect(x:Double(i)*size.width/Double(count),y:size.height-h,width:2,height:h)),with:.color(point.flat ? .gray:.iris))
                        }
                        for t in scan.cuts {ctx.fill(Path(CGRect(x:t*size.width/scan.length,y:0,width:1,height:size.height)),with:.color(.mint))}
                    }.frame(height:55)
                    metric(L("Kesim / Flaş","Cuts / Flashes"),scan.cuts.count,scan.flashes)
                    metric(L("Vision / Yazı tespiti","Vision / Text detection"),scan.visionFrames,scan.detectedText)
                    metric(L("Yüz alanı / Takip edilen","Face region / Tracked"),scan.points.filter{$0.faceHeight>0}.count,scan.points.filter{$0.followed}.count)
                    metric(L("Düşük ayrıntı / Tekdüze","Low detail / Flat"),scan.points.filter{$0.texture<0.12}.count,scan.points.filter{$0.flat}.count)
                    if item.kind == .reference {Button(L("Stil tahminini kullan","Use style estimate")){s.useReference(item)}} 
                }
                Button(L("Yeniden analiz et","Reanalyze")){s.analyze([item.id],force:true)}
            }.block()
        }
        Text(L("Önem puanı hareket, netlik ve görsel belirginlikten hesaplanır. Eşleşmeler benzerlik tahminidir. Karakter kimliği doğrulanmaz.","Importance uses motion, sharpness and saliency. Matches indicate similarity, not a verified identity.")).micro()
        ForEach(s.project.clips.filter{!$0.autoReason.isEmpty}.prefix(60)){c in
            Button{s.choose(c.id,seek:true);s.player.seek(c.start);s.tray=nil}label:{
                VStack(alignment:.leading){Text(code(c.start,s.project.fps)+" · "+number(c.autoRating));Text(c.autoReason).micro()}.block()
            }.buttonStyle(.plain)
        }
    }
    func metric(_ name:String,_ a:Int,_ b:Int)->some View{
        HStack{Text(name);Spacer();Text("\(a) / \(b)").monospacedDigit()}.font(.subheadline)
    }
}
struct ProfilePanel:View{
    private func overview(_ p:Profile)->String {
        let cuts=L("kesim","cuts")
        let shakes=L("sarsıntı","shakes")
        let beats=L("ritim uyumu","beat alignment")
        let percentage=number(p.beatAgreement*100,0)
        return "\(p.cuts.count) \(cuts) · \(p.shakes.count) \(shakes) · \(percentage)% \(beats)"
    }
    private func series(_ values:[Double],limit:Int,suffix:String="")->String {
        values.prefix(limit).map{number($0)+suffix}.joined(separator:"  ")
    }
    @EnvironmentObject var s:Studio
    var body:some View{
        let p=s.project.profile
        VStack(alignment:.leading,spacing:13){
            GroupTitle(L("Tahmini referans profili","Estimated style profile"))
            Text(L("Kaynak projenin ayarları bilinmiyor. Ölçümler ve tahminler bu cihazdaki videodan çıkarılır.","Source settings are unknown. Measurements and estimates come from the local reference.")).micro()
            Toggle(L("Kurguya uygula","Use for editing"),isOn:s.binding(\.profile.enabled,"Reference"))
            Text(verbatim:overview(p)).micro()
            Text(verbatim:series(p.cuts,limit:60,suffix:"s")).font(.caption.monospacedDigit())
            Text(verbatim:"Zoom · "+series(p.zoom,limit:14)).micro()
            Text(verbatim:L("Hız · ","Speed · ")+series(p.speed,limit:20)).micro()
            SelectBar(Join.allCases,s.binding(\.profile.join,"Transition")){titleOf($0.rawValue)}
            SelectBar(TypeMotion.allCases,s.binding(\.profile.text,"Text motion")){titleOf($0.rawValue)}
            Measure(L("Tempo","Pace"),s.binding(\.profile.pace,"Pace"),0.35...2.2)
            Measure(L("Hareket gücü","Motion amplitude"),s.binding(\.profile.amplitude,"Amplitude"),0...1.5)
            Measure(titleOf("contrast"),s.binding(\.profile.tone,"Contrast"),0...2)
            Measure(titleOf("saturation"),s.binding(\.profile.saturation,"Saturation"),0...2)
            Measure(titleOf("temp"),s.binding(\.profile.warmth,"Warmth"),-0.25...0.25)
            Primary(L("Kurguya dön","Open AI Edit"),"arrow.right"){s.show(.assistant)}
        }.block()
    }
}
