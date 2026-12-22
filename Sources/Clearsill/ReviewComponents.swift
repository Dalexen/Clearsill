// SPDX-License-Identifier: GPL-3.0-only
// Part of Clearsill.

import AppKit
import ClearsillCore
import SwiftUI

/// The shared layout of a screen: a centred column that scrolls.
struct ScreenColumn<Content: View>: View {
    var margin: CGFloat = 28
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) { content }
                .padding(margin)
                .frame(maxWidth: 920)
                .frame(maxWidth: .infinity)
        }
    }
}

/// Findings with checkboxes, and a floating bar to remove them.
struct ReviewScreen: View {
    let model: ReviewModel
    let emptyTitle: String
    let emptyDetail: String
    /// Whether the screen shares the window with a list, and leaves out details to fit.
    var isNarrow = false

    var body: some View {
        ZStack {
            if model.phase == .scanning || model.phase == .idle {
                // Reading other apps' folders makes macOS ask for permission, and the
                // scan waits for the answer.
                DotLoader(title: "Looking for files…",
                          detail: "If macOS asks for access, the scan continues once you answer. Folders you don’t allow are skipped.")
                    .transition(.opacity)
            } else if model.groups.isEmpty {
                ContentUnavailableView(emptyTitle, systemImage: "checkmark.circle", description: Text(emptyDetail))
                    .transition(.opacity)
            } else {
                ReviewList(model: model, isNarrow: isNarrow).transition(.opacity)
            }
        }
        .animation(.smooth(duration: 0.3), value: model.phase)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            FloatingControls {
                if let report = model.report {
                    ReportBanner(report: report, undo: { Task { await model.undo() } }, dismiss: model.dismissReport)
                }
                if !model.groups.isEmpty, model.phase != .scanning {
                    RemovalBar(count: model.selection.count, size: model.selectedSize, isBusy: model.isBusy) {
                        Task { await model.removeSelection() }
                    }
                }
            }
        }
        .celebrates(model.celebration)
        .toolbar {
            Button("Scan Again", systemImage: "arrow.clockwise") { Task { await model.scan() } }
                .disabled(model.isBusy)
        }
        .task { await model.scanIfNeeded() }
    }
}

/// Glass controls at the foot of a screen. They rise into view, and take no
/// space when there are none.
struct FloatingControls<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        GlassGroup {
            VStack(spacing: 10) {
                Group { content }
                    .padding(.horizontal, 16)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity)
        .background {
            // Rows fade out behind the controls, which keeps both easy to read.
            LinearGradient(colors: [Theme.page.opacity(0), Theme.page.opacity(0.9)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea().allowsHitTesting(false)
        }
    }
}

/// The findings: a chart of the whole, then one panel for each group.
struct ReviewList: View {
    @Bindable var model: ReviewModel
    let isNarrow: Bool
    @State private var hovered: String?

    var body: some View {
        ScreenColumn(margin: isNarrow ? 18 : 28) {
            summary.entrance()
            ForEach(Array(model.groups.enumerated()), id: \.element.id) { index, group in
                GroupPanel(model: model, group: group, isOnly: model.groups.count == 1, isNarrow: isNarrow)
                    .onHover { hovered = $0 ? group.id : nil }
                    .entrance(index + 1)
            }
        }
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .lastTextBaseline) {
                SizeText(bytes: model.size)
                Text("found").font(.title3).foregroundStyle(.secondary)
                Spacer()
                Text(model.selectedSize > 0 ? "\(model.selectedSize.byteText) selected" : "Nothing selected").monospacedDigit()
                    .contentTransition(.numericText()).foregroundStyle(.secondary)
            }
            DotField(segments: model.segments, rows: 7, highlight: highlight)
            Text("Solid dots are selected. Faint dots stay where they are.").font(.caption).foregroundStyle(.secondary)
        }
        .card(padding: 22)
        .animation(.smooth(duration: 0.3), value: model.selectedSize)
    }

    /// Only the solid or the faint part of a group can be picked out at a time.
    private var highlight: String? {
        guard model.groups.count > 1, let hovered else { return nil }
        return model.segments.first { $0.id == hovered + "+" || $0.id == hovered + "-" }?.id
    }
}

