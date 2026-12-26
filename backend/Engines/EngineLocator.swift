import Foundation

struct EngineLocator {
    static let architecture = "arm64"
    static var root: URL {
        let bundled = (Bundle.main.resourceURL ?? Bundle.main.bundleURL).appendingPathComponent("Engines")
        if FileManager.default.fileExists(atPath: bundled.path) { return bundled }
        #if DEBUG
        return URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("app-files/Resources/Engines")
        #else
        return bundled
        #endif
    }
    static var ffmpeg: URL { root.appendingPathComponent("\(architecture)/ffmpeg") }
    static var office: URL {
        return root.appendingPathComponent("\(architecture)/LibreOffice.app/Contents/MacOS/soffice")
    }
}
