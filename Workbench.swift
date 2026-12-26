import SwiftUI
import AVFoundation
import UniformTypeIdentifiers
import UIKit

enum EditorSheet:String,Identifiable {
 case rules,sources,projects,captions,trim,music
 var id:String{rawValue}
}
func timecode(_ number:Double)->String {
 let t=Int((max(0,number)*100).rounded())
 return String(format:"%02d:%02d.%02d",t/6000,(t/100)%60,t%100)
}
extension View {
 func panelGlass()->some View {
  self.padding(15).frame(maxWidth:.infinity,alignment:.leading)
   .background(.white.opacity(0.06),in:.rect(cornerRadius:22))
   .overlay(RoundedRectangle(cornerRadius:22).stroke(.white.opacity(0.1)))
 }
}
struct EditPage<Content:View>:View {
 let title:String
 @ViewBuilder let content:()->Content
 @Environment(\.dismiss) private var dismiss
 var body:some View {
  NavigationStack {
   ScrollView {
    VStack(alignment:.leading,spacing:16){content()}.padding(16)
   }.background {
    LinearGradient(colors:[Color(red:0.14,green:0.08,blue:0.19),Color(red:0.044,green:0.04,blue:0.08),.black],startPoint:.topTrailing,endPoint:.bottomLeading).ignoresSafeArea()
   }.navigationTitle(title).navigationBarTitleDisplayMode(.inline)
    .toolbar{ToolbarItem(placement:.confirmationAction){Button("Bitti"){dismiss()}}}
  }.tint(rose).preferredColorScheme(.dark)
 }
}
struct SourcePoster:View {
 let url:URL?
 let seconds:Double
 var fit=false
 @State private var preview:UIImage?
 @State private var failed=false
 var body:some View {
  GeometryReader{g in
   ZStack {
    Color.black
    if let preview {
     Image(uiImage:preview).resizable().aspectRatio(contentMode:fit ? .fit:.fill)
    }else if failed || url==nil { Image(systemName:"film").foregroundStyle(.secondary) }
    else {ProgressView()}
   }.frame(width:g.size.width,height:g.size.height).clipped()
  }.clipShape(.rect(cornerRadius:14))
   .task(id:(url?.lastPathComponent ?? "")+String(seconds)) {
    guard let url else{return}
    do {
     try await Task.sleep(for:.milliseconds(75))
     let gen=AVAssetImageGenerator(asset:AVURLAsset(url:url))
     let size:CGFloat=fit ? 850:180
     gen.maximumSize=CGSize(width:size,height:size)
     gen.appliesPreferredTrackTransform=true
     gen.requestedTimeToleranceBefore=CMTime(value:1,timescale:30)
     gen.requestedTimeToleranceAfter=CMTime(value:1,timescale:30)
     let (im,_)=try await gen.image(at:CMTime(seconds:max(0,seconds),preferredTimescale:6000))
     try Task.checkCancellation()
     preview=UIImage(cgImage:im);failed=false
    }catch{if !Task.isCancelled {failed=true;preview=nil}}
   }
 }
}
struct RuleSheet:View {
 @ObservedObject var studio:Studio
 @State private var rules=SelectionRules()
 @Environment(\.dismiss) private var dismiss
 var body:some View {
  EditPage(title:"Sahne seçimi"){
   VStack(alignment:.leading,spacing:12){
    Text("Hangi anlar kalsın?").font(.title3.bold())
    Picker("Öncelik",selection:$rules.mode) {
     ForEach(CutMode.allCases){v in Text(v.rawValue).tag(v)}
    }.pickerStyle(.segmented)
    Text(rules.mode.explanation).font(.callout).foregroundStyle(ice)
   }.panelGlass()
   VStack(spacing:13){
    Toggle("Yinelenen planları ele",isOn:$rules.skipDuplicates)
    Toggle("Yazı kartlarını ve jeneriği atla",isOn:$rules.ignoreTitles)
    Toggle("Sesli anları koru",isOn:$rules.keepSound)
    Toggle("Kısa, sakin tepkileri koru",isOn:$rules.protectQuiet)
    Toggle("Kaynak sırasını koru",isOn:Binding(get:{rules.ordered},set:{rules.chronological=$0})).disabled(rules.mode == .story)
    Toggle("En güçlü anla aç",isOn:Binding(get:{rules.hook && !rules.ordered},set:{rules.hook=$0})).disabled(rules.ordered)
   }.font(.subheadline).panelGlass()
   Text("Seçim, hareket, ses ve görüntüdeki değişime dayanır. Yeterli sahne yoksa video kısa kalır. Elle kilitlediğin bölümler korunur.").font(.footnote).foregroundStyle(.secondary)
   Button{dismiss();studio.customize(rules)}label:{
    Label(studio.score == nil ? "Seçimi kaydet":"Yeniden seç",systemImage:"wand.and.stars").frame(maxWidth:.infinity).padding(.vertical,6)
   }.buttonStyle(.glassProminent)
   Button("Varsayılana dön"){rules=SelectionRules()}.font(.subheadline)
  }.onAppear{rules=studio.settings}
 }
}
struct DraftList:View {
 @ObservedObject var studio:Studio
 @State private var deleting:DraftSummary?
 @Environment(\.dismiss) private var dismiss
 var body:some View {
  EditPage(title:"Projelerim") {
   if studio.score != nil {
    VStack(alignment:.leading,spacing:10){
     Text("AÇIK PROJE").font(.caption.bold()).foregroundStyle(ice)
     TextField("Proje adı",text:$studio.projectName).textFieldStyle(.roundedBorder)
      .onChange(of:studio.projectName){_,_ in studio.saveSoon()}
     if let when=studio.savedAt {Text("Son kayıt \(when.formatted(date:.abbreviated,time:.shortened))").font(.caption).foregroundStyle(.secondary)}
     HStack {
      Button("Kaydet"){if studio.saveNow(){studio.refreshDrafts();dismiss()}}
      Button("Kopyasını oluştur"){studio.duplicateDraft()}
     }.buttonStyle(.glass)
    }.panelGlass()
   }
   if studio.drafts.isEmpty {
    ContentUnavailableView("Henüz proje yok",systemImage:"square.stack.3d.up",description:Text("Kliplerini seçtiğinde kurgu otomatik kaydedilir."))
   }
   ForEach(studio.drafts){d in
    HStack(spacing:12){
     Button{dismiss();if d.id != studio.projectID {studio.loadDraft(d.id)}}label:{
      HStack(spacing:12){
       SourcePoster(url:d.first,seconds:d.time).frame(width:60,height:76)
       VStack(alignment:.leading,spacing:5) {
        Text(d.id==studio.projectID ? studio.projectName:d.name).font(.headline).lineLimit(2)
        Text("\(d.count) klip · \(timecode(d.duration))").font(.caption.monospacedDigit()).foregroundStyle(ice)
        Text(d.modified.formatted(date:.numeric,time:.shortened)).font(.caption2).foregroundStyle(.secondary)
       }
       Spacer(minLength:0)
      }.contentShape(Rectangle())
     }.buttonStyle(.plain)
     if d.id==studio.projectID {Image(systemName:"checkmark.circle.fill").foregroundStyle(.mint)}
     else {Button(role:.destructive){deleting=d}label:{Image(systemName:"trash").frame(width:34,height:44)}.accessibilityLabel("Projeyi sil")}
    }.panelGlass()
   }
   Text("Ham klipler ve kurgu bu cihazda tutulur. Dışa aktarılan videolar ayrı saklanır.").font(.footnote).foregroundStyle(.secondary)
  }.onAppear{if studio.saveNow(){studio.refreshDrafts()}}
   .onDisappear{studio.saveNow()}
   .confirmationDialog("Proje silinsin mi?",isPresented:Binding(get:{deleting != nil},set:{if !$0{deleting=nil}}),presenting:deleting){d in
    Button("Projeyi sil",role:.destructive){studio.removeDraft(d.id)}
    Button("Vazgeç",role:.cancel){}
   }message:{d in Text("“\(d.name)” ve yalnız bu projeye ait uygulama içi kopyalar silinecek. Fotoğraflar’daki özgün dosyalar korunur.")}
 }
}

