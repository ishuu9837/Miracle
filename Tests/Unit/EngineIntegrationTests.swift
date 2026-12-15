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
            XCTAssertTrue(CapabilityRegistry.options(for: [folder.appendingPathComponent("file." + ext)], mode: .convert).isEmpty)
        }
        for ext in ["txt","docx","pdf","mp4","png","mp3","zip","srt","csv"] {
            let options = CapabilityRegistry.options(for: [folder.appendingPathComponent("file." + ext)], mode: .convert)
            XCTAssertFalse(options.isEmpty)
            XCTAssertFalse(options.contains { ["PAGES","XLSX","PPTX","WEBP","AVIF","MP3"].contains($0.title) })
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
