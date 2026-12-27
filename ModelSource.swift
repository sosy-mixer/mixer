import Foundation

enum ModelSource:String,CaseIterable,Identifiable,Sendable {
    case pro="4"
    case standard="1.5"
    case tiny="0.5"
    var id:String{rawValue}
    var title:String {self == .pro ? "Qwen3 · 4B Instruct":"Qwen2.5 · "+rawValue+"B"}
    var file:String {self == .pro ? "Qwen3-4B-Instruct-2507-Q4_K_M.gguf":"qwen2.5-"+rawValue+"b-instruct-q4_k_m.gguf"}
    var bytes:Int64 {self == .pro ? 2_500_000_000:self == .tiny ? 491_000_000:1_120_000_000}
    var repository:String {self == .pro ? "https://huggingface.co/unsloth/Qwen3-4B-Instruct-2507-GGUF":"https://huggingface.co/Qwen/Qwen2.5-"+rawValue+"B-Instruct-GGUF"}
    var url:URL {URL(string:repository+"/resolve/main/"+file+"?download=true")!}
    var digest:String {
        switch self {
        case .pro:return "3605803b982cb64aead44f6c1b2ae36e3acdb41d8e46c8a94c6533bc4c67e597"
        case .tiny:return "74a4da8c9fdbcd15bd1f6d01d621410d31c6fc00986f5eb687824e7b93d7a9db"
        case .standard:return "6a1a2eb6d15622bf3c96857206351ba97e1af16c30d7a74ee38970e434e9407e"
        }
    }
}
struct LanguagePacket:Sendable {
    let text:String
    let grammar:String
    let tokens:Int
    static func protected(_ text:String,_ maxLength:Int)->String {
        let safe=text.unicodeScalars.filter{!CharacterSet.controlCharacters.contains($0)}
        return String(String(safe).prefix(maxLength)).replacingOccurrences(of:"<|",with:"‹").replacingOccurrences(of:"|>",with:"›")
    }
    static func chat(_ system:String,_ human:String)->String {
        "<|im_start|>system\n"+system+"<|im_end|>\n<|im_start|>user\n"+human+"<|im_end|>\n<|im_start|>assistant\n"
    }
    static func literal(_ s:String)->String {
        "\""+s.replacingOccurrences(of:"\\",with:"\\\\").replacingOccurrences(of:"\"",with:"\\\"")+"\""
    }
    static func one(_ strings:[String])->String {strings.map{literal("\""+$0+"\"")}.joined(separator:" | ")}
    static func choices(_ numbers:[Int])->String {numbers.map{literal(String($0))}.joined(separator:" | ")}
}

struct ModelCut:Codable,Equatable {
    var order:[Int]
    let speed:Int
    let beats:Int
    let effect:String
    let on:String
    let power:Int
    let transition:Join
    let grade:String
    let move:String

    static let rates=[60,75,90,100,115,125,150,175,200]
    static let accents=["zoomFlash","shakeZoom","punch","flash","shake","rgb","glow","motion","lines","impact","trail","bloom","none"]
    static let color=["natural","warm","cold","dark","soft","vivid","mono","style"]
    static let moves=["steady","push","pull","rush","slowIn","tilt"]
    static let moments=["beat","drop","cut","all"]
    var effects:[String] {
        switch effect{
        case "zoomFlash":return ["punch","flash"]
        case "shakeZoom":return ["shake","punch"]
        case "none":return []
        default:return [effect]
        }
    }
}