struct RangesBar:View {
 let length:Double
 let kept:[Piece]
 let skipped:[Omitted]
 let selected:ClosedRange<Double>
 let position:Double
 var body:some View {
  Canvas {ctx,size in
   let unit=size.width/max(0.001,length)
   func stripe(_ a:Double,_ b:Double,_ color:Color,_ y:CGFloat,_ height:CGFloat) {
    let rect=CGRect(x:a*unit,y:y,width:max(1,(b-a)*unit),height:height)
    ctx.fill(Path(rect),with:.color(color))
   }
   for p in skipped {stripe(p.piece.start,p.piece.end,p.cause == .manual ? .red:rose.opacity(0.5),0,14)}
   for p in kept {stripe(p.start,p.end,.mint,0,14)}
   stripe(selected.lowerBound,selected.upperBound,ice,19,5)
   stripe(position,position+0.001,.white,0,28)
  }.frame(height:28).clipShape(.rect(cornerRadius:4)).accessibilityHidden(true)
 }
}
struct ReviewSheet:View {
 @ObservedObject var studio:Studio
 @Environment(\.dismiss) private var dismiss
 @State private var source=0
 @State private var a=0.0
 @State private var b=1.0
 @State private var endFrame=false
 @State private var report=false
 @State private var count=24
 @State private var replaceDialog=false
 var body:some View {
  EditPage(title:"Sahne incelemesi") {
   if let s=studio.score,s.media.indices.contains(source) {
    let f=s.media[source]
    let piece=Piece(source:source,start:a*f.length,end:b*f.length)
    let review=s.reviewed
    let skipped=review.omitted.filter{$0.piece.source==source}
    HStack{
     Menu {
      ForEach(s.media.indices,id:\.self){i in Button("Klip \(i+1) · \(timecode(s.media[i].length))"){source=i;a=0;b=1;endFrame=false;count=24}}
     }label:{Label("Klip \(source+1) / \(s.media.count)",systemImage:"chevron.up.chevron.down")}.buttonStyle(.glass)
     Spacer()
     Button("\(f.count) kare"){report=true}.buttonStyle(.glass)
    }
    VStack(alignment:.leading,spacing:12){
     SourcePoster(url:f.url,seconds:f.origin+(endFrame ? max(piece.start,piece.end-0.025):piece.start),fit:true).frame(height:172)
     RangesBar(length:f.length,kept:review.accepted.filter{$0.source==source},skipped:skipped,selected:piece.start...piece.end,position:endFrame ? piece.end:piece.start)
     HStack{Label("Uygun",systemImage:"circle.fill").foregroundStyle(.mint);Label("Elenen",systemImage:"circle.fill").foregroundStyle(rose);Spacer();Text(timecode(piece.length)).monospacedDigit().foregroundStyle(ice)}.font(.caption)
     HStack{Text("Giriş");Slider(value:Binding(get:{a},set:{a=min($0,b);endFrame=false}));Text(timecode(piece.start))}
     HStack{Text("Çıkış");Slider(value:Binding(get:{b},set:{b=max(a,$0);endFrame=true}));Text(timecode(piece.end))}
     HStack{
      Button{dismiss();studio.changeRegion(piece,keep:true)}label:{Label("Tut",systemImage:"lock.fill")}.buttonStyle(.glassProminent)
      Button{dismiss();studio.changeRegion(piece)}label:{Label("Dışla",systemImage:"minus.circle")}
      }.buttonStyle(.glass).disabled(piece.length<0.12)
     Button("Klibin tümünü seç"){a=0;b=1;endFrame=false}
    }.font(.caption.monospacedDigit()).panelGlass()
    if !s.blocked.isEmpty {Button("Tüm elle dışlamaları kaldır"){replaceDialog=true}.font(.subheadline)}
    Text("Kurgudaki sahneler").font(.headline)
    ForEach(s.shots.indices.filter{s.shots[$0].source==source},id:\.self){i in
     let shot=s.shots[i]
     Button{a=shot.start/f.length;b=min(1,(shot.start+shot.length)/f.length);endFrame=false;studio.select(i)}label:{
      HStack{
       Image(systemName:shot.pinned ? "lock.fill":"checkmark.circle.fill").foregroundStyle(.mint)
       VStack(alignment:.leading){Text(shot.explanation).font(.subheadline.bold());Text("\(timecode(shot.start)) – \(timecode(shot.start+shot.length))").font(.caption.monospacedDigit()).foregroundStyle(.secondary)}
       Spacer()
       Image(systemName:"scope").foregroundStyle(ice)
      }.panelGlass()
     }.buttonStyle(.plain)
    }
    Text("Elenen bölümler · \(skipped.count)").font(.headline)
    Text("Bir aralığa dokunup sınırlarını ayarlayabilir ve Tut ile kilitleyebilirsin.").font(.footnote).foregroundStyle(.secondary)
    ForEach(skipped.prefix(count)){o in
     Button{a=o.piece.start/f.length;b=min(1,o.piece.end/f.length);endFrame=false}label:{
      HStack {
       Text(o.cause.rawValue).foregroundStyle(rose)
       Spacer()
       Text("\(timecode(o.piece.start)) – \(timecode(o.piece.end))").monospacedDigit()
      }.font(.caption).padding(.vertical,6)
     }.buttonStyle(.plain)
    }
    if count<skipped.count {Button("Daha fazla göster"){count+=24}}
   }
  }.onAppear{source=studio.current?.source ?? 0}
   .sheet(isPresented:$report){AnalysisReport(studio:studio)}
   .confirmationDialog("Tüm kliplerde elle dışladığın aralıkları kaldır?",isPresented:$replaceDialog){Button("Dışlamaları kaldır",role:.destructive){dismiss();studio.changeRegion(nil,clear:true)}}
 }
}

