import AppKit
import CoreImage
import CoreText

struct ImageRecipe: Equatable, Sendable {
    static let effects = ["None","Grayscale","Sepia","Invert","Threshold","Pixelate","Posterize","Blur","Sharpen","Edges","Vignette","Hue","Chrome","Fade","Instant","Noir","Mono"]
    static let crops = ["Free","1:1","16:9","9:16","4:3","3:4","Original","4:5","3:2","2:3","21:9","Circle"]
    static let ids:Set<Int> = [1,2,3,5,6,8,9,10,11,12,13,14,16,17,19,27,35,36,39,40,43,44,45,47,48,49,51,52,53,59,61,62,63,74,76,79,80,81,86,87,89,90,96,97,99,100]
    var cropWidth=100.0,cropHeight=100.0,cropX=50.0,cropY=50.0
    private func region(_ width:Double,_ height:Double)->CGRect {
        let r=ratio(Int(rotation%180==0 ? width:height),Int(rotation%180==0 ? height:width))
        let cw=crop=="Free" ? width*cropWidth/100 : min(width,height*r)
        let ch=crop=="Free" ? height*cropHeight/100 : cw/r
        return CGRect(x:(width-cw)*cropX/100,y:(height-ch)*(1-cropY/100),width:cw,height:ch)
    }
    var format="png",effect="None",crop="Original",caption="",suffix="-edited"
    var quality=82.0,strength=55.0,brightness=0.0,contrast=1.0,saturation=1.0
    var rotation=0, width=0,height=0,percent=100.0
    var sizing="Original",locked=true,flipX=false,flipY=false
    var radius=0.0,border=0.0,padding=0.0,shadow=0.0
    var transparent=true,background=0xFFFFFF,stroke=0x4864FF,ink=0xFFFFFF
    var textSize=5.0,position="Bottom",outline=true,uppercase=false
    var tone=PhotoTone(),layers=[PhotoLayer](),marks=[PhotoMark]()
    var straighten=0.0
    var sourceWidth=0,sourceHeight=0
    static let ci = CIContext(options:[.cacheIntermediates:false])
    init(id:Int) {
        if [5,8,39,43,51,79,99].contains(id) {format="jpeg";suffix="-compressed"}
        if [63,80].contains(id) {format="webp"}
        if [13,53].contains(id) {rotation=90}
        if [12,52].contains(id) {sizing="Max size";width=1920;suffix="-resized"}
        if id==10 {crop="1:1"}
        if id==45 {crop="Free"}
        if id==19 {crop="Circle"}
        if id==49 {flipX=true}
        if id==87 {radius=12}
        if id==1 {padding=8;radius=4;transparent=false;background=0x4864FF}
        if id==59 {position="Center"}
        effect = [14:"Threshold",16:"Blur",27:"Edges",36:"Grayscale",40:"Hue",47:"Chrome",48:"Fade",61:"Invert",76:"Pixelate",81:"Posterize",89:"Sepia",90:"Sharpen",97:"Vignette"][id] ?? "None"
    }
    func ratio(_ w:Int,_ h:Int)->Double {
        if crop=="Free" {
            let size=rotation%180==0 ? (w,h):(h,w)
            return Double(max(1,size.0))*cropWidth/(Double(max(1,size.1))*cropHeight)
        }
        if crop=="Circle" {return 1}
        let pair=crop.split(separator:":").compactMap{Double($0)}
        if pair.count==2 {return pair[0]/pair[1]}
        return rotation%180 == 0 ? Double(w)/Double(max(1,h)) : Double(h)/Double(max(1,w))
    }
    func dimensions(_ w:Int,_ h:Int)throws->(Int,Int) {
        let r=ratio(w,h)
        var x=region(Double(rotation%180==0 ? w:h),Double(rotation%180==0 ? h:w)).width
        if sizing=="Match height" {x=Double(height)*r}
        if sizing=="Match width" {x=Double(width)}
        if sizing=="Max size" {x=min(x,Double(width)*min(1,r))}
        if sizing=="Percent" {x *= percent/100}
        if sizing=="Exact" {x=Double(width)}
        let y=sizing=="Exact" && !locked ? Double(height):x/r
        guard x>=0.5,y>=0.5,x<=16384,y<=16384,x*y<=48000000 else {throw AppError.input("Choose positive dimensions up to 16,384 px and 48 megapixels.")}
        return (Int(x.rounded()),Int(y.rounded()))
    }
    private func filtered(_ src:CIImage)->CIImage {
        let t=strength/100
        let image=src.applyingFilter("CIColorControls",parameters:["inputBrightness":brightness,"inputContrast":contrast,"inputSaturation":saturation])
        switch effect {
        case "Grayscale":return image.applyingFilter("CIColorControls",parameters:["inputSaturation":1-t])
        case "Sepia":return image.applyingFilter("CISepiaTone",parameters:["inputIntensity":t])
        case "Threshold":return image.applyingFilter("CIColorThreshold",parameters:["inputThreshold":t])
        case "Pixelate":return image.applyingFilter("CIPixellate",parameters:["inputScale":1+t*80])
        case "Posterize":return image.applyingFilter("CIColorPosterize",parameters:["inputLevels":2+floor(28*t)])
        case "Blur":return image.clampedToExtent().applyingFilter("CIGaussianBlur",parameters:["inputRadius":t*40]).cropped(to:image.extent)
        case "Sharpen":return image.applyingFilter("CISharpenLuminance",parameters:["inputSharpness":t*2])
        case "Edges":return image.applyingFilter("CIEdges",parameters:["inputIntensity":t*10])
        case "Vignette":return image.applyingFilter("CIVignette",parameters:["inputIntensity":t*3,"inputRadius":1])
        case "Hue":return image.applyingFilter("CIHueAdjust",parameters:["inputAngle":t*2*Double.pi])
        case "None":return image
        default:
            let fx=image.applyingFilter(effect=="Invert" ? "CIColorInvert":"CIPhotoEffect"+effect)
            return image.applyingFilter("CIDissolveTransition",parameters:["inputTargetImage":fx,"inputTime":t])
        }
    }
    func render(_ url:URL,to destination:URL)throws {
        let input=try ImageEngine.load(url)
        let (w,h)=try dimensions(input.width,input.height)
        try Task.checkCancellation()
        let rotated=CIImage(cgImage:input).oriented(rotation==90 ? .right:rotation==180 ? .down:rotation==270 ? .left:.up)
        let area=rotated.extent
        let r=ratio(input.width,input.height)
        let cropped=region(area.width,area.height)
        let cw=cropped.width,ch=cropped.height
        let scaled=rotated.cropped(to:cropped).transformed(by:CGAffineTransform(translationX:-cropped.minX,y:-cropped.minY)).transformed(by:CGAffineTransform(scaleX:Double(w)/cw,y:Double(h)/ch))
        let rect=CGRect(x:0,y:0,width:w,height:h)
        let applied=filtered(scaled)
        let image=try Self.ci.createCGImage(applied,from:rect) ?? fallback(input,w,h,r)
        let base=Double(min(w,h))/100
        let margin=Int(((border+padding)*base).rounded())
        let context=try PictureTools.canvas(w+margin*2,h+margin*2)
        func color(_ rgb:Int)->CGColor {CGColor(srgbRed:Double(rgb>>16&255)/255,green:Double(rgb>>8&255)/255,blue:Double(rgb&255)/255,alpha:1)}
        if !transparent || format=="jpeg" || format=="bmp" {
            context.setFillColor(color(background));context.fill(CGRect(x:0,y:0,width:context.width,height:context.height))
        }
        context.translateBy(x:CGFloat(margin),y:CGFloat(margin))
        let corner=(crop=="Circle" ? 50:radius)*base
        let edge=border*base
        context.saveGState()
        if shadow>0 {context.setShadow(offset:CGSize(width:0,height:-shadow*base/2),blur:shadow*base)}
        if edge>0 || shadow>0 {
            context.setFillColor(color(stroke))
            context.addPath(CGPath(roundedRect:rect.insetBy(dx:-edge,dy:-edge),cornerWidth:corner+edge,cornerHeight:corner+edge,transform:nil));context.fillPath()
        }
        context.restoreGState()
        context.addPath(CGPath(roundedRect:rect,cornerWidth:corner,cornerHeight:corner,transform:nil));context.clip()
        context.saveGState()
        context.translateBy(x:flipX ? CGFloat(w):0,y:flipY ? CGFloat(h):0)
        context.scaleBy(x:flipX ? -1:1,y:flipY ? -1:1)
        if straighten != 0 {
            let angle=straighten*Double.pi/180
            let zoom=abs(cos(angle))+abs(sin(angle))*max(rect.width/rect.height,rect.height/rect.width)
            context.translateBy(x:rect.midX,y:rect.midY)
            context.rotate(by:angle)
            context.scaleBy(x:zoom,y:zoom)
            context.translateBy(x:-rect.midX,y:-rect.midY)
        }
        context.draw(try tone.apply(image),in:rect)
        context.restoreGState()
        try overlays(context,box:rect)
        if !caption.isEmpty {
            let size=min(Double(w)*textSize/100,Double(h)*0.25)
            var attrs:[NSAttributedString.Key:Any]=[.font:NSFont.boldSystemFont(ofSize:size),.foregroundColor:NSColor(cgColor:color(ink)) ?? .white]
            if outline {attrs[.strokeWidth] = -3;attrs[.strokeColor]=NSColor.black}
            let line=CTLineCreateWithAttributedString(NSAttributedString(string:uppercase ? caption.uppercased():caption,attributes:attrs))
            let width=CTLineGetTypographicBounds(line,nil,nil,nil)
            let scale=min(1,Double(w)*0.9/max(1,width))
            let y=position=="Top" ? Double(h)-size*1.2:position=="Center" ? (Double(h)-size*0.7)/2:size*0.45
            context.translateBy(x:(Double(w)-width*scale)/2,y:y);context.scaleBy(x:scale,y:scale)
            CTLineDraw(line,context)
        }
        guard let result=context.makeImage() else {throw AppError.engine("Cannot render the output.")}
        try Task.checkCancellation()
        try ImageEngine.write(result,to:destination,format:format,quality:quality/100)
    }
}

