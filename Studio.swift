import SwiftUI
import Combine
import CoreTransferable
import AVFoundation
import AVFAudio
import ActivityKit
import PhotosUI
import UniformTypeIdentifiers
import Translation

struct Movie:Transferable{
 let url:URL
 static var transferRepresentation:some TransferRepresentation{
  FileRepresentation(importedContentType:.movie){file in Movie(url:try copyIn(file.file))}
 }
}
func copyIn(_ url:URL)throws->URL{
 let didAccess=url.startAccessingSecurityScopedResource()
 defer{if didAccess{url.stopAccessingSecurityScopedResource()}}
 let dest=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension(url.pathExtension)
 try FileManager.default.copyItem(at:url,to:dest)
 return dest
}

enum ImportKind: String, Identifiable {
 case clips, more, example, music
 var id:String {rawValue}
 var many:Bool {self == .clips || self == .more}
}

struct Revision {
 let edit:Score
 let reference:Footage?
 let variants:[Score]
 let matching:SamplePoint?
 let autoStyle:Bool
 let selected:Int
 let target:Double
}
@MainActor final class Studio:ObservableObject{
 @Published var score:Score?
 @Published var model:Footage?
 @Published var musicURL:URL?
 @Published var beats=[Double]()
 @Published var variants=[Score]()
 @Published var matching:SamplePoint?
 @Published var pulse:ScanPulse?
 @Published var selected=0
 @Published var tool=0
 @Published var seconds=30.0
 @Published var position=0.0
 @Published var playing=false
 @Published var message=""
 @Published var job=""
 @Published var progress=0.0
 @Published var output:URL?
 @Published var history=[Revision]()
 @Published var locale="ja-JP"
 @Published var chat=["İlk sahneyi karart, vuruşta yaklaş veya sonu döngüye bağla."]
 @Published var translation:TranslationSession.Configuration?
 @Published var fps=30
 @Published var automatic=true
 var dimFlashes=false
 let player=AVPlayer()
 let voice=Voice()
 var exporter:AVAssetExportSession?
 var work:Task<Void,Never>?
 var seekToken:Any?
 private var observation:NSKeyValueObservation?
 private var ended:Any?
 private var sessionID=UUID()
 var total:Double{score?.total ?? 0}
 var current:Shot?{guard let s=score,s.shots.indices.contains(selected) else{return nil};return s.shots[selected]}
 var available:Double {guard let s=score,let x=current else{return 0};return s.media[x.source].length-x.start}
 var scans:[Footage] { (model.map{[$0]} ?? []) + (score?.media ?? []) }
 var frameCount:Int {scans.reduce(0){$0+$1.count}}
 init(){
  seekToken=player.addPeriodicTimeObserver(forInterval:mediaTime(0.07),queue:.main){[weak self] time in
   Task{@MainActor in
    guard let self,self.playing,time.seconds.isFinite else{return}
    self.position=time.seconds
    if let s=self.score {
     var bound=0.0
     for (i,shot) in s.shots.enumerated() {
      bound+=shot.duration
      if self.position<bound {if self.selected != i {self.selected=i};break}
     }
    }
    if self.position>=self.total-0.04 {self.pause()}
   }
  }
  try? AVAudioSession.sharedInstance().setCategory(.playback,mode:.moviePlayback)
 }
 func pause(){player.pause();playing=false}
 func play(){
  if playing{pause();return}
  if position>=total-0.12{seek(0)}
  playing=true;player.play()
 }
 func seek(_ t:Double){
  position=max(0,min(t,total))
  if let score {
   var end=0.0
   for (i,shot) in score.shots.enumerated(){
    end+=shot.duration
    if position<end || i==score.shots.count-1 {selected=i;break}
   }
  }
  player.seek(to:mediaTime(position),toleranceBefore:.zero,toleranceAfter:.zero)
 }
 func select(_ index:Int){
  guard let s=score,s.shots.indices.contains(index) else{return}
  selected=index;pause();seek(s.shots.prefix(index).reduce(0){$0+$1.duration}+0.01)
 }
 private func present(_ next:Score,saveOld:Bool,index:Int) throws {
  let render=try Engine.make(next,width:540,dimFlashes:dimFlashes)
  let item=AVPlayerItem(asset:render.comp)
  item.videoComposition=render.video;item.audioMix=render.audio
  if saveOld,let old=score {
   let previous=Revision(edit:old,reference:model,variants:variants,matching:matching,autoStyle:automatic,selected:selected,target:seconds)
   history=Array((history+[previous]).suffix(12))
  }
  pause();output=nil;score=next
  observation=nil
  if let ended {NotificationCenter.default.removeObserver(ended)}
  player.replaceCurrentItem(with:item)
  observation=item.observe(\.status,options:[.new,.initial]){[weak self] item,_ in
   guard item.status == .failed else{return}
   Task{@MainActor in
    guard let self,self.player.currentItem === item else{return}
    self.pause()
    self.message=item.error?.localizedDescription ?? "Önizleme açılamadı."
   }
  }
  ended=NotificationCenter.default.addObserver(forName:AVPlayerItem.didPlayToEndTimeNotification,object:item,queue:.main){[weak self] _ in
   Task{@MainActor in
    guard let self,self.player.currentItem === item else{return}
    self.pause();self.position=self.total
   }
  }
  select(min(max(0,index),next.shots.count-1))
 }
 func updateFlashSetting(_ value:Bool){
  guard dimFlashes != value else{return}
  dimFlashes=value
  if let score,job.isEmpty {
   do{try present(score,saveOld:false,index:selected)}catch{message=error.localizedDescription}
  }
 }
 func undo(){
  guard let prior=history.last else{return}
  do{
   try present(prior.edit,saveOld:false,index:prior.selected)
   history.removeLast()
   musicURL=prior.edit.music;beats=prior.edit.beats;model=prior.reference
   variants=prior.variants;matching=prior.matching;automatic=prior.autoStyle;seconds=prior.target
  }catch{message=error.localizedDescription}
 }
 func edit(_ change:(inout Score)->Void){
  guard var s=score else{return}
  change(&s)
  do {
   try present(s,saveOld:true,index:selected)
   if variants.indices.contains(s.variant){variants[s.variant]=s}
  }catch{message=error.localizedDescription}
 }
 func reset(){
  pause();observation=nil
  if let ended {NotificationCenter.default.removeObserver(ended);self.ended=nil}
  player.replaceCurrentItem(with:nil)
  var urls=Set(scans.map{$0.url}+[musicURL].compactMap{$0})
  for old in history {
   urls.formUnion(old.edit.media.map{$0.url})
   if let u=old.edit.music {urls.insert(u)}
   if let u=old.reference?.url {urls.insert(u)}
  }
  for u in urls where u.deletingLastPathComponent().standardizedFileURL==FileManager.default.temporaryDirectory.standardizedFileURL {
   try? FileManager.default.removeItem(at:u)
  }
  score=nil;model=nil;variants=[];history=[];selected=0;tool=0;position=0;matching=nil;output=nil;musicURL=nil;beats=[];automatic=true
 }
 func cancel(){
  work?.cancel();exporter?.cancelExport();voice.task?.cancel()
 }
 func start(_ name:String,_ action:@escaping @MainActor () async throws->Void){
  guard job.isEmpty else{return}
  pause();progress=0;job=name;sessionID=UUID()
  work=Task{
   defer{job="";exporter=nil;pulse=nil;work=nil;sessionID=UUID()}
   do{try await action()}catch{if !Task.isCancelled && !(error is CancellationError){message=error.localizedDescription}}
  }
 }
 func scan(_ url:URL,label:String) async throws -> Footage {
  let currentID=sessionID
  let task=Task.detached(priority:.userInitiated){
   try FrameScan.analyze(url,label:label){tick in
    Task{@MainActor in
      guard self.sessionID==currentID,self.job=="Kare analizi" else{return}
      self.pulse=tick;self.progress=tick.fraction
    }
   }
  }
  let value=try await withTaskCancellationHandler(operation:{try await task.value},onCancel:{task.cancel()})
  try Task.checkCancellation()
  return value
 }
 func ingest(_ urls:[URL],as kind:ImportKind)async throws {
  guard let first=urls.first else{return}
  switch kind{
  case .example:
   job="Kare analizi"
   let ref=try await scan(first,label:"Referans")
   if let current=score {
    try await rebuild(current,reference:ref,autoStyle:true,replace:false,match:nil)
   }
   model=ref;automatic=true;matching=nil
  case .clips,.more:
   job="Kare analizi"
   var clips=(kind == .more ? score?.media:nil) ?? []
   for (i,url) in urls.enumerated(){
    progress=0
    let label="Klip \(i+1) / \(urls.count)"
    let video=try await scan(url,label:label)
    clips.append(video)
   }
   var fresh=Score(media:clips,music:musicURL,shots:[])
   fresh.beats=beats
   if musicURL != nil {fresh.original=0.20}
   let newProject=kind == .clips || score==nil
   if !newProject,let existing=score {
    fresh.look=existing.look;fresh.strength=existing.strength;fresh.original=existing.original;fresh.backing=existing.backing
   }
   try await rebuild(fresh,reference:model,autoStyle:automatic||newProject,replace:newProject,match:nil)
   if newProject {automatic=true}
   matching=nil
  case .music:
   job="Vuruşlar aranıyor"
   let task=Task.detached(priority:.userInitiated){try AudioPulse.detect(first)}
   let found=try await withTaskCancellationHandler(operation:{try await task.value},onCancel:{task.cancel()})
   try Task.checkCancellation()
   guard !AVURLAsset(url:first).tracks(withMediaType:.audio).isEmpty else{throw Issue("Ses kanalı bulunamadı.")}
   if var fresh=score {
    fresh.music=first;fresh.original=0.20;fresh.beats=found
    try await rebuild(fresh,reference:model,autoStyle:automatic,replace:false,match:matching)
   }
   musicURL=first;beats=found
  }
 }
 private func rebuild(_ base:Score,reference:Footage?,autoStyle:Bool,replace:Bool,match:SamplePoint?,target:Double?=nil) async throws {
  job="Üç kurgu hazırlanıyor";progress=0;pulse=nil
  let length=target ?? seconds
  let worker=Task.detached(priority:.userInitiated){ () throws -> [Score] in
   let subject=reference ?? base.media.max(by:{$0.length<$1.length})
   let look=autoStyle ? (subject.map{DirectorCut.bestLook($0)} ?? 1):base.look
   var options=try DirectorCut.options(base,seconds:length,look:look,reference:reference,match:match)
   options[0]=try DirectorCut.thumbnails(options[0])
   return options
  }
  let choices=try await withTaskCancellationHandler(operation:{try await worker.value},onCancel:{worker.cancel()})
  try Task.checkCancellation()
  guard let original=choices.first else{throw Issue("Kurgu oluşturulamadı.")}
  try present(original,saveOld:!replace,index:0)
  variants=choices;tool=0;automatic=autoStyle;model=reference
  matching=match;musicURL=original.music;beats=original.beats;seconds=length
  if replace {history=[]}
 }
 func rebuildNow(look:Int?=nil,target:Double?=nil,auto:Bool?=nil){
  guard var s=score else{return}
  if let look {s.look=look}
  let autoStyle=auto ?? (look==nil && automatic)
  start("Kurgu hazırlanıyor"){
   try await self.rebuild(s,reference:self.model,autoStyle:autoStyle,replace:false,match:self.matching,target:target)
  }
 }
 func choose(_ i:Int) {
  guard variants.indices.contains(i) else{return}
  let alt=variants[i]
  start("Önizleme hazırlanıyor"){
   let worker=Task.detached(priority:.userInitiated){try DirectorCut.thumbnails(alt)}
   let ready=try await withTaskCancellationHandler(operation:{try await worker.value},onCancel:{worker.cancel()})
   try Task.checkCancellation()
   try self.present(ready,saveOld:true,index:0);self.variants[i]=ready
  }
 }
 func clearMusic(){
  guard var current=score else{musicURL=nil;beats=[];return}
  current.music=nil;current.beats=[];current.original=1
  start("Müzik kaldırılıyor"){
   try await self.rebuild(current,reference:self.model,autoStyle:self.automatic,replace:false,match:self.matching)
  }
 }
 func clearModel(){
  guard let s=score else{model=nil;matching=nil;return}
  start("Referans kaldırılıyor"){
   try await self.rebuild(s,reference:nil,autoStyle:self.automatic,replace:false,match:nil)
  }
 }
 func findSimilar(){
  if let x=current,let s=score {
   let sample=matching==nil ? s.media[x.source].point(x.start+x.length*0.25):nil
   start("Sahneler eşleştiriliyor"){
    try await self.rebuild(s,reference:self.model,autoStyle:self.automatic,replace:false,match:sample)
   }
  }
 }
 func subtitles(){
  guard let score else{return}
  start("Konuşmalar çözülüyor"){
   let captions=try await self.voice.recognize(score,self.locale)
   try Task.checkCancellation()
   guard captions.contains(where:{!$0.isEmpty}) else{throw Issue("Konuşma algılanmadı.")}
   self.edit{s in for i in s.shots.indices{s.shots[i].title=captions[i]}}
  }
 }
 func translate(_ session:TranslationSession)async{
  guard let s=score,!s.shots.allSatisfy({$0.title.isEmpty}) else{message="Önce altyazı oluştur.";translation=nil;return}
  job="Türkçeye çevriliyor";pause()
  defer{job="";translation=nil}
  do{
   var result=s.shots
   for i in result.indices where !result[i].title.isEmpty{
    let response=try await session.translate(result[i].title)
    result[i].title=response.targetText
   }
   edit{$0.shots=result}
  }catch{message=error.localizedDescription}
 }
 func ask(_ prompt:String){
  chat.append(prompt)
  start("Kurgu hazırlanıyor"){
   guard let advice=await Director.plan(prompt) else{self.chat.append("Örneğin “Manga yap ve yavaşlat” yazabilirsin.");return}
   try Task.checkCancellation()
   self.edit{s in
    if let i=advice.style,looks.indices.contains(i){s.look=i;s.fx=Set(defaultsFX[i])}
    if let speed=advice.speed{for j in s.shots.indices{s.shots[j].rate=min(2,max(0.4,speed))}}
    if let strength=advice.strength{s.strength=min(1,max(0,strength))}
    if let dark=advice.darkenFirst,!s.shots.isEmpty{s.shots[0].dim=dark}
    if let loop=advice.loop{s.loop=loop}
    if let zoom=advice.zoomDrop,!s.shots.isEmpty {
     let target=s.beats.first(where:{$0>min(4,s.total*0.28)}) ?? s.total*0.4
     var best=0,at=0.0,dist=Double.infinity
     for j in s.shots.indices {if abs(at-target)<dist{dist=abs(at-target);best=j};at+=s.shots[j].duration}
     s.shots[best].zoom=zoom
    }
    if let fx=advice.fx{s.fx.formUnion(fx.filter{effects.indices.contains($0)})}
   }
   if !self.message.isEmpty {return}
   if let style=advice.style,looks.indices.contains(style){self.automatic=false}
   self.chat.append("Önizlemeyi güncelledim. Geri al düğmesiyle önceki kurguya dönebilirsin.")
  }
 }
 func export(_ width:Int){
  guard let score else{return}
  start("Video işleniyor"){
   let frames=self.fps
   let render=try Engine.make(score,width:width,fps:frames,dimFlashes:self.dimFlashes)
   let url=URL.documentsDirectory.appendingPathComponent("AnimeFlow-"+String(UUID().uuidString.prefix(8))+".mp4")
   let preset=width==2160 ? AVAssetExportPresetHEVCHighestQuality:AVAssetExportPresetHighestQuality
   guard let session=AVAssetExportSession(asset:render.comp,presetName:preset) else{throw Issue("Dışa aktarma başlatılamadı.")}
   self.exporter=session
   session.videoComposition=render.video;session.audioMix=render.audio;session.shouldOptimizeForNetworkUse=true
   let content=ActivityContent(state:BuildPulse.ContentState(status:"0%"),staleDate:nil)
   let activity=try? Activity<BuildPulse>.request(attributes:BuildPulse(name:looks[score.look]),content:content,pushType:nil)
   let ticker=Task{
    while !Task.isCancelled{
     self.progress=Double(session.progress)
     let status="\(Int(session.progress*100))%"
     await activity?.update(ActivityContent(state:BuildPulse.ContentState(status:status),staleDate:nil))
     try? await Task.sleep(for:.milliseconds(550))
    }
   }
   defer{ticker.cancel();Task{await activity?.end(nil,dismissalPolicy:.immediate)}}
   do {
    try await session.export(to:url,as:.mp4)
   } catch {
    try? FileManager.default.removeItem(at:url)
    throw error
   }
   try Task.checkCancellation()
   let asset=AVURLAsset(url:url)
   let tracks=try await asset.loadTracks(withMediaType:.video)
   guard let track=tracks.first else{throw Issue("Video kanalı yok.")}
   let size=try await track.load(.naturalSize)
   let rate=try await track.load(.nominalFrameRate)
   let duration=try await asset.load(.duration)
   guard Int(size.width.rounded())==width,Int(size.height.rounded())==width*16/9,
         abs(duration.seconds-score.total)<0.18,rate>=Float(frames)*0.95 else{
    try? FileManager.default.removeItem(at:url)
    throw Issue("Çıktı istenen çözünürlüğe, kare hızına veya süreye ulaşmadı. 1080p ve 30 FPS ile tekrar dene.")
   }
   self.output=url
  }
 }
}