struct FineControl:View {
 let name:String
 let value:Double
 let bounds:ClosedRange<Double>
 let commit:(Double)->Void
 @State private var local:Double?
 var body:some View {
  HStack(spacing:9){
   Text(name).frame(width:76,alignment:.leading)
   Slider(value:Binding(get:{local ?? min(bounds.upperBound,max(bounds.lowerBound,value))},set:{local=$0}),in:bounds,onEditingChanged:{drag in
    if !drag,let v=local{local=nil;commit(v)}
   })
   Text(String(format:"%.2f",local ?? value)).monospacedDigit().frame(width:47,alignment:.trailing).foregroundStyle(ice)
  }.font(.caption.bold())
 }
}
struct GradePanel:View {
 @ObservedObject var studio:Studio
 let score:Score
 var body:some View {
  VStack(spacing:4) {
   FineControl(name:"Pozlama",value:score.exposure,bounds:-1...1){v in studio.edit{$0.exposure=v}}
   FineControl(name:"Doygunluk",value:score.vibrance,bounds:0...2){v in studio.edit{$0.vibrance=v}}
   FineControl(name:"Sıcaklık",value:score.temperature,bounds:-0.1...0.1){v in studio.edit{$0.temperature=v}}
   FineControl(name:"Netlik",value:score.clarity,bounds:0...1){v in studio.edit{$0.clarity=v}}
   FineControl(name:"Vinyet",value:score.vignette,bounds:0...1){v in studio.edit{$0.vignette=v}}
   Button("Renk ayarlarını sıfırla"){studio.edit{$0.exposure=0;$0.vibrance=1;$0.temperature=0;$0.clarity=0;$0.vignette=0}}.font(.caption).buttonStyle(.glass)
  }
 }
}
struct FramingPanel:View {
 @ObservedObject var studio:Studio
 let score:Score
 var body:some View {
  VStack(spacing:9){
   Picker("Kadraj",selection:Binding(get:{score.framing},set:{v in studio.edit{$0.framing=v}})){
    Text("Takip").tag(0);Text("Merkez").tag(1);Text("Sığdır").tag(2)
   }.pickerStyle(.segmented)
   Picker("Geçiş",selection:Binding(get:{score.transition},set:{v in studio.edit{$0.transition=v}})){
    Text("Kes").tag(0);Text("Karart").tag(1);Text("Bulanık").tag(2);Text("Kaydır").tag(3)
   }.pickerStyle(.segmented)
   if let shot=studio.current {
    let i=studio.selected
    if score.framing != 2 {
     FineControl(name:"Yatay",value:shot.offset,bounds:-0.8...0.8){v in studio.edit{$0.shots[i].offset=v}}
     FineControl(name:"Dikey",value:shot.focusY,bounds:-0.8...0.8){v in studio.edit{$0.shots[i].focusY=v}}
    }
    Toggle("Bu klipte efektleri kapat",isOn:Binding(get:{shot.noEffects},set:{v in studio.edit{$0.shots[i].noEffects=v}}))
    if !shot.noEffects {
     FineControl(name:"Klip efekti",value:shot.strengthOverride ?? score.strength*shot.emphasis,bounds:0...1){v in studio.edit{$0.shots[i].strengthOverride=v}}
     if shot.strengthOverride != nil {Button("Otomatik yoğunluk"){studio.edit{$0.shots[i].strengthOverride=nil}}}
    }
   }
   Toggle("Döngülü bitiş",isOn:Binding(get:{score.loop},set:{v in studio.edit{$0.loop=v}}))
  }.font(.caption.bold())
 }
}

