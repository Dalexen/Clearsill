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

    /// The chart colour of each group, or of each item when there is one group.
    /// Set when a scan ends, so that nothing changes colour as items are removed.
    private(set) var slots: [String: Int] = [:]
    /// When the last successful removal happened, and the colours it involved.
    private(set) var celebration: (date: Date, slots: [Int])?

    /// Which findings are selected when a scan ends.
    enum Suggestion { case nothing, safeItems, everything }

    private let suggestion: Suggestion
    private let search: @Sendable () async -> [ScanGroup]

    init(source: String, suggestion: Suggestion = .nothing, search: @escaping @Sendable () async -> [ScanGroup]) {
        self.source = source
        self.suggestion = suggestion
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
        let suggested = groups.flatMap(\.items).filter {
            suggestion == .everything || (suggestion == .safeItems && $0.risk == .safe)
        }
        selection = Set(suggested.map(\.path))
        assignSlots()
        phase = .ready
    }

    private func assignSlots() {
        let fixed = CleanupTarget.Category.allCases.map(\.rawValue)
        let kinds = ProjectFolder.allCases.map(\.rawValue)
        // Categories always have the same colour. Other lists are coloured in order of size.
        let order: [String] = if groups.allSatisfy({ fixed.contains($0.id) }) {
            fixed
        } else if groups.allSatisfy({ kinds.contains($0.id) }) {
            kinds
        } else {
            groups.count == 1 ? groups[0].items.map(\.id) : groups.map(\.id)
        }
        slots = Dictionary(uniqueKeysWithValues: order.prefix(Theme.seriesCount).enumerated().map { ($1, $0) })
    }

    func slot(group: ScanGroup) -> Int? { slots[group.id] }
    func slot(item: ScanItem, in group: ScanGroup) -> Int? { slots[item.id] ?? slots[group.id] }

    /// Parts of the summary chart. The selected part of each colour is solid, and
    /// the rest is faint, so the chart answers “how much of this will go?”.
    var segments: [DotSegment] {
        guard size > 0 else { return [] }
        let parts: [(id: String, items: [ScanItem])] = groups.count == 1
            ? groups[0].items.map { ($0.id, [$0]) } : groups.map { ($0.id, $0.items) }
        func segment(_ id: String, _ bytes: Int64, slot: Int?, isSelected: Bool) -> DotSegment {
            DotSegment(id: id + (isSelected ? "+" : "-"), color: Theme.color(slot),
                       fraction: Double(bytes) / Double(size), opacity: isSelected ? 1 : 0.3)
        }
        var result: [DotSegment] = []
        var rest: (selected: Int64, other: Int64) = (0, 0)
        for part in parts {
            let total = part.items.reduce(0) { $0 + $1.size }
            let chosen = part.items.reduce(0) { selection.contains($1.path) ? $0 + $1.size : $0 }
            if let slot = slots[part.id] {
                result.append(segment(part.id, chosen, slot: slot, isSelected: true))
                result.append(segment(part.id, total - chosen, slot: slot, isSelected: false))
            } else {
                rest.selected += chosen
                rest.other += total - chosen
            }
        }
        result.append(segment("rest", rest.selected, slot: nil, isSelected: true))
        result.append(segment("rest", rest.other, slot: nil, isSelected: false))
        return result.filter { $0.fraction > 0 }
    }

    func removeSelection() async {
        guard !isBusy, !selection.isEmpty else { return }
        phase = .removing
        let items = groups.flatMap(\.items).filter { selection.contains($0.path) }
        let result = await Cleaner(exclusions: Preference.exclusions).remove(items, source: source)
        let removed = Set(result.removed.map(\.originalPath))
        if !removed.isEmpty {
            let used = groups.flatMap { group in
                group.items.filter { removed.contains($0.path) }.compactMap { slot(item: $0, in: group) }
            }
            celebration = (.now, Set(used).sorted())
        }
        withAnimation(.smooth(duration: 0.5)) {
            drop(removed)
            report = result
            phase = .ready
        }
    }

    /// Puts back the items of the last removal.
    func undo() async {
        guard let id = report?.recordID else { return }
        _ = try? await History().restore(id)
        report = nil
        await scan()
    }

    func dismissReport() { withAnimation(.smooth(duration: 0.3)) { report = nil } }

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
