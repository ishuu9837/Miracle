import Foundation
import Darwin

/// A staging receipt can authorize cleanup inside a verified private directory
/// only. It never contains a final filename. An open exclusive lock means live.
final class StagingLog {
    struct Slot: Codable {
        let directory: URL
        let parent: NodeID
        let name: String
        let id: NodeID
    }

    private struct Record: Codable {
        let slot: Slot
        let verified: OutputIdentity?
    }

    private let journal: CommitJournal
    private let name: String
    private let handle: FileHandle

    init(root: URL) throws {
        journal = try CommitJournal(root: root, lock: false)
        name = UUID().uuidString + ".pending"
        let fd = openat(journal.directory.fd, name, O_WRONLY | O_EXLOCK | O_CREAT | O_EXCL | O_CLOEXEC, 0o600)
        guard fd >= 0 else { throw fileError() }
        handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
    }

    func record(_ slot: Slot, verified: OutputIdentity? = nil) throws {
        var bytes = try JSONEncoder().encode(Record(slot: slot, verified: verified))
        bytes.append(10)
        try handle.write(contentsOf: bytes)
        try handle.synchronize()
    }

    func clear() { try? journal.clear(name) }

    static func cleanup(_ data: Data) throws -> BatchCommit.Recovery {
        var records = [String: Record]()
        for line in data.split(separator: 10) {
            let record = try JSONDecoder().decode(Record.self, from: line)
            let slot = record.slot
            guard slot.directory.isFileURL, slot.directory.path.hasPrefix("/"),
                  slot.name.hasPrefix(".miracle-"), UUID(uuidString: String(slot.name.dropFirst(9))) != nil,
                  slot.parent.device == slot.id.device else { throw POSIXError(.EINVAL) }
            records[slot.name] = record
        }
        var result = BatchCommit.Recovery()
        for record in records.values {
            let slot = record.slot
            let path = slot.directory.appendingPathComponent(slot.name).path
            do {
                let parent = try DirectoryHandle(slot.directory.path)
                guard parent.id == slot.parent else { throw POSIXError(.ESTALE) }
                guard let stat = try parent.info(slot.name) else { continue }
                guard stat.st_uid == geteuid(), stat.st_mode & 0o077 == 0, NodeID(stat) == slot.id else {
                    result.preserved.append(path)
                    continue
                }
                let dir = try DirectoryHandle(slot.name, in: parent.fd)
                guard dir.id == slot.id else { throw POSIXError(.ESTALE) }
                if try dir.info("payload") != nil {
                    guard let identity = record.verified,
                          (try? OutputIdentity.read("payload", in: dir)) == identity else {
                        result.preserved.append(path + "/payload")
                        continue
                    }
                    guard removefileat(dir.fd, "payload", nil, removefile_flags_t(REMOVEFILE_RECURSIVE)) == 0
                    else { throw fileError() }
                }
                guard unlinkat(parent.fd, slot.name, AT_REMOVEDIR) == 0 else { throw fileError() }
            } catch {
                result.preserved.append(path)
                result.retry = true
            }
        }
        return result
    }
}
