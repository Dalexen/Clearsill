// SPDX-License-Identifier: GPL-3.0-only
// Part of Clearsill.
//
// App discovery and leftover detection are adapted from Scanner.swift in
// Alyetama/Sweep (https://github.com/Alyetama/Sweep), Copyright (c) 2026
// Alyetama, MIT License. Modified for Clearsill in December 2026.

import CoreServices
import Foundation

/// An app that can be uninstalled.
public struct InstalledApp: Identifiable, Hashable, Sendable {
    public let path: String
    public let name: String
    public let bundleID: String
    public let version: String?
    public let size: Int64
    /// When Spotlight last recorded the app being opened.
    public let lastUsed: Date?

    public var id: String { path }
}

/// Finds installed apps, their files, and files left by apps that are gone.
public struct AppInventory: Sendable {
    let locations: Locations
    let policy: SafetyPolicy

    public init(locations: Locations = .current, exclusions: [String] = []) {
        self.locations = locations
        policy = SafetyPolicy(locations: locations, exclusions: exclusions)
    }

    // MARK: Installed apps

    /// Apps in the applications folders that Clearsill is allowed to remove.
    public func removableApps() async -> [InstalledApp] {
        let paths = Set(locations.applicationFolders.flatMap { Self.apps(in: $0.path) })
            .filter { (try? policy.check(path: $0, scope: .application)) != nil }
        let apps = await Array(paths).concurrentMap { path -> InstalledApp? in
            guard let bundle = Bundle(path: path), let id = bundle.bundleIdentifier else { return nil }
            return InstalledApp(
                path: path,
                name: ((path as NSString).lastPathComponent as NSString).deletingPathExtension,
                bundleID: id,
                version: bundle.infoDictionary?["CFBundleShortVersionString"] as? String,
                size: FileWalker.size(of: path),
                lastUsed: Self.lastUsed(path)
            )
        }
        return apps.compactMap { $0 }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// Apps directly in a folder, or one level down as with “Adobe Photoshop/…”.
    private static func apps(in folder: String) -> [String] {
        var found: [String] = []
        FileWalker.walk(folder) { file in
            guard file.depth > 0 else { return .proceed }
            if file.identity.isDirectory, file.name.lowercased().hasSuffix(".app") {
                found.append(file.path)
                return .skipDescendants
            }
            return file.depth >= 2 ? .skipDescendants : .proceed
        }
        return found
    }

    private static func lastUsed(_ path: String) -> Date? {
        guard let item = MDItemCreate(nil, path as CFString) else { return nil }
        return MDItemCopyAttribute(item, kMDItemLastUsedDate) as? Date
    }

    /// Identifiers of every app on this Mac, in lower case.
    ///
    /// This casts a wide net, because an app missing here would have its files
    /// reported as leftovers. Returns nil if the list cannot be trusted.
    func installedIdentifiers() -> Set<String>? {
        var folders = locations.applicationFolders.map(\.path)
        var paths: [String] = []
        if !locations.isSandboxed {
            folders += ["/System/Applications", "/System/Library/CoreServices", "/Library/Application Support"]
            // Spotlight knows about apps kept elsewhere, such as on the Desktop.
            guard let output = CommandRunner.output(
                "/usr/bin/mdfind", ["kMDItemContentTypeTree == 'com.apple.application-bundle'"]),
                !output.isEmpty else { return nil }
            paths = output.split(separator: "\n").map(String.init)
        }
        paths += folders.flatMap(Self.apps(in:))
        return Set(paths.compactMap { Bundle(path: $0)?.bundleIdentifier?.lowercased() })
    }

    // MARK: Files of one app

    /// The app and every file in the user's Library that belongs to it.
    ///
    /// Files outside the home folder, such as background services installed with an
    /// administrator password, are not listed because Clearsill cannot remove them.
    public func files(of app: InstalledApp) async -> [ScanItem] {
        var candidates: [(String, LibraryFolder)] = []
        for folder in LibraryFolder.allCases {
            let root = locations.library.appending(path: folder.rawValue).path
            for name in Self.names(in: root) {
                let path = root + "/" + name
                if folder.owns(name, bundleID: app.bundleID, appName: app.name) {
                    candidates.append((path, folder))
                } else if folder.allowsAppName, !NameMatching.isBundleIdentifier(name) {
                    // Some developers group their apps, as in “JetBrains/IntelliJIdea2026.1”.
                    candidates += Self.names(in: path)
                        .filter { folder.owns($0, bundleID: app.bundleID, appName: app.name) }
                        .map { (path + "/" + $0, folder) }
                }
            }
        }
        let scope = RemovalScope.applicationData(bundleID: app.bundleID, appName: app.name)
        let data = await candidates.concurrentMap { path, folder -> ScanItem? in
            guard (try? policy.check(path: path, scope: scope)) != nil else { return nil }
            return ScanItem(path: path, note: folder.title, risk: .review, scope: scope, owners: [app.bundleID])
        }.compactMap { $0 }.sorted { $0.size > $1.size }
        let bundle = ScanItem(path: app.path, note: "The app itself", size: app.size, risk: .review,
                              scope: .application, owners: [app.bundleID])
        return (bundle.map { [$0] } ?? []) + data
    }

    // MARK: Leftovers

    /// Files whose name identifies an app that is no longer installed.
    ///
    /// Items are skipped when any app from the same developer is installed, since
    /// suites often share files under identifiers of their own.
    public func leftovers() async -> [ScanGroup] {
        guard let installed = installedIdentifiers() else { return [] }
        let vendors = Set(installed.map(NameMatching.vendor(of:)))
        let folders: [LibraryFolder] = [.applicationSupport, .caches, .logs, .containers, .httpStorages, .webKit,
                                        .preferences, .savedState]
        var candidates: [(id: String, path: String, folder: LibraryFolder)] = []
        for folder in folders {
            let root = locations.library.appending(path: folder.rawValue).path
            for name in Self.names(in: root) {
                guard let id = folder.identifier(from: name), NameMatching.isBundleIdentifier(id),
                      !ProtectedApps.isDataProtected(id), !NameMatching.isOwned(id, by: installed),
                      !vendors.contains(NameMatching.vendor(of: id)) else { continue }
                candidates.append((id, root + "/" + name, folder))
            }
        }
        let measured = await candidates.concurrentMap { id, path, folder -> (String, ScanItem)? in
            let scope = RemovalScope.applicationData(bundleID: id, appName: nil)
            guard (try? policy.check(path: path, scope: scope)) != nil,
                  let item = ScanItem(path: path, note: folder.title, risk: .review, scope: scope, owners: [id])
            else { return nil }
            return (id.lowercased(), item)
        }.compactMap { $0 }
        return Dictionary(grouping: measured, by: \.0).map { id, items in
            ScanGroup(id: id, title: id, detail: "No installed app uses this identifier.",
                      symbol: "questionmark.app", items: items.map(\.1))
        }.sorted { $0.size > $1.size }
    }

    private static func names(in folder: String) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []).sorted()
    }
}
