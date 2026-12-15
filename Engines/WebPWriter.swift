import Foundation
import CoreGraphics

/// Lossless VP8L literal stream using fixed eight-bit component codes.
enum WebPWriter {
    private struct Bits {
        var bytes = Data()
        var carry = 0, count = 0
        mutating func put(_ x:Int,_ n:Int) {
            carry |= x << count
            count += n
            while count >= 8 {
                bytes.append(UInt8(truncatingIfNeeded:carry))
                carry >>= 8
                count -= 8
            }
        }
        mutating func channel(_ extra:Int) {
            put(0,1)
            put(8,4)
            for i in 0..<12 {put(i == 2 || i == 11 ? 1 : 0,3)}
            put(0,1)
            for _ in 0..<256 {put(1,1)}
            if extra>0 {put(0,extra)}
        }
    }
    private static let reversed:[Int] = (0..<256).map { x in
        var v = 0
        for i in 0..<8 {v = v*2+((x>>i)&1)}
        return v
    }
    static func write(_ image:CGImage,to url:URL)throws {
        let w=image.width,h=image.height
        guard w<=16384,h<=16384 else {throw AppError.input("WebP supports at most 16,384 pixels per side.")}
        let ctx=try PictureTools.canvas(w,h)
        ctx.draw(image,in:CGRect(x:0,y:0,width:w,height:h))
        guard let pixels=ctx.data?.assumingMemoryBound(to:UInt8.self) else {throw AppError.engine("Missing pixels.")}
        var b=Bits()
        b.bytes.reserveCapacity(w*h*4+256)
        b.put(0x2f,8);b.put(w-1,14);b.put(h-1,14);b.put(1,1);b.put(0,3)
        b.put(0,3)
        b.channel(24);b.channel(0);b.channel(0);b.channel(0)
        b.put(1,1);b.put(0,3)
        for y in 0..<h {
            try Task.checkCancellation()
            for x in 0..<w {
                let p=pixels.advanced(by:(y*w+x)*4)
                let alpha=Int(p[3])
                for k in [1,0,2] {
                    let v=alpha==0 ? 0 : min(255,(Int(p[k])*255+alpha/2)/alpha)
                    b.put(reversed[v],8)
                }
                b.put(reversed[alpha],8)
            }
        }
        if b.count>0 {b.put(0,8-b.count)}
        var data=Data("RIFF".utf8)
        func u32(_ v:Int) {var x=UInt32(v).littleEndian;withUnsafeBytes(of:&x){data.append(contentsOf:$0)}}
        u32(b.bytes.count+12+b.bytes.count%2)
        data.append(Data("WEBPVP8L".utf8));u32(b.bytes.count)
        data.append(b.bytes)
        if !b.bytes.count.isMultiple(of:2) {data.append(0)}
        try data.write(to:url)
    }
}
