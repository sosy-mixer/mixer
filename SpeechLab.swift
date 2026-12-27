import SwiftUI
import AVFoundation
import Speech
import Translation
import UniformTypeIdentifiers

struct Lexicon {
    static let locales=["tr-TR","en-US","ja-JP","ko-KR","de-DE","fr-FR","es-ES","it-IT","pt-BR","ar-SA","zh-CN","ru-RU","nl-NL","hi-IN"]
    static func name(_ code:String)->String {Locale(identifier:L("tr","en")).localizedString(forIdentifier:code) ?? code}
}

@MainActor final class LocalTranscriber {
    private var task:SFSpeechRecognitionTask?
    private var continuation:CheckedContinuation<[CaptionCue],Error>?
    private var pending:UUID?
    func finish(_ value:Result<[CaptionCue],Error>,for id:UUID){
        guard id==pending else{return}
        pending=nil
        let waiting=continuation;continuation=nil;task=nil
        waiting?.resume(with:value)
    }
    func stop(_ id:UUID){
        guard id==pending else{return}
        task?.cancel();finish(.failure(CancellationError()),for:id)
    }
    func segment(_ url:URL,recognizer:SFSpeechRecognizer,offset:Double)async throws->[CaptionCue]{
        try Task.checkCancellation()
        let id=UUID(),request=SFSpeechURLRecognitionRequest(url:url)
        request.requiresOnDeviceRecognition=true;request.shouldReportPartialResults=false
        recognizer.queue=OperationQueue.main
        return try await withTaskCancellationHandler(operation:{
            try await withCheckedThrowingContinuation{wait in
                self.pending=id;self.continuation=wait
                self.task=recognizer.recognitionTask(with:request){ [weak self] result,error in
                    if let result,result.isFinal {
                        let words=result.bestTranscription.segments.map{CaptionCue(start:offset+$0.timestamp,end:offset+$0.timestamp+max(0.04,$0.duration),text:$0.substring)}
                        Task{ @MainActor in self?.finish(.success(words),for:id)}
                    }else if let error {
                        Task{ @MainActor in self?.finish(.failure(error),for:id)}
                    }
                }
            }
        },onCancel:{Task{ @MainActor [weak self] in self?.stop(id)}})
    }
    nonisolated static func fragment(_ input:URL,into output:URL,position:Int64)throws->Int64 {
        let source=try AVAudioFile(forReading:input)
        if position>=source.length{return 0}
        source.framePosition=position
        let format=source.processingFormat
        let count=min(source.length-position,Int64(46*mixRate))
        guard let buffer=AVAudioPCMBuffer(pcmFormat:format,frameCapacity:8192) else{throw Issue("Speech buffer")}
        let output=try AVAudioFile(forWriting:output,settings:format.settings)
        var progressed:Int64=0
        while progressed<count {
            try Task.checkCancellation()
            try source.read(into:buffer,frameCount:AVAudioFrameCount(min(8192,count-progressed)))
            guard buffer.frameLength>0 else{throw Issue("Speech audio truncated")}
            try output.write(from:buffer);progressed+=Int64(buffer.frameLength)
        }
        return progressed
    }
    func recognize(_ m:MovieProject,using depot:Depot,locale:String,progress:@escaping ProgressSink)async throws->[CaptionCue]{
        let status:SFSpeechRecognizerAuthorizationStatus=await withCheckedContinuation { wait in
            SFSpeechRecognizer.requestAuthorization{wait.resume(returning:$0)}
        }
        guard status == .authorized,let recognizer=SFSpeechRecognizer(locale:Locale(identifier:locale)),recognizer.isAvailable,recognizer.supportsOnDeviceRecognition else {
            throw Issue(L("Bu dilde cihaz içi tanıma kullanılamıyor. Yerel dil paketini ve konuşma iznini kontrol et.","On-device recognition is unavailable. Check language pack and speech permission."))
        }
        guard !AudioBus.audible(m).isEmpty else{throw Issue(L("Sesli bir katman seç","Select an audible track"))}
        let url=depot.temp(m.id).appendingPathComponent(UUID().uuidString+".caf")
        defer{try? FileManager.default.removeItem(at:url)}
        try await offline {
            try AudioBus.mix(m,depot:depot,out:url){progress(0.14*$0,L("Ses hazırlanıyor","Preparing audio"))}
        }
        let total=Int64(m.duration*mixRate/m.fps)
        var cursor:Int64=0,words=[CaptionCue]()
        while cursor<total{
            let part=depot.temp(m.id).appendingPathComponent(UUID().uuidString+".caf")
            defer{try? FileManager.default.removeItem(at:part)}
            let pos=cursor
            let length=try await offline{try Self.fragment(url,into:part,position:pos)}
            if length==0 {break}
            progress(0.14+0.86*Double(pos)/Double(total),clock(Double(pos)/Double(mixRate))+" / "+clock(m.seconds))
            do{
                let section=try await segment(part,recognizer:recognizer,offset:Double(pos)/Double(mixRate))
                words.append(contentsOf:section)
            }catch let error as NSError where error.code==1110 && error.domain=="kAFAssistantErrorDomain" { /* No speech in this segment. */ }
            cursor+=length
        }
        try Task.checkCancellation()
        for i in words.indices {
            let limit=i+1<words.count ? words[i+1].start:m.seconds
            words[i].end=min(words[i].end,limit)
        }
        words.removeAll{$0.end<=$0.start}
        guard !words.isEmpty else{throw Issue(L("Konuşma bulunamadı","No speech was recognized"))}
        return words
    }
}

