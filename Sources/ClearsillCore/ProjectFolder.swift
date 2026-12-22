// SPDX-License-Identifier: GPL-3.0-only
// Part of Clearsill.
//
// Derived from Sources/SweepCore/ProjectFolders.swift in Lunarion31/Sweep
// (https://github.com/Lunarion31/Sweep), licensed under GPL-3.0.
// Modified for Clearsill in December 2026: reorganised as a rule table, moved to
// Clearsill's file walker, and restricted with extra checks on ambiguous names.

import Foundation

/// A kind of project whose generated folders can be rebuilt.
///
/// A folder is recognised only when its project proves what it is, by a manifest
/// beside it or a marker inside it. A folder that is merely called `build` is
/// never listed.
public enum ProjectFolder: String, CaseIterable, Sendable {
    case node, rust, web, python, java, apple, gameEngine, other

    public var title: String {
        switch self {
        case .node: "Node.js Dependencies"
        case .rust: "Rust Builds"
        case .web: "Web Framework Caches"
        case .python: "Python Environments"
        case .java: "Java and Kotlin Builds"
        case .apple: "Swift and CocoaPods Builds"
        case .gameEngine: "Game Engine Caches"
        case .other: "Other Build Folders"
        }
    }

    public var advice: String {
        switch self {
        case .node: "Restored by your package manager’s install command."
        case .rust: "Rebuilt by Cargo. Check for binaries you still use."
        case .web: "Rebuilt the next time the site is built."
        case .python: "Recreated from the project’s requirements. Packages installed by hand are lost."
        case .java: "Rebuilt by Maven, Gradle or sbt. Check for archives you still use."
        case .apple: "Fetched and built again. Check Pods for local edits."
        case .gameEngine: "Rebuilt when the project opens, which can take a long time."
        case .other: "Rebuilt or fetched again by the project’s tools."
        }
    }

    public var symbol: String {
        switch self {
        case .node: "shippingbox"
        case .rust: "gearshape.2"
        case .web: "globe"
        case .python: "chevron.left.forwardslash.chevron.right"
        case .java: "cup.and.saucer"
        case .apple: "swift"
        case .gameEngine: "gamecontroller"
        case .other: "hammer"
        }
    }

    /// Folder names, and the evidence that must accompany them.
    struct Rule: Sendable {
        let names: [String]
        /// Any one of these must be next to the folder. `*.ext` matches by extension.
        var beside: [String] = []
        /// This file must be inside the folder.
        var inside: String?
    }

    var rules: [Rule] {
        switch self {
        case .node:
            [Rule(names: ["node_modules"], beside: ["package.json"]),
             Rule(names: ["bower_components"], beside: ["bower.json"])]
        case .rust:
            [Rule(names: ["target"], beside: ["Cargo.toml"])]
        case .web:
            [Rule(names: [".next", ".nuxt", ".svelte-kit", ".angular", ".turbo", ".parcel-cache"],
                  beside: ["package.json"])]
        case .python:
            [Rule(names: [".venv", "venv", "env", ".env"], inside: "pyvenv.cfg"),
             Rule(names: [".tox"], beside: ["tox.ini", "pyproject.toml", "setup.cfg"]),
             Rule(names: [".nox"], beside: ["noxfile.py"])]
        case .java:
            [Rule(names: ["target"], beside: ["pom.xml", "build.sbt"]),
             Rule(names: ["build", ".gradle"],
                  beside: ["build.gradle", "build.gradle.kts", "settings.gradle", "settings.gradle.kts"])]
        case .apple:
            [Rule(names: [".build"], beside: ["Package.swift"]),
             Rule(names: ["Pods"], beside: ["Podfile"])]
        case .gameEngine:
            [Rule(names: ["Library"], beside: ["ProjectSettings/ProjectVersion.txt"]),
             Rule(names: ["Intermediate", "DerivedDataCache"], beside: ["*.uproject"]),
             Rule(names: [".godot"], beside: ["project.godot"])]
        case .other:
            [Rule(names: [".dart_tool", "build"], beside: ["pubspec.yaml"]),
             Rule(names: ["_build", "deps"], beside: ["mix.exs"]),
             Rule(names: [".stack-work"], beside: ["stack.yaml"]),
             Rule(names: ["dist-newstyle"], beside: ["*.cabal", "cabal.project"]),
             Rule(names: [".zig-cache", "zig-cache", "zig-out"], beside: ["build.zig"]),
             Rule(names: ["vendor"], beside: ["composer.json"]),
             Rule(names: ["obj", "bin"], beside: ["*.csproj", "*.fsproj", "*.vbproj"]),
             Rule(names: ["build", "cmake-build-debug", "cmake-build-release"], inside: "CMakeCache.txt")]
        }
    }

    private static let allNames = Set(allCases.flatMap { $0.rules.flatMap(\.names) })

    /// Folders with generated content; nothing inside them is a project of the user's.
    private static let generatedParents: Set<String> = [
        "node_modules", ".venv", "venv", "Pods", ".build", "vendor", "site-packages", ".tox", ".nox", "deps", "_build",
    ]

    /// The kind of generated folder at `url`, or nil if nothing proves it is one.
    public static func identify(_ url: URL) -> ProjectFolder? {
        let name = url.lastPathComponent
        guard allNames.contains(name) else { return nil }
        let parent = url.deletingLastPathComponent()
        guard !parent.pathComponents.contains(where: generatedParents.contains),
              let identity = FileIdentity(path: url.path), identity.isDirectory else { return nil }

        return allCases.first { kind in
            kind.rules.contains { rule in
                guard rule.names.contains(name) else { return false }
                if let marker = rule.inside { return isFile(url.appending(path: marker)) }
                return rule.beside.contains { isManifest($0, in: parent) }
            }
        }
    }

    private static func isManifest(_ manifest: String, in folder: URL) -> Bool {
        guard manifest.hasPrefix("*.") else { return isFile(folder.appending(path: manifest)) }
        let entries = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        return entries.contains { $0.hasSuffix(manifest.dropFirst()) && isFile(folder.appending(path: $0)) }
    }

    private static func isFile(_ url: URL) -> Bool {
        guard let identity = FileIdentity(path: url.path) else { return false }
        return !identity.isDirectory && !identity.isSymbolicLink
    }

    /// Finds generated folders last changed before `cutoff`.
    static func discover(in locations: Locations, before cutoff: Date) -> [(ProjectFolder, String)] {
        let skippedAtTop: Set<String> = ["Library", "Applications", "Pictures", "Movies", "Music", "Public"]
        var found: [(ProjectFolder, String)] = []
        FileWalker.walk(locations.home.path) { file in
            if Task.isCancelled { return .stop }
            guard file.identity.isDirectory, file.depth > 0 else { return .proceed }
            let isHidden = file.name.hasPrefix(".")
            // Hidden folders at the top of the home folder belong to tools, not projects.
            if file.depth == 1, isHidden || skippedAtTop.contains(file.name) { return .skipDescendants }
            if allNames.contains(file.name), let kind = identify(URL(filePath: file.path)) {
                if file.identity.modificationDate < cutoff { found.append((kind, file.path)) }
                return .skipDescendants
            }
            let isPackage = SafetyPolicy.packageExtensions.contains((file.name as NSString).pathExtension.lowercased())
            return isHidden || isPackage || generatedParents.contains(file.name) || file.depth >= 8
                ? .skipDescendants : .proceed
        }
        return found
    }
}
