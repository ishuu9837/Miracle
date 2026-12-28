import AVFoundation
import XCTest
import ImageIO
import CoreGraphics
@testable import Miracle

final class EngineIntegrationTests: XCTestCase {
    var folder: URL!
    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("miracle-engine-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }
    override func tearDownWithError() throws { try FileManager.default.removeItem(at: folder) }
    func file(_ name: String, _ text: String) throws -> URL {
        let url = folder.appendingPathComponent(name)
        try text.write(to: url, atomically: true, encoding: .utf8)
        return url
    }
    func testSubtitleRoundTripAndInvalidTimestamps() throws {
        let srt = try file("captions.srt", "1\n00:00:01,000 --> 00:00:03,500\nHello, world.\n\n2\n00:00:04,000 --> 00:00:05,000\nSecond cue.\n")
        let vtt = folder.appendingPathComponent("captions.vtt"), roundtrip = folder.appendingPathComponent("roundtrip.srt")
        try SubtitleEngine.convert(srt, to: vtt, format: "vtt")
        try SubtitleEngine.convert(vtt, to: roundtrip, format: "srt")
        XCTAssertEqual(try SubtitleEngine.parse(String(contentsOf: srt, encoding: .utf8)), try SubtitleEngine.parse(String(contentsOf: roundtrip, encoding: .utf8)))
        let txt = folder.appendingPathComponent("captions.txt")
        try SubtitleEngine.convert(srt, to: txt, format: "txt")
        XCTAssertTrue(try String(contentsOf: txt, encoding: .utf8).contains("Second cue."))
        XCTAssertThrowsError(try SubtitleEngine.parse("1\n00:00:05,000 --> 00:00:01,000\nInvalid"))
    }
    func testArchiveRepackingAndUnsafePaths() throws {
        let directory = folder.appendingPathComponent("files")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try "Archive fixture".write(to: directory.appendingPathComponent("note.txt"), atomically: true, encoding: .utf8)
        var previous = folder.appendingPathComponent("fixture.zip")
        try ArchiveEngine.zipDirectory(directory, to: previous)
        for ext in ["tar", "gz", "zip"] {
            let result = folder.appendingPathComponent("converted.\(ext)")
            try ArchiveEngine.repack(previous, to: result, format: ext)
            previous = result
        }
        let entries = try ArchiveEngine.readEntries(previous)
        XCTAssertEqual(entries["note.txt"], Data("Archive fixture".utf8))
        for path in ["../escape", "/tmp/escape", "dir/../../escape", "C:\\escape"] { XCTAssertFalse(ArchiveEngine.safePath(path)) }
        let invalid = try file("invalid.rar", "not an archive")
        XCTAssertThrowsError(try ArchiveEngine.repack(invalid, to: folder.appendingPathComponent("invalid.zip"), format: "zip"))
        try FileManager.default.createSymbolicLink(at: directory.appendingPathComponent("link"), withDestinationURL: try file("sentinel", "fixture"))
        XCTAssertThrowsError(try ArchiveEngine.zipDirectory(directory, to: folder.appendingPathComponent("unsafe.zip")))
    }
    func testRARDecode() throws {
        let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Fixtures/regular-files.rar")
        let output = folder.appendingPathComponent("rar-export.zip")
        try ArchiveEngine.repack(fixture, to: output, format: "zip")
        XCTAssertNotNil(try ArchiveEngine.readEntries(output)["test.txt"])
    }
    func testEPUBSpineOrderAndTextRoundTrip() async throws {
        let output = folder.appendingPathComponent("fixture.epub")
        try EPUBEngine.write(text: "First line\nSecond line", title: "Test & title", output: output, directory: folder)
        let entries = try ArchiveEngine.readEntries(output)
        XCTAssertEqual(String(data: try XCTUnwrap(entries["mimetype"]), encoding: .utf8), "application/epub+zip")
        XCTAssertEqual(EPUBEngine.readingOrder(entries), ["OEBPS/chapter.xhtml"])
        let text = try await DocumentEngine.text(output, directory: folder)
        XCTAssertTrue(text.contains("First line")); XCTAssertTrue(text.contains("Second line"))
    }
    func testRTFAndTextClippingInput() throws {
        let rtf = try file("rich.rtf", "{\\rtf1\\ansi Miracle rich text fixture.}")
        XCTAssertTrue(try RichTextReader.read(rtf).contains("Miracle rich text fixture."))
        let clipping = folder.appendingPathComponent("text.textClipping")
        let data = try PropertyListSerialization.data(fromPropertyList: ["UTI-Data": ["public.utf8-plain-text": Data("Clipped text".utf8)]], format: .binary, options: 0)
        try data.write(to: clipping)
        XCTAssertEqual(try RichTextReader.read(clipping), "Clipped text")
    }
}

extension EngineIntegrationTests {
    func testNativeDocuments() async throws {
        let value = "Miracle & <sample>\nSecond paragraph"
        let input = try file("sample.txt", value)
        let docs = try await ConversionEngine.run(input: input, category: .document, format: "docx", directory: folder)
        let doc = try XCTUnwrap(docs.first)
        let xml = try ArchiveEngine.readEntries(doc)
        XCTAssertNotNil(xml["_rels/.rels"])
        XCTAssertNotNil(xml["[Content_Types].xml"])
        let roundtrip = try await DocumentEngine.text(doc, directory: folder)
        XCTAssertEqual(roundtrip, value)
        let pdfs = try await ConversionEngine.run(input: doc, category: .document, format: "pdf", directory: folder)
        let pdf = try PDFEngine.open(XCTUnwrap(pdfs.first))
        XCTAssertTrue(pdf.string?.contains("Second paragraph") == true)
        let back = try await ConversionEngine.run(input: XCTUnwrap(pdfs.first), category: .pdf, format: "docx", directory: folder)
        let result = try await DocumentEngine.text(XCTUnwrap(back.first), directory: folder)
        XCTAssertTrue(result.contains("Miracle"))
    }