/// A panel with one group of findings. Long groups begin with their largest items.
struct GroupPanel: View {
    @Bindable var model: ReviewModel
    let group: ScanGroup
    let isOnly: Bool
    let isNarrow: Bool
    @State private var extra = 0

    var body: some View {
        let limit = (isOnly ? 40 : 5) + extra
        let largest = group.items.map(\.size).max() ?? 1
        VStack(spacing: 0) {
            GroupHeader(title: group.title, detail: group.detail, symbol: group.symbol, size: group.size,
                        slot: model.slot(group: group), isSelected: groupSelection)
            ForEach(group.items.prefix(limit)) { item in
                Divider().overlay(Theme.line).padding(.leading, 38)
                ItemRow(item: item, slot: model.slot(item: item, in: group),
                        fraction: isNarrow ? nil : Double(item.size) / Double(max(1, largest)), isSelected: selection(of: item.path)) {
                    withAnimation(.smooth) { model.exclude(item.path) }
                }
            }
            if group.items.count > limit {
                Divider().overlay(Theme.line).padding(.leading, 38)
                Button("Show \(min(50, group.items.count - limit)) more of \(group.items.count.formatted())") {
                    withAnimation(.smooth(duration: 0.35)) { extra += 50 }
                }
                .buttonStyle(.plain).font(.callout.weight(.medium)).padding(.top, 12)
            }
        }
        .card()
    }

    private func selection(of path: String) -> Binding<Bool> {
        Binding { model.selection.contains(path) } set: { isOn in
            if isOn { model.selection.insert(path) } else { model.selection.remove(path) }
        }
    }

    private var groupSelection: Binding<Bool> {
        Binding { group.items.allSatisfy { model.selection.contains($0.path) } } set: { isOn in
            let paths = group.items.map(\.path)
            if isOn { model.selection.formUnion(paths) } else { model.selection.subtract(paths) }
        }
    }
}

struct GroupHeader: View {
    let title: String
    let detail: String
    let symbol: String
    let size: Int64
    let slot: Int?
    @Binding var isSelected: Bool

    var body: some View {
        HStack(spacing: 10) {
            Toggle("Select all in \(title)", isOn: $isSelected)
            Image(systemName: symbol).font(.title3).foregroundStyle(Theme.color(slot)).frame(width: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text(size.byteText).font(.title3.weight(.semibold)).monospacedDigit().contentTransition(.numericText())
        }
        .padding(.bottom, 12)
    }
}

struct ItemRow: View {
    let item: ScanItem
    let slot: Int?
    /// Size compared with the largest item of the group, or nil to leave out the meter.
    let fraction: Double?
    @Binding var isSelected: Bool
    let exclude: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Toggle("Select \(item.name)", isOn: $isSelected)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name).lineLimit(1).truncationMode(.middle)
                Text("\(item.note)  \(Locations.current.abbreviate(item.path))")
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
            }
            Spacer()
            RiskBadge(risk: item.risk)
            if let fraction { DotMeter(fraction: fraction, color: Theme.color(slot)) }
            Text(item.size.byteText).monospacedDigit().foregroundStyle(.secondary)
                .frame(width: 80, alignment: .trailing)
        }
        .padding(.vertical, 8)
        .hoverHighlight()
        .help(item.path)
        .contextMenu {
            Button("Show in Finder") { reveal(item.path) }
            Button("Always Exclude", action: exclude)
        }
    }
}

struct RiskBadge: View {
    let risk: Risk

