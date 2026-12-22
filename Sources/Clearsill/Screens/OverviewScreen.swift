// SPDX-License-Identifier: GPL-3.0-only
// Part of Clearsill.

import ClearsillCore
import SwiftUI

/// What fills the disk, and one button that runs the main scans.
struct OverviewScreen: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScreenColumn {
            if let space = model.space {
                StoragePanel(space: space, breakdown: model.breakdown, isScanning: model.isScanning).entrance()
            }
            HStack(spacing: 16) {
                SummaryCard(tool: .junk, review: model.junk, detail: "Caches, logs and old installers").entrance(1)
                SummaryCard(tool: .projects, review: model.projects, detail: "Build folders of idle projects").entrance(2)
                SummaryCard(tool: .leftovers, review: model.leftovers, detail: "Files of apps that are gone").entrance(3)
            }
        }
        .onAppear { model.refreshSpace() }
        .task {
            // `-scan YES` on the command line scans at launch, for screenshots.
            if UserDefaults.standard.bool(forKey: "scan"), model.junk.phase == .idle { await model.scanAll() }
        }
    }
}

/// The disk as a field of dots, with a legend that picks out one kind at a time.
struct StoragePanel: View {
    @Environment(AppModel.self) private var model
    let space: VolumeSpace
    let breakdown: [StorageCategory: Int64]
    let isScanning: Bool
    @State private var highlight: String?

    private static let restID = "rest"

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    SizeText(bytes: space.used, size: 52)
                    Text("used of \(space.total.byteText), \(space.available.byteText) free")
                        .foregroundStyle(.secondary).monospacedDigit()
                }
                Spacer()
                Button { Task { await model.scanAll() } } label: {
                    Text(isScanning ? "Scanning…" : "Scan This Mac").contentTransition(.opacity)
                }
                .buttonStyle(InkButtonStyle())
                .disabled(isScanning)
                .keyboardShortcut("r")
            }
            DotField(segments: segments, rows: 11, isScanning: isScanning, highlight: highlight)
            legend
            if isScanning {
                Text("If macOS asks for access to a folder, you can decline. It is then counted under System and Rest.")
                    .font(.caption).foregroundStyle(.secondary).transition(.opacity)
            }
        }
        .animation(.smooth, value: isScanning)
        .card(padding: 26)
    }

    private var legend: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), spacing: 26)], spacing: 4) {
            ForEach(Array(StorageCategory.allCases.enumerated()), id: \.element) { slot, category in
                LegendRow(title: category.title, color: Theme.color(slot), value: breakdown[category]?.byteText)
                    .help(category.detail)
                    .onHover { hover(category.id, $0) }
            }
            LegendRow(title: "System and Rest", color: Theme.neutralDot,
                      value: breakdown.isEmpty || model.isMeasuring ? nil : rest.byteText)
                .help("macOS, other users, snapshots, and folders Clearsill may not read")
                .onHover { hover(Self.restID, $0) }
        }
    }

    private func hover(_ id: String, _ isInside: Bool) {
        if isInside { highlight = id } else if highlight == id { highlight = nil }
    }

    private var rest: Int64 { max(0, space.used - breakdown.values.reduce(0, +)) }

    private var segments: [DotSegment] {
        guard space.total > 0 else { return [] }
        // Copies that share storage are counted in full, so the parts can add up to
        // more than is in use. They are scaled down in the chart when that happens.
        let sum = breakdown.values.reduce(0, +)
        let scale = sum > space.used ? Double(space.used) / Double(sum) : 1
        let parts = StorageCategory.allCases.enumerated().compactMap { slot, category -> DotSegment? in
            guard let size = breakdown[category], size > 0 else { return nil }
            return DotSegment(id: category.id, color: Theme.color(slot), fraction: Double(size) * scale / Double(space.total))
        }
        return parts + [DotSegment(id: Self.restID, color: Theme.neutralDot, fraction: Double(rest) / Double(space.total))]
    }
}

/// One entry of a chart legend. A dash stands for a value that is not known yet.
struct LegendRow: View {
    let title: String
    let color: Color
    let value: String?

    var body: some View {
        HStack(spacing: 8) {
            Circle().fill(color).frame(width: 9, height: 9)
            Text(title).lineLimit(1)
            Spacer(minLength: 8)
            Text(value ?? "–").monospacedDigit().foregroundStyle(.secondary).contentTransition(.numericText())
        }
        .font(.callout)
        .padding(.vertical, 5)
        .hoverHighlight()
        .animation(.smooth, value: value)
        .accessibilityElement(children: .combine)
    }
}

/// The result of one scan. Clicking it opens the tool to review the findings.
struct SummaryCard: View {
    @Environment(AppModel.self) private var model
    let tool: Tool
    let review: ReviewModel
    let detail: String
    @State private var isHovered = false

    var body: some View {
        Button { model.tool = tool } label: {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Label(tool.title, systemImage: tool.symbol).font(.headline)
                    Spacer()
                    Image(systemName: "arrow.right").font(.callout.weight(.semibold))
                        .offset(x: isHovered ? 3 : 0).opacity(isHovered ? 1 : 0.4)
                }
                .frame(height: 20)
                switch review.phase {
                case .ready, .removing: SizeText(bytes: review.size, size: 30)
                case .idle: Text("Not scanned").font(.title2.weight(.medium)).foregroundStyle(.secondary).frame(height: 36)
                case .scanning: Text("Scanning…").font(.title2.weight(.medium)).foregroundStyle(.secondary).frame(height: 36)
                }
                DotField(segments: segments, rows: 4, pitch: 9, isScanning: review.phase == .scanning)
                Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            .card()
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .animation(.spring(duration: 0.3, bounce: 0.3), value: isHovered)
    }

    /// The groups in full colour: nothing is chosen for removal on this screen.
    private var segments: [DotSegment] {
        guard review.size > 0 else { return [] }
        if review.groups.count == 1 {
            // A single group is coloured by item, as on its own screen.
            return review.groups[0].items.map {
                DotSegment(id: $0.id, color: Theme.color(review.slot(item: $0, in: review.groups[0])),
                           fraction: Double($0.size) / Double(review.size))
            }
        }
        return review.groups.map {
            DotSegment(id: $0.id, color: Theme.color(review.slot(group: $0)), fraction: Double($0.size) / Double(review.size))
        }
    }
}
