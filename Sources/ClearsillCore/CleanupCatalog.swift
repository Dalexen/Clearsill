// SPDX-License-Identifier: GPL-3.0-only
// Part of Clearsill.
//
// The list of locations is based on Dusty's CleanupTargetRegistry
// (https://github.com/yagcioglutoprak/dusty), Copyright (c) 2026 Toprak
// Yagcioglu, MIT License. The Xcode locations also draw on HeminWon/CleanMyMac
// (MIT). The structure and the wildcard patterns are Clearsill's own.
// See LICENSES/ for the full licence texts.

import Foundation

/// A known location holding files that can be recreated.
public struct CleanupTarget: Identifiable, Hashable, Sendable {
    /// The heading a target is listed under.
    public enum Category: String, CaseIterable, Sendable {
        case apps, browsers, developer, logs, installers

        public var title: String {
            switch self {
            case .apps: "App Caches"
            case .browsers: "Browser Caches"
            case .developer: "Developer Files"
            case .logs: "Logs and Reports"
            case .installers: "Old Installers"
            }
        }

        public var detail: String {
            switch self {
            case .apps: "Temporary files that apps rebuild when they need them."
            case .browsers: "Saved copies of web pages. Logins, history and bookmarks are not included."
            case .developer: "Build products, package downloads and device files from development tools."
            case .logs: "Diagnostic records, useful only while investigating a problem."
            case .installers: "Disk images and packages in Downloads that are more than 30 days old."
            }
        }

        public var symbol: String {
            switch self {
            case .apps: "square.stack.3d.up"
            case .browsers: "globe"
            case .developer: "hammer"
            case .logs: "doc.text"
            case .installers: "shippingbox"
            }
        }
    }

    public let id: String
    public let name: String
    public let note: String
    public let category: Category
    public let risk: Risk
    /// Exact paths that may be removed. `~` is the home folder and `*` stands
    /// for any run of characters within a single path component.
    public let patterns: [String]
    /// Apps that must be closed first.
    public let owners: [String]
    /// Only list items untouched for this many days.
    public let minimumAgeInDays: Int?

    init(_ id: String, _ name: String, _ category: Category, _ risk: Risk, _ note: String,
         owners: [String] = [], minimumAgeInDays: Int? = nil, _ patterns: [String]) {
        self.id = id
        self.name = name
        self.note = note
        self.category = category
        self.risk = risk
        self.patterns = patterns
        self.owners = owners
        self.minimumAgeInDays = minimumAgeInDays
    }
}

/// Every location the Junk scan may touch.
///
/// This list is also the allowlist: ``SafetyPolicy`` refuses to remove a
/// catalogue item whose path does not match one of its target's patterns.
public enum CleanupCatalog {
    public static func target(id: String) -> CleanupTarget? { byID[id] }
    private static let byID = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    /// Cache folders used by apps built on Chromium or Electron. None of them
    /// holds settings, sign-ins or documents.
    private static func chromiumCaches(_ folder: String) -> [String] {
        ["Cache", "Code Cache", "GPUCache", "DawnGraphiteCache", "DawnWebGPUCache", "Service Worker/CacheStorage"]
            .map { "~/Library/Application Support/\(folder)/\($0)" }
    }

    private static let rebuilt = "Rebuilt by the app the next time it runs."
    private static let downloaded = "Downloaded again when a project needs it."

