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
 return try Vault.ingest(url)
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
 @Published var future=[Revision]()
 @Published var settings=SelectionRules()
 @Published var projectName="Yeni kurgu"
 @Published var drafts=[DraftSummary]()
 @Published var savedAt:Date?
 @Published var notice=""
 var projectID=UUID()
 var strongBeats=[Double]()
 var musicLength=0.0
 var sessionFiles=Set<String>()
 var saveTask:Task<Void,Never>?
 var toastTask:Task<Void,Never>?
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
 private var revision:Revision? {
  guard let score else{return nil}
  return Revision(edit:score,reference:model,variants:variants,matching:matching,autoStyle:automatic,selected:selected,target:seconds)
 }
 private func present(_ next:Score,saveOld:Bool,index:Int) throws {
  var nextItem:AVPlayerItem?
  if !next.shots.isEmpty {
   let render=try Engine.make(next,width:540,dimFlashes:dimFlashes)
   let item=AVPlayerItem(asset:render.comp)
   item.videoComposition=render.video;item.audioMix=render.audio
   nextItem=item
  }
  if saveOld,let previous=revision {
   history=Array((history+[previous]).suffix(18))
   future=[]
  }
  pause();output=nil;score=next;settings=next.rules
  observation=nil
  if let ended {NotificationCenter.default.removeObserver(ended)}
  guard let item=nextItem else {
   ended=nil;player.replaceCurrentItem(with:nil)
   selected=0;position=0;return
  }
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
 private func restoreRevision(_ prior:Revision)throws {
  try present(prior.edit,saveOld:false,index:prior.selected)
  musicURL=prior.edit.music;beats=prior.edit.beats;model=prior.reference
  musicLength=prior.edit.musicDuration;strongBeats=prior.edit.accents
  variants=prior.variants;matching=prior.matching;automatic=prior.autoStyle;seconds=prior.target
  saveSoon()
 }
 func undo(){
  guard let prior=history.last,let current=revision else{return}
  do{
   try restoreRevision(prior)
   history.removeLast();future.append(current)
  }catch{message=error.localizedDescription}
 }
 func redo(){
  guard let next=future.last,let current=revision else{return}
  do{
   try restoreRevision(next)
   future.removeLast();history.append(current)
  }catch{message=error.localizedDescription}
 }
 func edit(_ change:(inout Score)->Void){
  guard var s=score else{return}
  change(&s)
  do {
   try present(s,saveOld:true,index:selected)
   if variants.indices.contains(s.variant){variants[s.variant]=s}
   saveSoon()
  }catch{message=error.localizedDescription}
 }
 func reset(){
  guard saveNow() else{return}
  pause();observation=nil
  if let ended {NotificationCenter.default.removeObserver(ended);self.ended=nil}
  player.replaceCurrentItem(with:nil)
  let old=Set(allFiles)
  score=nil;model=nil;variants=[];history=[];future=[];selected=0;tool=0;position=0;matching=nil;output=nil
  musicURL=nil;beats=[];strongBeats=[];musicLength=0;automatic=true
  projectID=UUID();projectName="Yeni kurgu";savedAt=nil;settings=SelectionRules();seconds=30
  sessionFiles=[];refreshDrafts()
  Task.detached(priority:.utility){Vault.cleanUnused(old,protect:[])}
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
   if let cached=Vault.cached(url){return cached}
   let video=try FrameScan.analyze(url,label:label){tick in
    Task{@MainActor in
      guard self.sessionID==currentID,self.job=="Kare analizi" || self.job=="Proje açılıyor" else{return}
      self.pulse=tick;self.progress=tick.fraction
    }
   }
   try Task.checkCancellation()
   Vault.store(video)
   return video
  }
  let value=try await withTaskCancellationHandler(operation:{try await task.value},onCancel:{task.cancel()})
  try Task.checkCancellation()
  return value
 }
 func ingest(_ urls:[URL],as kind:ImportKind)async throws {
  guard let first=urls.first else{return}
  sessionFiles.formUnion(urls.map{$0.lastPathComponent})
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
   let newProject=kind == .clips || score==nil
   var fresh=Score(media:clips,music:musicURL,shots:[])
   fresh.rules=settings
   fresh.beats=beats;fresh.accents=strongBeats;fresh.allBeats=beats;fresh.allAccents=strongBeats
   fresh.musicDuration=musicLength
   if musicURL != nil {fresh.original=0.28}
   if !newProject,let existing=score {fresh=existing;fresh.media=clips}
   try await rebuild(fresh,reference:model,autoStyle:automatic||newProject,replace:newProject,match:nil)
   if newProject {automatic=true}
   matching=nil
  case .music:
   job="Vuruşlar aranıyor"
   let task=Task.detached(priority:.userInitiated){()throws->(AudioProfile,Double) in
    guard let track=AVURLAsset(url:first).tracks(withMediaType:.audio).first,track.timeRange.duration.seconds>0.1 else{throw Issue("Ses kanalı bulunamadı.")}
    return (try AudioPulse.analyze(first),track.timeRange.duration.seconds)
   }
   let found=try await withTaskCancellationHandler(operation:{try await task.value},onCancel:{task.cancel()})
   try Task.checkCancellation()
   if var fresh=score {
    fresh.music=first;fresh.original=0.28;fresh.allBeats=found.0.beats;fresh.allAccents=found.0.accents
    fresh.musicDuration=found.1;fresh.shiftMusic(to:0)
    try await rebuild(fresh,reference:model,autoStyle:automatic,replace:false,match:matching)
   }
   musicURL=first;beats=found.0.beats;strongBeats=found.0.accents;musicLength=found.1
  }
  saveSoon()
 }
 private func rebuild(_ base:Score,reference:Footage?,autoStyle:Bool,replace:Bool,match:SamplePoint?,target:Double?=nil) async throws {
  job="Üç kurgu hazırlanıyor";progress=0;pulse=nil
  let length=target ?? seconds
  let worker=Task.detached(priority:.userInitiated){ () throws -> [Score] in
   let subject=reference ?? base.media.max(by:{a,b in
    let av=a.contrast*0.35+a.energy*0.45+a.color*0.20
    let bv=b.contrast*0.35+b.energy*0.45+b.color*0.20
    return av<bv
   })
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
  strongBeats=original.accents;musicLength=original.musicDuration
  if replace {history=[];future=[]}
  if original.shots.isEmpty {toast("Uygun kare aralığı bulunamadı. Kaynakları inceleyebilirsin.")}
  saveSoon()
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
  guard let active=score,active.variant != i else{return}
  let alt=variants[i].carryingLocks(from:active)
  start("Önizleme hazırlanıyor"){
   let worker=Task.detached(priority:.userInitiated){try DirectorCut.thumbnails(alt)}
   let ready=try await withTaskCancellationHandler(operation:{try await worker.value},onCancel:{worker.cancel()})
   try Task.checkCancellation()
   try self.present(ready,saveOld:true,index:0);self.variants[i]=ready;self.saveSoon()
  }
 }
 func clearMusic(){
  guard var current=score else{musicURL=nil;beats=[];strongBeats=[];musicLength=0;return}
  current.music=nil;current.allBeats=[];current.allAccents=[];current.musicDuration=0;current.shiftMusic(to:0);current.original=1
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
   guard !captions.isEmpty else{throw Issue("Konuşma algılanmadı.")}
   self.edit{$0.applyCaptions(captions)}
  }
 }
 func translate(_ session:TranslationSession)async{
  guard let s=score,!s.shots.allSatisfy({$0.title.isEmpty}) else{message="Önce altyazı oluştur.";translation=nil;return}
  job="Türkçeye çevriliyor";pause()
  defer{job="";translation=nil}
  do{
   var result=s.shots
   for i in result.indices where !result[i].title.isEmpty{
    if result[i].dynamicTitles.isEmpty {
     result[i].title=try await session.translate(result[i].title).targetText
    } else {
     var updated=result[i].dynamicTitles
     for j in updated.indices {updated[j].text=try await session.translate(updated[j].text).targetText}
     result[i].dynamicTitles=updated;result[i].title=updated.map{$0.text}.joined(separator:" ")
    }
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

@MainActor extension Studio {
 var allFiles:Set<String>{
  var files=sessionFiles
  files.formUnion(scans.map{$0.url.lastPathComponent})
  if let musicURL {files.insert(musicURL.lastPathComponent)}
  for old in history+future {
   files.formUnion(old.edit.media.map{$0.url.lastPathComponent})
   if let file=old.reference?.url.lastPathComponent {files.insert(file)}
   if let file=old.edit.music?.lastPathComponent {files.insert(file)}
  }
  return files
 }
 func toast(_ value:String){
  notice=value
  toastTask?.cancel()
  toastTask=Task{try? await Task.sleep(for:.seconds(3));if !Task.isCancelled {notice=""}}
 }
 func refreshDrafts(){
  do{drafts=try Vault.summaries()}catch{message=error.localizedDescription}
 }
 @discardableResult func saveNow()->Bool {
  saveTask?.cancel();saveTask=nil
  guard let score else{return true}
  var all=variants.isEmpty ? [score]:variants
  let i=all.indices.contains(score.variant) ? score.variant:0
  all[i]=score
  let now=Date()
  let clean=projectName.trimmingCharacters(in:.whitespacesAndNewlines)
  let name=clean.isEmpty ? "Yeni kurgu":String(clean.prefix(60))
  let data=Draft(id:projectID,name:name,modified:now,active:i,alternatives:all,clips:score.media.map{$0.url.lastPathComponent},
       reference:model?.url.lastPathComponent,audio:score.music?.lastPathComponent,seconds:seconds,selected:selected,
       fps:fps,locale:locale,automatic:automatic)
  do{
   try Vault.write(data);savedAt=now;return true
  }catch{message="Proje kaydedilemedi. "+error.localizedDescription;return false}
 }
 func saveSoon(){
  saveTask?.cancel()
  saveTask=Task{
   try? await Task.sleep(for:.milliseconds(330))
   guard !Task.isCancelled else{return}
   saveNow()
  }
 }
 func loadDraft(_ id:UUID) {
  if score != nil && !saveNow() {return}
  start("Proje açılıyor"){
   let data=try Vault.read(id)
   var media=[Footage]()
   let total=data.clips.count
   for (i,file) in data.clips.enumerated() {
    try Task.checkCancellation()
    let clip=try await self.scan(Vault.asset(file),label:"Klip \(i+1) / \(total)")
    media.append(clip)
    self.progress=Double(i+1)/Double(total)
   }
   var ref:Footage?
   if let name=data.reference {ref=try await self.scan(Vault.asset(name),label:"Referans")}
   let music=try data.audio.map{try Vault.asset($0)}
   let source=media
   let worker=Task.detached(priority:.userInitiated){()throws->[Score] in
    var alternatives=data.alternatives
    for i in alternatives.indices {
     try Task.checkCancellation()
     alternatives[i].media=source;alternatives[i].music=music
     let item=alternatives[i]
     for take in item.shots where take.start+take.length>source[take.source].length+0.002 {throw Issue("Kaynak videonun süresi değişmiş.")}
     alternatives[i].review=try SceneFilter.inspect(source,rules:item.rules,forbidden:item.blocked)
    }
    alternatives[data.active]=try DirectorCut.thumbnails(alternatives[data.active])
    return alternatives
   }
   let plans=try await withTaskCancellationHandler(operation:{try await worker.value},onCancel:{worker.cancel()})
   try Task.checkCancellation()
   let active=plans[data.active]
   let previous=self.allFiles
   try self.present(active,saveOld:false,index:data.selected)
   self.projectID=data.id;self.projectName=data.name;self.savedAt=data.modified
   self.sessionFiles=data.fileNames;self.musicURL=music;self.model=ref;self.variants=plans
   self.beats=active.beats;self.strongBeats=active.accents;self.musicLength=active.musicDuration
   self.history=[];self.future=[];self.matching=nil;self.automatic=data.automatic
   self.seconds=data.seconds;self.fps=data.fps;self.locale=data.locale;self.tool=0
   self.toast("Proje açıldı")
   let keep=self.allFiles
   Task.detached(priority:.utility){Vault.cleanUnused(previous,protect:keep)}
  }
 }
 func duplicateDraft() {
  guard score != nil,saveNow() else{return}
  let old=projectID, name=projectName
  projectID=UUID();projectName=String(name.prefix(48))+" · Kopya"
  guard saveNow() else {projectID=old;projectName=name;return}
  refreshDrafts();toast("Ayrı bir kopya kaydedildi")
 }
 func removeDraft(_ id:UUID){
  guard id != projectID || score==nil else {message="Önce açık projeyi kapat.";return}
  do{try Vault.discard(id,protect:allFiles);refreshDrafts()}catch{message=error.localizedDescription}
 }
 func customize(_ rules:SelectionRules){
  guard var input=score else{settings=rules;return}
  input.rules=rules
  start("Sahneler seçiliyor"){
   try await self.rebuild(input,reference:self.model,autoStyle:self.automatic,replace:false,match:self.matching)
  }
 }
 func updateMusicStart(_ startTime:Double) {
  guard var input=score,input.music != nil else{return}
  input.shiftMusic(to:startTime)
  start("Vuruşlar eşleştiriliyor"){
   try await self.rebuild(input,reference:self.model,autoStyle:self.automatic,replace:false,match:self.matching)
  }
 }
 func togglePin(){
  guard let item=current else{return}
  let i=selected
  edit{$0.shots[i].pinned.toggle()}
  toast(item.pinned ? "Sahne kilidi açıldı":"Sonraki otomatik kurguda bu sahne korunacak")
 }
 func replaceShot(){
  guard var input=score,let old=current,!old.pinned else{return}
  let i=selected,match=matching
  start("Başka bir sahne aranıyor"){
   let source=input
   let task=Task.detached(priority:.userInitiated){()throws->Score in
    var result=source
    result.shots[i]=try HighlightBank(source,match:match).replacement(source,at:i)
    return try DirectorCut.thumbnails(result)
   }
   input=try await withTaskCancellationHandler(operation:{try await task.value},onCancel:{task.cancel()})
   try Task.checkCancellation()
   try self.present(input,saveOld:true,index:i)
   if self.variants.indices.contains(input.variant) {self.variants[input.variant]=input}
   self.tool=3;self.saveSoon();self.toast("Diğer sahnelerin zamanları korundu")
  }
 }
 func changeRegion(_ piece:Piece?,keep:Bool=false,clear:Bool=false){
  guard var base=score else{return}
  if clear {base.blocked=[]}
  else if let p=piece,base.media.indices.contains(p.source),p.length>=0.12,p.start>=0,p.end<=base.media[p.source].length+0.0001 {
   if keep {
    let clip=base.media[p.source]
    if base.shots.contains(where:{$0.pinned && $0.region.intersects(p)}) {
     message="Seçtiğin aralık kilitli bir sahneyle çakışıyor.";return
    }
    base.blocked=base.blocked.flatMap{$0.minus(p)}
    var shot=Shot(source:p.source,start:p.start,length:p.length,focus:clip.point(p.start).x,pan:clip.point(p.end).x)
    shot.pinned=true;shot.explanation="Sen seçtin";shot.noRetime=true
    base.shots.insert(shot,at:min(selected+1,base.shots.count))
   } else {
    if base.shots.contains(where:{$0.pinned && $0.region.intersects(p)}) {
     message="Önce bu aralıkla çakışan sahnenin kilidini aç.";return
    }
    base.blocked.append(p)
   }
  } else {message="En az 0,12 saniyelik geçerli bir aralık seç.";return}
  start("Kaynaklar güncelleniyor"){
   try await self.rebuild(base,reference:self.model,autoStyle:self.automatic,replace:false,match:self.matching)
   self.toast(clear ? "Dışlamalar kaldırıldı":(keep ? "Seçtiğin bölüm sabitlendi":"Bu bölüm artık seçilmeyecek"))
  }
 }
 func split(){
  guard let s=score,let item=current else{return}
  let i=selected
  let u=(position-s.shots.prefix(i).reduce(0){$0+$1.duration})/item.duration
  guard let a=item.portion(0,u,fx:s.fx),let b=item.portion(u,1,fx:s.fx) else {
   toast("İmleci sahnenin ortasına getir");return
  }
  var fresh=s
  fresh.shots.replaceSubrange(i...i,with:[a,b])
  commitTrim(fresh,select:i+1)
 }
 func commitTrim(_ input:Score,select i:Int) {
  start("Zaman çizelgesi güncelleniyor"){
   let task=Task.detached(priority:.userInitiated){try DirectorCut.thumbnails(input)}
   let result=try await withTaskCancellationHandler(operation:{try await task.value},onCancel:{task.cancel()})
   try Task.checkCancellation()
   try self.present(result,saveOld:true,index:i)
   if self.variants.indices.contains(result.variant) {self.variants[result.variant]=result}
   self.saveSoon()
  }
 }
 func tidyCaptions(_ file:URL){
  guard let input=score else{return}
  let did=file.startAccessingSecurityScopedResource()
  defer{if did{file.stopAccessingSecurityScopedResource()}}
  do{
   guard let bytes=try file.resourceValues(forKeys:[.fileSizeKey]).fileSize,bytes<=2_000_000 else{throw Issue("Altyazı dosyası en fazla 2 MB olmalı.")}
   let data=try Data(contentsOf:file)
   guard let raw=String(data:data,encoding:.utf8) ?? String(data:data,encoding:.utf16) else {throw Issue("UTF-8 veya UTF-16 dosyası seç.")}
   let cues=try CaptionText.parse(raw,limit:input.total)
   edit{$0.applyCaptions(cues)}
   toast("\(cues.count) altyazı içe aktarıldı")
  }catch{message=error.localizedDescription}
 }
}
