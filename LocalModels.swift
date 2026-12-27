import Foundation
import SwiftUI
import CryptoKit
import os

// The only network operation in the editor is a user-initiated model download.
// No project, text, media bytes, auth header, cookies or referer are attached.
private final class ModelTransfer:NSObject,URLSessionDownloadDelegate,@unchecked Sendable {
    private let lock=NSLock()
    private var stopped=false
    private var task:URLSessionDownloadTask?
    private var continuation:CheckedContinuation<Void,Error>?
    private let destination:URL
    private let model:ModelSource
    private let progress:ProgressSink
    private var last=0.0
    init(_ model:ModelSource,_ path:URL,_ progress:@escaping ProgressSink){
        self.model=model;destination=path;self.progress=progress
    }
    func start()async throws{
        try Task.checkCancellation()
        try await withTaskCancellationHandler(operation:{
            try await withCheckedThrowingContinuation{ (pending:CheckedContinuation<Void,Error>) in
                let options=URLSessionConfiguration.ephemeral
                options.urlCache=nil;options.httpCookieStorage=nil;options.urlCredentialStorage=nil
                options.httpShouldSetCookies=false
                options.timeoutIntervalForRequest=60;options.timeoutIntervalForResource=5400
                let session=URLSession(configuration:options,delegate:self,delegateQueue:nil)
                let transfer=session.downloadTask(with:model.url)
                lock.lock()
                continuation=pending;task=transfer
                let cancel=stopped
                lock.unlock()
                if cancel {transfer.cancel()} else {transfer.resume()}
            }
        },onCancel:{
            self.lock.lock();self.stopped=true;let current=self.task;self.lock.unlock()
            current?.cancel()
        })
    }
    private func finish(_ session:URLSession,_ error:Error?){
        lock.lock()
        let pending=continuation
        let cancelled=stopped
        continuation=nil;task=nil
        lock.unlock()
        guard let pending else{return}
        session.finishTasksAndInvalidate()
        if cancelled {pending.resume(throwing:CancellationError())}
        else if let error {pending.resume(throwing:error)}
        else {pending.resume()}
    }
    func urlSession(_ session:URLSession,downloadTask:URLSessionDownloadTask,didWriteData bytesWritten:Int64,totalBytesWritten:Int64,totalBytesExpectedToWrite:Int64) {
        let t=ProcessInfo.processInfo.systemUptime
        if totalBytesWritten>model.bytes+64_000_000 {downloadTask.cancel();return}
        guard t-last>0.16 else{return};last=t
        let total=totalBytesExpectedToWrite>0 ? totalBytesExpectedToWrite:model.bytes
        progress(min(0.94,Double(totalBytesWritten)/Double(total)*0.94),memory(totalBytesWritten)+" / "+memory(total))
    }
    func urlSession(_ session:URLSession,downloadTask:URLSessionDownloadTask,didFinishDownloadingTo location:URL){
        do{
            guard let http=downloadTask.response as? HTTPURLResponse,http.statusCode==200,
                  http.url?.scheme=="https" else{throw Issue(L("İndirme tamamlanamadı. Bağlantıyı kontrol et veya GGUF dosyasını seç.","Download failed. Check your connection or select the GGUF file."))}
            try FileManager.default.moveItem(at:location,to:destination)
            finish(session,nil)
        }catch{finish(session,error)}
    }
    func urlSession(_ session:URLSession,task:URLSessionTask,didCompleteWithError error:Error?){
        if let error{finish(session,error)}
        else if !FileManager.default.fileExists(atPath:destination.path) {finish(session,Issue(L("İndirme tamamlanmadı","Incomplete download")))}
    }
}