    func testTableEscaping() async throws {
        let input = try file("input.csv", "a,\"b,c\",\"d\"\"e\"\r\n1,2,3")
        let files = try await ConversionEngine.run(input: input, category: .spreadsheet, format: "tsv", directory: folder)
        XCTAssertEqual(try String(contentsOf: XCTUnwrap(files.first), encoding: .utf8), "a\tb,c\t\"d\"\"e\"\r\n1\t2\t3")
    }

    func testNativeCatalog() throws {
        for ext in ["pages","pptx","xls","wma","wmv","webm"] {
            XCTAssertFalse(CapabilityRegistry.options(for: [folder.appendingPathComponent("file." + ext)], mode: .convert).isEmpty)
        }
        for ext in ["txt","docx","pdf","mp4","png","mp3","zip","srt","csv"] {
            let options = CapabilityRegistry.options(for: [folder.appendingPathComponent("file." + ext)], mode: .convert)
            XCTAssertFalse(options.isEmpty)
            XCTAssertEqual(Set(options.map(\.title)).count, options.count)
        }
    }
}

extension EngineIntegrationTests {
    func testNativePCM() async throws {
        let input = folder.appendingPathComponent("tone.wav")
        let fmt = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1))
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: 1024))
        buffer.frameLength = 1024
        for i in 0..<1024 { buffer.floatChannelData?[0][i] = sin(Float(i) * 0.08) }
        try autoreleasepool {
            let writer = try AVAudioFile(forWriting: input, settings: fmt.settings)
            try writer.write(from: buffer)
        }
        XCTAssertEqual(try AVAudioFile(forReading: input).length, 1024)
        let cut=try await MediaTools.run("aud_trim",input:input,target:folder.appendingPathComponent("trim"),params:JobParameters(start:0.002,duration:0.01,toolValue:"wav"))
        XCTAssertEqual(try AVAudioFile(forReading:cut).length,441)
        let stereo=try await MediaTools.run("aud_mono",input:input,target:folder.appendingPathComponent("stereo"),params:JobParameters(toolValue:"Stereo"))
        XCTAssertEqual(try AVAudioFile(forReading:stereo).processingFormat.channelCount,2)
        let left=try await MediaTools.run("aud_mono",input:stereo,target:folder.appendingPathComponent("left"),params:JobParameters(toolValue:"Left"))
        XCTAssertEqual(try AVAudioFile(forReading:left).processingFormat.channelCount,1)
        let files = try await ConversionEngine.run(input: input, category: .audio, format: "aiff", directory: folder)
        XCTAssertEqual(try AVAudioFile(forReading: XCTUnwrap(files.first)).length, 1024)
    }
}

