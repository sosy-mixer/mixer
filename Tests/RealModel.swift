#if SOSY_LLAMA
import Foundation

@main enum RealModelProof {
    static func main()throws {
        let u=URL(fileURLWithPath:CommandLine.arguments[1])
        let query="Drop geldiğinde zoom ve flash kullan. Hızlı bir anime edit yap."
        let packet=LanguagePacket.compose(prompt:query,look:.rage,duration:6,cards:[
            "0 1 2.2 20 60 50 60 20 48 100",
            "1 1 2.1 96 93 60 42 91 98 2",
            "2 2 3.2 72 64 47 55 44 73 24",
            "3 2 1.8 59 67 81 31 57 72 18"
        ],beats:12,drops:[1.0,3.0],tempo:120,reference:"")
        let raw=try LocalBridge.infer(url:u,packet:packet,metal:false){_,_ in true}
        let cuts=try JSONDecoder().decode([ModelCut].self,from:Data(raw.utf8))
        print("MODEL PLANS",raw)
        guard cuts.count==3,Set(cuts.map{$0.power}).count==3,
              cuts.allSatisfy({ !$0.order.isEmpty && $0.order.allSatisfy{ (0...3).contains($0) } }) else {throw Issue("Bad real model plan")}
        print("PASS local GGUF model produced three structured responses with in-range scene IDs")
        let revise="Sarsıntıyı kaldır"
        let request=LanguagePacket.revision(revise,selection:"One clip. Shake 0.6.",hasDrops:true,hasBeats:true)
        let answer=try LocalBridge.infer(url:u,packet:request,metal:false){_,_ in true}
        print("MODEL REVISION",answer)
        let plan=try ModelChange.plan(answer,request:revise,model:ModelSource.pro.title)
        try plan.validate()
        guard plan.remove==["shake"],plan.keys.isEmpty,plan.beat.isEmpty,plan.join==nil,plan.speed==nil else{throw Issue("Model misinterpreted shake removal")}
        print("PASS local inference engine, Turkish revision removed shake only")
        do {
            _=try ModelChange.plan(#"[{"op":"remove","key":"saturation","value":0.6}]"#,request:revise,model:"test")
            preconditionFailure("An unrelated color change was accepted")
        }catch{print("PASS rejected unrelated color operation before application")}
        do {
            _=try LocalBridge.infer(url:u,packet:packet,metal:false){_,_ in false}
            throw Issue("Cancellation ignored")
        }catch is CancellationError {print("PASS cancelled local model before opening the file")}
    }
}
#endif
