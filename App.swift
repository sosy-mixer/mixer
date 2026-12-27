import SwiftUI
import UIKit
import QuickLook
import AVFoundation

@main struct SosyEdit:App{
    @StateObject private var studio=Studio()
    @AppStorage("theme") private var theme="light"
    @AppStorage("language") private var language=Locale.preferredLanguages.first?.hasPrefix("tr")==true ? "tr":"en"
    @Environment(\.scenePhase) private var phase
    var body:some Scene{
        WindowGroup{
            Root(player:studio.player)
                .environmentObject(studio)
                .environment(\.locale,Locale(identifier:language))
                .preferredColorScheme(theme=="system" ? nil:theme=="dark" ? .dark:.light)
                .tint(.iris)
                .onChange(of:phase){_,v in
                    if v != .active {studio.player.pause();studio.persist()}
                    if v == .active {studio.refresh()}
                }
        }
    }
}
struct Root:View{
    @EnvironmentObject var s:Studio
    @Environment(\.accessibilityReduceMotion) private var reduced
    @ObservedObject var player:Transport
    var body:some View{
        ZStack{
            Surface()
            if s.active{Editor(player:player).transition(.opacity.combined(with:.move(edge:.trailing)))}
            else{Home().modifier(DocumentScope(root:true)).transition(.opacity)}
        }.animation(reduced ? nil:.snappy(duration:0.32),value:s.active)
        .task{
            if s.busy==nil {ModelVault.cleanIncomplete()}
            s.refresh()
            #if SOSY_SMOKE
            await Smoke.launch(s)
            #endif
        }
        .onReceive(NotificationCenter.default.publisher(for:ProcessInfo.thermalStateDidChangeNotification)){_ in
            switch ProcessInfo.processInfo.thermalState{
            case .critical,.serious:
                if ProcessInfo.processInfo.thermalState == .critical && s.evaluatingModel {s.cancel()}
                player.pause();s.warnings=L("Aygıt sıcak. Soğumasını bekle veya önizleme çözünürlüğünü değiştir.","Device is hot. Let it cool or adjust preview quality.")
            default:s.warnings=""
            }
        }
        .onReceive(NotificationCenter.default.publisher(for:UIApplication.didReceiveMemoryWarningNotification)){_ in
            if s.evaluatingModel {s.cancel()}
            player.pause();player.dropAudio();s.warnings=L("Bellek azaldı. Diğer uygulamaları kapat veya daha küçük önizleme seç.","Low memory. Close other apps or lower preview resolution.")
            s.relievePressure()
        }
        .onReceive(NotificationCenter.default.publisher(for:AVAudioSession.interruptionNotification)){_ in player.pause()}
        .onChange(of:player.issue){_,note in if let note {s.notify(note);player.issue=nil}}
        .modifier(RootNotices())
        .sheet(item:$s.tray){tray in SheetContents(tray:tray,player:player).environmentObject(s)}
    }
}
struct RootNotices:ViewModifier{
    @EnvironmentObject var s:Studio
    func body(content:Content)->some View{
        content
            .overlay{if s.tray==nil,let info=s.busy {BusyView(info:info,cancel:s.cancel)}}
            .alert("Sosy Edit AI",isPresented:Binding(get:{s.tray==nil && s.message != nil},set:{if !$0 && s.tray==nil{s.message=nil}})){
                Button(L("Tamam","OK")){s.message=nil}
            }message:{Text(s.message?.text ?? "")}
    }
}
extension Studio {
    func relievePressure(){
        undo.removeAll();redo.removeAll();canUndo=false;canRedo=false
        guard active,busy==nil else{return}
        let required=project.analysisSources
        scans=scans.filter{required.contains($0.key)}
        let n=frame;player.releaseAll();preview(n)
    }
}
extension Tray{
    var label:String {
        switch self{
        case .create:return L("Yeni proje","New project")
        case .projects:return L("Projeler","Projects")
        case .settings:return L("Ayarlar","Settings")
        case .templates:return L("Şablonlar","Templates")
        case .media:return L("Medya","Media")
        case .assistant:return L("AI Kurgu","AI Edit")
        case .export:return L("Dışa aktar","Export")
        case .versions:return L("Sürümler","Versions")
        case .project:return L("Proje","Project")
        case .canvas:return L("Tuval","Canvas")
        case .cut:return L("Kes ve kırp","Cut and trim")
        case .move:return L("Katman","Layer")
        case .motion:return L("Hareket","Motion")
        case .speed:return L("Zaman","Time")
        case .fx:return L("Efektler","Effects")
        case .color:return L("Renk","Color")
        case .mask:return L("Maske","Mask")
        case .join:return L("Geçiş","Transition")
        case .audio:return L("Ses","Audio")
        case .text:return L("Metin","Text")
        case .captions:return L("Altyazılar","Captions")
        case .beats:return L("Ritim","Rhythm")
        case .analysis:return L("Kare analizi","Frame analysis")
        case .profile:return L("Referans","Reference")
        case .enhance:return L("İyileştir","Enhance")
        case .tracking:return L("Nesne takibi","Object tracking")
        case .details:return L("Ayrıntılar","Details")
        }
    }
}
struct SheetContents:View{
    @EnvironmentObject var s:Studio
    @Environment(\.colorScheme) var scheme
    @AppStorage("language") var language=Locale.preferredLanguages.first?.hasPrefix("tr")==true ? "tr":"en"
    let tray:Tray
    @ObservedObject var player:Transport
    var monitor:Bool { [.cut,.motion,.speed,.fx,.color,.mask,.join,.text,.enhance,.canvas,.beats].contains(tray) }
    var body:some View{
        VStack(spacing:4){
            HStack(spacing:11){
                if tray == .assistant{Image(systemName:"sparkles").foregroundStyle(Color.iris)}
                Text(tray.label).font(.title3.bold()).lineLimit(1);Spacer()
                if s.active && monitor {
                    Button{s.travel(true)}label:{Image(systemName:"arrow.uturn.backward").frame(width:44,height:44).contentShape(Rectangle())}.disabled(!s.canUndo)
                    Button{s.travel(false)}label:{Image(systemName:"arrow.uturn.forward").frame(width:44,height:44).contentShape(Rectangle())}.disabled(!s.canRedo)
                }
                RoundAction("checkmark",L("Bitti","Done"),size:36){s.tray=nil}
            }.padding(.top,18).padding(.bottom,6).padding(.horizontal,19)
            if monitor && s.detent == .large {Monitor(player:player).frame(maxHeight:176)}
            ScrollView(showsIndicators:false){
                VStack(alignment:.leading,spacing:15){content}
                    .frame(maxWidth:630,alignment:.leading).frame(maxWidth:.infinity,alignment:.center)
                    .padding(.horizontal,16).padding(.top,10).padding(.bottom,28)
            }.scrollDismissesKeyboard(.interactively)
        }.id(language)
            .presentationDragIndicator(.visible).presentationCornerRadius(36)
            .presentationDetents([.medium,.large],selection:$s.detent)
            .presentationBackground(.ultraThinMaterial)
            .interactiveDismissDisabled(s.busy != nil).modifier(Notices()).modifier(DocumentScope())
    }
    @ViewBuilder var content:some View{
        switch tray{
        case .create:NewProjectView()
        case .projects:ArchiveView()
        case .settings:SettingsView()
        case .templates:TemplatesView()
        case .media:MediaPanel()
        case .assistant:DirectorPanel()
        case .export:OutputPanel()
        case .versions:VersionsView()
        case .project:ProjectPanel()
        case .canvas:CanvasPanel()
        case .captions:CaptionsPanel()
        case .beats:BeatPanel(player:player)
        case .analysis:AnalysisPanel()
        case .profile:ProfilePanel()
        default:if let c=s.focused {clipView(c).disabled(s.project.locked(c))}
        }
    }
    @ViewBuilder func clipView(_ c:Clip)->some View{
        switch tray{
        case .cut:CutPanel(c:c,player:player)
        case .move:MovePanel(c:c)
        case .speed:SpeedPanel(c:c,player:player)
        case .join:JoinPanel(c:c)
        case .mask:MaskPanel(c:c)
        case .tracking:TrackingPanel(clip:c)
        case .audio:SoundPanel(c:c)
        case .text:TextPanel(c:c)
        default:ParameterView(tool:tray,c:c)
        }
    }
}
struct OutputPanel:View {
    @EnvironmentObject var s:Studio
    @State private var spec=OutputSpec()
    @State private var preview:URL?
    var body:some View{
        let size=s.project.format.canvas(spec.edge)
        VStack(alignment:.leading,spacing:14){
            GroupTitle("MP4","\(size.0) × \(size.1) · ≈ "+memory(spec.bytes(s.project)))
            Picker(L("Çözünürlük","Resolution"),selection:$spec.edge){
                Text("720p").tag(720);Text("1080p").tag(1080);Text("4K").tag(2160)
            }.pickerStyle(.segmented)
            Picker("FPS",selection:Binding(get:{s.project.fps},set:s.fps)){
                ForEach([24,25,30,60],id:\.self){n in Text("\(n) fps").tag(n)}
            }.pickerStyle(.segmented)
            Picker(L("Kodlayıcı","Codec"),selection:$spec.hevc){Text("H.264").tag(false);Text("HEVC").tag(true)}.pickerStyle(.segmented)
            Measure(L("Video bit hızı","Bitrate"),Binding(get:{Double(spec.mbps)},set:{spec.mbps=Int($0)}),1...150,step:1,unit:" Mbps",digits:0)
            Picker("AAC · 48 kHz",selection:$spec.audioKbps){
                ForEach([128,192,256,320],id:\.self){n in Text("\(n) kbps").tag(n)}
            }
            if spec.edge==2160{Text(L("4K için seçili biçimi destekleyen cihaz ve yeterli alan gerekli.","4K requires encoder support for the selected format and sufficient storage.")).micro()}
            if AudioBus.audible(s.project).isEmpty {Text(L("Sesli klip yok. AAC kanalı sessiz olacak.","No audible clips. The AAC track will be silent.")).font(.footnote).foregroundStyle(.orange)}
            Text(L("İşlem sırasında uygulamayı açık tut. Dosya oluşturulunca kodek, süre ve kare sayısı doğrulanır.","Keep the app open during export. The result is checked for codec, duration and frame count.")).micro()
        }.block().onChange(of:spec){_,_ in s.proof=nil}
        Primary(L("MP4 oluştur","Render MP4"),"square.and.arrow.up"){s.broadcast(spec)}
            .disabled(!s.project.clips.contains{s.project.row($0.lane)?.role == .picture && s.project.row($0.lane)?.hidden==false})
        if let r=s.proof {
            VStack(alignment:.leading,spacing:13){
                GroupTitle(L("Dosya doğrulandı","File verified"),clock(r.seconds))
                Text("\(r.width) × \(r.height) · \(r.frames) f · \(r.codec) · AAC").micro()
                Button(L("Videoyu aç","Open video")){preview=r.url}.buttonStyle(.glass)
                SaveFile(file:r.url)
                Primary(L("Fotoğraflar’a kaydet","Save to Photos"),"photo.on.rectangle"){s.photos(r.url)}
            }.block().quickLookPreview($preview)
        }
    }
}