extension LanguagePacket {
    static func compose(prompt:String,look:Template,duration:Double,cards:[String],beats:Int,drops:[Double],tempo:Int,reference:String)->LanguagePacket {
        let directive=protected(prompt,460)
        let sceneIDs=choices(Array(cards.indices))
        let marks=(!drops.isEmpty ? ["drop"]:[])+(beats>0 ? ["beat"]:[])+["cut","all"]
        let stop=max(0,min(15,cards.count-1))
        let order=stop>0 ? "id (\",\" id){0,\(stop)}":"id"
        let g="""
        root ::= "[" plan1 "," plan2 "," plan3 "]"
        plan1 ::= opening power1 ending
        plan2 ::= opening power2 ending
        plan3 ::= opening power3 ending
        opening ::= \(literal("{\"order\":[")) \(order) \(literal("],\"speed\":")) rate \(literal(",\"beats\":")) span \(literal(",\"effect\":")) effect \(literal(",\"on\":")) moment \(literal(",\"power\":"))
        ending ::= \(literal(",\"transition\":")) join \(literal(",\"grade\":")) grade \(literal(",\"move\":")) motion "}"
        id ::= \(sceneIDs)
        rate ::= \(choices(ModelCut.rates))
        span ::= "1" | "2" | "3" | "4" | "6" | "8" | "12" | "16"
        effect ::= \(one(ModelCut.accents))
        moment ::= \(one(marks))
        power1 ::= "50" | "70" | "90"
        power2 ::= "65" | "85" | "100"
        power3 ::= "20" | "35" | "55"
        join ::= \(one(Join.allCases.map{$0.rawValue}))
        grade ::= \(one(ModelCut.color))
        motion ::= \(one(ModelCut.moves))
        """
        let guide="""
        You are an offline film editor. Read a Turkish or English creative brief. Return exactly three JSON cut plans. Choose the best take order using the measured shots. Each order is an array of different numeric IDs from the list. Include enough footage, never repeat an ID, omit dull shots. Start with strong action, vary your alternatives. The first is faithful, second bolder, third restrained. Use speed percent, beats per cut, one effect, its timing on beat/drop/cut/all, power percent, transition, grade, camera move. Use zoomFlash for zoom plus flash, shakeZoom for shake plus zoom. "drop geldiğinde" means on drop. If no drop is listed use beat or cut. Obey 'none' for no effects. No explanations.
        """
        let user="""
        Request: \(directive)
        Preferred style: \(look.rawValue). Limit: \(Int(duration)) seconds. Music \(tempo) BPM. Beats: \(beats). Drop seconds: \(drops.prefix(12).map{String(Int($0.rounded()))}.joined(separator:",")). \(reference)
        Each line: id, clip, seconds, motion, clarity, brightness, subject size, impact, importance, closest beat ms. Ratings 0-100.
        \(cards.joined(separator:"\n"))
        Return three plans for: \(directive)
        """
        return LanguagePacket(text:chat(guide,user),grammar:g,tokens:630)
    }
    static func revision(_ query:String,selection:String,hasDrops:Bool,hasBeats:Bool)->LanguagePacket {
        let scope=RevisionScope(query)
        let allowed=Param.fx+Param.color+["scale","opacity","rotation","x","y","sharp","denoise"]
        let props=scope.named.isEmpty ? allowed:Array(scope.named)
        let modes=["set","remove"]+(hasBeats ? ["beat"]:[])+(hasDrops ? ["drop"]:[])
        let g="""
        root ::= "[" op ("," op){0,5} "]"
        op ::= edit | change | rate | loop | none
        edit ::= \(literal("{\"op\":")) action \(literal(",\"key\":")) key \(literal(",\"value\":")) level "}"
        change ::= \(literal("{\"op\":\"transition\",\"key\":")) join "}"
        rate ::= \(literal("{\"op\":\"speed\",\"value\":")) speed "}"
        loop ::= \(literal("{\"op\":\"loop\",\"value\":")) ("0" | "1") "}"
        none ::= \(literal("{\"op\":\"unsupported\"}"))
        level ::= "-1" | "-0.5" | "-0.2" | "0" | "0.1" | "0.2" | "0.3" | "0.4" | "0.5" | "0.6" | "0.7" | "0.8" | "0.9" | "1" | "1.1" | "1.2" | "1.5" | "2"
        speed ::= "0.5" | "0.75" | "0.9" | "1" | "1.1" | "1.25" | "1.5" | "2"
        key ::= \(one(Array(Set(props)).sorted()))
        action ::= \(one(modes))
        join ::= \(one(Join.allCases.map{$0.rawValue}))
        """
        let system="""
        Translate a Turkish or English edit request to a minimal JSON array. Only include the requested changes, one per property. Use {"op":"remove","key":"shake","value":0} to remove shake. Use {"op":"set","key":"glow","value":0.5} for moderate glow. Use op beat or drop with key punch for timed zoom and flash for white flash. Timed effects have intensity 0 to 1. "sarsıntı" means shake, "parlama" is glow, "flaş" means flash, "kaldır" means remove, "yavaşlat" is speed below 1. Use op speed, transition or loop as needed. No unsupported actions. If impossible return unsupported. No prose.
        """
        let hints="Allowed controls: "+(scope.named.union(scope.extras).sorted().joined(separator:", "))
        return LanguagePacket(text:chat(system,selection+"\n"+hints+"\nRequest: "+protected(query,460)),grammar:g,tokens:300)
    }
}
struct ModelChange:Decodable {
    let op:String
    var key:String?
    var value:Double?
    static func plan(_ json:String,request:String,model:String)throws->Plan {
        let changes=try JSONDecoder().decode([ModelChange].self,from:Data(json.utf8))
        guard !changes.isEmpty,changes.count<=6 else{throw Issue("No model proposal")}
        try RevisionScope(request).check(changes)
        var p=Plan(instruction:request,engine:model)
        var keys=Set<String>()
        for x in changes {
            let k=x.key ?? ""
            if !keys.insert(x.op=="speed" || x.op=="loop" || x.op=="transition" ? x.op:k).inserted {continue}
            switch x.op {
            case "transition":guard let join=Join(rawValue:k) else{throw Issue("Unknown transition")};p.join=join
            case "speed":p.speed=x.value
            case "loop":p.loop=x.value==1
            case "set":guard let v=x.value else{throw Issue("Missing value")};p.keys[k]=v
            case "beat","drop":
                guard let v=x.value,Param.fx.contains(k),p.beat.isEmpty || (p.atDrop==(x.op=="drop")) else{throw Issue("Invalid timed edit")}
                p.atDrop=x.op=="drop";p.beat[k]=v
            case "remove":p.remove.append(k)
            default:throw Issue("Bu komut için geçerli yerel plan yok. / The model could not propose a supported change.")
            }
        }
        try p.validate()
        return p
    }
}

