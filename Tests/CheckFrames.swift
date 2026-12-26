import Foundation
import AVFoundation
import CoreVideo

struct Issue:LocalizedError {
    let text:String
    init(_ text:String){self.text=text}
    var errorDescription:String?{text}
}

@main enum Fixture {
    static func main() async throws {
        let url=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+".mov")
        defer {try? FileManager.default.removeItem(at:url)}
        let writer=try AVAssetWriter(outputURL:url,fileType:.mov)
        let settings:[String:Any]=[AVVideoCodecKey:AVVideoCodecType.h264,AVVideoWidthKey:192,AVVideoHeightKey:128,
                                    AVVideoCompressionPropertiesKey:[AVVideoAllowFrameReorderingKey:false]]
        let input=AVAssetWriterInput(mediaType:.video,outputSettings:settings)
        let props:[String:Any]=[kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA,
                                kCVPixelBufferWidthKey as String:192,kCVPixelBufferHeightKey as String:128]
        let adaptor=AVAssetWriterInputPixelBufferAdaptor(assetWriterInput:input,sourcePixelBufferAttributes:props)
        input.mediaTimeScale=600
        writer.add(input)
        guard writer.startWriting() else {throw writer.error ?? Issue("start")}
        writer.startSession(atSourceTime:.zero)
        var pts=[Double](),tick:Int64=0
        for j in 0..<207 {
            while !input.isReadyForMoreMediaData {
                if writer.status == .failed {throw writer.error ?? Issue("writer")}
                try await Task.sleep(nanoseconds:1_000_000)
            }
            var buffer:CVPixelBuffer?
            guard let pool=adaptor.pixelBufferPool,
                  CVPixelBufferPoolCreatePixelBuffer(nil,pool,&buffer)==kCVReturnSuccess,let pixel=buffer else{throw Issue("pool")}
            CVPixelBufferLockBaseAddress(pixel,[])
            let ptr=CVPixelBufferGetBaseAddress(pixel)!.assumingMemoryBound(to:UInt8.self)
            let pitch=CVPixelBufferGetBytesPerRow(pixel)
            for y in 0..<128 {
                for x in 0..<192 {
                    let k=y*pitch+x*4
                    let shade:UInt8=j==105 ? 250:(j<60 ? 28:147)
                    ptr[k]=shade;ptr[k+1]=shade;ptr[k+2]=shade;ptr[k+3]=255
                }
            }
            CVPixelBufferUnlockBaseAddress(pixel,[])
            let time=CMTime(value:tick,timescale:600)
            guard adaptor.append(pixel,withPresentationTime:time) else {throw writer.error ?? Issue("append")}
            pts.append(time.seconds)
            tick += j%3==0 ? 20:10
        }
        input.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed else{throw writer.error ?? Issue("finish")}
        let scan=try FrameScan.analyze(url,label:"Synthetic VFR"){_ in}
        guard scan.count==207,scan.expected==207,scan.beats.isEmpty else{throw Issue("sample count")}
        for i in pts.indices where abs(pts[i]-scan.points[i].t)>0.001 {throw Issue("bad timestamp \(i)")}
        guard scan.flashes==1,scan.cuts.count==1,scan.points[60].cut,
              scan.points[105].m.flash != 0,!scan.points[106].cut else{throw Issue("cut or flash recovery misclassified")}
        print("PASS \(scan.count)/207 display frames, exact variable timestamps, holds, cut and one-frame flash.")
    }
}
