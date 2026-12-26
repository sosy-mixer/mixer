import SwiftUI
import Foundation
import AVFoundation
import UIKit

struct MotionStrip:View {
 let frames:[SamplePoint]
 let cursor:Int
 var body:some View {
  Canvas { context,size in
   guard !frames.isEmpty else{return}
   let n=min(frames.count,max(1,Int(size.width/2.5)))
   let width=size.width/CGFloat(n)
   let middle=size.height/2
   for i in 0..<n {
    let a=i*frames.count/n,b=(i+1)*frames.count/n
    var height=0.0,cut=false
    for j in a..<b {
     let f=frames[j]
     height=max(height,f.m.energy);if f.cut {cut=true}
    }
    let half:CGFloat=2+CGFloat(height)*middle*0.86
    let rect=CGRect(x:CGFloat(i)*width,y:middle-half,width:max(1,width*0.61),height:half*2)
    let tint:Color=cut ? .orange:(a<=cursor ? rose:ice.opacity(0.46))
    context.fill(Path(roundedRect:rect,cornerRadius:0.9),with:.color(tint))
   }
   let x=size.width*CGFloat(cursor)/CGFloat(max(1,frames.count-1))
   context.fill(Path(CGRect(x:x,y:0,width:1.5,height:size.height)),with:.color(.white))
  }
 }
}

enum AnalysisFile {
 static func csv(_ a:Footage)throws->URL {
  let dest=FileManager.default.temporaryDirectory.appendingPathComponent("AnimeFlow-"+UUID().uuidString+".csv")
  let header="frame,pts_seconds,luma,contrast,saturation,warmth,motion,sharpness,highlights,camera_x,camera_y,zoom,cut_candidate,cut,flash,subject_x,subject_y,text_y,saliency_ok,text_detector_ok,audio_level,visual_quality,activity\n"
  try Data(header.utf8).write(to:dest,options:.atomic)
  let handle=try FileHandle(forWritingTo:dest)
  defer{try? handle.close()}
  try handle.seekToEnd()
  var text=""
  for (i,f) in a.points.enumerated(){
   let m=f.m
   let vals:[Double]=[a.origin+f.t,m.luma,m.contrast,m.saturation,m.warmth,m.energy,m.sharpness,m.highlights,m.dx,m.dy,m.zoom]
   let numbers=vals.map{String($0)}.joined(separator:",")
   let y=f.textY.map{String($0)} ?? ""
   text+="\(i+1),\(numbers),\(m.cut),\(f.cut ? 1:0),\(m.flash),\(f.x),\(f.y),\(y),\(f.saliencyOK),\(f.textOK),\(f.volume),\(f.quality),\(f.activity)\n"
   if i%512==511 {try Task.checkCancellation();try handle.write(contentsOf:Data(text.utf8));text=""}
  }
  if !text.isEmpty{try handle.write(contentsOf:Data(text.utf8))}
  return dest
 }
}

