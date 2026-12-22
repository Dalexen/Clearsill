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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            TrailBar(trail: $trail, size: entries?.reduce(0) { $0 + $1.size })
            if let entries {
                if entries.isEmpty {
                    ContentUnavailableView("Nothing to Show", systemImage: "folder",
                                           description: Text("The folder is empty, or macOS did not allow access to it."))
                } else {
                    TreemapView(entries: entries) { trail.append($0.path) }
                        .padding(.horizontal, 24).padding(.bottom, 24)
                        .id(trail)
                        .transition(reduceMotion ? .opacity : .scale(scale: 0.94).combined(with: .opacity))
                }
            } else {
                DotLoader(title: "Measuring…").transition(.opacity)
            }
        }
        .animation(.smooth(duration: 0.35), value: entries)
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
            if let size { SizeText(bytes: size, size: 24) }
            Button("Show in Finder", systemImage: "arrow.up.forward.square") { reveal(trail[trail.count - 1]) }
                .labelStyle(.iconOnly).buttonStyle(.plain)
        }
        .font(.title3)
        .frame(minHeight: 34)
        .padding(.horizontal, 28).padding(.vertical, 14)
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
            ForEach(Array(zip(shown.indices, frames)), id: \.0) { index, frame in
                let entry = shown[index]
                TreemapTile(entry: entry, slot: index < Theme.seriesCount ? index : nil, size: frame.size) {
                    if entry.isFolder { open(entry) } else { reveal(entry.path) }
                }
                .frame(width: max(0, frame.width - 4), height: max(0, frame.height - 4))
                .entrance(index)
                .offset(x: frame.minX, y: frame.minY)
            }
        }
    }
}

/// One area of the map. The largest areas have a colour each, and the rest are grey.
struct TreemapTile: View {
    let entry: StorageEntry
    let slot: Int?
    let size: CGSize
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: min(16, min(size.width, size.height) / 4), style: .continuous)
        let isLarge = size.width > 220 && size.height > 150
        Button(action: action) {
            shape.fill(slot == nil ? Theme.emptyDot : Theme.color(slot))
                .overlay(shape.fill(.white.opacity(isHovered ? 0.16 : 0)))
                .overlay(alignment: .topLeading) {
                    if size.width > 74, size.height > 44 {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(entry.name).font(isLarge ? .title2.weight(.semibold) : .callout.weight(.semibold)).lineLimit(1)
                            Text(entry.size.byteText).font(isLarge ? .title3 : .caption).monospacedDigit()
                        }
                        .foregroundStyle(Theme.text(on: slot))
                        .padding(isLarge ? 16 : 9)
                    }
                }
                .overlay(alignment: .bottomTrailing) {
                    if isLarge {
                        Image(systemName: entry.isFolder ? "arrow.down.right.and.arrow.up.left" : "magnifyingglass")
                            .font(.title3.weight(.semibold)).foregroundStyle(Theme.text(on: slot))
                            .opacity(isHovered ? 1 : 0).padding(16)
                    }
                }
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .animation(.smooth(duration: 0.18), value: isHovered)
        .help("\(entry.name), \(entry.size.byteText)")
        .accessibilityLabel("\(entry.name), \(entry.size.byteText)")
        .contextMenu { Button("Show in Finder") { reveal(entry.path) } }
    }
}
