// SPDX-License-Identifier: GPL-3.0-only
// Part of Clearsill.

import AppKit
import ClearsillCore
import SwiftUI

// MARK: - Startup Items

/// Programs that start by themselves.
struct StartupScreen: View {
    @State private var items: [StartupItem] = []
    @State private var pending: StartupItem?
    @State private var report: RemovalReport?

    var body: some View {
        ScreenColumn {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                StartupRow(item: item) { pending = item }.card(padding: 14).entrance(index)
            }
        }
        .overlay {
            if items.isEmpty {
                ContentUnavailableView("No Startup Items", systemImage: "power",
                                       description: Text("Items that come with macOS are not listed."))
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let report {
                ReportBanner(report: report, undo: { Task { await undo() } }, dismiss: { self.report = nil }).padding(16)
            }
        }
        .onAppear { items = StartupItems.all() }
        .confirmationDialog("Remove “\(pending?.label ?? "")”?", isPresented: Binding { pending != nil } set: { if !$0 { pending = nil } },
                            presenting: pending) { item in
            Button("Move to Trash", role: .destructive) { Task { await remove(item) } }
        } message: { _ in
            Text("It no longer starts the next time you log in. If it is running now, it keeps running until then.")
        }
    }

    private func remove(_ item: StartupItem) async {
        guard let scanItem = item.scanItem else { return }
        report = await Cleaner(exclusions: Preference.exclusions).remove([scanItem], source: "Startup Items")
        items = StartupItems.all()
    }

    private func undo() async {
        if let id = report?.recordID { _ = try? await History().restore(id) }
        report = nil
        items = StartupItems.all()
    }
}

struct StartupRow: View {
    let item: StartupItem
    let remove: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: item.isOrphaned ? "exclamationmark.triangle.fill" : "power")
                .foregroundStyle(item.isOrphaned ? .primary : .secondary).frame(width: 22)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.label)
                Text(item.isOrphaned ? "Its program is missing: \(item.program ?? "")" : item.kind.rawValue)
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
            }
            Spacer()
            Button("Show in Finder", systemImage: "magnifyingglass") { reveal(item.path) }
                .labelStyle(.iconOnly).buttonStyle(OutlineButtonStyle()).help("Show in Finder")
            if item.isRemovable { Button("Remove…", action: remove).buttonStyle(OutlineButtonStyle()) }
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Memory

/// Memory use by app. The only way it frees memory is by quitting apps.
struct MemoryScreen: View {
    @State private var usage: MemoryUsage?
    @State private var apps: [AppMemory] = []
    /// Bundle paths of the open apps that can be asked to quit.
    @State private var quittable: Set<String> = []
    @State private var pending: AppMemory?

    var body: some View {
        ScreenColumn {
            if let usage {
                MemoryPanel(usage: usage).entrance()
                VStack(spacing: 0) {
                    ForEach(apps) { app in
                        if app.id != apps.first?.id { Divider().overlay(Theme.line).padding(.leading, 36) }
                        MemoryRow(app: app, fraction: Double(app.bytes) / Double(max(1, apps.first?.bytes ?? 1)),
                                  canQuit: quittable.contains(app.bundlePath)) { pending = app }
                    }
                }
                .card()
                .entrance(1)
            }
        }
        .task {
            while !Task.isCancelled {
                let sample = await Task.detached { (MemoryUsage.current(), AppMemory.current()) }.value
                quittable = Set(sample.1.prefix(40).filter { runningApp($0) != nil }.map(\.bundlePath))
                // Only the summary is animated: rolling the digits of every row
                // would use more of the processor than most of the apps listed.
                withAnimation(.smooth(duration: 0.4)) { usage = sample.0 }
                apps = Array(sample.1.prefix(40))
                try? await Task.sleep(for: .seconds(5))
            }
        }
        .confirmationDialog("Quit “\(pending?.name ?? "")”?", isPresented: Binding { pending != nil } set: { if !$0 { pending = nil } },
                            presenting: pending) { app in
            Button("Quit") { runningApp(app)?.terminate() }
        } message: { _ in
            Text("The app is asked to quit normally, so it can offer to save your work.")
        }
    }
}

