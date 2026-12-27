import Foundation
#if SOSY_LLAMA
private final class EngineObserver {
    let callback:(Int,Int)->Bool
    init(_ call:@escaping (Int,Int)->Bool){callback=call}
}
private func reportLocalInference(_ pointer:UnsafeMutableRawPointer?,_ stage:Int32,_ value:Int32)->Int32 {
    guard let pointer else{return 0}
    let box=Unmanaged<EngineObserver>.fromOpaque(pointer).takeUnretainedValue()
    return box.callback(Int(stage),Int(value)) ? 1:0
}
enum LocalBridge {
    static func infer(url:URL,packet:LanguagePacket,metal:Bool,
                      progress:@escaping (Int,Int)->Bool)throws->String {
        let input=packet.text
        guard input.utf8.count<=30000,packet.tokens<=1500 else{throw Issue("Model context limit")}
        let handle=Unmanaged.passRetained(EngineObserver(progress))
        defer{handle.release()}
        var out=[CChar](repeating:0,count:16384)
        let threads=Int32(max(1,min(4,ProcessInfo.processInfo.activeProcessorCount-1)))
        let status=out.withUnsafeMutableBufferPointer { buffer in
            sosy_generate(url.path,input,packet.grammar,metal ? 1:0,threads,Int32(packet.tokens),
                          buffer.baseAddress,Int32(buffer.count),handle.toOpaque(),reportLocalInference)
        }
        if status == -8 || Task.isCancelled {throw CancellationError()}
        if status<=0 {
            let tr=UserDefaults.standard.string(forKey:"language")=="tr" ||
                (UserDefaults.standard.string(forKey:"language")==nil && Locale.preferredLanguages.first?.hasPrefix("tr")==true)
            switch status {
            case -2:throw Issue(tr ? "Model açılamadı. İndirmeyi kontrol et.":"The local model could not be opened. Check the download.")
            case -3:throw Issue(tr ? "Komutu kısalt veya daha az kaynak seç.":"Shorten the prompt or select fewer sources.")
            case -4:throw Issue(tr ? "Bellek yetmiyor. Daha küçük modeli veya CPU’yu seç.":"Insufficient memory. Select the smaller model or CPU.")
            case -9:throw Issue(tr ? "Model kullanımda.":"The model is busy.")
            default:throw Issue((tr ? "Model planı tamamlayamadı. Proje korunuyor. Kod ":"The model did not finish. Project unchanged. Code ")+String(status))
            }
        }
        guard let decoded=String(validatingUTF8:out) else {throw Issue("Invalid model output")}
        return decoded
    }
}
#endif
