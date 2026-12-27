import SwiftUI
import PhotosUI

struct DirectorPanel:View {
    @EnvironmentObject var s:Studio
    @State private var prompt=""
    @State private var selectionOnly=false
    @State private var matchDuration=true
    @State private var reference:PhotosPickerItem?
    @State private var autoCaptions=false
    @State private var language=L("tr-TR","en-US")
    var captionLanguage:String? {autoCaptions ? language:nil}
    var videos:[Source]{s.project.sources.filter{$0.kind == .video}}
    var body:some View{
        cuts
        inputs
        styles
        assistant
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
            let recipe=s.template.recipe
            Text(titleOf(recipe.join.rawValue)+"  ·  "+recipe.peaks.keys.sorted().map{titleOf($0)}.joined(separator:" / ")).micro()
            Measure(L("Hedef süre","Target length"),$s.target,1...180,step:1,unit:" s",digits:0)
            Text(L("V1 üzerindeki kilitli ve gruplu bölümler korunur. Yeterli görüntü yoksa kurgu daha kısa biter.","Locked and grouped shots on V1 are kept. Limited material can produce a shorter edit.")).micro()
            Toggle(L("Klip konuşmalarına altyazı ekle","Caption speech in clips"),isOn:$autoCaptions).font(.subheadline)
            if autoCaptions {
                Picker(L("Konuşma dili","Speech language"),selection:$language){
                    ForEach(Lexicon.locales,id:\.self){code in Text(Lexicon.name(code)).tag(code)}
                }
                Text(L("Yerel dil modeli gerekir. Ritim için eklediğin ses tanıma dışında kalır. Her kurgu otomatik satırları yeniler, kilitli satırlar korunur.","Requires an on-device model. Music is excluded. Each cut replaces generated lines, keeping pinned lines.")).micro()
            }
            Primary(L("Üç kurgu oluştur","Create three edits"),"sparkles"){
                s.direct(Plan(instruction:s.template.rawValue,generate:true,style:s.template),onlySelection:false,trimMusic:matchDuration,captionLanguage:captionLanguage)
            }.disabled(s.aiSources.isEmpty)
        }.block()
    }
    private var assistant:some View {
        VStack(alignment:.leading,spacing:14){
            GroupTitle(L("Kurgu asistanı","Edit assistant"))
            Text(L("Komut kuralları cihazda çalışır. Desteklenmeyen komutlar için varsa Apple’ın yerel dil modeli kullanılır.","Commands use local rules, with an optional on-device Apple language model for other requests.")).micro()
            if !s.selection.isEmpty {Toggle(L("Revizyon yalnızca seçime","Revise selection only"),isOn:$selectionOnly)}
            ForEach(Array(s.project.log.filter{$0.title.contains("Local rules") || $0.title.contains("Apple Intelligence")}.suffix(4))){entry in
                Text(entry.title).font(.caption).frame(maxWidth:.infinity,alignment:.leading).padding(10).background(Color.iris.opacity(0.06),in:RoundedRectangle(cornerRadius:14))
            }
            HStack(alignment:.bottom){
                TextField(L("Ör. drop anında zoom ve flaş","Try zoom and flash on the drop"),text:$prompt,axis:.vertical)
                    .lineLimit(1...5).onChange(of:prompt){_,_ in s.plan=nil}
                RoundAction("arrow.up",L("Komutu çöz","Interpret")){s.request(prompt)}.disabled(prompt.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
            }.padding(9).background(Color.secondary.opacity(0.065),in:RoundedRectangle(cornerRadius:21))
            if let plan=s.plan {
                Text(description(plan)).font(.subheadline)
                Text(plan.engine).micro()
                Primary(L("Planı uygula","Apply plan"),"checkmark"){s.direct(plan,onlySelection:selectionOnly,trimMusic:matchDuration,captionLanguage:captionLanguage)}
            }
            if s.canUndo {Button(L("Son değişikliği geri al","Undo last change")){s.travel(true)}}
        }.block()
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
