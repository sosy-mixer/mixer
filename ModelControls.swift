import SwiftUI

struct ModelControls:View {
    @EnvironmentObject var s:Studio
    @AppStorage("localModel") private var value=ModelSource.pro.rawValue
    @AppStorage("qwenMetal") private var metal=false
    @State private var confirmDownload=false
    @State private var confirmDelete=false
    @State private var expanded=false
    var model:ModelSource {ModelSource(rawValue:value) ?? .pro}
    var ready:Bool {ModelVault.installed(model)}
    var body:some View {
        VStack(alignment:.leading,spacing:13) {
            GroupTitle(L("Cihazdaki model","On-device model"),memory(ready ? ModelVault.size(model):model.bytes))
            HStack(spacing:12) {
                Image(systemName:"cpu").font(.title2.weight(.medium)).foregroundStyle(Color.iris)
                    .frame(width:42,height:42).glassEffect(.regular.tint(Color.iris.opacity(0.07)),in:Circle())
                VStack(alignment:.leading,spacing:3){
                    Text(model.title).font(.subheadline.bold())
                    Label(ready ? L("Çevrimdışı hazır","Ready offline"):L("Henüz yüklü değil","Not installed"),
                          systemImage:ready ? "checkmark.shield.fill":"arrow.down.circle")
                    .font(.caption).foregroundStyle(ready ? Color.iris:Color.secondary)
                }
                Spacer()
                Menu {
                    Picker(L("Model","Model"),selection:$value){
                        ForEach(ModelSource.allCases){m in
                            Text(m.title+" · "+memory(m.bytes)+(ModelVault.installed(m) ? " ✓":"")).tag(m.rawValue)
                        }
                    }
                }label:{Image(systemName:"chevron.up.chevron.down").frame(width:28,height:29)}
                .buttonStyle(.glass).accessibilityLabel(L("Modeli seç","Choose model"))
            }
            if !ready {
                HStack(spacing:10){
                    Button{confirmDownload=true}label:{
                        Label(L("İndir","Download"),systemImage:"arrow.down.to.line").frame(maxWidth:.infinity).padding(.vertical,4)
                    }.buttonStyle(.glassProminent).tint(.iris)
                    FileButton(.model(model)){
                        Label("GGUF",systemImage:"folder").frame(maxWidth:.infinity).padding(.vertical,4)
                    }.buttonStyle(.glass)
                }.font(.subheadline.weight(.semibold))
                Text(L("Modeli bir kez indir veya aynı GGUF dosyasını seç. Video, ses ve komutlar cihazında kalır.","Download once or select the matching GGUF file. Video, audio and prompts stay on your device.")).micro()
            }
            DisclosureGroup(isExpanded:$expanded){
                VStack(alignment:.leading,spacing:11){
                    Picker(L("Hesaplama","Compute"),selection:$metal){
                        Text("CPU").tag(false);Text("Metal").tag(true)
                    }.pickerStyle(.segmented)
                    Text(L("Metal daha fazla boş bellek isteyebilir. Model otomatik olarak değiştirilmez. İndirme boyunca uygulamayı açık tut.","Metal can need more free memory. Models never switch automatically. Keep this app open while downloading.")).micro()
                    Text(model.file).font(.caption.monospaced()).textSelection(.enabled)
                    Text("SHA-256 · "+model.digest).font(.caption2.monospaced()).foregroundStyle(.secondary).textSelection(.enabled)
                    if let url=URL(string:model.repository) {
                        Link(L("Model ve lisans","Model and license"),destination:url).font(.footnote)
                    }
                    if ready {Button(L("Modeli cihazdan sil","Delete model from device"),role:.destructive){confirmDelete=true}.font(.subheadline)}
                }.padding(.top,9)
            }label:{Text(L("Model ayrıntıları","Model details")+" · "+(metal ? "Metal":"CPU")).font(.subheadline)}
        }.block()
        .onChange(of:value){_,_ in s.invalidateModelChoice()}
        .confirmationDialog(model.title,isPresented:$confirmDownload,titleVisibility:.visible){
            Button(L("İndir","Download")+" · "+memory(model.bytes)){s.installModel(model)}
            Button(L("Vazgeç","Cancel"),role:.cancel){}
        }message:{
            Text(L("Yalnızca model Hugging Face üzerinden indirilir ve SHA-256 ile doğrulanır. Wi-Fi önerilir.","Only model weights download from Hugging Face. SHA-256 is verified. Wi-Fi recommended."))
        }
        .confirmationDialog(L("Bu modeli sil?","Delete this model?"),isPresented:$confirmDelete,titleVisibility:.visible){
            Button(L("Sil","Delete")+" · "+model.title,role:.destructive){
                s.attempt{try ModelVault.remove(model);s.modelRevision+=1;s.invalidateModelChoice()}
            }
            Button(L("Vazgeç","Cancel"),role:.cancel){}
        }message:{Text(L("Projelerin ve uygulanmış kurguların korunur.","Saved projects and applied edits are kept."))}
    }
}
