import SwiftUI
import PhotosUI
import QuickLook
import UniformTypeIdentifiers

struct MediaPanel:View{
    @EnvironmentObject var s:Studio
    @State private var favorites=false
    @State private var quick:URL?
    var body:some View{
        MediaButtons()
        HStack{
            GroupTitle(L("Medya","Media"),"\(s.project.sources.count)")
            Button{favorites.toggle()}label:{Image(systemName:favorites ? "star.fill":"star")}.buttonStyle(.glass)
        }
        if s.project.sources.isEmpty{
            Text(L("Özgün dosyalar değiştirilmez. Videolar ve sesler projeye kopyalanır.","Originals stay intact. The project stores its own copies.")).micro()
        }
        LazyVStack(spacing:10){
            ForEach(s.project.sources.filter{!favorites || $0.favorite}){m in row(m)}
        }.quickLookPreview($quick)
        .fileImporter(isPresented:$picker,allowedContentTypes:relink.map{Intent.relink($0).types} ?? [.data]){result in
            guard let m=relink else{return}
            s.attempt{let u=try result.get();s.loadURLs([u],intent:.relink(m))}
        }
        HStack{
            FileButton(.reference){Label(L("Referans","Reference"),systemImage:"viewfinder")}
            Button(L("AI Kurgu","AI Edit")){s.show(.assistant)}
        }.buttonStyle(.glass)
    }
    func row(_ m:Source)->some View{
        let path=s.depot.original(s.project.id,m)
        let proxy=FileManager.default.fileExists(atPath:s.depot.scratch(s.project.id,m,"proxy.mp4").path)
        return HStack(spacing:11){
            Button{quick=path}label:{
                Group{
                    if [.photo,.video,.reference].contains(m.kind){Thumb(url:path,at:m.firstPTS+min(0.4,m.duration/3))}
                    else{ZStack{Color.iris.opacity(0.08);Image(systemName:m.kind == .audio ? "waveform":"doc")}}
                }.frame(width:64,height:64).clipShape(RoundedRectangle(cornerRadius:13))
            }.buttonStyle(.plain)
            VStack(alignment:.leading,spacing:4){
                Text(m.label).font(.subheadline.weight(.semibold)).lineLimit(2)
                Text((m.pixelsX>0 ? "\(m.pixelsX)×\(m.pixelsY) · ":"")+clock(m.duration)+(proxy ? " · Proxy":"")).micro()
                if m.kind == .reference {Text(L("Referans","Reference")).micro()}
                if !FileManager.default.fileExists(atPath:path.path){Text(L("Yeniden bağla","Relink")).foregroundStyle(.red).font(.caption)}
            }
            Spacer()
            if [.photo,.video,.audio].contains(m.kind) {
                Button{s.place(m)}label:{Image(systemName:"plus")}.buttonStyle(.glass).accessibilityLabel(L("Zaman çizelgesine ekle","Add to timeline"))
            }
            Menu{
                Button(L("Önizle","Preview"),systemImage:"eye"){quick=path}
                Button(m.favorite ? L("Favorilerden çıkar","Unfavorite"):L("Favorilere ekle","Favorite"),systemImage:m.favorite ? "star.fill":"star"){
                    s.edit(L("Favori","Favorite")){p in if let i=p.sources.firstIndex(where:{$0.id==m.id}){p.sources[i].favorite.toggle()}}
                }
                if [.video,.photo,.audio].contains(m.kind){
                    Button(m.kind == .audio ? L("Yeni ses katmanı","New audio layer"):"Picture in Picture",systemImage:"pip"){s.place(m,overlay:true)}
                }
                if m.kind == .video || m.kind == .reference {Button(L("Her kareyi tara","Analyze every frame"),systemImage:"scope"){s.analyze([m.id],force:true)}}
                if m.kind == .video && !proxy {Button(L("Proxy oluştur","Create proxy"),systemImage:"rectangle.compress.vertical"){s.makeProxy(m)}}
                if m.kind == .reference {Button(L("Stili kullan","Use reference style"),systemImage:"paintpalette"){s.useReference(m)}}
                if [.video,.photo,.audio,.reference].contains(m.kind){
                    Button(L("Yeniden bağla","Relink"),systemImage:"link"){relink=m;picker=true}
                }
            }label:{Image(systemName:"ellipsis").frame(width:28,height:40)}
        }.block(10)
    }
    @State private var relink:Source?
    @State private var picker=false
}
extension Studio {
    func useReference(_ m:Source){
        run(L("Referans analizi","Reference analysis")){[self] report in
            try await collect([m.id],report:report)
            guard let a=scans[m.id] else{throw Issue("No reference analysis")}
            edit(L("Referans stili","Reference style")){p in p.profile=Profile.estimate(a);p.profile.reference=m.id}
            show(.profile)
        }
    }
}
