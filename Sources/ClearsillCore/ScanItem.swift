// SPDX-License-Identifier: GPL-3.0-only
// Part of Clearsill.

import Foundation

/// How carefully an item should be looked at before it is removed.
///
/// The three-step scale follows Dusty's cleanup levels (MIT) and the risk grades
/// described in MacBroom's README.
public enum Risk: Int, Sendable, Codable, Comparable {
    /// Rebuilt automatically by the app that owns it. Selected by default.
    case safe
    /// Can be recreated, at the cost of a download or a rebuild.
    case review
    /// May be the only copy. Never selected by default.
    case personal

    public static func < (left: Risk, right: Risk) -> Bool { left.rawValue < right.rawValue }

    public var label: String {
        switch self {
        case .safe: "Safe"
        case .review: "Review"
        case .personal: "Personal"
        }
    }
}

/// The rule that lets an item be removed.
///
/// An item carries its scope from the scan to the cleaner, and
/// ``SafetyPolicy`` checks the path against it again at the moment of removal.
public enum RemovalScope: Hashable, Sendable {
    /// The path must match a pattern in ``CleanupCatalog`` for this target.
    case catalog(targetID: String)
    /// The path must still be a generated folder of a recognised project.
    case projectArtifact
    /// The path must be an ordinary file of the user's, outside `~/Library`.
    case userFile
    /// The path must be an app in an applications folder.
    case application
    /// The path must be a Library item whose name belongs to this app.
    case applicationData(bundleID: String?, appName: String?)
    /// The path must be a property list directly in `~/Library/LaunchAgents`.
    case launchAgent
}

/// Something a scan found that the user can choose to remove.
public struct ScanItem: Identifiable, Hashable, Sendable {
    public let path: String
    public let name: String
    /// Why the item is listed, in words the user can judge.
    public let note: String
    /// Space used on disk, in bytes.
    public let size: Int64
    public let risk: Risk
    public let scope: RemovalScope
    public let identity: FileIdentity
    /// Bundle identifiers of apps that must not be running during removal.
    public let owners: [String]

    public var id: String { path }
    public var url: URL { URL(filePath: path) }

    /// Creates an item, or returns nil if nothing exists at `path`.
    public init?(path: String, name: String? = nil, note: String, size: Int64? = nil,
                 risk: Risk, scope: RemovalScope, owners: [String] = []) {
        guard let identity = FileIdentity(path: path) else { return nil }
        self.path = path
        self.name = name ?? (path as NSString).lastPathComponent
        self.note = note
        self.size = size ?? FileWalker.size(of: path)
        self.risk = risk
        self.scope = scope
        self.identity = identity
        self.owners = owners
    }
}

/// A titled set of related items.
public struct ScanGroup: Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let detail: String
    /// SF Symbols name.
    public let symbol: String
    public let items: [ScanItem]
    public let size: Int64

    public init(id: String, title: String, detail: String, symbol: String, items: [ScanItem]) {
        self.id = id
        self.title = title
        self.detail = detail
        self.symbol = symbol
        self.items = items.sorted { $0.size > $1.size }
        size = items.reduce(0) { $0 + $1.size }
    }
}

extension Int64 {
    /// The value as a file size, such as “1.2 GB”.
    public var byteText: String { formatted(.byteCount(style: .file)) }
}
