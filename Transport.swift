import Foundation
import SwiftUI
import UIKit
import AVFoundation
import CoreImage

func offline<T>(_ body:@escaping @Sendable ()async throws->T)async throws->T {
    try Task.checkCancellation()
    let task=Task.detached(priority:.userInitiated,operation:body)
    return try await withTaskCancellationHandler(operation:{try await task.value},onCancel:{task.cancel()})
}

private actor PreviewEngine {
    private var renderer:Renderer?
    private var current=UUID()
    private let context=renderingContext()
    func frame(_ n:Int,original:Bool,revision:UUID,project:MovieProject,depot:Depot,
               scans:[UUID:Footage],edge:Int,proxy:Bool,dim:Bool)throws->CGImage {
        try autoreleasepool {
            if revision != current || renderer==nil {
                renderer=nil
                renderer=try Renderer(project:project,depot:depot,scans:scans,size:project.format.canvas(edge),proxy:proxy,dim:dim,context:context)
                current=revision
            }
            guard let renderer else{throw Issue("Preview unavailable")}
            return try renderer.preview(n,original:original)
        }
    }
    func clear(){renderer=nil;context.clearCaches()}
}

private struct AudioVersion:Equatable {
    struct Strip:Equatable {
        let name:String
        let timing:[Key]
        let start:Int
        let length:Int
        let sound:Sound
    }
    let id:UUID
    let frames:Int
    let fps:Int
    let strips:[Strip]
    init(_ p:MovieProject){
        id=p.id;frames=p.duration;fps=p.fps
        strips=AudioBus.audible(p).map{Strip(name:p.source($0.asset)?.name ?? "",timing:$0.map,start:$0.start,length:$0.frames,sound:$0.sound)}
    }
}

@MainActor final class Transport:NSObject,ObservableObject {
    @Published private(set) var frame=0
    @Published private(set) var image:CGImage?
    @Published private(set) var playing=false
    @Published private(set) var comparing=false
    @Published private(set) var preparation:Double?
    @Published var issue:String?
    private var engine=PreviewEngine()
    private var link:CADisplayLink?
    private var revision=UUID()
    private var working=false
    private var again=false
    private var p=MovieProject(name:"")
    private var depot=Depot.device
    private var scans=[UUID:Footage]()
    private var sound:AVAudioPlayer?
    private var soundURL:URL?
    private var version:AudioVersion?
    private var mix:Task<Void,Never>?
    private var playID=UUID()
    private var anchor=0.0
    private var edge=360
    private var useProxy=true
    private var dim=false
    private var total=0
    private var lastError=""
    func load(_ project:MovieProject,depot:Depot,scans:[UUID:Footage],at position:Int?=nil) {
        pause()
        let previousProject=p.id
        p=project;total=p.duration;self.depot=depot;self.scans=scans
        if previousProject != p.id {image=nil;dropAudio()}
        revision=UUID();lastError=""
        let preferred=UserDefaults.standard.integer(forKey:"previewEdge")
        edge=[270,360,540,720].contains(preferred) ? preferred:360
        useProxy=UserDefaults.standard.object(forKey:"proxies") as? Bool ?? true
        dim=UserDefaults.standard.bool(forKey:"dimFlashes")
        if total==0 {image=nil;frame=0;dropAudio();return}
        seek(position ?? frame)
    }
    func releaseAll(){
        pause();dropAudio()
        revision=UUID();total=0;scans=[:];frame=0;image=nil;again=false;comparing=false;issue=nil;p=MovieProject(name:"")
        let old=engine
        Task {await old.clear()}
    }
    func dropAudio(){
        sound?.stop();sound=nil;version=nil
        if let soundURL {try? FileManager.default.removeItem(at:soundURL)}
        soundURL=nil
    }
    func seek(_ n:Int) {
        let target=n.clamped(0,max(0,total-1))
        if playing {
            let t=Double(target)/Double(p.fps)
            sound?.currentTime=t;anchor=CACurrentMediaTime()-t
        }
        frame=target;paint()
    }
    func compare(_ yes:Bool) {
        if comparing != yes {comparing=yes;paint()}
    }
    private func paint() {
        guard total>0 else{return}
        if working {again=true;return}
        working=true
        let rev=revision,n=frame,raw=comparing
        Task {
            do {
                let result=try await engine.frame(n,original:raw,revision:rev,project:p,depot:depot,scans:scans,edge:edge,proxy:useProxy,dim:dim)
                if rev==revision && comparing==raw && (playing || n==frame) {image=result}
            } catch {
                if rev==revision && lastError != error.localizedDescription {
                    pause();image=nil;lastError=error.localizedDescription;issue=lastError
                }
            }
            working=false
            if again {again=false;paint()}
        }
    }
    func toggle(){
        if playing || preparation != nil {pause();return}
        guard total>0 else{return}
        if frame>=total-1 {seek(0)}
        let needed=AudioVersion(p)
        if version==needed && sound != nil {begin();return}
        dropAudio()
        if needed.strips.isEmpty {begin();return}
        let movie=p,store=depot,token=UUID()
        playID=token;preparation=0
        let url=store.temp(p.id).appendingPathComponent("preview-"+token.uuidString+".caf")
        mix=Task {
            do {
                try await offline {
                    try AudioBus.mix(movie,depot:store,out:url){progress in
                        Task { @MainActor [weak self] in
                            guard let self,self.playID==token,self.preparation != nil else{return}
                            self.preparation=progress
                        }
                    }
                }
                try Task.checkCancellation()
                guard playID==token else{throw CancellationError()}
                sound=try AVAudioPlayer(contentsOf:url)
                soundURL=url;version=needed;preparation=nil;mix=nil
                begin()
            } catch {
                try? FileManager.default.removeItem(at:url)
                if playID==token {mix=nil;preparation=nil;if !(error is CancellationError) {issue=error.localizedDescription}}
            }
        }
    }
    private func begin(){
        do {
            let t=Double(frame)/Double(p.fps)
            if let sound {
                let session=AVAudioSession.sharedInstance()
                try session.setCategory(.playback,mode:.moviePlayback)
                try session.setActive(true)
                sound.currentTime=t;sound.prepareToPlay()
                guard sound.play() else{throw Issue("Audio playback could not start")}
            }
            anchor=CACurrentMediaTime()-t
            let display=CADisplayLink(target:self,selector:#selector(tick))
            let maximum=Float(min(120,UIApplication.shared.connectedScenes.compactMap{($0 as? UIWindowScene)?.screen.maximumFramesPerSecond}.max() ?? 60))
            display.preferredFrameRateRange=CAFrameRateRange(minimum:min(Float(p.fps),maximum),maximum:maximum,preferred:maximum)
            display.add(to:.main,forMode:.common);link=display;playing=true
        } catch {pause();issue=error.localizedDescription}
    }
    @objc private func tick(){
        let elapsed=sound?.isPlaying==true ? sound!.currentTime:CACurrentMediaTime()-anchor
        let n=max(0,Int(floor(elapsed*Double(p.fps))))
        if n>=total {
            if p.loop {seek(0);sound?.play()}
            else{pause();seek(total-1)}
        } else if n != frame {frame=n;paint()}
    }
    func pause(){
        playID=UUID();mix?.cancel();mix=nil;preparation=nil
        link?.invalidate();link=nil;sound?.pause();playing=false
    }
}
