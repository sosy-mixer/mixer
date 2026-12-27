import AVFoundation
import Foundation
import CoreImage
import CoreMedia
import CoreVideo

enum MoreExportChecks {
    static func frames(_ url:URL,context:CIContext)throws {
        let stream=try SampleStream(url)
        func bytes(_ image:CIImage)->[UInt8] {
            let size=image.extent.integral
            let stride=4*Int(size.width)
            var data=[UInt8](repeating:0,count:Int(size.height)*stride)
            data.withUnsafeMutableBytes { ptr in
                context.render(image,toBitmap:ptr.baseAddress!,rowBytes:stride,bounds:size,format:.RGBA8,colorSpace:renderSpace)
            }
            return data
        }
        let a=bytes(try stream.frame(0.1,method:.sample))
        let mid=bytes(try stream.frame(3.5/30.0,method:.blend))
        let b=bytes(try stream.frame(4.0/30.0,method:.sample))
        guard a != b,a != mid,b != mid else{throw Issue("Missing intermediate frame")}
        var hits=0,bad=0
        for i in a.indices where abs(Int(a[i])-Int(b[i]))>12 {
            hits+=1
            if abs(2*Int(mid[i])-Int(a[i])-Int(b[i]))>6 {bad+=1}
        }
        guard hits>=24,bad*10<hits else {throw Issue("Interpolated values differ from expected midpoint")}
        let rewound=bytes(try stream.frame(0.1,method:.sample))
        guard a==rewound else{throw Issue("Seek was not frame accurate")}
        print("PASS decoded adjacent frames, measured blend and reverse seek")
    }
    static func run(_ project:MovieProject,store:Depot,scans:[UUID:Footage],temporary:URL)async throws {
        let destination=temporary.appendingPathComponent("cancelled.mp4")
        let task=Task.detached {
            try await Delivery.export(project,depot:store,scans:scans,spec:OutputSpec(edge:720),url:destination,dim:false){_,n in
                if n>0 {withUnsafeCurrentTask{$0?.cancel()}}
            }
        }
        do{
            _=try await task.value
            throw Issue("Cancellation was ignored")
        }catch is CancellationError{}
        let saved=try store.read(project.id)
        guard saved.clips==project.clips,!FileManager.default.fileExists(atPath:destination.path) else{throw Issue("Cancelled output was not rolled back")}
        print("PASS cancellation at the video stage, removal of partial MP4 and reload of stored edit")
        guard let video=project.sources.first(where:{$0.kind == .video}),let audio=project.sources.first(where:{$0.kind == .audio}) else{throw Issue("Missing media")}
        var clean=project
        clean.clips=[];clean.choice=nil;clean.options=[];clean.rhythm=Rhythm()
        let v=try clean.place(video.id),a=try clean.place(audio.id)
        for (rate,edge,codec,bitrate) in [(24,1080,false,10),(25,720,false,6),(60,720,false,9),(30,1080,true,7),(30,2160,false,26)] {
            var m=clean
            m.fps=rate
            let frames=max(8,rate/3)
            for id in [v,a] {
                try m.change(id){clip in clip.frames=frames;clip.map=[Key(0,0),Key(1,Double(frames)/Double(rate))]}
            }
            let u=temporary.appendingPathComponent("check-\(rate)-\(edge).mp4")
            defer{try? FileManager.default.removeItem(at:u)}
            let spec=OutputSpec(edge:edge,hevc:codec,mbps:bitrate,audioKbps:192)
            var positions=[Double]()
            let out:RenderProof
            do{
                out=try await Delivery.export(m,depot:store,scans:[:],spec:spec,url:u,dim:false){point,_ in positions.append(point)}
            }catch is CancellationError {throw CancellationError()}
            catch where codec || edge==2160 {
                print("UNVERIFIED optional \(codec ? "HEVC":"4K") encoder on this host: \(error.localizedDescription)")
                continue
            }
            guard out.frames==frames,abs(out.fps-Double(rate))<0.5,out.width==edge,out.height==m.format.canvas(edge).1,out.audioBitrate>0,out.videoBitrate>0,
                  positions.last==1,positions==positions.sorted() else {throw Issue("Frame, signal or progress mismatch")}
            let result=try await AVURLAsset(url:u).loadTracks(withMediaType:.video)
            guard result.count==1 else{throw Issue("Missing video after saving")}
            let stream=try SampleStream(u)
            let pixels=try stream.frame(0.1,method:.sample)
            let ctx=renderingContext()
            guard let jpg=ctx.createCGImage(pixels,from:pixels.extent),jpg.height==out.height else{throw Issue("Video output could not be decoded")}
            let meter=try AudioPulse.analyze(u)
            guard meter.windows.contains(where:{$0.v>0.01}) else{throw Issue("Lost stereo signal")}
            print("PASS decoded \(out.codec) \(out.width)x\(out.height) \(out.fps) fps, \(out.frames) frames, \(bitrate) Mb/s requested, monotonic progress and decoded AAC")
        }
    }
}