extension EngineIntegrationTests {
    func testConversionMatrix16() async throws {
        guard let path = ProcessInfo.processInfo.environment["MIRACLE_MATRIX"] else {
            throw XCTSkip("Run zsh Scripts/test-formats.sh to generate fixtures.")
        }
        let root = URL(fileURLWithPath:path)
        func sample(_ ext:String)->URL { root.appendingPathComponent("sample."+ext) }
        try PropertyListSerialization.data(fromPropertyList:["public.utf8-plain-text":"Miracle sample"],format:.binary,options:0).write(to:sample("textclipping"))
        try EPUBEngine.write(text:"Miracle sample",title:"Test",output:sample("epub"),directory:folder)
        if !FileManager.default.fileExists(atPath:sample("pages").path) {
            let fixture = URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Fixtures/legacy.pages")
            try FileManager.default.copyItem(at:fixture,to:sample("pages"))
        }
        for ext in ["png","jpg","heic","tiff","bmp","webp","avif"] {
            let files = try await ConversionEngine.run(input:sample("svg"),category:.image,format:ext,directory:folder)
            try? FileManager.default.removeItem(at:sample(ext))
            try FileManager.default.copyItem(at:files[0],to:sample(ext))
        }
        let sources = ProcessInfo.processInfo.environment["MIRACLE_SOURCES"] ?? "svg png jpg heic tiff bmp webp avif mp3 m4a wav flac ogg opus aiff wma mp4 mov mkv webm avi wmv gif pdf docx pages md txt epub rtf rtfd textclipping ppt pptx xlsx ods csv tsv xls srt vtt zip tar gz rar"
        for source in sources.split(separator:" ").map(String.init) {
            let input = sample(source)
            let category = FileCategory.resolve(input)
            let options = CapabilityRegistry.shiftWheel([input])
            XCTAssertFalse(options.isEmpty)
            for option in options {
                let format: String
                switch option.kind {
                case .convert(_,let ext): format = ext
                case .imagePDF: format = "pdf"
                default: XCTFail(); continue
                }
                if let target = ProcessInfo.processInfo.environment["MIRACLE_TARGET"], target != format { continue }
                let pair = source+","+format
                if let reason = option.unavailableReason {
                    print("CHECK16,"+pair+",blocked "+reason)
                    continue
                }
                do {
                    let urls = try await ConversionEngine.run(input:input,category:category,format:format,directory:folder)
                    XCTAssertFalse(urls.isEmpty)
                    for url in urls {
                        switch format {
                        case "pdf","pdfa":
                            _ = try PDFEngine.open(url)
                            if format == "pdfa" {
                                let raw = try Data(contentsOf:url)
                                XCTAssertNotNil(raw.range(of:Data("pdfaid:part".utf8)))
                            }
                        case "svg":
                            let svg = try String(contentsOf:url,encoding:.utf8)
                            XCTAssertTrue(svg.contains("<text") || svg.contains("<path"))
                            XCTAssertFalse(svg.contains("data:image/png;base64"))
                        case "png","jpg","webp","avif","heic","tiff","bmp": _ = try ImageEngine.load(url)
                        case "pages":
                            XCTAssertTrue(PagesService.isModern(url))
                            let reopened = try await ConversionEngine.run(input:url,category:.document,format:"pdf",directory:folder)
                            let pdf = try XCTUnwrap(reopened.first)
                            let native = try PDFEngine.open(pdf)
                            XCTAssertTrue(native.string?.contains("Miracle") == true,pair+" "+String((native.string ?? "").prefix(50)))
                        case "docx","epub":
                            let text = try await DocumentEngine.text(url,directory:folder)
                            XCTAssertTrue(text.contains("Miracle"),pair)
                        case "xlsx","ods","pptx":
                            let entries = try ArchiveEngine.readEntries(url)
                            XCTAssertNotNil(entries[["xlsx":"xl/workbook.xml","ods":"content.xml","pptx":"ppt/slides/slide1.xml"][format]!])
                        case "txt","md","html","csv","tsv","srt","vtt":
                            XCTAssertTrue(try String(contentsOf:url,encoding:.utf8).contains("Miracle"),pair)
                        case "tar","gz","zip":
                            let copy = folder.appendingPathComponent(UUID().uuidString+".zip")
                            try ArchiveEngine.repack(url,to:copy,format:"zip")
                            XCTAssertFalse(try ArchiveEngine.readEntries(copy).isEmpty)
                        default:
                            try await ProcessRunner.run(EngineLocator.ffmpeg,arguments:["-v","error","-xerror","-i",url.path,"-f","null","-"],directory:folder)
                        }
                    }
                    print("CHECK16,"+pair+",decoded")
                } catch {
                    if format == "pages", !(await PagesService.available), error.localizedDescription.contains("Install Apple Pages") {
                        print("CHECK16,"+pair+",requires Apple Pages")
                        continue
                    }
                    XCTFail(pair+" "+error.localizedDescription)
                    print("CHECK16,"+pair+",failed")
                }
            }
        }
    }
}

