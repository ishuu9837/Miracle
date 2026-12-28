import Vision
import PDFKit
import CryptoKit
import SQLite3
import Security
@preconcurrency import AVFoundation

enum LocalLab {
    static let bad = AppError.input("Check the selected files and the options shown above.")
    static func run(_ n:Int,_ file:URL,_ files:[URL],_ value:String,_ target:URL) async throws -> URL {
        func dest(_ ext:String)->URL {target.appendingPathExtension(ext)}
        func report(_ s:String)throws->URL {
            try s.write(to:dest("txt"),atomically:true,encoding:.utf8)
            return dest("txt")
        }
        let fm=FileManager.default
        let opt=value.trimmingCharacters(in:.whitespacesAndNewlines)
        switch n {
        case 600:
            if file.pathExtension.lowercased()=="pdf" {
                return try report(PDFExportEngine.texts(PDFEngine.open(file)).joined(separator:"\n\n"))
            }
            let request=VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            try VNImageRequestHandler(cgImage:ImageEngine.load(file)).perform([request])
            return try report((request.results ?? []).compactMap{$0.topCandidates(1).first?.string}.joined(separator:"\n"))
        case 601:
            try await PDFExportEngine.convert(file,to:dest("docx"),format:"docx",directory:target.deletingLastPathComponent())
            return dest("docx")
        case 602...606:
            let doc=try PDFEngine.open(file)
            if n==606 {
                let rows=try PDFExportEngine.texts(doc).flatMap{$0.components(separatedBy:.newlines)}.map{$0.components(separatedBy:"\t")}
                return try Tables.write(rows,target)
            }
            if n==602 {
                var fields=[String:String]()
                for line in opt.split(whereSeparator:\.isNewline) {
                    let pair=line.split(separator:"=",maxSplits:1,omittingEmptySubsequences:false)
                    guard pair.count==2 else {throw bad}
                    fields[String(pair[0])]=String(pair[1])
                }
                var names=Set<String>()
                for i in 0..<doc.pageCount {
                    for a in doc.page(at:i)?.annotations ?? [] where a.widgetFieldType == .text {
                        if let key=a.fieldName {names.insert(key);if let text=fields[key] {a.widgetStringValue=text}}
                    }
                }
                guard !fields.isEmpty,Set(fields.keys).isSubset(of:names) else {throw AppError.input("Text fields: "+names.sorted().joined(separator:", "))}
                guard doc.write(to:dest("pdf")) else {throw bad}
                return dest("pdf")
            }
            if n==605 {
                guard let limit=Int(opt),(1...512).contains(limit) else {throw bad}
                try fm.createDirectory(at:target,withIntermediateDirectories:false)
                var part=PDFDocument(),num=1
                func flush()throws {
                    guard let data=part.dataRepresentation(),data.count<=limit*1000000 else {throw AppError.input("A page exceeds the part size. Increase the limit.")}
                    try data.write(to:target.appendingPathComponent("Part-\(num).pdf"))
                    num+=1;part=PDFDocument()
                }
                for i in 0..<doc.pageCount {
                    try Task.checkCancellation()
                    guard let page=doc.page(at:i)?.copy() as? PDFPage else {throw bad}
                    part.insert(page,at:part.pageCount)
                    if (part.dataRepresentation()?.count ?? Int.max)>limit*1000000 {
                        guard part.pageCount>1 else {throw bad}
                        part.removePage(at:part.pageCount-1);try flush();part.insert(page,at:0)
                    }
                }
                try flush();return target
            }
            if n==604 && files.count != 2 {throw bad}
            let other = n==604 ? try PDFEngine.open(files[1]) : nil
            guard other == nil || other?.pageCount==doc.pageCount else {throw bad}
            guard let writer=CGContext(dest("pdf") as CFURL,mediaBox:nil,nil) else {throw bad}
            defer {writer.closePDF()}
            for i in 0..<doc.pageCount {
                try Task.checkCancellation()
                guard let page=doc.page(at:i) else {throw bad}
                var box=CGRect(origin:.zero,size:page.bounds(for:.mediaBox).size)
                let data=Data(bytes:&box,count:MemoryLayout<CGRect>.size)
                writer.beginPDFPage([kCGPDFContextMediaBox:data] as CFDictionary)
                writer.draw(try PDFEngine.render(page),in:box)
                if let second=other?.page(at:i) {
                    writer.setBlendMode(.difference)
                    writer.draw(try PDFEngine.render(second),in:box)
                    writer.setBlendMode(.normal)
                }
                writer.endPDFPage()
            }
            return dest("pdf")
        case 609:
            let r=VNDetectBarcodesRequest()
            try VNImageRequestHandler(cgImage:ImageEngine.load(file)).perform([r])
            return try report((r.results ?? []).compactMap{$0.payloadStringValue}.joined(separator:"\n"))
        case 610:
            guard opt.count==64,opt.allSatisfy(\.isHexDigit) else {throw bad}
            let h=try FileHandle(forReadingFrom:file);defer {try? h.close()}
            var hash=SHA256()
            while let data=try h.read(upToCount:1048576),!data.isEmpty {try Task.checkCancellation();hash.update(data:data)}
            let actual=hash.finalize().map{String(format:"%02x",$0)}.joined()
            guard actual==opt.lowercased() else {throw AppError.input("Checksum mismatch. Computed SHA-256: "+actual)}
            return try report("SHA-256 matches\n"+actual)
        case 614...619:return try Tables.run(n,files,opt,target)
        case 620...622:
            if n==621 {
                guard ["type","date"].contains(opt) else {throw bad}
                let formatter=DateFormatter();formatter.dateFormat="yyyy-MM-dd"
                try fm.createDirectory(at:target,withIntermediateDirectories:false)
                for item in try fm.contentsOfDirectory(at:file,includingPropertiesForKeys:nil,options:.skipsHiddenFiles) {
                    try Task.checkCancellation()
                    let meta=try item.resourceValues(forKeys:[.isSymbolicLinkKey,.isRegularFileKey,.contentModificationDateKey])
                    guard meta.isRegularFile==true,meta.isSymbolicLink != true else {continue}
                    let group=opt=="date" ? meta.contentModificationDate.map{formatter.string(from:$0)} ?? "Unknown" : "Type-"+String(item.pathExtension.filter{$0.isLetter || $0.isNumber}.prefix(32)).lowercased()
                    let dir=target.appendingPathComponent(group)
                    try fm.createDirectory(at:dir,withIntermediateDirectories:true)
                    try fm.copyItem(at:item,to:dir.appendingPathComponent(item.lastPathComponent))
                }
                return target
            }
            guard let items=fm.enumerator(at:file,includingPropertiesForKeys:nil,options:[.skipsPackageDescendants]) else {throw bad}
            var result=[String]()
            while let url = items.nextObject() as? URL {
                try Task.checkCancellation()
                let info=try url.resourceValues(forKeys:[.isSymbolicLinkKey,.isDirectoryKey,.isRegularFileKey])
                if info.isSymbolicLink==true {continue}
                if n==620 {
                    if info.isDirectory==true,try fm.contentsOfDirectory(atPath:url.path).isEmpty {result.append(url.path)}
                } else if info.isRegularFile==true {
                    if url.pathExtension.lowercased()=="pdf" {
                        if PDFDocument(url:url)?.documentAttributes?[PDFDocumentAttribute.authorAttribute] != nil {result.append("Author · "+url.path)}
                    } else if let src=CGImageSourceCreateWithURL(url as CFURL,nil),let props=CGImageSourceCopyPropertiesAtIndex(src,0,nil) as? [String:Any] {
                        if props[kCGImagePropertyGPSDictionary as String] != nil {result.append("GPS · "+url.path)}
                        if props[kCGImagePropertyExifDictionary as String] != nil {result.append("EXIF · "+url.path)}
                    }
                }
            }
            return try report(result.isEmpty ? "No matches in readable entries.":result.joined(separator:"\n"))
        case 623:
            guard let size=Int(opt),(1...512).contains(size) else {throw bad}
            let h=try FileHandle(forReadingFrom:file);defer {try? h.close()}
            try fm.createDirectory(at:target,withIntermediateDirectories:false)
            var i=0
            while let data=try h.read(upToCount:size*1000000),!data.isEmpty {
                try Task.checkCancellation();i+=1
                try data.write(to:target.appendingPathComponent(String(format:"part-%08d",i)))
            }
            guard i>0 else {throw bad};return target
        case 624:
            guard files.count>1,opt.count<16,opt.allSatisfy({$0.isLetter || $0.isNumber}) else {throw bad}
            let url=dest(opt.isEmpty ? "bin":opt)
            try Data().write(to:url)
            let output=try FileHandle(forWritingTo:url);defer {try? output.close()}
            for part in files.sorted(by:{$0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending}) {
                let h=try FileHandle(forReadingFrom:part);defer {try? h.close()}
                while let data=try h.read(upToCount:1048576),!data.isEmpty {try Task.checkCancellation();try output.write(contentsOf:data)}
            }
            return url
        case 625:
            let audio=try AVAudioFile(forReading:file)
            let fmt=audio.processingFormat
            guard let b=AVAudioPCMBuffer(pcmFormat:fmt,frameCapacity:4096) else {throw bad}
            var start:Double?,lines=[String]()
            func finish(_ end:Double) {
                if let start,end-start>=0.5 {lines.append(String(format:"%.3f – %.3f s",start,end))}
                start=nil
            }
            while audio.framePosition<audio.length {
                try Task.checkCancellation()
                let t=Double(audio.framePosition)/fmt.sampleRate
                try audio.read(into:b)
                guard b.frameLength>0,let samples=b.floatChannelData else {break}
                let quiet=(0..<Int(fmt.channelCount)).allSatisfy{ ch in (0..<Int(b.frameLength)).allSatisfy{ abs(samples[ch][$0])<0.01 } }
                if quiet {start=start ?? t} else {finish(t)}
            }
            finish(Double(audio.length)/fmt.sampleRate)
            return try report(lines.isEmpty ? "No silence detected":lines.joined(separator:"\n"))
        case 626...628:
            let composition=AVMutableComposition()
            var cursor=CMTime.zero
            for url in files {
                let asset=AVURLAsset(url:url)
                let duration=try await asset.load(.duration)
                try await composition.insertTimeRange(CMTimeRange(start:.zero,duration:duration),of:asset,at:cursor)
                cursor=cursor+duration
                if n != 626 {break}
            }
            let format=n==628 ? AVAssetExportPresetAppleM4A:n==627 ? AVAssetExportPresetHEVCHighestQuality:AVAssetExportPresetHighestQuality
            let url=dest(n==628 ? "m4a":"mov")
            guard let session=AVAssetExportSession(asset:composition,presetName:format) else {throw bad}
            if #available(macOS 15,*) {try await session.export(to:url,as:n==628 ? .m4a:.mov)}
            else {session.outputURL=url;session.outputFileType=n==628 ? .m4a:.mov;await session.export();guard session.status == .completed else {throw bad}}
            return url
        case 641:
            guard let src=CGImageSourceCreateWithURL(file as CFURL,nil),CGImageSourceGetCount(src)>1,CGImageSourceGetCount(src)<=1000 else {throw bad}
            let side=Int(opt) ?? 480
            guard (32...2048).contains(side),let out=CGImageDestinationCreateWithURL(dest("gif") as CFURL,"com.compuserve.gif" as CFString,CGImageSourceGetCount(src),nil) else {throw bad}
            CGImageDestinationSetProperties(out,CGImageSourceCopyProperties(src,nil))
            for i in 0..<CGImageSourceGetCount(src) {
                try Task.checkCancellation()
                guard let frame=CGImageSourceCreateThumbnailAtIndex(src,i,[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceThumbnailMaxPixelSize:side] as CFDictionary) else {throw bad}
                CGImageDestinationAddImage(out,frame,CGImageSourceCopyPropertiesAtIndex(src,i,nil))
            }
            guard CGImageDestinationFinalize(out) else {throw bad}
            return dest("gif")
        case 642:return try await AudioDucking.mix(files,target)
        case 643:
            let fields=opt.components(separatedBy:"|")
            guard fields.count==2,let out=CGImageDestinationCreateWithURL(dest("jpg") as CFURL,"public.jpeg" as CFString,1,nil) else {throw bad}
            let tags=[kCGImagePropertyTIFFArtist:fields[0],kCGImagePropertyTIFFImageDescription:fields[1]]
            CGImageDestinationAddImage(out,try ImageEngine.load(file),[kCGImagePropertyTIFFDictionary:tags] as CFDictionary)
            guard CGImageDestinationFinalize(out) else {throw bad}
            return dest("jpg")
        case 630:
            var db:OpaquePointer?
            defer {sqlite3_close(db)}
            guard sqlite3_open_v2(file.path,&db,SQLITE_OPEN_READONLY,nil)==SQLITE_OK else {throw bad}
            sqlite3_exec(db,"PRAGMA trusted_schema=OFF",nil,nil,nil)
            func query(_ sql:String)throws->[[String]] {
                var stmt:OpaquePointer?
                guard sqlite3_prepare_v2(db,sql,-1,&stmt,nil)==SQLITE_OK else {throw bad}
                defer {sqlite3_finalize(stmt)}
                var rows=[[String]]()
                while sqlite3_step(stmt)==SQLITE_ROW {
                    let row=(0..<sqlite3_column_count(stmt)).map { i in sqlite3_column_text(stmt,i).map{String(String(cString:$0).prefix(256))} ?? "NULL" }
                    rows.append(row)
                }
                return rows
            }
            var lines=[String]()
            for row in try query("SELECT name FROM sqlite_master WHERE type='table' AND sql NOT LIKE 'CREATE VIRTUAL%' LIMIT 50") {
                lines.append(row[0])
                let name=row[0].replacingOccurrences(of:"\"",with:"\"\"")
                lines += try query("SELECT * FROM \"\(name)\" LIMIT 100").map{$0.joined(separator:"\t")}
            }
            return try report(lines.joined(separator:"\n"))
        case 631:
            var data=try NativeTools.bounded(file)
            if let text=String(data:data,encoding:.utf8),text.contains("-----BEGIN CERTIFICATE-----") {
                let body=text.components(separatedBy:"-----BEGIN CERTIFICATE-----")[1].components(separatedBy:"-----END CERTIFICATE-----")[0]
                guard let decoded=Data(base64Encoded:body,options:.ignoreUnknownCharacters) else {throw bad};data=decoded
            }
            guard let cert=SecCertificateCreateWithData(nil,data as CFData) else {throw bad}
            return try report(String(describing:SecCertificateCopyValues(cert,nil,nil) as NSDictionary?))
        default:return try photo(n,file,files,opt,target)
        }
    }
}

