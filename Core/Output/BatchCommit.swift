import Foundation
import Darwin

/// Intent is written before any final name becomes visible. No filesystem primitive
/// makes a set of independent names atomic, even on a single volume.
final class BatchCommit {
    enum Event: Sendable {
        case staged(Int, URL)
        case publishing(Int, URL)
        case published(Int, URL)
    }
    typealias Observer = @Sendable (Event) throws -> Void

    struct Entry: Codable {
        let directory: URL
        let parentID: NodeID
        let stage: String
        let stageID: NodeID
        let name: String
        let identity: OutputIdentity

        var output: URL { directory.appendingPathComponent(name) }
        var valid: Bool {
            directory.isFileURL && directory.path.hasPrefix("/") &&
            stage.hasPrefix(".miracle-") && UUID(uuidString: String(stage.dropFirst(9))) != nil &&
            !name.isEmpty && name != "." && name != ".." && !name.contains("/") &&
            !name.utf8.contains(0) && parentID.device == identity.node.device
        }

        func open() throws -> (DirectoryHandle, DirectoryHandle) {
            let parent = try DirectoryHandle(directory.path)
            guard parent.id == parentID else { throw POSIXError(.ESTALE) }
            let privateDir = try DirectoryHandle(stage, in: parent.fd)
            guard privateDir.id == stageID else { throw POSIXError(.ESTALE) }
            return (parent, privateDir)
        }
    }

    struct Recovery {
        var preserved = [String]()
        var retry = false
    }

    private var entries = [Entry]()
    private var reserved = Set<String>()
    private var pending: StagingLog?
    private let root: URL
    private let observe: Observer

    init(root: URL, observe: @escaping Observer) {
        self.root = root
        self.observe = observe
    }

    /// Engines may need their own temp workspace. Each final artifact is copied
    /// into a private sibling on its destination volume, then verified there.
    func stage(_ source: URL, in directory: URL, stem: String, ext: String) throws {
        try Task.checkCancellation()
        if pending == nil { pending = try StagingLog(root: root) }
        let parent = try DirectoryHandle(directory.path)
        let name = ".miracle-" + UUID().uuidString
        guard mkdirat(parent.fd, name, 0o700) == 0 else { throw fileError() }
        let staging: DirectoryHandle
        do { staging = try DirectoryHandle(name, in: parent.fd) }
        catch {
            unlinkat(parent.fd, name, AT_REMOVEDIR)
            throw error
        }
        let target = directory.appendingPathComponent(name).appendingPathComponent("payload")
        var ownsPayload = false
        var recorded = false
        defer {
            if !recorded {
                // Only the newly created private scratch slot, never a final path.
                if ownsPayload {
                    _ = removefileat(staging.fd, "payload", nil, removefile_flags_t(REMOVEFILE_RECURSIVE))
                }
                unlinkat(parent.fd, name, AT_REMOVEDIR)
            }
        }
        let slot = StagingLog.Slot(directory: directory, parent: parent.id, name: name, id: staging.id)
        try pending?.record(slot)
        let input = try DirectoryHandle(source.deletingLastPathComponent().path)
        guard let info = try input.info(source.lastPathComponent) else { throw POSIXError(.ENOENT) }
        if info.st_mode & S_IFMT == S_IFDIR {
            // Pages documents can be packages. Copy into the private sibling,
            // then verify the entire tree through its original directory handle.
            try FileManager.default.copyItem(at: source, to: target)
            ownsPayload = true
        } else {
            guard info.st_mode & S_IFMT == S_IFREG else { throw POSIXError(.EINVAL) }
            let src = openat(input.fd, source.lastPathComponent, O_RDONLY | O_NOFOLLOW | O_CLOEXEC)
            guard src >= 0 else { throw fileError() }
            defer { close(src) }
            // APFS clones create a new inode without copying all data blocks.
            // Never fall back on EEXIST, access denial, ENOSPC or other real errors.
            let cloned = fclonefileat(src, staging.fd, "payload", UInt32(CLONE_ACL)) == 0
            let dst: Int32
            if cloned {
                ownsPayload = true
                dst = openat(staging.fd, "payload", O_RDONLY | O_NOFOLLOW | O_CLOEXEC)
            } else {
                let code = errno
                guard code == EXDEV || code == ENOTSUP || code == ENOSYS || code == EINVAL else {
                    throw fileError()
                }
                dst = openat(staging.fd, "payload", O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, 0o600)
            }
            guard dst >= 0 else { throw fileError() }
            defer { close(dst) }
            ownsPayload = true
            if !cloned && fcopyfile(src, dst, nil, copyfile_flags_t(COPYFILE_ALL)) != 0 { throw fileError() }
            guard fsync(dst) == 0 else { throw fileError() }
        }
        let identity = try OutputIdentity.read("payload", in: staging, cancellable: true)
        guard identity.bytes > 0 else {
            throw AppError.engine("The engine produced an empty file. Try another format.")
        }
        let destination = try OutputResolver.reserve(in: directory, parent: parent, stem: stem,
                                                     extension: ext, reserved: &reserved)
        let entry = Entry(directory: directory, parentID: parent.id, stage: name, stageID: staging.id,
                          name: destination.lastPathComponent, identity: identity)
        guard entry.valid else { throw POSIXError(.EINVAL) }
        try pending?.record(slot, verified: identity)
        entries.append(entry)
        recorded = true
        try observe(.staged(entries.count, target))
        try Task.checkCancellation()
    }

