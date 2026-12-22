// SPDX-License-Identifier: GPL-3.0-only
// Part of Clearsill.

import ClearsillCore
import SwiftUI

@main
struct ClearsillApp: App {
    @State private var model = AppModel()
    @AppStorage(Preference.showsMenuBarItem) private var showsMenuBarItem = true

    var body: some Scene {
        Window("Clearsill", id: "main") {
            MainView()
                .environment(model)
                .frame(minWidth: 860, minHeight: 560)
        }
        .defaultSize(width: 1060, height: 700)

        Settings { SettingsView() }

        MenuBarExtra("Clearsill", systemImage: "window.vertical.open", isInserted: $showsMenuBarItem) {
            MenuBarView()
        }
        .menuBarExtraStyle(.window)
    }
}

/// The tools in the sidebar.
enum Tool: String, CaseIterable, Identifiable {
    case overview, junk, projects, uninstaller, leftovers, largeFiles, duplicates, storageMap
    case startup, memory, maintenance, history

    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: "Overview"
        case .junk: "Junk"
        case .projects: "Project Builds"
        case .uninstaller: "Uninstaller"
        case .leftovers: "Leftovers"
        case .largeFiles: "Large Files"
        case .duplicates: "Duplicates"
        case .storageMap: "Storage Map"
        case .startup: "Startup Items"
        case .memory: "Memory"
        case .maintenance: "Maintenance"
        case .history: "History"
        }
    }

    var symbol: String {
        switch self {
        case .overview: "gauge.with.dots.needle.33percent"
        case .junk: "wind"
        case .projects: "hammer"
        case .uninstaller: "xmark.app"
        case .leftovers: "questionmark.folder"
        case .largeFiles: "doc.badge.ellipsis"
        case .duplicates: "square.on.square"
        case .storageMap: "square.grid.3x3.topleft.filled"
        case .startup: "power"
        case .memory: "memorychip"
        case .maintenance: "wrench.and.screwdriver"
        case .history: "clock.arrow.circlepath"
        }
    }

    static let sections: [(title: String, tools: [Tool])] = [
        ("Clean", [.junk, .projects]),
        ("Apps", [.uninstaller, .leftovers]),
        ("Files", [.largeFiles, .duplicates, .storageMap]),
        ("System", [.startup, .memory, .maintenance]),
    ]
}

/// State shared by the whole app.
@MainActor @Observable
final class AppModel {
    /// The tool on screen. `-screen <name>` on the command line picks the first.
    var tool: Tool = UserDefaults.standard.string(forKey: "screen").flatMap(Tool.init) ?? .overview
    var space = VolumeSpace.current()

    let junk = ReviewModel(source: "Junk", selectsSafeItems: true) {
        await JunkScanner(exclusions: Preference.exclusions).scanCatalog()
    }
    let projects = ReviewModel(source: "Project Builds") {
        await JunkScanner(exclusions: Preference.exclusions).scanProjects(untouchedForDays: Preference.projectAge)
    }
    let leftovers = ReviewModel(source: "Leftovers") {
        await AppInventory(exclusions: Preference.exclusions).leftovers()
    }
    let largeFiles = ReviewModel(source: "Large Files") {
        let files = await FileFinder(exclusions: Preference.exclusions)
            .largeFiles(minimumSize: Preference.largeFileSize)
        guard !files.isEmpty else { return [] }
        return [ScanGroup(id: "large", title: "Largest Files", detail: "These are your own files. Check each one before removing it.",
                          symbol: "doc", items: files)]
    }

    func refreshSpace() { space = VolumeSpace.current() }
}

/// Names and values of the app's settings.
enum Preference {
    static let showsMenuBarItem = "showsMenuBarItem"
    static let excludedFolders = "excludedFolders"
    static let projectAgeInDays = "projectAgeInDays"
    static let largeFileMegabytes = "largeFileMegabytes"

    static var exclusions: [String] {
        get { UserDefaults.standard.stringArray(forKey: excludedFolders) ?? [] }
        set { UserDefaults.standard.set(newValue, forKey: excludedFolders) }
    }
    static var projectAge: Int {
        let days = UserDefaults.standard.integer(forKey: projectAgeInDays)
        return days > 0 ? days : 30
    }
    static var largeFileSize: Int64 {
        let megabytes = UserDefaults.standard.integer(forKey: largeFileMegabytes)
        return Int64(megabytes > 0 ? megabytes : 100) * 1_000_000
    }
}