struct TrimSheet:View {
 @ObservedObject var studio:Studio
 @Environment(\.dismiss) private var dismiss
 @State private var a=0.0
 @State private var b=1.0
 @State private var endFrame=false
 var body:some View {
  EditPage(title:"Hassas kırpma"){
   if let score=studio.score,let shot=studio.current {
    let clipped=shot.portion(a,b,fx:score.fx)
    let t=clipped.map{endFrame ? max($0.start,$0.start+$0.length-0.02):$0.start} ?? shot.start
    SourcePoster(url:score.media[shot.source].url,seconds:score.media[shot.source].origin+t,fit:true).frame(height:235)
    VStack(alignment:.leading,spacing:10){
     Text("Klip \(studio.selected+1) · \(timecode(shot.duration*(b-a)))").font(.headline.monospacedDigit())
     HStack{Text("Giriş");Slider(value:Binding(get:{a},set:{a=min($0,b);endFrame=false}));Text(timecode(a*shot.duration))}
     HStack{Text("Çıkış");Slider(value:Binding(get:{b},set:{b=max(a,$0);endFrame=true}));Text(timecode(b*shot.duration))}
     HStack {
      Picker("Uç",selection:$endFrame){Text("Giriş").tag(false);Text("Çıkış").tag(true)}.pickerStyle(.segmented)
      Button("−1 kare"){nudge(-1,shot)}
      Button("+1 kare"){nudge(1,shot)}
     }.buttonStyle(.glass)
    }.font(.caption.monospacedDigit()).panelGlass()
    Text(clipped==nil ? "Aralığı genişlet. En az 0,10 saniye gerekli.":"Hız eğrisi ve altyazılar seçtiğin aralığa uyarlanır. Kırpılan bölüm otomatik kilitlenir.").font(.footnote).foregroundStyle(.secondary)
    Button {
     guard var item=clipped else{return}
     item.explanation="Elle kırpıldı"
     var updated=score
     let i=studio.selected
     updated.shots[i]=item
     dismiss();studio.commitTrim(updated,select:i)
    }label:{Label("Kırp ve kilitle",systemImage:"scissors").frame(maxWidth:.infinity)}.buttonStyle(.glassProminent).disabled(clipped==nil || (a==0 && b==1))
   }
  }
 }
 func nudge(_ n:Double,_ shot:Shot) {
  let dx=n/(Double(studio.fps)*shot.duration)
  if endFrame {b=min(1,max(a,b+dx))}else{a=min(b,max(0,a+dx))}
 }
}
struct MusicSheet:View {
 @ObservedObject var studio:Studio
 @State private var start=0.0
 @State private var monitor=AVPlayer()
 @Environment(\.dismiss) private var dismiss
 var body:some View {
  EditPage(title:"Müzik ve vuruşlar") {
   if let s=studio.score,let url=s.music {
    let limit=max(0.001,s.musicDuration-0.15)
    VStack(alignment:.leading,spacing:12) {
     HStack{Text(timecode(start)).font(.title.monospacedDigit().bold());Spacer();Text(timecode(s.musicDuration)).foregroundStyle(.secondary)}
     Canvas{ctx,size in
      let u=size.width/max(0.001,s.musicDuration)
      ctx.fill(Path(CGRect(x:start*u,y:0,width:min(s.total,s.musicDuration-start)*u,height:size.height)),with:.color(rose.opacity(0.16)))
      for t in s.allBeats {ctx.fill(Path(CGRect(x:t*u,y:18,width:1,height:22)),with:.color(ice.opacity(0.6)))}
      for t in s.allAccents {ctx.fill(Path(CGRect(x:t*u,y:5,width:2,height:48)),with:.color(.mint))}
      ctx.fill(Path(CGRect(x:start*u,y:0,width:2,height:size.height)),with:.color(.white))
     }.frame(height:58).clipped()
     Slider(value:$start,in:0...limit,onEditingChanged:{_ in monitor.pause()})
     HStack{
      Button{monitor.pause();start=s.allAccents.last(where:{$0<start-0.02}) ?? 0}label:{Image(systemName:"backward.end.fill")}.accessibilityLabel("Önceki güçlü vuruş")
      Button("Dinle"){monitor.seek(to:mediaTime(start),toleranceBefore:.zero,toleranceAfter:.zero);monitor.play()}
      Button("Durdur"){monitor.pause()}
      Button{monitor.pause();start=min(limit,s.allAccents.first(where:{$0>start+0.02}) ?? start)}label:{Image(systemName:"forward.end.fill")}.accessibilityLabel("Sonraki güçlü vuruş")
     }.buttonStyle(.glass).font(.caption.bold())
     Text("\(s.allBeats.count) vuruş · \(s.allAccents.count) güçlü vurgu").font(.caption).foregroundStyle(ice)
    }.panelGlass().onAppear{start=s.musicStart;monitor.replaceCurrentItem(with:AVPlayerItem(url:url))}
    Toggle("Konuşma ve altyazı sırasında müziği kıs",isOn:Binding(get:{s.ducking},set:{v in studio.edit{$0.ducking=v}})).font(.subheadline).panelGlass()
    if start+s.total>s.musicDuration {Text("Müzik videodan önce bitecek.").font(.caption).foregroundStyle(.orange)}
    Button{monitor.pause();dismiss();studio.updateMusicStart(start)}label:{Label("Başlangıcı ayarla ve ritme kes",systemImage:"waveform").frame(maxWidth:.infinity)}.buttonStyle(.glassProminent)
    Text("Kilitli sahneler kalır. Diğer sahneler yeni vuruşlara göre yeniden seçilir.").font(.footnote).foregroundStyle(.secondary)
   }
  }.onDisappear{monitor.pause();monitor.replaceCurrentItem(with:nil)}
 }
}
struct CaptionEditor:View {
 @ObservedObject var studio:Studio
 @State private var importing=false
 @State private var file:URL?
 @State private var cues=[CaptionCue]()
 @State private var error=""
 @Environment(\.dismiss) private var dismiss
 var body:some View {
  EditPage(title:"Altyazı stüdyosu"){
   if let s=studio.score {
    VStack(spacing:10){
     Picker("Biçim",selection:Binding(get:{s.captionType},set:{v in studio.edit{$0.captionType=v}})){
      Text("Beyaz").tag(0);Text("Sarı").tag(1);Text("Kutulu").tag(2)
     }.pickerStyle(.segmented)
     FineControl(name:"Boyut",value:s.captionScale,bounds:0.7...1.35){v in studio.edit{$0.captionScale=v}}
     FineControl(name:"Yükseklik",value:s.manualCaptionHeight ?? s.grade.captions+0.09,bounds:0.15...0.8){v in studio.edit{$0.manualCaptionHeight=v}}
     Button("Otomatik konum"){studio.edit{$0.manualCaptionHeight=nil}}.font(.caption)
    }.panelGlass()
    HStack{
     Button("SRT / VTT al"){importing=true}
     Button("SRT hazırla"){share(s)}.disabled(!s.hasCaptions)
    }.buttonStyle(.glass)
    if let file {ShareLink(item:file){Label("Altyazı dosyasını paylaş",systemImage:"square.and.arrow.up")}.foregroundStyle(ice)}
    if !error.isEmpty {Text(error).font(.caption).foregroundStyle(.orange)}
    if let shot=studio.current {
     Text("Sahne \(studio.selected+1) · \(timecode(shot.duration))").font(.headline)
     if cues.isEmpty {Button("Metin ekle"){cues=[CaptionCue(start:0,end:1,text:"")]}.buttonStyle(.glass)}
     ForEach($cues,id:\.start){$c in
      VStack(alignment:.leading,spacing:6){
       Text("\(timecode(c.start*shot.duration)) – \(timecode(c.end*shot.duration))").font(.caption.monospacedDigit()).foregroundStyle(ice)
       TextField("Boş bırakırsan silinir",text:$c.text,axis:.vertical).textFieldStyle(.roundedBorder)
      }.panelGlass()
     }
     if !cues.isEmpty {
      Button("Sahne metinlerini kaydet"){
       let cleaned=cues.filter{!$0.text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty}
       let i=studio.selected
       studio.edit{$0.shots[i].dynamicTitles=cleaned;$0.shots[i].title=cleaned.map{$0.text}.joined(separator:" ")}
       dismiss()
      }.buttonStyle(.glassProminent)
     }
    }
   }
  }.onAppear{cues=studio.current?.captions ?? []}
   .fileImporter(isPresented:$importing,allowedContentTypes:[.plainText,UTType(filenameExtension:"srt") ?? .data,UTType(filenameExtension:"vtt") ?? .data]){result in
    if case .success(let file)=result {dismiss();studio.tidyCaptions(file)}
   }
 }
 func share(_ s:Score){
  do{
   let url=URL.temporaryDirectory.appendingPathComponent("AnimeFlow-"+String(UUID().uuidString.prefix(8))+".srt")
   try CaptionText.srt(s.titlesOnTimeline).write(to:url,atomically:true,encoding:.utf8)
   file=url;error=""
  }catch{self.error=error.localizedDescription}
 }
}