    public static let all: [CleanupTarget] = [
        // MARK: Apps
        CleanupTarget("app-caches", "App Caches", .apps, "Rebuilt by the app the next time it runs.",
                      ["~/Library/Caches/*"]),
        CleanupTarget("slack", "Slack", .apps, rebuilt, owners: ["com.tinyspeck.slackmacgap"],
                      chromiumCaches("Slack")),
        CleanupTarget("discord", "Discord", .apps, rebuilt, owners: ["com.hnc.Discord"],
                      chromiumCaches("discord")),
        CleanupTarget("notion", "Notion", .apps, rebuilt, owners: ["notion.id"], chromiumCaches("Notion")),
        CleanupTarget("signal", "Signal", .apps, rebuilt, owners: ["org.whispersystems.signal-desktop"],
                      chromiumCaches("Signal")),
        CleanupTarget("obsidian", "Obsidian", .apps, rebuilt, owners: ["md.obsidian"], chromiumCaches("obsidian")),
        CleanupTarget("vscode", "Visual Studio Code", .apps, rebuilt, owners: ["com.microsoft.VSCode"],
                      chromiumCaches("Code") + ["~/Library/Application Support/Code/CachedData"]),
        CleanupTarget("cursor", "Cursor", .apps, rebuilt, owners: ["com.todesktop.230313mzl4w4u92"],
                      chromiumCaches("Cursor") + ["~/Library/Application Support/Cursor/CachedData"]),
        CleanupTarget("teams", "Microsoft Teams", .apps, rebuilt, owners: ["com.microsoft.teams2"],
                      ["~/Library/Containers/com.microsoft.teams2/Data/Library/Caches/*"]),
        CleanupTarget("zoom", "Zoom Updates", .apps, "Update installers Zoom has already used.",
                      owners: ["us.zoom.xos"], ["~/Library/Application Support/zoom.us/AutoUpdater"]),

        // MARK: Browsers
        CleanupTarget("chrome", "Google Chrome", .browsers, rebuilt, owners: ["com.google.Chrome"], [
            "~/Library/Caches/Google/Chrome",
            "~/Library/Application Support/Google/Chrome/*/Service Worker/CacheStorage",
        ]),
        CleanupTarget("edge", "Microsoft Edge", .browsers, rebuilt, owners: ["com.microsoft.edgemac"], [
            "~/Library/Caches/Microsoft Edge",
            "~/Library/Application Support/Microsoft Edge/*/Service Worker/CacheStorage",
        ]),
        CleanupTarget("brave", "Brave", .browsers, rebuilt, owners: ["com.brave.Browser"],
                      ["~/Library/Caches/BraveSoftware/Brave-Browser"]),
        CleanupTarget("arc", "Arc", .browsers, rebuilt, owners: ["company.thebrowser.Browser"],
                      ["~/Library/Caches/Arc"]),
        CleanupTarget("firefox", "Firefox", .browsers, rebuilt, owners: ["org.mozilla.firefox"],
                      ["~/Library/Caches/Firefox/Profiles/*"]),
        CleanupTarget("safari", "Safari", .browsers, rebuilt, owners: ["com.apple.Safari"],
                      ["~/Library/Caches/com.apple.Safari"]),

        // MARK: Developer tools
        CleanupTarget("derived-data", "Xcode Derived Data", .developer,
                      "Rebuilt the next time the project is built.",
                      owners: ["com.apple.dt.Xcode"], ["~/Library/Developer/Xcode/DerivedData/*"]),
        CleanupTarget("xcode-docs", "Xcode Documentation Index", .developer, "Xcode builds this index again.",
                      owners: ["com.apple.dt.Xcode"], ["~/Library/Developer/Xcode/UserData/DocumentationIndex"]),
        CleanupTarget("device-support", "Device Support", .developer, .review,
                      "Copied again from a device the next time it is connected.",
                      owners: ["com.apple.dt.Xcode"], ["~/Library/Developer/Xcode/* DeviceSupport/*"]),
        CleanupTarget("simulator-caches", "Simulator Caches", .developer, "Rebuilt by the simulator.",
                      owners: ["com.apple.iphonesimulator"], ["~/Library/Developer/CoreSimulator/Caches/*"]),
        CleanupTarget("xcode-archives", "Xcode Archives", .developer, .personal,
                      "May be the only copy of an app you shipped, and of its debug symbols.",
                      ["~/Library/Developer/Xcode/Archives/*/*.xcarchive"]),
        CleanupTarget("homebrew", "Homebrew Downloads", .developer, downloaded, ["~/Library/Caches/Homebrew"]),
        CleanupTarget("swiftpm", "Swift Package Manager", .developer, .review, downloaded,
                      ["~/Library/Caches/org.swift.swiftpm"]),
        CleanupTarget("cocoapods", "CocoaPods", .developer, .review, downloaded, ["~/Library/Caches/CocoaPods"]),
        CleanupTarget("npm", "npm", .developer, .review, downloaded, ["~/.npm/_cacache"]),
        CleanupTarget("yarn", "Yarn", .developer, .review, downloaded, ["~/Library/Caches/Yarn", "~/.yarn/cache"]),
        CleanupTarget("bun", "Bun", .developer, .review, downloaded, ["~/.bun/install/cache"]),
        CleanupTarget("deno", "Deno", .developer, .review, downloaded, ["~/Library/Caches/deno"]),
        CleanupTarget("python", "Python Packages", .developer, .review, downloaded,
                      ["~/Library/Caches/pip", "~/Library/Caches/uv", "~/.cache/pip", "~/.cache/uv"]),
        CleanupTarget("cargo", "Cargo", .developer, .review, downloaded, ["~/.cargo/registry/cache"]),
        CleanupTarget("go", "Go", .developer, .review, downloaded,
                      ["~/Library/Caches/go-build", "~/go/pkg/mod/cache/download"]),
        CleanupTarget("gradle", "Gradle", .developer, .review, downloaded, ["~/.gradle/caches"]),
        CleanupTarget("composer", "Composer", .developer, .review, downloaded,
                      ["~/Library/Caches/composer", "~/.composer/cache"]),
        CleanupTarget("cypress", "Cypress", .developer, .review, downloaded, ["~/Library/Caches/Cypress"]),
        CleanupTarget("jetbrains", "JetBrains Caches", .developer, .review,
                      "Indexes are rebuilt when a project opens, which can take a while.",
                      ["~/Library/Caches/JetBrains/*"]),
        CleanupTarget("ai-models", "AI Models", .developer, .personal,
                      "Large downloads. Models you made or tuned yourself cannot be downloaded again.",
                      ["~/.cache/huggingface/hub/models--*", "~/.cache/torch/hub", "~/.cache/whisper",
                       "~/.lmstudio/models/*"]),

        // MARK: Logs
        CleanupTarget("logs", "App Logs", .logs, "Older than a week. Apps start new logs as needed.",
                      minimumAgeInDays: 7, ["~/Library/Logs/*"]),
        CleanupTarget("crash-reports", "Crash Reports", .logs, "Reports of past app crashes.",
                      minimumAgeInDays: 7, ["~/Library/Logs/DiagnosticReports/*"]),

        // MARK: Installers
        CleanupTarget("installers", "Old Installers", .installers, .review,
                      "Check that you no longer need it, or can download it again.", minimumAgeInDays: 30,
                      ["~/Downloads/*.dmg", "~/Downloads/*.pkg", "~/Downloads/*.xip"]),
    ]
}

