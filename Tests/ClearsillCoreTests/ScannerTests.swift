// SPDX-License-Identifier: GPL-3.0-only
// Part of Clearsill.

import CoreGraphics
import Foundation
import Testing
@testable import ClearsillCore

@Suite struct ScannerTests {
    let home: TestHome
    init() throws { home = try TestHome() }

    @Test func listsEachCacheOnceUnderItsOwnTarget() async throws {
        try home.file("Library/Caches/com.example.app/data")
        try home.file("Library/Caches/com.apple.bird/data")
        try home.file("Library/Caches/Google/Chrome/Default/Cache/data")
        try home.file("Library/Application Support/Google/Chrome/Profile 1/Service Worker/CacheStorage/data")
        try home.file("Library/Application Support/Google/Chrome/Profile 1/Bookmarks")
        let items = await JunkScanner(locations: home.locations).scanCatalog().flatMap(\.items)
        #expect(Set(items.map { $0.path.replacingOccurrences(of: home.path, with: "") }) == [
            "/Library/Caches/com.example.app", "/Library/Caches/Google/Chrome",
            "/Library/Application Support/Google/Chrome/Profile 1/Service Worker/CacheStorage",
        ])
        #expect(items.filter { $0.path.contains("Google") }.allSatisfy { $0.owners == ["com.google.Chrome"] })
    }

    /// Creates one example of every pattern, and expects each to be found once.
    @Test func everyCatalogEntryIsFound() async throws {
        var expected: [String: String] = [:]
        for target in CleanupCatalog.all {
            for pattern in target.patterns {
                let relative = pattern.dropFirst(2).replacingOccurrences(of: "*", with: "Example")
                let isFile = target.category == .installers
                try home.file(isFile ? relative : relative + "/data")
                try home.age(relative, days: 60)
                expected[home.path + "/" + relative] = target.id
            }
        }
        let items = await JunkScanner(locations: home.locations).scanCatalog().flatMap(\.items)
        let found = Dictionary(grouping: items, by: \.path)
        for (path, target) in expected {
            #expect(found[path]?.map(\.scope) == [.catalog(targetID: target)], "\(target): \(path)")
        }
        #expect(items.count == expected.count)
    }

    @Test func breakdownCountsEverythingOnce() async throws {
        let text = String(repeating: "x", count: 100_000)
        for path in ["Documents/a", "Desktop/b", "Downloads/c", "Movies/d", ".npm/e", "Library/Developer/f",
                     "Library/Caches/g", "Code/h", "Applications/A.app/i"] { try home.file(path, text) }
        var sizes: [StorageCategory: Int64] = [:]
        for await (category, size) in StorageBreakdown.measure(home.locations) { sizes[category] = size }
        #expect(sizes.count == StorageCategory.allCases.count)
        #expect(sizes.values.allSatisfy { $0 >= 100_000 })
        #expect(sizes[.documents]! >= 200_000 && sizes[.developer]! >= 200_000 && sizes[.appData]! < 200_000)
        #expect(sizes.values.reduce(0, +) <= FileWalker.size(of: home.path))
    }

    @Test func installersMustBeOld() async throws {
        try home.file("Downloads/new.dmg")
        try home.file("Downloads/old.dmg", daysOld: 40)
        try home.file("Downloads/old.txt", daysOld: 40)
        let items = await JunkScanner(locations: home.locations).scanCatalog().flatMap(\.items)
        #expect(items.map(\.name) == ["old.dmg"])
        #expect(items.first?.risk == .review)
    }

    @Test func projectFoldersNeedEvidenceAndAge() async throws {
        try home.file("Code/site/package.json", "{}")
        try home.file("Code/site/node_modules/a/index.js")
        try home.age("Code/site/node_modules", days: 60)
        try home.file("Code/fresh/package.json", "{}")
        try home.file("Code/fresh/node_modules/a/index.js")
        // Named like build folders, with nothing to prove it.
        for name in ["target", "build", "vendor", "bin", "Library"] {
            try home.file("Documents/work/\(name)/thesis.txt")
            try home.age("Documents/work/\(name)", days: 60)
        }
        let items = await JunkScanner(locations: home.locations).scanProjects().flatMap(\.items)
        #expect(items.map(\.name) == ["site/node_modules"])
    }

    @Test func leftoversSkipInstalledAppsAndTheirDevelopers() async throws {
        try home.app("Example", id: "com.example.app")
        for id in ["com.example.app", "com.example.other", "com.gone.app", "com.apple.thing", "com.1password.x"] {
            try home.file("Library/Preferences/\(id).plist")
        }
        try home.file("Library/Application Support/Google/data")
        let groups = await AppInventory(locations: home.locations).leftovers()
        #expect(groups.map(\.id) == ["com.gone.app"])
    }

    @Test func findsAllFilesOfAnAppAndNoOthers() async throws {
        try home.app("Notion", id: "notion.id.app")
        try home.file("Library/Application Support/Notion/data")
        try home.file("Library/Application Support/Notion Calendar/data")
        try home.file("Library/Application Support/Vendor/Notion/data")
        try home.file("Library/Preferences/notion.id.app.plist")
        try home.file("Library/Group Containers/TEAM.notion.id.app/data")
        try home.file("Library/Containers/notion.id.app2/data")
        let inventory = AppInventory(locations: home.locations)
        let app = try #require(await inventory.removableApps().first)
        let paths = await inventory.files(of: app).map { $0.path.replacingOccurrences(of: home.path + "/", with: "") }
        #expect(Set(paths) == [
            "Applications/Notion.app", "Library/Application Support/Notion",
            "Library/Application Support/Vendor/Notion", "Library/Preferences/notion.id.app.plist",
            "Library/Group Containers/TEAM.notion.id.app",
        ])
    }

    @Test func duplicatesCompareContentAndIgnoreHardLinks() async throws {
        let text = String(repeating: "x", count: 200_000)
        try home.file("Documents/a.bin", text, daysOld: 2)
        try home.file("Documents/b.bin", text)
        // Same size, and the same at both ends, but different in the middle.
        try home.file("Documents/c.bin", text.prefix(100_000) + "y" + text.prefix(99_999))
        try FileManager.default.linkItem(atPath: home.path + "/Documents/a.bin", toPath: home.path + "/Documents/link.bin")
        let groups = await FileFinder(locations: home.locations).duplicates(in: home.locations.home, minimumSize: 1)
        #expect(groups.count == 1)
        let names = Set(groups[0].files.map(\.name))
        #expect(names.count == 2 && names.contains("b.bin") && !names.contains("c.bin"))
    }

    @Test func largeFilesRespectTheThreshold() async throws {
        try home.file("Movies/big.mov", String(repeating: "x", count: 300_000))
        try home.file("Movies/small.mov")
        try home.file("Library/big.db", String(repeating: "x", count: 300_000))
        let files = await FileFinder(locations: home.locations).largeFiles(minimumSize: 200_000)
        #expect(files.map(\.name) == ["big.mov"])
    }

    @Test func startupItemsReportMissingPrograms() throws {
        func agent(_ label: String, _ program: String) throws {
            let data = try PropertyListSerialization.data(
                fromPropertyList: ["Label": label, "ProgramArguments": [program]], format: .xml, options: 0)
            try home.file("Library/LaunchAgents/\(label).plist", String(decoding: data, as: UTF8.self))
        }
        try agent("com.example.good", "/usr/bin/true")
        try agent("com.example.missing", "/nowhere/tool")
        try agent("com.example.external", "/Volumes/Drive/tool")
        let orphans = StartupItems.all(in: home.locations).filter(\.isOrphaned)
        #expect(orphans.map(\.label) == ["com.example.missing"])
    }

    @Test func measuringDoesNotFollowLinks() throws {
        try home.file("Documents/big.bin", String(repeating: "x", count: 500_000))
        try home.link("Folder/link", to: home.path + "/Documents")
        #expect(FileWalker.size(of: home.path + "/Folder") < 100_000)
    }
}

