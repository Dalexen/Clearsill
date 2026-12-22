// SPDX-License-Identifier: GPL-3.0-only
// Part of Clearsill.
//
// Flagging startup items whose program is missing is an idea from the feature list
// in MacBroom's README and from Mac Sai (BSD 3-Clause). The code is Clearsill's own.

import Foundation

/// A background program that macOS starts automatically.
public struct StartupItem: Identifiable, Hashable, Sendable {
    public enum Kind: String, Sendable {
        case userAgent = "Starts when you log in"
        case sharedAgent = "Starts when anyone logs in"
        case daemon = "Runs in the background for the whole Mac"
    }

    public let path: String
    public let label: String
    public let program: String?
    public let kind: Kind
    /// Whether the program it starts no longer exists.
    public let isOrphaned: Bool

    public var id: String { path }
    /// Only items in the home folder can be removed without a password.
    public var isRemovable: Bool { kind == .userAgent }

    public var scanItem: ScanItem? {
        ScanItem(path: path, name: label, note: kind.rawValue, risk: .review, scope: .launchAgent)
    }
}

public enum StartupItems {
    /// Startup items that do not come with macOS.
    public static func all(in locations: Locations = .current) -> [StartupItem] {
        var folders: [(String, StartupItem.Kind)] = [
            (locations.library.appending(path: "LaunchAgents").path, .userAgent),
        ]
        if !locations.isSandboxed {
            folders += [("/Library/LaunchAgents", .sharedAgent), ("/Library/LaunchDaemons", .daemon)]
        }
        return folders.flatMap { folder, kind in
            ((try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []).compactMap { name in
                guard name.hasSuffix(".plist"), !name.hasPrefix("com.apple.") else { return nil }
                return item(at: folder + "/" + name, kind: kind)
            }
        }.sorted { ($0.isOrphaned ? 0 : 1, $0.label.lowercased()) < ($1.isOrphaned ? 0 : 1, $1.label.lowercased()) }
    }

    static func item(at path: String, kind: StartupItem.Kind) -> StartupItem? {
        guard let data = FileManager.default.contents(atPath: path),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        else { return nil }
        let program = plist["Program"] as? String ?? (plist["ProgramArguments"] as? [String])?.first
        // Without an absolute path the program is looked up at launch, so its
        // absence cannot be established here. Neither can that of one on a drive
        // that is not connected.
        let isMissing = program.map {
            $0.hasPrefix("/") && !$0.hasPrefix("/Volumes/") && !FileManager.default.fileExists(atPath: $0)
        } ?? false
        return StartupItem(
            path: path,
            label: plist["Label"] as? String ?? ((path as NSString).lastPathComponent as NSString).deletingPathExtension,
            program: program, kind: kind, isOrphaned: isMissing)
    }
}