extension EngineIntegrationTests {
    func testMultipagePDFExports() async throws {
        let input:URL
        if let path = ProcessInfo.processInfo.environment["MIRACLE_PDF_FIXTURE"] {
            input = URL(fileURLWithPath:path)
        } else {
            input = folder.appendingPathComponent("multipage.pdf")
            try DocumentEngine.render(String(repeating:"Miracle sample\n",count:65),to:input)
        }
        let count = try PDFEngine.open(input).pageCount
        XCTAssertGreaterThan(count,1)
        for format in ["jpg","png","svg","pptx","pdfa"] {
            let results = try await ConversionEngine.run(input:input,category:.pdf,format:format,directory:folder)
            if format == "pptx" {
                let slides = try ArchiveEngine.readEntries(results[0]).keys.filter {
                    $0.hasPrefix("ppt/slides/slide") && $0.hasSuffix(".xml")
                }
                XCTAssertEqual(slides.count,count)
            } else if format == "pdfa" {
                XCTAssertEqual(try PDFEngine.open(results[0]).pageCount,count)
            } else {
                XCTAssertEqual(results.count,count)
                for url in results {
                    if format == "svg" {
                        let xml = try String(contentsOf:url,encoding:.utf8)
                        let document = try XMLDocument(xmlString:xml,options:[.nodeLoadExternalEntitiesNever])
                        XCTAssertEqual(document.rootElement()?.localName,"svg")
                        XCTAssertTrue(xml.contains("<text") || xml.contains("<path") || xml.contains("<image"))
                    } else {
                        _ = try ImageEngine.load(url)
                    }
                }
            }
            print("Pages checked",format,count)
        }
    }
}

extension EngineIntegrationTests {
    func testRichDocumentLayout() async throws {
        let html = try file("layout.html","""
        <!doctype html><html><body><h1>Miracle heading</h1>
        <table border="1"><tr><td>Alpha</td><td>Beta</td></tr></table>
        <p style="page-break-before:always">Second page</p></body></html>
        """)
        let doc = try await DocumentEngine.office(html,format:"docx",directory:folder)
        let outputs = try await ConversionEngine.run(input:doc,category:.document,format:"html",directory:folder)
        let rich = try String(contentsOf:outputs[0],encoding:.utf8)
        XCTAssertTrue(rich.contains("<table"))
        XCTAssertTrue(rich.contains("Alpha") && rich.contains("Beta"))
        let pdfs = try await ConversionEngine.run(input:doc,category:.document,format:"pdf",directory:folder)
        let pdf = try PDFEngine.open(pdfs[0])
        XCTAssertEqual(pdf.pageCount,2)
        XCTAssertTrue(pdf.page(at:1)?.string?.contains("Second page") == true)
        let images = try await ConversionEngine.run(input:doc,category:.document,format:"png",directory:folder)
        XCTAssertEqual(images.count,2)
    }
}

extension EngineIntegrationTests {
    func testCommandEditors175() throws {
        let expected=["png":"Compress Metadata Edit Annotate Add_BG Crop Resize Redact",
                      "pdf":"Compress Metadata Edit Split Organize PDF/A-2b",
                      "mov":"Compress Metadata Mute Trim Crop Speed Snapshot Split Redact",
                      "mp3":"Compress Metadata Normalize Visualize Trim Channels Bleep","zip":"Extract"]
        for (ext,list) in expected {
            let items=ContextActionEngine.options([folder.appendingPathComponent("source."+ext)],mode:.tools)
            XCTAssertEqual(items.map{$0.title.replacingOccurrences(of:" ",with:"_")}.joined(separator:" "),list)
            for id in items.compactMap(\.editorID) {
                XCTAssertTrue(ToolEntry.available.contains{$0.id==id},"Missing editor \(id)")
            }
        }
        var recipe=ImageRecipe(id:74)
        for (crop,w,h) in [("1:1",900,900),("16:9",1600,900),("9:16",506,900),("4:3",1200,900),("3:4",675,900)] {
            recipe.crop=crop
            let result=try recipe.dimensions(1600,900)
            XCTAssertEqual(result.0,w);XCTAssertEqual(result.1,h)
        }
        recipe.crop="Free";recipe.cropWidth=50;recipe.cropHeight=25
        XCTAssertEqual(try recipe.dimensions(1600,900).0,800)
        XCTAssertEqual(try recipe.dimensions(1600,900).1,225)
    }

