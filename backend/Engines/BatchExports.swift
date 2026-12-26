import PDFKit
import Vision
import CoreText
@preconcurrency import AVFoundation

enum BatchExports {
    static func run(_ id:String,_ input:URL,_ root:URL,_ params:JobParameters) async throws -> URL {
        let file=root.appendingPathComponent(UUID().uuidString)
        switch id {
        case "batch_unlock":
            guard !params.secret.isEmpty,let doc=PDFDocument(url:input),doc.isLocked,
                  doc.unlock(withPassword:params.secret),!doc.isLocked else {
                throw AppError.input("Choose a locked PDF and enter its current password.")
            }
            let copy=PDFDocument()
            for i in 0..<doc.pageCount {
                try Task.checkCancellation()
                guard let page=doc.page(at:i)?.copy() as? PDFPage else {throw AppError.engine("Failed to copy a page.")}
                copy.insert(page,at:i)
            }
            let url=file.appendingPathExtension("pdf")
            guard copy.write(to:url),let result=PDFDocument(url:url),!result.isEncrypted,result.pageCount==doc.pageCount else {
                throw AppError.engine("Could not save an unlocked PDF.")
            }
            return url
        case "batch_ocr":
            let url=file.appendingPathExtension("pdf")
            try searchable(input,url)
            return url
        case "batch_image","batch_video":
            guard let kb=Int(params.toolValue),(1...2_000_000).contains(kb) else {throw AppError.input("Enter a target from 1 to 2,000,000 KB.")}
            let budget=kb*1000
            if id=="batch_image" {
                let image=try ImageEngine.load(input)
                for quality in [0.95,0.82,0.7,0.55,0.4,0.25,0.1] {
                    try Task.checkCancellation()
                    let url=root.appendingPathComponent(UUID().uuidString+".jpg")
                    try ImageEngine.write(image,to:url,format:"jpeg",quality:quality)
                    if try fits(url,budget) {return url}
                    try FileManager.default.removeItem(at:url)
                }
            } else {
                let duration=try await AVURLAsset(url:input).load(.duration).seconds
                guard duration.isFinite,duration>0 else {throw AppError.input("Choose a video with a readable duration.")}
                for factor in [0.94,0.72,0.5] {
                    try Task.checkCancellation()
                    let rate=min(100000000,Double(budget)*8*factor/duration-96000)
                    if rate<32000 {break}
                    let url=root.appendingPathComponent(UUID().uuidString+".mp4")
                    let args=["-nostdin","-loglevel","error","-protocol_whitelist","file,pipe,crypto","-i",input.path,"-map","0:v:0","-map","0:a:0?","-vf","pad=ceil(iw/2)*2:ceil(ih/2)*2","-pix_fmt","yuv420p","-c:v","libx264","-b:v",String(Int(rate)),"-c:a","aac","-b:a","96000",url.path]
                    try await ProcessRunner.run(EngineLocator.ffmpeg,arguments:args,directory:root,timeout:3600)
                    if try fits(url,budget) {return url}
                    try FileManager.default.removeItem(at:url)
                }
            }
            throw AppError.input("Could not reach \(kb) KB at this resolution. Increase the target or reduce the dimensions.")
        default:throw AppError.unsupported("Unknown batch tool.")
        }
    }
    static func fits(_ url:URL,_ budget:Int)throws->Bool {
        let size=try url.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? 0
        return size>0 && size<=budget
    }
    static func searchable(_ input:URL,_ output:URL)throws {
        let doc=FileCategory.resolve(input) == .pdf ? try PDFEngine.open(input):nil
        guard let ctx=CGContext(output as CFURL,mediaBox:nil,nil) else {throw AppError.engine("Cannot write PDF.")}
        var found=false
        for i in 0..<(doc?.pageCount ?? 1) {
            try Task.checkCancellation()
            try autoreleasepool {
                let image:CGImage
                let bounds:CGRect
                if let doc {
                    guard let page=doc.page(at:i) else {throw AppError.input("Unreadable PDF page.")}
                    image=try PDFEngine.render(page)
                    bounds=CGRect(origin:.zero,size:page.bounds(for:.mediaBox).size)
                } else {
                    image=try ImageEngine.load(input)
                    bounds=CGRect(x:0,y:0,width:image.width,height:image.height)
                }
                let request=VNRecognizeTextRequest()
                request.recognitionLevel = .accurate
                try VNImageRequestHandler(cgImage:image).perform([request])
                var box=bounds
                let data=Data(bytes:&box,count:MemoryLayout<CGRect>.size)
                ctx.beginPDFPage([kCGPDFContextMediaBox:data] as CFDictionary)
                ctx.draw(image,in:bounds)
                for observation in request.results ?? [] {
                    guard let text=observation.topCandidates(1).first?.string,!text.isEmpty else {continue}
                    let rect=observation.boundingBox.applying(CGAffineTransform(scaleX:bounds.width,y:bounds.height))
                    let line=CTLineCreateWithAttributedString(NSAttributedString(string:text,attributes:[.font:NSFont.systemFont(ofSize:rect.height)]))
                    ctx.saveGState()
                    ctx.setTextDrawingMode(.invisible)
                    ctx.textMatrix = .identity
                    ctx.translateBy(x:rect.minX,y:rect.minY+rect.height*0.15)
                    ctx.scaleBy(x:rect.width/max(1,CGFloat(CTLineGetTypographicBounds(line,nil,nil,nil))),y:1)
                    ctx.textPosition = .zero
                    CTLineDraw(line,ctx)
                    ctx.restoreGState()
                    found=true
                }
                ctx.endPDFPage()
            }
        }
        ctx.closePDF()
        guard found,let text=PDFDocument(url:output)?.string,!text.isEmpty else {throw AppError.input("No text recognized. Try a sharper scan.")}
    }
}
