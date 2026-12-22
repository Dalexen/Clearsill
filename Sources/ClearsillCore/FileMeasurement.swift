// SPDX-License-Identifier: GPL-3.0-only
// Part of Clearsill.

import Darwin
import Foundation

/// Identifies the exact file seen by a scan.
///
/// The cleaner compares this with the file on disk immediately before removing
/// it. If something else now sits at the same path, the item is refused. The idea
/// comes from the identity checks in PureMac's duplicate finder (MIT).
public struct FileIdentity: Hashable, Sendable, Codable {
    public let device: Int32
    public let inode: UInt64
    /// Size in bytes as recorded by the file system.
    public let length: Int64
    /// Modification time in nanoseconds since 1970.
    public let modified: Int64
    public let isDirectory: Bool
    public let isSymbolicLink: Bool
    /// Whether the content lives only in iCloud or another file provider.
    /// Reading such a file would download it.
    public let isCloudPlaceholder: Bool
    public let linkCount: UInt16

    /// Reads the identity without following a symbolic link at `path`.
    public init?(path: String) {
        var info = stat()
        guard lstat(path, &info) == 0 else { return nil }
        self.init(info)
    }

    init(_ info: stat) {
        device = info.st_dev
        inode = info.st_ino
        length = info.st_size
        modified = Int64(info.st_mtimespec.tv_sec) * 1_000_000_000 + Int64(info.st_mtimespec.tv_nsec)
        isDirectory = info.st_mode & S_IFMT == S_IFDIR
        isSymbolicLink = info.st_mode & S_IFMT == S_IFLNK
        isCloudPlaceholder = info.st_flags & UInt32(SF_DATALESS) != 0
        linkCount = info.st_nlink
    }

    public var modificationDate: Date { Date(timeIntervalSince1970: Double(modified) / 1_000_000_000) }

    /// Whether both values describe the same file. Folder contents may change
    /// between a scan and a clean, so only files are compared by size and date.
    public func isSameItem(as other: FileIdentity) -> Bool {
        guard device == other.device, inode == other.inode, isDirectory == other.isDirectory else { return false }
        return isDirectory || (length == other.length && modified == other.modified)
    }
}

/// One entry reported by ``FileWalker``.
public struct WalkedFile {
    public let path: String
    public let name: String
    /// Depth below the starting folder; its direct children are 1.
    public let depth: Int
    public let identity: FileIdentity
    /// Space the file occupies on disk.
    public let allocatedSize: Int64
}

/// What to do after visiting an entry.
public enum WalkDecision { case proceed, skipDescendants, stop }

/// A fast folder walk built on `fts(3)`.
///
/// It never follows symbolic links and never crosses into another volume.
public enum FileWalker {
    /// Visits everything below `root`, parents before their contents.
    public static func walk(_ root: String, visit: (WalkedFile) -> WalkDecision) {
        guard let start = strdup(root) else { return }
        defer { free(start) }
        var arguments: [UnsafeMutablePointer<CChar>?] = [start, nil]
        guard let stream = fts_open(&arguments, FTS_PHYSICAL | FTS_NOCHDIR | FTS_XDEV, nil) else { return }
        defer { fts_close(stream) }

        while let entry = fts_read(stream) {
            let kind = Int32(entry.pointee.fts_info)
            // Skip the second visit to a folder, and anything that could not be read.
            guard kind == FTS_D || kind == FTS_F || kind == FTS_SL || kind == FTS_SLNONE || kind == FTS_DEFAULT,
                  let info = entry.pointee.fts_statp?.pointee else { continue }
            let path = String(cString: entry.pointee.fts_path)
            let file = WalkedFile(
                path: path,
                name: (path as NSString).lastPathComponent,
                depth: Int(entry.pointee.fts_level),
                identity: FileIdentity(info),
                allocatedSize: Int64(info.st_blocks) * 512
            )
            switch visit(file) {
            case .proceed: break
            case .skipDescendants: fts_set(stream, entry, FTS_SKIP)
            case .stop: return
            }
        }
    }

    /// Space used on disk by a file, or by a folder and everything in it.
    ///
    /// Hard-linked files are counted once. Files cloned by APFS are counted in
    /// full, so the space actually freed can be lower than the size shown.
    public static func size(of path: String) -> Int64 {
        var total: Int64 = 0
        var linked = Set<UInt64>()
        walk(path) { file in
            if !file.identity.isDirectory, file.identity.linkCount > 1,
               !linked.insert(file.identity.inode).inserted { return .proceed }
            total += file.allocatedSize
            return Task.isCancelled ? .stop : .proceed
        }
        return total
    }
}

extension Collection where Element: Sendable {
    /// Transforms elements in parallel, keeping their order.
    ///
    /// The number of simultaneous jobs is capped so that a scan does not flood
    /// the disk or starve other apps.
    func concurrentMap<Output: Sendable>(
        limit: Int = Swift.max(2, ProcessInfo.processInfo.activeProcessorCount / 2),
        _ transform: @escaping @Sendable (Element) async -> Output
    ) async -> [Output] {
        await withTaskGroup(of: (Int, Output).self) { group in
            var results = [Output?](repeating: nil, count: count)
            var pending = Array(self).enumerated().makeIterator()
            for _ in 0..<limit {
                guard let (index, element) = pending.next() else { break }
                group.addTask { (index, await transform(element)) }
            }
            while let (index, output) = await group.next() {
                results[index] = output
                if let (next, element) = pending.next() {
                    group.addTask { (next, await transform(element)) }
                }
            }
            return results.compactMap { $0 }
        }
    }
}
