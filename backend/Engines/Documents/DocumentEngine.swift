import AppKit
import CoreText

struct DocumentEngine {
    static func office(_ input: URL, format: String, directory: URL, filter: String? = nil, inputFilter: String? = nil) async throws -> URL {
        guard FileManager.default.isExecutableFile(atPath:EngineLocator.office.path) else { throw AppError.unsupported("This conversion needs Office. Open Optional Downloads in Miracle and install the matching Office pack.") }
        let profile = directory.appendingPathComponent("profile-\(UUID().uuidString)")
        let user = profile.appendingPathComponent("user")
        try FileManager.default.createDirectory(at: user, withIntermediateDirectories: true)
        let config = """
        <?xml version="1.0" encoding="UTF-8"?><oor:items xmlns:oor="http://openoffice.org/2001/registry"><item oor:path="/org.openoffice.Office.Common/Security/Scripting"><prop oor:name="MacroSecurityLevel" oor:op="fuse"><value>3</value></prop><prop oor:name="DisableMacrosExecution" oor:op="fuse"><value>true</value></prop></item></oor:items>
        """
        try config.write(to: user.appendingPathComponent("registrymodifications.xcu"), atomically: true, encoding: .utf8)
        let destination = directory.appendingPathComponent("office-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        let defaultFilter: String
        switch format {
        case "docx": defaultFilter = "docx:Office Open XML Text"
        case "xlsx": defaultFilter = "xlsx:Calc MS Excel 2007 XML"
        case "ods": defaultFilter = "ods:calc8"
        default: defaultFilter = format
        }
        var args = ["-env:UserInstallation=\(profile.absoluteString)", "--headless", "--nologo", "--nodefault", "--nofirststartwizard", "--norestore", "--convert-to", filter ?? defaultFilter, "--outdir", destination.path, input.path]
        if let inputFilter { args.insert("--infilter=\(inputFilter)", at: 1) }
        else if input.pathExtension.lowercased() == "docx" { args.insert("--infilter=Office Open XML Text", at: 1) }
        else if input.pathExtension.lowercased() == "html" { args.insert("--infilter=HTML (StarWriter)", at: 1) }
        try await ProcessRunner.run(EngineLocator.office, arguments: args, directory: directory)
        let result = destination.appendingPathComponent(input.deletingPathExtension().lastPathComponent).appendingPathExtension(format)
        guard FileManager.default.fileExists(atPath: result.path) else {
            throw AppError.unsupported("This document could not be exported as \(format.uppercased()). Check that it is not encrypted or damaged.")
        }
        return result
    }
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
        case "pages":
            let result = try await office(input,format:"txt",directory:directory,filter:"txt:Text (encoded):UTF8")
            return try String(contentsOf:result, encoding:.utf8)
        default: throw AppError.unsupported("Unsupported document input.")
        }
    }
    static func docx(_ text: String, to output: URL, directory: URL) throws {
        let root = directory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        func write(_ path: String, _ xml: String) throws {
            let url = root.appendingPathComponent(path)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try ("<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>"+xml).write(to: url, atomically: true, encoding: .utf8)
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
        let sourceType = input.pathExtension.lowercased()
        if category == .document && format == "pages" {
            guard await PagesService.available else { throw AppError.unsupported("Install Apple Pages to export native Pages documents.") }
            var doc = input
            if sourceType != "docx" {
                doc = directory.appendingPathComponent(UUID().uuidString+".docx")
                try await convert(input,to:doc,format:"docx",category:.document,directory:directory)
            }
            try await PagesService.convert(doc,to:output)
            return
        }
        if category == .document && ["docx","html","epub","pdf"].contains(format) {
            var rich: URL?
            switch sourceType {
            case "docx","rtf","pages": rich = input
            case "rtfd","textclipping":
                let attr: NSAttributedString
                if sourceType == "rtfd" {
                    attr = try NSAttributedString(url:input,options:[.documentType:NSAttributedString.DocumentType.rtfd],documentAttributes:nil)
                } else { attr = NSAttributedString(string:try RichTextReader.read(input)) }
                let doc = directory.appendingPathComponent(UUID().uuidString+".docx")
                try attr.data(from:NSRange(location:0,length:attr.length),documentAttributes:[.documentType:NSAttributedString.DocumentType.officeOpenXML]).write(to:doc)
                rich = doc
            case "epub":
                let html = directory.appendingPathComponent(UUID().uuidString+".html")
                try EPUBEngine.html(input).write(to:html,atomically:true,encoding:.utf8)
                rich = html
            case "md","markdown":
                let html = directory.appendingPathComponent(UUID().uuidString+".html")
                try MarkupEngine.html(try String(contentsOf:input,encoding:.utf8),markdown:true).write(to:html,atomically:true,encoding:.utf8)
                rich = html
            default: break
            }
            if let rich {
                let result:URL
                if rich.pathExtension.lowercased() == format { result = rich }
                else {
                    result = try await office(rich,format:format,directory:directory,filter:format == "html" ? "html:HTML (StarWriter):EmbedImages" : nil)
                }
                try FileManager.default.copyItem(at:result,to:output)
                return
            }
        }
        if category == .spreadsheet && !(["csv","tsv"].contains(input.pathExtension.lowercased()) && ["csv","tsv"].contains(format)) {
            let ext = input.pathExtension.lowercased()
            let separator = ext == "tsv" ? 9 : 44
            let source = ["csv","tsv"].contains(ext) ? "Text - txt - csv (StarCalc):\(separator),34,76,1" : nil
            let filter = ["csv","tsv"].contains(format) ? "csv:Text - txt - csv (StarCalc):\(format == "tsv" ? 9 : 44),34,76,1,,0,false,true,true" : nil
            let result = try await office(input,format:filter == nil ? format : "csv",directory:directory,filter:filter,inputFilter:source)
            try FileManager.default.copyItem(at:result,to:output)
            return
        }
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
