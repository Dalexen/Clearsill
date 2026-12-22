// SPDX-License-Identifier: GPL-3.0-only
// Part of Clearsill.

import AppKit

/// An item that stayed in place, and why.
public struct RemovalFailure: Identifiable, Hashable, Sendable {
    public let path: String
    public let reason: String
    public var id: String { path }
}

/// The outcome of a clean.
public struct RemovalReport: Sendable {
    public var removed: [RemovedItem] = []
    public var failures: [RemovalFailure] = []
    public var recordID: RemovalRecord.ID?
    public var size: Int64 { removed.reduce(0) { $0 + $1.size } }
}

/// The only part of Clearsill that removes files.
///
/// Everything goes to the Trash. Immediately before each move, the cleaner checks
/// that the path is still allowed, that it still holds the item that was scanned,
/// and that no app using it is open.
public actor Cleaner {
    /// Moves a file to the Trash and returns its new location.
    public typealias TrashOperation = @Sendable (URL) throws -> URL

    private let policy: SafetyPolicy
    private let history: History
    private let locations: Locations
    private let trash: TrashOperation
    private let runningAppName: @Sendable (String) -> String?

    /// - Parameters:
    ///   - trash: Replaced in tests. By default the system moves the item.
    ///   - runningAppName: The name of the running app with a bundle identifier.
    public init(locations: Locations = .current, exclusions: [String] = [], history: History? = nil,
                trash: TrashOperation? = nil, runningAppName: (@Sendable (String) -> String?)? = nil) {
        self.locations = locations
        policy = SafetyPolicy(locations: locations, exclusions: exclusions)
        self.history = history ?? History(locations: locations)
        self.trash = trash ?? (locations.isSandboxed ? Self.sandboxTrash(locations.trash) : Self.systemTrash)
        self.runningAppName = runningAppName ?? { id in
            NSRunningApplication.runningApplications(withBundleIdentifier: id).first.map { $0.localizedName ?? id }
        }
    }

    /// Moves items to the Trash and records them in the history.
    public func remove(_ items: [ScanItem], source: String) async -> RemovalReport {
        var report = RemovalReport()
        for item in items {
            do {
                report.removed.append(try remove(item))
            } catch {
                report.failures.append(RemovalFailure(path: item.path, reason: error.localizedDescription))
            }
        }
        await record(&report, source: source)
        return report
    }

    /// Moves duplicate copies to the Trash, keeping at least one per group.
    ///
    /// A copy goes only if another copy that stays is still identical to it, which
    /// is established by reading both files again.
    public func removeDuplicates(_ selected: Set<String>, from groups: [DuplicateGroup]) async -> RemovalReport {
        var report = RemovalReport()
        for group in groups {
            let keeper = group.files.first { !selected.contains($0.path) }
            let isKeeperIntact = keeper.map { FileFinder.digest(of: $0.path) == group.id } ?? false
            for item in group.files where selected.contains(item.path) {
                do {
                    guard isKeeperIntact else { throw RemovalRefusal.lastCopy }
                    guard FileFinder.digest(of: item.path) == group.id else { throw RemovalRefusal.changed }
                    report.removed.append(try remove(item))
                } catch {
                    report.failures.append(RemovalFailure(path: item.path, reason: error.localizedDescription))
                }
            }
        }
        await record(&report, source: "Duplicates")
        return report
    }

    private func remove(_ item: ScanItem) throws(RemovalRefusal) -> RemovedItem {
        if let name = item.owners.lazy.compactMap({ self.runningAppName($0) }).first { throw .appRunning(name) }
        try policy.check(path: item.path, scope: item.scope)
        guard let identity = FileIdentity(path: item.path) else { throw .missing }
        guard identity.isSameItem(as: item.identity) else { throw .changed }
        do {
            let destination = try trash(item.url)
            return RemovedItem(originalPath: item.path, trashPath: destination.path, size: item.size)
        } catch { throw .failed(error.localizedDescription) }
    }

    private func record(_ report: inout RemovalReport, source: String) async {
        guard !report.removed.isEmpty else { return }
        let record = RemovalRecord(id: UUID(), date: .now, source: source, items: report.removed)
        // The files are safely in the Trash even if the history cannot be written.
        if (try? await history.add(record)) != nil { report.recordID = record.id }
    }

    // MARK: Trash

    private static let systemTrash: TrashOperation = { url in
        var destination: NSURL?
        try FileManager.default.trashItem(at: url, resultingItemURL: &destination)
        guard let destination = destination as URL? else { throw CocoaError(.fileWriteUnknown) }
        return destination
    }

    /// Stands in for the system Trash when working in a stand-in home folder.
    private static func sandboxTrash(_ folder: URL) -> TrashOperation {
        { url in
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let destination = folder.appending(path: "\(UUID().uuidString.prefix(8))-\(url.lastPathComponent)")
            try FileManager.default.moveItem(at: url, to: destination)
            return destination
        }
    }
}
