import SwiftUI
import AVFoundation
import UniformTypeIdentifiers
import PhotosUI
import Photos
import ActivityKit

func L(_ tr:String,_ en:String)->String {
    let language=UserDefaults.standard.string(forKey:"language") ?? (Locale.preferredLanguages.first?.hasPrefix("tr")==true ? "tr":"en")
    return language=="tr" ? tr:en
}
@MainActor func feedback(_ strength:UIImpactFeedbackGenerator.FeedbackStyle = .light){
    if (UserDefaults.standard.object(forKey:"haptics") as? Bool) ?? true {
        UIImpactFeedbackGenerator(style:strength).impactOccurred()
    }
}
func clock(_ seconds:Double)->String {
    let t=Int(max(0,min(1_000_000,seconds)))
    return t>=3600 ? String(format:"%d:%02d:%02d",t/3600,t/60%60,t%60):String(format:"%02d:%02d",t/60,t%60)
}
func code(_ f:Int,_ fps:Int)->String {clock(Double(f)/Double(fps))+String(format:".%02d",f%fps)}
func memory(_ bytes:Int64)->String {ByteCountFormatter.string(fromByteCount:bytes,countStyle:.file)}
func number(_ v:Double,_ digits:Int=2)->String {String(format:"%.*f",digits,v)}

