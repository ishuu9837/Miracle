import AppKit
import CoreImage
import ImageIO

enum PhotoLab {
    static let notes:[Int:String] = [
        11:"Width, height and rotation in degrees. Example 800 600 90. Export as PNG.",15:"Enter x y width height in pixels from bottom left for a solid black mask.",18:"Optional address bar title.",20:"Approximate red/green deficiency preview. Use 1, 2 or 3 to change simulation.",21:"Enter 1 for protanopia, 2 for deuteranopia or 3 for tritanopia.",28:"Emboss with a directional convolution.",31:"Grain strength from 1 to 100.",37:"Optional green dominance threshold 0–255.",47:"Choose noir, chrome, fade, mono, instant, invert or sepia.",48:"Choose noir, chrome, fade, mono, instant, invert or sepia.",54:"Grid columns and rows, e.g. 3 2. Up to 100 tiles.",64:"Place the source in a laptop frame.",66:"Optional macOS window title.",73:"Add a rounded phone bezel.",74:"Brightness (−1 to 1), contrast and saturation, e.g. 0.1 1.2 1.1.",83:"Red green blue tolerance, e.g. 255 255 255 24.",84:"Enter x y width height of your own overlay. Fills from adjacent pixels. Origin is bottom left.",86:"Center crop to width height then flip horizontally and rotate right.",88:"Optional window title for the framed screenshot.",91:"Optional threshold 0–255 for ink on a light background.",92:"Optional solarize threshold 0–255.",101:"Optional Windows title.",482:"Optional threshold for dark ink on a light background."
    ]
    static func run(_ n:Int,_ file:URL,_ option:String,_ target:URL)throws->URL {
        let image=try ImageEngine.load(file)
        let w=image.width,h=image.height,source=CIImage(cgImage:image)
        let bounds=source.extent
        let bad=AppError.input("Check the dimensions or options.")
        let v=option.split(whereSeparator:{$0.isWhitespace || $0==","}).compactMap{Double($0)}.filter{$0.isFinite && abs($0)<1000000}
        let a=v.first ?? 0
        let output=target.appendingPathExtension("png")
        func save(_ img:CGImage)throws->URL {try ImageEngine.write(img,to:output,format:"png",quality:1);return output}
        func render(_ transformed:CIImage)throws->URL {
            guard let result=CIContext().createCGImage(transformed,from:bounds) else {throw bad}
            return try save(result)
        }
        if n==54 {
            guard v.count==2,Int(a)>0,Int(v[1])>0,Int(a)*Int(v[1])<=100,Int(a)<=w,Int(v[1])<=h else {throw bad}
            try FileManager.default.createDirectory(at:target,withIntermediateDirectories:false)
            let x=Int(a),y=Int(v[1])
            for r in 0..<y {for col in 0..<x {
                let box=CGRect(x:w*col/x,y:h*r/y,width:w*(col+1)/x-w*col/x,height:h*(r+1)/y-h*r/y)
                guard let crop=image.cropping(to:box) else {throw bad}
                try ImageEngine.write(crop,to:target.appendingPathComponent("tile-\(r+1)-\(col+1).png"),format:"png",quality:1)
            }}
            return target
        }
        if [11,86].contains(n) {
            guard v.count>=2 else {throw bad}
            let width=Int(a),height=Int(v[1])
            let c=try PictureTools.canvas(width,height)
            if n==86 {c.translateBy(x:CGFloat(width),y:0);c.scaleBy(x:-1,y:1)}
            PictureTools.draw(image,c,CGRect(x:0,y:0,width:width,height:height))
            guard var result=c.makeImage() else {throw bad}
            let degrees=n==86 ? 90 : v.count==3 ? Int(v[2]) : 0
            guard degrees%90==0 else {throw bad}
            for _ in 0..<(((degrees/90)%4+4)%4) {result=try ImageEngine.rotate(result)}
            return try save(result)
        }
        if [18,64,66,73,88,101].contains(n) {
            let inset = n==73 ? 18 : n==64 ? 48 : 28
            let title = n==73 || n==64 ? 0 : 42
            let c=try PictureTools.canvas(w+2*inset,h+2*inset+title)
            let frame=CGRect(x:inset,y:inset,width:w,height:h)
            c.setFillColor(CGColor(red:0.15,green:0.13,blue:0.19,alpha:1));c.fill(CGRect(x:0,y:0,width:c.width,height:c.height))
            c.setFillColor(CGColor(gray:0.05,alpha:1))
            c.addPath(CGPath(roundedRect:frame.insetBy(dx:-12,dy:-12).union(CGRect(x:inset,y:inset,width:w,height:h+title)),cornerWidth:16,cornerHeight:16,transform:nil));c.fillPath()
            if n==64 {c.setFillColor(CGColor(gray:0.7,alpha:1));c.fill(CGRect(x:6,y:inset-22,width:c.width-12,height:12))}
            if title>0 {
                for (i,color) in [NSColor.systemRed,.systemYellow,.systemGreen].enumerated() {
                    c.setFillColor(color.cgColor)
                    let x = n==101 ? w+inset-16*(i+1) : inset+16*i
                    c.fillEllipse(in:CGRect(x:x,y:inset+h+15,width:10,height:10))
                }
                let line=CTLineCreateWithAttributedString(NSAttributedString(string:option,attributes:[.foregroundColor:NSColor.white,.font:NSFont.systemFont(ofSize:13)]))
                c.textPosition=CGPoint(x:inset+65,y:inset+h+14);CTLineDraw(line,c)
            }
            if n==73 {
                c.addPath(CGPath(roundedRect:frame,cornerWidth:24,cornerHeight:24,transform:nil));c.clip()
            }
            c.draw(image,in:frame);guard let result=c.makeImage() else {throw bad};return try save(result)
        }
        if n==47 || n==48 {
            let keys=["noir":"CIPhotoEffectNoir","chrome":"CIPhotoEffectChrome","fade":"CIPhotoEffectFade","mono":"CIPhotoEffectMono","instant":"CIPhotoEffectInstant","invert":"CIColorInvert","sepia":"CISepiaTone"]
            guard let key=keys[option.isEmpty ? "chrome" : option.lowercased()] else {throw bad}
            return try render(source.applyingFilter(key))
        }
        if n==74 {
            guard v.count==3,abs(a)<=1,(0...4).contains(v[1]),(0...4).contains(v[2]) else {throw bad}
            return try render(source.applyingFilter("CIColorControls",parameters:["inputBrightness":a,"inputContrast":v[1],"inputSaturation":v[2]]))
        }
        if n==28 {return try render(source.applyingFilter("CIConvolution3X3",parameters:["inputWeights":CIVector(values:[-2,-1,0,-1,1,1,0,1,2],count:9),"inputBias":0.5]))}
        let c=try PictureTools.canvas(w,h);c.draw(image,in:bounds)
        if n==15 || n==84 {
            guard v.count==4,a>=0,v[1]>=0,v[2]>0,v[3]>0,a+v[2]<=Double(w),v[1]+v[3]<=Double(h) else {throw bad}
            let rect=CGRect(x:a,y:v[1],width:v[2],height:v[3])
            if n==15 {c.setFillColor(CGColor(gray:0,alpha:1));c.fill(rect)}
            else {
                let strip=CGRect(x:a>=1 ? a-1:a+v[2],y:Double(h)-v[1]-v[3],width:1,height:v[3])
                guard let patch=image.cropping(to:strip) else {throw bad}
                c.draw(patch,in:rect)
            }
        } else {
            guard let bytes=c.data?.assumingMemoryBound(to:UInt8.self) else {throw bad}
            if n==83 && v.count != 4 {throw bad}
            let threshold=Int(v.first ?? 160)
            var seed:UInt64=0x71e9d21
            let matrix = a==1 ? [[567,433,0],[558,442,0],[0,242,758]] : a==3 ? [[950,50,0],[0,433,567],[0,475,525]] : [[625,375,0],[700,300,0],[0,300,700]]
            for i in 0..<(w*h) {
                if i%65536==0 {try Task.checkCancellation()}
                let p=bytes.advanced(by:i*4),r=Int(p[0]),g=Int(p[1]),b=Int(p[2])
                if n==20 || n==21 {
                    for k in 0..<3 {let m=matrix[k];p[k]=UInt8((r*m[0]+g*m[1]+b*m[2])/1000)}
                } else if n==31 {
                    seed=seed &* 6364136223846793005 &+ 1
                    let delta=(Int(seed>>56)-128)*min(100,max(1,Int(v.first ?? 25)))/128
                    for j in 0..<3 {p[j]=min(p[3],UInt8(clamping:Int(p[j])+delta))}
                } else if n==92 {
                    for k in 0..<3 where Int(p[k])>=threshold {p[k]=p[3] &- min(p[3],p[k])}
                } else {
                    let remove:Bool
                    if n==37 {remove=g-max(r,b)>Int(v.first ?? 32)}
                    else if n==83 {remove=max(abs(r-Int(a)),abs(g-Int(v[1])),abs(b-Int(v[2])))<=Int(v[3])}
                    else {remove=(r+g+b)/3>=threshold}
                    if remove {for j in 0..<4 {p[j]=0}}
                }
            }
        }
        guard let result=c.makeImage() else {throw bad}
        return try save(result)
    }
}
