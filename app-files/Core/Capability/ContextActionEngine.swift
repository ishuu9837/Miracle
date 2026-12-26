import Foundation
import UniformTypeIdentifiers

enum ContextActionEngine {
    struct Matrix: Decodable {
        struct Group: Decodable {
            let extensions: [String]
            let primary_actions: [Entry]
        }
        struct Entry: Decodable {
            let id, label, sf_symbol: String
            let sub_options: [String]?
            let multi_file_priority: Bool?
        }
        let contexts: [String: Group]
    }
    static let matrix: Matrix = {
        #if SWIFT_PACKAGE
        let bundle = Bundle.main.url(forResource:"ToolCatalog",withExtension:"json") == nil ? Bundle.module : Bundle.main
        #else
        let bundle = Bundle.main
        #endif
        guard let url = bundle.url(forResource: "ContextActions", withExtension: "json"),
              let bytes = try? Data(contentsOf: url),
              let parsed = try? JSONDecoder().decode(Matrix.self, from: bytes) else {
            return Matrix(contexts: [:])
        }
        return parsed
    }()
    static func context(_ url: URL) -> String {
        let type = TypeResolver.type(for: url)
        if (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true { return "mixed_or_general" }
        let ext = url.pathExtension.lowercased()
        let alias = ["tif":"tiff","jpe":"jpg","heif":"heic","aif":"aac","aiff":"aac","tgz":"gz","gzip":"gz","markdown":"md"]
        if let match = matrix.contexts.first(where: { $0.value.extensions.contains(alias[ext] ?? ext) }) { return match.key }
        if type.conforms(to: .pdf) { return "pdf" }
        if type.conforms(to: .image) { return "image" }
        if type.conforms(to: .movie) { return "video" }
        if type.conforms(to: .audio) { return "audio" }
        if type.conforms(to: .archive) { return "archive" }
        if type.conforms(to: .text) || type.conforms(to: .json) { return "data_code" }
        return "mixed_or_general"
    }
    static func options(_ urls: [URL], mode: WheelMode = .convert) -> [FileOption] {
        guard !urls.isEmpty else { return [] }
        if mode == .actions { return CapabilityRegistry.options(for:urls,mode:mode) }
        if mode == .tools {
            let edits = options(urls,mode:.convert).filter {
                $0.kind != .choices && !["pdf_to_images","img_to_pdf","vid_extract_audio"].contains($0.id)
            }
            var tools = CapabilityRegistry.options(for:urls,mode:.tools)
            for edit in edits where !tools.contains(where: { $0.kind == edit.kind }) { tools.append(edit) }
            return tools
        }
        let kinds = Set(urls.map(context))
        let name = kinds.count == 1 ? kinds.first! : "mixed_or_general"
        let legacy = CapabilityRegistry.options(for: urls, mode: .convert)
        guard let group = matrix.contexts[name] else { return legacy }
        var entries = group.primary_actions
        if urls.count > 1 { entries.sort { ($0.multi_file_priority ?? false) && !($1.multi_file_priority ?? false) } }
        else { entries.removeAll { $0.multi_file_priority == true } }
        var results = entries.map { entry in
            var item = FileOption(id: entry.id, title: entry.label, symbol: entry.sf_symbol, kind: .context(entry.id))
            switch entry.id {
            case "pdf_compress":
                if #unavailable(macOS 13.4) { item.unavailableReason = "PDF compression requires macOS 13.4." }
            case "data_format":
                item.note = "Formats JSON, XML and tables. Other text files get normalized line endings."
            case "img_remove_exif","img_rounded":
                item.note = "Exports the first frame as PNG."
            case "data_minify":
                if !urls.allSatisfy({ ["json","xml","csv","tsv"].contains($0.pathExtension.lowercased()) }) {
                    item.unavailableReason = "Minify supports JSON, XML, CSV and TSV."
                }
            case "img_remove_bg":
                if #unavailable(macOS 14) { item.unavailableReason = "Background removal requires macOS 14." }
            case "img_resize": item = mapped(item, .resize)
            case "img_compress": item = mapped(item, .compress)
            case "img_to_pdf": item = mapped(item, .imagePDF)
            case "pdf_split": item = mapped(item, .pdfSplit)
            case "pdf_to_images": item = mapped(item, .pdfImages)
            case "vid_extract_audio": item = mapped(item, .convert(.video,"m4a"))
            case "aud_compress": item = mapped(item, .convert(.audio,"m4a"))
            default: break
            }
            if let formats = entry.sub_options {
                item = mapped(item, .choices)
                item.children = formats.compactMap { format in
                    if urls.allSatisfy({ $0.pathExtension.uppercased() == format }) { return nil }
                    if let found = legacy.first(where: { $0.title.uppercased() == format.uppercased() }) { return found }
                    let key = format.lowercased()
                    if name == "image" && key == "heic" && !ImageEngine.canWriteHEIC { return nil }
                    if key == "mp3" { return nil }
                    if name == "data_code" && !["pdf","html"].contains(key) && !urls.allSatisfy({ ["json","tsv","csv"].contains($0.pathExtension.lowercased()) }) { return nil }
                    let op: OperationKind
                    switch name {
                    case "image": op = key == "pdf" ? .imagePDF : .convert(.image,key)
                    case "audio": op = .convert(.audio,key)
                    case "video": op = key == "gif" ? .context("vid_gif") : .convert(.video,key)
                    default: op = .context("data_" + key)
                    }
                    return FileOption(id: entry.id + "." + key, title: format, symbol: entry.sf_symbol, kind: op)
                }
                item.children += legacy.filter { child in !item.children.contains { $0.title == child.title } }
            }
            return item
        }
        if !legacy.isEmpty && !results.contains(where: { $0.kind == .choices }) {
            results.append(FileOption(id: "formats", title: "Convert", symbol: "arrow.triangle.2.circlepath", kind: .choices, children: legacy))
        }
        if urls.allSatisfy({ $0.pathExtension.lowercased() == "miracle" }) {
            results.insert(FileOption(id:"decrypt",title:"Decrypt",symbol:"lock.open",kind:.context("decrypt")),at:0)
        }
        return results.filter { $0.unavailableReason == nil && ($0.kind != .choices || !$0.children.isEmpty) }
    }
    private static func mapped(_ item: FileOption, _ kind: OperationKind) -> FileOption {
        FileOption(id: item.id, title: item.title, symbol: item.symbol, kind: kind)
    }
}
