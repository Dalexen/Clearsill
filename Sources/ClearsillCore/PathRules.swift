// SPDX-License-Identifier: GPL-3.0-only
// Part of Clearsill.

import Darwin
import Foundation

/// Pure path helpers shared by the scanners and the safety policy.
public enum PathRules {
    /// Resolves every symbolic link in `path`, or returns nil if it does not exist.
    public static func realPath(_ path: String) -> String? {
        guard let resolved = realpath(path, nil) else { return nil }
        defer { free(resolved) }
        return String(cString: resolved)
    }

    /// The path components, without empty ones.
    public static func components(_ path: String) -> [Substring] {
        path.split(separator: "/", omittingEmptySubsequences: true)
    }

    /// Whether `path` is `folder` itself or somewhere inside it.
    ///
    /// Compares whole components, so `/a/bc` is not inside `/a/b`, and ignores
    /// case because the default macOS file system does.
    public static func isInside(_ path: String, orEqualTo folder: String) -> Bool {
        let child = components(path.lowercased())
        let parent = components(folder.lowercased())
        return child.count >= parent.count && child.prefix(parent.count).elementsEqual(parent)
    }

    /// Whether `path` is inside `folder`, and not `folder` itself.
    public static func isStrictlyInside(_ path: String, _ folder: String) -> Bool {
        isInside(path, orEqualTo: folder) && components(path).count > components(folder).count
    }

    /// Whether `path` matches `pattern`, where a `*` in the pattern stands for
    /// any run of characters within one component.
    public static func matches(_ path: String, pattern: String) -> Bool {
        let candidate = components(path)
        let expected = components(pattern)
        guard candidate.count == expected.count else { return false }
        return zip(candidate, expected).allSatisfy { name, wildcard in
            fnmatch(String(wildcard), String(name), 0) == 0
        }
    }

    /// Existing paths that match `pattern`, in name order.
    public static func expandWildcards(_ pattern: String) -> [String] {
        var found = [""]
        for component in components(pattern) {
            let name = String(component)
            if name.contains("*") {
                found = found.flatMap { folder -> [String] in
                    let entries = (try? FileManager.default.contentsOfDirectory(atPath: folder + "/")) ?? []
                    return entries.sorted().filter { fnmatch(name, $0, 0) == 0 }.map { folder + "/" + $0 }
                }
            } else {
                found = found.map { $0 + "/" + name }.filter { FileIdentity(path: $0) != nil }
            }
        }
        return found
    }
}
