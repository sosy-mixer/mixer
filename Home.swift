import SwiftUI

// The same folded strip is used on the home page, the empty canvas, and the app icon.
struct Ribbon:Shape {
    var bend:CGFloat=0
    var animatableData:CGFloat {get{bend}set{bend=newValue}}
    func path(in rect:CGRect)->Path{
        let w=rect.width,h=rect.height
        func pt(_ x:CGFloat,_ y:CGFloat)->CGPoint{CGPoint(x:rect.minX+w*x,y:rect.minY+h*y)}
        var p=Path()
        p.move(to:pt(0.05,0.91))
        p.addCurve(to:pt(0.67,0.28),control1:pt(0.53,0.95-bend),control2:pt(0.31,0.34+bend))
        p.addCurve(to:pt(1.03,0.02),control1:pt(0.85,0.24),control2:pt(0.9,0.23))
        p.addCurve(to:pt(0.69,0.68),control1:pt(1.02,0.4+bend),control2:pt(0.98,0.61))
        p.addCurve(to:pt(0.05,0.91),control1:pt(0.44,0.74-bend),control2:pt(0.31,1.16))
        p.closeSubpath();return p
    }
}
struct Brand:View {
    var body:some View{
        ZStack{
            RoundedRectangle(cornerRadius:10).fill(LinearGradient(colors:[.midnight,Color(red:0.24,green:0.21,blue:0.44)],startPoint:.bottomLeading,endPoint:.topTrailing))
            Group{
                Ribbon().fill(LinearGradient(colors:[.iris,.cyan,.white],startPoint:.bottomLeading,endPoint:.topTrailing)).offset(x:-3,y:-2)
                Ribbon().fill(LinearGradient(colors:[.white,Color(red:0.67,green:0.64,blue:1),.iris],startPoint:.bottomLeading,endPoint:.topTrailing)).rotationEffect(.degrees(180)).offset(x:3,y:2)
            }.padding(6)
        }.frame(width:34,height:34).accessibilityHidden(true)
    }
}
extension Template {
    var shades:[Color] {
        switch self {
        case .rage:return [Color(red:1,green:0.56,blue:0.37),.red,Color(red:0.47,green:0.06,blue:0.22)]
        case .velocity:return [.cyan,.iris,.indigo]
        case .phonk:return [.pink,.purple,.midnight]
        case .emotional:return [.orange,.pink,.purple]
        case .cinema:return [.yellow,.teal,.midnight]
        case .manga:return [Color(white:0.95),.gray,Color.midnight]
        case .impact:return [.yellow,.orange,.red]
        case .lines:return [.mint,.teal,.blue]
        case .loop:return [.cyan,.indigo,.pink]
        case .aura:return [.purple,.indigo,.black]
        }
    }
}
private struct TemplateRibbon:View {
    let slot:Int
    let index:Int
    let size:CGSize
    let colors:[Color]
    let bent:Bool
    private var ink:LinearGradient {
        let start:Color=Color.white.opacity(0.96)
        let end:Color=colors[(index+1)%3].opacity(0.3)
        let stops:[Color]=[start,colors[index%3],end]
        return LinearGradient(colors:stops,startPoint:.leading,endPoint:.trailing)
    }
    private var rotation:Angle {
        let base=(slot+1)*7
        let spread=index*(slot+2)*3
        return Angle.degrees(Double(base+spread))
    }
    var body:some View {
        let strip=Ribbon(bend:bent ? 0.11:0)
        let distance=CGFloat(index-3)
        let dx:CGFloat=distance*size.width/9
        let dy:CGFloat=distance*size.height/16
        let shadowColor=colors[index%3].opacity(0.52)
        return strip.fill(ink)
            .overlay { strip.stroke(Color.white.opacity(0.45),lineWidth:0.75) }
            .shadow(color:shadowColor,radius:8,y:4)
            .rotationEffect(rotation)
            .offset(x:dx,y:dy)
    }
}
struct ArtTile:View {
    let item:Template
    var large=false
    @Environment(\.accessibilityReduceMotion) var reduced
    @State private var bent=false
    var body:some View {
        let slot=Template.allCases.firstIndex(of:item) ?? 0
        let colors=item.shades
        GeometryReader{geo in
            ZStack {
                LinearGradient(colors:[colors[1].opacity(0.58),colors[2]],startPoint:.topLeading,endPoint:.bottomTrailing)
                ForEach(0..<7,id:\.self){index in
                    TemplateRibbon(slot:slot,index:index,size:geo.size,colors:colors,bent:bent)
                }
                LinearGradient(colors:[.clear,.black.opacity(0.37)],startPoint:.center,endPoint:.bottom)
                Text(item.rawValue).font(large ? .headline:.subheadline.bold()).foregroundStyle(.white).lineLimit(2)
                    .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.bottomLeading).padding(13)
            }.clipped()
        }.clipShape(RoundedRectangle(cornerRadius:19,style:.continuous))
        .onAppear{if !reduced && large {withAnimation(.easeInOut(duration:3).repeatForever(autoreverses:true)){bent=true}}}
    }
}
struct Hero:View {
    @Environment(\.colorScheme) var scheme
    @Environment(\.accessibilityReduceMotion) var reduced
    @State private var open=false
    var body:some View {
        let dark=scheme == .dark
        ZStack(alignment:.leading){
            LinearGradient(colors:dark ? [Color.midnight,.iris.opacity(0.23)]:[.white,Color(red:0.87,green:0.9,blue:1)],startPoint:.leading,endPoint:.trailing)
            GeometryReader{g in
                ZStack {
                    ForEach(0..<4,id:\.self){n in
                        let shape=Ribbon(bend:open ? 0.03:0.17)
                        let colors:[Color]=n%2==0 ? [.iris,.cyan,.white]:[.white,.iris,Color(red:0.8,green:0.67,blue:1)]
                        shape.fill(LinearGradient(colors:colors,startPoint:.bottomLeading,endPoint:.topTrailing))
                            .overlay(shape.stroke(.white.opacity(0.62),lineWidth:1.2))
                            .shadow(color:Color.iris.opacity(0.23),radius:12,y:9)
                            .rotationEffect(.degrees(Double(n)*18-20))
                            .offset(x:CGFloat(n-2)*14,y:CGFloat(n-1)*12)
                    }
                }.frame(width:g.size.width*0.61,height:g.size.height*1.21)
                .position(x:g.size.width*0.81,y:g.size.height*0.44)
            }.accessibilityHidden(true)
            VStack(alignment:.leading,spacing:28){
                Image(systemName:"plus").font(.system(size:20,weight:.medium)).foregroundStyle(.white).frame(width:43,height:43).background(Color.iris,in:Circle())
                Text(L("Yeni proje","New project")).font(.system(.title2,design:.default,weight:.bold)).tracking(-0.6)
            }.padding(21)
        }.frame(minHeight:152).clipShape(RoundedRectangle(cornerRadius:30,style:.continuous))
            .overlay(RoundedRectangle(cornerRadius:30).stroke(.white.opacity(0.6),lineWidth:1))
            .shadow(color:Color.iris.opacity(0.095),radius:20,y:10)
            .onAppear{if !reduced {withAnimation(.spring(duration:1.08,bounce:0.08)){open=true}}}
    }
}
struct Home:View {
    @EnvironmentObject var s:Studio
    var projects:[Summary]{s.cards.filter{!$0.archived}}
    var body:some View {
        ScrollView(showsIndicators:false){
            VStack(alignment:.leading,spacing:24){
                HStack(spacing:10){
                    Brand()
                    Text("Sosy Edit").font(.title2.weight(.bold)).tracking(-0.7)
                    Text("AI").font(.caption.weight(.bold)).padding(.vertical,4).padding(.horizontal,7).foregroundStyle(Color.iris).background(Color.iris.opacity(0.085),in:Capsule())
                    Spacer()
                    RoundAction("gearshape",L("Ayarlar","Settings")){s.show(.settings)}
                }.padding(.top,8)
                VStack(spacing:12){
                    Button{s.autoStart=false;s.show(.create)}label:{Hero()}.buttonStyle(.plain)
                    Button{s.autoStart=true;s.show(.create)}label:{
                        HStack(spacing:14){
                            Image(systemName:"sparkles").font(.title2).foregroundStyle(LinearGradient(colors:[.indigo,.cyan],startPoint:.topLeading,endPoint:.bottomTrailing))
                                .frame(width:40,height:40).background(Color.iris.opacity(0.09),in:Circle())
                            VStack(alignment:.leading,spacing:3){
                                Text(L("AI Kurgu","AI Edit")).font(.headline)
                                Text(L("Kliplerinden üç farklı kurgu","Three edits from your clips")).micro()
                            }
                            Spacer()
                            Image(systemName:"arrow.up.right").font(.callout.weight(.semibold)).foregroundStyle(.secondary)
                        }.padding(14).pane(24).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
                VStack(alignment:.leading,spacing:12){
                    section(L("Projeler","Projects"),.projects)
                    if projects.isEmpty {
                        FileButton(.pack){
                            HStack(spacing:13){
                                Image(systemName:"folder.badge.plus").font(.title3).foregroundStyle(Color.iris)
                                Text(L("Proje paketini aç","Open project package")).font(.subheadline.weight(.medium))
                                Spacer();Image(systemName:"arrow.down.circle").foregroundStyle(.secondary)
                            }.padding(17).pane(20).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    } else{
                        ForEach(Array(projects.prefix(3))){p in
                            Button{s.openID(p.id)}label:{ProjectRow(card:p)}.buttonStyle(.plain)
                        }
                    }
                }
                VStack(alignment:.leading,spacing:13){
                    section(L("Şablonlar","Templates"),.templates)
                    ScrollView(.horizontal,showsIndicators:false){
                        LazyHStack(spacing:12){ForEach(Template.allCases){item in
                            Button{s.template=item;s.autoStart=true;s.show(.create)}label:{ArtTile(item:item).frame(width:124,height:147)}.buttonStyle(.plain)
                        }}.scrollTargetLayout().padding(.horizontal,20)
                    }.scrollTargetBehavior(.viewAligned).padding(.horizontal,-20)
                }
            }.padding(.horizontal,20).padding(.bottom,36).frame(maxWidth:680).frame(maxWidth:.infinity)
        }.scrollBounceBehavior(.basedOnSize)
    }
    func section(_ title:String,_ tool:Tray)->some View {
        Button{s.show(tool)}label:{
            HStack{Text(title).font(.title3.bold()).tracking(-0.45);Image(systemName:"chevron.right").font(.system(size:13,weight:.bold)).foregroundStyle(.tertiary)
                Spacer();if tool == .projects && !projects.isEmpty {Text("\(projects.count)").micro()}}
            .contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}
struct ProjectRow:View {
    @EnvironmentObject var s:Studio
    let card:Summary
    var body:some View{
        HStack(spacing:14){
            Group{
                if let poster=card.poster{Thumb(url:s.depot.original(card.id,poster),at:card.firstSample)}
                else {ZStack{Color.iris.opacity(0.07);Image(systemName:"film.stack").foregroundStyle(Color.iris)}}
            }.frame(width:70,height:62).clipShape(RoundedRectangle(cornerRadius:15))
            VStack(alignment:.leading,spacing:4){
                Text(card.name).lineLimit(1).font(.subheadline.weight(.semibold))
                HStack(spacing:5){
                    Text(clock(card.duration));Text("·")
                    if !card.folder.isEmpty {Text(card.folder).lineLimit(1)}else {Text(card.date,style:.relative)}
                }.micro()
            }
            Spacer();Image(systemName:"chevron.right").font(.caption.bold()).foregroundStyle(.tertiary)
        }.contentShape(Rectangle())
    }
}
