import Foundation

struct OutputResolver {
    // Reserve names in memory until all inputs have succeeded. The exclusive rename
    // is authoritative if another writer races this check.
    static func reserve(in directory: URL, parent: DirectoryHandle, stem: String,
                        extension ext: String, reserved: inout Set<String>) throws -> URL {
        let sensitive = (try? directory.resourceValues(forKeys: [.volumeSupportsCaseSensitiveNamesKey])
            .volumeSupportsCaseSensitiveNames) ?? true
        var index = 0
        while true {
            let suffix = index == 0 ? "" : " \(index + 1)"
            let base = directory.appendingPathComponent(stem + suffix)
            let url = ext.isEmpty ? base : base.appendingPathExtension(ext)
            let component = url.lastPathComponent
            let key = "\(parent.id.device)/\(parent.id.inode)/" + (sensitive ? component : component.lowercased())
            if try parent.info(component) == nil, reserved.insert(key).inserted { return url }
            index += 1
        }
    }
}
