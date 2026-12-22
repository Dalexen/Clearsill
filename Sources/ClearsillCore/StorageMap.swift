// SPDX-License-Identifier: GPL-3.0-only
// Part of Clearsill.

import Foundation

/// A file or folder shown in the storage map.
public struct StorageEntry: Identifiable, Hashable, Sendable {
    public let path: String
    public let name: String
    public let size: Int64
    public let isFolder: Bool

    public var id: String { path }
}

/// Capacity of the volume that holds the home folder.
public struct VolumeSpace: Hashable, Sendable {
    public let total: Int64
    /// Space available now, including what macOS would free on demand.
    public let available: Int64
    public var used: Int64 { max(0, total - available) }

    public static func current(for locations: Locations = .current) -> VolumeSpace? {
        // A stand-in home folder gets a small made-up disk, so that its files show in
        // the chart, and so that screenshots do not
        // reveal anything about the Mac they were taken on.
        if locations.isSandboxed { return VolumeSpace(total: 2_000_000_000, available: 780_000_000) }
        let keys: Set<URLResourceKey> = [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey]
        guard let values = try? locations.home.resourceValues(forKeys: keys),
              let total = values.volumeTotalCapacity,
              let available = values.volumeAvailableCapacityForImportantUsage else { return nil }
        return VolumeSpace(total: Int64(total), available: available)
    }
}

/// Measures the contents of folders for the storage map.
public enum StorageMap {
    /// The contents of a folder, largest first. Symbolic links are left out.
    public static func contents(of folder: String) async -> [StorageEntry] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []
        return await names.concurrentMap { name -> StorageEntry? in
            let path = (folder as NSString).appendingPathComponent(name)
            guard let identity = FileIdentity(path: path), !identity.isSymbolicLink else { return nil }
            let size = FileWalker.size(of: path)
            return size > 0 ? StorageEntry(path: path, name: name, size: size, isFolder: identity.isDirectory) : nil
        }.compactMap { $0 }.sorted { $0.size > $1.size }
    }
}
