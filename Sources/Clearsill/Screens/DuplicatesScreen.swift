// SPDX-License-Identifier: GPL-3.0-only
// Part of Clearsill.

import ClearsillCore
import SwiftUI

/// Finds identical files in a folder the user chooses.
struct DuplicatesScreen: View {
    @State private var folder = Locations.current.home.appending(path: "Downloads")
    @State private var groups: [DuplicateGroup]?
    @State private var selection: Set<String> = []
    @State private var report: RemovalReport?
    @State private var celebration: (date: Date, slots: [Int])?
    @State private var isBusy = false
    @State private var isChoosing = false

    var body: some View {
        Group {
            if isBusy, groups == nil {
                DotLoader(title: "Comparing files…")
            } else if let groups, !groups.isEmpty {
                DuplicateList(groups: groups, selection: $selection)
            } else {
                ContentUnavailableView {
                    Label(groups == nil ? "Find Duplicates" : "No Duplicates Found", systemImage: "square.on.square")
                } description: {
                    Text("Files of 1 MB or more in “\(folder.lastPathComponent)” are compared by content. One copy is always kept.")
                } actions: {
                    Button("Search “\(folder.lastPathComponent)”") { Task { await search() } }.buttonStyle(InkButtonStyle())
                    Button("Choose Another Folder…") { isChoosing = true }.buttonStyle(OutlineButtonStyle())
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            FloatingControls {
                if let report {
                    ReportBanner(report: report, undo: { Task { await undo() } }, dismiss: { self.report = nil })
                }
                if let groups, !groups.isEmpty {
                    RemovalBar(count: selection.count, size: selectedSize(in: groups), isBusy: isBusy) {
                        Task { await remove() }
                    }
                }
            }
        }
        .celebrates(celebration)
        .toolbar {
            Button("Choose Folder", systemImage: "folder") { isChoosing = true }.disabled(isBusy)
        }
        .fileImporter(isPresented: $isChoosing, allowedContentTypes: [.folder]) { result in
            guard case .success(let url) = result else { return }
            folder = url
            Task { await search() }
        }
    }

    private func selectedSize(in groups: [DuplicateGroup]) -> Int64 {
        groups.flatMap(\.files).reduce(0) { selection.contains($1.path) ? $0 + $1.size : $0 }
    }

    private func search() async {
        isBusy = true
        groups = nil
        report = nil
        let folder = folder
        let found = await Task.detached {
            await FileFinder(exclusions: Preference.exclusions).duplicates(in: folder)
        }.value
        groups = found
        // Suggest keeping the oldest copy, which is most often the original.
        selection = Set(found.flatMap { $0.files.dropFirst().map(\.path) })
        isBusy = false
    }

    private func remove() async {
        guard let current = groups else { return }
        isBusy = true
        let result = await Cleaner(exclusions: Preference.exclusions).removeDuplicates(selection, from: current)
        await search()
        if !result.removed.isEmpty { celebration = (.now, Array(0..<min(current.count, Theme.seriesCount))) }
        withAnimation(.smooth) { report = result }
    }

    private func undo() async {
        if let id = report?.recordID { _ = try? await History().restore(id) }
        await search()
    }
}

/// Identical files, one panel for each set. A set's colour marks it in the chart.
struct DuplicateList: View {
    let groups: [DuplicateGroup]
    @Binding var selection: Set<String>
    @State private var limit = 30
    @State private var hovered: String?

    var body: some View {
        let total = groups.reduce(0) { $0 + $1.reclaimable }
        ScreenColumn {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .lastTextBaseline) {
                    SizeText(bytes: total)
                    Text("in extra copies").font(.title3).foregroundStyle(.secondary)
                }
                DotField(segments: segments(of: total), rows: 7, highlight: hovered)
            }
            .card(padding: 22)
            .entrance()
            ForEach(Array(groups.prefix(limit).enumerated()), id: \.element.id) { index, group in
                panel(group, slot: index < Theme.seriesCount ? index : nil)
                    .onHover { hovered = $0 && index < Theme.seriesCount ? "\(index)" : nil }
                    .entrance(index + 1)
            }
            if groups.count > limit {
                Button("Show More of \(counted(groups.count, "set"))") { withAnimation(.smooth) { limit += 30 } }.buttonStyle(OutlineButtonStyle())
            }
        }
    }

    private func segments(of total: Int64) -> [DotSegment] {
        guard total > 0 else { return [] }
        let shown = groups.prefix(Theme.seriesCount).enumerated().map { index, group in
            DotSegment(id: "\(index)", color: Theme.color(index), fraction: Double(group.reclaimable) / Double(total))
        }
        let rest = groups.dropFirst(Theme.seriesCount).reduce(0) { $0 + $1.reclaimable }
        return shown + [DotSegment(id: "rest", color: Theme.neutralDot, fraction: Double(rest) / Double(total))]
    }

    private func panel(_ group: DuplicateGroup, slot: Int?) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Circle().fill(Theme.color(slot)).frame(width: 10, height: 10)
                Text("\(counted(group.files.count, "copy")) of \(group.files[0].name)").font(.headline).lineLimit(1)
                Spacer()
                Text("Frees \(group.reclaimable.byteText)").monospacedDigit().foregroundStyle(.secondary)
            }
            .padding(.bottom, 10)
            ForEach(group.files) { file in
                Divider().overlay(Theme.line)
                DuplicateRow(file: file, isSelected: Binding {
                    selection.contains(file.path)
                } set: { isOn in
                    if isOn { selection.insert(file.path) } else { selection.remove(file.path) }
                }, isLastCopy: !selection.contains(file.path)
                    && group.files.filter { !selection.contains($0.path) }.count == 1)
            }
        }
        .card()
    }
}

struct DuplicateRow: View {
    let file: ScanItem
    @Binding var isSelected: Bool
    /// The remaining copy of a group cannot be selected.
    let isLastCopy: Bool

    var body: some View {
        HStack(spacing: 10) {
            Toggle("Select \(file.name)", isOn: $isSelected).disabled(isLastCopy)
            VStack(alignment: .leading, spacing: 1) {
                Text(file.name).lineLimit(1)
                Text(Locations.current.abbreviate((file.path as NSString).deletingLastPathComponent))
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
            }
            Spacer()
            if isLastCopy { Text("Kept").font(.caption).foregroundStyle(.secondary) }
            Text(file.size.byteText).monospacedDigit().foregroundStyle(.secondary)
        }
        .padding(.vertical, 8)
        .hoverHighlight()
        .contextMenu { Button("Show in Finder") { reveal(file.path) } }
    }
}
