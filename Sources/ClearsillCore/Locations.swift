// SPDX-License-Identifier: GPL-3.0-only
// Part of Clearsill.

import Foundation

/// The folders Clearsill works in.
///
/// Every scanner takes a `Locations` value instead of asking the system for the
/// home folder. Tests, and the screenshots in the README, point it at a
/// disposable folder so they never read or change a real one.
public struct Locations: Sendable, Hashable {
    /// The user's home folder, with symbolic links resolved.
    public let home: URL
    /// Folders searched for removable apps.
    public let applicationFolders: [URL]
    /// Whether this is a stand-in home folder. System-wide sources such as
    /// Spotlight are skipped when it is.
    public let isSandboxed: Bool

    public var library: URL { home.appending(path: "Library") }
    public var trash: URL { home.appending(path: ".Trash") }
    /// Where Clearsill keeps its own history file.
    public var support: URL { library.appending(path: "Application Support/Clearsill") }

    /// Locations for the signed-in user, or for the folder named by the
    /// `CLEARSILL_HOME` environment variable when it is set.
    public static let current: Locations = {
        if let path = ProcessInfo.processInfo.environment["CLEARSILL_HOME"], path.hasPrefix("/") {
            return Locations(sandboxHome: URL(filePath: path, directoryHint: .isDirectory))
        }
        let home = FileManager.default.homeDirectoryForCurrentUser.resolvingSymlinksInPath()
        return Locations(
            home: home,
            applicationFolders: [
                URL(filePath: "/Applications"),
                URL(filePath: "/Applications/Utilities"),
                home.appending(path: "Applications"),
            ],
            isSandboxed: false
        )
    }()

    /// Locations rooted in a stand-in home folder.
    public init(sandboxHome: URL) {
        let home = URL(filePath: PathRules.realPath(sandboxHome.path) ?? sandboxHome.path,
                       directoryHint: .isDirectory)
        self.init(home: home, applicationFolders: [home.appending(path: "Applications")], isSandboxed: true)
    }

    private init(home: URL, applicationFolders: [URL], isSandboxed: Bool) {
        self.home = home
        self.applicationFolders = applicationFolders
        self.isSandboxed = isSandboxed
    }

    /// Replaces a leading `~` with the home folder.
    public func expand(_ pattern: String) -> String {
        guard pattern.hasPrefix("~/") else { return pattern }
        return home.path + pattern.dropFirst(1)
    }

    /// Shortens a path for display by replacing the home folder with `~`.
    public func abbreviate(_ path: String) -> String {
        guard path == home.path || path.hasPrefix(home.path + "/") else { return path }
        return "~" + path.dropFirst(home.path.count)
    }
}
