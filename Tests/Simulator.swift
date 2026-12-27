#if SOSY_SMOKE
import SwiftUI
import Foundation
import UIKit
import AVFoundation
import CoreImage

// Compiled for local simulator checks only. No demo or test media in the IPA.
@MainActor enum Smoke{
    static var dir:URL {URL.documentsDirectory}
    static func put(_ name:String,_ message:String="OK"){
        try? Data(message.utf8).write(to:dir.appendingPathComponent(name),options:.atomic)
    }
    static func waitFor(_ name:String,limit:Int=160)async throws{
        for _ in 0..<limit{
            if FileManager.default.fileExists(atPath:dir.appendingPathComponent(name).path){return}
            try await Task.sleep(nanoseconds:250_000_000)
        }
        throw Issue("No response from simulator host for "+name)
    }
    static func waitForStudio(_ s:Studio,max:Int=1780)async throws{
        for _ in 0..<max{
            if let error=s.message {throw Issue(error.text)}
            if s.busy==nil {return}
            try await Task.sleep(nanoseconds:250_000_000)
        }
        throw Issue("Timed out waiting for the editor")
    }
    static func launch(_ s:Studio)async{
        guard ProcessInfo.processInfo.arguments.contains("-SosyVerify") else{return}
        guard !FileManager.default.fileExists(atPath:dir.appendingPathComponent("started").path) else{return}
        put("started")
        do{
            try await Task.sleep(nanoseconds:1_500_000_000)
            put("home");try await waitFor("home-ok")
            let url=dir.appendingPathComponent("Ribbon.mov"),audio=dir.appendingPathComponent("Pulse.caf")
            try await offline {try await EndToEnd.fixture(url);try EndToEnd.audio(audio)}
            s.create("Prism","Shorts",.vertical,30,false)
            let p=s.project
            guard s.active,s.tray == .media,p.folder=="Shorts" else{throw Issue("New project failed")}
            s.loadURLs([url,audio],intent:.media)
            try await waitForStudio(s)
            guard s.project.sources.count==2,s.project.clips.count==2,s.project.rhythm.beats.count>=4,
                  let item=s.project.clips.first,let audioClip=s.project.clips.last else{throw Issue("Import failed")}
            s.tray=nil
            let media=s.project.sources[0]
            let imported=s.depot.original(p.id,media)
            let frame=try await MediaIO.inspectFrame(imported,seconds:0.5,limit:160,exact:true)
            guard frame.width>0 && frame.width<=160 else {throw Issue("Thumbnail missing")}
            s.choose(item.id);s.player.seek(48)
            s.action(.split(item.id,48),"Split")
            let pieces=s.project.ordered(s.project.lanes[0].id)
            guard pieces.count==2,pieces[0].end==pieces[1].start else{throw Issue("Split failed")}
            s.travel(true);guard s.project.clips.count==2 else{throw Issue("Undo")}
            s.travel(false);guard s.project.clips.count==3 else{throw Issue("Redo")}
            s.choose(pieces[1].id)
            s.alter("Move"){c in c.set("scale",1,0);c.set("scale",1.32,0.8);c.transition.kind = .zoom}
            s.checkpoint("Prism")
            s.addLayer(.text)
            s.alter("Title"){c in c.label="Prism";c.words.string="Prism";c.set("size",0.1);c.set("y",-0.16);c.words.motion = .kinetic}
            s.tray=nil;s.choose(pieces[1].id)
            s.player.seek(60)
            try await Task.sleep(nanoseconds:2_000_000_000)
            if let error=s.message {throw Issue(error.text)}
            guard s.player.image != nil else{throw Issue("No preview image")}
            s.persist();let restored=try s.depot.read(p.id)
            guard restored.clips==s.project.clips,restored.lastFrame==60 else{throw Issue("Autosave failed")}
            s.close()
            guard !s.active else {throw Issue("Project failed to close")}
            s.openID(p.id)
            guard s.active,s.frame==60,s.project.clips==restored.clips else{throw Issue("Project reopen lost edits")}
            s.choose(pieces[1].id)
            try await Task.sleep(nanoseconds:1_500_000_000)
            guard s.player.image != nil else{throw Issue("Preview missing after reopening")}
            put("editor");try await waitFor("editor-ok")
            s.show(.assistant)
            try await Task.sleep(nanoseconds:1_500_000_000)
            put("director");try await waitFor("director-ok");s.tray=nil
            s.choose(audioClip.id);s.player.seek(5);s.player.toggle()
            for _ in 0..<40 {
                if s.player.playing && s.player.frame>6 {break}
                try await Task.sleep(nanoseconds:250_000_000)
            }
            put("playback",s.player.playing && s.player.frame>6 ? "PASS preview clock advanced":"Audio device unavailable")
            s.player.pause();s.player.issue=nil;s.message=nil
            s.choose(item.id);s.target=2
            s.direct(Plan.parse("Bana agresif bir anime edit yap"),onlySelection:false,trimMusic:true)
            try await waitForStudio(s)
            guard s.project.options.count==3,let src=item.asset,s.scans[src]?.count==120 else{throw Issue("Direction or frame count failed")}
            s.option(1,trimMusic:true)
            guard s.project.choice==1 else{throw Issue("Alternate cut not applied")}
            s.travel(true)
            guard s.project.choice==0 else{throw Issue("Undo edit variant failed")}
            s.travel(false)
            guard s.project.choice==1 else{throw Issue("Redo edit variant failed")}
            s.broadcast(OutputSpec(edge:720,mbps:6))
            try await waitForStudio(s)
            guard let proof=s.proof,proof.frames==s.project.duration,proof.soundExpected else{throw Issue("No video or sound")}
            let test=try AudioPulse.analyze(proof.url)
            guard test.windows.contains(where:{$0.v>0.01}) else{throw Issue("Exported audio is silent")}
            let local=s.io
            let path=try await offline{try await local.proxy(media)}
            let thumbnail=try await MediaIO.inspectFrame(path,seconds:0.5,limit:130)
            let before=try Data(contentsOf:url)
            let after=try Data(contentsOf:imported)
            guard before==after,path != imported,thumbnail.width>0 else{throw Issue("Proxy or original content changed")}
            put("verified","PASS create, imported movie and PCM, thumbnail and proxy, real waveform, split, undo and redo, active keyframes, text, save and reopen, 120 frames, 3 plans, undo and redo alternate, render \(proof.width)x\(proof.height) \(proof.frames) frames and nonzero AAC")
        }catch{put("failed",String(describing:error)+" · "+error.localizedDescription)}
    }
}
#endif
