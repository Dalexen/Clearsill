// SPDX-License-Identifier: GPL-3.0-only
// Part of Clearsill.

import AppKit
import ClearsillCore
import SwiftUI

/// Removes an app together with the files it created.
struct UninstallerScreen: View {
    @State private var apps: [InstalledApp]?
    @State private var selected: InstalledApp.ID?
    @State private var search = ""

    var body: some View {
        HSplitView {
            AppList(apps: filtered, isLoading: apps == nil, selection: $selected)
                .frame(minWidth: 260, idealWidth: 300, maxWidth: 380)
            Group {
                if let app = apps?.first(where: { $0.id == selected }) {
                    AppFilesView(app: app) { await load() }.id(app.id)
                } else {
                    ContentUnavailableView("Choose an App", systemImage: "xmark.app",
                                           description: Text("Its files are listed here before anything is removed."))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .searchable(text: $search, prompt: "Search Apps")
        .task { if apps == nil { await load() } }
    }

    private var filtered: [InstalledApp] {
        guard let apps, !search.isEmpty else { return apps ?? [] }
        return apps.filter { $0.name.localizedStandardContains(search) }
    }

    private func load() async {
        apps = await Task.detached { await AppInventory(exclusions: Preference.exclusions).removableApps() }.value
    }
}

struct AppList: View {
    let apps: [InstalledApp]
    let isLoading: Bool
    @Binding var selection: InstalledApp.ID?

    var body: some View {
        List(apps, selection: $selection) { app in
            HStack(spacing: 10) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: app.path)).resizable().frame(width: 32, height: 32)
                VStack(alignment: .leading, spacing: 1) {
                    Text(app.name).lineLimit(1)
                    Text(app.lastUsed.map { "Opened \($0.formatted(.relative(presentation: .named)))" }
                         ?? "No record of use")
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                Text(app.size.byteText).font(.caption).monospacedDigit().foregroundStyle(.secondary)
            }
            .padding(.vertical, 2)
        }
        .overlay { if isLoading { ProgressView("Measuring apps…") } }
    }
}

/// The files of one app, all selected to begin with.
struct AppFilesView: View {
    let app: InstalledApp
    let reload: () async -> Void
    @State private var model: ReviewModel

    init(app: InstalledApp, reload: @escaping () async -> Void) {
        self.app = app
        self.reload = reload
        _model = State(initialValue: ReviewModel(source: "Uninstaller") {
            let files = await AppInventory(exclusions: Preference.exclusions).files(of: app)
            guard !files.isEmpty else { return [] }
            return [ScanGroup(id: app.id, title: app.name, detail: "Version \(app.version ?? "unknown"), \(app.bundleID)",
                              symbol: "app", items: files)]
        })
    }

    var body: some View {
        ReviewScreen(model: model, emptyTitle: "App Removed",
                     emptyDetail: "\(app.name) and the files you selected are in the Trash.")
            .task {
                await model.scanIfNeeded()
                model.selection = Set(model.groups.flatMap(\.items).map(\.path))
            }
    }
}
