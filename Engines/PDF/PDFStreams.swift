import PDFKit
import ImageIO

enum PDFStreams {
    static func extract(_ url:URL,_ folder:URL,images:Bool)throws->URL {
        let bad=AppError.input("No supported embedded objects found or PDF extraction is restricted.")
        guard let pdf=CGPDFDocument(url as CFURL),pdf.isUnlocked,pdf.allowsCopying,pdf.numberOfPages>0 else {throw bad}
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:false)
        var manifest=[String](),seen=Set<CGPDFStreamRef>(),total=0
        func dictionary(_ d:CGPDFDictionaryRef,_ k:String)->CGPDFDictionaryRef? {
            var result:CGPDFDictionaryRef?
            CGPDFDictionaryGetDictionary(d,k,&result)
            return result
        }
        func name(_ d:CGPDFDictionaryRef,_ key:String)->String {
            var p:UnsafePointer<CChar>?
            guard CGPDFDictionaryGetName(d,key,&p),let p else {return ""}
            return String(cString:p)
        }
        func save(_ stream:CGPDFStreamRef,_ label:String)throws {
            guard seen.insert(stream).inserted,let d=CGPDFStreamGetDictionary(stream) else {return}
            var format=CGPDFDataFormat.raw
            guard let raw=CGPDFStreamCopyData(stream,&format) else {return}
            total+=CFDataGetLength(raw)
            guard total<512_000_000,manifest.count<5000 else {throw AppError.input("PDF extraction limit exceeded.")}
            let stem=folder.appendingPathComponent("Object-\(manifest.count+1)")
            let file:URL
            if images && format == .raw {
                var w=0,h=0,b=0
                let space=name(d,"ColorSpace")
                var color:CGColorSpace?
                if space=="DeviceRGB" {color=CGColorSpaceCreateDeviceRGB()}
                if space=="DeviceGray" {color=CGColorSpaceCreateDeviceGray()}
                var array:CGPDFArrayRef?,tag:UnsafePointer<CChar>?,profile:CGPDFStreamRef?
                if CGPDFDictionaryGetArray(d,"ColorSpace",&array),let array,
                    CGPDFArrayGetName(array,0,&tag),let tag,String(cString:tag)=="ICCBased",
                    CGPDFArrayGetStream(array,1,&profile),let profile,let bytes=CGPDFStreamCopyData(profile,&format) {
                    color=CGColorSpace(iccData:bytes)
                }
                guard let color,[1,3].contains(color.numberOfComponents),CGPDFDictionaryGetInteger(d,"Width",&w),
                      CGPDFDictionaryGetInteger(d,"Height",&h),CGPDFDictionaryGetInteger(d,"BitsPerComponent",&b),
                      b==8,(1...32000).contains(w),(1...32000).contains(h) else {return}
                let channels=color.numberOfComponents
                guard w*h*channels==CFDataGetLength(raw),let provider=CGDataProvider(data:raw),
                    let image=CGImage(width:w,height:h,bitsPerComponent:8,bitsPerPixel:8*channels,bytesPerRow:w*channels,space:color,bitmapInfo:[],provider:provider,decode:nil,shouldInterpolate:false,intent:.defaultIntent) else {return}
                file=stem.appendingPathExtension("png")
                guard let dest=CGImageDestinationCreateWithURL(file as CFURL,"public.png" as CFString,1,nil) else {throw bad}
                CGImageDestinationAddImage(dest,image,nil)
                guard CGImageDestinationFinalize(dest) else {throw bad}
            } else {
                file=stem.appendingPathExtension(images ? (format == .jpegEncoded ? "jpg":"jp2"):"bin")
                try (raw as Data).write(to:file,options:.withoutOverwriting)
            }
            manifest.append(file.lastPathComponent+"    "+label.components(separatedBy:.newlines).joined(separator:" "))
        }
        var visited=Set<CGPDFDictionaryRef>()
        func walk(_ d:CGPDFDictionaryRef,_ depth:Int)throws {
            guard depth<32,visited.insert(d).inserted else {return}
            var a:CGPDFArrayRef?
            if CGPDFDictionaryGetArray(d,"Kids",&a),let a {
                for i in 0..<CGPDFArrayGetCount(a) {
                    var child:CGPDFDictionaryRef?
                    if CGPDFArrayGetDictionary(a,i,&child),let child {try walk(child,depth+1)}
                }
            }
            if CGPDFDictionaryGetArray(d,"Names",&a),let a {
                for i in stride(from:1,to:CGPDFArrayGetCount(a),by:2) {
                    var spec:CGPDFDictionaryRef?,stream:CGPDFStreamRef?,label:CGPDFStringRef?
                    guard CGPDFArrayGetDictionary(a,i,&spec),let spec,let ef=dictionary(spec,"EF"),
                        CGPDFDictionaryGetStream(ef,"F",&stream) || CGPDFDictionaryGetStream(ef,"UF",&stream),let stream else {continue}
                    CGPDFArrayGetString(a,i-1,&label)
                    let title=label.flatMap { CGPDFStringCopyTextString($0) } as String? ?? "Attachment"
                    try save(stream,title)
                }
            }
        }
        if images {
            for i in 1...pdf.numberOfPages {
                guard let page=pdf.page(at:i)?.dictionary,let resources=dictionary(page,"Resources"),let objects=dictionary(resources,"XObject") else {continue}
                var streams=[CGPDFStreamRef]()
                CGPDFDictionaryApplyBlock(objects,{ _,obj,_ in
                    var st:CGPDFStreamRef?
                    if CGPDFObjectGetValue(obj,.stream,&st),let st {streams.append(st)}
                    return true
                },nil)
                for st in streams {
                    if let d=CGPDFStreamGetDictionary(st),name(d,"Subtype")=="Image" {try save(st,"Page \(i)")}
                }
            }
        } else if let catalog=pdf.catalog,let names=dictionary(catalog,"Names"),let files=dictionary(names,"EmbeddedFiles") {
            try walk(files,0)
        }
        guard !manifest.isEmpty else {throw bad}
        try manifest.joined(separator:"\n").write(to:folder.appendingPathComponent("Contents.txt"),atomically:true,encoding:.utf8)
        return folder
    }
}
