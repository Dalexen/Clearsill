// SPDX-License-Identifier: GPL-3.0-only
// Part of Clearsill.

import Foundation
import Testing
@testable import ClearsillCore

@Suite struct CleanerTests {
    let home: TestHome
    init() throws { home = try TestHome() }

    private func cache(_ name: String = "com.example.app") throws -> ScanItem {
        try home.file("Library/Caches/\(name)/data")
        return try #require(ScanItem(path: home.path + "/Library/Caches/" + name, note: "", risk: .safe,
                                     scope: .catalog(targetID: "app-caches"), owners: [name]))
    }

    @Test func movesToTrashAndRestores() async throws {
        let item = try cache()
        let report = await home.cleaner().remove([item], source: "Junk")
        #expect(report.removed.count == 1 && report.failures.isEmpty)
        #expect(!home.exists("Library/Caches/com.example.app"))
        #expect(FileManager.default.fileExists(atPath: report.removed[0].trashPath))

        let history = History(locations: home.locations)
        let record = try #require(await history.records().first)
        #expect(record.source == "Junk" && record.id == report.recordID)
        #expect(try await history.restore(record.id).isEmpty)
        #expect(home.exists("Library/Caches/com.example.app/data"))
        #expect(await history.records().isEmpty)
    }

    @Test func refusesWhileTheAppIsOpen() async throws {
        let item = try cache()
        let report = await home.cleaner(running: ["com.example.app"]).remove([item], source: "Junk")
        #expect(report.removed.isEmpty && report.failures.count == 1)
        #expect(home.exists("Library/Caches/com.example.app/data"))
    }

    @Test func refusesAnItemReplacedAfterTheScan() async throws {
        let path = try home.file("Movies/clip.mov", "old")
        let item = try #require(ScanItem(path: path, note: "", risk: .personal, scope: .userFile))
        try FileManager.default.moveItem(atPath: path, toPath: path + ".old")
        try home.file("Movies/clip.mov", "something new and important")
        let report = await home.cleaner().remove([item], source: "Large Files")
        #expect(report.failures.first?.reason == RemovalRefusal.changed.localizedDescription)
        #expect(home.exists("Movies/clip.mov"))
    }

    @Test func refusesAFileEditedAfterTheScan() async throws {
        let path = try home.file("Movies/notes.txt", "old")
        let item = try #require(ScanItem(path: path, note: "", risk: .personal, scope: .userFile))
        try Data("old, with more".utf8).write(to: URL(filePath: path), options: [])
        #expect(await home.cleaner().remove([item], source: "").removed.isEmpty)
        #expect(home.exists("Movies/notes.txt"))
    }

    @Test func oneFailureDoesNotStopTheRest() async throws {
        let gone = try cache("com.example.gone"), good = try cache("com.example.good")
        try FileManager.default.removeItem(atPath: gone.path)
        let report = await home.cleaner().remove([gone, good], source: "Junk")
        #expect(report.removed.count == 1 && report.failures.count == 1)
    }

    @Test func restoreNeverOverwrites() async throws {
        let report = await home.cleaner().remove([try cache()], source: "Junk")
        try home.file("Library/Caches/com.example.app/data", "newer")
        let left = try await History(locations: home.locations).restore(try #require(report.recordID))
        #expect(left.count == 1)
        let text = try String(contentsOfFile: home.path + "/Library/Caches/com.example.app/data", encoding: .utf8)
        #expect(text == "newer")
    }

    @Test func restoreIgnoresPathsOutsideTheTrash() async throws {
        let victim = try home.file("Documents/private.txt")
        let history = History(locations: home.locations)
        let record = RemovalRecord(id: UUID(), date: .now, source: "x", items: [
            RemovedItem(originalPath: home.path + "/Public/private.txt", trashPath: victim, size: 1),
            RemovedItem(originalPath: "/tmp/escaped.txt", trashPath: home.path + "/.Trash/a", size: 1),
        ])
        try await history.add(record)
        #expect(try await history.restore(record.id).count == 2)
        #expect(home.exists("Documents/private.txt"))
    }

    @Test func keepsOneDuplicateEvenWhenAllAreSelected() async throws {
        let text = String(repeating: "same", count: 1000)
        try home.file("Documents/a.bin", text, daysOld: 3)
        try home.file("Documents/b.bin", text)
        let groups = await FileFinder(locations: home.locations).duplicates(in: home.locations.home, minimumSize: 1)
        let group = try #require(groups.first)
        let all = await home.cleaner().removeDuplicates(Set(group.files.map(\.path)), from: groups)
        #expect(all.removed.isEmpty && all.failures.count == 2)
        let one = await home.cleaner().removeDuplicates([group.files[1].path], from: groups)
        #expect(one.removed.count == 1)
        #expect(home.exists("Documents/a.bin") && !home.exists("Documents/b.bin"))
    }

    @Test func keepsDuplicateWhenTheKeptCopyChanged() async throws {
        let text = String(repeating: "same", count: 1000)
        try home.file("Documents/a.bin", text, daysOld: 3)
        try home.file("Documents/b.bin", text)
        let groups = await FileFinder(locations: home.locations).duplicates(in: home.locations.home, minimumSize: 1)
        try home.file("Documents/a.bin", "edited")
        let report = await home.cleaner().removeDuplicates([home.path + "/Documents/b.bin"], from: groups)
        #expect(report.removed.isEmpty && home.exists("Documents/b.bin"))
    }
}
