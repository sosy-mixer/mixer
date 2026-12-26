import SwiftUI
import UIKit
import CoreTransferable
import AVFoundation
import PhotosUI
import Translation
import UniformTypeIdentifiers

let rose=Color(red:1,green:0.26,blue:0.44)
let ice=Color(red:0.57,green:0.91,blue:1)
let tones:[Color]=[.red,rose,.purple,.orange,.gray,ice,.indigo,.mint]
let toolNames=["Kurgu","Stil","Efekt","Klip","Ses","Altyazı","Kadraj","Renk","Asistan"]
let glyphs=["wand.and.stars","swatchpalette","sparkles","scissors","waveform","captions.bubble","viewfinder","slider.horizontal.3","bubble.left.and.text.bubble.right"]
func stamp(_ t:Double)->String{String(format:"%02d:%02d",Int(max(0,t))/60,Int(max(0,t))%60)}
@main struct AnimeFlow:App{
 var body:some Scene{WindowGroup{Desk().preferredColorScheme(.dark)}}
}
final class Screen:UIView{
 override class var layerClass:AnyClass{AVPlayerLayer.self}
}
struct PlayerSurface:UIViewRepresentable{
 let player:AVPlayer
 func makeUIView(context:Context)->Screen{
  let view=Screen()
  let l=view.layer as! AVPlayerLayer;l.player=player;l.videoGravity = .resizeAspect
  return view
 }
 func updateUIView(_ view:Screen,context:Context){}
}
struct Prism:View{
 @Environment(\.accessibilityReduceMotion) var still
 var body:some View{
  TimelineView(.animation(minimumInterval:1.0/30,paused:still)){ctx in
   Canvas{(gc:inout GraphicsContext,size:CGSize) in
    let phase:Double=ctx.date.timeIntervalSinceReferenceDate*0.55
    for j in 0..<62{
     let u=CGFloat(j)/62
     let y:CGFloat=size.height*(0.26+u*0.39)
     let swing=CGFloat(sin(phase+Double(u)*4))*size.height*0.19
     var path=Path()
     path.move(to:CGPoint(x:-5,y:y+swing))
     path.addCurve(to:CGPoint(x:size.width+5,y:size.height-y),control1:CGPoint(x:size.width*0.49,y:-swing),control2:CGPoint(x:size.width*0.53,y:size.height+swing))
     let gradient=Gradient(colors:[.indigo,.purple,rose,.orange])
     gc.stroke(path,with:.linearGradient(gradient,startPoint:.zero,endPoint:CGPoint(x:size.width,y:0)),lineWidth:j%14==0 ? 2.2:0.58)
    }
   }
  }.allowsHitTesting(false)
 }
}
@MainActor struct Desk:View{
 @StateObject var s=Studio()
 @State var picks=[PhotosPickerItem]()
 @State var pickerOpen=false
 @State var importer=false
 @State var kind=ImportKind.clips
 @State var exporting=false
 @State var library=false
 @State var report=false
 @State var trends=false
 @State var clean=false
 @State var prompt=""
 @State var title=""
 @State var intensity=0.65
 @State var drag:Double?
 @State var libraryURLs=[URL]()
 @Namespace var glass
 @Environment(\.accessibilityReduceMotion) var reduced
 @Environment(\.accessibilityDimFlashingLights) var dimFlashes
 @State private var pickAfterTrends=false
 @State private var sheet:EditorSheet?
 @Environment(\.scenePhase) private var phase
 @Environment(\.verticalSizeClass) private var vertical
 func show(_ target:EditorSheet){s.pause();sheet=target}
 @ViewBuilder func drawer(_ target:EditorSheet)->some View {
  switch target{
  case .rules:RuleSheet(studio:s)
  case .projects:DraftList(studio:s)
  case .sources:ReviewSheet(studio:s)
  case .trim:TrimSheet(studio:s)
  case .captions:CaptionEditor(studio:s)
  case .music:MusicSheet(studio:s)
  }
 }
 var body:some View{
  content
   .sheet(item:$sheet){value in drawer(value).presentationDragIndicator(.visible)}
   .onAppear{s.refreshDrafts()}
   .onChange(of:phase){_,v in if v == .background {s.pause();s.saveNow()}}
   .onChange(of:s.fps){_,_ in s.saveSoon()}
   .onChange(of:s.locale){_,_ in s.saveSoon()}
   .photosPicker(isPresented:$pickerOpen,selection:$picks,maxSelectionCount:kind.many ? 24:1,
                 selectionBehavior:.ordered,matching:.videos,preferredItemEncoding:.current)
   .onChange(of:picks){_,items in
    guard !items.isEmpty else{return}
    let type=kind;picks=[]
    s.start("Videolar alınıyor"){
     var urls=[URL]()
     for (i,item) in items.enumerated() {
      try Task.checkCancellation()
      guard let movie=try await item.loadTransferable(type:Movie.self) else{throw Issue("Video alınamadı.")}
      urls.append(movie.url);s.progress=Double(i+1)/Double(items.count)
     }
     try await s.ingest(urls,as:type)
    }
   }
   .fileImporter(isPresented:$importer,allowedContentTypes:kind == .music ? [.audio]:[.movie],allowsMultipleSelection:kind.many){ result in
    let type=kind
    guard case .success(let files)=result else{
     if case .failure(let e)=result,(e as NSError).code != NSUserCancelledError {s.message=e.localizedDescription}
     return
    }
    guard files.count<=24 else{s.message="Bir kerede en fazla 24 klip seç.";return}
    s.start("Dosyalar alınıyor"){
     let local=try await Task.detached(priority:.userInitiated){try files.map{try copyIn($0)}}.value
     try Task.checkCancellation()
     try await s.ingest(local,as:type)
    }
   }
   .translationTask(s.translation){session in await s.translate(session)}
   .alert("AnimeFlow",isPresented:Binding(get:{!s.message.isEmpty},set:{if !$0{s.message=""}})){Button("Tamam"){s.message=""}}message:{Text(s.message)}
   .confirmationDialog("Kaydedip projeyi kapat?",isPresented:$clean){Button("Kaydet ve kapat"){s.reset()}}message:{Text("Projelerim bölümünden devam edebilirsin.")}
   .sheet(isPresented:$exporting){exportPanel.presentationDetents([.height(400),.large]).presentationDragIndicator(.visible)}
   .sheet(isPresented:$library){exports}
   .sheet(isPresented:$report){AnalysisReport(studio:s)}
   .sheet(isPresented:$trends,onDismiss:{
    if pickAfterTrends {pickAfterTrends=false;choose(.example)}
   }){TrendBrowser{pickAfterTrends=true;trends=false}}
   .onChange(of:dimFlashes,initial:true){_,v in s.updateFlashSetting(v)}
   .sheet(isPresented:Binding(get:{s.output != nil},set:{if !$0{s.output=nil}})){if let url=s.output{finished(url)}}
 }
 var content:some View{
  ZStack{
   Color(red:0.042,green:0.035,blue:0.075).ignoresSafeArea()
   RadialGradient(colors:[(s.score.map{tones[$0.look]} ?? rose).opacity(0.22),.clear],center:.topTrailing,startRadius:5,endRadius:435).ignoresSafeArea()
   VStack(spacing:10){
    top
    if let score=s.score {
     if score.shots.isEmpty {emptyResult} else {workspace(score)}
    }else{welcome}
   }.padding(.horizontal,14).padding(.bottom,6).disabled(!s.job.isEmpty)
   if !s.notice.isEmpty && s.job.isEmpty {
    VStack{Text(s.notice).font(.footnote.bold()).multilineTextAlignment(.center).padding(.vertical,11).padding(.horizontal,18).glassEffect().padding(.top,53);Spacer()}.allowsHitTesting(false)
   }
   if !s.job.isEmpty {busy.transition(.scale.combined(with:.opacity))}
  }.tint(rose)
  .animation(reduced ? nil:.snappy,value:s.tool)
  .animation(reduced ? nil:.smooth,value:s.job)
  .sensoryFeedback(.selection,trigger:s.tool)
 }
 func choose(_ type:ImportKind,files:Bool=false){
  kind=type
  if files || type == .music {importer=true} else {pickerOpen=true}
 }
 var top:some View{
  HStack(spacing:8){
   Menu{
    Button("Projelerim"){show(.projects)}
    Button("Sahne seçimi"){show(.rules)}
    if s.score != nil{
     Button("Kaynakları incele"){show(.sources)}
     Button("Yinele"){s.redo()}.disabled(s.future.isEmpty)
     Divider()
     Button("Klip ekle"){choose(.more)}
     Button("Dosyalardan klip ekle"){choose(.more,files:true)}
    }else{
     Button("Fotoğraflardan klip seç"){choose(.clips)}
     Button("Dosyalardan klip seç"){choose(.clips,files:true)}
    }
    Button("Referans video seç"){choose(.example)}
    Button("Dosyalardan referans seç"){choose(.example,files:true)}
    if s.model != nil{Button("Referansı kaldır"){s.clearModel()}}
    Button("Müzik ekle"){choose(.music)}
    if s.musicURL != nil {Button("Müziği kaldır"){s.clearMusic()}}
    Divider()
    Button("Trendleri bul"){s.pause();trends=true}
    if !s.scans.isEmpty {Button("Kare analizi"){report=true}}
    Button("Dışa aktarılanlar"){openLibrary()}
    if s.score != nil {Button("Kaydet ve kapat"){clean=true}}
   }label:{Image(systemName:"square.stack.3d.up").frame(width:42,height:42)}.glassEffect().accessibilityLabel("Proje ve dosyalar")
   Spacer()
   HStack(spacing:0){Text("Anime");Text("Flow").foregroundStyle(rose)}.font(.system(size:21,weight:.black,design:.rounded)).tracking(-1)
   Spacer()
   if s.score != nil{
    Button{s.redo()}label:{Image(systemName:"arrow.uturn.forward").frame(width:35,height:39)}.disabled(s.future.isEmpty).glassEffect().accessibilityLabel("Yinele")
    Button{s.undo()}label:{Image(systemName:"arrow.uturn.backward").frame(width:35,height:39)}.disabled(s.history.isEmpty).glassEffect().accessibilityLabel("Geri al")
    Button{s.pause();exporting=true}label:{Image(systemName:"square.and.arrow.up").frame(width:42,height:42)}.glassEffect(.regular.tint(rose).interactive()).disabled(s.current==nil).accessibilityLabel("Dışa aktar")
   }else{Button{show(.projects)}label:{Image(systemName:"folder").frame(width:42,height:42)}.glassEffect().accessibilityLabel("Projelerim")}
  }.foregroundStyle(.white)
 }
 var welcome:some View{
  GeometryReader{geo in
   ScrollView(showsIndicators:false) {
    VStack(alignment:.leading,spacing:15){
     ZStack(alignment:.bottomLeading){
      LinearGradient(colors:[.indigo.opacity(0.36),rose.opacity(0.08),.black.opacity(0.20)],startPoint:.topLeading,endPoint:.bottomTrailing)
      Prism().opacity(0.94)
      LinearGradient(colors:[.clear,Color.black.opacity(0.77)],startPoint:.center,endPoint:.bottom)
      VStack(alignment:.leading,spacing:8){
       HStack{
        Label("KURGU STÜDYOSU",systemImage:"viewfinder").font(.caption2.monospaced().bold()).tracking(1)
        Spacer()
        Image(systemName:"waveform").foregroundStyle(ice)
       }
       Spacer()
       Text("Her kareyi\nritme bağla.").font(.system(size:39,weight:.black,design:.rounded)).tracking(-1.6).lineSpacing(-4)
      }.padding(21)
     }.frame(height:max(203,min(315,geo.size.height*0.39))).clipShape(RoundedRectangle(cornerRadius:32,style:.continuous)).overlay(RoundedRectangle(cornerRadius:32).stroke(.white.opacity(0.12)))
     HStack{
      Text("Kurgu kaynakları").font(.headline)
      Spacer()
      Button{trends=true}label:{Label("Trendler",systemImage:"chart.line.uptrend.xyaxis").font(.subheadline.bold()).foregroundStyle(ice)}
     }.padding(.horizontal,5)
     HStack(spacing:11){
      sourceCard("Referans",detail:s.model.map{"\($0.count) kare"} ?? "Stili analiz et",image:"viewfinder",ready:s.model != nil){choose(.example)}
      sourceCard("Müzik",detail:s.musicURL == nil ? "Vuruşları bul":"\(s.beats.count) vuruş",image:"waveform",ready:s.musicURL != nil){choose(.music)}
     }
     if s.model != nil {
      Button{report=true}label:{Label("Kare raporunu incele",systemImage:"waveform.path.ecg").font(.subheadline).foregroundStyle(ice)}
     }
     HStack {
      Button{show(.rules)}label:{Label(s.settings.mode.rawValue,systemImage:"slider.horizontal.3")}
      Spacer()
      Button{show(.projects)}label:{Label("Projelerim · \(s.drafts.count)",systemImage:"folder")}
     }.font(.caption.bold()).buttonStyle(.glass)
     Text("Kliplerini seç. Her kare cihazında incelenir, uygun sahnelerden üç kurgu hazırlanır.").font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true).padding(.horizontal,4)
     Spacer(minLength:4)
     HStack(spacing:10){
      Button{choose(.clips)}label:{Label("Klip seç",systemImage:"plus").font(.headline).frame(maxWidth:.infinity).frame(height:58)}.glassEffect(.regular.tint(rose).interactive())
      Button{choose(.clips,files:true)}label:{Image(systemName:"folder").font(.title3).frame(width:58,height:58)}.glassEffect(.regular.interactive()).accessibilityLabel("Dosyalardan klip seç")
     }.foregroundStyle(.white)
     Text("9:16     •     1080P / 4K     •     30 / 60 FPS").tracking(1).font(.caption2.monospaced()).foregroundStyle(.secondary).frame(maxWidth:.infinity)
    }.padding(.horizontal,3).padding(.vertical,8).frame(minHeight:max(0,geo.size.height-4))
   }
  }
 }
 func sourceCard(_ name:String,detail:String,image:String,ready:Bool,action:@escaping ()->Void)->some View{
  Button(action:action){
   VStack(alignment:.leading,spacing:7){
    HStack{Image(systemName:image).foregroundStyle(ready ? Color.mint:ice);Spacer();Image(systemName:ready ? "checkmark.circle.fill":"plus.circle").foregroundStyle(ready ? Color.mint:Color.secondary)}
    Text(name).font(.headline)
    Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
   }.padding(16).frame(maxWidth:.infinity,alignment:.leading).foregroundStyle(.white)
  }.glassEffect(.regular.interactive(),in:.rect(cornerRadius:24))
 }
 var emptyResult:some View {
  ScrollView {
   VStack(spacing:20){
    Image(systemName:"film.stack").font(.system(size:52)).foregroundStyle(ice)
    Text("Uygun sahne bulunamadı").font(.title2.bold())
    Text("Boş veya yinelenen planlar elendi. Korumak istediğin aralığı işaretleyebilir veya seçimi değiştirebilirsin.").multilineTextAlignment(.center).foregroundStyle(.secondary)
    Button("Aralık seç ve tut"){show(.sources)}.buttonStyle(.glassProminent)
    Button("Seçimi değiştir"){show(.rules)}.buttonStyle(.glass)
    Button("Klip ekle"){choose(.more)}.buttonStyle(.glass)
   }.padding(.top,40)
  }.frame(maxHeight:.infinity)
 }
 @ViewBuilder func workspace(_ score:Score)->some View {
  if vertical == .compact {
   GeometryReader{geo in HStack(spacing:14){preview(score);controls(score,compact:true).frame(width:geo.size.width*0.58)}}
  } else {
   VStack(spacing:7){preview(score);controls(score,compact:false)}
  }
 }
 func preview(_ score:Score)->some View {
   ZStack(alignment:.bottom){
    PlayerSurface(player:s.player).aspectRatio(CGFloat(9)/16,contentMode:.fit).background(.black).clipShape(RoundedRectangle(cornerRadius:21)).overlay(RoundedRectangle(cornerRadius:21).stroke(.white.opacity(0.15)))
     .onTapGesture{s.play()}
    if let shot=s.current {
     VStack{
      HStack(spacing:6){
       Button{s.togglePin()}label:{Image(systemName:shot.pinned ? "lock.fill":"lock.open").frame(width:35,height:35)}.glassEffect().accessibilityLabel(shot.pinned ? "Kilidi aç":"Bu sahneyi kilitle")
       Spacer()
       Button{show(.sources)}label:{Text(shot.explanation).lineLimit(1).font(.caption2.bold()).padding(9)}.glassEffect()
      }.padding(6)
      Spacer()
     }
    }
    HStack(spacing:16){
     Button{s.select(max(0,s.selected-1))}label:{Image(systemName:"backward.end.fill")}
     Button{s.play()}label:{Image(systemName:s.playing ? "pause.fill":"play.fill").contentTransition(.symbolEffect(.replace))}
     Button{s.select(min(score.shots.count-1,s.selected+1))}label:{Image(systemName:"forward.end.fill")}
    }.font(.subheadline).padding(.horizontal,16).frame(height:38).glassEffect().padding(.bottom,9)
   }.frame(maxWidth:.infinity,maxHeight:.infinity)
 }
 func controls(_ score:Score,compact:Bool)->some View {
  VStack(spacing:compact ? 3:8){
   HStack(spacing:7){
    Button{s.pause();s.seek(s.position-1/Double(s.fps))}label:{Image(systemName:"backward.frame.fill").frame(width:22,height:30)}.accessibilityLabel("Bir kare geri")
    Text(verbatim:timecode(drag ?? s.position))
    Slider(value:Binding<Double>(get:{drag ?? min(s.position,max(0.01,score.total))},set:{drag=$0}),in:0...max(0.01,score.total),onEditingChanged:{moving in
     if moving{s.pause()}else if let value=drag{s.seek(value);drag=nil}
    })
    Text(stamp(score.total)).foregroundStyle(.secondary)
    Button{s.pause();s.seek(s.position+1/Double(s.fps))}label:{Image(systemName:"forward.frame.fill").frame(width:22,height:30)}.accessibilityLabel("Bir kare ileri")
   }.font(.system(.caption,design:.monospaced))
   timeline(score)
   ScrollView{
    panel(score).padding(12).frame(maxWidth:.infinity,alignment:.leading).id(s.tool).transition(.opacity.combined(with:.offset(x:8,y:0)))
   }.frame(minHeight:compact ? 58:125,idealHeight:compact ? 102:153,maxHeight:compact ? 143:153).glassEffect(.regular,in:.rect(cornerRadius:24))
   ScrollViewReader{reader in
    ScrollView(.horizontal,showsIndicators:false){
     HStack(spacing:2){
      ForEach(toolNames.indices,id:\.self){i in
       Button{s.tool=i;withAnimation{reader.scrollTo(i,anchor:.center)}}label:{
        VStack(spacing:4){Image(systemName:glyphs[i]).font(.system(size:17));Text(toolNames[i]).font(.caption2.bold())}.foregroundStyle(s.tool==i ? Color.white:Color.secondary).frame(width:58,height:50)
        .background{if i==s.tool{Capsule().fill(rose.opacity(0.56)).matchedGeometryEffect(id:"tool",in:glass)}}
       }.id(i)
      }
     }.padding(4)
    }.glassEffect()
   }
  }
 }
 func cursor(_ score:Score,_ index:Int)->Double? {
  guard index==s.selected else{return nil}
  let offset=score.shots.prefix(index).reduce(0.0){$0+$1.duration}
  return (s.position-offset)/max(0.001,score.shots[index].duration)
 }
 func timeline(_ score:Score)->some View{
  ScrollViewReader{reader in
   ScrollView(.horizontal,showsIndicators:false){
    LazyHStack(spacing:3){
     ForEach(score.shots.indices,id:\.self){i in
      let shot=score.shots[i]
      Button{s.select(i)}label:{
       VStack(spacing:3){
        ZStack(alignment:.bottomLeading){
         if let image=shot.image{Image(uiImage:image).resizable().scaledToFill().frame(width:CGFloat(max(54.0,shot.duration*30.0)),height:39).clipped()}
         Text(String(format:" %.1fs ",shot.duration)).font(.caption2.monospacedDigit()).background(.black.opacity(0.55),in:Capsule()).padding(3)
        }.frame(width:CGFloat(max(54.0,shot.duration*30.0)),height:39).background(.black.opacity(0.4))
          .overlay(alignment:.topTrailing){if shot.pinned{Image(systemName:"lock.fill").font(.caption2).foregroundStyle(ice).padding(3).background(.black.opacity(0.62),in:Circle())}}
          .clipShape(RoundedRectangle(cornerRadius:8)).overlay(RoundedRectangle(cornerRadius:8).stroke(i==s.selected ? rose:.clear,lineWidth:2))
        ShotStrip(item:shot,source:score.media[shot.source],effects:score.fx,progress:cursor(score,i)).frame(height:16)
       }.frame(width:CGFloat(max(54.0,shot.duration*30.0))).padding(1)
      }.id(i)
     }
    }
   }.frame(height:62).onChange(of:s.selected){_,i in withAnimation{reader.scrollTo(i,anchor:.center)}}
  }
 }

 @ViewBuilder func panel(_ score:Score)->some View{
  switch s.tool{
  case 0:cutPanel(score)
  case 1:stylePanel(score)
  case 2:effectPanel(score)
  case 3:clip(score)
  case 4:soundPanel(score)
  case 5:captionPanel(score)
  case 6:FramingPanel(studio:s,score:score)
  case 7:GradePanel(studio:s,score:score)
  default:chatPanel(score)
  }
 }
 @ViewBuilder func cutPanel(_ score:Score)->some View{
  VStack(spacing:9){
   HStack(spacing:7){
    ForEach(0..<3,id:\.self){i in
     Button{s.choose(i)}label:{
      Text(["Dengeli","Hızlı","Akıcı"][i]).font(.caption.bold()).frame(maxWidth:.infinity).frame(height:32)
       .background(score.variant==i ? rose:Color.white.opacity(0.1),in:Capsule())
     }.foregroundStyle(.white).disabled(!s.variants.indices.contains(i))
    }
   }
   HStack{
    Menu{ForEach([15,30,45,60],id:\.self){n in Button("\(n) sn"){s.rebuildNow(target:Double(n))}}}label:{Text("\(Int(s.seconds)) sn").font(.caption.bold())}.buttonStyle(.glass)
    Button("Otomatik kurgu"){s.rebuildNow(auto:true)}.font(.caption.bold()).buttonStyle(.glassProminent)
    Button{choose(.more)}label:{Image(systemName:"plus")}.buttonStyle(.glass).accessibilityLabel("Klip ekle")
   }
   HStack{
    Button{show(.sources)}label:{Text("\(s.frameCount) kare").foregroundStyle(ice)}
    Spacer()
    Button{show(.rules)}label:{Label(score.rules.mode.rawValue,systemImage:"slider.horizontal.3")}
    Spacer()
    Button{choose(.example)}label:{Text(s.model==nil ? "Referans ekle":"Referansı değiştir")}
   }.font(.caption)
  }
 }
 @ViewBuilder func stylePanel(_ score:Score)->some View{
   ScrollView(.horizontal,showsIndicators:false){
    HStack{
     ForEach(looks.indices,id:\.self){i in
      Button{s.rebuildNow(look:i)}label:{
       ZStack(alignment:.bottomLeading){
        if let img=s.current?.image{Image(uiImage:img).resizable().scaledToFill().frame(width:90,height:95).clipped().saturation(i==4 ? 0:1)}
        LinearGradient(colors:[tones[i].opacity(0.32),.black.opacity(0.82)],startPoint:.top,endPoint:.bottom)
        Text(looks[i]).font(.caption.bold()).padding(7)
       }.frame(width:90,height:95).clipShape(RoundedRectangle(cornerRadius:16)).overlay(RoundedRectangle(cornerRadius:16).stroke(score.look==i ? rose:.clear,lineWidth:2))
      }
     }
    }.padding(2)
   }
 }
 @ViewBuilder func effectPanel(_ score:Score)->some View{
   VStack{
    ScrollView(.horizontal,showsIndicators:false){HStack{
     ForEach(effects.indices,id:\.self){i in
      Button{ s.edit{if $0.fx.contains(i){$0.fx.remove(i)}else{$0.fx.insert(i)}} }label:{
       Text(effects[i]).font(.caption.bold()).padding(11).background(score.fx.contains(i) ? rose.opacity(0.75):Color.white.opacity(0.08),in:Capsule())
      }
     }
    }}
    HStack{Text("Yoğunluk").font(.caption);Slider(value:$intensity,in:0...1){moving in if !moving{s.edit{$0.strength=intensity}}}}.onChange(of:score.strength,initial:true){_,v in intensity=v}
   }
 }
 @ViewBuilder func soundPanel(_ score:Score)->some View{
   VStack(alignment:.leading){
    HStack{
     Button("Müzik ekle"){choose(.music)}.buttonStyle(.glass)
     if score.music != nil{
      Button("Başlangıç"){show(.music)}.buttonStyle(.glassProminent)
      Button("Ritme kes"){s.rebuildNow()}.buttonStyle(.glassProminent)
      Button{ s.clearMusic() }label:{Image(systemName:"trash")}
     }
    }
    if let item=s.current {
     Button(item.muted ? "Klip sesini aç":"Klip sesini kapat"){s.edit{$0.shots[s.selected].muted.toggle()}}.font(.caption)
    }
    HStack{Text("Video");Button("−"){s.edit{$0.original=max(0,$0.original-0.1)}};Text("\(Int(score.original*100))%");Button("+"){s.edit{$0.original=min(1,$0.original+0.1)}};Spacer();Text("Müzik");Button("−"){s.edit{$0.backing=max(0,$0.backing-0.1)}};Text("\(Int(score.backing*100))%");Button("+"){s.edit{$0.backing=min(1,$0.backing+0.1)}}}.font(.caption.bold()).buttonStyle(.glass)
   }
 }
 @ViewBuilder func captionPanel(_ score:Score)->some View{
   VStack{
    HStack{
     Picker("Dil",selection:$s.locale){Text("JP").tag("ja-JP");Text("EN").tag("en-US");Text("TR").tag("tr-TR")}
     Button("Yazıya dök"){s.subtitles()}.buttonStyle(.glass)
     Button("Türkçe"){s.translation=TranslationSession.Configuration(source:Locale.Language(identifier:s.locale),target:Locale.Language(identifier:"tr"))}.disabled(s.locale=="tr-TR").buttonStyle(.glass)
    }.font(.caption)
    HStack{
     TextField("Klip altyazısı",text:$title).textFieldStyle(.roundedBorder)
     Button("Uygula"){s.edit{$0.shots[s.selected].title=title;$0.shots[s.selected].dynamicTitles=[]}}
     Button("SRT"){show(.captions)}.buttonStyle(.glass).accessibilityLabel("Altyazı stüdyosu")
    }.onChange(of:s.current?.title,initial:true){_,v in title=v ?? ""}
    .onChange(of:s.selected){_,_ in title=s.current?.title ?? ""}
   }
 }
 @ViewBuilder func chatPanel(_ score:Score)->some View{
   VStack(alignment:.leading,spacing:8){
    Text(s.chat.last ?? "").font(.caption).foregroundStyle(.secondary)
    HStack{
     TextField("İlk sahneyi karart",text:$prompt).textFieldStyle(.roundedBorder)
     Button{s.ask(prompt);prompt=""}label:{Image(systemName:"arrow.up").frame(width:32,height:32)}.disabled(prompt.isEmpty).glassEffect(.regular.tint(rose))
    }
   }
 }
 @ViewBuilder func clip(_ score:Score)->some View{
  if let shot=s.current{
   let i=s.selected
   VStack(spacing:7){
   ScrollView(.horizontal,showsIndicators:false){
    HStack{
     Button(shot.pinned ? "Kilidi aç":"Kilitle"){s.togglePin()}
     Button("Değiştir"){s.replaceShot()}.disabled(shot.pinned)
     Button("Böl"){s.split()}
     Button("Kırp"){show(.trim)}
     Button("Kaynak"){show(.sources)}
    }.buttonStyle(.glass).font(.caption)
   }
   ScrollView(.horizontal,showsIndicators:false){
    HStack{
     Button("←"){s.edit{$0.shots.swapAt(i,i-1)};s.select(i-1)}.disabled(i==0)
     Button("→"){s.edit{$0.shots.swapAt(i,i+1)};s.select(i+1)}.disabled(i+1>=score.shots.count)
     Button("Sil"){s.edit{$0.shots.remove(at:i)}}.disabled(score.shots.count<2 || shot.pinned)
     Button("Kopyala"){var copy=shot;copy.id=UUID();copy.pinned=false;copy.explanation="Elle kopyalandı";s.edit{$0.shots.insert(copy,at:i+1)}}
     Button(s.matching==nil ? "Benzer sahneler":"Eşleşmeyi kaldır"){s.findSimilar()}
    }.buttonStyle(.glass).font(.caption)
   }
   ScrollView(.horizontal,showsIndicators:false){HStack{
    Menu(String(format:"%.2f×",shot.rate)){ForEach([0.5,0.75,1,1.25,1.5,2],id:\.self){v in Button(String(format:"%.2f×",v)){s.edit{$0.shots[i].rate=v}}}}
    Button(shot.noRetime ? "Hız eğrisini aç":"Sabit hız"){s.edit{$0.shots[i].noRetime.toggle();$0.shots[i].customCurve=nil}}
    Button("Klip efektlerini "+(shot.noEffects ? "aç":"kapat")){s.edit{$0.shots[i].noEffects.toggle()}}
    }.font(.caption).buttonStyle(.glass)}
   }
  }
 }
 var busy:some View{
  ZStack{
   Color.black.opacity(0.57).ignoresSafeArea()
   VStack(spacing:16){
    ZStack{
     Circle().stroke(.white.opacity(0.09),lineWidth:5)
     Circle().trim(from:0,to:CGFloat(max(0,min(1,s.progress))))
      .stroke(AngularGradient(colors:[rose,.purple,ice,rose],center:.center),style:StrokeStyle(lineWidth:5,lineCap:.round))
      .rotationEffect(.degrees(-90)).animation(.linear(duration:0.12),value:s.progress)
     if s.progress>0{Text("\(Int(min(1,s.progress)*100))%").font(.title3.bold().monospacedDigit())}else{ProgressView()}
    }.frame(width:94,height:94)
    Text(s.job).font(.title3.bold())
    if let pulse=s.pulse{
     Text(pulse.title).foregroundStyle(.secondary).font(.subheadline)
     if pulse.expected>0 {
      Text("\(pulse.current) / \(pulse.expected) kare").font(.headline.monospacedDigit()).foregroundStyle(ice).contentTransition(.numericText())
      HStack{Text("\(pulse.cuts) kesim");Spacer();Text("\(pulse.flashes) flaş");Spacer();Text("\(pulse.beats) vuruş")}.font(.caption.monospacedDigit()).foregroundStyle(.secondary)
     }
    }
    if s.translation==nil{
     Button("Vazgeç"){s.cancel()}.buttonStyle(.glass)
    }
   }.padding(24).frame(maxWidth:330).glassEffect(.regular,in:.rect(cornerRadius:32)).padding(.horizontal,15)
  }
 }
 var exportPanel:some View{
  VStack(alignment:.leading,spacing:20){
   Text("Dışa aktar").font(.largeTitle.bold())
   Text("MP4   /   9:16   /   "+stamp(s.total)).font(.caption.monospaced())
   Picker("Kare hızı",selection:$s.fps){Text("30 FPS").tag(30);Text("60 FPS").tag(60)}.pickerStyle(.segmented)
   Text("60 FPS ve 4K desteği cihaza bağlıdır. Düşük kare hızlı kaynakta ek hareket üretilmez.").font(.caption).foregroundStyle(.secondary)
   ForEach([1080,2160],id:\.self){w in
    Button{exporting=false;s.export(w)}label:{
     HStack{Text(w==1080 ? "Full HD":"4K UHD").bold();Spacer();Text("\(w) × \(w*16/9)");Image(systemName:"arrow.up.right")}.padding(14)
    }.glassEffect(.regular.tint(w==1080 ? rose:.indigo))
   }
  }.padding(24)
 }
 func openLibrary(){
  libraryURLs=((try? FileManager.default.contentsOfDirectory(at:URL.documentsDirectory,includingPropertiesForKeys:nil)) ?? []).filter{$0.pathExtension=="mp4"}
  library=true
 }
 var exports:some View{
  NavigationStack{
   List(libraryURLs,id:\.self){url in ShareLink(item:url){Label(url.lastPathComponent,systemImage:"square.and.arrow.up")}}
   .navigationTitle("Videolar").toolbar{Button("Kapat"){library=false}}
   .overlay{if libraryURLs.isEmpty{ContentUnavailableView("Henüz video yok",systemImage:"film")}}
  }
 }
 func finished(_ url:URL)->some View{
  VStack(spacing:24){
   Image(systemName:"checkmark.circle.fill").font(.largeTitle).foregroundStyle(.mint)
   Text("Edit hazır").font(.largeTitle.bold())
   ShareLink(item:url){Label("Kaydet veya paylaş",systemImage:"square.and.arrow.up").padding()}.buttonStyle(.glassProminent)
   Button("Stüdyoya dön"){s.output=nil}
  }.presentationDetents([.medium])
 }
}
