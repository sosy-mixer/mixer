import Foundation
import SwiftUI
import PhotosUI
import Photos
import AVFoundation
import UniformTypeIdentifiers

enum Intent {
    case media,reference,voice,pack,font,cube,audio,relink(Source),subtitle
    var types:[UTType]{
        switch self{
        case .media:return [.movie,.image,.audio]
        case .reference:return [.movie]
        case .audio:return [.audio]
        case .relink(let item):return item.kind == .audio ? [.audio]:item.kind == .photo ? [.image]:[.movie]
        default:return [.data]
        }
    }
    var multiple:Bool {if case .media=self{return true};return false}
}
private func reportFrames(_ pulse:ScanPulse,_ sink:ProgressSink,_ index:Int=0,_ count:Int=1){
    let info=pulse.expected>0 ? "\(pulse.current) / \(pulse.expected) "+L("kare","frames"):L("Kareler sayılıyor","Counting frames")
    sink(pulse.expected>0 ? (Double(index)+pulse.fraction)/Double(count):nil,info+"  ·  "+String(pulse.title.prefix(45)))
}
extension Studio {
    func loadPhotos(_ picks:[PhotosPickerItem],reference:Bool=false){
        guard !picks.isEmpty else{return}
        run(L("Fotoğraflar","Photos")){ [self] sink in
            for (i,pick) in picks.enumerated() {
                try Task.checkCancellation()
                sink(nil,"\(i+1) / \(picks.count)")
                guard let item=try await pick.loadTransferable(type:PickedAsset.self) else{throw Issue(L("Fotoğraflar dosyayı sağlayamadı","Photos could not supply the file"))}
                defer{try? FileManager.default.removeItem(at:item.file)}
                try await accept(item.file,kind:reference ? .reference:item.kind,label:item.originalLabel,index:i,count:picks.count,sink:sink)
            }
        }
    }
    func loadURLs(_ list:[URL],intent:Intent){
        guard let first=list.first else{return}
        let store=depot
        switch intent {
        case .pack:
            run(L("Paket açılıyor","Opening document")){ [self] _ in
                let p=try await offline {
                    let scoped=first.startAccessingSecurityScopedResource()
                    defer{if scoped {first.stopAccessingSecurityScopedResource()}}
                    return try store.unpack(first)
                }
                refresh();open(p)
            }
        case .voice:
            run(L("Core ML modeli doğrulanıyor","Validating Core ML model"),cancellable:false){ [self] _ in
                try await offline {
                    let scoped=first.startAccessingSecurityScopedResource()
                    defer{if scoped {first.stopAccessingSecurityScopedResource()}}
                    try VoiceModel.install(first,depot:store)
                }
                voiceInstalled=VoiceModel.available(store);player.dropAudio()
            }
        case .subtitle:break
        default:
            run(L("İçe aktarılıyor","Importing")){ [self] sink in
                for (i,url) in list.enumerated(){
                    try Task.checkCancellation()
                    let type=UTType(filenameExtension:url.pathExtension) ?? .data
                    var kind:Kind=type.conforms(to:.audio) ? .audio:type.conforms(to:.image) ? .photo:.video
                    var old:Source?
                    switch intent{
                    case .reference:kind = .reference
                    case .cube:kind = .cube
                    case .font:kind = .font
                    case .audio:kind = .audio
                    case .relink(let item):old=item;kind=item.kind
                    default:break
                    }
                    try await accept(url,kind:kind,label:url.lastPathComponent,index:i,count:list.count,sink:sink,relink:old)
                }
            }
        }
    }
    func accept(_ url:URL,kind:Kind,label:String,index:Int,count:Int,sink:@escaping ProgressSink,relink:Source?=nil)async throws {
        let reader=io
        let shouldScan=autoStart || tray == .assistant || kind == .reference || relink != nil || UserDefaults.standard.bool(forKey:"scanImport")
        sink(nil,"\(index+1) / \(count)  ·  "+label)
        let imported=try await offline {
            try reader.ingest(url,kind,label:label,analyze:shouldScan){reportFrames($0,sink,index,count)}
        }
        var m=imported.asset
        let current=focus
        if let relink {m.id=relink.id;m.favorite=relink.favorite}
        var selected:UUID?
        let previous=scans[m.id]
        scans[m.id]=imported.analysis
        let asBin=autoStart || tray == .assistant
        let success=edit(L("İçe aktar","Import")+" · "+label,{p in
            if let relink,let i=p.sources.firstIndex(where:{$0.id==relink.id}) {
                guard !p.clips.contains(where:{$0.asset==relink.id && p.locked($0)}) else{throw Issue(L("Önce klibin kilidini kaldır","Unlock the clip first"))}
                p.sources[i]=m
                if let driving=p.clip(p.rhythm.source),driving.asset==m.id {p.setRhythm(driving)}
                p.options=[];p.choice=nil
            }else{
                p.sources.append(m)
                if (m.kind == .audio || (!asBin && [.video,.photo].contains(m.kind))) {
                    selected=try p.place(m.id)
                }
            }
            if m.kind == .reference,let a=imported.analysis {
                p.profile=Profile.estimate(a);p.profile.reference=m.id
            }
            if m.kind == .cube,let id=current,let c=p.clip(id),!p.locked(c),let row=p.row(c.lane),row.role == .picture || row.role == .effect {
                try p.change(id){$0.lut=m.id}
            }
            if m.kind == .font,let id=current,let c=p.clip(id),!p.locked(c),p.row(c.lane)?.role == .text {
                try p.change(id){$0.words.faceID=m.id;$0.words.family=m.label}
            }
        })
        guard success else{scans[m.id]=previous;reader.discard(m);throw CancellationError()}
        if m.kind == .video {aiSources.insert(m.id)}
        if let selected {choose(selected,seek:true)}
    }
    func place(_ m:Source,overlay:Bool=false){
        let start=frame
        var chosen:UUID?
        if edit(m.label,{p in chosen=try p.place(m.id,at:overlay ? start:nil,overlay:overlay)}) {
            choose(chosen,seek:true);tray=nil
        }
    }
    func makeProxy(_ m:Source){
        let worker=io
        run(L("720p önizleme","720p proxy")){ [self] report in
            report(nil,m.label)
            _=try await offline {try await worker.proxy(m)}
            epoch+=1;preview()
        }
    }
    func collect(_ ids:Set<UUID>?=nil,force:Bool=false,report:@escaping ProgressSink)async throws {
        let worker=io
        let sources=project.sources.filter{($0.kind == .video || $0.kind == .reference) && (ids?.contains($0.id) ?? true)}
        var done=0
        for (n,m) in sources.enumerated(){
            try Task.checkCancellation()
            if !force,let cached=scans[m.id],cached.url.lastPathComponent==m.name {done+=cached.count;continue}
            let result=try await offline {try worker.scan(m,fresh:force){reportFrames($0,report,n,sources.count)}}
            scans[m.id]=result;done+=result.count
        }
        engineReport="\(done) "+L("kare işlendi","frames analyzed")
    }
    func analyze(_ ids:Set<UUID>?=nil,force:Bool=false,showAfter:Bool=true) {
        run(L("Kare analizi","Frame analysis")){ [self] report in
            try await collect(ids,force:force,report:report)
            preview(showAfter ? frame:project.lastFrame)
            if showAfter {show(.analysis)}
        }
    }
    func request(_ prompt:String) {
        let useModel=UserDefaults.standard.object(forKey:"appleAI") as? Bool ?? true
        plan=nil
        run(L("Komut inceleniyor","Interpreting request")){ [self] _ in
            let p=try await AssistantEngine.resolve(prompt,usingModel:useModel)
            try Task.checkCancellation();try p.validate();plan=p
            if let style=p.style {template=style}
        }
    }
    func direct(_ command:Plan,onlySelection:Bool,trimMusic:Bool,captionLanguage:String?=nil){
        let style=command.style ?? template,duration=target
        let selection=onlySelection ? self.selection:[]
        let movie=project
        var ids=aiSources
        if movie.profile.enabled,let ref=movie.profile.reference {ids.insert(ref)}
        let inputs=ids
        run(command.generate ? L("Üç kurgu hazırlanıyor","Creating three cuts"):L("Düzenleniyor","Revising edit")){ [self] signal in
            try command.validate()
            var cuts:CutReport?
            if command.generate {
                guard movie.sources.contains(where:{inputs.contains($0.id) && $0.kind == .video}) else{throw Issue(L("Önce bir video seç","Select a source video first"))}
                try await collect(inputs,report:signal)
                let material=scans.filter{inputs.contains($0.key)}
                signal(nil,L("Sahneler ve vurgular eşleniyor","Matching scenes and accents"))
                cuts=try await offline {try Montage.generate(movie,inputs:material,style:style,seconds:duration)}
            }else if onlySelection && selection.isEmpty {throw Issue(L("Önce bir klip seç","Select a clip first"))}
            try Task.checkCancellation()
            var next=movie
            try next.apply(command,selected:selection,edits:cuts)
            if command.generate && trimMusic {try next.matchAudioLength()}
            if command.generate {
                next.clearDirectorCaptions()
                try next.check(movie)
                if let language=captionLanguage {next=try await withCaptions(next,language:language,signal:signal)}
            }
            try Task.checkCancellation()
            let accepted=edit(command.engine+" · "+String(command.instruction.prefix(280)),at:command.generate ? 0:frame,{$0=next})
            if accepted {
                if let review=cuts?.report {
                    engineReport += "  ·  \(review.accepted.count) "+L("aday","candidates")+"  ·  \(review.omitted.count) "+L("elenen","omitted")
                }
                plan=nil;autoStart=false
                if command.generate {choose(project.at(frame,.picture).first?.id)}
                tray=nil
            }
        }
    }
    private func withCaptions(_ movie:MovieProject,language:String,signal:@escaping ProgressSink)async throws->MovieProject {
        signal(nil,L("Cihazda altyazı hazırlanıyor","Creating on-device captions"))
        var mix=movie
        if let music=mix.rhythm.source,let index=mix.clips.firstIndex(where:{$0.id==music}),mix.row(mix.clips[index].lane)?.role == .audio {
            mix.clips[index].sound.mute=true
        }
        do {
            guard !AudioBus.audible(mix).isEmpty else{throw Issue(L("Kliplerde ses yok","Clips have no audio"))}
            let cues=try await LocalTranscriber().recognize(mix,using:depot,locale:language,progress:signal)
            try Task.checkCancellation()
            var output=movie
            try output.directorCaptions(cues,locale:language)
            try output.check(movie)
            return output
        }catch is CancellationError {throw CancellationError()}
        catch {
            try Task.checkCancellation()
            notify(L("Otomatik altyazı eklenemedi. ","Auto captions unavailable. ")+error.localizedDescription)
            return movie
        }
    }
    func option(_ i:Int,trimMusic:Bool,captionLanguage:String?=nil){
        let name=L("Kurgu ","Cut ")+String(i+1)
        var other=project
        do{
            try other.pick(i)
            if trimMusic {try other.matchAudioLength()}
            other.clearDirectorCaptions()
            try other.check(project)
        }catch{notify(error.localizedDescription);return}
        if let language=captionLanguage {
            run(name){[self] signal in
                let ready=try await withCaptions(other,language:language,signal:signal)
                try Task.checkCancellation()
                if edit(name,at:0,{$0=ready}) {choose(project.at(0,.picture).first?.id);tray=nil}
            }
        }else if edit(name,at:0,{$0=other}) {choose(project.at(0,.picture).first?.id);tray=nil}
    }
    func broadcast(_ spec:OutputSpec){
        let p=project,store=depot,dim=UserDefaults.standard.bool(forKey:"dimFlashes")
        let url=store.temp(p.id).appendingPathComponent("Sosy-"+String(UUID().uuidString.prefix(7))+".mp4")
        proof=nil
        run(L("MP4 işleniyor","Rendering MP4")){ [self] signal in
            let required=p.analysisSources
            if !required.isEmpty {try await collect(required,report:signal)}
            let material=scans
            startPulse()
            signal(0,L("Ses miksajı","Mixing audio"))
            let result=try await offline {
                try await Delivery.export(p,depot:store,scans:material,spec:spec,url:url,dim:dim){portion,n in
                    let title=n==0 ? L("Ses miksajı","Mixing audio"):"\(n) / \(p.duration) "+L("kare","frames")
                    signal(portion,title)
                }
            }
            proof=result
        }
    }
    func photos(_ file:URL){
        run(L("Fotoğraflar’a kaydet","Save to Photos"),cancellable:false){ [self] _ in
            let status=await PHPhotoLibrary.requestAuthorization(for:.addOnly)
            guard [.authorized,.limited].contains(status) else{throw Issue(L("Fotoğraflar izni gerekli","Allow adding to Photos in Settings"))}
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL:file)
            }
            notify(L("Fotoğraflar’a kaydedildi","Saved to Photos"))
        }
    }
    func pack(){
        let store=depot
        var current=project;current.lastFrame=frame
        let p=current
        let url=store.temp(p.id).appendingPathComponent("Sosy-"+String(UUID().uuidString.prefix(7))+".sosyedit")
        run(L("Proje paketleniyor","Creating project package")){ [self] _ in
            try await offline {try store.pack(p,to:url)}
            package=url
        }
    }
    func duplicate(_ id:UUID){
        let store=depot
        run(L("Çoğaltılıyor","Duplicating")){ [self] _ in
            _=try await offline {try store.duplicate(id)}
            refresh()
        }
    }
    func trimCache(_ id:UUID){
        if active && id==project.id {player.releaseAll();scans=[:];proof=nil;srt=nil;package=nil}
        attempt{try depot.flush(id);epoch+=1}
        if active && id==project.id {analyze(showAfter:false)}
    }
}
extension MovieProject {
    mutating func matchAudioLength()throws{
        guard let id=rhythm.source,let c=clip(id),!locked(c),c.group==nil,row(c.lane)?.role == .audio,
              let lane=lanes.first(where:{$0.role == .picture}),let end=ordered(lane.id).last?.end,end>c.start,
              let media=source(c.asset),c.map.count==2,c.map[1].v>c.map[0].v else{return}
        let rate=(c.map[1].v-c.map[0].v)/Double(c.frames)
        let maxFrames=Int(((media.duration-c.map[0].v)/max(rate,0.000001)).rounded())
        let amount=min(maxFrames,end-c.start)
        guard amount>0 else{return}
        try change(id){v in v.frames=amount;v.map[1].v=min(media.duration,v.map[0].v+Double(amount)*rate)}
        if let item=clip(id){setRhythm(item)}
    }
}