/// The running app with this bundle, if it is one that can be quit.
@MainActor private func runningApp(_ app: AppMemory) -> NSRunningApplication? {
    NSWorkspace.shared.runningApplications.first {
        $0.bundleURL?.path == app.bundlePath && $0.activationPolicy == .regular
            && $0.bundleIdentifier != "com.apple.finder" && $0 != .current
    }
}

/// Memory by purpose. Each colour is explained in the legend below the chart.
struct MemoryPanel: View {
    let usage: MemoryUsage
    @State private var highlight: String?

    var body: some View {
        let parts: [(name: String, bytes: Int64)] = [
            ("Apps", Int64(usage.app)), ("System", Int64(usage.wired)), ("Compressed", Int64(usage.compressed)),
        ]
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .lastTextBaseline) {
                Text(usage.used.formatted(.byteCount(style: .memory)))
                    .font(.system(size: 44, weight: .semibold)).fontWidth(.expanded).monospacedDigit()
                    .contentTransition(.numericText())
                Text("in use of \(usage.total.formatted(.byteCount(style: .memory)))").font(.title3).foregroundStyle(.secondary)
            }
            DotField(segments: parts.enumerated().map { slot, part in
                DotSegment(id: part.name, color: Theme.color(slot), fraction: Double(part.bytes) / Double(max(1, usage.total)))
            }, rows: 7, highlight: highlight)
            HStack(spacing: 26) {
                ForEach(Array(parts.enumerated()), id: \.element.name) { slot, part in
                    LegendRow(title: part.name, color: Theme.color(slot), value: part.bytes.formatted(.byteCount(style: .memory)))
                        .onHover { if $0 { highlight = part.name } else if highlight == part.name { highlight = nil } }
                }
            }
            Text("macOS uses spare memory to speed things up, so a high figure is not a problem by itself.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .card(padding: 22)
    }
}

struct MemoryRow: View {
    let app: AppMemory
    /// Memory compared with the app that uses the most.
    let fraction: Double
    let canQuit: Bool
    let quit: () -> Void

    /// Kept, because the figures change every few seconds and the icon does not.
    @State private var icon: NSImage?

    var body: some View {
        HStack(spacing: 10) {
            Group { if let icon { Image(nsImage: icon).resizable() } else { Color.clear } }.frame(width: 26, height: 26)
            VStack(alignment: .leading, spacing: 1) {
                Text(app.name)
                Text("\(counted(app.processCount, "process"))").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            DotMeter(fraction: fraction, color: Theme.color(0))
            Text(app.bytes.formatted(.byteCount(style: .memory))).monospacedDigit().foregroundStyle(.secondary)
                .frame(width: 80, alignment: .trailing)
            Button("Quit…", action: quit).buttonStyle(OutlineButtonStyle())
                .opacity(canQuit ? 1 : 0).disabled(!canQuit).accessibilityHidden(!canQuit)
        }
        .padding(.vertical, 7)
        .hoverHighlight()
        .onAppear { icon = NSWorkspace.shared.icon(forFile: app.bundlePath) }
    }
}

// MARK: - Maintenance

/// Housekeeping carried out by other tools on this Mac.
struct MaintenanceScreen: View {
    var body: some View {
        ScreenColumn {
            Label("These run the command shown. Unlike the rest of Clearsill, they do not use the Trash and can’t be undone.",
                  systemImage: "exclamationmark.triangle")
                .font(.callout).foregroundStyle(.secondary).entrance()
            ForEach(Array(MaintenanceTask.all.enumerated()), id: \.element.id) { index, task in
                MaintenanceRow(task: task).card().entrance(index + 1)
            }
        }
    }
}

struct MaintenanceRow: View {
    let task: MaintenanceTask
    @State private var isConfirming = false
    @State private var isRunning = false
    @State private var result: CommandRunner.Result?

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: task.symbol).font(.title3).frame(width: 28)
            VStack(alignment: .leading, spacing: 3) {
                Text(task.title).font(.headline)
                Text(task.detail).font(.callout).foregroundStyle(.secondary)
                Text(task.command).font(.caption.monospaced()).foregroundStyle(.secondary).textSelection(.enabled)
                if let result {
                    Label(result.status == 0 ? "Finished" : "Failed: \(result.output.suffix(300))",
                          systemImage: result.status == 0 ? "checkmark.circle" : "exclamationmark.triangle")
                        .font(.caption)
                }
                if isRunning { DotField(segments: [], rows: 2, pitch: 8, isScanning: true).padding(.top, 6) }
            }
            Spacer()
            Button(task.tool == nil ? "Not Installed" : "Run…") { isConfirming = true }
                .buttonStyle(OutlineButtonStyle()).disabled(task.tool == nil || isRunning)
        }
        .confirmationDialog("\(task.title)?", isPresented: $isConfirming) {
            Button("Run", role: .destructive) {
                Task {
                    isRunning = true
                    result = await task.run()
                    isRunning = false
                }
            }
        } message: { Text(task.detail + " This can’t be undone.") }
    }
}

