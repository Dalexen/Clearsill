// SPDX-License-Identifier: GPL-3.0-only
// Part of Clearsill.

import ClearsillCore
import SwiftUI

/// The main window: a sidebar of tools and the chosen tool beside it.
struct MainView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        NavigationSplitView {
            List(selection: Binding($model.tool)) {
                Label(Tool.overview.title, systemImage: Tool.overview.symbol).tag(Tool.overview)
                ForEach(Tool.sections, id: \.title) { section in
                    Section(section.title) {
                        ForEach(section.tools) { Label($0.title, systemImage: $0.symbol).tag($0) }
                    }
                }
                Section { Label(Tool.history.title, systemImage: Tool.history.symbol).tag(Tool.history) }
            }
            .navigationSplitViewColumnWidth(min: 190, ideal: 210, max: 260)
        } detail: {
            ToolView(tool: model.tool)
                .navigationTitle(model.tool.title)
        }
    }
}

/// Chooses the screen for a tool.
struct ToolView: View {
    @Environment(AppModel.self) private var model
    let tool: Tool

    var body: some View {
        switch tool {
        case .overview: OverviewScreen()
        case .junk:
            ReviewScreen(model: model.junk, emptyTitle: "No Junk Found",
                         emptyDetail: "There is nothing here that can safely be recreated.")
                .id(tool)
        case .projects:
            ReviewScreen(model: model.projects, emptyTitle: "No Old Builds Found",
                         emptyDetail: "Projects changed recently are not listed. You can change the age in Settings.")
                .id(tool)
        case .leftovers:
            ReviewScreen(model: model.leftovers, emptyTitle: "No Leftovers Found",
                         emptyDetail: "Every file with an app’s identifier belongs to an app on this Mac.")
                .id(tool)
        case .largeFiles:
            ReviewScreen(model: model.largeFiles, emptyTitle: "No Large Files Found",
                         emptyDetail: "You can change the minimum size in Settings.")
                .id(tool)
        case .uninstaller: UninstallerScreen()
        case .duplicates: DuplicatesScreen()
        case .storageMap: StorageMapScreen()
        case .startup: StartupScreen()
        case .memory: MemoryScreen()
        case .maintenance: MaintenanceScreen()
        case .history: HistoryScreen()
        }
    }
}
