import Foundation

struct Draft:Identifiable,Codable {
    var id:UUID
    var name:String
    var modified:Date
    var active:Int
    var alternatives:[Score]
    var clips:[String]
    var reference:String?
    var audio:String?
    var seconds:Double
    var selected:Int
    var fps:Int
    var locale:String
    var automatic:Bool
    var fileNames:Set<String> {Set(clips+[reference,audio].compactMap{$0})}
    var length:Double {alternatives.indices.contains(active) ? alternatives[active].total:0}
    func validate()throws {
        guard alternatives.indices.contains(active),!clips.isEmpty,alternatives.count<=3,
              seconds.isFinite,seconds>0,seconds<=180, [30,60].contains(fps) else{throw Issue("Proje biçimi tanınamadı.")}
        for edit in alternatives {
            guard looks.indices.contains(edit.look),edit.fx.allSatisfy({effects.indices.contains($0)}),
                  edit.shots.allSatisfy({clips.indices.contains($0.source) && $0.start>=0 && $0.length>0 && $0.rate>0})
                  else{throw Issue("Bu projenin zaman çizelgesi eksik.")}
        }
        for file in fileNames {guard Vault.permitted(file) else {throw Issue("Medya yolu geçersiz.")}}
    }
}
struct DraftSummary:Identifiable {
    let id:UUID
    let name:String
    let modified:Date
    let duration:Double
    let count:Int
    let first:URL?
    let time:Double
}
// Imported files are private app copies. Project JSON never contains image bitmaps
// or full analysis arrays and is written in one atomic operation.
enum Vault {
    static var root:URL {
        FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("AnimeFlow",isDirectory:true)
    }
    static var bin:URL {root.appendingPathComponent("Media",isDirectory:true)}
    static var docs:URL {root.appendingPathComponent("Edits",isDirectory:true)}
    static var cache:URL {
        FileManager.default.urls(for:.cachesDirectory,in:.userDomainMask)[0].appendingPathComponent("Frames-v3",isDirectory:true)
    }
    static func prepare()throws {
        for folder in [bin,docs,cache] {
            try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        }
        #if os(iOS)
        var values=URLResourceValues();values.isExcludedFromBackup=true
        var url=root
        try url.setResourceValues(values)
        #endif
    }
    static func permitted(_ name:String)->Bool {
        let n=name as NSString
        return !name.contains("/") && !name.contains("\\") && UUID(uuidString:n.deletingPathExtension) != nil
    }
    static func asset(_ name:String)throws->URL {
        guard permitted(name) else {throw Issue("Geçersiz dosya adı.")}
        let url=bin.appendingPathComponent(name)
        guard FileManager.default.fileExists(atPath:url.path) else{throw Issue("Bu projedeki bir medya kopyası bulunamadı.")}
        return url
    }
    static func ingest(_ original:URL)throws->URL {
        try prepare()
        let ext=original.pathExtension.filter{$0.isLetter || $0.isNumber}
        let name=UUID().uuidString+(ext.isEmpty ? "":"."+String(ext.prefix(10)))
        let dest=bin.appendingPathComponent(name)
        try FileManager.default.copyItem(at:original,to:dest)
        return dest
    }
    static func location(_ id:UUID)->URL {docs.appendingPathComponent(id.uuidString+".json")}
    static func write(_ draft:Draft)throws {
        try prepare();try draft.validate()
        let data=try JSONEncoder().encode(draft)
        try data.write(to:location(draft.id),options:.atomic)
    }
    static func read(_ id:UUID)throws->Draft {
        let draft=try JSONDecoder().decode(Draft.self,from:Data(contentsOf:location(id)))
        try draft.validate()
        guard draft.id==id else{throw Issue("Proje kimliği geçersiz.")}
        return draft
    }
    static func list()throws->[Draft] {
        try prepare()
        let files=try FileManager.default.contentsOfDirectory(at:docs,includingPropertiesForKeys:nil)
        return files.compactMap{url -> Draft? in
            guard url.pathExtension=="json",let id=UUID(uuidString:url.deletingPathExtension().lastPathComponent) else{return nil}
            return try? read(id)
        }.sorted{$0.modified>$1.modified}
    }
    static func summaries()throws->[DraftSummary] {
        try list().map{d in
            let item=d.alternatives[d.active].shots.first
            let source=item?.source ?? 0
            let url=try? asset(d.clips[source])
            return DraftSummary(id:d.id,name:d.name,modified:d.modified,duration:d.length,count:d.clips.count,
                                first:url,time:(item?.start ?? 0)+min(0.10,(item?.length ?? 0)*0.15))
        }
    }
    static func cacheLocation(_ file:String)->URL {cache.appendingPathComponent(file+".json")}
    static func store(_ f:Footage) {
        guard f.count<=36000,permitted(f.url.lastPathComponent),!Task.isCancelled else{return}
        if let data=try? JSONEncoder().encode(f) {
            try? data.write(to:cacheLocation(f.url.lastPathComponent),options:.atomic)
        }
    }
    static func cached(_ file:URL)->Footage? {
        let name=file.lastPathComponent
        guard permitted(name),FileManager.default.fileExists(atPath:file.path),
              let data=try? Data(contentsOf:cacheLocation(name),options:.mappedIfSafe),
              var value=try? JSONDecoder().decode(Footage.self,from:data),
              value.expected==value.count,value.count>0,value.length>0,value.url.lastPathComponent==name else{return nil}
        value.url=file;return value
    }
    static func discard(_ id:UUID,protect:Set<String>)throws {
        let old=try read(id)
        let documents=try list()
        var keep=protect
        for other in documents where other.id != id {keep.formUnion(other.fileNames)}
        try FileManager.default.removeItem(at:location(id))
        for name in old.fileNames.subtracting(keep) where permitted(name) {
            try? FileManager.default.removeItem(at:bin.appendingPathComponent(name))
            try? FileManager.default.removeItem(at:cacheLocation(name))
        }
    }
    static func cleanUnused(_ names:Set<String>,protect:Set<String>) {
        guard !names.isEmpty,let docs=try? list() else{return}
        var keep=protect
        for document in docs {keep.formUnion(document.fileNames)}
        for file in names.subtracting(keep) where permitted(file) {
            try? FileManager.default.removeItem(at:bin.appendingPathComponent(file))
            try? FileManager.default.removeItem(at:cacheLocation(file))
        }
    }
}
