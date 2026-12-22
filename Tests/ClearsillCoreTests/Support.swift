// SPDX-License-Identifier: GPL-3.0-only
// Part of Clearsill.

import Foundation
@testable import ClearsillCore

/// A disposable home folder. No test reads or changes the real one.
final class TestHome: Sendable {
    let locations: Locations
    var path: String { locations.home.path }

    init() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "clearsill-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        locations = Locations(sandboxHome: folder)
    }

    deinit { try? FileManager.default.removeItem(at: locations.home) }

    /// Creates a file, and returns its path.
    @discardableResult
    func file(_ relative: String, _ text: String = "content", daysOld: Double = 0) throws -> String {
        let url = locations.home.appending(path: relative)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
        try age(relative, days: daysOld)
        return url.path
    }

    func age(_ relative: String, days: Double) throws {
        guard days > 0 else { return }
        try FileManager.default.setAttributes([.modificationDate: Date.now.addingTimeInterval(-days * 86_400)],
                                              ofItemAtPath: path + "/" + relative)
    }

    /// Creates a minimal app bundle.
    @discardableResult
    func app(_ name: String, id: String) throws -> String {
        let info = ["CFBundleIdentifier": id, "CFBundleName": name, "CFBundlePackageType": "APPL"]
        let data = try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
        try file("Applications/\(name).app/Contents/Info.plist", String(decoding: data, as: UTF8.self))
        return path + "/Applications/\(name).app"
    }

    func link(_ relative: String, to target: String) throws {
        let url = locations.home.appending(path: relative)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(atPath: url.path, withDestinationPath: target)
    }

    func exists(_ relative: String) -> Bool { FileIdentity(path: path + "/" + relative) != nil }

    func refusal(_ path: String, _ scope: RemovalScope, exclusions: [String] = []) -> RemovalRefusal? {
        do throws(RemovalRefusal) {
            try SafetyPolicy(locations: locations, exclusions: exclusions).check(path: path, scope: scope)
            return nil
        } catch { return error }
    }

    func cleaner(running: Set<String> = []) -> Cleaner {
        Cleaner(locations: locations, runningAppName: { running.contains($0) ? "Test App" : nil })
    }
}
