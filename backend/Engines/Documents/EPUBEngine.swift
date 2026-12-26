import Foundation

struct EPUBEngine {
    static func readingOrder(_ entries: [String: Data]) -> [String] {
        if let package = entries.keys.sorted().first(where: { $0.hasSuffix(".opf") }), let data = entries[package] {
            let delegate = PackageCollector()
            let parser = XMLParser(data: data); parser.shouldResolveExternalEntities = false; parser.delegate = delegate
            if parser.parse() {
                let folder = (package as NSString).deletingLastPathComponent
                let paths = delegate.spine.compactMap { delegate.manifest[$0] }.map { folder.isEmpty ? $0 : folder + "/" + $0 }
                if !paths.isEmpty { return paths.filter { entries[$0] != nil } }
            }
        }
        return entries.keys.filter { $0.hasSuffix(".xhtml") || $0.hasSuffix(".html") }.sorted()
    }
    static func write(text: String, title: String, output: URL, directory: URL) throws {
        let root = directory.appendingPathComponent("epub-\(UUID().uuidString)")
        func file(_ name: String, _ content: String) throws {
            let url = root.appendingPathComponent(name)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try content.write(to: url, atomically: true, encoding: .utf8)
        }
        let title = MarkupEngine.escape(title), id = UUID().uuidString
        try file("mimetype", "application/epub+zip")
        try file("META-INF/container.xml", """
        <?xml version="1.0"?><container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container"><rootfiles><rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/></rootfiles></container>
        """)
        let paragraphs = text.components(separatedBy: "\n").map { "<p>\(MarkupEngine.escape($0))</p>" }.joined()
        try file("OEBPS/chapter.xhtml", "<?xml version=\"1.0\" encoding=\"UTF-8\"?><html xmlns=\"http://www.w3.org/1999/xhtml\"><head><title>\(title)</title></head><body><h1>\(title)</h1>\(paragraphs)</body></html>")
        try file("OEBPS/nav.xhtml", "<?xml version=\"1.0\"?><html xmlns=\"http://www.w3.org/1999/xhtml\" xmlns:epub=\"http://www.idpf.org/2007/ops\"><head><title>Contents</title></head><body><nav epub:type=\"toc\"><ol><li><a href=\"chapter.xhtml\">\(title)</a></li></ol></nav></body></html>")
        try file("OEBPS/content.opf", """
        <?xml version="1.0" encoding="UTF-8"?><package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="id"><metadata xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:identifier id="id">urn:uuid:\(id)</dc:identifier><dc:title>\(title)</dc:title><dc:language>en</dc:language><meta property="dcterms:modified">2000-01-01T00:00:00Z</meta></metadata><manifest><item id="chapter" href="chapter.xhtml" media-type="application/xhtml+xml"/><item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/></manifest><spine><itemref idref="chapter"/></spine></package>
        """)
        try ArchiveEngine.zipDirectory(root, to: output, epub: true)
    }
}
private final class PackageCollector: NSObject, XMLParserDelegate {
    var manifest: [String: String] = [:]
    var spine: [String] = []
    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes: [String: String]) {
        if elementName == "item", let id = attributes["id"], let href = attributes["href"] { manifest[id] = href.removingPercentEncoding ?? href }
        if elementName == "itemref", let id = attributes["idref"] { spine.append(id) }
    }
}