// A bilingual vocabulary limits the controls the model can propose. It never
// creates edits, supplies parameter values or replaces an unsuccessful answer.
struct RevisionScope {
    let named:Set<String>
    let removing:Bool
    let extras:Set<String>
    init(_ prompt:String){
        let clean=prompt.lowercased(with:Locale(identifier:"tr_TR")).folding(options:.diacriticInsensitive,locale:Locale(identifier:"en_US")).replacingOccurrences(of:"ı",with:"i")
        let words=clean.split{!$0.isLetter && !$0.isNumber}.map(String.init)
        func match(_ starts:[String])->Bool {words.contains{w in starts.contains{w.hasPrefix($0)}}}
        let names:[(String,[String])]=[
            ("shake",["sars","titres","shake","titret","salla"]),("punch",["zoom","yaklas","punch"]),
            ("flash",["flas","flash"]),("glow",["glow","isik","parlama"]),("grain",["grain","gren"]),
            ("bloom",["bloom"]),("trail",["hayalet","trail","ghost"]),("exposure",["pozla","brightness","exposure","parlak"]),
            ("saturation",["doygun","saturat","saturasyon"]),("contrast",["kontrast","contrast"]),
            ("temp",["sicak","soguk","temperat","warm","cool"]),("vignette",["vinyet","vignette"]),
            ("sharp",["keskin","sharpen"]),("denoise",["gurultu","denoise"]),("opacity",["opak","saydam","opacity"]),
            ("rotation",["dondur","rotate","rotation"]),("scale",["olcek","scale"]),("rgb",["rgb"]),
            ("motion",["bulanik","bulan","blur"]),("lines",["cizgi","lines"]),("impact",["impact","darbe"])]
        named=Set(names.compactMap{match($0.1) ? $0.0:nil})
        var actions=Set<String>()
        if match(["gecis","transition","whip","spin","glitch","dissolve"]) {actions.insert("transition")}
        if match(["dongu","loop"]) {actions.insert("loop")}
        if match(["yavas","hiz","speed","slow","faster"]) {actions.insert("speed")}
        extras=actions
        removing=match(["kaldir","kapat","sil","remove","disable","without"])
    }
    func check(_ changes:[ModelChange])throws {
        guard !named.isEmpty || !extras.isEmpty else{return}
        var actual=Set<String>(),options=Set<String>()
        for x in changes {
            if ["loop","speed","transition"].contains(x.op){options.insert(x.op)}
            else {actual.insert(x.key ?? "")}
        }
        let wrongOp=removing && named.count==1 && extras.isEmpty && changes.contains{$0.op != "remove"}
        guard actual==named,extras==options,!wrongOp else {
            throw Issue("Öneri, komut dışındaki bir ayarı değiştirecekti. Uygulanmadı. / The model changed another property. No edit was applied.")
        }
    }
}
