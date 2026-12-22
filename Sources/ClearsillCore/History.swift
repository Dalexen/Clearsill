// SPDX-License-Identifier: GPL-3.0-only
// Part of Clearsill.
//
// A record of each clean with a way to put items back is a feature of Dusty (MIT),
// Lunarion31/Sweep (GPL-3.0) and Mac Sai (BSD 3-Clause). The code is Clearsill's own.

import Foundation

/// One item that was moved to the Trash.
public struct RemovedItem: Codable, Hashable, Sendable, Identifiable {
    public let originalPath: String
    /// Where macOS put it. Names can change to avoid a clash in the Trash.
    public let trashPath: String
    public let size: Int64

    public var id: String { trashPath }
    public var name: String { (originalPath as NSString).lastPathComponent }
}

/// Items removed together.
public struct RemovalRecord: Codable, Hashable, Sendable, Identifiable {
    public let id: UUID
    public let date: Date
    /// The tool that removed them, such as “Junk”.
    public let source: String
    public var items: [RemovedItem]

    public var size: Int64 { items.reduce(0) { $0 + $1.size } }
}

/// Stores removals in a readable JSON file, and puts items back.
public actor History {
    private let locations: Locations
    private var file: URL { locations.support.appending(path: "history.json") }
    private static let limit = 200

    public init(locations: Locations = .current) { self.locations = locations }

    /// Past removals, newest first.
    public func records() -> [RemovalRecord] {
        guard let data = try? Data(contentsOf: file) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([RemovalRecord].self, from: data)) ?? []
    }

    func add(_ record: RemovalRecord) throws {
        try save([record] + records())
    }

    private func save(_ records: [RemovalRecord]) throws {
        try FileManager.default.createDirectory(at: locations.support, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try encoder.encode(Array(records.prefix(Self.limit))).write(to: file, options: .atomic)
    }

    /// Moves a record's items back to where they were.
    ///
    /// Never overwrites: if something new exists at the original place, the item
    /// stays in the Trash and is returned.
    @discardableResult
    public func restore(_ id: RemovalRecord.ID) throws -> [RemovedItem] {
        var records = self.records()
        guard let index = records.firstIndex(where: { $0.id == id }) else { return [] }
        let remaining = records[index].items.filter { !restore($0) }
        if remaining.isEmpty { records.remove(at: index) } else { records[index].items = remaining }
        try save(records)
        return remaining
    }

    private func restore(_ item: RemovedItem) -> Bool {
        let original = URL(filePath: item.originalPath)
        // The history file could have been edited, so confine both ends of the move.
        guard PathRules.isStrictlyInside(item.trashPath, locations.trash.path),
              !item.trashPath.contains("/../"), !item.originalPath.contains("/../"),
              ([locations.home] + locations.applicationFolders).contains(where: {
                  PathRules.isStrictlyInside(item.originalPath, $0.path)
              }),
              FileIdentity(path: item.originalPath) == nil else { return false }
        do {
            try FileManager.default.createDirectory(at: original.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            try FileManager.default.moveItem(at: URL(filePath: item.trashPath), to: original)
            return true
        } catch { return false }
    }
}
