// SPDX-License-Identifier: GPL-3.0-only
// Part of Clearsill.

import Foundation
import Testing
@testable import ClearsillCore

@Suite struct SafetyPolicyTests {
    let home: TestHome
    let caches = RemovalScope.catalog(targetID: "app-caches")

    init() throws { home = try TestHome() }

    @Test func allowsACacheFolder() throws {
        try home.file("Library/Caches/com.example.app/data")
        #expect(home.refusal(home.path + "/Library/Caches/com.example.app", caches) == nil)
    }

    @Test func refusesPathsOutsideTheTargetsPattern() throws {
        try home.file("Library/Caches/com.example.app/data")
        // Deeper than the pattern allows.
        #expect(home.refusal(home.path + "/Library/Caches/com.example.app/data", caches) == .outOfScope)
        let document = try home.file("Documents/report.txt")
        #expect(home.refusal(document, caches) == .outOfScope)
        #expect(home.refusal(document, .catalog(targetID: "unknown")) == .outOfScope)
    }

    @Test(arguments: ["", "relative/path", "/tmp/../etc", "/tmp/\0"])
    func refusesMalformedPaths(path: String) {
        #expect(home.refusal(path, .userFile) == .invalidPath)
    }

    @Test func refusesSymbolicLinks() throws {
        let document = try home.file("Documents/report.txt")
        try home.link("Library/Caches/com.example.link", to: document)
        #expect(home.refusal(home.path + "/Library/Caches/com.example.link", caches) == .symbolicLink)
    }

    @Test func refusesPathsThatPassThroughALink() throws {
        // The whole Caches folder has been redirected to Documents.
        try home.file("Documents/com.example.app/thesis.txt")
        try home.link("Library/Caches", to: home.path + "/Documents")
        #expect(home.refusal(home.path + "/Library/Caches/com.example.app", caches) == .symbolicLink)
    }

    @Test(arguments: [
        "Library/Keychains/login.keychain-db", "Library/Mail/V10/message.emlx", "Library/Messages/chat.db",
        "Library/Mobile Documents/com~apple~CloudDocs/file.txt", ".ssh/id_ed25519", ".gnupg/key",
        "Library/Application Support/MobileSync/Backup/a/file",
    ])
    func refusesSealedLocations(relative: String) throws {
        let path = try home.file(relative)
        let scopes: [RemovalScope] = [.userFile, caches, .projectArtifact, .launchAgent, .application,
                                      .applicationData(bundleID: "com.example.app", appName: "Example")]
        for scope in scopes { #expect(home.refusal(path, scope) == .protected) }
    }

    @Test(arguments: ["Documents", "Desktop", "Library", "Library/Caches", "Library/Application Support"])
    func refusesTopLevelFolders(relative: String) throws {
        try home.file(relative + "/file")
        #expect(home.refusal(home.path + "/" + relative, .userFile) == .protected)
    }

    @Test(arguments: ["/", "/System", "/usr/bin/true", "/Library", "/Users", "/etc/hosts"])
    func refusesSystemPaths(path: String) throws {
        let refusal = home.refusal(path, .userFile)
        #expect(refusal == .protected || refusal == .symbolicLink)
    }

    @Test func refusesTheHomeFolderAndItsParents() {
        #expect(home.refusal(home.path, .userFile) == .protected)
        #expect(home.refusal((home.path as NSString).deletingLastPathComponent, .userFile) == .protected)
    }

    @Test func honoursExclusionsInBothDirections() throws {
        try home.file("Library/Caches/com.example.app/keep/file")
        let cache = home.path + "/Library/Caches/com.example.app"
        #expect(home.refusal(cache, caches, exclusions: [cache]) == .excluded)
        // Removing the folder would take the excluded folder inside it as well.
        #expect(home.refusal(cache, caches, exclusions: [cache + "/keep"]) == .excluded)
        #expect(home.refusal(cache, caches, exclusions: [cache + "-other"]) == nil)
    }

    @Test(arguments: ["com.apple.bird", "com.crowdstrike.falcon", "com.1password.1password", "Google"])
    func refusesProtectedAndSeparatelyListedCaches(name: String) throws {
        try home.file("Library/Caches/\(name)/data")
        #expect(home.refusal(home.path + "/Library/Caches/" + name, caches) == .outOfScope)
    }

    @Test func userFilesExcludeLibraryHiddenAndPackageContents() throws {
        #expect(home.refusal(try home.file("Movies/clip.mov"), .userFile) == nil)
        #expect(home.refusal(try home.file("Library/Fonts/font.ttf"), .userFile) == .outOfScope)
        #expect(home.refusal(try home.file("Code/.git/objects/pack"), .userFile) == .outOfScope)
        #expect(home.refusal(try home.file("Pictures/Photos.photoslibrary/originals/a.heic"), .userFile) == .outOfScope)
        try home.file("Movies/Folder/clip.mov")
        #expect(home.refusal(home.path + "/Movies/Folder", .userFile) == .outOfScope)
    }

    @Test func appsMustBeRemovableBundles() throws {
        #expect(home.refusal(try home.app("Example", id: "com.example.app"), .application) == nil)
        #expect(home.refusal(try home.app("Safari", id: "com.apple.Safari"), .application) == .outOfScope)
        #expect(home.refusal(try home.app("Falcon", id: "com.crowdstrike.falcon"), .application) == .outOfScope)
        #expect(home.refusal(try home.app("Xcode", id: "com.apple.dt.Xcode"), .application) == nil)
    }

    @Test func applicationDataMustBelongToTheApp() throws {
        let scope = RemovalScope.applicationData(bundleID: "com.example.app", appName: "Example")
        #expect(home.refusal(try home.file("Library/Preferences/com.example.app.plist"), scope) == nil)
        #expect(home.refusal(try home.file("Library/Preferences/com.example.app2.plist"), scope) == .outOfScope)
        #expect(home.refusal(try home.file("Library/Preferences/com.other.plist"), scope) == .outOfScope)
    }

    @Test func launchAgentsMustBeDirectChildren() throws {
        #expect(home.refusal(try home.file("Library/LaunchAgents/com.example.agent.plist"), .launchAgent) == nil)
        #expect(home.refusal(try home.file("Library/LaunchAgents/com.apple.agent.plist"), .launchAgent) == .outOfScope)
        #expect(home.refusal(try home.file("Documents/com.example.agent.plist"), .launchAgent) == .outOfScope)
    }

    @Test func everyCatalogPatternStaysInTheHomeFolderAndOutOfSealedPlaces() {
        for target in CleanupCatalog.all {
            for pattern in target.patterns {
                #expect(pattern.hasPrefix("~/"), "\(target.id)")
                let path = String(pattern.dropFirst(2))
                #expect(!path.split(separator: "/")[0].contains("*"), "\(target.id)")
                #expect(!SafetyPolicy.sealed.contains { PathRules.isInside(path, orEqualTo: $0) }, "\(target.id)")
            }
        }
    }
}