enum ModelVault {
    static let fm=FileManager.default
    static var folder:URL {Depot.device.root.appendingPathComponent("Models",isDirectory:true)}
    static func location(_ model:ModelSource)->URL {folder.appendingPathComponent(model.file)}
    static func installed(_ model:ModelSource)->Bool {
        let url=location(model)
        guard let n=try? url.resourceValues(forKeys:[.fileSizeKey]).fileSize else{return false}
        return abs(Int64(n)-model.bytes)<64_000_000
    }
    static func size(_ model:ModelSource)->Int64 {
        Int64((try? location(model).resourceValues(forKeys:[.fileSizeKey]).fileSize) ?? 0)
    }
    static func remove(_ model:ModelSource)throws{
        if fm.fileExists(atPath:location(model).path){try fm.removeItem(at:location(model))}
    }
    static func install(_ model:ModelSource,from source:URL?,progress:@escaping ProgressSink)async throws {
        var root=folder
        try fm.createDirectory(at:root,withIntermediateDirectories:true)
        var props=URLResourceValues();props.isExcludedFromBackup=true
        try root.setResourceValues(props)
        let space=try root.resourceValues(forKeys:[.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage
        if let space,space < model.bytes+128*1024*1024 {throw Issue(L("Yeterli boş alan yok. Gereken yaklaşık ","Not enough space. Required about ")+memory(model.bytes+128*1024*1024))}
        let part=root.appendingPathComponent(UUID().uuidString+".partial")
        defer{try? fm.removeItem(at:part)}
        let scope=source?.startAccessingSecurityScopedResource() ?? false
        defer{if scope{source?.stopAccessingSecurityScopedResource()}}
        var writer:FileHandle?
        defer{try? writer?.close()}
        if let source {
            let v=try source.resourceValues(forKeys:[.isRegularFileKey,.fileSizeKey,.isSymbolicLinkKey])
            guard v.isRegularFile==true,v.isSymbolicLink != true,abs(Int64(v.fileSize ?? 0)-model.bytes)<64_000_000 else {
                throw Issue(L("Seçilen model dosyası yanlış. Gereken dosya ","Incorrect model file. Choose ")+model.file)
            }
            guard fm.createFile(atPath:part.path,contents:nil) else{throw Issue(L("Geçici alan açılamadı.","Temporary storage unavailable."))}
            writer=try FileHandle(forWritingTo:part)
        }else{
            try await ModelTransfer(model,part,progress).start()
        }
        try Task.checkCancellation()
        let stream=try FileHandle(forReadingFrom:source ?? part)
        defer{try? stream.close()}
        var sha=SHA256(),done:Int64=0
        let message=L("Model doğrulanıyor","Verifying download")
        let base=source==nil ? 0.94:0.0
        while let bytes=try stream.read(upToCount:4*1024*1024),!bytes.isEmpty{
            try Task.checkCancellation()
            if done==0 && bytes.prefix(4) != Data("GGUF".utf8) {throw Issue(L("Dosya GGUF değil","This is not a GGUF file"))}
            try writer?.write(contentsOf:bytes)
            sha.update(data:bytes);done+=Int64(bytes.count)
            guard done<=model.bytes+64_000_000 else{throw Issue("Unexpected model size")}
            if done%(64*1024*1024)==0 {progress(base+(1-base)*Double(done)/Double(model.bytes),message)}
        }
        try writer?.close();writer=nil
        let hash=sha.finalize().map{String(format:"%02x",$0)}.joined()
        guard hash==model.digest else {
            throw Issue(L("Dosyanın SHA-256 değeri eşleşmiyor. Model yüklenmedi.","SHA-256 mismatch. The model was not installed."))
        }
        try Task.checkCancellation()
        let final=location(model)
        if fm.fileExists(atPath:final.path){_ = try fm.replaceItemAt(final,withItemAt:part)}
        else {try fm.moveItem(at:part,to:final)}
        progress(1,model.title)
    }
    static func cleanIncomplete(){
        guard let all=try? fm.contentsOfDirectory(at:folder,includingPropertiesForKeys:nil) else{return}
        for item in all where item.pathExtension=="partial" {try? fm.removeItem(at:item)}
    }
    static func infer(_ model:ModelSource,packet:LanguagePacket,metal:Bool,report:@escaping ProgressSink)throws->String {
        guard installed(model) else{throw Issue(L("Önce seçili modeli indir veya Dosyalar’dan yükle.","Download or import the selected model first."))}
        let minimum=metal ? Int(model.bytes)+240_000_000:Int(model.bytes/3)+410_000_000
        let free=os_proc_available_memory()
        if free>0 && free<minimum {
            throw Issue(L("Kullanılabilir bellek az. CPU seç veya daha küçük bir model yükle. Model değişmedi.","Low available memory. Select CPU or a smaller model. The selected model is unchanged."))
        }
        guard ProcessInfo.processInfo.thermalState != .critical else{throw Issue(L("Cihaz soğuduktan sonra tekrar dene.","Wait for the device to cool down."))}
        let start=L("Model açılıyor","Loading model"),context=L("Sahneler okunuyor","Reading scenes"),output=L("Plan yazılıyor","Writing plan")
        var previous = -1
        #if SOSY_LLAMA
        return try LocalBridge.infer(url:location(model),packet:packet,metal:metal){stage,value in
            if Task.isCancelled || ProcessInfo.processInfo.thermalState == .critical {return false}
            let step=stage*10000+value
            if step==previous {return true};previous=step
            if stage==0 {report(Double(value)/500,start)}
            else if stage==1 {report(0.2+Double(value)/400,context)}
            else if value%4==0 {report(nil,output+" · "+String(value)+" token")}
            return true
        }
        #else
        throw Issue("Local runtime missing from build")
        #endif
    }
}
extension Studio {
    var modelChoice:ModelSource{ModelSource(rawValue:UserDefaults.standard.string(forKey:"localModel") ?? "") ?? .pro}
    func installModel(_ model:ModelSource,source:URL?=nil){
        run(model.title){[self] signal in
            try await offline{try await ModelVault.install(model,from:source,progress:signal)}
            UserDefaults.standard.set(model.rawValue,forKey:"localModel")
            modelRevision+=1
            invalidateModelChoice()
        }
    }
    func invalidateModelChoice(){proposal=nil;engineReport=""}
}
