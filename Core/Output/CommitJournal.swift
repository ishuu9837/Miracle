import Foundation
import Darwin

/// One durable intent per batch. Only the short publication/recovery phase is locked.
/// Removal is the commit point. A surviving intent always means "roll back".
struct CommitJournal {
    static var root: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Miracle/BatchCommits", isDirectory: true)
    }

    let directory: DirectoryHandle
    let name: String

    init(root: URL) throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        directory = try DirectoryHandle(root.path)
        var s = stat()
        guard fstat(directory.fd, &s) == 0, s.st_uid == geteuid(), s.st_mode & 0o077 == 0,
              flock(directory.fd, LOCK_EX | LOCK_NB) == 0 else {
            throw AppError.engine("Cannot safely lock the private output journal. Try again.")
        }
        name = UUID().uuidString + ".json"
    }

    func write(_ entries: [BatchCommit.Entry]) throws {
        let data = try JSONEncoder().encode(entries)
        let tmp = name + ".tmp"
        let fd = openat(directory.fd, tmp, O_CREAT | O_EXCL | O_WRONLY | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard fd >= 0 else { throw fileError() }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer {
            try? handle.close()
            unlinkat(directory.fd, tmp, 0)
        }
        try handle.write(contentsOf: data)
        try handle.synchronize()
        try directory.move(tmp, to: directory, as: name)
        guard fsync(directory.fd) == 0 else { throw fileError() }
    }

    func clear(_ file: String) throws {
        if unlinkat(directory.fd, file, 0) != 0 && errno != ENOENT { throw fileError() }
        // This is past the commit point. A sync error cannot authorize a new rollback.
        _ = fsync(directory.fd)
    }

    static func recover(at root: URL = root) throws -> [String] {
        guard FileManager.default.fileExists(atPath: root.path) else { return [] }
        let journal = try CommitJournal(root: root)
        var warnings = [String]()
        for name in try FileManager.default.contentsOfDirectory(atPath: root.path) {
            guard name.hasSuffix(".json"), UUID(uuidString: String(name.dropLast(5))) != nil else { continue }
            do {
                guard let info = try journal.directory.info(name), info.st_uid == geteuid(),
                      info.st_mode & S_IFMT == S_IFREG, info.st_nlink == 1,
                      info.st_mode & 0o077 == 0 else { throw POSIXError(.EPERM) }
                let fd = openat(journal.directory.fd, name, O_NOFOLLOW | O_RDONLY | O_CLOEXEC)
                guard fd >= 0 else { throw fileError() }
                let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
                defer { try? handle.close() }
                guard let data = try handle.readToEnd() else { throw POSIXError(.EINVAL) }
                let entries = try JSONDecoder().decode([BatchCommit.Entry].self, from: data)
                guard !entries.isEmpty, entries.allSatisfy(\.valid) else { throw POSIXError(.EINVAL) }
                let result = BatchCommit.rollback(entries)
                warnings += result.preserved
                if !result.retry { try journal.clear(name) }
            } catch {
                warnings.append(root.appendingPathComponent(name).path)
            }
        }
        return warnings
    }
}
