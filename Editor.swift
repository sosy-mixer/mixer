import SwiftUI
import UIKit
import AVFoundation

struct Monitor:View {
    @EnvironmentObject var s:Studio
    @ObservedObject var player:Transport
    var expanded=false
    var body:some View{
        ZStack{
            if s.project.duration>0 {
                Color.black
                if let image=player.image {
                    Image(decorative:image,scale:1).resizable().aspectRatio(contentMode:.fit)
                } else{ProgressView().tint(.white)}
                if player.comparing {
                    Text(L("Orijinal","Original")).font(.caption.bold()).foregroundStyle(.white)
                        .padding(.horizontal,11).padding(.vertical,6).background(.black.opacity(0.5),in:Capsule())
                }
            }else{
                Color.iris.opacity(0.036)
                Button{s.show(.media)}label:{
                    VStack(spacing:12){
                        Image(systemName:"photo.badge.plus").font(.title)
                        Text(L("Medya ekle","Add media")).font(.subheadline.weight(.medium))
                    }
                }
            }
        }.aspectRatio(s.project.format.ratio,contentMode:.fit).clipShape(RoundedRectangle(cornerRadius:expanded ? 0:13))
            .accessibilityLabel(L("Önizleme","Preview")).accessibilityValue(code(player.frame,s.project.fps))
    }
}
struct PlaybackControls:View {
    @EnvironmentObject var s:Studio
    @ObservedObject var player:Transport
    let expanded:Bool
    let toggle:()->Void
    var body:some View{
        HStack(spacing:3){
            VStack(alignment:.leading,spacing:1){
                Text(code(player.frame,s.project.fps)).font(.system(size:12,weight:.semibold,design:.monospaced))
                Text(clock(s.project.seconds)).font(.system(size:10,weight:.medium,design:.monospaced)).foregroundStyle(.secondary)
            }.frame(width:76,alignment:.leading).lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength:0)
            Button{player.pause();player.seek(player.frame-1)}label:{Image(systemName:"backward.end.fill").frame(width:44,height:44).contentShape(Rectangle())}
                .accessibilityLabel(L("Önceki kare","Previous frame"))
            Button{player.toggle();feedback()}label:{
                ZStack{
                    Circle().fill(Color.primary.opacity(0.07))
                    if let x=player.preparation{
                        Circle().trim(from:0,to:x).stroke(Color.iris,lineWidth:2.5).rotationEffect(.degrees(-90))
                        Image(systemName:"stop.fill").font(.caption)
                    }else{Image(systemName:player.playing ? "pause.fill":"play.fill").font(.headline).contentTransition(.symbolEffect(.replace))}
                }.frame(width:44,height:44)
            }.accessibilityLabel(player.playing ? L("Duraklat","Pause"):L("Oynat","Play"))
            Button{player.pause();player.seek(player.frame+1)}label:{Image(systemName:"forward.end.fill").frame(width:44,height:44).contentShape(Rectangle())}.accessibilityLabel(L("Sonraki kare","Next frame"))
            Spacer(minLength:0)
            HStack(spacing:4){
                Image(systemName:"rectangle.split.2x1").frame(width:44,height:44).contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance:0).onChanged{_ in player.compare(true)}.onEnded{_ in player.compare(false)})
                    .accessibilityLabel(L("Basılı tutarak karşılaştır","Hold to compare")).accessibilityAddTraits(.isButton)
                    .accessibilityAction{player.compare(!player.comparing)}
                Button(action:toggle){Image(systemName:expanded ? "arrow.down.right.and.arrow.up.left":"arrow.up.left.and.arrow.down.right").frame(width:44,height:44).contentShape(Rectangle())}.accessibilityLabel(L("Tam ekran","Full screen"))
            }.frame(width:92)
        }.buttonStyle(.plain).disabled(s.project.duration==0)
    }
}
struct ToolShelf:View {
    @EnvironmentObject var s:Studio
    func tool(_ tool:Tray,_ symbol:String,_ title:String)->some View{
        ToolButton(symbol,title){s.show(tool)}
    }
    @ViewBuilder var general:some View{
        tool(.media,"photo.on.rectangle.angled",L("Medya","Media"))
        ToolButton("textformat",L("Metin","Text")){s.addLayer(.text)}
        tool(.captions,"captions.bubble",L("Altyazı","Captions"))
        ToolButton("square.stack.3d.up",L("Efekt katı","FX layer")){s.addLayer(.effect)}
        tool(.beats,"waveform.path.ecg",L("Ritim","Rhythm"))
        tool(.canvas,"aspectratio",L("Tuval","Canvas"))
        tool(.templates,"square.grid.2x2",L("Şablon","Styles"))
        tool(.analysis,"viewfinder",L("Analiz","Analysis"))
        tool(.versions,"clock.arrow.circlepath",L("Geçmiş","Versions"))
    }
    @ViewBuilder func specific(_ c:Clip)->some View{
        ToolButton("xmark",L("Seçimi sil","Deselect")){s.choose(nil);s.multiple=false}
        if s.previewLocked{
            ToolButton("lock.open",L("Kilidi aç","Unlock")){
                s.edit(L("Kilidi aç","Unlock"),locks:true){p in
                    if let i=p.lanes.firstIndex(where:{$0.id==c.lane}) {p.lanes[i].locked=false}
                    if let i=p.clips.firstIndex(where:{$0.id==c.id}) {p.clips[i].locked=false}
                }
            }
        }else{
            if s.role == .text {tool(.text,"textformat",L("Metin","Text"))}
            ToolButton("scissors",L("Böl","Split")){s.action(.split(c.id,s.frame),L("Böl","Split"))}
            tool(.cut,"timeline.selection",L("Kurgu","Trim"))
            tool(.move,"square.on.square",L("Katman","Layer"))
            if s.role == .picture || s.role == .text {tool(.motion,"diamond",L("Hareket","Motion"))}
            if s.role == .picture || s.role == .audio {tool(.speed,"speedometer",L("Hız","Speed"))}
            if s.role == .picture {tool(.join,"rectangle.split.2x1",L("Geçiş","Join"))}
            if s.role == .picture || s.role == .effect {
                tool(.fx,"wand.and.stars",L("Efekt","FX"))
                tool(.color,"slider.horizontal.3",L("Renk","Color"))
                if s.role == .picture{
                    tool(.mask,"circle.lefthalf.filled",L("Maske","Mask"))
                    tool(.enhance,"wand.and.rays",L("Geliştir","Enhance"))
                }
            }
            if s.project.source(c.asset)?.sound==true {tool(.audio,"waveform",L("Ses","Audio"))}
            if s.role == .picture || s.role == .text {tool(.tracking,"scope",L("Takip","Tracking"))}
            ToolButton("plus.square.on.square",L("Kopyala","Duplicate")){s.action(.copy(c.id),L("Çoğalt","Duplicate"))}
            ToolButton("lock",L("Kilitle","Lock")){
                s.edit(L("Kilitle","Lock")){p in for id in s.selection {try p.change(id){$0.locked=true}}}
            }
            ToolButton("trash",L("Sil","Delete")){s.action(.del(s.selection,false),L("Sil","Delete"))}
        }
    }
    var body:some View {
        HStack(spacing:9){
            Button{s.show(.assistant)}label:{
                VStack(spacing:2){Image(systemName:"sparkles").font(.title3);Text("AI").font(.caption2.bold())}
                    .foregroundStyle(.white).frame(width:50,height:54).background(LinearGradient(colors:[Color.iris,.indigo],startPoint:.topLeading,endPoint:.bottomTrailing),in:RoundedRectangle(cornerRadius:21))
            }.buttonStyle(.plain).accessibilityLabel(L("AI Kurgu","AI Edit"))
            ScrollView(.horizontal,showsIndicators:false){
                HStack(spacing:2){
                    if let c=s.focused {specific(c);Divider().frame(height:29)}
                    general
                }.padding(.horizontal,5)
            }.id(s.focus).pane(22)
        }
    }
}
struct Editor:View {
    @EnvironmentObject var s:Studio
    @ObservedObject var player:Transport
    @State private var full=false
    var body:some View{
        GeometryReader{g in
            VStack(spacing:7){
                titleBar
                if !s.warnings.isEmpty{
                    HStack{Text(s.warnings).micro();Button(L("Ayarlar","Settings")){s.show(.settings)}.font(.caption);Button{s.warnings=""}label:{Image(systemName:"xmark").font(.caption)}}.padding(.horizontal,10)
                }
                if g.size.width>g.size.height*1.12 {
                    HStack(spacing:12){monitor.frame(maxWidth:g.size.width*0.42);timeline}
                }else{
                    monitor.frame(maxHeight:max(148,(g.size.height-100)*0.59))
                    timeline
                }
                ToolShelf()
            }.padding(.horizontal,12).padding(.bottom,6)
        }.fullScreenCover(isPresented:$full){
            VStack{Monitor(player:player,expanded:true).frame(maxWidth:.infinity,maxHeight:.infinity);PlaybackControls(player:player,expanded:true){full=false}.padding()}
                .frame(maxWidth:.infinity,maxHeight:.infinity).background { Color.black.ignoresSafeArea() }.preferredColorScheme(.dark)
        }
    }
    var titleBar:some View{
        HStack(spacing:4){
            RoundAction("chevron.left",L("Ana ekran","Home"),size:37){s.close()}
            Button{s.show(.project)}label:{
                HStack(spacing:5){Text(s.project.name).font(.subheadline.weight(.semibold)).lineLimit(1);Image(systemName:"chevron.down").font(.caption2)}
                    .frame(maxHeight:40).contentShape(Rectangle())
            }.buttonStyle(.plain)
            Spacer(minLength:0)
            Button{s.travel(true)}label:{Image(systemName:"arrow.uturn.backward").frame(width:44,height:44).contentShape(Rectangle())}.disabled(!s.canUndo).accessibilityLabel(L("Geri al","Undo"))
            Button{s.travel(false)}label:{Image(systemName:"arrow.uturn.forward").frame(width:44,height:44).contentShape(Rectangle())}.disabled(!s.canRedo).accessibilityLabel(L("Yinele","Redo"))
            Button{s.show(.export)}label:{Image(systemName:"square.and.arrow.up").font(.system(size:15,weight:.semibold)).frame(width:26,height:24)}.buttonStyle(.glassProminent).tint(.iris).disabled(s.project.duration==0).accessibilityLabel(L("Dışa aktar","Export"))
        }.buttonStyle(.plain)
    }
    var monitor:some View{
        VStack(spacing:8){
            Monitor(player:player).frame(maxWidth:.infinity,maxHeight:.infinity)
            PlaybackControls(player:player,expanded:false){full=true}.padding(.horizontal,5)
        }
    }
    var timeline:some View{
        VStack(spacing:5){
            HStack(spacing:12){
                Button{s.show(.media)}label:{Image(systemName:"plus").font(.subheadline.bold()).frame(width:29,height:29).background(Color.iris.opacity(0.09),in:Circle())}
                    .accessibilityLabel(L("Ekle","Add"))
                Button{s.multiple.toggle();if !s.multiple {s.choose(s.focus)}}label:{Image(systemName:s.multiple ? "checkmark.circle.fill":"checklist").frame(width:26,height:30)}
                    .foregroundStyle(s.multiple ? Color.iris:Color.secondary).accessibilityLabel(L("Çoklu seçim","Multiple selection"))
                if s.multiple {Text("\(s.selection.count)").font(.caption.bold())}
                else {Text(s.project.format.rawValue+" · \(s.project.fps) fps").micro()}
                Spacer()
                Button{s.zoom=max(8,s.zoom/1.6)}label:{Image(systemName:"minus.magnifyingglass").frame(height:30)}.accessibilityLabel(L("Uzaklaş","Zoom out"))
                Button{s.zoom=48}label:{Text(number(s.zoom/48,1)+"×").font(.system(size:11,weight:.medium,design:.monospaced))}.accessibilityLabel(L("Yakınlaştırmayı sıfırla","Reset zoom"))
                Button{s.zoom=min(720,s.zoom*1.6)}label:{Image(systemName:"plus.magnifyingglass").frame(height:30)}.accessibilityLabel(L("Yakınlaş","Zoom in"))
            }.buttonStyle(.plain).padding(.horizontal,4)
            Tracks(player:player).frame(minHeight:74)
        }.padding(8).pane(21)
    }
}
