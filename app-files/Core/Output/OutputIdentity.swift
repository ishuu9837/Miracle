import Foundation
import CryptoKit
import Darwin

func fileError() -> POSIXError {
    POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
}

struct NodeID: Codable, Equatable {
    let device: Int32
    let inode: UInt64
    let born: Int
    let nanos: Int

    init(_ s: stat) {
        device = s.st_dev
        inode = s.st_ino
        born = s.st_birthtimespec.tv_sec
        nanos = s.st_birthtimespec.tv_nsec
    }
}

/// All final-name operations use directory descriptors. Never follow a replacement link.
final class DirectoryHandle {
    let fd: Int32
    let id: NodeID

    init(_ path: String, in parent: Int32 = AT_FDCWD) throws {
        let f = openat(parent, path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard f >= 0 else { throw fileError() }
        var info = stat()
        guard fstat(f, &info) == 0 else {
            let e = fileError()
            close(f)
            throw e
        }
        fd = f
        id = NodeID(info)
    }

    deinit { close(fd) }

    func info(_ name: String) throws -> stat? {
        var result = stat()
        if fstatat(fd, name, &result, AT_SYMLINK_NOFOLLOW) == 0 { return result }
        if errno == ENOENT { return nil }
        throw fileError()
    }

    func move(_ name: String, to other: DirectoryHandle, as target: String) throws {
        guard renameatx_np(fd, name, other.fd, target, UInt32(RENAME_EXCL)) == 0 else {
            throw fileError()
        }
    }
}

struct OutputIdentity: Codable, Equatable {
    let node: NodeID
    let bytes: Int64
    let digest: Data

    /// Hash a regular file or an ordered tree of package members. Ignore access times.
    /// Reconciliation must finish even if the calling task is already cancelled.
    static func read(_ name: String, in parent: DirectoryHandle, cancellable: Bool = false) throws -> Self {
        guard let first = try parent.info(name) else { throw POSIXError(.ENOENT) }
        var hash = SHA256()
        var size: Int64 = 0
        switch first.st_mode & S_IFMT {
        case S_IFREG:
            guard first.st_nlink == 1 else { throw POSIXError(.EMLINK) }
            let fd = openat(parent.fd, name, O_RDONLY | O_CLOEXEC | O_NONBLOCK | O_NOFOLLOW)
            guard fd >= 0 else { throw fileError() }
            let file = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
            defer { try? file.close() }
            var actual = stat()
            guard fstat(fd, &actual) == 0, NodeID(actual) == NodeID(first) else { throw POSIXError(.ESTALE) }
            while let block = try file.read(upToCount: 1 << 20), !block.isEmpty {
                if cancellable { try Task.checkCancellation() }
                hash.update(data: block)
                size += Int64(block.count)
            }
            guard size == first.st_size else { throw POSIXError(.EIO) }
        case S_IFDIR:
            let directory = try DirectoryHandle(name, in: parent.fd)
            guard directory.id == NodeID(first) else { throw POSIXError(.ESTALE) }
            let duplicate = dup(directory.fd)
            guard duplicate >= 0 else { throw fileError() }
            guard let stream = fdopendir(duplicate) else {
                close(duplicate)
                throw POSIXError(.EIO)
            }
            defer { closedir(stream) }
            var names = [String]()
            while true {
                errno = 0
                guard let entry = readdir(stream) else {
                    if errno != 0 { throw fileError() }
                    break
                }
                let child = withUnsafePointer(to: &entry.pointee.d_name) {
                    String(validatingCString: UnsafeRawPointer($0).assumingMemoryBound(to: CChar.self))
                }
                guard let child else { throw POSIXError(.EINVAL) }
                if child != ".", child != ".." { names.append(child) }
            }
            let encoder = JSONEncoder()
            encoder.outputFormatting = .sortedKeys
            for child in names.sorted() {
                if cancellable { try Task.checkCancellation() }
                let item = try read(child, in: directory, cancellable: cancellable)
                hash.update(data: Data(child.utf8))
                hash.update(data: Data([0]))
                hash.update(data: try encoder.encode(item))
                size += item.bytes
            }
        default:
            throw POSIXError(.EINVAL)
        }
        guard let last = try parent.info(name), NodeID(first) == NodeID(last),
              first.st_size == last.st_size, first.st_mtimespec.tv_sec == last.st_mtimespec.tv_sec,
              first.st_mtimespec.tv_nsec == last.st_mtimespec.tv_nsec else { throw POSIXError(.ESTALE) }
        return Self(node: NodeID(last), bytes: size, digest: Data(hash.finalize()))
    }
}