    var body: some View {
        // The grade is given in words; the symbol sets the more serious ones apart.
        HStack(spacing: 4) {
            switch risk {
            case .safe: EmptyView()
            case .review: Image(systemName: "eye")
            case .personal: Image(systemName: "person.fill")
            }
            Text(risk.label)
        }
        .font(.caption2.weight(.medium))
        .fixedSize()
        .foregroundStyle(risk == .safe ? .secondary : .primary)
        .padding(.horizontal, 8).padding(.vertical, 3)
        .overlay(Capsule().strokeBorder(.primary.opacity(risk == .safe ? 0.12 : 0.4)))
    }
}

/// The floating bar that totals the selection and moves it to the Trash.
struct RemovalBar: View {
    let count: Int
    let size: Int64
    let isBusy: Bool
    var title = "Move to Trash"
    let remove: () -> Void
    @State private var isConfirming = false

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 1) {
                Text(count > 0 ? size.byteText : "Nothing yet").font(.title2.weight(.semibold)).monospacedDigit().contentTransition(.numericText())
                Text("\(counted(count, "item")) selected").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if isBusy { ProgressView().controlSize(.small) }
            Button(title, systemImage: "trash") { isConfirming = true }
                .buttonStyle(InkButtonStyle())
                .disabled(count == 0 || isBusy)
        }
        .padding(.leading, 20).padding(.trailing, 12).padding(.vertical, 10)
        .glassPanel(cornerRadius: 30, tint: Theme.page.opacity(0.6))
        .frame(maxWidth: 620)
        .animation(.smooth(duration: 0.3), value: size)
        .confirmationDialog("Move \(counted(count, "item")) (\(size.byteText)) to the Trash?",
                            isPresented: $isConfirming) {
            Button("Move to Trash", role: .destructive, action: remove)
        } message: {
            Text("You can put them back from History until the Trash is emptied.")
        }
    }
}

/// Tells the user what happened, including anything that stayed in place.
struct ReportBanner: View {
    let report: RemovalReport
    let undo: () -> Void
    let dismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: report.removed.isEmpty ? "exclamationmark.triangle" : "checkmark.circle.fill")
                .font(.title3).symbolEffect(.bounce, value: report.removed.count)
            VStack(alignment: .leading, spacing: 3) {
                if !report.removed.isEmpty {
                    Text("Moved \(report.size.byteText) to the Trash").font(.headline)
                    Text("The space is freed when you empty the Trash.").font(.caption).foregroundStyle(.secondary)
                }
                if !report.failures.isEmpty {
                    DisclosureGroup("\(counted(report.failures.count, "item")) stayed in place") {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 4) {
                                ForEach(report.failures) { failure in
                                    Text("\((failure.path as NSString).lastPathComponent): \(failure.reason)")
                                        .font(.caption).textSelection(.enabled)
                                }
                            }.frame(maxWidth: .infinity, alignment: .leading)
                        }.frame(maxHeight: 110)
                    }
                }
            }
            Spacer()
            if report.recordID != nil {
                Button("Undo", action: undo).glassButton()
                Button("Open Trash") { NSWorkspace.shared.open(Locations.current.trash) }.glassButton()
            }
            Button("Dismiss", systemImage: "xmark", action: dismiss).labelStyle(.iconOnly).buttonStyle(.plain)
        }
        .padding(14)
        .glassPanel(cornerRadius: 22, tint: Theme.page.opacity(0.6))
        .frame(maxWidth: 620)
    }
}

/// Shows a file in the Finder.
@MainActor func reveal(_ path: String) {
    NSWorkspace.shared.activateFileViewerSelecting([URL(filePath: path)])
}

/// A number with its noun, such as “1 item” or “3 copies”.
///
/// Automatic grammar agreement is not applied in dialog titles, so this is used
/// everywhere for consistency.
func counted(_ count: Int, _ noun: String) -> String {
    let plural = noun.hasSuffix("y") ? String(noun.dropLast()) + "ies" : noun.hasSuffix("s") ? noun + "es" : noun + "s"
    return "\(count.formatted()) \(count == 1 ? noun : plural)"
}
