// SPDX-License-Identifier: GPL-3.0-only
// Part of Clearsill.
//
// Based on the matching helpers in Scanner.swift of Alyetama/Sweep
// (https://github.com/Alyetama/Sweep), Copyright (c) 2026 Alyetama, MIT License.
// Modified for Clearsill in December 2026.

import Foundation

/// Decides which app a file in the Library folder belongs to.
///
/// Matching is strict on purpose: failing to list a leftover costs a little disk
/// space, while claiming another app's file could lose data.
public enum NameMatching {
    /// The name is the bundle identifier, or a component below it.
    public static func matchesBundle(_ name: String, _ bundleID: String?) -> Bool {
        guard let id = bundleID?.lowercased(), isBundleIdentifier(id) else { return false }
        let name = name.lowercased()
        return name == id || name.hasPrefix(id + ".")
    }

    /// The name is the app's name, optionally followed by a version. “Notion”
    /// never matches “NotionCalendar”, or “Notion Calendar”.
    public static func matchesAppName(_ name: String, _ appName: String?) -> Bool {
        guard let app = appName?.lowercased(), app.count >= 3 else { return false }
        let name = name.lowercased()
        if name == app { return true }
        guard app.count >= 5, name.hasPrefix(app) else { return false }
        // The remainder must look like a version: digits and separators only.
        let rest = name.dropFirst(app.count)
        return rest.contains(where: \.isNumber) && rest.allSatisfy { $0.isNumber || " .-_".contains($0) }
    }

    /// The identifier appears as whole dot-separated words, as in
    /// `group.com.example.app` or `TEAMID.com.example.app`.
    public static func containsBundle(_ name: String, _ bundleID: String?) -> Bool {
        guard let id = bundleID?.lowercased(), isBundleIdentifier(id) else { return false }
        let name = name.lowercased()
        return name == id || name.hasPrefix(id + ".") || name.hasSuffix("." + id) || name.contains("." + id + ".")
    }

    /// Whether the text has the reverse-DNS shape of a bundle identifier, with
    /// at least three parts. Plain vendor folders such as “Google” do not.
    public static func isBundleIdentifier(_ text: String) -> Bool {
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        return parts.count >= 3 && parts.allSatisfy { part in
            !part.isEmpty && part.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }
        }
    }

    /// Whether an installed app is the same as, above, or below this identifier.
    /// Helpers of installed apps are therefore never treated as abandoned.
    public static func isOwned(_ identifier: String, by installed: Set<String>) -> Bool {
        let id = identifier.lowercased()
        return installed.contains { $0 == id || id.hasPrefix($0 + ".") || $0.hasPrefix(id + ".") }
    }

    /// The first two parts of an identifier, which normally name the developer.
    public static func vendor(of identifier: String) -> String {
        identifier.lowercased().split(separator: ".").prefix(2).joined(separator: ".")
    }
}