struct ShotStrip:View {
 let item:Shot
 let source:Footage
 let effects:Set<Int>
 let progress:Double?
 var body:some View{
  Canvas{ctx,size in
   let w=size.width
   let count=max(1,min(210,Int(w/2.2)))
   let step=w/CGFloat(count)
   let parts=item.curve(effects)
   for i in 0..<count{
    var fraction=(Double(i)+0.5)/Double(count),whereAt=0.0
    for part in parts {
     if fraction<=0 {break}
     whereAt+=min(1,fraction/max(0.00001,part.output))*part.image
     fraction-=part.output
    }
    let level=source.point(item.start+item.length*whereAt).volume
    let h=max(1,min(11,level*11))
    let bar=CGRect(x:CGFloat(i)*step,y:10-h*0.5,width:max(1,step*0.68),height:h)
    ctx.fill(Path(bar),with:.color(item.muted ? .gray.opacity(0.35):ice.opacity(0.86)))
   }
   for cue in item.captions {
    ctx.fill(Path(CGRect(x:w*cue.start,y:0,width:max(1,w*(cue.end-cue.start)),height:2.8)),with:.color(.yellow))
   }
   if let progress {
    let x=min(w-1,max(0,w*progress))
    ctx.fill(Path(CGRect(x:x,y:0,width:1.5,height:size.height)),with:.color(.white))
   }
  }.accessibilityHidden(true)
 }
}
