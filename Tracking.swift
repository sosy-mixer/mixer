import SwiftUI
import UIKit
import CoreGraphics

struct HexPicker:View {
    let name:String
    @Binding var value:String
    init(_ name:String,_ value:Binding<String>){self.name=name;_value=value}
    var body:some View {
        ColorPicker(name,selection:Binding(get:{
            let v=RGB(value);return Color(red:v.r,green:v.g,blue:v.b)
        },set:{new in
            var r:CGFloat=0,g:CGFloat=0,b:CGFloat=0,a:CGFloat=1
            if UIColor(new).getRed(&r,green:&g,blue:&b,alpha:&a){
                let values=[r,g,b].map{Int(($0.clamped(0,1)*255).rounded())}
                value=String(format:"%02X%02X%02X",values[0],values[1],values[2])
            }
        }),supportsOpacity:false)
    }
}
struct MaskPanel:View{
    @EnvironmentObject var s:Studio
    let c:Clip
    @State private var path=[XY]()
    @State private var drawing=false
    var body:some View{
        VStack(alignment:.leading,spacing:13){
            SelectBar(Matte.allCases,Binding(get:{drawing ? .freeform:c.mask},set:{style in
                drawing=style == .freeform
                if drawing {path=c.path}
                else {s.alter(L("Maske","Mask")){$0.mask=style}}
            })){titleOf($0.rawValue)}
            if c.mask == .chroma && !drawing {HexPicker(L("Anahtar renk","Key color"),s.clipBinding(\.keyColor,"00FF00","Chroma"))}
            if c.mask != .off {Toggle(L("Ters maske","Invert mask"),isOn:s.clipBinding(\.invert,false,L("Ters maske","Invert")))}
            if c.mask == .subject {Text(L("Vision ile ön plan çıkarma, desteklenen donanım gerektirir.","Vision foreground extraction requires supported hardware.")).micro()}
            if c.mask == .freeform || drawing {drawMask}
        }.block().onAppear{path=c.path}
        if c.mask != .off{
            ParameterPad(fields,s.player).id(c.mask)
            if [.circle,.rectangle,.linear,.freeform].contains(c.mask) {
                Primary(L("Maskeyi nesneye bağla","Track mask"),"scope"){s.show(.tracking)}
            }
        }
    }
    var fields:[String]{
        switch c.mask {
        case .chroma:return ["tolerance","spill","feather"]
        case .subject:return ["feather"]
        case .linear:return ["maskX","maskY","angle","feather"]
        case .freeform:return ["maskX","maskY","angle","feather"]
        default:return ["maskX","maskY","maskW","maskH","angle","feather"]
        }
    }
    var drawMask:some View{
        VStack(alignment:.leading,spacing:10){
            Text(L("Önizleme üzerinde kapalı bir şekil çiz.","Draw a closed shape on the image.")).micro()
            GeometryReader{g in
                let w=g.size.width,h=g.size.height
                ZStack{
                    Color.black
                    if let image=s.player.image {Image(decorative:image,scale:1).resizable().aspectRatio(contentMode:.fit)}
                    Path{p in
                        let points=path.map{CGPoint(x:$0.x*w,y:(1-$0.y)*h)}
                        if !points.isEmpty {p.addLines(points);p.closeSubpath()}
                    }.stroke(Color.mint,lineWidth:2.4)
                }.clipShape(RoundedRectangle(cornerRadius:11)).contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance:0).onChanged{v in
                        if v.translation == .zero {path=[]}
                        if path.count<5000 {path.append(XY((v.location.x/max(w,1)).clamped(0,1),(1-v.location.y/max(h,1)).clamped(0,1)))}
                    })
            }.aspectRatio(s.project.format.ratio,contentMode:.fit).frame(maxWidth:.infinity,maxHeight:325)
            HStack{
                Button(L("Temizle","Clear")){path=[]}
                Button(L("Maskeyi uygula","Apply mask")){
                    s.alter(L("Serbest maske","Freeform mask")){$0.path=path;$0.mask = .freeform;$0.set("maskX",0.5);$0.set("maskY",0.5)}
                    drawing=false
                }.disabled(path.count<3)
            }.buttonStyle(.glass)
        }
    }
}
struct TrackingPanel:View{
    @EnvironmentObject var s:Studio
    let clip:Clip
    @State private var box=CGRect(x:0.32,y:0.34,width:0.36,height:0.32)
    @State private var videoID:UUID?
    var videos:[Clip]{
        if s.role == .picture {return s.project.source(clip.asset)?.kind == .video ? [clip]:[]}
        return s.project.clips.filter{s.project.row($0.lane)?.role == .picture && s.project.source($0.asset)?.kind == .video && $0.start<clip.end && $0.end>clip.start}
            .sorted{$0.start<$1.start}
    }
    var body:some View{
        if let v=videos.first(where:{$0.id==videoID}) ?? videos.first,let m=s.project.source(v.asset){
            VStack(alignment:.leading,spacing:13){
                if s.role == .text {
                    Picker(L("Hedef klip","Target clip"),selection:Binding(get:{v.id},set:{videoID=$0})){
                        ForEach(videos){c in Text(c.label+" · "+code(c.start,s.project.fps)).tag(c.id)}
                    }
                }
                Text(L("İlk karede nesnenin çevresine kutu çiz. Bu görsel takiptir, karakter kimliği doğrulanmaz.","Draw a box around an object in the first frame. Tracking uses visual similarity and does not verify identity.")).micro()
                GeometryReader{g in
                    let w=g.size.width,h=g.size.height
                    ZStack(alignment:.topLeading){
                        Thumb(url:s.depot.original(s.project.id,m),at:max(0,m.firstPTS+v.videoTime(v.start)),limit:960)
                        Rectangle().strokeBorder(.mint,lineWidth:2.5).background(Color.mint.opacity(0.16))
                            .frame(width:box.width*w,height:box.height*h).offset(x:box.minX*w,y:(1-box.maxY)*h)
                    }.clipShape(RoundedRectangle(cornerRadius:14)).contentShape(Rectangle())
                        .gesture(DragGesture(minimumDistance:2).onChanged{event in
                            let a=event.startLocation,b=event.location
                            let l=min(a.x,b.x).clamped(0,w),r=max(a.x,b.x).clamped(0,w)
                            let t=min(a.y,b.y).clamped(0,h),d=max(a.y,b.y).clamped(0,h)
                            box=CGRect(x:l/w,y:1-d/h,width:(r-l)/w,height:(d-t)/h)
                        })
                }.aspectRatio(Double(m.pixelsX)/Double(max(1,m.pixelsY)),contentMode:.fit)
                    .frame(maxWidth:.infinity,maxHeight:354)
                Primary(s.role == .text ? L("Yazıyı takip ettir","Track text"):L("Maskeyi takip ettir","Track mask"),"scope"){
                    s.track(clip,v,m,box)
                }.disabled(box.width<0.025 || box.height<0.025)
            }.block()
        }else{Text(L("Zaman aralığında bir video katmanı gerekli.","A video must overlap this layer.")).block()}
    }
}
extension Studio {
    func track(_ subject:Clip,_ target:Clip,_ media:Source,_ box:CGRect){
        let reader=io,movie=project
        let isText=movie.row(subject.lane)?.role == .text
        let sourceAnalysis=scans
        run(L("Nesne takibi","Tracking object")){ [self] sink in
            let keys=try await offline {
                let (xs,ys)=try reader.follow(clip:target,media:media,fps:movie.fps,roi:box){x in sink(x,"\(Int(x*Double(target.frames))) / \(target.frames)")}
                let analysis=FrameAnalysis(scans:sourceAnalysis)
                let size=movie.format.canvas(360)
                var x=[Key](),y=[Key]()
                for n in max(target.start,subject.start)..<min(target.end,subject.end) {
                    let u=target.phase(n),v=subject.phase(n),t=target.videoTime(n)
                    let location=target.projectPoint(XY(xs.at(u),ys.at(u)),at:u,source:media,size:size,point:analysis.point(target,t),stability:analysis.antiShake(target,t))
                    let shift:Double=isText ? 0.5:0
                    x.append(Key(v,location.x.clamped(0,1)-shift));y.append(Key(v,location.y.clamped(0,1)-shift))
                }
                return (x,y)
            }
            try Task.checkCancellation()
            guard !keys.0.isEmpty else{throw Issue("No overlapping frames")}
            if alter(L("Takip noktaları","Tracking keyframes"),{c in
                if isText {c.tracks["x"]=keys.0;c.tracks["y"]=keys.1}
                else {
                    if [.off,.subject,.chroma].contains(c.mask){c.mask = .rectangle;c.set("maskW",box.width);c.set("maskH",box.height)}
                    c.tracks["maskX"]=keys.0;c.tracks["maskY"]=keys.1
                }
            }) {tray=nil}
        }
    }
}
extension Clip {
    func projectPoint(_ xy:XY,at u:Double,source:Source,size:(Int,Int),point:SamplePoint?,stability:XY)->XY{
        let w=Double(size.0),h=Double(size.1),sw=Double(source.pixelsX),sh=Double(source.pixelsY)
        let cw=sw*get("cropW",u),ch=sh*get("cropH",u)
        let cx=(sw*get("cropX",u)-cw/2).clamped(0,sw-cw),cy=(sh*get("cropY",u)-ch/2).clamped(0,sh-ch)
        let stable=get("stabilize",u),r=(fit ? min(w/cw,h/ch):max(w/cw,h/ch))*(1+stable*0.13)
        let fx=trackSubject ? point?.x ?? 0.5:0.5,fy=trackSubject ? point?.y ?? 0.5:0.5
        let ax=fit ? (w-cw*r)/2:(w/2-(sw*fx-cx)*r+stable*stability.x*cw*r).clamped(w-cw*r,0)
        let ay=fit ? (h-ch*r)/2:(h/2-(sh*fy-cy)*r+stable*stability.y*ch*r).clamped(h-ch*r,0)
        let scale=get("scale",u)*(1+0.32*get("punch",u)),a=get("rotation",u)*Double.pi/180
        let dx=((sw*xy.x-cx)*r+ax-w/2)*scale,dy=((sh*xy.y-cy)*r+ay-h/2)*scale
        return XY(0.5+get("x",u)+(dx*cos(a)-dy*sin(a))/w,0.5+get("y",u)+(dx*sin(a)+dy*cos(a))/h)
    }
}
