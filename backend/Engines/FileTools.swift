import AppKit
import CryptoKit
import PDFKit
import AVFoundation
import ImageIO
import UniformTypeIdentifiers

enum FileTools {
    static let direct: [Int:OperationKind] = [704:.convert(.video,"mp3"),113:.convert(.spreadsheet,"pdf"),147:.convert(.slides,"pdf"),607:.context("img_remove_bg"),629:.convert(.audio,"flac"),
        63:.image("webp"),80:.image("webp"),143:.convert(.pdf,"webp"),5:.image("jpeg"),6:.image("png"),8:.compress,12:.resize,13:.rotate,17:.image("png"),35:.image("png"),39:.image("jpeg"),43:.compress,51:.compress,52:.resize,53:.rotate,57:.convert(.image,"ico"),60:.imagePDF,62:.image("png"),72:.pdfImages,79:.image("jpeg"),82:.context("img_remove_exif"),87:.context("img_rounded"),96:.image("png"),99:.image("jpeg"),100:.image("png"),
        109:.context("pdf_compress"),119:.convert(.document,"pdf"),121:.context("pdf_merge"),140:.convert(.pdf,"jpg"),141:.pdfImages,142:.convert(.pdf,"txt"),148:.context("pdf_protect"),151:.context("pdf_strip_meta"),157:.context("pdf_rotate"),159:.pdfSplit,160:.convert(.document,"pdf"),162:.convert(.document,"pdf"),
        171:.context("data_json"),173:.convert(.spreadsheet,"tsv"),184:.context("data_csv"),199:.convert(.spreadsheet,"csv"),226:.context("gen_hash"),381:.context("arc_inspect"),382:.context("gen_rename"),383:.context("decrypt"),385:.context("gen_encrypt"),387:.context("gen_inspect"),391:.context("gen_zip"),392:.context("arc_extract"),511:.context("img_remove_exif"),523:.convert(.audio,"wav"),524:.context("aud_trim"),530:.context("vid_compress"),533:.context("vid_extract_audio"),536:.context("aud_normalize"),538:.context("vid_mute"),544:.context("aud_mono"),545:.context("vid_trim"),549:.context("vid_frames"),550:.context("vid_gif")
    ]
    static let panel = [148:"pdf_protect",382:"gen_rename",383:"decrypt",385:"gen_encrypt",524:"aud_trim",545:"vid_trim"]
    static let choices = [613:["png","tiff","jpg","icns"],9:["png","jpg","tiff","bmp","webp","pdf"],44:["png","jpg","tiff","bmp","webp","pdf"],546:["mp4","mov"]]
    static let options:Set<Int> = Set([701,702,703,530,536,544,549,641,643,637,638,639,602,605,608,610,611,615,616,617,621,623,624,633,635]).union(Set(PhotoLab.notes.keys).union(PaperLab.info.keys).union(AudioLab.notes.keys).union(VideoLab.notes.keys).union([1,2,3,10,14,16,32,40,45,49,59,67,76,77,81,90,102,103,104,105,106,107,110,111,112,114,115,123,130,150,153,154,161,497,498,500,501,505,507,508,509,510]))
    static let grouped = Set([642,604,612,616,624,626,634,24,34,41,93,94,95,108,120,384,386,388,521,535].map { "library_\($0)" })
    static let ids = Set(701...703).union(600...639).union([641,642,643]).union(direct.keys).union(PaperLab.info.keys).union(AudioLab.notes.keys).union(VideoLab.notes.keys).union(PhotoLab.notes.keys).union(choices.keys).union(PictureTools.ids).union(PageTools.ids).union([56,235,384,386,388,389,390,420,520,548])
    static func action(_ tool:ToolEntry,format:String) -> FileOption {
        let n = tool.id
        var kind = direct[n] ?? .context("library_\(n)")
        if choices[n] != nil { kind = format == "pdf" ? .imagePDF : .convert(n == 546 ? .video : .image,format) }
        return FileOption(id:panel[n] ?? "tool.\(n)",title:tool.title,symbol:tool.icon,kind:kind)
    }
    static func hint(_ n:Int) -> String {
        if [113,147,162].contains(n) {return "Install the Office pack in Settings → Compatibility for layout-aware PDF export."}
        if n>=600 {return ToolEntry.all.first{$0.id==n}?.summary ?? ""}
        if n==50 {return "Inspect metadata or create a new PNG without EXIF."}
        if let hint=VideoLab.notes[n] {return hint}
        if let hint=AudioLab.notes[n] {return hint}
        if let hint=PaperLab.info[n] {return hint}
        if let hint=PhotoLab.notes[n] {return hint}
        switch n {
        case 1,103,110:return "Enter the border or inset in pixels or PDF points."
        case 10,45,154,505:return "Width and height, for example 1200 800. Image crops use the center."
        case 2,3,59,67,105,130:return "Enter the text to place on the selected files."
        case 107:return "Enter the existing password, a vertical bar, then the new password."
        case 161:return "Enter the current PDF password."
        case 111,112,115,123,150,153:return "Page sequence, for example 1,3-6,8. Page numbers start at 1."
        case 114:return "Enter odd or even."
        case 14,16,32,40,76,77,81,90:return "Optional numeric strength. Leave empty for the default."
        case 49:return "Enter vertical or horizontal."
        case 102,104,106:return "Optional prefix for the date or page number."
        case 13,53,157:return "Rotate clockwise by 90 degrees."
        case 544:return "Mix to mono, duplicate mono to stereo, swap stereo channels or extract one channel."
        case 536:return "Normalize the highest audio peak to the selected percentage of full scale."
        case 549:return "Create a PNG contact sheet from evenly spaced frames."
        case 546:return "Native MOV or MP4 export, depending on source codec."
        case 119,160:return "Text-first export. Complex formatting and embedded media are omitted."
        case 384,386:return "Select two or more files for a SHA-256 content comparison."
        case 34,535:return "Choose a sequence of still images for a looping GIF."
        case 497,498,500,501,507,508,509,510:return "Choose an image to crop to the platform dimensions. Optional caption."
        case 44,9:return "Choose images and a destination format. PDF combines the selection."
        default:return "Choose the source files. Processing stays on this Mac."
        }
    }
    static func run(_ n:Int,_ file:URL,_ files:[URL],_ p:JobParameters,_ root:URL) async throws -> URL {
        let target = root.appendingPathComponent(UUID().uuidString)
        if (636...639).contains(n) {
            guard #available(macOS 26,*) else {throw AppError.unsupported("Requires macOS 26.")}
            return try await OnDevice.run(n,file,p.toolValue,target)
        }
        if (701...703).contains(n) {return try await MediaEngine.edit(n,input:file,value:p.toolValue,target:target)}
        if n>=600 {return try await LocalLab.run(n,file,files,p.toolValue,target)}
        if VideoLab.notes[n] != nil {return try await VideoLab.run(n,file,p.toolValue,target)}
        if AudioLab.notes[n] != nil {return try AudioLab.run(n,file,files,p.toolValue,target)}
        if PaperLab.info[n] != nil {return try PaperLab.run(n,file,p.toolValue,target)}
        if PhotoLab.notes[n] != nil {return try PhotoLab.run(n,file,p.toolValue,target)}
        if PictureTools.ids.contains(n) { return try PictureTools.run(n,file,files,p.toolValue,target) }
        if PageTools.ids.contains(n) { return try PageTools.run(n,file,files,p.toolValue,target) }
        var report = ""
        switch n {
        case 56: report = try NativeTools.bounded(file).base64EncodedString()
        case 235:
            let handle = try FileHandle(forReadingFrom:file); defer {try? handle.close()}
            let data = try handle.read(upToCount:1<<20) ?? Data()
            report = stride(from:0,to:data.count,by:16).map { i in String(format:"%08x  ",i)+data[i..<min(i+16,data.count)].map {String(format:"%02x",$0)}.joined(separator:" ") }.joined(separator:"\n")
        case 384,386:
            guard files.count > 1 else {throw AppError.input("Choose at least two files.")}
            var groups = [String:[String]]()
            for url in files {
                let h = try FileHandle(forReadingFrom:url); defer {try? h.close()}
                var digest = SHA256()
                while let chunk = try h.read(upToCount:1048576),!chunk.isEmpty {try Task.checkCancellation();digest.update(data:chunk)}
                groups[digest.finalize().map {String(format:"%02x",$0)}.joined(),default:[]].append(url.path)
            }
            report = groups.filter { n == 386 || $0.value.count > 1 }.map { $0.key+"\n"+$0.value.joined(separator:"\n") }.joined(separator:"\n\n")
            if report.isEmpty {report = "No duplicate files."}
        case 388,390:
            let entries: [URL]
            if n == 390 { entries = try FileManager.default.contentsOfDirectory(at:file,includingPropertiesForKeys:[.fileSizeKey]) } else {entries = files}
            let rows = try entries.map { ($0.lastPathComponent,try $0.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? 0) }.sorted {$0.1 > $1.1}
            report = "Total bytes: \(rows.reduce(0){$0+$1.1})\n"+rows.map {"\($0.1)\t\($0.0)"}.joined(separator:"\n")
        case 389:report = TypeResolver.type(for:file).identifier
        case 420:
            let ci = CIImage(cgImage:try ImageEngine.load(file))
            report = CIDetector(ofType:CIDetectorTypeQRCode,context:nil)?.features(in:ci).compactMap { ($0 as? CIQRCodeFeature)?.messageString }.joined(separator:"\n") ?? ""
            if report.isEmpty {throw AppError.input("No QR code found.")}
        case 520,548:
            let asset = AVURLAsset(url:file)
            let duration = try await asset.load(.duration)
            let tracks = try await asset.load(.tracks)
            if n==520,let audio=try? AVAudioFile(forReading:file) {
                report="Format: "+file.pathExtension.uppercased()+"\nSample rate: "+String(audio.processingFormat.sampleRate)+" Hz\nChannels: "+String(audio.processingFormat.channelCount)+"\n"
            } else {report="Format: "+file.pathExtension.uppercased()+"\n"}
            report += "Seconds: \(duration.seconds)\n"
            if let metadata=try? await asset.load(.commonMetadata) {
                for item in metadata {
                    if let key=item.commonKey?.rawValue,let text=try? await item.load(.stringValue) {report+=key+"  "+text+"\n"}
                }
            }
            for track in tracks {
                let (size,rate,fps) = try await track.load(.naturalSize,.estimatedDataRate,.nominalFrameRate)
                report += "\(track.mediaType.rawValue) · \(size) · \(rate) bps · \(fps) fps\n"
            }
        default: throw AppError.unsupported("Tool unavailable.")
        }
        let out = target.appendingPathExtension("txt")
        try report.write(to:out,atomically:true,encoding:.utf8)
        return out
    }
}