extension Studio {
    func transcribe(_ language:String,omitMusic:Bool){
        var mix=project
        if omitMusic,let id=mix.rhythm.source,let idx=mix.clips.firstIndex(where:{$0.id==id}){mix.clips[idx].sound.mute=true}
        run(L("Cihazda yazıya çevriliyor","On-device transcription")){ [self] report in
            let result=try await LocalTranscriber().recognize(mix,using:depot,locale:language,progress:report)
            try Task.checkCancellation()
            edit(L("Konuşmadan altyazı","Speech captions")){p in try p.captions(result,locale:language,karaoke:true)}
        }
    }
    func loadSRT(_ url:URL,locale:String){
        let limit=project.seconds
        run(L("Altyazı içe aktarımı","Import captions")){ [self] _ in
            let items=try await offline {
                let did=url.startAccessingSecurityScopedResource()
                defer{if did {url.stopAccessingSecurityScopedResource()}}
                guard let size=try url.resourceValues(forKeys:[.fileSizeKey]).fileSize,size<=2_000_000 else{throw Issue("SRT exceeds 2 MB")}
                return try CaptionText.parse(String(contentsOf:url,encoding:.utf8),limit:limit)
            }
            edit(L("SRT içe aktar","Import SRT")){p in try p.captions(items,locale:locale,karaoke:false)}
        }
    }
    func exportSRT(_ lang:String){
        let cues=project.subtitleList(lang)
        guard !cues.isEmpty else{return}
        let path=depot.temp(project.id).appendingPathComponent("Subtitles-"+UUID().uuidString+".srt")
        attempt{try CaptionText.srt(cues).write(to:path,atomically:true,encoding:.utf8);srt=path}
    }
}
struct CaptionsPanel:View{
    @EnvironmentObject var s:Studio
    @State private var locale=L("tr-TR","en-US")
    @State private var mute=true
    @State private var importFile=false
    @State private var translation:TranslationSession.Configuration?
    @State private var translating=false
    @State private var done=0
    @State private var confirm=false
    var captions:[Clip]{s.project.clips.filter{$0.words.isCaption && $0.words.language==locale}.sorted{$0.start<$1.start}}
    var body:some View{
        VStack(alignment:.leading,spacing:14){
            Picker(L("Konuşma dili","Speech language"),selection:$locale){
                ForEach(Lexicon.locales,id:\.self){Text(Lexicon.name($0)).tag($0)}
            }.onChange(of:locale){_,_ in s.srt=nil}
            if s.project.rhythm.source != nil{Toggle(L("Ritim kaynağını hariç tut","Exclude beat source"),isOn:$mute)}
            Primary(L("Konuşmayı yazıya çevir","Transcribe speech"),"waveform.badge.mic"){
                if captions.isEmpty {s.transcribe(locale,omitMusic:mute)}else{confirm=true}
            }.disabled(s.project.duration==0)
            Text(L("Yerel konuşma modeli gerekli. İçe aktarma ve tanıma, bu dilin kilitsiz satırlarını yeniler.","An on-device model is required. Import or recognition replaces unlocked lines for this language.")).micro()
            HStack{
                Button{importFile=true}label:{Label(L("SRT al","Import SRT"),systemImage:"square.and.arrow.down")}
                Button{ s.exportSRT(locale) }label:{Label(L("SRT ver","Export SRT"),systemImage:"square.and.arrow.up")}.disabled(captions.isEmpty)
            }.buttonStyle(.glass).font(.subheadline)
            if let url=s.srt {SaveFile(file:url)}
            if !locale.hasPrefix("tr") && !captions.isEmpty {
                Button{
                    translation=TranslationSession.Configuration(source:Locale.Language(identifier:locale),target:Locale.Language(identifier:"tr"))
                }label:{Label(L("Türkçeye çevir","Translate to Turkish"),systemImage:"translate")}.buttonStyle(.glass)
                if translating{ProgressView(value:Double(done),total:Double(max(1,captions.count)))}
                Text(L("Çeviri yeni bir dil katmanı oluşturur. Sözcük süreleri uydurulmaz. Gerekirse iOS dil paketini ister.","Translation uses a separate track with line timing. iOS may request a language pack.")).micro()
            }
        }.block().disabled(translating).interactiveDismissDisabled(translating)
        .fileImporter(isPresented:$importFile,allowedContentTypes:[.data]){result in s.attempt{let u=try result.get();s.loadSRT(u,locale:locale)}}
        .confirmationDialog(L("Bu dilin satırları yenilensin mi?","Replace captions in this language?"),isPresented:$confirm){
            Button(L("Tanımayı başlat","Start transcription")){s.transcribe(locale,omitMusic:mute)}
        }
        .translationTask(translation){session in await translate(session)}
        GroupTitle(L("Altyazılar","Captions"),"\(captions.count)")
        LazyVStack(spacing:10){
            ForEach(captions){c in
                Button{
                    s.choose(c.id,seek:true);s.player.seek(c.start);s.show(.text)
                }label:{
                    HStack{
                        Text(code(c.start,s.project.fps)).font(.caption.monospacedDigit()).foregroundStyle(Color.iris)
                        Text(c.words.string).font(.subheadline).lineLimit(2);Spacer()
                        Image(systemName:s.project.locked(c) ? "lock":"chevron.right").font(.caption).foregroundStyle(.secondary)
                    }.contentShape(Rectangle()).block(13)
                }.buttonStyle(.plain).disabled(s.project.locked(c) || translating)
            }
        }
    }
    @MainActor func translate(_ session:TranslationSession)async{
        guard !translating,translation != nil else{return}
        translating=true;done=0
        defer{translating=false;translation=nil}
        let list=s.project.subtitleList(locale)
        let state=s.epoch
        do{
            try await session.prepareTranslation()
            var translated=[CaptionCue]()
            for line in list{
                try Task.checkCancellation()
                let value=try await session.translate(line.text)
                translated.append(CaptionCue(start:line.start,end:line.end,text:value.targetText));done+=1
            }
            try Task.checkCancellation()
            guard state==s.epoch else{throw Issue(L("Proje değişti. Tekrar çevir.","The project changed. Translate again."))}
            let source=locale
            if s.edit(L("Türkçe çeviri","Turkish translation"),{p in
                try p.captions(translated,locale:"tr-TR",karaoke:false)
                let tracks=Set(p.clips.filter{$0.words.isCaption && $0.words.language==source}.map{$0.lane})
                for i in p.lanes.indices where tracks.contains(p.lanes[i].id) && !p.lanes[i].locked {p.lanes[i].hidden=true}
            }) {locale="tr-TR"}
        }catch{if !Task.isCancelled{s.notify(error.localizedDescription)}}
    }
}