struct AnalysisReport:View {
 @ObservedObject var studio:Studio
 @Environment(\.dismiss) private var dismiss
 @State private var sourceIndex=0
 @State private var index=0
 @State private var picture:UIImage?
 @State private var csv:URL?
 @State private var busy=false
 @State private var problem=""
 var body:some View {
  NavigationStack {
   let items=studio.scans
   ScrollView{
    VStack(alignment:.leading,spacing:17){
     ScrollView(.horizontal,showsIndicators:false){
      HStack{
       ForEach(items.indices,id:\.self){i in
        let ref=studio.model != nil
        Button{
         sourceIndex=i;index=0;csv=nil;picture=nil;problem=""
        }label:{
         Text(i==0 && ref ? "Referans":"Klip \(i+(ref ? 0:1))")
          .font(.subheadline.bold()).padding(.horizontal,15).frame(height:37)
          .background(sourceIndex==i ? rose:Color.white.opacity(0.09),in:Capsule())
        }.disabled(busy)
       }
      }
     }
     if items.indices.contains(sourceIndex) {detail(items[sourceIndex])}
    }.padding(.horizontal,18).padding(.bottom,24)
   }
   .navigationTitle("Kare analizi").navigationBarTitleDisplayMode(.inline)
   .toolbar{Button("Bitti"){dismiss()}}
  }.preferredColorScheme(.dark).tint(.white)
 }
 @ViewBuilder func detail(_ a:Footage)->some View{
  let pos=max(0,min(index,a.count-1))
  let f=a.points[pos]
  VStack(alignment:.leading,spacing:9) {
   HStack{Image(systemName:"checkmark.seal.fill").foregroundStyle(.mint)
    Text("\(a.count) / \(a.expected) kare").bold().monospacedDigit();Spacer()
    Text(String(format:"%.2f sn",a.length)).font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
   }
   MotionStrip(frames:a.points,cursor:pos).frame(height:56).accessibilityLabel("Karelerin hareket yoğunluğu")
   HStack{
    Button{index=max(0,pos-1)}label:{Image(systemName:"backward.frame.fill").frame(width:34,height:38)}.disabled(pos==0)
    Slider(value:Binding(get:{Double(pos)},set:{index=Int($0.rounded())}),in:0...Double(max(1,a.count-1)),step:1).tint(rose).disabled(a.count<2)
    Button{index=min(a.count-1,pos+1)}label:{Image(systemName:"forward.frame.fill").frame(width:34,height:38)}.disabled(pos+1>=a.count)
   }
   HStack{
    Text("Kare \(pos+1)")
    Spacer()
    if f.cut {Text("Kesim").foregroundStyle(.orange)}
    else if f.m.flash != 0 {Text("Flaş").foregroundStyle(.yellow)}
    Spacer()
    Text(String(format:"%.4f sn",f.t))
   }.font(.caption.monospaced())
  }.padding(16).glassEffect(.regular,in:.rect(cornerRadius:22))
  HStack(alignment:.center,spacing:18){
   ZStack{
    Color.black
    if let picture { Image(uiImage:picture).resizable().scaledToFit() }
    else { Image(systemName:"film").foregroundStyle(.secondary) }
   }.frame(width:118,height:166).clipShape(RoundedRectangle(cornerRadius:15))
    .task(id:"\(sourceIndex)-\(pos)"){
     picture=nil
     do{
      try await Task.sleep(for:.milliseconds(60))
      let gen=AVAssetImageGenerator(asset:AVURLAsset(url:a.url))
      gen.appliesPreferredTrackTransform=true;gen.maximumSize=CGSize(width:380,height:485)
      gen.requestedTimeToleranceBefore = .zero;gen.requestedTimeToleranceAfter = .zero
      let time=CMTime(seconds:a.origin+f.t,preferredTimescale:600000)
      let (cg,_)=try await gen.image(at:time)
      if !Task.isCancelled {picture=UIImage(cgImage:cg)}
     }catch{}
    }
   VStack(spacing:9) {
    metric("Hareket",f.m.energy)
    metric("Işık",f.m.luma)
    metric("Kontrast",f.m.contrast)
    metric("Doygunluk",f.m.saturation)
    metric("Keskinlik",f.m.sharpness)
    HStack{Text("Yaklaşma");Spacer();Text(String(format:"%+.1f%%",f.m.zoom*100))}
     .font(.caption.monospacedDigit())
   }
  }
  let slot=sourceIndex-(studio.model==nil ? 0:1)
  if let score=studio.score,slot>=0 {
   VStack(alignment:.leading,spacing:10){
    if let chosen=score.shots.first(where:{$0.source==slot && $0.start<=f.t && f.t<$0.region.end}){
     Label(chosen.explanation,systemImage:chosen.pinned ? "lock.fill":"checkmark.circle.fill").foregroundStyle(.mint)
    }else if let reason=score.review.reason(slot,f.t){
     Label(reason.rawValue,systemImage:"minus.circle.fill").foregroundStyle(rose)
    }else {Label("Uygun yedek sahne",systemImage:"film").foregroundStyle(ice)}
    metric("Ses seviyesi",f.volume)
    metric("Görüntü kalitesi",f.quality)
    metric("Seçim puanı",f.importance(score.rules,studio.matching))
   }.font(.subheadline.bold()).panelGlass()
  }
  VStack(spacing:12){
   stat("Kesimler",a.cuts.count)
   stat("Vuruşlar",a.beats.count)
   stat("Ritimle eşleşen kesimler",a.beatMatches)
   stat("Işık patlamaları",a.flashes)
   stat("Sarsıntı işaretleri",a.shakes)
   stat("Yaklaşma olan kareler",a.zooms)
   stat("Bulanıklık işareti",a.blur)
   stat("Parlama işareti",a.glow)
   stat("Yazı bulunan kareler",a.detectedText)
   stat("Vision · odak analizi",a.visionFrames)
   stat("Vision · yazı analizi",a.textFrames)
  }.font(.subheadline).padding(16).glassEffect(.regular,in:.rect(cornerRadius:22))
  Text("Zaman damgaları kaynak videodan okunur. Hareket, efektler ve odak noktaları görüntüden tahmin edilir. Vision bir kareyi işleyemezse piksel analizi ve hareket merkezi kullanılır.").font(.caption).foregroundStyle(.secondary)
  if let csv {
   ShareLink(item:csv){Label("Kare raporunu paylaş",systemImage:"square.and.arrow.up")}.buttonStyle(.glassProminent)
  }else{
   Button{
    busy=true
    Task{
     defer{busy=false}
     do{csv=try await Task.detached(priority:.userInitiated){try AnalysisFile.csv(a)}.value}
     catch{problem=error.localizedDescription}
    }
   }label:{Label(busy ? "Hazırlanıyor…":"CSV raporu oluştur",systemImage:"tablecells")}.buttonStyle(.glass).disabled(busy)
  }
  if !problem.isEmpty{Text(problem).font(.footnote).foregroundStyle(rose)}
 }
 func metric(_ name:String,_ n:Double)->some View{
  HStack{Text(name);Spacer();Text("\(Int(n*100))%").foregroundStyle(ice)}.font(.caption.monospacedDigit())
 }
 func stat(_ text:String,_ n:Int)->some View{
  HStack{Text(text);Spacer();Text("\(n)").monospacedDigit().foregroundStyle(ice)}
 }
}