    func publish() throws -> [URL] {
        try Task.checkCancellation()
        guard !entries.isEmpty else { throw AppError.engine("No outputs were produced.") }
        let journal = try CommitJournal(root: root)
        do {
            try journal.write(entries)
            // Keep private cleanup metadata through the journal-clear / rmdir gap.
            for (index, entry) in entries.enumerated() {
                try Task.checkCancellation()
                try observe(.publishing(index + 1, entry.output))
                let (parent, staging) = try entry.open()
                guard try OutputIdentity.read("payload", in: staging, cancellable: true) == entry.identity else {
                    throw POSIXError(.ESTALE)
                }
                try Task.checkCancellation()
                try staging.move("payload", to: parent, as: entry.name)
                try observe(.published(index + 1, entry.output))
                try Task.checkCancellation()
            }
            try journal.clear(journal.name)
        } catch {
            let result = Self.rollback(entries)
            entries.removeAll()
            if !result.retry { try? journal.clear(journal.name) }
            finishStaging(retry: result.retry)
            if !result.preserved.isEmpty { throw Self.warning(result.preserved) }
            throw error
        }
        let outputs = entries.map(\.output)
        for entry in entries {
            if let (parent, _) = try? entry.open() { unlinkat(parent.fd, entry.stage, AT_REMOVEDIR) }
        }
        entries.removeAll()
        finishStaging(retry: false)
        return outputs
    }

    private func finishStaging(retry: Bool) {
        if !retry { pending?.clear() }
        pending = nil
    }

    func discard() throws {
        let result = Self.rollback(entries)
        finishStaging(retry: result.retry)
        entries.removeAll()
        if !result.preserved.isEmpty { throw Self.warning(result.preserved) }
    }

    static func warning(_ files: [String]) -> AppError {
        .engine("Cleanup incomplete. Preserved or unable to verify:\n" + files.joined(separator: "\n"))
    }

    /// The same routine handles cancellation, late failure and replay after a crash.
    /// A present payload means this entry never published or was already reclaimed.
    static func rollback(_ entries: [Entry]) -> Recovery {
        var result = Recovery()
        for entry in entries.reversed() {
            do {
                let parent = try DirectoryHandle(entry.directory.path)
                guard parent.id == entry.parentID else { throw POSIXError(.ESTALE) }
                guard try parent.info(entry.stage) != nil else {
                    // Already reconciled or staging disappeared. Never infer ownership.
                    if try parent.info(entry.name) != nil { result.preserved.append(entry.output.path) }
                    continue
                }
                let (_, staging) = try entry.open()
                let privatePath = entry.directory.appendingPathComponent(entry.stage).appendingPathComponent("payload")
                var reclaimed = false
                if try staging.info("payload") == nil, try parent.info(entry.name) != nil {
                    guard (try? OutputIdentity.read(entry.name, in: parent)) == entry.identity else {
                        result.preserved.append(entry.output.path)
                        unlinkat(parent.fd, entry.stage, AT_REMOVEDIR)
                        continue
                    }
                    // A writer can race the comparison. Reclaim exclusively and verify
                    // AGAIN in the private slot. Never unlink a public filename.
                    try parent.move(entry.name, to: staging, as: "payload")
                    reclaimed = true
                }
                if try staging.info("payload") != nil {
                    guard (try? OutputIdentity.read("payload", in: staging)) == entry.identity else {
                        if reclaimed, (try? staging.move("payload", to: parent, as: entry.name)) != nil {
                            result.preserved.append(entry.output.path)
                            unlinkat(parent.fd, entry.stage, AT_REMOVEDIR)
                        } else {
                            result.preserved.append(privatePath.path)
                        }
                        continue
                    }
                    guard removefileat(staging.fd, "payload", nil, removefile_flags_t(REMOVEFILE_RECURSIVE)) == 0
                    else { throw fileError() }
                }
                guard unlinkat(parent.fd, entry.stage, AT_REMOVEDIR) == 0 else { throw fileError() }
            } catch {
                result.preserved.append(entry.output.path)
                result.retry = true
            }
        }
        return result
    }
}