// MARK: - History

/// Past removals, with a way to put each one back.
struct HistoryScreen: View {
    @State private var records: [RemovalRecord] = []
    @State private var message: String?

    var body: some View {
        ScreenColumn {
            ForEach(Array(records.enumerated()), id: \.element.id) { index, record in
                HistoryPanel(record: record) { Task { await restore(record) } }.card().entrance(index)
            }
        }
        .overlay {
            if records.isEmpty {
                ContentUnavailableView("No History", systemImage: "clock.arrow.circlepath",
                                       description: Text("Items you remove are listed here, so you can put them back."))
            }
        }
        .task { records = await History().records() }
        .alert("Some Items Stayed in the Trash", isPresented: Binding { message != nil } set: { if !$0 { message = nil } }) {
            Button("OK") {}
        } message: { Text(message ?? "") }
    }

    private func restore(_ record: RemovalRecord) async {
        do {
            let left = try await History().restore(record.id)
            if !left.isEmpty {
                message = "\(left.count) could not be put back. The Trash may have been emptied, or a new item may be in the original place."
            }
        } catch { message = error.localizedDescription }
        let updated = await History().records()
        withAnimation(.smooth) { records = updated }
    }
}

/// One removal, which opens to show its items.
struct HistoryPanel: View {
    let record: RemovalRecord
    let restore: () -> Void
    @State private var isOpen = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Button { withAnimation(.spring(duration: 0.35, bounce: 0.15)) { isOpen.toggle() } } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "chevron.right").font(.callout.weight(.semibold))
                            .rotationEffect(.degrees(isOpen ? 90 : 0))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(record.source).font(.headline)
                            Text("\(record.date.formatted(date: .abbreviated, time: .shortened)), \(counted(record.items.count, "item"))")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(record.size.byteText).font(.title3.weight(.semibold)).monospacedDigit()
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityValue(isOpen ? "Open" : "Closed")
                Button("Put Back", action: restore).buttonStyle(OutlineButtonStyle())
            }
            if isOpen {
                LazyVStack(spacing: 6) {
                    ForEach(record.items) { item in
                        HStack {
                            Text(Locations.current.abbreviate(item.originalPath)).lineLimit(1).truncationMode(.middle)
                            Spacer()
                            Text(item.size.byteText).monospacedDigit()
                        }
                        .font(.caption).foregroundStyle(.secondary)
                    }
                }
                .transition(.opacity)
            }
        }
    }
}
