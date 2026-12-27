import SwiftUI
import UIKit

struct TextPanel:View {
    @EnvironmentObject var s:Studio
    let c:Clip
    @State private var start=0
    @State private var end=1
    @State private var chosen:UUID?
    @State private var search=""
    var families:[String]{
        UIFont.familyNames.sorted().flatMap{UIFont.fontNames(forFamilyName:$0).prefix(2)}
            .filter{search.isEmpty || $0.localizedCaseInsensitiveContains(search)}
    }
    var body:some View{
        VStack(alignment:.leading,spacing:12){
            if c.words.tokens.isEmpty {
                TextField(L("Yazı","Text"),text:Binding(get:{c.words.string},set:{x in
                    s.alter(L("Metin","Text"),merge:"words"){$0.words.string=x;$0.label=String(x.prefix(100))}
                }),axis:.vertical).font(.title3.weight(.semibold)).lineLimit(1...8)
            }else{Text(c.words.string).font(.headline)}
            SelectBar(TypeMotion.allCases,s.title(\.motion,.still,L("Yazı hareketi","Text animation"))){titleOf($0.rawValue)}
            if c.words.tokens.isEmpty && !c.words.string.isEmpty {
                Button(L("Kelimelere eşit süre ver","Distribute word times evenly")){
                    s.alter(L("Kelime süreleri","Word timing")){item in
                        let parts=item.words.string.split(whereSeparator:{$0.isWhitespace}),n=Double(parts.count)
                        item.words.tokens=parts.enumerated().map{i,w in Spoken(t:Double(i)/n,end:Double(i+1)/n,text:String(w))}
                        item.words.motion = .karaoke
                    }
                }.font(.subheadline)
            }
        }.block()
        if !c.words.tokens.isEmpty {tokens}
        VStack(alignment:.leading,spacing:12){
            GroupTitle(L("Zamanlama","Timing"),code(c.start,s.project.fps)+" – "+code(c.end,s.project.fps))
            Stepper(L("Başlangıç ","In ")+"\(start) f",value:$start,in:0...max(0,end-1))
            Stepper(L("Bitiş ","Out ")+"\(end) f",value:$end,in:(start+1)...5_184_000)
            Button(L("Zamanı uygula","Apply timing")){
                s.alter(L("Altyazı zamanı","Caption timing")){item in item.start=start;item.frames=end-start}
            }.buttonStyle(.glass)
        }.block().onAppear{start=c.start;end=c.end}
        VStack(alignment:.leading,spacing:12){
            GroupTitle(L("Yazı tipi","Font"),c.words.family.isEmpty ? "Avenir Next":c.words.family)
            TextField(L("Yazı tipi ara","Search fonts"),text:$search)
            ScrollView(.horizontal,showsIndicators:false){
                LazyHStack(spacing:10){
                    ForEach(families,id:\.self){font in
                        Button{s.alter(L("Yazı tipi","Font")){$0.words.faceID=nil;$0.words.family=font}}label:{
                            Text(font).font(.custom(font,size:16)).lineLimit(1).padding(11).background(Color.secondary.opacity(0.08),in:RoundedRectangle(cornerRadius:12))
                        }.buttonStyle(.plain)
                    }
                }
            }
            FileButton(.font){Label(L("Yazı tipi yükle","Import font")+" · OTF / TTF",systemImage:"textformat")}.buttonStyle(.glass)
            ForEach(s.project.sources.filter{$0.kind == .font}){m in Button(m.label){s.alter(L("Yazı tipi","Font")){$0.words.faceID=m.id;$0.words.family=m.label}}}
            HexPicker(L("Renk","Color"),s.title(\.color,"FFFFFF","Color"))
            HexPicker(L("Vurgu","Accent"),s.title(\.accent,"FFE855","Accent"))
            HexPicker(L("Kontur","Outline"),s.title(\.border,"15141B","Outline"))
            Toggle(L("Gölge","Shadow"),isOn:s.title(\.shadow,true,"Shadow"))
            Toggle(L("Renk geçişi","Gradient"),isOn:s.title(\.gradient,false,"Gradient")).disabled(c.words.motion == .karaoke)
        }.block()
        ParameterPad(Param.type+Array(Param.motion.prefix(5)),s.player)
        if c.words.isCaption {
            Button(L("Stili bu dilin altyazılarına uygula","Apply style to this language")){
                s.edit(L("Altyazı stili","Caption style")){p in
                    for other in p.clips where other.words.isCaption && other.words.language==c.words.language && !p.locked(other) && other.id != c.id {
                        try p.change(other.id){item in
                            let lines=item.words
                            item.words=c.words;item.words.string=lines.string;item.words.tokens=lines.tokens
                            for key in Param.type+["x","y","scale"] {item.values[key]=c.values[key];item.tracks[key]=c.tracks[key]}
                        }
                    }
                }
            }.buttonStyle(.glass)
        }
    }
    @ViewBuilder var tokens:some View {
        VStack(alignment:.leading,spacing:12){
            GroupTitle(L("Kelime zamanları","Word times"))
            ScrollView(.horizontal,showsIndicators:false){
                HStack{
                    ForEach(c.words.tokens){w in
                        Button(w.text){chosen=w.id;s.player.seek(c.start+Int(w.t*Double(c.frames)))}
                            .buttonStyle(.glass).tint((chosen ?? c.words.tokens.first?.id)==w.id ? Color.iris:Color.primary)
                    }
                }
            }
            if let w=c.words.tokens.first(where:{$0.id==chosen}) ?? c.words.tokens.first,let i=c.words.tokens.firstIndex(where:{$0.id==w.id}){
                let d=Double(c.frames)/Double(s.project.fps)
                let left=i==0 ? 0:c.words.tokens[i-1].end
                let right=i+1<c.words.tokens.count ? c.words.tokens[i+1].t:1
                TextField(L("Kelime","Word"),text:Binding(get:{w.text},set:{x in
                    s.alter(L("Kelime","Word"),merge:"word"+w.id.uuidString){item in
                        if item.words.tokens.indices.contains(i){item.words.tokens[i].text=x}
                        item.words.string=item.words.tokens.map{$0.text}.joined(separator:" ");item.label=item.words.string
                    }
                })).textFieldStyle(.roundedBorder)
                if w.end-left>0.002 {
                    Measure(L("Başlangıç","Start"),Binding(get:{w.t*d},set:{x in
                        s.alter(L("Kelime başı","Word start"),merge:"wordIn"){$0.words.tokens[i].t=x/d}
                    }),left*d...(w.end-0.001)*d,step:min(0.001,(w.end-left)*d/4),unit:" s",digits:3)
                }
                if right-w.t>0.002 {
                    Measure(L("Bitiş","End"),Binding(get:{w.end*d},set:{x in
                        s.alter(L("Kelime sonu","Word end"),merge:"wordOut"){$0.words.tokens[i].end=min(1,x/d)}
                    }),(w.t+0.001)*d...right*d,step:min(0.001,(right-w.t)*d/4),unit:" s",digits:3)
                }
                Button(L("Düz metne dön","Convert to plain text")){s.alter(L("Düz metin","Plain text")){$0.words.tokens=[];$0.words.motion = .still}}
            }
        }.block()
    }
}