extension LocalLab {
    static func photo(_ n:Int,_ file:URL,_ files:[URL],_ opt:String,_ target:URL)throws->URL {
        let nums=opt.split(whereSeparator:{$0=="," || $0.isWhitespace}).compactMap{Int($0)}
        let image=try ImageEngine.load(n==634 ? (files.first{$0.pathExtension.lowercased() != "cube"} ?? file):file)
        let png=target.appendingPathExtension("png")
        let w=image.width,h=image.height
        if n==611 {
            guard nums.count==2,(16...16000).contains(nums[0]),(1...100).contains(nums[1]) else {throw bad}
            let temp=target.appendingPathExtension("jpg")
            defer {try? FileManager.default.removeItem(at:temp)}
            let thumb=try ImageEngine.load(file,maxDimension:nums[0])
            try ImageEngine.write(thumb,to:temp,format:"jpeg",quality:Double(nums[1])/100)
            let url=target.appendingPathExtension("webp")
            try WebPWriter.write(ImageEngine.load(temp),to:url)
            return url
        }
        if n==612 {
            guard (2...64).contains(files.count) else {throw bad}
            let side=Int(ceil(sqrt(Double(files.count)))),size=512
            let c=try PictureTools.canvas(side*size,side*size)
            for (i,url) in files.enumerated() {
                let src=try ImageEngine.load(url,maxDimension:size)
                let scale=Double(size-8)/Double(max(src.width,src.height))
                let width=scale*Double(src.width),height=scale*Double(src.height)
                c.draw(src,in:CGRect(x:Double(i%side*size)+(512-width)/2,y:Double((side-1-i/side)*size)+(512-height)/2,width:width,height:height))
            }
            guard let out=c.makeImage() else {throw bad}
            try ImageEngine.write(out,to:png,format:"png",quality:1);return png
        }
        if n==635 {
            guard w*h<=32000000 else {throw bad}
            var bytes=[UInt8](repeating:0,count:w*h*4)
            let decoded:String? = try bytes.withUnsafeMutableBytes { buf in
                guard let c=CGContext(data:buf.baseAddress,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue) else {throw bad}
                c.draw(image,in:CGRect(x:0,y:0,width:w,height:h))
                let b=buf.bindMemory(to:UInt8.self)
                if opt.isEmpty {
                    var data=[UInt8]()
                    for i in 0..<min(65540,w*h/8) {
                        var x:UInt8=0
                        for j in 0..<8 {x=(x<<1)|(b[(i*8+j)*4+2]&1)}
                        if i==3 && data != [77,73,82] {throw bad}
                        if x==0 && i>=3 {return String(decoding:data.dropFirst(3),as:UTF8.self)}
                        data.append(x)
                    }
                    throw bad
                }
                let payload=Array(("MIR"+opt).utf8)+[UInt8(0)]
                guard payload.count<=65539,payload.count*8<=w*h else {throw bad}
                for (i,x) in payload.enumerated() {
                    for j in 0..<8 {let o=(i*8+j)*4+2;b[o]=(b[o]&254)|((x>>(7-j))&1)}
                }
                guard let out=c.makeImage() else {throw bad}
                try ImageEngine.write(out,to:png,format:"png",quality:1)
                return nil
            }
            if let decoded {let txt=target.appendingPathExtension("txt");try decoded.write(to:txt,atomically:true,encoding:.utf8);return txt}
            return png
        }
        var ci=CIImage(cgImage:image)
        switch n {
        case 608:
            let scale=Int(opt) ?? 2
            guard (2...3).contains(scale),w*h*scale*scale<=64000000 else {throw bad}
            ci=ci.applyingFilter("CILanczosScaleTransform",parameters:["inputScale":scale,"inputAspectRatio":1])
        case 632:
            for filter in ci.autoAdjustmentFilters(options:[.enhance:false,.redEye:true]) {
                filter.setValue(ci,forKey:kCIInputImageKey)
                if let output=filter.outputImage {ci=output}
            }
        case 633:
            guard nums.count==8 else {throw bad}
            var options=[String:Any]()
            for (i,key) in ["inputTopLeft","inputTopRight","inputBottomRight","inputBottomLeft"].enumerated() {
                let x=nums[i*2],y=nums[i*2+1]
                guard (0...w).contains(x),(0...h).contains(y) else {throw bad}
                options[key]=CIVector(x:CGFloat(x),y:CGFloat(h-y))
            }
            ci=ci.applyingFilter("CIPerspectiveCorrection",parameters:options)
        case 634:
            guard let lut=files.first(where:{$0.pathExtension.lowercased()=="cube"}) else {throw bad}
            var values=[Float](),dim=0
            for line in String(decoding:try NativeTools.bounded(lut),as:UTF8.self).split(whereSeparator:\.isNewline) {
                let parts=line.split(whereSeparator:\.isWhitespace)
                if parts.first=="LUT_3D_SIZE",parts.count==2 {dim=Int(parts[1]) ?? 0}
                if parts.count==3,let r=Float(parts[0]),let g=Float(parts[1]),let b=Float(parts[2]) {values += [r,g,b,1]}
            }
            guard (2...64).contains(dim),values.count==dim*dim*dim*4 else {throw bad}
            ci=ci.applyingFilter("CIColorCube",parameters:["inputCubeDimension":dim,"inputCubeData":values.withUnsafeBytes{Data($0)}])
        default:throw bad
        }
        guard ci.extent.width*ci.extent.height<=64000000,let result=CIContext().createCGImage(ci,from:ci.extent) else {throw bad}
        try ImageEngine.write(result,to:png,format:"png",quality:1)
        return png
    }
}