enum Tray:String,Identifiable,CaseIterable {
    case create,projects,settings,templates,media,assistant,export,versions,project,canvas,cut,move,motion,speed,fx,color,mask,join,audio,text,captions,beats,analysis,profile,enhance,tracking,details
    var id:String{rawValue}
}
struct Notice:Identifiable {var id=UUID();var text:String}
struct ProgressInfo {
    var label:String
    var fraction:Double?
    var detail=""
    var canCancel=true
}
typealias ProgressSink = @Sendable (Double?,String)->Void
struct CopiedTrack {
    let key:String
    let keys:[Key]
    let value:Double
}
@MainActor final class Studio:ObservableObject {
    let depot=Depot.device
    let player=Transport()
    @Published var active=false
    @Published var project=MovieProject(name:"")
    @Published var cards=[Summary]()
    @Published var tray:Tray?
    @Published var message:Notice?
    @Published var busy:ProgressInfo?
    @Published var selection=Set<UUID>()
    @Published var focus:UUID?
    @Published var multiple=false
    @Published var scans=[UUID:Footage]()
    @Published var revisions=[RevisionInfo]()
    @Published var clipboard:CopiedTrack?
    @Published var template:Template = .velocity
    @Published var target=15.0
    @Published var autoStart=false
    @Published var proof:RenderProof?
    @Published var package:URL?
    @Published var srt:URL?
    @Published var proposal:LocalProposal?
    @Published var modelRevision=0
    @Published var documentRequest:DocumentRequest?
    @Published var engineReport=""
    @Published var warnings=""
    @Published var epoch=0
    @Published var zoom=48.0
    @Published var snap=true
    @Published var aiSources=Set<UUID>()
    @Published var voiceInstalled=VoiceModel.available(.device)
    @Published var useMaskTarget=false
    @Published var detent:PresentationDetent = .medium
    @Published var canUndo=false
    @Published var canRedo=false
    var undo=[MovieProject]()
    var redo=[MovieProject]()
    private var operation:Task<Void,Never>?
    var evaluatingModel=false
    private var token=UUID()
    private var pulse:Activity<BuildPulse>?
    private var pendingScans=Set<UUID>()
    private var lastStep = -1
    private var lastClick=Date.distantPast
    private var lastTag=""
    var frame:Int {player.frame}
    var focused:Clip? {project.clip(focus)}
    var role:Role? {focused.flatMap{project.row($0.lane)?.role}}
    var phase:Double {focused?.phase(frame) ?? 0}
    var io:MediaIO {MediaIO(depot:depot,project:project.id)}
    var previewLocked:Bool {focused.map{project.locked($0)} ?? true}
    func notify(_ text:String){message=Notice(text:text)}
    func attempt(_ block:()throws->Void){
        do{try block()}catch{notify(error.localizedDescription)}
    }
    func show(_ tool:Tray){
        player.pause();feedback()
        if tool == .versions {attempt{revisions=try depot.history(project.id)}}
        detent=[Tray.versions,.settings,.assistant,.projects,.media,.templates,.captions,.analysis,.export,.tracking].contains(tool) ? .large:.medium
        tray=tool
    }
    func refresh(){attempt{cards=try depot.list()}}
    func open(_ p:MovieProject,ai:Bool=false,empty:Bool=false){
        reset();project=p;active=true;autoStart=ai
        aiSources=Set(p.sources.filter{$0.kind == .video}.map{$0.id})
        let f=p.lastFrame.clamped(0,max(0,p.duration-1))
        let c=p.at(f,.picture).first ?? p.clips.first
        choose(c?.id)
        restorePreview(f)
        if empty {show(ai ? .assistant:.media)}
        else {tray=nil}
    }
    // Reopen immediately, including when a portable project is still being imported.
    // A relink keeps a source UUID but changes its file. Never reuse stale analysis.
    private func restorePreview(_ f:Int) {
        let video=project.sources.filter{$0.kind == .video}
        let allowed=Set(video.map{$0.id})
        aiSources.formIntersection(allowed)
        scans=scans.filter{project.source($0.key)?.name==$0.value.url.lastPathComponent}
        preview(f)
        pendingScans=project.analysisSources.intersection(allowed).subtracting(scans.keys)
        resumeAnalysis()
    }
    private func resumeAnalysis() {
        guard busy==nil,active,!pendingScans.isEmpty else{return}
        let ids=pendingScans
        pendingScans=[]
        analyze(ids,showAfter:false)
    }
    func create(_ name:String,_ folder:String,_ format:Format,_ fps:Int,_ ai:Bool){
        let name=name.trimmingCharacters(in:.whitespacesAndNewlines)
        let p=MovieProject(name:name.isEmpty ? L("Proje ","Project ")+String(cards.count+1):name,folder:folder,fps:fps,format:format)
        attempt{try depot.save(p);refresh();open(p,ai:ai,empty:true)}
    }
    func openID(_ id:UUID){attempt{open(try depot.read(id))}}
    func persist(){
        if active {
            project.lastFrame=frame
            attempt {try depot.save(project)}
        }
    }
    func close(){
        guard busy==nil else{return}
        project.lastFrame=frame
        attempt {try depot.save(project);let id=project.id;reset();if UserDefaults.standard.bool(forKey:"clearOnExit"){try? depot.flush(id)};active=false;tray=nil;project=MovieProject(name:"");refresh()}
    }
    private func reset(){
        player.releaseAll();pendingScans=[];scans=[:];revisions=[];proof=nil;package=nil;srt=nil
        selection=[];focus=nil;multiple=false;clipboard=nil;proposal=nil;engineReport="";aiSources=[]
        undo=[];redo=[];canUndo=false;canRedo=false;lastTag="";lastClick = .distantPast;epoch+=1
    }
    func preview(_ position:Int?=nil){player.load(project,depot:depot,scans:scans,at:position)}
    func choose(_ id:UUID?,extend:Bool=false,seek:Bool=false){
        if let id,let c=project.clip(id) {
            if extend {
                if selection.contains(id) {selection.remove(id);focus=selection.first;return}
                selection.insert(id)
            } else{selection=[id]}
            focus=id
            if seek && !c.active(frame) {player.pause();player.seek(c.start)}
        }else {focus=nil;selection=[]}
    }
    func selected(_ next:MovieProject){
        selection=selection.filter{next.clip($0) != nil}
        if next.clip(focus)==nil {focus=selection.first}
    }
    // Validate a value copy and atomically save it before replacing the visible document.
    // Consecutive slider samples share one recovery snapshot. Every sample is persisted.
    @discardableResult func edit(_ label:String,locks:Bool=false,merge:String?=nil,at:Int?=nil,_ body:(inout MovieProject)throws->Void)->Bool {
        do{
            var old=project;old.lastFrame=frame
            var next=old
            try body(&next)
            guard next.id==old.id else{throw Issue("Wrong document")}
            if next==old {return true}
            try next.check(old,allowLocks:locks)
            let changes=next.clips.filter{old.clip($0.id) != $0}.map{$0.id}+old.clips.filter{next.clip($0.id)==nil}.map{$0.id}
            let now=Date(),combine=merge != nil && merge==lastTag && now.timeIntervalSince(lastClick)<0.75
            next.modified=now;next.lastFrame=(at ?? frame).clamped(0,max(0,next.duration-1))
            if combine && !next.log.isEmpty {next.log.removeLast()}
            next.log.append(Audit(title:label,changes:changes))
            next.log=Array(next.log.suffix(128))
            try depot.save(next,prior:combine ? nil:old,note:label)
            lastClick=now;lastTag=merge ?? ""
            if !combine {undo.append(old);undo=Array(undo.suffix(40))}
            redo=[];canUndo=true;canRedo=false
            project=next;selected(next);epoch+=1;proposal=nil
            package=nil;srt=nil;proof=nil
            preview(next.lastFrame)
            return true
        }catch{notify(error.localizedDescription);return false}
    }
    func restore(_ p:MovieProject){
        guard p.id==project.id else{return}
        guard edit(L("Sürümü geri yükle","Restore version"),locks:true,at:p.lastFrame,{$0=p}) else{return}
        choose(project.at(frame,.picture).first?.id)
        aiSources=Set(project.sources.filter{$0.kind == .video}.map{$0.id})
        restorePreview(p.lastFrame)
        tray=nil
    }
    func travel(_ back:Bool){
        guard var next=(back ? undo.last:redo.last) else{return}
        attempt{
            var old=project;old.lastFrame=frame;next.modified=Date()
            try depot.save(next,prior:old,note:back ? L("Geri al","Undo"):L("Yinele","Redo"))
            if back{undo.removeLast();redo.append(old)}else{redo.removeLast();undo.append(old)}
            canUndo = !undo.isEmpty;canRedo = !redo.isEmpty;lastTag="";project=next;epoch+=1
            proof=nil;package=nil;srt=nil;proposal=nil
            selected(next);if focus==nil {choose(next.at(next.lastFrame,.picture).first?.id)}
            let oldSources=Set(old.sources.map{$0.id})
            aiSources.formUnion(next.sources.filter{$0.kind == .video && !oldSources.contains($0.id)}.map{$0.id})
            restorePreview(next.lastFrame);feedback()
        }
    }
    func checkpoint(_ title:String){
        var p=project;p.lastFrame=frame
        attempt{try depot.snapshot(p,note:title.isEmpty ? L("Kayıt noktası","Checkpoint"):title);revisions=try depot.history(p.id);feedback(.medium)}
    }
    @discardableResult func alter(_ label:String,merge:String?=nil,_ body:(inout Clip)throws->Void)->Bool {
        guard let id=focus else{return false}
        return edit(label,merge:merge.map{id.uuidString+$0}){p in try p.change(id,body)}
    }
    func action(_ op:Action,_ label:String,stay:Bool=false){
        let original=Set(project.clips.map{$0.id})
        let f=frame
        if edit(label, {p in try p.perform(op)}) {
            if let new=project.clips.first(where:{!original.contains($0.id) && $0.active(f)}) ?? project.clips.first(where:{!original.contains($0.id)}) {choose(new.id,seek:true)}
            else if focus==nil {choose(project.at(f,.picture).first?.id)}
            feedback(.medium);if !stay {tray=nil}
        }
    }
    func addLayer(_ type:Role){
        let at=frame,n=max(1,min(project.fps*3,max(project.fps,project.duration-at)))
        var selected:UUID?
        let title=type == .text ? L("Metin","Text"):L("Ayar katmanı","Adjustment")
        if edit(title, {p in
            let lane=p.room(type,start:at,end:at+n)
            var c=Clip(lane:lane,start:at,frames:n,label:title)
            if type == .text {c.words.string=title}
            p.clips.append(c);selected=c.id
        }) {choose(selected);show(type == .text ? .text:.fx)}
    }
    func run(_ label:String,cancellable:Bool=true,_ operation:@escaping @MainActor (@escaping ProgressSink)async throws->Void){
        guard busy==nil else{return}
        let t=UUID();token=t
        player.pause();busy=ProgressInfo(label:label,canCancel:cancellable)
        let signal:ProgressSink={ [weak self] value,detail in
            Task { @MainActor in
                guard let self,self.token==t,self.busy != nil else{return}
                self.busy?.fraction=value?.clamped(0,1);self.busy?.detail=detail
                if let value {self.updatePulse(value)}
            }
        }
        self.operation=Task {
            let awake=UIApplication.shared.isIdleTimerDisabled
            UIApplication.shared.isIdleTimerDisabled=true
            defer{
                UIApplication.shared.isIdleTimerDisabled=awake
                endPulse()
                if token==t {busy=nil;self.operation=nil;resumeAnalysis()}
            }
            do{try await operation(signal);feedback(.medium)}
            catch is CancellationError{}
            catch{if !Task.isCancelled {notify(error.localizedDescription)}}
        }
    }
    func cancel(){
        busy?.canCancel=false;busy?.label=L("Durduruluyor","Stopping")
        operation?.cancel()
    }
    private func updatePulse(_ progress:Double){
        let step=Int(progress*100)
        guard let pulse,step>=lastStep+3 else{return}
        lastStep=step
        Task {await pulse.update(ActivityContent(state:BuildPulse.ContentState(status:"\(step)%"),staleDate:Date().addingTimeInterval(45)))}
    }
    func startPulse(){
        guard UserDefaults.standard.bool(forKey:"activities"),ActivityAuthorizationInfo().areActivitiesEnabled else{return}
        do{
            pulse=try Activity.request(attributes:BuildPulse(name:"Sosy Edit AI"),content:ActivityContent(state:BuildPulse.ContentState(status:"0%"),staleDate:Date().addingTimeInterval(60)))
            lastStep=0
        }catch{warnings=L("Canlı Etkinlik başlatılamadı","Live Activity unavailable")}
    }
    private func endPulse(){
        if let current=pulse {pulse=nil;Task{await current.end(nil,dismissalPolicy:.immediate)}}
    }
}
