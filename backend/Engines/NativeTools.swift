import AppKit
import PDFKit
import Vision
import CryptoKit
import CommonCrypto

enum NativeTools {
    static func run(_ id: String,input: URL,all: [URL],parameters p: JobParameters,root: URL) async throws -> URL {
        // AVFoundation cannot open every format accepted by the wheel.
        // Stage only native editing operations, leaving metadata inspection on the source.
        let ext=input.pathExtension.lowercased()
        let audioEdit=["aud_mono","aud_trim","aud_normalize","library_552"].contains(id)
        let videoEdit=["vid_compress","vid_mute","vid_trim","library_529","library_531","library_547"].contains(id)
        if (audioEdit && ["ogg","opus","wma"].contains(ext)) || (videoEdit && ["mkv","webm","avi","wmv","gif"].contains(ext)) {
            let format=audioEdit ? "wav":"mp4"
            let copy=root.appendingPathComponent(UUID().uuidString).appendingPathExtension(format)
            defer {try? FileManager.default.removeItem(at:copy)}
            try await MediaEngine.convert(input,to:copy,format:format,category:audioEdit ? .audio:.video,directory:root)
            return try await run(id,input:copy,all:[copy],parameters:p,root:root)
        }
        if id.hasPrefix("library_"), let number = Int(id.dropFirst(8)) { return try await FileTools.run(number,input,all,p,root) }
        let fm = FileManager.default
        let target = root.appendingPathComponent(UUID().uuidString)
        func out(_ ext: String) -> URL { ext.isEmpty ? target : target.appendingPathExtension(ext) }
        func report(_ value: String) throws -> URL {
            try value.write(to:out("txt"),atomically:true,encoding:.utf8)
            return out("txt")
        }
        switch id {
        case "gen_hash","arc_hash","data_hash":
            let handle = try FileHandle(forReadingFrom:input)
            defer { try? handle.close() }
            var hash = SHA256()
            while let bytes = try handle.read(upToCount: 1024*1024), !bytes.isEmpty {
                try Task.checkCancellation()
                hash.update(data:bytes)
            }
            return try report(hash.finalize().map { String(format:"%02x",$0) }.joined()+"  "+input.lastPathComponent+"\n")
        case "gen_inspect":
            let info = try input.resourceValues(forKeys:[.fileSizeKey,.contentModificationDateKey])
            return try report([input.lastPathComponent,TypeResolver.type(for:input).identifier,"\(info.fileSize ?? 0) bytes",info.contentModificationDate?.formatted() ?? ""].joined(separator:"\n"))
        case "gen_rename":
            guard !p.prefix.isEmpty,p.prefix.count <= 80,!p.prefix.contains("/"),!p.prefix.contains(":") else { throw AppError.input("Choose a simple file prefix.") }
            try fm.copyItem(at:input,to:out(input.pathExtension))
            return out(input.pathExtension)
        case "gen_zip":
            let collection = root.appendingPathComponent("collection")
            try fm.createDirectory(at:collection,withIntermediateDirectories:false)
            for (i,url) in all.enumerated() {
                try Task.checkCancellation()
                guard !collection.path.hasPrefix(url.standardizedFileURL.path+"/") else { throw AppError.input("Cannot archive a parent of the workspace.") }
                try fm.copyItem(at:url,to:collection.appendingPathComponent("\(i+1)-"+url.lastPathComponent))
            }
            try ArchiveEngine.zipDirectory(collection,to:out("zip"))
            return out("zip")
        case "arc_inspect","arc_extract":
            let zip = out("zip")
            try ArchiveEngine.repack(input,to:zip,format:"zip")
            defer { try? fm.removeItem(at:zip) }
            let entries = try ArchiveEngine.readEntries(zip)
            if id == "arc_inspect" { return try report(entries.keys.sorted().joined(separator:"\n")) }
            try fm.createDirectory(at:target,withIntermediateDirectories:false)
            for (name,bytes) in entries {
                try Task.checkCancellation()
                let file = target.appendingPathComponent(name).standardizedFileURL
                guard file.path.hasPrefix(target.standardizedFileURL.path+"/") else { throw AppError.input("Unsafe archive path.") }
                try fm.createDirectory(at:file.deletingLastPathComponent(),withIntermediateDirectories:true)
                try bytes.write(to:file,options:.withoutOverwriting)
            }
            return target
        case "gen_encrypt","data_encrypt","decrypt":
            return try crypt(input,password:p.secret,decrypt:id == "decrypt",target:target)
        case "img_remove_bg","img_rounded","img_remove_exif":
            let image = try ImageEngine.load(input)
            let result: CGImage
            if id == "img_remove_bg" {
                guard #available(macOS 14,*) else { throw AppError.unsupported("Requires macOS 14.") }
                let handler = VNImageRequestHandler(cgImage:image)
                let request = VNGenerateForegroundInstanceMaskRequest()
                try handler.perform([request])
                guard let observation = request.results?.first else { throw AppError.input("No foreground was found.") }
                let buffer = try observation.generateMaskedImage(ofInstances: observation.allInstances,from:handler,croppedToInstancesExtent:false)
                let ci = CIImage(cvPixelBuffer:buffer)
                guard let mask = CIContext().createCGImage(ci,from:ci.extent) else { throw AppError.engine("Cannot render foreground.") }
                result = mask
            } else if id == "img_rounded" {
                let w = image.width, h = image.height
                guard let canvas = CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:0,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else { throw AppError.engine("Cannot allocate image.") }
                let rect = CGRect(x:0,y:0,width:w,height:h), r = CGFloat(min(w,h))*0.12
                canvas.addPath(CGPath(roundedRect:rect,cornerWidth:r,cornerHeight:r,transform:nil))
                canvas.clip(); canvas.draw(image,in:rect)
                guard let rounded = canvas.makeImage() else { throw AppError.engine("Cannot render corners.") }
                result = rounded
            } else { result = image }
            try ImageEngine.write(result,to:out("png"),format:"png",quality:1)
            return out("png")
        case "pdf_merge","pdf_rotate","pdf_protect","pdf_strip_meta","pdf_compress":
            let pdf = try PDFEngine.open(input)
            var options: [PDFDocumentWriteOption:Any] = [:]
            if id == "pdf_merge" {
                for url in all.dropFirst() {
                    let other = try PDFEngine.open(url)
                    for i in 0..<other.pageCount {
                        try Task.checkCancellation()
                        guard let page = other.page(at:i)?.copy() as? PDFPage else { throw AppError.input("Unreadable PDF page.") }
                        pdf.insert(page,at:pdf.pageCount)
                    }
                }
            } else if id == "pdf_rotate" {
                for i in 0..<pdf.pageCount { pdf.page(at:i)?.rotation += 90 }
            } else if id == "pdf_strip_meta" { pdf.documentAttributes = [:] }
            else if id == "pdf_compress" { guard #available(macOS 13.4,*) else { throw AppError.unsupported("PDF compression requires macOS 13.4.") }; options[.saveImagesAsJPEGOption] = true; options[.optimizeImagesForScreenOption] = true }
            else {
                guard p.secret.count >= 12 else { throw AppError.input("Use at least 12 characters.") }
                options[.userPasswordOption] = p.secret
                options[.ownerPasswordOption] = UUID().uuidString
            }
            guard pdf.write(to:out("pdf"),withOptions:options) else { throw AppError.engine("PDF export failed.") }
            if id == "pdf_protect", PDFDocument(url:out("pdf"))?.isLocked != true { throw AppError.engine("PDF protection failed.") }
            return out("pdf")
        default:
            if id.hasPrefix("data_") { return try DataTools.run(id,input:input,target:target) }
            return try await MediaTools.run(id,input:input,target:target,params:p)
        }
    }

    static func bounded(_ input: URL) throws -> Data {
        guard let size = try input.resourceValues(forKeys:[.fileSizeKey]).fileSize,size <= 64*1024*1024 else { throw AppError.input("Choose a file up to 64 MiB for this tool.") }
        return try Data(contentsOf:input)
    }
    private static func crypt(_ input: URL,password: String,decrypt: Bool,target: URL) throws -> URL {
        guard password.count >= 12 else { throw AppError.input("Use at least 12 characters.") }
        let bytes = try bounded(input)
        var salt = (0..<16).map { _ in UInt8.random(in:0...255) }
        if decrypt {
            guard bytes.count >= 44 else { throw AppError.input("Invalid encrypted file.") }
            salt = Array(bytes.prefix(16))
        }
        var derived = [UInt8](repeating:0,count:32)
        let code = password.withCString { CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2),$0,password.utf8.count,salt,16,CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),600000,&derived,32) }
        guard code == kCCSuccess else { throw AppError.engine("Unable to derive key.") }
        let key = SymmetricKey(data:Data(derived))
        if decrypt {
            let raw = try AES.GCM.open(AES.GCM.SealedBox(combined:bytes.dropFirst(16)),using:key)
            guard let end = raw.firstIndex(of:0), let ext = String(data:raw[..<end],encoding:.utf8),ext.allSatisfy({ $0.isLetter || $0.isNumber }) else { throw AppError.input("Invalid file extension.") }
            let file = ext.isEmpty ? target : target.appendingPathExtension(ext)
            try raw.dropFirst(end+1).write(to:file)
            return file
        }
        let payload = Data(input.pathExtension.filter { $0.isLetter || $0.isNumber }.utf8)+Data([0])+bytes
        guard let sealed = try AES.GCM.seal(payload,using:key).combined else { throw AppError.engine("Encryption failed.") }
        let file = target.appendingPathExtension("miracle")
        try (Data(salt)+sealed).write(to:file)
        return file
    }
}
