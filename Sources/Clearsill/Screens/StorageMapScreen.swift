// SPDX-License-Identifier: GPL-3.0-only
// Part of Clearsill.

import ClearsillCore
import SwiftUI

/// A map of a folder, where each area is proportional to the space it uses.
struct StorageMapScreen: View {
    @State private var trail = [Locations.current.home.path]
    @State private var entries: [StorageEntry]?
    /// Folders measured earlier, so that going back is instant.
    @State private var cache: [String: [StorageEntry]] = [:]

    var body: some View {
        VStack(spacing: 0) {
            TrailBar(trail: $trail, size: entries?.reduce(0) { $0 + $1.size })
            if let entries {
                if entries.isEmpty {
                    ContentUnavailableView("Nothing to Show", systemImage: "folder",
                                           description: Text("The folder is empty, or macOS did not allow access to it."))
                } else {
                    TreemapView(entries: entries) { trail.append($0.path) }.padding(12)
                }
            } else {
                ProgressView("Measuring…").frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .task(id: trail) { await load(trail[trail.count - 1]) }
        .toolbar {
            Button("Measure Again", systemImage: "arrow.clockwise") {
                cache = [:]
                Task { await load(trail[trail.count - 1]) }
            }
        }
    }

    private func load(_ folder: String) async {
        entries = cache[folder]
        guard entries == nil else { return }
        let measured = await StorageMap.contents(of: folder)
        // Leaving the folder cancels the measurement, which makes it incomplete.
        guard !Task.isCancelled else { return }
        cache[folder] = measured
        if trail.last == folder { entries = measured }
    }
}

struct TrailBar: View {
    @Binding var trail: [String]
    let size: Int64?

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Array(trail.enumerated()), id: \.element) { index, path in
                if index > 0 { Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.secondary) }
                Button(index == 0 ? "Home" : (path as NSString).lastPathComponent) {
                    trail = Array(trail.prefix(index + 1))
                }
                .buttonStyle(.plain)
                .fontWeight(index == trail.count - 1 ? .semibold : .regular)
                .lineLimit(1)
            }
            Spacer()
            if let size { Text(size.byteText).monospacedDigit().foregroundStyle(.secondary) }
            Button("Show in Finder", systemImage: "arrow.up.forward.square") { reveal(trail[trail.count - 1]) }
                .labelStyle(.iconOnly).buttonStyle(.plain)
        }
        .padding(.horizontal, 18).padding(.vertical, 10)
    }
}

struct TreemapView: View {
    let entries: [StorageEntry]
    let open: (StorageEntry) -> Void
    /// Beyond this many, the remaining areas would be too small to see.
    private static let limit = 60

    var body: some View {
        GeometryReader { geometry in
            let shown = Array(entries.prefix(Self.limit))
            let frames = Treemap.layout(shown.map { Double($0.size) }, in: CGRect(origin: .zero, size: geometry.size))
            let largest = shown.first?.size ?? 1
            ForEach(Array(zip(shown, frames)), id: \.0.id) { entry, frame in
                TreemapTile(entry: entry, strength: Double(entry.size) / Double(largest), size: frame.size) {
                    if entry.isFolder { open(entry) } else { reveal(entry.path) }
                }
                .frame(width: max(0, frame.width - 3), height: max(0, frame.height - 3))
                .offset(x: frame.minX, y: frame.minY)
            }
        }
    }
}

struct TreemapTile: View {
    let entry: StorageEntry
    let strength: Double
    let size: CGSize
    let action: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: min(10, min(size.width, size.height) / 4), style: .continuous)
        Button(action: action) {
            shape.fill((entry.isFolder ? Color.blue : .orange).opacity(0.18 + 0.32 * strength.squareRoot()))
                .overlay(alignment: .topLeading) {
                    if size.width > 70, size.height > 36 {
                        VStack(alignment: .leading, spacing: 1) {
                            Label(entry.name, systemImage: entry.isFolder ? "folder.fill" : "doc.fill")
                                .font(.callout.weight(.medium)).lineLimit(1)
                            Text(entry.size.byteText).font(.caption).monospacedDigit()
                        }
                        .padding(8)
                    }
                }
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .help("\(entry.name), \(entry.size.byteText)")
        .accessibilityLabel("\(entry.name), \(entry.size.byteText)")
        .contextMenu { Button("Show in Finder") { reveal(entry.path) } }
    }
}
