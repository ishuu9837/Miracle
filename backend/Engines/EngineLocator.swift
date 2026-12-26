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
    #if DEBUG
    @TaskLocal static var testOffice: URL?
    #endif
    static var office: URL {
        #if DEBUG
        if let testOffice { return testOffice }
        #endif
        if let pack = OfficePack.bundled { return pack.directory.appendingPathComponent(OfficePack.binary) }
        return root.appendingPathComponent("\(architecture)/LibreOffice.app/Contents/MacOS/soffice")
    }
}

import CryptoKit

struct OfficePack: Codable, Sendable {
    let version: String
    let sha256: String
    let bytes: Int64
    let installedKB: Int64

    static let bundled: OfficePack? = {
        guard let file = Bundle.main.url(forResource: "Office", withExtension: "json"),
              let data = try? Data(contentsOf: file) else { return nil }
        return try? JSONDecoder().decode(Self.self, from: data)
    }()
    static let binary = "LibreOffice.app/Contents/MacOS/soffice"
    var directory: URL {
        FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0]
            .appendingPathComponent("Miracle/Packs/Office-\(version)-\(sha256)")
    }
    var installed: Bool { FileManager.default.isExecutableFile(atPath:directory.appendingPathComponent(Self.binary).path) }

    func install(_ archive: URL, at destination: URL) async throws {
        let fm = FileManager.default
        let parent = destination.deletingLastPathComponent()
        try fm.createDirectory(at:parent,withIntermediateDirectories:true)
        let available = try parent.resourceValues(forKeys:[.volumeAvailableCapacityKey]).volumeAvailableCapacity
        guard let available, Int64(available) > bytes + installedKB*1024 + 16_777_216 else {
            throw AppError.input("Free space for the Office ZIP and its expanded contents, then try again.")
        }
        let work = parent.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at:work,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        defer { try? fm.removeItem(at:work) }
        let copy = work.appendingPathComponent("pack.zip")
        let expanded = work.appendingPathComponent("expanded")
        guard try archive.resourceValues(forKeys:[.isRegularFileKey,.fileSizeKey]).isRegularFile == true,
              try archive.resourceValues(forKeys:[.fileSizeKey]).fileSize == Int(bytes) else {
            throw AppError.input("Select the complete Office \(version) ZIP for this build.")
        }
        try fm.copyItem(at:archive,to:copy)
        let file = try FileHandle(forReadingFrom:copy)
        defer { try? file.close() }
        var digest = SHA256()
        while let chunk = try file.read(upToCount:1048576), !chunk.isEmpty {
            try Task.checkCancellation()
            digest.update(data:chunk)
        }
        guard digest.finalize().map({String(format:"%02x",$0)}).joined() == sha256 else {
            throw AppError.input("Office pack checksum mismatch. Get a fresh copy for this build.")
        }
        try await ProcessRunner.run(URL(fileURLWithPath:"/usr/bin/ditto"),arguments:["-x","-k",copy.path,expanded.path],directory:work)
        guard fm.isExecutableFile(atPath:expanded.appendingPathComponent(Self.binary).path),
              fm.fileExists(atPath:expanded.appendingPathComponent("LibreOffice-LICENSE").path) else {
            throw AppError.input("The Office pack is incomplete.")
        }
        try await ProcessRunner.run(URL(fileURLWithPath:"/usr/bin/codesign"),arguments:["--verify","--deep","--strict",expanded.appendingPathComponent("LibreOffice.app").path],directory:work)
        try Task.checkCancellation()
        try fm.moveItem(at:expanded,to:destination)
    }
}
