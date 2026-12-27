import Foundation

struct RevisionInfo:Identifiable,Codable {
    var id=UUID()
    var when=Date()
    var note:String
    var manual:Bool
    var project:MovieProject
}
struct Summary:Codable, Identifiable {
    var id:UUID
    var name:String
    var folder:String
    var date:Date
    var duration:Double
    var poster:Source?
    var firstSample:Double
    var archived=false
    init(_ p:MovieProject,deleted:Bool=false) {
        id=p.id;name=p.name;folder=p.folder;date=p.modified;duration=p.seconds;archived=deleted
        let first=p.lanes.filter{$0.role == .picture}.compactMap{p.ordered($0.id).first}.first
        poster=p.source(first?.asset)
        firstSample=first?.map.at(0.15) ?? 0
        poster?.wave=[];poster?.beats=[];poster?.drops=[];poster?.bass=[]
    }
}
struct Depot {
    let root:URL
    let cache:URL
    static var device:Depot {
        let fm=FileManager.default
        return Depot(root:fm.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("SosyEdit-v1",isDirectory:true),
                     cache:fm.urls(for:.cachesDirectory,in:.userDomainMask)[0].appendingPathComponent("Render-v1",isDirectory:true))
    }
    private let fm=FileManager.default
    func dir(_ id:UUID)->URL{root.appendingPathComponent(id.uuidString,isDirectory:true)}
    func media(_ id:UUID)->URL{dir(id).appendingPathComponent("Originals",isDirectory:true)}
    func versions(_ id:UUID)->URL{dir(id).appendingPathComponent("Versions",isDirectory:true)}
    func original(_ id:UUID,_ m:Source)->URL{media(id).appendingPathComponent(m.name)}
    func temp(_ id:UUID)->URL{cache.appendingPathComponent(id.uuidString,isDirectory:true)}
    func scratch(_ id:UUID,_ m:Source,_ ext:String)->URL{temp(id).appendingPathComponent(m.name+"."+ext)}
    func prepare(_ id:UUID)throws {
        for u in [root,media(id),versions(id),temp(id)] {
            try fm.createDirectory(at:u,withIntermediateDirectories:true)
        }
        #if os(iOS)
        var url=root,attrs=URLResourceValues();attrs.isExcludedFromBackup=true
        try url.setResourceValues(attrs)
        #endif
    }
    func capacity(_ id:UUID)throws->Int64 {
        try prepare(id)
        return (try fm.attributesOfFileSystem(forPath:dir(id).path)[.systemFreeSize] as? NSNumber)?.int64Value ?? 0
    }
    func bytes(_ u:URL)->Int64 {
        guard let walk=fm.enumerator(at:u,includingPropertiesForKeys:[.isRegularFileKey,.fileSizeKey]) else{return 0}
        var size:Int64=0
        for case let file as URL in walk {
            if let v=try? file.resourceValues(forKeys:[.isRegularFileKey,.fileSizeKey]),v.isRegularFile==true {size+=Int64(v.fileSize ?? 0)}
        }
        return size
    }
    func save(_ p:MovieProject,prior:MovieProject?=nil,note:String="")throws {
        try p.check();try prepare(p.id)
        let enc=JSONEncoder()
        let data=try enc.encode(p)
        guard data.count<=96*1024*1024 else{throw Issue("Project metadata is too large")}
        if let prior,prior.id==p.id {try snapshot(prior,note:note,manual:false)}
        try data.write(to:dir(p.id).appendingPathComponent("Project.json"),options:.atomic)
        try? enc.encode(Summary(p)).write(to:dir(p.id).appendingPathComponent("Card.json"),options:.atomic)
    }
    func read(_ id:UUID)throws->MovieProject {
        let u=dir(id).appendingPathComponent("Project.json")
        let p=try JSONDecoder().decode(MovieProject.self,from:Data(contentsOf:u))
        guard p.id==id else{throw Issue("Project ID mismatch")}
        try p.check();return p
    }
    func list()throws->[Summary] {
        if !fm.fileExists(atPath:root.path) {return []}
        var cards=[Summary]()
        for url in try fm.contentsOfDirectory(at:root,includingPropertiesForKeys:nil) {
            guard let id=UUID(uuidString:url.lastPathComponent) else{continue}
            let card=url.appendingPathComponent("Card.json")
            var summary=try? JSONDecoder().decode(Summary.self,from:Data(contentsOf:card))
            if summary==nil,let p=try? read(id){summary=Summary(p)}
            guard var row=summary,row.id==id else{continue}
            row.archived=fm.fileExists(atPath:url.appendingPathComponent("Deleted").path)
            cards.append(row)
        }
        return cards.sorted{$0.date>$1.date}
    }
    func trash(_ id:UUID,deleted:Bool)throws {
        let flag=dir(id).appendingPathComponent("Deleted")
        if deleted {try Data().write(to:flag,options:.atomic)}
        else if fm.fileExists(atPath:flag.path){try fm.removeItem(at:flag)}
    }
    func emptyTrash(_ id:UUID)throws {
        guard fm.fileExists(atPath:dir(id).appendingPathComponent("Deleted").path) else{throw Issue("Move to Trash first")}
        try fm.removeItem(at:dir(id))
        try? fm.removeItem(at:temp(id))
    }
    func flush(_ id:UUID)throws {
        if fm.fileExists(atPath:temp(id).path) {try fm.removeItem(at:temp(id))}
        try prepare(id)
    }
    func snapshot(_ p:MovieProject,note:String,manual:Bool=true)throws {
        try prepare(p.id)
        let v=RevisionInfo(note:String(note.prefix(160)),manual:manual,project:p)
        let prefix=manual ? "save_":"auto_"
        let name=prefix+String(Int(Date().timeIntervalSince1970*1000))+"_"+v.id.uuidString+".json"
        try JSONEncoder().encode(v).write(to:versions(p.id).appendingPathComponent(name),options:.atomic)
        if !manual {
            let files=try fm.contentsOfDirectory(at:versions(p.id),includingPropertiesForKeys:nil)
            let old=files.filter{$0.lastPathComponent.hasPrefix("auto_")}.sorted{$0.lastPathComponent>$1.lastPathComponent}.dropFirst(30)
            for item in old {try? fm.removeItem(at:item)}
        }
    }
    func history(_ id:UUID)throws->[RevisionInfo] {
        let files=try fm.contentsOfDirectory(at:versions(id),includingPropertiesForKeys:nil)
        return files.compactMap{f -> RevisionInfo? in
            guard f.pathExtension=="json",let data=try? Data(contentsOf:f),let rev=try? JSONDecoder().decode(RevisionInfo.self,from:data),rev.project.id==id else{return nil}
            return rev
        }.sorted{$0.when>$1.when}
    }
    func duplicate(_ id:UUID)throws->MovieProject {
        var p=try read(id)
        p.id=UUID();p.name=String(p.name.prefix(148))+" (2)";p.modified=Date()
        try prepare(p.id)
        do {
            for m in p.sources {try fm.copyItem(at:original(id,m),to:original(p.id,m))}
            try save(p)
        }catch{try? fm.removeItem(at:dir(p.id));throw error}
        return p
    }
    func copy(_ url:URL,project:UUID)throws->URL {
        try prepare(project)
        let ext=String(url.pathExtension.filter{$0.isLetter || $0.isNumber}.prefix(12))
        let file=media(project).appendingPathComponent(UUID().uuidString+"."+(ext.isEmpty ? "data":ext))
        guard try url.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey]).isRegularFile==true else{throw Issue("Please select a regular file")}
        try fm.copyItem(at:url,to:file)
        return file
    }

    // Streaming document. Names come solely from checked UUIDs in the manifest.
    // Caches, private paths, credentials and external model packages never travel with a project.
    private static let magic=Data("SOSYEDIT1\n".utf8)
    private func transfer(_ input:FileHandle,_ output:FileHandle,_ length:UInt64)throws {
        var remain=length
        while remain>0 {
            try Task.checkCancellation()
            let k=Int(min(1_048_576,remain))
            guard let data=try input.read(upToCount:k),!data.isEmpty else {throw Issue("Truncated package")}
            try output.write(contentsOf:data);remain-=UInt64(data.count)
        }
    }
    private func writer(_ path:URL)throws->FileHandle {
        guard fm.createFile(atPath:path.path,contents:nil) else{throw Issue("Cannot create local document")}
        return try FileHandle(forWritingTo:path)
    }
    func pack(_ p:MovieProject,to path:URL)throws {
        try p.check()
        guard !fm.fileExists(atPath:path.path) else {throw Issue("Destination exists")}
        let out=try writer(path)
        var done=false
        defer{try? out.close();if !done {try? fm.removeItem(at:path)}}
        func number(_ n:UInt64)throws{var x=n.bigEndian;try withUnsafeBytes(of:&x){try out.write(contentsOf:Data($0))}}
        let data=try JSONEncoder().encode(p)
        try out.write(contentsOf:Self.magic);try number(UInt64(data.count));try out.write(contentsOf:data)
        for m in p.sources {
            let file=try FileHandle(forReadingFrom:original(p.id,m))
            defer{try? file.close()}
            let n=try file.seekToEnd();try file.seek(toOffset:0)
            try number(n);try transfer(file,out,n)
        }
        try out.synchronize();done=true
    }
    func unpack(_ url:URL)throws->MovieProject {
        let input=try FileHandle(forReadingFrom:url);defer{try? input.close()}
        let total=try input.seekToEnd();try input.seek(toOffset:0)
        func exact(_ n:Int)throws->Data {
            guard let d=try input.read(upToCount:n),d.count==n else{throw Issue("Truncated document")}
            return d
        }
        func number()throws->UInt64 {try exact(8).reduce(0){($0<<8)|UInt64($1)}}
        guard try exact(Self.magic.count)==Self.magic else{throw Issue("Not a Sosy Edit AI document")}
        let length=try number()
        guard length>0,length<=96*1024*1024 else{throw Issue("Manifest is too large")}
        var p=try JSONDecoder().decode(MovieProject.self,from:exact(Int(length)))
        p.id=UUID();p.modified=Date()
        try p.check()
        for option in p.options {var edit=p;edit.options=[];edit.clips=option.clips;try edit.check()}
        guard Set(p.sources.map{$0.name}).count==p.sources.count else{throw Issue("Duplicate media")}
        var done=false
        defer{if !done {try? fm.removeItem(at:dir(p.id));try? fm.removeItem(at:temp(p.id))}}
        guard total<UInt64(max(0,try capacity(p.id)-8_388_608)) else{throw Issue("Insufficient disk space")}
        for m in p.sources {
            let size=try number(),position=try input.offset()
            guard position<=total,size<=total-position else{throw Issue("Invalid media length")}
            let out=try writer(original(p.id,m))
            defer{try? out.close()}
            try transfer(input,out,size)
        }
        guard try input.offset()==total else{throw Issue("Unexpected package data")}
        try save(p);done=true
        return p
    }
}
