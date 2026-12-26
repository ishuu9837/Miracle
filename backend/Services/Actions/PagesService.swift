import AppKit

@MainActor enum PagesService {
    nonisolated static func isModern(_ input:URL) -> Bool {
        if FileManager.default.fileExists(atPath:input.appendingPathComponent("Index/Document.iwa").path) { return true }
        guard let data = try? Data(contentsOf:input,options:.alwaysMapped) else { return false }
        return data.range(of:Data("Index/Document.iwa".utf8)) != nil || data.range(of:Data("Index.zip".utf8)) != nil
    }
    static var identifier: String? {
        ["com.apple.Pages","com.apple.iWork.Pages"].first {
            NSWorkspace.shared.urlForApplication(withBundleIdentifier:$0) != nil
        }
    }
    static var available: Bool { identifier != nil }
    /// Native .pages files are created by Apple's installed Pages app, never by changing an extension.
    static func convert(_ input: URL, to output: URL) throws {
        guard let id = identifier else { throw AppError.unsupported("Install Apple Pages to export native Pages documents.") }
        func literal(_ path: String) -> String {
            "\"" + path.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
        }
        // Open a private copy so automation cannot close an existing user document.
        let copy = output.deletingLastPathComponent().appendingPathComponent(UUID().uuidString+".docx")
        try FileManager.default.copyItem(at:input,to:copy)
        defer { try? FileManager.default.removeItem(at:copy) }
        let source = """
        with timeout of 90 seconds
        tell application id "\(id)"
            set convertedDocument to open POSIX file \(literal(copy.path))
            try
                save convertedDocument in POSIX file \(literal(output.path))
                close convertedDocument saving no
            on error errorText number errorNumber
                close convertedDocument saving no
                error errorText number errorNumber
            end try
        end tell
        end timeout
        """
        var error: NSDictionary?
        guard let script = NSAppleScript(source: source) else { throw AppError.engine("Pages integration could not start.") }
        script.executeAndReturnError(&error)
        if error?["NSAppleScriptErrorNumber"] as? Int == -1743 {
            throw AppError.permission("Allow Miracle to control Pages in System Settings → Privacy & Security → Automation.")
        }
        guard error == nil, FileManager.default.fileExists(atPath:output.path) else {
            throw AppError.engine("Apple Pages could not import or save this document.")
        }
    }
}

extension PagesService {
    /// Use Pages' own layout engine for Pages documents when available.
    static func export(_ input:URL,to output:URL,format:String) throws {
        guard let id = identifier, ["pdf","docx"].contains(format) else { throw AppError.unsupported("Install Apple Pages for native export.") }
        let copy = output.deletingLastPathComponent().appendingPathComponent(UUID().uuidString+".pages")
        try FileManager.default.copyItem(at:input,to:copy)
        defer { try? FileManager.default.removeItem(at:copy) }
        func quoted(_ file:URL) -> String {
            "\"" + file.path.replacingOccurrences(of:"\\",with:"\\\\").replacingOccurrences(of:"\"",with:"\\\"") + "\""
        }
        let script = NSAppleScript(source:"""
        with timeout of 90 seconds
            tell application id "\(id)"
                set sourceDoc to open POSIX file \(quoted(copy))
                try
                    export sourceDoc to POSIX file \(quoted(output)) as \(format == "pdf" ? "PDF" : "Microsoft Word")
                    close sourceDoc saving no
                on error msg number codeNumber
                    close sourceDoc saving no
                    error msg number codeNumber
                end try
            end tell
        end timeout
        """)
        var error:NSDictionary?
        script?.executeAndReturnError(&error)
        guard error == nil, FileManager.default.fileExists(atPath:output.path) else {
            throw AppError.engine("Pages could not export the document. Check Automation permission and document compatibility.")
        }
    }
}