@Suite struct RuleTests {
    @Test func appNamesNeedAVersionAfterThem() {
        #expect(NameMatching.matchesAppName("DataSpell2026.2", "DataSpell"))
        #expect(!NameMatching.matchesAppName("NotionCalendar", "Notion"))
        #expect(!NameMatching.matchesAppName("Notion Calendar", "Notion"))
        #expect(!NameMatching.matchesAppName("Go", "Go"))
    }

    @Test func bundleIdentifiersMatchWholeWords() {
        #expect(NameMatching.containsBundle("group.com.foo.bar", "com.foo.bar"))
        #expect(!NameMatching.containsBundle("group.com.foo.bard", "com.foo.bar"))
        #expect(!NameMatching.matchesBundle("com.foo.bar2", "com.foo.bar"))
        #expect(!NameMatching.isBundleIdentifier("Google"))
    }

    @Test func containmentUsesWholeComponents() {
        #expect(PathRules.isInside("/a/b/c", orEqualTo: "/a/b"))
        #expect(!PathRules.isInside("/a/bc", orEqualTo: "/a/b"))
        #expect(!PathRules.isStrictlyInside("/a/b", "/a/b"))
        #expect(!PathRules.matches("/a/b/c", pattern: "/a/*"))
    }

    @Test func memoryIsGroupedByOutermostApp() {
        let apps = AppMemory.group([
            ("/Applications/A.app/Contents/MacOS/A", 10),
            ("/Applications/A.app/Contents/Frameworks/H.app/Contents/MacOS/H", 5), ("/usr/bin/tool", 99),
        ])
        #expect(apps.map(\.bytes) == [15])
        #expect(apps.first?.name == "A")
    }

    @Test func treemapFillsItsBounds() {
        let bounds = CGRect(x: 10, y: 20, width: 600, height: 400)
        let weights: [Double] = [600, 600, 400, 300, 200, 200, 100]
        let rectangles = Treemap.layout(weights, in: bounds)
        #expect(rectangles.count == weights.count)
        for (weight, rectangle) in zip(weights, rectangles) {
            #expect(abs(rectangle.width * rectangle.height - 100 * weight) < 0.01)
            #expect(bounds.insetBy(dx: -0.01, dy: -0.01).contains(rectangle))
        }
        #expect(Treemap.layout([], in: bounds).isEmpty)
        #expect(Treemap.layout([1], in: .zero) == [.zero])
    }
}
