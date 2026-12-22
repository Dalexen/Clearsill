// SPDX-License-Identifier: GPL-3.0-only
// Part of Clearsill.

import ClearsillCore
import SwiftUI

/// Runs a scan, tracks what the user has selected, and removes it.
///
/// Junk, Project Builds, Leftovers and Large Files share this model.
@MainActor @Observable
final class ReviewModel {
    enum Phase { case idle, scanning, ready, removing }

    let source: String
    private(set) var phase = Phase.idle
    private(set) var groups: [ScanGroup] = []
    private(set) var report: RemovalReport?
    /// Paths of the selected items.
    var selection: Set<String> = [] { didSet { updateSelectedSize() } }
    private(set) var selectedSize: Int64 = 0

    private let selectsSafeItems: Bool
    private let search: @Sendable () async -> [ScanGroup]

    init(source: String, selectsSafeItems: Bool = false, search: @escaping @Sendable () async -> [ScanGroup]) {
        self.source = source
        self.selectsSafeItems = selectsSafeItems
        self.search = search
    }

    var size: Int64 { groups.reduce(0) { $0 + $1.size } }
    var isBusy: Bool { phase == .scanning || phase == .removing }

    func scanIfNeeded() async { if phase == .idle { await scan() } }

    func scan() async {
        guard !isBusy else { return }
        phase = .scanning
        report = nil
        let search = search
        groups = await Task.detached(priority: .userInitiated) { await search() }.value
        selection = selectsSafeItems ? Set(groups.flatMap(\.items).filter { $0.risk == .safe }.map(\.path)) : []
        phase = .ready
    }

    func removeSelection() async {
        guard !isBusy, !selection.isEmpty else { return }
        phase = .removing
        let items = groups.flatMap(\.items).filter { selection.contains($0.path) }
        let result = await Cleaner(exclusions: Preference.exclusions).remove(items, source: source)
        drop(Set(result.removed.map(\.originalPath)))
        report = result
        phase = .ready
    }

    /// Puts back the items of the last removal.
    func undo() async {
        guard let id = report?.recordID else { return }
        _ = try? await History().restore(id)
        report = nil
        await scan()
    }

    func dismissReport() { report = nil }

    func exclude(_ path: String) {
        Preference.exclusions.append(path)
        drop([path])
    }

    private func drop(_ paths: Set<String>) {
        groups = groups.compactMap { group in
            let items = group.items.filter { !paths.contains($0.path) }
            return items.isEmpty ? nil : ScanGroup(id: group.id, title: group.title, detail: group.detail,
                                                   symbol: group.symbol, items: items)
        }
        selection.subtract(paths)
    }

    private func updateSelectedSize() {
        selectedSize = groups.reduce(0) { total, group in
            group.items.reduce(total) { selection.contains($1.path) ? $0 + $1.size : $0 }
        }
    }
}