import Accelerate

extension ImageRecipe {
    private func fallback(_ input:CGImage,_ w:Int,_ h:Int,_ ratio:Double)throws->CGImage {
        var src=input
        for _ in 0..<((360-rotation)%360/90) {src=try ImageEngine.rotate(src)}
        let box=region(Double(src.width),Double(src.height))
        let cw=box.width,ch=box.height
        let ctx=try PictureTools.canvas(w,h)
        ctx.interpolationQuality = .high
        ctx.draw(src,in:CGRect(x:-box.minX*Double(w)/cw,y:-box.minY*Double(h)/ch,width:Double(src.width)*Double(w)/cw,height:Double(src.height)*Double(h)/ch))
        guard let raw=ctx.data else {throw AppError.engine("Cannot allocate filter pixels.")}
        let pixels=raw.assumingMemoryBound(to:UInt8.self)
        let t=strength/100
        let step=max(1,Int(t*80)),levels=2+floor(28*t)
        var blurred:[UInt8]=[]
        if ["Blur","Sharpen","Edges"].contains(effect) {
            blurred=[UInt8](repeating:0,count:w*h*4)
            var source=vImage_Buffer(data:raw,height:vImagePixelCount(h),width:vImagePixelCount(w),rowBytes:w*4)
            let kernel=UInt32(effect=="Blur" ? 2*Int(t*40)+1 : 3)
            let code=blurred.withUnsafeMutableBytes { bytes in
                var dest=vImage_Buffer(data:bytes.baseAddress,height:source.height,width:source.width,rowBytes:w*4)
                return vImageBoxConvolve_ARGB8888(&source,&dest,nil,0,0,kernel,kernel,nil,vImage_Flags(kvImageEdgeExtend))
            }
            guard code==kvImageNoError else {throw AppError.engine("Could not filter this image.")}
        }
        let angle=t*Double.pi*2,co=cos(angle),si=sin(angle)/sqrt(3.0)
        func clamp(_ v:Double)->UInt8 {UInt8(max(0,min(255,v.rounded())))}
        // Reverse traversal keeps the top-left sample in each pixelation block intact.
        for y in (0..<h).reversed() {
            if y%64==0 {try Task.checkCancellation()}
            for x in (0..<w).reversed() {
                let i=4*(y*w+x)
                let j=effect=="Pixelate" ? 4*((y/step*step)*w+x/step*step):i
                if effect=="Blur" {
                    for k in 0..<4 {pixels[i+k]=blurred[i+k]}
                    if brightness==0 && contrast==1 && saturation==1 {continue}
                }
                let a=Double(pixels[j+3]);pixels[i+3]=pixels[j+3]
                let r=Double(pixels[j]),g=Double(pixels[j+1]),b=Double(pixels[j+2])
                let gray=0.299*r+0.587*g+0.114*b
                let m=(r+g+b)/3
                for k in 0..<3 {
                    let v=k==0 ? r:k==1 ? g:b
                    var f=v
                    switch effect {
                    case "Grayscale","Mono":f=gray
                    case "Noir":f=(gray-a/2)*1.6+a/2
                    case "Chrome":f=(v-a/2)*1.4+a/2
                    case "Instant":f=v*0.86+(k==0 ? 0.18:k==1 ? 0.1:0.03)*a
                    case "Fade":f=v*0.68+a*0.19
                    case "Sepia":f=gray*(k==0 ? 1.32:k==1 ? 1.06:0.76)
                    case "Invert":f=a-v
                    case "Threshold":f=gray>t*a ? a:0
                    case "Posterize":f=(v*(levels-1)/255).rounded()*255/(levels-1)
                    case "Vignette":
                        let dx=Double(x)/Double(w)-0.5,dy=Double(y)/Double(h)-0.5
                        f=v*(1-2*(dx*dx+dy*dy))
                    case "Sharpen":f=v+2*(v-Double(blurred[i+k]))
                    case "Edges":f=abs(v-Double(blurred[i+k]))*8
                    case "Hue":f=m+co*(v-m)+si*(k==0 ? b-g:k==1 ? r-b:g-r)
                    default: break
                    }
                    let mix=(effect=="Hue" || effect=="Threshold" || effect=="Posterize") ? 1:t
                    let adjusted=gray+(v+(f-v)*mix-gray)*saturation
                    pixels[i+k]=clamp(min(a,(adjusted-a*0.5)*contrast+a*(0.5+brightness)))
                }
            }
        }
        guard let result=ctx.makeImage() else {throw AppError.engine("Cannot render this image.")}
        return result
    }
}
