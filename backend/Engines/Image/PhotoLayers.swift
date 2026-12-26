import CoreGraphics
import Foundation

struct PhotoMark:Equatable,Sendable {
    var kind:String
    var points:[CGPoint]
    var rgb:Int
    var weight:Double
    func draw(_ context:CGContext,w:Double,h:Double) {
        let pixels=points.map{CGPoint(x:$0.x*w,y:(1-$0.y)*h)}
        guard let a=pixels.first,let b=pixels.last else {return}
        let box=CGRect(x:min(a.x,b.x),y:min(a.y,b.y),width:abs(b.x-a.x),height:abs(b.y-a.y))
        let color=CGColor(srgbRed:Double(rgb>>16&255)/255,green:Double(rgb>>8&255)/255,blue:Double(rgb&255)/255,alpha:1)
        context.saveGState()
        defer {context.restoreGState()}
        let line=max(1,weight*min(w,h)/100)
        context.setStrokeColor(color);context.setFillColor(color)
        context.setLineWidth(line);context.setLineJoin(.round);context.setLineCap(.round)
        switch kind {
        case "Rectangle":context.stroke(box)
        case "Ellipse":context.strokeEllipse(in:box)
        case "Highlight":context.setAlpha(0.42);context.fill(box)
        case "Cover":context.fill(box)
        case "Line","Arrow":
            context.move(to:a);context.addLine(to:b)
            if kind=="Arrow" {
                let angle=atan2(b.y-a.y,b.x-a.x)
                for delta in [-0.48,0.48] {
                    context.move(to:b)
                    context.addLine(to:CGPoint(x:b.x-cos(angle+delta)*line*5,y:b.y-sin(angle+delta)*line*5))
                }
            }
            context.strokePath()
        default:
            if kind=="Eraser" {context.setBlendMode(.clear)}
            context.addLines(between:pixels);context.strokePath()
        }
    }
}

struct PhotoLayer:Equatable,Sendable,Identifiable {
    let id=UUID()
    var file:URL
    var opacity=0.8,scale=0.5,x=0.5,y=0.5
}

struct PhotoTone:Equatable,Sendable {
    var exposure=0.0,highlights=0.0,shadows=0.0,vibrance=0.0,warmth=0.0,tint=0.0,grain=0.0,vignette=0.0
    func apply(_ input:CGImage)throws->CGImage {
        if self==PhotoTone() {return input}
        let w=input.width,h=input.height
        let ctx=try PictureTools.canvas(w,h)
        ctx.draw(input,in:CGRect(x:0,y:0,width:w,height:h))
        guard let p=ctx.data?.assumingMemoryBound(to:UInt8.self) else {throw AppError.engine("Unable to adjust this image.")}
        let gain=pow(2,exposure/50)
        var seed:UInt32=73
        for y in 0..<h {
            if y%64==0 {try Task.checkCancellation()}
            let dy=Double(y)/Double(h)-0.5
            for x in 0..<w {
                let i=4*(y*w+x)
                let alpha=Double(p[i+3])
                if alpha==0 {continue}
                let r=Double(p[i]),g=Double(p[i+1]),b=Double(p[i+2])
                let gray=0.299*r+0.587*g+0.114*b
                let l=gray/alpha
                let dx=Double(x)/Double(w)-0.5
                let shading=1-2*(dx*dx+dy*dy)*vignette/100
                let light=(highlights*l*l+shadows*(1-l)*(1-l))/200
                seed=1664525 &* seed &+ 1013904223
                let noise=(Double(seed>>24)/255-0.5)*grain/220
                let boost=(1-(max(r,g,b)-min(r,g,b))/alpha)*vibrance/100
                func channel(_ value:Double,_ balance:Double)->UInt8 {
                    let adjusted=value+(value-gray)*boost+alpha*(light+noise+balance/400)
                    return UInt8(max(0,min(alpha,(adjusted*gain*shading).rounded())))
                }
                p[i]=channel(r,warmth+tint/2);p[i+1]=channel(g,-tint);p[i+2]=channel(b,-warmth+tint/2)
            }
        }
        guard let result=ctx.makeImage() else {throw AppError.engine("Cannot finish adjustments.")}
        return result
    }
}

extension ImageRecipe {
    func overlays(_ context:CGContext,box:CGRect)throws {
        for layer in layers {
            try Task.checkCancellation()
            let source=try ImageEngine.load(layer.file,maxDimension:max(Int(box.width),Int(box.height)))
            let scale=min(box.width/CGFloat(source.width),box.height/CGFloat(source.height))*layer.scale
            let w=CGFloat(source.width)*scale,h=CGFloat(source.height)*scale
            context.saveGState();context.setAlpha(layer.opacity)
            context.draw(source,in:CGRect(x:box.width*layer.x-w/2,y:box.height*(1-layer.y)-h/2,width:w,height:h))
            context.restoreGState()
        }
        if !marks.isEmpty {
            context.beginTransparencyLayer(auxiliaryInfo:nil)
            for mark in marks {mark.draw(context,w:box.width,h:box.height)}
            context.endTransparencyLayer()
        }
    }
}
