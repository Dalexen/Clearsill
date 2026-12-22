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
        List(items) { item in
            StartupRow(item: item) { pending = item }
        }
        .listStyle(.inset)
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
                .foregroundStyle(item.isOrphaned ? .orange : .secondary).frame(width: 22)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.label)
                Text(item.isOrphaned ? "Its program is missing: \(item.program ?? "")" : item.kind.rawValue)
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
            }
            Spacer()
            Button("Show in Finder") { reveal(item.path) }.glassButton()
            if item.isRemovable { Button("Remove…", action: remove).glassButton() }
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Memory

/// Memory use by app. The only way it frees memory is by quitting apps.
struct MemoryScreen: View {
    @State private var usage: MemoryUsage?
    @State private var apps: [AppMemory] = []
    @State private var pending: AppMemory?

    var body: some View {
        List {
            if let usage { MemoryBar(usage: usage).listRowSeparator(.hidden) }
            Section("Open Apps") {
                ForEach(apps) { app in MemoryRow(app: app) { pending = app } }
            }
        }
        .listStyle(.inset)
        .task {
            while !Task.isCancelled {
                let sample = await Task.detached { (MemoryUsage.current(), AppMemory.current()) }.value
                usage = sample.0
                apps = Array(sample.1.prefix(40))
                try? await Task.sleep(for: .seconds(3))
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

struct MemoryBar: View {
    let usage: MemoryUsage

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("\(usage.used.formatted(.byteCount(style: .memory))) in use").font(.title2.weight(.semibold))
                Spacer()
                Text("of \(usage.total.formatted(.byteCount(style: .memory)))").foregroundStyle(.secondary)
            }
            ProgressView(value: usage.fraction)
            Text("""
                Apps \(usage.app.formatted(.byteCount(style: .memory))), system \(usage.wired.formatted(.byteCount(style: .memory))), \
                compressed \(usage.compressed.formatted(.byteCount(style: .memory))). macOS uses spare memory to speed things up, \
                so a high figure is not a problem by itself.
                """).font(.caption).foregroundStyle(.secondary)
        }
        .padding(.vertical, 12)
    }
}

struct MemoryRow: View {
    let app: AppMemory
    let quit: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: app.bundlePath)).resizable().frame(width: 26, height: 26)
            VStack(alignment: .leading, spacing: 1) {
                Text(app.name)
                Text("\(counted(app.processCount, "process"))").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text(app.bytes.formatted(.byteCount(style: .memory))).monospacedDigit().foregroundStyle(.secondary)
            if runningApp(app) != nil { Button("Quit…", action: quit).glassButton() }
        }
    }
}

// MARK: - Maintenance

/// Housekeeping carried out by other tools on this Mac.
struct MaintenanceScreen: View {
    var body: some View {
        List {
            Section {
                ForEach(MaintenanceTask.all) { MaintenanceRow(task: $0) }
            } footer: {
                Text("These run the command shown. Unlike the rest of Clearsill, they do not use the Trash and can’t be undone.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .listStyle(.inset)
    }
}

struct MaintenanceRow: View {
    let task: MaintenanceTask
    @State private var isConfirming = false
    @State private var isRunning = false
    @State private var result: CommandRunner.Result?

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: task.symbol).font(.title3).foregroundStyle(.tint).frame(width: 28)
            VStack(alignment: .leading, spacing: 3) {
                Text(task.title).font(.headline)
                Text(task.detail).font(.callout).foregroundStyle(.secondary)
                Text(task.command).font(.caption.monospaced()).foregroundStyle(.secondary).textSelection(.enabled)
                if let result {
                    Label(result.status == 0 ? "Finished" : "Failed: \(result.output.suffix(300))",
                          systemImage: result.status == 0 ? "checkmark.circle" : "exclamationmark.triangle")
                        .font(.caption)
                }
            }
            Spacer()
            if isRunning { ProgressView().controlSize(.small) }
            Button(task.tool == nil ? "Not Installed" : "Run…") { isConfirming = true }
                .glassButton().disabled(task.tool == nil || isRunning)
        }
        .padding(.vertical, 8)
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
        List(records) { record in
            DisclosureGroup {
                ForEach(record.items) { item in
                    HStack {
                        Text(Locations.current.abbreviate(item.originalPath)).lineLimit(1).truncationMode(.middle)
                        Spacer()
                        Text(item.size.byteText).monospacedDigit()
                    }
                    .font(.caption).foregroundStyle(.secondary)
                }
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(record.source).font(.headline)
                        Text("\(record.date.formatted(date: .abbreviated, time: .shortened)), \(counted(record.items.count, "item"))")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(record.size.byteText).monospacedDigit()
                    Button("Put Back") { Task { await restore(record) } }.glassButton()
                }
                .padding(.vertical, 4)
            }
        }
        .listStyle(.inset)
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
        records = await History().records()
    }
}
