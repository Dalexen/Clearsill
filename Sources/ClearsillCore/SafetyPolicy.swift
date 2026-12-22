// SPDX-License-Identifier: GPL-3.0-only
// Part of Clearsill.
//
// The approach (an allowlist, refusal of symbolic links, and a second look at the
// resolved path) comes from two projects:
//   - SafetyValidator in Dusty, Copyright (c) 2026 Toprak Yagcioglu, MIT License
//   - SafetyGuard in Mac Sai, Copyright (c) 2026 Mac Sai Contributors, BSD 3-Clause
// The code here was written for Clearsill.

import Foundation

/// Why an item was not removed.
public enum RemovalRefusal: Error, Equatable, Sendable, LocalizedError {
    case invalidPath
    case missing
    case changed
    case symbolicLink
    case protected
    case excluded
    case outOfScope
    case appRunning(String)
    case lastCopy
    case failed(String)

    public var errorDescription: String? {
        switch self {
        case .invalidPath: "The path is not valid."
        case .missing: "It is no longer there."
        case .changed: "It changed after the scan. Scan again to review it."
        case .symbolicLink: "It is reached through a link to another place."
        case .protected: "Clearsill never removes this location."
        case .excluded: "It is in your list of excluded folders."
        case .outOfScope: "It is outside the locations this tool may clean."
        case .appRunning(let name): "\(name) is open. Quit it and try again."
        case .lastCopy: "It is the only remaining copy."
        case .failed(let reason): reason
        }
    }
}

/// Decides whether a path may be removed.
///
/// Every removal in Clearsill passes through ``check(path:scope:)``. A path is
/// refused unless a rule allows it, and the protected locations are refused even
/// when a rule would allow them.
public struct SafetyPolicy: Sendable {
    public let locations: Locations
    /// Folders the user has asked Clearsill to leave alone.
    public let exclusions: [String]

    public init(locations: Locations = .current, exclusions: [String] = []) {
        self.locations = locations
        self.exclusions = exclusions
    }

    /// Locations refused together with everything inside them.
    static let sealed = [
        "Library/Keychains", "Library/Mail", "Library/Messages", "Library/Mobile Documents",
        "Library/CloudStorage", "Library/Calendars", "Library/Accounts", "Library/Safari", "Library/Photos",
        "Library/Application Support/AddressBook", "Library/Application Support/MobileSync",
        "Library/Application Support/Clearsill", "Library/Application Support/com.apple.TCC",
        ".ssh", ".gnupg", ".aws", ".kube", ".config", ".password-store",
    ]

    /// Extensions of folders that macOS presents as a single document.
    static let packageExtensions: Set<String> = [
        "app", "photoslibrary", "fcpbundle", "imovielibrary", "tvlibrary", "musiclibrary", "logicx", "band",
        "sparsebundle", "rtfd", "pages", "numbers", "key", "bundle", "framework", "xcodeproj", "xcarchive",
        "lrlibrary", "lrdata", "aplibrary", "vmwarevm", "pvm", "utm",
    ]

    /// Throws a ``RemovalRefusal`` unless the item may be removed now.
    public func check(path: String, scope: RemovalScope) throws(RemovalRefusal) {
        guard path.hasPrefix("/"), !path.contains("\0"),
              !path.split(separator: "/").contains(where: { $0 == ".." || $0 == "." })
        else { throw .invalidPath }

        guard let identity = FileIdentity(path: path) else { throw .missing }
        if identity.isSymbolicLink { throw .symbolicLink }

        // A link higher up could redirect the removal somewhere else entirely, so
        // the resolved path has to be the path that was shown to the user.
        guard let resolved = PathRules.realPath(path) else { throw .missing }
        guard resolved.compare(path, options: [.caseInsensitive]) == .orderedSame
                || resolved.precomposedStringWithCanonicalMapping
                    == path.precomposedStringWithCanonicalMapping
        else { throw .symbolicLink }

        if isProtected(path) { throw .protected }
        if exclusions.contains(where: { PathRules.isInside(path, orEqualTo: $0) || PathRules.isInside($0, orEqualTo: path) }) {
            throw .excluded
        }
        guard isAllowed(path, identity: identity, scope: scope) else { throw .outOfScope }
    }

    /// Whether the path is a location that is never removed.
    func isProtected(_ path: String) -> Bool {
        let home = locations.home.path
        // The home folder, anything containing it, and its direct children.
        if PathRules.isInside(home, orEqualTo: path) { return true }
        if PathRules.isStrictlyInside(path, home) {
            let depth = PathRules.components(path).count - PathRules.components(home).count
            let isTopLevelFolder = depth == 1 && FileIdentity(path: path)?.isDirectory == true
            let isLibraryFolder = depth == 2 && PathRules.isInside(path, orEqualTo: locations.library.path)
            if isTopLevelFolder || isLibraryFolder { return true }
            return Self.sealed.contains { sealed in
                let folder = home + "/" + sealed
                return PathRules.isInside(path, orEqualTo: folder) || PathRules.isInside(folder, orEqualTo: path)
            }
        }
        // Outside the home folder, only apps can ever be removed.
        return !locations.applicationFolders.contains { PathRules.isStrictlyInside(path, $0.path) }
    }

    private func isAllowed(_ path: String, identity: FileIdentity, scope: RemovalScope) -> Bool {
        let url = URL(filePath: path)
        let name = url.lastPathComponent
        let parent = url.deletingLastPathComponent().path

        switch scope {
        case .catalog(let id):
            guard let target = CleanupCatalog.target(id: id),
                  target.patterns.contains(where: { PathRules.matches(path, pattern: locations.expand($0)) })
            else { return false }
            return !CleanupCatalog.isClaimed(path, fromCatchAll: id, locations: locations)
                && (id != "app-caches" || !ProtectedApps.isDataProtected(name))

        case .projectArtifact:
            return PathRules.isStrictlyInside(path, locations.home.path)
                && !PathRules.isInside(path, orEqualTo: locations.library.path)
                && ProjectFolder.identify(url) != nil

        case .userFile:
            guard !identity.isDirectory, PathRules.isStrictlyInside(path, locations.home.path),
                  !PathRules.isInside(path, orEqualTo: locations.library.path) else { return false }
            let folders = PathRules.components(path).dropFirst(PathRules.components(locations.home.path).count)
            return folders.allSatisfy { !$0.hasPrefix(".") }
                && folders.dropLast().allSatisfy {
                    !Self.packageExtensions.contains((String($0) as NSString).pathExtension.lowercased())
                }

        case .application:
            guard identity.isDirectory, url.pathExtension.lowercased() == "app",
                  locations.applicationFolders.contains(where: { PathRules.isStrictlyInside(path, $0.path) }),
                  !PathRules.components(parent).contains(where: { $0.lowercased().hasSuffix(".app") }),
                  let id = Bundle(url: url)?.bundleIdentifier else { return false }
            return !ProtectedApps.isUninstallProtected(id)

        case .applicationData(let bundleID, let appName):
            if let bundleID, ProtectedApps.isUninstallProtected(bundleID) { return false }
            return LibraryFolder.allCases.contains { folder in
                let root = locations.library.appending(path: folder.rawValue).path
                guard folder.owns(name, bundleID: bundleID, appName: appName) else { return false }
                if parent == root { return true }
                // One level down, for developers that group their apps in a folder.
                return folder.allowsAppName && url.deletingLastPathComponent().deletingLastPathComponent().path == root
            }

        case .launchAgent:
            return parent == locations.library.appending(path: "LaunchAgents").path
                && url.pathExtension == "plist" && !name.lowercased().hasPrefix("com.apple.")
        }
    }
}
