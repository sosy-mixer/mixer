import SwiftUI

struct NewProjectView:View {
    @EnvironmentObject var s:Studio
    @State private var title=""
    @State private var folder=""
    @State private var format:Format = .vertical
    @State private var fps=30
    var body:some View{
        VStack(alignment:.leading,spacing:13){
            TextField(L("Proje adı","Project name"),text:$title).font(.title3.bold()).submitLabel(.next)
            Divider()
            HStack{Image(systemName:"folder").foregroundStyle(.secondary);TextField(L("Klasör","Folder"),text:$folder)
                if !s.cards.isEmpty {Menu{ForEach(Array(Set(s.cards.map{$0.folder})).sorted(),id:\.self){item in Button(item.isEmpty ? "—":item){folder=item}}}label:{Image(systemName:"chevron.down")}}}
        }.block()
        VStack(alignment:.leading,spacing:14){
            RatioChooser(value:$format)
            Picker("FPS",selection:$fps){ForEach([24,25,30,60],id:\.self){Text("\($0) fps").tag($0)}}.pickerStyle(.segmented)
            if s.autoStart {SelectBar(Template.allCases,$s.template){$0.rawValue}}
        }.block()
        Primary(s.autoStart ? L("Klipleri seç","Choose clips"):L("Proje oluştur","Create project"),s.autoStart ? "sparkles":"plus"){
            s.create(title,folder,format,fps,s.autoStart)
        }
    }
}
struct RatioChooser:View {
    @Binding var value:Format
    var body:some View{
        HStack(spacing:6){
            ForEach(Format.allCases,id:\.self){r in
                Button{value=r}label:{
                    VStack(spacing:7){
                        RoundedRectangle(cornerRadius:4).stroke(lineWidth:1.6).aspectRatio(r.ratio,contentMode:.fit).frame(width:32,height:28)
                        Text(r.rawValue).font(.caption.weight(.medium))
                    }.frame(maxWidth:.infinity).padding(.vertical,10)
                    .foregroundStyle(r==value ? Color.iris:Color.secondary)
                    .background((r==value ? Color.iris:Color.secondary).opacity(0.08),in:RoundedRectangle(cornerRadius:14))
                }.buttonStyle(.plain)
            }
        }
    }
}
struct ArchiveView:View {
    @EnvironmentObject var s:Studio
    @State private var trash=false
    @State private var folder:String?
    @State private var query=""
    @State private var purge:Summary?
    @State private var editID:UUID?
    @State private var name=""
    @State private var newFolder=""
    var matches:[Summary] {
        s.cards.filter{$0.archived==trash && (folder==nil || $0.folder==folder) && (query.isEmpty || $0.name.localizedCaseInsensitiveContains(query))}
    }
    var body:some View{
        HStack{
            TextField(L("Projelerde ara","Search projects"),text:$query)
            Menu{
                Button(L("Tümü","All")){folder=nil}
                ForEach(Array(Set(s.cards.map{$0.folder})).sorted(),id:\.self){name in
                    Button(name.isEmpty ? L("Klasörsüz","Unfiled"):name){folder=name}
                }
            }label:{Image(systemName:folder==nil ? "folder":"folder.fill")}
            Button{trash.toggle();folder=nil}label:{Image(systemName:trash ? "trash.fill":"trash")}.accessibilityLabel(L("Çöp kutusu","Trash"))
        }.block()
        HStack{
            GroupTitle(trash ? L("Çöp kutusu","Trash"):folder ?? L("Tüm projeler","All projects"),"\(matches.count)")
            FileButton(.pack){Image(systemName:"square.and.arrow.down").accessibilityLabel(L("Paket aç","Import project"))}.buttonStyle(.glass)
        }
        if matches.isEmpty {Image(systemName:trash ? "trash":"folder").font(.largeTitle).foregroundStyle(.tertiary).frame(maxWidth:.infinity,minHeight:136)}
        ForEach(matches){card in
            HStack{
                Button{s.openID(card.id)}label:{ProjectRow(card:card)}.buttonStyle(.plain).disabled(trash)
                Menu{
                    if trash {
                        Button(L("Geri yükle","Restore"),systemImage:"arrow.uturn.backward"){s.attempt{try s.depot.trash(card.id,deleted:false);s.refresh()}}
                        Button(L("Kalıcı olarak sil","Delete forever"),systemImage:"trash",role:.destructive){purge=card}
                    }else{
                        Button(L("Ad ve klasör","Name and folder"),systemImage:"pencil"){name=card.name;newFolder=card.folder;editID=card.id}
                        Button(L("Çoğalt","Duplicate"),systemImage:"plus.square.on.square"){s.duplicate(card.id)}
                        Button(L("Çöp kutusuna taşı","Move to trash"),systemImage:"trash",role:.destructive){s.attempt{try s.depot.trash(card.id,deleted:true);s.refresh()}}
                    }
                }label:{Image(systemName:"ellipsis").frame(width:38,height:38).contentShape(Circle())}
            }.block(11)
        }
        Text(trash ? L("Kalıcı silme geri alınamaz.","Permanent deletion cannot be undone."):"")
            .micro()
            .alert(L("Projeyi düzenle","Edit project"),isPresented:Binding(get:{editID != nil},set:{if !$0 {editID=nil}})){
                TextField(L("Ad","Name"),text:$name);TextField(L("Klasör","Folder"),text:$newFolder)
                Button(L("Kaydet","Save")){
                    guard let id=editID,!name.isEmpty else{return}
                    s.attempt{let old=try s.depot.read(id);var p=old;p.name=name;p.folder=newFolder;p.modified=Date();try s.depot.save(p,prior:old,note:L("Ad ve klasör","Name and folder"));s.refresh();folder=nil}
                }
                Button(L("İptal","Cancel"),role:.cancel){}
            }
            .confirmationDialog(L("Kalıcı olarak silinsin mi?","Delete permanently?"),isPresented:Binding(get:{purge != nil},set:{if !$0 {purge=nil}}),presenting:purge){card in
                Button(card.name,role:.destructive){s.attempt{try s.depot.emptyTrash(card.id);s.refresh()}}
            }
    }
}
struct TemplatesView:View {
    @EnvironmentObject var s:Studio
    var body:some View{
        LazyVGrid(columns:[GridItem(.adaptive(minimum:140),spacing:12)],spacing:12){
            ForEach(Template.allCases){item in
                Button{
                    s.template=item
                    if s.active {s.show(.assistant)}
                    else{s.autoStart=true;s.show(.create)}
                }label:{ArtTile(item:item,large:true).frame(height:185)}.buttonStyle(.plain)
            }
        }
    }
}
struct VersionsView:View {
    @EnvironmentObject var s:Studio
    @State private var title=""
    var body:some View{
        HStack{
            TextField(L("Kayıt noktası adı","Checkpoint name"),text:$title)
            Button{s.checkpoint(title);title=""}label:{Image(systemName:"plus")}.buttonStyle(.glass)
        }.block()
        ForEach(s.revisions){rev in
            Button{s.restore(rev.project)}label:{
                HStack{
                    Image(systemName:rev.manual ? "bookmark.fill":"clock.arrow.circlepath").foregroundStyle(Color.iris)
                    VStack(alignment:.leading,spacing:5){
                        Text(rev.note).font(.subheadline.weight(.medium)).lineLimit(2)
                        Text(rev.when.formatted(date:.abbreviated,time:.standard)+" · "+clock(rev.project.seconds)).micro()
                    }
                    Spacer()
                    Image(systemName:"arrow.uturn.backward").foregroundStyle(.secondary)
                }.contentShape(Rectangle()).block()
            }.buttonStyle(.plain)
        }
    }
}
struct ProjectPanel:View {
    @EnvironmentObject var s:Studio
    @State private var bytes:Int64=0
    @State private var temp:Int64=0
    @State private var title=""
    @State private var folder=""
    var body:some View{
        VStack(spacing:12){
            TextField(L("Ad","Name"),text:$title).font(.headline)
            HStack{
                TextField(L("Klasör","Folder"),text:$folder)
                Button(L("Kaydet","Save")){s.edit(L("Proje adı","Project name")){$0.name=title;$0.folder=folder}}.buttonStyle(.glass).disabled(title.isEmpty || (title==s.project.name && folder==s.project.folder))
            }
            Divider()
            MenuLine(L("Tuval ve FPS","Canvas and FPS"),"aspectratio",s.project.format.rawValue+" · \(s.project.fps) fps"){s.show(.canvas)}
            MenuLine(L("Sürümler ve kayıtlar","Versions and checkpoints"),"clock.arrow.circlepath"){s.show(.versions)}
            MenuLine(L("Kare analizi","Frame analysis"),"viewfinder"){s.show(.analysis)}
            MenuLine(L("Ayarlar","Settings"),"gearshape"){s.show(.settings)}
        }.block()
        VStack(alignment:.leading,spacing:12){
            GroupTitle(L("Depolama","Storage"),memory(bytes))
            MenuLine(L("Önbelleği temizle","Clear cache"),"trash",memory(temp)){s.trimCache(s.project.id)}
            Text(L("Paket, bu projenin yerel kaynaklarını ve geçerli kurguyu içerir. Paylaşmadan önce izinlerini kontrol et.","The package contains local source files and the current edit. Check permissions before sharing.")).micro()
            if let url=s.package{SaveFile(file:url)}
            else {Primary(L("Projeyi paketle","Package project"),"shippingbox"){s.pack()}}
        }.block()
        .task(id:s.epoch){
            let d=s.depot,id=s.project.id
            let sizes=await Task.detached{(d.bytes(d.dir(id)),d.bytes(d.temp(id)))}.value
            bytes=sizes.0;temp=sizes.1
        }
        .onAppear{title=s.project.name;folder=s.project.folder}
    }
}
struct SettingsView:View {
    @EnvironmentObject var s:Studio
    @AppStorage("theme") var theme="light"
    @AppStorage("language") var language=Locale.preferredLanguages.first?.hasPrefix("tr")==true ? "tr":"en"
    @AppStorage("previewEdge") var edge=360
    @AppStorage("proxies") var proxy=true
    @AppStorage("haptics") var feedbackEnabled=true
    @AppStorage("dimFlashes") var dim=false
    @AppStorage("scanImport") var thorough=false
    @AppStorage("appleAI") var model=true
    @AppStorage("activities") var activities=false
    @AppStorage("clearOnExit") var clear=false
    @State private var cache:Int64=0
    @State private var stored:Int64=0
    @State private var confirm=false
    @State private var wipeVoice=false
    var body:some View{
        VStack(alignment:.leading,spacing:14){
            GroupTitle(L("Görünüm","Appearance"))
            Picker(L("Tema","Theme"),selection:$theme){
                Text(L("Açık","Light")).tag("light");Text(L("Koyu","Dark")).tag("dark");Text(L("Sistem","System")).tag("system")
            }.pickerStyle(.segmented)
            Picker(L("Dil","Language"),selection:$language){Text("Türkçe").tag("tr");Text("English").tag("en")}.pickerStyle(.segmented)
            Toggle(L("Dokunsal geri bildirim","Haptics"),isOn:$feedbackEnabled)
            Toggle(L("Flaşları yumuşat","Dim flashes"),isOn:$dim)
            Text(L("Flaş sınırı hem önizlemeye hem çıktıya uygulanır.","Flash reduction affects both preview and export.")).micro()
        }.block()
        VStack(alignment:.leading,spacing:14){
            GroupTitle(L("Önizleme","Preview"))
            Picker(L("Kısa kenar","Short edge"),selection:$edge){
                ForEach([270,360,540,720],id:\.self){Text("\($0)p").tag($0)}
            }.pickerStyle(.segmented)
            Toggle(L("Hazır proxy dosyalarını kullan","Use available proxies"),isOn:$proxy)
            Toggle(L("İçe aktarırken her kareyi tara","Scan each frame during import"),isOn:$thorough)
            Text(L("AI kurgu için tam tarama her zaman yapılır. MP4 özgün dosyalardan üretilir.","AI editing always scans every frame. MP4 uses the original media.")).micro()
        }.block()
        VStack(alignment:.leading,spacing:13){
            GroupTitle(L("Yerel işlem ve gizlilik","Local processing and privacy"))
            Toggle(L("Apple Intelligence","Apple Intelligence"),isOn:$model).disabled(!AssistantEngine.available)
            Text(AssistantEngine.available ? L("Yalnızca yerel dil modeli. Tanınan komutlar doğrudan kurallara dönüşür.","On-device language model only. Recognized commands use local rules."):L("Dil modeli kullanılamıyor. Yerel komut kuralları kullanılabilir.","Language model unavailable. Local command rules remain available.")).micro()
            Toggle(L("Canlı Etkinlikler","Live Activities"),isOn:$activities)
            Text(L("Kilit ekranında yalnızca yüzde gösterilir. İmzalı bileşen ve sistem izni gerekir.","Only progress appears on the Lock Screen. Requires a signed widget and system permission.")).micro()
            Toggle(L("Kapatınca önbelleği sil","Clear cache on project close"),isOn:$clear)
            Text(L("Medya cihazda işlenir. Bulut API’si veya analiz izleyicisi yok. Bir dosyayı yalnızca kendin dışa aktarırsan paylaşılır.","Media is processed on device. No cloud API or analytics. Sharing is initiated by you.")).micro()
        }.block()
        VStack(alignment:.leading,spacing:14){
            GroupTitle(L("Yerel depolama","Local storage"),memory(stored))
            MenuLine(L("Önbelleği temizle","Clear cache"),"trash",memory(cache)){confirm=true}
            Divider()
            Text(L("Vokal ayırma modeli","Vocal separation model")).font(.headline)
            Text(L("48 kHz stereo, [1, 2, N] giriş ve vokal çıkışı olan uyumlu bir Core ML modeli gerekli. Model dahil değil.","Requires a compatible 48 kHz stereo Core ML model with [1, 2, N] input and vocal output. Model not included.")).micro()
            FileButton(.voice){Label(s.voiceInstalled ? L("Modeli değiştir","Replace model"):L("Model yükle","Install model"),systemImage:"cpu")}.buttonStyle(.glass)
            if s.voiceInstalled{Button(L("Modeli kaldır","Remove model"),role:.destructive){wipeVoice=true}}
        }.block()
        .task(id:s.epoch){
            let d=s.depot
            let pair=await Task.detached{(d.bytes(d.root),d.bytes(d.cache))}.value
            stored=pair.0;cache=pair.1
        }.confirmationDialog(L("Tüm geçici dosyalar silinsin mi?","Clear all cached files?"),isPresented:$confirm){
            Button(L("Temizle","Clear"),role:.destructive){
                let ids=Set(s.cards.map{$0.id}+(s.active ? [s.project.id]:[]))
                for id in ids {s.trimCache(id)}
            }
        }.confirmationDialog(L("Model kaldırılsın mı?","Remove the model?"),isPresented:$wipeVoice){
            Button(L("Kaldır","Remove"),role:.destructive){
                s.attempt{try FileManager.default.removeItem(at:VoiceModel.location(s.depot));s.voiceInstalled=false;s.player.dropAudio();s.epoch+=1}
            }
        }.onDisappear{if s.active {s.preview()}}
    }
}
