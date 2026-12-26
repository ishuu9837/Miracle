import AppKit
import CoreImage
import ImageIO
import UniformTypeIdentifiers

enum PictureTools {
    static let filters = [16:"CIGaussianBlur",23:"CIColorMonochrome",26:"CIFalseColor",27:"CIEdges",28:"CIHeightFieldFromMask",31:"CIPhotoEffectNoir",32:"CIGammaAdjust",36:"CIPhotoEffectMono",38:"CIDotScreen",40:"CIHueAdjust",47:"CIPhotoEffectChrome",48:"CIPhotoEffectInstant",61:"CIColorInvert",75:"CILineOverlay",76:"CIPixellate",77:"CIPixellate",81:"CIColorPosterize",89:"CISepiaTone",90:"CISharpenLuminance",97:"CIVignette"]
    static let social = [497:[1080,1080],498:[1080,1920],500:[1584,396],501:[1200,627],502:[800,800],507:[1500,500],508:[1600,900],509:[2560,1440],510:[1280,720]]
    static let ids = Set(filters.keys).subtracting([28,31,47,48]).union(social.keys).union([1,2,3,4,10,14,19,22,24,30,33,34,41,45,46,49,50,55,59,67,70,85,93,94,95,512,505,535])
    static func run(_ n:Int,_ file:URL,_ files:[URL],_ value:String,_ target:URL) throws -> URL {
        let image = try ImageEngine.load(file)
        let w = image.width,h = image.height
        let png = target.appendingPathExtension("png")
        let nums = value.split(whereSeparator:{ !$0.isNumber }).compactMap { Int($0) }
        func save(_ image:CGImage) throws -> URL {
            try ImageEngine.write(image,to:png,format:"png",quality:1); return png
        }
        func report(_ s:String) throws -> URL {
            let url = target.appendingPathExtension("txt")
            try s.write(to:url,atomically:true,encoding:.utf8);return url
        }
        if [46,50,512].contains(n) {
            guard let src = CGImageSourceCreateWithURL(file as CFURL,nil),let props = CGImageSourceCopyPropertiesAtIndex(src,0,nil) else {throw AppError.input("No metadata available.")}
            return try report(n == 46 ? "\(w) × \(h) pixels" : String(describing:props))
        }
        if [34,535].contains(n) {
            let url = target.appendingPathExtension("gif")
            guard let writer = CGImageDestinationCreateWithURL(url as CFURL,UTType.gif.identifier as CFString,files.count,nil) else {throw AppError.engine("GIF creation failed.")}
            CGImageDestinationSetProperties(writer,[kCGImagePropertyGIFDictionary:[kCGImagePropertyGIFLoopCount:0]] as CFDictionary)
            for source in files {
                try Task.checkCancellation()
                CGImageDestinationAddImage(writer,try ImageEngine.load(source,maxDimension:1600),[kCGImagePropertyGIFDictionary:[kCGImagePropertyGIFDelayTime:0.25]] as CFDictionary)
            }
            guard CGImageDestinationFinalize(writer) else {throw AppError.engine("GIF creation failed.")};return url
        }
        if [4,30,33].contains(n) {
            try FileManager.default.createDirectory(at:target,withIntermediateDirectories:false)
            if n == 33 {
                guard let src = CGImageSourceCreateWithURL(file as CFURL,nil),CGImageSourceGetCount(src)<=1000 else {throw AppError.input("Choose up to 1,000 frames.")}
                for i in 0..<CGImageSourceGetCount(src) {
                    try Task.checkCancellation()
                    guard let frame = CGImageSourceCreateImageAtIndex(src,i,nil) else {throw AppError.input("Invalid frame.")}
                    try ImageEngine.write(frame,to:target.appendingPathComponent("frame-\(i+1).png"),format:"png",quality:1)
                }
            } else {
                for side in n == 4 ? [16,32,64,128,256,512,1024] : [16,32,48,180,192,512] {
                    let c = try canvas(side,side);draw(image,c,CGRect(x:0,y:0,width:side,height:side))
                    guard let icon = c.makeImage() else {throw AppError.engine("Icon creation failed.")}
                    try ImageEngine.write(icon,to:target.appendingPathComponent("icon-\(side).png"),format:"png",quality:1)
                }
            }
            return target
        }
        if [24,41,93,94,95].contains(n) {
            let columns = n == 24 || n == 93 ? Int(ceil(sqrt(Double(files.count)))) : n == 95 ? 1 : files.count
            let rows = (files.count+columns-1)/columns
            let tw = min(w,1200), th = max(1,Int(Double(h)*Double(tw)/Double(w)))
            let c = try canvas(tw*columns,th*rows)
            for (i,url) in files.enumerated() {
                try Task.checkCancellation()
                draw(try ImageEngine.load(url),c,CGRect(x:i%columns*tw,y:(rows-1-i/columns)*th,width:tw,height:th))
            }
            guard let result = c.makeImage() else {throw AppError.engine("Cannot combine images.")};return try save(result)
        }
        if let name = filters[n] {
            let ci = CIImage(cgImage:image)
            let keys = [16:"inputRadius",32:"inputPower",40:"inputAngle",76:"inputScale",77:"inputScale",81:"inputLevels",90:"inputSharpness"]
            var params = [String:Any]()
            if let key = keys[n],let x = Double(value),x.isFinite,x>0,x<=100 {params[key] = x}
            if n == 23 {params["inputColor"] = CIColor(red:1,green:0.6,blue:0.25)}
            if n == 97 {params["inputIntensity"] = 1.8}
            let result = ci.clampedToExtent().applyingFilter(name,parameters:params).cropped(to:ci.extent)
            guard let output = CIContext().createCGImage(result,from:ci.extent) else {throw AppError.engine("Filter unavailable.")}
            return try save(output)
        }
        if [14,22,55,70,85].contains(n) {
            let width = n == 55 ? 100 : [22,70].contains(n) ? 96 : w
            let height = max(1,Int(Double(h)*Double(width)/Double(w)*(n == 55 ? 0.48 : 1)))
            let c = try canvas(width,height)
            c.draw(image,in:CGRect(x:0,y:0,width:width,height:height))
            guard let ptr = c.data?.assumingMemoryBound(to:UInt8.self) else { throw AppError.engine("No pixels.") }
            let chars = Array("@%#*+=-:. ")
            var freq = [Int:Int](),ascii = ""
            for i in 0..<(width*height) {
                let p = ptr.advanced(by:i*4)
                let r = Int(p[0]),g = Int(p[1]),b = Int(p[2]),l = (r*3+g*6+b)/10
                if n == 14 {p[0] = l >= (nums.first ?? 128) ? p[3] : 0;p[1] = p[0];p[2] = p[0]}
                else if n == 85 {if min(r,g,b)>235 {for k in 0...3 {p[k] = 0}}}
                else if n == 55 {ascii.append(chars[l*9/255]);if i%width == width-1 {ascii.append("\n")}}
                else {freq[(r/16)*1048576+(g/16)*4096+(b/16)*16,default:0]+=1}
            }
            if n == 55 {return try report(ascii)}
            if !freq.isEmpty {return try report(freq.sorted{$0.value>$1.value}.prefix(8).map{String(format:"#%06X",$0.key)}.joined(separator:"\n"))}
            if let result = c.makeImage() {return try save(result)}
        }
        let inset = n == 1 ? min(500,nums.first ?? 32) : 0
        var size = social[n] ?? [w+2*inset,h+2*inset+(n == 2 ? 96 : 0)]
        if n == 19 {size = [min(w,h),min(w,h)]}
        if [10,45,505].contains(n) {
            guard nums.count == 2 else {throw AppError.input("Enter width and height.")}
            size = nums
        }
        let c = try canvas(size[0],size[1])
        let box = CGRect(x:0,y:0,width:size[0],height:size[1])
        if n == 1 || n == 2 {c.setFillColor(CGColor(gray:1,alpha:1));c.fill(box)}
        if n == 19 || n == 502 {c.addEllipse(in:box);c.clip()}
        if n == 49 {
            if value.lowercased() == "vertical" { c.translateBy(x:0,y:box.height);c.scaleBy(x:1,y:-1) }
            else {c.translateBy(x:box.width,y:0);c.scaleBy(x:-1,y:1)}
        }
        let margin = CGFloat(inset)
        draw(image,c,n == 2 ? CGRect(x:0,y:96,width:w,height:h) : box.insetBy(dx:margin,dy:margin))
        if [2,3,59,67].contains(n) || (social[n] != nil && !value.isEmpty) {
            guard !value.isEmpty else {throw AppError.input("Enter text.")}
            let font = CTFontCreateWithName("Helvetica-Bold" as CFString,min(48,max(12,box.width/18)),nil)
            let line = CTLineCreateWithAttributedString(NSAttributedString(string:value,attributes:[.font:font,.foregroundColor:n == 2 ? NSColor.black : NSColor.white]))
            c.setShadow(offset:CGSize(width:0,height:-1),blur:3)
            c.textPosition = CGPoint(x:box.width*0.05,y:n == 2 ? 36 : box.height*0.08)
            CTLineDraw(line,c)
        }
        guard let output = c.makeImage() else {throw AppError.engine("Rendering failed.")};return try save(output)
    }
    static func canvas(_ w:Int,_ h:Int) throws -> CGContext {
        guard w>0,h>0,w<=30000,h<=30000,w*h<=48000000,let c = CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue|CGBitmapInfo.byteOrder32Big.rawValue) else {throw AppError.input("Choose dimensions under 48 megapixels.")};return c
    }
    static func draw(_ image:CGImage,_ c:CGContext,_ box:CGRect) {
        let scale = max(box.width/CGFloat(image.width),box.height/CGFloat(image.height))
        let width = CGFloat(image.width)*scale,height = CGFloat(image.height)*scale
        c.saveGState();c.clip(to:box);c.interpolationQuality = .high
        c.draw(image,in:CGRect(x:box.midX-width/2,y:box.midY-height/2,width:width,height:height));c.restoreGState()
    }
}