enum AudioDucking {
    static let audio = Set(["mp3","wav","m4a","flac","aiff","aif","ogg","opus","wma","aac"])
    static let video = Set(["mp4","mov","m4v"])
    static func issue(_ inputs:[URL]) -> String? {
        guard !inputs.isEmpty else {return "Choose a background track or a video with sound, then add a voice track."}
        guard inputs.count<=2 else {return "Select exactly two files. Clear the selection to start again."}
        let ext=inputs[0].pathExtension.lowercased()
        guard audio.contains(ext) || video.contains(ext) else {return "Use an audio file or an MP4, MOV or M4V video as the background."}
        guard inputs.count==2 else {return "Add a separate voice track. The background will get quieter when the voice plays."}
        guard audio.contains(inputs[1].pathExtension.lowercased()) else {return "Choose an audio file for the voice track. Video belongs in the first slot."}
        guard inputs[0].standardizedFileURL != inputs[1].standardizedFileURL else {return "Choose a different file for the voice track."}
        return nil
    }
    static func mix(_ inputs:[URL],_ target:URL) async throws -> URL {
        if let error=issue(inputs) {throw AppError.input(error)}
        let root=target.deletingLastPathComponent()
        let work=root.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:work,withIntermediateDirectories:false)
        defer {try? FileManager.default.removeItem(at:work)}
        var tracks=[AVAudioFile]()
        for (index,url) in inputs.enumerated() {
            try Task.checkCancellation()
            let wav=work.appendingPathComponent("source-\(index).wav")
            do {
                try await ProcessRunner.run(EngineLocator.ffmpeg,arguments:["-nostdin","-v","error","-i",url.path,"-map","0:a:0","-vn","-ac","2","-ar","48000","-c:a","pcm_s16le",wav.path],directory:work,timeout:3600)
                let track=try AVAudioFile(forReading:wav)
                guard track.length>0 else {throw AppError.input("Empty audio")}
                tracks.append(track)
            } catch {
                try Task.checkCancellation()
                let role=index==0 ? "background":"voice"
                throw AppError.input("Could not decode the "+role+" track. Check that "+url.lastPathComponent+" has playable audio and there is free disk space.")
            }
        }
        let ext=inputs[0].pathExtension.lowercased()
        let movie=video.contains(ext)
        let output=target.appendingPathExtension(movie ? (ext=="mov" ? "mov":"mp4"):"wav")
        let mix=movie ? work.appendingPathComponent("mix.wav"):output
        try render(tracks[0],tracks[1],mix)
        if movie {
            let encoded=work.appendingPathComponent("result."+output.pathExtension)
            try await ProcessRunner.run(EngineLocator.ffmpeg,arguments:["-nostdin","-v","error","-i",inputs[0].path,"-i",mix.path,"-map","0:v:0","-map","1:a:0","-c:v","copy","-c:a","aac","-b:a","256k","-movflags","+faststart",encoded.path],directory:work,timeout:3600)
            try FileManager.default.moveItem(at:encoded,to:output)
        }
        return output
    }

    private static func render(_ bed:AVAudioFile,_ voice:AVAudioFile,_ output:URL)throws {
        let format=bed.processingFormat
        guard format.channelCount==2,format==voice.processingFormat,
              let a=AVAudioPCMBuffer(pcmFormat:format,frameCapacity:480),
              let b=AVAudioPCMBuffer(pcmFormat:format,frameCapacity:480)
        else {throw AppError.input("Cannot prepare stereo audio.")}
        let result=try AVAudioFile(forWriting:output,settings:bed.fileFormat.settings)
        var gain:Float=1
        var hold=0
        while bed.framePosition<bed.length {
            try Task.checkCancellation()
            try bed.read(into:a)
            b.frameLength=0
            if voice.framePosition<voice.length {try voice.read(into:b)}
            guard a.frameLength>0,let x=a.floatChannelData,let y=b.floatChannelData else {throw AppError.input("Audio decoding stopped early.")}
            // Ten-millisecond blocks and a short hold avoid pumping between syllables.
            if (0..<Int(b.frameLength)).contains(where:{max(abs(y[0][$0]),abs(y[1][$0]))>0.025}) {hold=15}
            let desired:Float=hold>0 ? 0.22:1
            if hold>0 {hold-=1}
            for i in 0..<Int(a.frameLength) {
                gain+=(desired-gain)*(gain>desired ? 0.003:0.00015)
                for ch in 0..<2 {
                    let sample=i<Int(b.frameLength) ? y[ch][i]:0
                    x[ch][i]=max(-1,min(1,gain*x[ch][i]+sample))
                }
            }
            try result.write(from:a)
        }
    }
}
