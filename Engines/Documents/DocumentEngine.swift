import AppKit
import CoreText

struct DocumentEngine {
    static func text(_ input: URL, directory: URL) async throws -> String {
        switch input.pathExtension.lowercased() {
        case "txt", "md", "markdown":
            guard let text = String(data: try Data(contentsOf: input), encoding: .utf8) else { throw AppError.input("Save this text file as UTF-8 before converting it.") }
            return text
        case "rtf", "rtfd", "textclipping": return try RichTextReader.read(input)
        case "docx":
            let entries = try ArchiveEngine.readEntries(input)
            guard let xml = entries["word/document.xml"] else { throw AppError.input("This is not a valid DOCX document.") }
            return try MarkupEngine.plainXML(xml)
        case "epub":
            let entries = try ArchiveEngine.readEntries(input)
            let pages = EPUBEngine.readingOrder(entries)
            guard !pages.isEmpty else { throw AppError.input("This EPUB has no readable chapters, or is protected by DRM.") }
            return try pages.compactMap { entries[$0] }.map(MarkupEngine.plainXML).joined(separator: "\n\n")
        default: throw AppError.unsupported("Unsupported document input.")
        }
    }
    static func docx(_ text: String, to output: URL, directory: URL) throws {
        let root = directory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        func write(_ path: String, _ xml: String) throws {
            let url = root.appendingPathComponent(path)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try xml.write(to: url, atomically: true, encoding: .utf8)
        }
        try write("[Content_Types].xml", """
        <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/></Types>
        """)
        try write("_rels/.rels", """
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/></Relationships>
        """)
        let paragraphs = text.components(separatedBy: "\n").map {
            "<w:p><w:r><w:t xml:space=\"preserve\">\(MarkupEngine.escape($0))</w:t></w:r></w:p>"
        }.joined()
        try write("word/document.xml", """
        <w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body>\(paragraphs)<w:sectPr/></w:body></w:document>
        """)
        try ArchiveEngine.zipDirectory(root, to: output)
    }

    static func convert(_ input: URL, to output: URL, format: String, category: FileCategory, directory: URL) async throws {
        if category == .spreadsheet {
            let ext = input.pathExtension.lowercased()
            guard ["csv","tsv"].contains(ext), ["csv","tsv"].contains(format) else { throw AppError.unsupported("Only CSV and TSV are supported.") }
            let from: Character = ext == "csv" ? "," : "\t"
            let to: Character = format == "csv" ? "," : "\t"
            var quoted = false, result = "", field = ""
            func flush() {
                let escape = field.contains(to) || field.contains("\"") || field.contains(where: { $0.isNewline })
                result += escape ? "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\"" : field
                field = ""
            }
            let raw = try String(contentsOf: input, encoding: .utf8)
            var i = raw.startIndex
            while i < raw.endIndex {
                let c = raw[i]; raw.formIndex(after: &i)
                if c == "\"" {
                    if quoted && i < raw.endIndex && raw[i] == "\"" { field.append(c); raw.formIndex(after: &i) }
                    else { quoted.toggle() }
                } else if !quoted && (c == from || c.isNewline) {
                    flush(); result.append(c == from ? to : c)
                } else { field.append(c) }
            }
            guard !quoted else { throw AppError.input("Unclosed quoted field.") }
            flush()
            try result.write(to: output, atomically: true, encoding: .utf8)
            return
        }
        let value = try await text(input, directory: directory)
        switch format {
        case "txt", "md": try value.write(to: output, atomically: true, encoding: .utf8)
        case "epub": try EPUBEngine.write(text: value, title: input.deletingPathExtension().lastPathComponent, output: output, directory: directory)
        case "html": try MarkupEngine.html(value, markdown: ["md","markdown"].contains(input.pathExtension.lowercased())).write(to: output, atomically: true, encoding: .utf8)
        case "docx": try docx(value, to: output, directory: directory)
        case "pdf": try render(value, to: output)
        default: throw AppError.unsupported("Unsupported document export.")
        }
    }

    static func render(_ text: String, to output: URL) throws {
        var page = CGRect(x: 0, y: 0, width: 612, height: 792)
        guard !text.isEmpty, let context = CGContext(output as CFURL, mediaBox: &page, nil) else { throw AppError.input("No text to render or PDF is not writable.") }
        defer { context.closePDF() }
        let content = NSAttributedString(string: text, attributes: [.font: CTFontCreateWithName("Helvetica" as CFString, 12, nil)])
        let setter = CTFramesetterCreateWithAttributedString(content)
        let box = CGPath(rect: page.insetBy(dx: 48, dy: 48), transform: nil)
        var start = 0
        while start < content.length {
            try Task.checkCancellation()
            let frame = CTFramesetterCreateFrame(setter, CFRange(location: start, length: 0), box, nil)
            let count = CTFrameGetVisibleStringRange(frame).length
            guard count > 0 else { throw AppError.engine("Unable to paginate document.") }
            context.beginPDFPage(nil)
            CTFrameDraw(frame, context)
            context.endPDFPage()
            start += count
        }
    }
}
