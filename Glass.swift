import SwiftUI
import UIKit
import AVFoundation
import PhotosUI
import QuickLook
import UniformTypeIdentifiers

extension Color {
    static let iris=Color(red:0.32,green:0.29,blue:0.91)
    static let midnight=Color(red:0.105,green:0.112,blue:0.17)
    static let mist=Color(red:0.973,green:0.973,blue:0.983)
}
struct Surface:View {
    @Environment(\.colorScheme) var scheme
    var body:some View {
        ZStack{
            (scheme == .dark ? Color(red:0.061,green:0.063,blue:0.087):Color.mist)
            RadialGradient(colors:[Color.iris.opacity(scheme == .dark ? 0.17:0.084),.clear],center:.topTrailing,startRadius:0,endRadius:340)
            RadialGradient(colors:[Color.cyan.opacity(0.055),.clear],center:.bottomLeading,startRadius:0,endRadius:270)
        }.ignoresSafeArea()
    }
}
struct Pane:ViewModifier {
    let corner:CGFloat
    @Environment(\.colorScheme) var scheme
    @Environment(\.accessibilityReduceTransparency) var opaque
    func body(content:Content)->some View{
        let shape=RoundedRectangle(cornerRadius:corner,style:.continuous)
        content.background((scheme == .dark ? Color(white:0.14):Color.white).opacity(opaque ? 1:0.42),in:shape)
            .glassEffect(.regular,in:shape)
            .shadow(color:.black.opacity(scheme == .dark ? 0.12:0.042),radius:16,y:6)
    }
}
extension View {
    func pane(_ corner:CGFloat=24)->some View {modifier(Pane(corner:corner))}
    func block(_ padding:CGFloat=16)->some View {self.padding(padding).frame(maxWidth:.infinity,alignment:.leading).pane(22)}
    func micro()->some View {font(.caption.weight(.medium)).foregroundStyle(.secondary)}
}
struct RoundAction:View {
    let icon:String
    let title:String
    let size:CGFloat
    let action:()->Void
    init(_ icon:String,_ title:String,size:CGFloat=40,action:@escaping ()->Void){self.icon=icon;self.title=title;self.size=size;self.action=action}
    var body:some View{
        Button(action:action){
            Image(systemName:icon).font(.system(size:size*0.406,weight:.semibold))
                .frame(width:size,height:size).glassEffect(.regular.interactive(),in:.circle)
                .frame(minWidth:44,minHeight:44).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(title)
    }
}
struct Primary:View {
    let title:String
    let icon:String
    let action:()->Void
    init(_ title:String,_ icon:String,action:@escaping ()->Void){self.title=title;self.icon=icon;self.action=action}
    var body:some View{
        Button(action:action){Label(title,systemImage:icon).font(.body.weight(.semibold)).frame(maxWidth:.infinity).padding(.vertical,8)}
            .buttonStyle(.glassProminent).tint(.iris)
    }
}
struct ToolButton:View {
    let icon:String
    let title:String
    var active=false
    let action:()->Void
    init(_ icon:String,_ title:String,active:Bool=false,action:@escaping ()->Void){self.icon=icon;self.title=title;self.active=active;self.action=action}
    var body:some View{
        Button(action:action){
            VStack(spacing:6){
                Image(systemName:icon).font(.system(size:19,weight:.medium)).frame(height:24)
                Text(title).font(.system(size:11,weight:.medium)).lineLimit(1).minimumScaleFactor(0.75)
            }.foregroundStyle(active ? Color.iris:Color.primary)
                .frame(minWidth:59,minHeight:54).padding(.horizontal,3).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(title)
    }
}
struct MenuLine:View {
    let title:String
    let icon:String
    var subtitle:String
    let action:()->Void
    init(_ title:String,_ icon:String,_ subtitle:String="",action:@escaping ()->Void){self.title=title;self.icon=icon;self.subtitle=subtitle;self.action=action}
    var body:some View {
        Button(action:action){
            HStack(spacing:12){
                Image(systemName:icon).font(.body.weight(.medium)).frame(width:24).foregroundStyle(Color.iris)
                VStack(alignment:.leading,spacing:2){Text(title).font(.subheadline.weight(.medium));if !subtitle.isEmpty {Text(subtitle).micro()}}
                Spacer();Image(systemName:"chevron.right").font(.caption.bold()).foregroundStyle(.tertiary)
            }.frame(minHeight:36).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}
struct GroupTitle:View {
    let name:String
    var detail:String
    init(_ name:String,_ detail:String=""){self.name=name;self.detail=detail}
    var body:some View{HStack(alignment:.firstTextBaseline){Text(name).font(.headline);Spacer();if !detail.isEmpty{Text(detail).micro().monospacedDigit()}}}
}
struct Measure:View {
    let name:String
    @Binding var value:Double
    var range:ClosedRange<Double> = 0...1
    var step:Double=0.01
    var unit=""
    var digits=2
    init(_ title:String,_ value:Binding<Double>,_ range:ClosedRange<Double> = 0...1,step:Double=0.01,unit:String="",digits:Int=2){
        name=title;_value=value;self.range=range;self.step=step;self.unit=unit;self.digits=digits
    }
    var body:some View{
        VStack(spacing:0){
            HStack{Text(name).font(.subheadline.weight(.medium));Spacer();Text(number(value,digits)+unit).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)}
            Slider(value:$value,in:range,step:step).accessibilityLabel(name)
        }
    }
}
struct SelectBar<T:Hashable>:View {
    let choices:[T]
    @Binding var selected:T
    let label:(T)->String
    init(_ choices:[T],_ value:Binding<T>,_ label:@escaping (T)->String){self.choices=choices;_selected=value;self.label=label}
    var body:some View {
        ScrollView(.horizontal,showsIndicators:false){
            HStack(spacing:6){
                ForEach(choices,id:\.self){item in
                    Button{
                        withAnimation(.snappy(duration:0.24)){selected=item}
                    }label:{
                        Text(label(item)).font(.subheadline.weight(.medium)).padding(.horizontal,14).padding(.vertical,10)
                            .foregroundStyle(selected==item ? Color.white:Color.primary)
                            .background(selected==item ? Color.iris:Color.secondary.opacity(0.095),in:Capsule())
                    }.buttonStyle(.plain)
                }
            }
        }
    }
}
struct Thumb:View {
    let url:URL
    var at:Double=0
    var limit=320
    @State private var image:CGImage?
    var body:some View{
        GeometryReader {box in
            ZStack{
                Color.secondary.opacity(0.11)
                if let image {Image(decorative:image,scale:1).resizable().scaledToFill().frame(width:box.size.width,height:box.size.height).clipped()}
                else {Image(systemName:"film").foregroundStyle(.tertiary)}
            }
        }.task(id:url.lastPathComponent+"_"+String(at)){
            image=nil
            let result=try? await MediaIO.inspectFrame(url,seconds:at,limit:limit)
            if !Task.isCancelled {image=result}
        }
    }
}
struct BusyView:View {
    let info:ProgressInfo
    let cancel:()->Void
    var body:some View{
        ZStack{
            Color.black.opacity(0.13).ignoresSafeArea().contentShape(Rectangle()).onTapGesture{}
            VStack(spacing:16){
                HStack{Text(info.label).font(.headline);Spacer()
                    if let x=info.fraction{Text(x,format:.percent.precision(.fractionLength(0))).font(.subheadline.monospacedDigit().bold()).foregroundStyle(Color.iris)}
                    else{ProgressView()}
                }
                if let x=info.fraction{ProgressView(value:x).tint(.iris)}
                if !info.detail.isEmpty{Text(info.detail).micro().multilineTextAlignment(.center)}
                if info.canCancel {Button(L("İptal","Cancel"),action:cancel).buttonStyle(.glass)}
            }.padding(22).frame(maxWidth:350).pane(28).padding(26)
        }.transition(.opacity).accessibilityAddTraits(.isModal)
    }
}
struct Notices:ViewModifier {
    @EnvironmentObject var studio:Studio
    func body(content:Content)->some View {
        content
            .disabled(studio.busy != nil)
            .overlay{if let busy=studio.busy {BusyView(info:busy,cancel:studio.cancel)}}
            .alert("Sosy Edit AI",isPresented:Binding(get:{studio.message != nil},set:{if !$0 {studio.message=nil}})){
                Button(L("Tamam","OK")){studio.message=nil}
            }message:{Text(studio.message?.text ?? "")}
    }
}
struct FileButton<LabelView:View>:View {
    @EnvironmentObject var s:Studio
    let intent:Intent
    @ViewBuilder var label:()->LabelView
    init(_ intent:Intent,@ViewBuilder label:@escaping ()->LabelView){self.intent=intent;self.label=label}
    var body:some View{Button{s.browse(intent)}label:{label()}}
}
struct MediaButtons:View {
    @EnvironmentObject var s:Studio
    @State private var picks=[PhotosPickerItem]()
    @State private var photos=false
    @State private var images=false
    var body:some View{
        VStack(alignment:.leading,spacing:10){
            HStack(spacing:9){
                Menu {
                    Button(L("Fotoğraflar’dan video","Video from Photos"),systemImage:"photo.on.rectangle"){
                        images=false;photos=true
                    }
                    Button(L("Dosyalar’dan video","Video from Files"),systemImage:"folder"){s.browse(.video)}
                }label:{mediaLabel(L("Video ekle","Add video"),"video.badge.plus")}
                Button{s.browse(.audio)}label:{mediaLabel(L("Ses ekle","Add audio"),"waveform.badge.plus")}
            }.buttonStyle(.glass).tint(.iris)
            HStack(spacing:16){
                Menu {
                    Button(L("Fotoğraflar’dan seç","Choose from Photos"),systemImage:"photo"){
                        images=true;photos=true
                    }
                    Button(L("Dosyalar’dan seç","Choose from Files"),systemImage:"folder"){s.browse(.photo)}
                }label:{Label(L("Fotoğraf","Photo"),systemImage:"photo")}
                Spacer()
                FileButton(.media){Label(L("Dosyalar","Files"),systemImage:"folder")}
            }.buttonStyle(.plain).font(.subheadline.weight(.medium)).foregroundStyle(Color.iris)
            if s.tray == .assistant {
                Text(L("Video modelin kaynaklarına, müzik ayrı ses izine eklenir. Ses ekle ile bir videonun yalnızca sesini de seçebilirsin.","Video goes into the model’s source list. Music uses a separate audio track. Add audio also accepts the audio from a video.")).micro()
            }else{
                Text(L("Video ve ses ayrı izlere eklenir. MP3, M4A, WAV, AAC, FLAC veya bir videonun sesini seç.","Video and audio use separate tracks. Choose MP3, M4A, WAV, AAC, FLAC or the audio from a movie.")).micro()
            }
        }
        .photosPicker(isPresented:$photos,selection:$picks,maxSelectionCount:60,selectionBehavior:.ordered,matching:images ? .images:.videos,preferredItemEncoding:.current)
        .onChange(of:picks){_,items in if !items.isEmpty {picks=[];s.loadPhotos(items)}}
    }
    private func mediaLabel(_ text:String,_ icon:String)->some View {
        Label(text,systemImage:icon).font(.subheadline.weight(.semibold)).lineLimit(1)
            .minimumScaleFactor(0.78).frame(maxWidth:.infinity,minHeight:40).contentShape(Rectangle())
    }
}
struct ExportFile:UIViewControllerRepresentable {
    let file:URL
    func makeUIViewController(context:Context)->UIDocumentPickerViewController{UIDocumentPickerViewController(forExporting:[file],asCopy:true)}
    func updateUIViewController(_ uiViewController:UIDocumentPickerViewController,context:Context){}
}
struct SaveFile:View {
    let file:URL
    @State private var save=false
    var body:some View {
        HStack{
            Button{save=true}label:{Label(L("Dosyalar’a Kaydet","Save to Files"),systemImage:"folder")}
            ShareLink(item:file){Image(systemName:"square.and.arrow.up").accessibilityLabel(L("Paylaş","Share"))}
        }.buttonStyle(.glass).sheet(isPresented:$save){ExportFile(file:file).ignoresSafeArea()}
    }
}
