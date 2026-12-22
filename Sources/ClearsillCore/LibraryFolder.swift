// SPDX-License-Identifier: GPL-3.0-only
// Part of Clearsill.
//
// The list of folders follows Scanner.swift of Alyetama/Sweep
// (https://github.com/Alyetama/Sweep), Copyright (c) 2026 Alyetama, MIT License.

import Foundation

/// Folders in `~/Library` where apps keep their files.
enum LibraryFolder: String, CaseIterable, Sendable {
    case applicationSupport = "Application Support"
    case caches = "Caches"
    case logs = "Logs"
    case containers = "Containers"
    case applicationScripts = "Application Scripts"
    case groupContainers = "Group Containers"
    case httpStorages = "HTTPStorages"
    case webKit = "WebKit"
    case preferences = "Preferences"
    case savedState = "Saved Application State"
    case launchAgents = "LaunchAgents"

    var title: String {
        switch self {
        case .applicationSupport: "App data"
        case .caches: "Cache"
        case .logs: "Logs"
        case .containers: "App container"
        case .applicationScripts: "App scripts"
        case .groupContainers: "Shared container"
        case .httpStorages, .webKit: "Web data"
        case .preferences: "Settings"
        case .savedState: "Saved windows"
        case .launchAgents: "Startup item"
        }
    }

    /// Whether items here may be named after the app rather than its identifier.
    var allowsAppName: Bool { [.applicationSupport, .caches, .logs].contains(self) }

    /// The item name without the extension this folder adds.
    func identifier(from name: String) -> String? {
        let suffix = switch self {
        case .preferences, .launchAgents: ".plist"
        case .savedState: ".savedState"
        default: ""
        }
        guard name.hasSuffix(suffix) else { return nil }
        return String(name.dropLast(suffix.count))
    }

    /// Whether an item with this name belongs to the given app.
    func owns(_ name: String, bundleID: String?, appName: String?) -> Bool {
        guard let identifier = self.identifier(from: name) else { return false }
        switch self {
        case .groupContainers, .launchAgents:
            return NameMatching.containsBundle(identifier, bundleID)
        default:
            return NameMatching.matchesBundle(identifier, bundleID)
                || (allowsAppName && NameMatching.matchesAppName(identifier, appName))
        }
    }
}