extension EPUBEngine {
    /// Preserve chapter structure and embedded pictures without resolving external URLs.
    static func html(_ input:URL) throws -> String {
        let files = try ArchiveEngine.readEntries(input)
        let chapters = readingOrder(files)
        guard !chapters.isEmpty else { throw AppError.input("No readable EPUB chapters.") }
        let allowed = Set("p div span h1 h2 h3 h4 h5 h6 strong em b i u sub sup ol ul li table tr td th tbody thead br hr pre code blockquote img section figure figcaption".split(separator:" ").map(String.init))
        var output = "<!doctype html><html><head><meta charset=\"utf-8\"></head><body>"
        for path in chapters {
            guard let bytes = files[path] else { throw AppError.input("Missing EPUB chapter.") }
            let xml = try XMLDocument(data:bytes,options:[.nodeLoadExternalEntitiesNever])
            guard let body = try xml.nodes(forXPath:"//*[local-name()='body']").first else { throw AppError.input("Invalid EPUB chapter.") }
            func render(_ node:XMLNode) -> String {
                if node.kind == .text { return MarkupEngine.escape(node.stringValue ?? "") }
                guard let element = node as? XMLElement, let name = element.localName?.lowercased(), !["script","style"].contains(name) else { return "" }
                if name == "img",let src = element.attribute(forName:"src")?.stringValue {
                    let key = ((path as NSString).deletingLastPathComponent as NSString).appendingPathComponent(src.removingPercentEncoding ?? src)
                    let normalized = URL(fileURLWithPath:"/"+key).standardizedFileURL.path.dropFirst()
                    guard let image = files[String(normalized)],let mime = ["jpg":"jpeg","jpeg":"jpeg","png":"png","gif":"gif"][(key as NSString).pathExtension.lowercased()] else { return "" }
                    return "<img src=\"data:image/\(mime);base64,\(image.base64EncodedString())\">"
                }
                let inner = (node.children ?? []).map(render).joined()
                return allowed.contains(name) ? "<\(name)>\(inner)</\(name)>" : inner
            }
            output += "<div style=\"page-break-after:always\">"+render(body)+"</div>"
        }
        return output+"</body></html>"
    }
}

extension EPUBEngine {
    static func fixedLayout(_ pages:[URL], title:String, output:URL, directory:URL) throws {
        let root = directory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:root.appendingPathComponent("META-INF"),withIntermediateDirectories:true)
        func write(_ path:String,_ value:String) throws {
            try value.write(to:root.appendingPathComponent(path),atomically:true,encoding:.utf8)
        }
        try write("mimetype","application/epub+zip")
        try write("META-INF/container.xml",#"<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container"><rootfiles><rootfile full-path="content.opf" media-type="application/oebps-package+xml"/></rootfiles></container>"#)
        var manifest = "", spine = "", links = ""
        for (index,url) in pages.enumerated() {
            try Task.checkCancellation()
            let n = index+1
            let doc = try XMLDocument(contentsOf:url,options:[.nodeLoadExternalEntitiesNever])
            guard let svg = doc.rootElement(), let box = svg.attribute(forName:"viewBox")?.stringValue?.split(separator:" "), box.count == 4 else {
                throw AppError.engine("Missing page geometry for EPUB.")
            }
            svg.attribute(forName:"width")?.stringValue = "100%"
            svg.attribute(forName:"height")?.stringValue = "100%"
            try write("p\(n).xhtml","""
            <html xmlns="http://www.w3.org/1999/xhtml"><head><title>Page \(n)</title><meta name="viewport" content="width=\(box[2]),height=\(box[3])"/></head><body style="margin:0">\(svg.xmlString)</body></html>
            """)
            manifest += #"<item id="p\#(n)" href="p\#(n).xhtml" media-type="application/xhtml+xml" properties="svg"/>"#
            spine += #"<itemref idref="p\#(n)"/>"#
            links += #"<li><a href="p\#(n).xhtml">Page \#(n)</a></li>"#
        }
        try write("nav.xhtml","""
        <html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops"><head><title>Contents</title></head><body><nav epub:type="toc"><ol>\(links)</ol></nav></body></html>
        """)
        try write("content.opf","""
        <package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="id"><metadata xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:identifier id="id">urn:uuid:\(UUID().uuidString)</dc:identifier><dc:title>\(MarkupEngine.escape(title))</dc:title><dc:language>und</dc:language><meta property="dcterms:modified">\(ISO8601DateFormatter().string(from:Date()))</meta><meta property="rendition:layout">pre-paginated</meta></metadata><manifest><item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/>\(manifest)</manifest><spine>\(spine)</spine></package>
        """)
        try ArchiveEngine.zipDirectory(root,to:output,epub:true)
    }
}
