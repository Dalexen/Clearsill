// SPDX-License-Identifier: GPL-3.0-only
// Part of Clearsill.

import Foundation

/// The kinds of storage shown in the overview chart.
public enum StorageCategory: String, CaseIterable, Codable, Sendable, Identifiable {
    case apps, developer, documents, downloads, media, appData, other

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .apps: "Apps"
        case .developer: "Developer"
        case .documents: "Documents"
        case .downloads: "Downloads"
        case .media: "Media"
        case .appData: "App Data"
        case .other: "Other Files"
        }
    }

    public var detail: String {
        switch self {
        case .apps: "Applications folders"
        case .developer: "Xcode data, and hidden folders of command line tools"
        case .documents: "Documents and Desktop"
        case .downloads: "Downloads"
        case .media: "Pictures, Movies and Music"
        case .appData: "The rest of your Library folder"
        case .other: "Everything else in your home folder, including the Trash"
        }
    }

    /// The category of an item directly in the home folder, or nil for the
    /// Library folder, which is divided further.
    static func ofHomeItem(named name: String) -> StorageCategory? {
        switch name {
        case "Library": nil
        case "Applications": .apps
        case "Documents", "Desktop": .documents
        case "Downloads": .downloads
        case "Pictures", "Movies", "Music": .media
        case ".Trash": .other
        default: name.hasPrefix(".") ? .developer : .other
        }
    }
}

/// Measures the home folder and apps by category.
public enum StorageBreakdown {
    /// Yields each category's size as soon as it is known, so that a chart can
    /// fill in while the rest is still being measured.
    public static func measure(_ locations: Locations = .current) -> AsyncStream<(StorageCategory, Int64)> {
        let folders = paths(in: locations)
        return AsyncStream { continuation in
            let task = Task.detached(priority: .userInitiated) {
                await withTaskGroup(of: Void.self) { group in
                    for category in StorageCategory.allCases {
                        group.addTask {
                            let sizes = await (folders[category] ?? []).concurrentMap(limit: 2) { FileWalker.size(of: $0) }
                            if !Task.isCancelled { continuation.yield((category, sizes.reduce(0, +))) }
                        }
                    }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// Assigns every folder to exactly one category, so nothing is counted twice.
    static func paths(in locations: Locations) -> [StorageCategory: [String]] {
        var result: [StorageCategory: [String]] = [:]
        let home = locations.home.path
        for name in (try? FileManager.default.contentsOfDirectory(atPath: home)) ?? [] {
            guard let category = StorageCategory.ofHomeItem(named: name) else { continue }
            result[category, default: []].append(home + "/" + name)
        }
        let library = locations.library.path
        for name in (try? FileManager.default.contentsOfDirectory(atPath: library)) ?? [] {
            result[name == "Developer" ? .developer : .appData, default: []].append(library + "/" + name)
        }
        if !locations.isSandboxed { result[.apps, default: []].append("/Applications") }
        return result
    }
}
