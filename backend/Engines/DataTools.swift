import Foundation

enum DataTools {
    static func run(_ id: String,input: URL,target: URL) throws -> URL {
        let bytes = try NativeTools.bounded(input)
        guard let text = String(data:bytes,encoding:.utf8) else { throw AppError.input("Choose UTF-8 text.") }
        let ext = input.pathExtension.lowercased()
        let key = String(id.dropFirst(5))
        let file = target.appendingPathExtension(["format","minify"].contains(key) ? ext : key)
        if key == "pdf" { try DocumentEngine.render(text,to:file); return file }
        if key == "html" { try MarkupEngine.html(text).write(to:file,atomically:true,encoding:.utf8); return file }
        if ["format","minify"].contains(key),ext != "json" {
            if ext == "xml" {
                let document = try XMLDocument(data:bytes,options:[.nodeLoadExternalEntitiesNever])
                try document.xmlData(options:key == "format" ? [.nodePrettyPrint] : []).write(to:file)
            } else if ["csv","tsv"].contains(ext) {
                let sep: Character = ext == "csv" ? "," : "\t"
                let table = try parse(text,separator:sep)
                let value = table.map { row in row.map { quote($0,separator:sep,force:key == "format") }.joined(separator:String(sep)) }.joined(separator:"\n")
                try value.write(to:file,atomically:true,encoding:.utf8)
            } else {
                guard key == "format" else { throw AppError.unsupported("Minify supports JSON, XML, CSV and TSV.") }
                let normalized = text.replacingOccurrences(of:"\r\n",with:"\n").replacingOccurrences(of:"\r",with:"\n")
                try (normalized.hasSuffix("\n") ? normalized : normalized+"\n").write(to:file,atomically:true,encoding:.utf8)
            }
            return file
        }
        let object: Any
        if ext == "json" {
            object = try JSONSerialization.jsonObject(with:bytes,options:.fragmentsAllowed)
        } else {
            let rows = try parse(text,separator:ext == "csv" ? "," : "\t")
            guard let header = rows.first,Set(header).count == header.count,rows.allSatisfy({$0.count == header.count}) else { throw AppError.input("Use unique column names and consistent row lengths.") }
            object = rows.dropFirst().map { Dictionary(uniqueKeysWithValues:zip(header,$0)) }
        }
        if key == "csv" {
            guard let rows = object as? [[String:Any]],!rows.isEmpty else { throw AppError.input("Use a JSON array of records.") }
            let fields = Set(rows.flatMap { $0.keys }).sorted()
            let lines = try rows.map { row in
                try fields.map { field -> String in
                    guard let value = row[field] else { return "" }
                    if let value = value as? String { return quote(value,separator:",") }
                    return quote(String(decoding:try JSONSerialization.data(withJSONObject:value,options:.fragmentsAllowed),as:UTF8.self),separator:",")
                }.joined(separator:",")
            }
            let header = fields.map { quote($0,separator:",") }.joined(separator:",")
            try ([header]+lines).joined(separator:"\n").write(to:file,atomically:true,encoding:.utf8)
        } else {
            // JSON flow syntax is a subset of YAML 1.2.
            var result = try JSONSerialization.data(withJSONObject:object,options:key == "minify" ? [.fragmentsAllowed] : [.sortedKeys,.prettyPrinted,.fragmentsAllowed])
            if key == "yaml" { result = Data("%YAML 1.2\n---\n".utf8)+result }
            try result.write(to:file)
        }
        return file
    }
    static func quote(_ s: String,separator: Character,force: Bool = false) -> String {
        if !force && !s.contains(where: { $0 == separator || $0 == "\"" || $0.isNewline }) { return s }
        return "\"" + s.replacingOccurrences(of:"\"",with:"\"\"") + "\""
    }
    static func parse(_ text: String,separator: Character) throws -> [[String]] {
        var result = [[String]](), row = [String](), field = "", quoted = false
        var i = text.startIndex
        while i < text.endIndex {
            let ch = text[i]; text.formIndex(after:&i)
            if ch == "\"" {
                if quoted && i < text.endIndex && text[i] == "\"" { field.append(ch); text.formIndex(after:&i) }
                else { quoted.toggle() }
            } else if !quoted && (ch == separator || ch.isNewline) {
                row.append(field); field = ""
                if ch.isNewline { result.append(row); row = [] }
            } else { field.append(ch) }
        }
        guard !quoted else { throw AppError.input("Unclosed quoted field.") }
        if !row.isEmpty || !field.isEmpty { result.append(row+[field]) }
        return result
    }
}
