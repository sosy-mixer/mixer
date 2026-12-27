import Foundation
import CoreText
import CoreGraphics
import CoreImage

enum TypeCatalog {
    static func register(_ url:URL)throws->String {
        guard let items=CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor],let font=items.first else{throw Issue("The font file could not be opened")}
        let name=CTFontCopyPostScriptName(CTFontCreateWithFontDescriptor(font,16,nil)) as String
        var issue:Unmanaged<CFError>?
        if !CTFontManagerRegisterFontsForURL(url as CFURL,.process,&issue) {
            if let error=issue?.takeRetainedValue(),CFErrorGetCode(error) != 105 {
                let actual=CTFontCopyPostScriptName(CTFontCreateWithName(name as CFString,16,nil)) as String
                if actual != name {throw error as Error}
            }
        }
        return name
    }
}
final class Typography {
    private let raster=NSCache<NSString,CIImage>()
    init(){raster.countLimit=12;raster.totalCostLimit=36*1024*1024}
    func draw(_ clip:Clip,u:Double,canvas:CGRect)throws->CIImage {
        let words=clip.words
        let tokens=words.tokens
        let selected=tokens.firstIndex{$0.t<=u && u<$0.end}
        let isKaraoke=words.motion == .karaoke && !tokens.isEmpty
        let separator=words.language.hasPrefix("ja") ? "":" "
        let displayed=isKaraoke ? tokens.map{$0.text}.joined(separator:separator):words.string
        let text=words.motion == .typewriter ? String(displayed.prefix(Int(ceil(min(1,u*1.4)*Double(displayed.count))))):displayed
        if text.isEmpty {return CIImage(color:.clear).cropped(to:canvas)}
        let w=Int(canvas.width),h=Int(min(canvas.height,canvas.width*0.95))
        let size=canvas.width*clip.get("size",u)
        let spacing=size*clip.get("spacing",u),border=clip.get("stroke",u),shadow=clip.get("shadow",u)
        let fontname=words.family.isEmpty ? "AvenirNext-Bold":words.family
        let parts=[clip.id.uuidString,text,String(w),String(h),String(Int(size*100)),String(Int(spacing*100)),String(border),String(shadow),words.color,words.accent,words.border,fontname,String(words.shadow),String(words.gradient),String(isKaraoke ? (selected ?? -1): -1)]
        let key=parts.joined(separator:"/") as NSString
        var image:CIImage
        if let hit=raster.object(forKey:key) {image=hit}
        else {
            let font=CTFontCreateWithName(fontname as CFString,size,nil)
            let foreground=NSAttributedString.Key(kCTForegroundColorAttributeName as String)
            let attrs:[NSAttributedString.Key:Any]=[
                NSAttributedString.Key(kCTFontAttributeName as String):font,
                NSAttributedString.Key(kCTKernAttributeName as String):spacing,
                NSAttributedString.Key(kCTStrokeColorAttributeName as String):RGB(words.border).color,
                NSAttributedString.Key(kCTStrokeWidthAttributeName as String): -border,
                foreground:RGB(words.color).color
            ]
            let styled=NSMutableAttributedString(string:text,attributes:attrs)
            var alignment=CTTextAlignment.center
            let para:CTParagraphStyle=withUnsafePointer(to:&alignment){ptr in
                let setting=CTParagraphStyleSetting(spec:.alignment,valueSize:MemoryLayout<CTTextAlignment>.size,value:ptr)
                return CTParagraphStyleCreate([setting],1)
            }
            styled.addAttribute(NSAttributedString.Key(kCTParagraphStyleAttributeName as String),value:para,range:NSRange(location:0,length:styled.length))
            if isKaraoke,let selected {
                let previous=tokens.prefix(selected).map{$0.text}.joined(separator:separator)+(selected>0 ? separator:"")
                let range=NSRange(location:previous.utf16.count,length:tokens[selected].text.utf16.count)
                if NSMaxRange(range)<=styled.length {styled.addAttribute(foreground,value:RGB(words.accent).color,range:range)}
            }
            let setter=CTFramesetterCreateWithAttributedString(styled)
            let maxSize=CGSize(width:canvas.width*0.92,height:CGFloat(h)*0.94)
            let box=CTFramesetterSuggestFrameSizeWithConstraints(setter,CFRange(location:0,length:0),nil,maxSize,nil)
            let height=min(CGFloat(h),ceil(box.height)+ceil(size*0.16))
            let rect=CGRect(x:canvas.width*0.04,y:(CGFloat(h)-height)*0.5,width:maxSize.width,height:height)
            let frame=CTFramesetterCreateFrame(setter,CFRange(location:0,length:0),CGPath(rect:rect,transform:nil),nil)
            image=try makeImage(w,h){ctx in
                ctx.textMatrix = .identity
                ctx.saveGState()
                if words.shadow {ctx.setShadow(offset:CGSize(width:0,height:-size*0.055),blur:size*0.14,color:CGColor(gray:0,alpha:shadow))}
                CTFrameDraw(frame,ctx)
                ctx.restoreGState()
                if words.gradient && !isKaraoke,
                   let g=CGGradient(colorsSpace:renderSpace,colors:[RGB(words.color).color,RGB(words.accent).color] as CFArray,locations:[0,1]) {
                    ctx.setBlendMode(.sourceIn)
                    ctx.drawLinearGradient(g,start:CGPoint(x:rect.midX,y:rect.maxY),end:CGPoint(x:rect.midX,y:rect.minY),options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
                }
            }
            raster.setObject(image,forKey:key,cost:w*h*4)
        }
        let kinetic=words.motion == .kinetic
        let intro=kinetic ? 1-exp(-u*19)*cos(u*22):1
        let exit=kinetic ? min(1,max(0,(1-u)*8)):1
        let center=CGPoint(x:canvas.midX,y:canvas.midY)
        return image.positioned(0,(canvas.height-CGFloat(h))/2)
            .scaled(clip.get("scale",u)*(0.55+0.45*intro),around:center)
            .rotated(clip.get("rotation",u)*Double.pi/180,around:center)
            .positioned(clip.get("x",u)*canvas.width,(clip.get("y",u)+(intro-1)*0.052)*canvas.height)
            .opacity(clip.get("opacity",u)*exit*(kinetic ? min(1,u*16):1))
    }
}