extension CleanupTarget {
    /// Convenience for the most common case, where the risk is `.safe`.
    init(_ id: String, _ name: String, _ category: Category, _ note: String,
         owners: [String] = [], minimumAgeInDays: Int? = nil, _ patterns: [String]) {
        self.init(id, name, category, .safe, note, owners: owners, minimumAgeInDays: minimumAgeInDays, patterns)
    }
}

extension CleanupCatalog {
    /// Targets whose patterns cover a whole folder of otherwise unknown items.
    static let catchAllTargets: Set<String> = ["app-caches", "logs"]

    /// Whether a more specific target lists `path`, or something inside it.
    ///
    /// Without this, a catch-all pattern such as `~/Library/Caches/*` would also
    /// pick up folders that have their own entry, and lose that entry's check for
    /// running apps.
    static func isClaimed(_ path: String, fromCatchAll id: String, locations: Locations) -> Bool {
        guard catchAllTargets.contains(id) else { return false }
        let folder = PathRules.components(path)
        return all.contains { target in
            !catchAllTargets.contains(target.id) && target.patterns.contains { pattern in
                let expected = PathRules.components(locations.expand(pattern))
                guard expected.count >= folder.count else { return false }
                let prefix = "/" + expected.prefix(folder.count).joined(separator: "/")
                return PathRules.matches(path, pattern: prefix)
            }
        }
    }
}