    func testMediaEdits175() async throws {
        guard FileManager.default.isExecutableFile(atPath:EngineLocator.ffmpeg.path) else { throw XCTSkip("Requires bundled FFmpeg") }
        let movie=folder.appendingPathComponent("source.mp4")
        try await ProcessRunner.run(EngineLocator.ffmpeg,arguments:["-v","error","-f","lavfi","-i","color=white:size=160x120:rate=12","-f","lavfi","-i","sine=frequency=440","-t","2","-c:v","libx264","-c:a","aac",movie.path],directory:folder)
        for (id,value) in [(701,"1"),(702,"10 10 60 40"),(703,"0.3 0.7")] {
            let out=try await NativeTools.run("library_\(id)",input:movie,all:[movie],parameters:JobParameters(toolValue:value),root:folder)
            if id==701 { XCTAssertEqual(try ArchiveEngine.readEntries(out).count,2) }
            else {
                try await ProcessRunner.run(EngineLocator.ffmpeg,arguments:["-v","error","-xerror","-i",out.path,"-f","null","-"],directory:folder)
            }
        }
    }
}

extension EngineIntegrationTests {
    func testRejectsDamagedOfficeArchive() async throws {
        let archive = try file("bad.zip","bad")
        let pack = OfficePack(version:"test",sha256:String(repeating:"0",count:64),bytes:3,installedKB:10)
        let root = folder.appendingPathComponent("Packs")
        do {
            try await pack.install(archive,at:root.appendingPathComponent("Office"))
            XCTFail("Installed incorrect data")
        } catch { XCTAssertTrue(error.localizedDescription.contains("checksum mismatch"),error.localizedDescription) }
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath:root.path),[])
    }

    #if DEBUG
    func testInstallBuiltOfficePack() async throws {
        guard let path = ProcessInfo.processInfo.environment["MIRACLE_PACK_TEST"] else {
            throw XCTSkip("Set MIRACLE_PACK_TEST to the staged app resource directory")
        }
        let manifest = URL(fileURLWithPath:path).appendingPathComponent("Office.json")
        let pack = try JSONDecoder().decode(OfficePack.self,from:Data(contentsOf:manifest))
        let archive = URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("output/Miracle-Office-26.2.7-222-arm64.zip")
        let target = folder.appendingPathComponent("Office")
        try await pack.install(archive,at:target)
        let source = try file("sample.txt","Miracle office pack")
        let work = folder.appendingPathComponent("conversion")
        try FileManager.default.createDirectory(at:work,withIntermediateDirectories:true)
        let binary = target.appendingPathComponent(OfficePack.binary)
        let output = try await EngineLocator.$testOffice.withValue(binary) {
            try await DocumentEngine.office(source,format:"pdf",directory:work)
        }
        let result = try PDFEngine.open(output)
        XCTAssertTrue(result.string?.contains("Miracle office pack")==true)
        if let samples=ProcessInfo.processInfo.environment["MIRACLE_MATRIX"] {
            for (id,ext) in [(162,"docx"),(147,"pptx"),(113,"xlsx")] {
                let item=try XCTUnwrap(ToolEntry.available.first{$0.id==id})
                let input=URL(fileURLWithPath:samples).appendingPathComponent("sample."+ext)
                XCTAssertTrue(item.matchesDrop([input,input]))
                guard case let .convert(category,format)=FileTools.action(item,format:"pdf").kind else {return XCTFail(item.title)}
                XCTAssertEqual(format,"pdf")
                let dest=folder.appendingPathComponent(ext)
                try FileManager.default.createDirectory(at:dest,withIntermediateDirectories:true)
                let result=try await EngineLocator.$testOffice.withValue(binary) {
                    try await ConversionEngine.run(input:input,category:category,format:format,directory:dest)
                }
                XCTAssertGreaterThan(try PDFEngine.open(XCTUnwrap(result.first)).pageCount,0)
            }
        }
        try FileManager.default.removeItem(at:target)
        XCTAssertFalse(FileManager.default.fileExists(atPath:binary.path))
    }
    #endif
}

