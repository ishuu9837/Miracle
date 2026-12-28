import Foundation
import Combine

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
    var online:Bool? = nil
    var canResume:Bool {
        guard let size=try? partial.resourceValues(forKeys:[.fileSizeKey]).fileSize else {return false}
        return size>0 && Int64(size)<=bytes
    }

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

extension OfficePack {
    var remote: URL {
        URL(string:"https://github.com/ishuu9837/Miracle/releases/download/v2.0.5/Miracle-Office-\(version)-arm64.zip")!
    }
    var partial: URL { directory.appendingPathExtension("part") }

    /// Save only complete, contiguous ranges. An interrupted request can resume after relaunch.
    func fetch(to cache:URL, session:URLSession, progress:@Sendable (Double) async -> Void) async throws {
        let fm = FileManager.default
        let parent = cache.deletingLastPathComponent()
        try fm.createDirectory(at:parent,withIntermediateDirectories:true)
        if !fm.fileExists(atPath:cache.path) {
            guard fm.createFile(atPath:cache.path,contents:nil,attributes:[.posixPermissions:0o600]) else {
                throw AppError.input("Could not create the Office download. Check folder permissions.")
            }
        }
        let attrs = try cache.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey])
        guard attrs.isRegularFile == true, attrs.isSymbolicLink != true else { throw AppError.input("Invalid download cache.") }
        let handle = try FileHandle(forWritingTo:cache)
        defer {
            let empty = (try? handle.offset()) == 0
            try? handle.close()
            if empty {try? fm.removeItem(at:cache)}
        }
        var start = Int64(try handle.seekToEnd())
        if start > bytes { try handle.truncate(atOffset:0); start=0 }
        guard let space = try parent.resourceValues(forKeys:[.volumeAvailableCapacityKey]).volumeAvailableCapacity,
              Int64(space) > bytes*2-start+installedKB*1024+16_777_216 else {
            throw AppError.input("Free space for the Office download and installation, then try again.")
        }
        await progress(Double(start)/Double(bytes))
        while start < bytes {
            try Task.checkCancellation()
            let end = min(bytes-1,start+8_388_607)
            var request = URLRequest(url:remote,cachePolicy:.reloadIgnoringLocalCacheData)
            request.setValue("bytes=\(start)-\(end)",forHTTPHeaderField:"Range")
            request.setValue("identity",forHTTPHeaderField:"Accept-Encoding")
            let (data,response) = try await session.data(for:request)
            guard let http=response as? HTTPURLResponse, http.url?.scheme=="https",
                  http.statusCode==206, http.value(forHTTPHeaderField:"Content-Range")=="bytes \(start)-\(end)/\(bytes)",
                  data.count==end-start+1 else {
                throw AppError.engine("Office could not be downloaded. Check your connection or select the matching Office ZIP.")
            }
            try Task.checkCancellation()
            try handle.write(contentsOf:data)
            start=end+1
            await progress(Double(start)/Double(bytes))
        }
    }
}

private final class SecurePackRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session:URLSession, task:URLSessionTask, willPerformHTTPRedirection response:HTTPURLResponse,
                    newRequest request:URLRequest, completionHandler:@escaping @Sendable (URLRequest?)->Void) {
        completionHandler(request.url?.scheme=="https" ? request : nil)
    }
}

@MainActor final class OfficeDownloads: ObservableObject {
    static let shared = OfficeDownloads()
    @Published private(set) var busy=false
    @Published private(set) var progress:Double=0
    @Published private(set) var ready=OfficePack.bundled?.installed ?? false
    @Published private(set) var issue=""
    private var task:Task<Void,Never>?
    func start(_ pack:OfficePack, archive:URL?=nil) {
        guard !busy else { return }
        busy=true; issue=""; progress=0
        task=Task {
            defer { busy=false; task=nil; ready=pack.installed }
            do {
                if archive==nil {
                    guard pack.online==true else {throw AppError.input("Choose the Office ZIP supplied with this preview.")}
                    let session=URLSession(configuration:.ephemeral,delegate:SecurePackRedirect(),delegateQueue:nil)
                    defer { session.invalidateAndCancel() }
                    try await pack.fetch(to:pack.partial,session:session) { fraction in
                        await MainActor.run { self.progress=fraction }
                    }
                }
                progress=1
                do { try await pack.install(archive ?? pack.partial,at:pack.directory) }
                catch {
                    if archive==nil && !(error is CancellationError) { try? FileManager.default.removeItem(at:pack.partial) }
                    throw error
                }
                try? FileManager.default.removeItem(at:pack.partial)
            } catch { if !Task.isCancelled { issue=error.localizedDescription } }
        }
    }
    func pause() { task?.cancel() }
    func remove(_ pack:OfficePack) {
        guard !busy else {return}
        do {
            for path in [pack.directory,pack.partial] where FileManager.default.fileExists(atPath:path.path) {
                try FileManager.default.removeItem(at:path)
            }
            ready=false; progress=0; issue=""
        } catch { issue=error.localizedDescription }
    }
}
