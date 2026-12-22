// SPDX-License-Identifier: GPL-3.0-only
// Part of Clearsill.

import AppKit
import ClearsillCore
import SwiftUI

/// A list of findings with checkboxes, and a floating bar to remove them.
struct ReviewScreen: View {
    let model: ReviewModel
    let emptyTitle: String
    let emptyDetail: String

    var body: some View {
        Group {
            if model.phase == .scanning || model.phase == .idle {
                // Reading other apps' folders makes macOS ask for permission, and the
                // scan waits for the answer.
                VStack(spacing: 10) {
                    ProgressView("Looking for files…")
                    Text("If macOS asks for access, the scan continues once you answer. Folders you don’t allow are skipped.")
                        .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 340)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if model.groups.isEmpty {
                ContentUnavailableView(emptyTitle, systemImage: "checkmark.circle", description: Text(emptyDetail))
            } else {
                ReviewList(model: model)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 10) {
                if let report = model.report {
                    ReportBanner(report: report, undo: { Task { await model.undo() } }, dismiss: model.dismissReport)
                }
                if !model.groups.isEmpty, model.phase != .scanning {
                    RemovalBar(count: model.selection.count, size: model.selectedSize, isBusy: model.isBusy) {
                        Task { await model.removeSelection() }
                    }
                }
            }
            .padding(model.report == nil && model.groups.isEmpty ? 0 : 16)
        }
        .toolbar {
            Button("Scan Again", systemImage: "arrow.clockwise") { Task { await model.scan() } }
                .disabled(model.isBusy)
        }
        .task { await model.scanIfNeeded() }
    }
}

/// The findings, in sections.
struct ReviewList: View {
    @Bindable var model: ReviewModel

    var body: some View {
        List {
            ForEach(model.groups) { group in
                Section {
                    ForEach(group.items) { item in
                        ItemRow(item: item, isSelected: selection(of: item.path)) { model.exclude(item.path) }
                    }
                } header: {
                    GroupHeader(title: group.title, detail: group.detail, symbol: group.symbol, size: group.size,
                                isSelected: selection(of: group))
                }
            }
        }
        .listStyle(.inset)
    }

    private func selection(of path: String) -> Binding<Bool> {
        Binding { model.selection.contains(path) } set: { isOn in
            if isOn { model.selection.insert(path) } else { model.selection.remove(path) }
        }
    }

    private func selection(of group: ScanGroup) -> Binding<Bool> {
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
    @Binding var isSelected: Bool

    var body: some View {
        HStack(spacing: 10) {
            Toggle("Select all in \(title)", isOn: $isSelected).labelsHidden()
            Image(systemName: symbol).foregroundStyle(.tint).frame(width: 22)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.headline).foregroundStyle(.primary)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text(size.byteText).font(.headline).monospacedDigit().foregroundStyle(.primary)
        }
        .padding(.vertical, 6)
    }
}

struct ItemRow: View {
    let item: ScanItem
    @Binding var isSelected: Bool
    let exclude: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Toggle("Select \(item.name)", isOn: $isSelected).labelsHidden()
            VStack(alignment: .leading, spacing: 1) {
                Text(item.name).lineLimit(1).truncationMode(.middle)
                Text("\(item.note)  \(Locations.current.abbreviate(item.path))")
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
            }
            Spacer()
            RiskBadge(risk: item.risk)
            Text(item.size.byteText).monospacedDigit().foregroundStyle(.secondary)
                .frame(minWidth: 76, alignment: .trailing)
        }
        .padding(.vertical, 2)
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
        // The label says the grade in words, so colour is never the only signal.
        let color: Color = switch risk {
        case .safe: .green
        case .review: .orange
        case .personal: .red
        }
        Text(risk.label)
            .font(.caption2.weight(.medium))
            .padding(.horizontal, 7).padding(.vertical, 2)
            .background(color.opacity(0.18), in: .capsule)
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
                Text(size.byteText).font(.title3.weight(.semibold)).monospacedDigit().contentTransition(.numericText())
                Text("\(counted(count, "item")) selected").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if isBusy { ProgressView().controlSize(.small) }
            Button(title, systemImage: "trash") { isConfirming = true }
                .prominentGlassButton()
                .disabled(count == 0 || isBusy)
        }
        .padding(.leading, 20).padding(.trailing, 12).padding(.vertical, 10)
        .glassPanel(cornerRadius: 26)
        .frame(maxWidth: 620)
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
                .foregroundStyle(report.removed.isEmpty ? .orange : .green).font(.title3)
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
        .glassPanel(cornerRadius: 20)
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
