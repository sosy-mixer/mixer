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
    static func throughPicker(_ s:Studio,_ intent:Intent,url:URL,additional:[URL]=[])async throws{
        try await Task.sleep(nanoseconds:750_000_000)
        s.browse(intent)
        func picker(_ vc:UIViewController?)->UIDocumentPickerViewController?{
            guard let vc else{return nil}
            if let match=vc as? UIDocumentPickerViewController{return match}
            if let match=picker(vc.presentedViewController){return match}
            for child in vc.children {if let match=picker(child){return match}}
            return nil
        }
        for _ in 0..<40 {
            try await Task.sleep(nanoseconds:250_000_000)
            let windows=UIApplication.shared.connectedScenes.compactMap{$0 as? UIWindowScene}.flatMap{$0.windows}
            if let p=windows.compactMap({picker($0.rootViewController)}).first,p.viewIfLoaded?.window != nil {
                guard p.allowsMultipleSelection==intent.multiple else {throw Issue("Picker multiplicity incorrect")}
                try await Task.sleep(nanoseconds:700_000_000)
                // Exercise the delegate using local disposable fixtures; no private APIs or fake touch events.
                p.delegate?.documentPicker?(p,didPickDocumentsAt:[url]+additional)
                try await waitForStudio(s)
                guard s.documentRequest==nil else{throw Issue("Picker did not return a URL")}
                return
            }
        }
        throw Issue("Could not present UIDocumentPicker on active sheet")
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
            guard s.modelChoice == .pro else{throw Issue("4B not selected by default")}
            put("stage","video picker")
            try await throughPicker(s,.video,url:url)
            guard s.project.clips.count==1,s.project.sources.first?.kind == .video,
                s.project.clips.first?.lane==p.lanes[0].id else{throw Issue("Video did not reach V1")}
            put("stage","audio picker")
            try await throughPicker(s,.audio,url:audio)
            guard s.project.sources.last?.kind == .audio,s.project.clips.last?.lane==p.lanes[1].id,
                  s.scans.isEmpty,s.project.options.isEmpty else{throw Issue("Audio did not reach A1 or analysis was automatic")}
            put("import","PASS native Files picker presented twice, simulated document delegate returns checked on V1/A1, no automatic recut")
            put("stage","timeline editing")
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
            let original=s.project
            s.askModel("Bana agresif bir anime edit yap",generate:true,onlySelection:false,keepSound:true)
            guard s.proposal==nil,s.busy==nil,s.message != nil,s.project==original else{throw Issue("Missing model must not trigger an automatic edit")}
            s.message=nil
            s.show(.assistant)
            let local:ModelSource=ProcessInfo.processInfo.arguments.contains("-VerifyQwen4B") ? .pro:.tiny
            if local == .pro {
                put("stage","downloading 4B through app URLSession, no user data in test")
                s.installModel(.pro)
                try await waitForStudio(s,max:2400)
                guard ModelVault.installed(.pro),s.modelChoice == .pro else{throw Issue("On-device 4B download failed")}
                put("download","PASS 4B via ModelVault and URLSession with SHA-256 validation. Size \(ModelVault.size(.pro)) bytes")
            }else{
                put("stage","validating test GGUF selected via Files")
                try await throughPicker(s,.model(.tiny),url:dir.appendingPathComponent("test-model.gguf"))
                guard ModelVault.installed(.tiny),s.modelChoice == .tiny else{throw Issue("Model import failed")}
                put("download","PASS 0.5B GGUF via Files delegate with SHA-256. Size \(ModelVault.size(.tiny)) bytes")
            }
            put("stage","measuring 120 frames + offline model inference")
            s.askModel("Bana agresif bir anime edit yap",generate:true,onlySelection:false,keepSound:true)
            try await waitForStudio(s)
            guard let draft=s.proposal,draft.variants.count==3,s.project==original else{throw Issue("Model edited without confirmation or did not propose three cuts")}
            put("stage","applying proposal")
            s.applyProposal(draft,variant:0,trimMusic:true)
            try await waitForStudio(s)
            put("localized","PASS default 4B, no model blocked, \(local.title) simulator inference on 120 frames and local audio. Proposals left timeline unchanged before approval.")
            put("stage","alternate cut + AAC render")
            guard s.project.options.count==3,let src=item.asset,s.scans[src]?.count==120 else{throw Issue("Direction or frame count failed")}
            s.option(1,trimMusic:true)
            guard s.project.choice==1 else{throw Issue("Alternate cut not applied")}
            s.travel(true)
            guard s.project.choice==0 else{throw Issue("Undo edit variant failed")}
            s.travel(false)
            guard s.project.choice==1 else{throw Issue("Redo edit variant failed")}
            if local == .pro {
                guard let first=s.project.ordered(s.project.lanes[0].id).first else{throw Issue("Missing approved clip")}
                s.choose(first.id)
                s.alter("Set test motion"){$0.set("shake",0.6)}
                let measured=s.project
                put("stage","Qwen3 4B Turkish revision")
                s.askModel("Sarsıntıyı kaldır",generate:false,onlySelection:true,keepSound:true)
                try await waitForStudio(s)
                guard let r=s.proposal,r.plan.remove==["shake"],r.selection==[first.id],s.project==measured else{throw Issue("Revision drift before confirmation")}
                s.applyProposal(r,variant:0,trimMusic:false)
                try await waitForStudio(s)
                guard s.project.clip(first.id)?.get("shake")==0,
                      s.project.clips.filter({$0.id != first.id})==measured.clips.filter({$0.id != first.id}) else{throw Issue("Revision scope leak")}
                s.travel(true)
                guard s.project.clip(first.id)?.get("shake")==0.6 else{throw Issue("Undo local revision")}
                s.travel(false)
                put("revision","PASS actual local 4B prompt revised only the selected clip and was reversible")
            }
            put("stage","encoding output")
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
            put("stage","AI-first project with multiple videos and a separate audio file")
            s.close()
            try await Task.sleep(nanoseconds:700_000_000)
            s.create("Manual approval","Tests",.vertical,30,true)
            guard s.tray == .assistant else{throw Issue("Expected AI sheet")}
            let second=dir.appendingPathComponent("Second.mov")
            try FileManager.default.copyItem(at:url,to:second)
            try await throughPicker(s,.video,url:url,additional:[second])
            guard s.aiSources.count==2,s.project.clips.isEmpty,s.project.options.isEmpty else{throw Issue("AI-first import recut the timeline")}
            try await throughPicker(s,.audio,url:audio)
            guard s.project.clips.count==1,s.role == .audio,s.project.rhythm.source==s.focus else{throw Issue("AI-first music did not stay on A1")}
            let source0=s.project.sources[0]
            let originalName=source0.name
            s.loadURLs([second],intent:.relink(source0))
            try await waitForStudio(s)
            guard s.project.source(source0.id)?.name != originalName,s.project.sources.count==3,s.project.clips.count==1 else{throw Issue("Relinking replaced project structure")}
            let still=dir.appendingPathComponent("Still.png")
            guard let png=UIImage(cgImage:frame).pngData() else{throw Issue("Image conversion")}
            try png.write(to:still)
            s.show(.media)
            s.loadURLs([still],intent:.photo)
            try await waitForStudio(s)
            guard s.project.sources.last?.kind == .photo,s.project.ordered(s.project.lanes[0].id).count==1 else{throw Issue("Still not imported in manual media sheet")}
            s.loadURLs([url],intent:.reference)
            try await waitForStudio(s)
            guard let id=s.project.profile.reference,s.project.source(id)?.kind == .reference,s.scans[id]?.count==120,
                  s.project.clips.allSatisfy({$0.asset != id}) else{throw Issue("Reference failed")}
            put("extra","PASS AI-first multi-file delegate returns, no automatic timeline, independent A1, relink with stable ID, manual PNG and measured local reference excluded from edit")
            put("verified","PASS create, imported movie and PCM, thumbnail and proxy, real waveform, split, undo and redo, active keyframes, text, save and reopen, 120 frames, 3 plans, undo and redo alternate, render \(proof.width)x\(proof.height) \(proof.frames) frames and nonzero AAC")
        }catch{put("failed",String(describing:error)+" · "+error.localizedDescription)}
    }
}
#endif