private final class RangeFixture: URLProtocol, @unchecked Sendable {
    override class func canInit(with request:URLRequest)->Bool { true }
    override class func canonicalRequest(for request:URLRequest)->URLRequest { request }
    override func startLoading() {
        guard let url=request.url, url.scheme=="https", request.value(forHTTPHeaderField:"Range")=="bytes=3-5",
              let response=HTTPURLResponse(url:url,statusCode:206,httpVersion:nil,headerFields:["Content-Range":"bytes 3-5/6"]) else {
            client?.urlProtocol(self,didFailWithError:URLError(.badServerResponse)); return
        }
        client?.urlProtocol(self,didReceive:response,cacheStoragePolicy:.notAllowed)
        client?.urlProtocol(self,didLoad:Data("def".utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
extension EngineIntegrationTests {
    func testPackResumesAtSavedOffset() async throws {
        let sessionConfig=URLSessionConfiguration.ephemeral
        sessionConfig.protocolClasses=[RangeFixture.self]
        let session=URLSession(configuration:sessionConfig)
        defer { session.invalidateAndCancel() }
        let pack=OfficePack(version:"test",sha256:"",bytes:6,installedKB:1)
        let partial=try file("test.part","abc")
        try await pack.fetch(to:partial,session:session){_ in}
        XCTAssertEqual(try Data(contentsOf:partial),Data("abcdef".utf8))
    }
}

#if DEBUG
extension EngineIntegrationTests {
    func testVideoEncoderFallback() async throws {
        guard let path=ProcessInfo.processInfo.environment["MIRACLE_MATRIX"] else {throw XCTSkip("Requires the video fixture")}
        let input=URL(fileURLWithPath:path).appendingPathComponent("sample.mov")
        let output=folder.appendingPathComponent("fallback.mp4")
        try await MediaEngine.$hardwareEncoder.withValue("unavailable_test_encoder") {
            try await MediaEngine.convert(input,to:output,format:"mp4",category:.video,directory:folder)
        }
        try await ProcessRunner.run(EngineLocator.ffmpeg,arguments:["-v","error","-xerror","-i",output.path,"-f","null","-"],directory:folder,timeout:30)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath:folder.path),["fallback.mp4"])
    }
}
#endif

extension EngineIntegrationTests {
    @MainActor func testMixedBatchRetryAndNaming() async throws {
        let defaults=try XCTUnwrap(UserDefaults(suiteName:UUID().uuidString))
        let model=AppModel(historyLocation:folder.appendingPathComponent("history"),settings:SettingsStore(defaults:defaults))
        let input=folder.appendingPathComponent("in")
        try FileManager.default.createDirectory(at:input,withIntermediateDirectories:true)
        let srt=try file("in/one.srt","1\n00:00:01,000 --> 00:00:02,000\nHello\n")
        let image=try file("in/two.jpg","invalid")
        let existing=try file("one-vtt-001.vtt","Keep")
        model.settings.outputFolder=folder
        let session=BatchSession()
        session.add([input,srt])
        await session.task?.value
        XCTAssertEqual(session.rows.count,2)
        session.run(model)
        await session.task?.value
        let first=try XCTUnwrap(session.rows.first?.outputs.first)
        XCTAssertNotEqual(first,existing)
        XCTAssertEqual(try String(contentsOf:existing,encoding:.utf8),"Keep")
        XCTAssertTrue(session.rows[1].failed)
        let context=try XCTUnwrap(CGContext(data:nil,width:48,height:48,bitsPerComponent:8,bytesPerRow:0,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue))
        try FileManager.default.removeItem(at:image)
        try ImageEngine.write(XCTUnwrap(context.makeImage()),to:image,format:"jpeg",quality:1)
        session.run(model,retry:true)
        await session.task?.value
        XCTAssertEqual(session.rows.first?.outputs,[first])
        XCTAssertEqual(session.rows[1].outputs.first?.lastPathComponent,"two-png-002.png")
        XCTAssertThrowsError(try BatchRecipe(pattern:"../oops").stem(srt,format:"VTT",index:1))
        XCTAssertEqual(try JSONDecoder().decode(BatchRecipe.self,from:JSONEncoder().encode(session.recipe)),session.recipe)
    }
    func testOfficePreviewNoPhantomResume() async throws {
        let config=URLSessionConfiguration.ephemeral
        config.protocolClasses=[RangeFixture.self]
        let session=URLSession(configuration:config)
        defer {session.invalidateAndCancel()}
        let pack=OfficePack(version:"test",sha256:"",bytes:6,installedKB:1)
        XCTAssertTrue(pack.remote.path.contains("/v2.0.5/"))
        let empty=folder.appendingPathComponent("empty.part")
        do {try await pack.fetch(to:empty,session:session){_ in};XCTFail("Expected range failure")} catch {}
        XCTAssertFalse(FileManager.default.fileExists(atPath:empty.path))
    }
}

import PDFKit
import CoreText
extension EngineIntegrationTests {
    func testBatchScanProtectionAndSize() async throws {
        let ctx=try XCTUnwrap(CGContext(data:nil,width:1100,height:240,bitsPerComponent:8,bytesPerRow:0,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.setFillColor(CGColor(gray:1,alpha:1))
        ctx.fill(CGRect(x:0,y:0,width:1100,height:240))
        ctx.textPosition=CGPoint(x:40,y:80)
        let line=NSAttributedString(string:"Miracle Studio",attributes:[.font:NSFont.systemFont(ofSize:110),.foregroundColor:NSColor.black])
        CTLineDraw(CTLineCreateWithAttributedString(line),ctx)
        let src=folder.appendingPathComponent("scan.png")
        try ImageEngine.write(XCTUnwrap(ctx.makeImage()),to:src,format:"png",quality:1)
        let pdf=try await BatchExports.run("batch_ocr",src,folder,JobParameters())
        XCTAssertTrue(try PDFEngine.open(pdf).string?.contains("Miracle")==true)
        let params=JobParameters(secret:"temporary test password")
        let locked=try await NativeTools.run("pdf_protect",input:pdf,all:[pdf],parameters:params,root:folder)
        XCTAssertTrue(try XCTUnwrap(PDFDocument(url:locked)).isLocked)
        do {_=try await BatchExports.run("batch_unlock",locked,folder,JobParameters(secret:"incorrect")); XCTFail()}catch{}
        let unlocked=try await BatchExports.run("batch_unlock",locked,folder,params)
        XCTAssertTrue(try PDFEngine.open(unlocked).string?.contains("Miracle")==true)
        let jpeg=try await BatchExports.run("batch_image",src,folder,JobParameters(toolValue:"100"))
        XCTAssertTrue(try BatchExports.fits(jpeg,100000))
        do {_=try await BatchExports.run("batch_image",src,folder,JobParameters(toolValue:"1"));XCTFail()}catch{}
        if let path=ProcessInfo.processInfo.environment["MIRACLE_MATRIX"] {
            let mov=URL(fileURLWithPath:path).appendingPathComponent("sample.mov")
            let output=try await BatchExports.run("batch_video",mov,folder,JobParameters(toolValue:"500"))
            XCTAssertTrue(try BatchExports.fits(output,500000))
            try await ProcessRunner.run(EngineLocator.ffmpeg,arguments:["-v","error","-xerror","-i",output.path,"-f","null","-"],directory:folder,timeout:30)
        }
    }
}

extension EngineIntegrationTests {
    func testWatchIgnoresExistingAndGeneratedFiles() throws {
        _=try file("before.txt","existing")
        var scan=try WatchScan(folder)
        let incoming=try file("new.txt","one")
        XCTAssertTrue(try scan.poll().isEmpty)
        try "two more".write(to:incoming,atomically:true,encoding:.utf8)
        XCTAssertTrue(try scan.poll().isEmpty)
        XCTAssertEqual(try scan.poll().map{$0.resolvingSymlinksInPath()},[incoming.resolvingSymlinksInPath()])
        try FileManager.default.createDirectory(at:folder.appendingPathComponent("Miracle Results"),withIntermediateDirectories:false)
        _=try file("Miracle Results/output.txt","generated")
        XCTAssertTrue(try scan.poll().isEmpty)
        XCTAssertTrue(try scan.poll().isEmpty)
    }
}
