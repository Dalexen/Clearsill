// SPDX-License-Identifier: GPL-3.0-only
// Part of Clearsill.

import Foundation

/// Finds files that can be recreated. Scanning never changes anything.
public struct JunkScanner: Sendable {
    let locations: Locations
    let policy: SafetyPolicy

    public init(locations: Locations = .current, exclusions: [String] = []) {
        self.locations = locations
        policy = SafetyPolicy(locations: locations, exclusions: exclusions)
    }

    /// Measures every location in ``CleanupCatalog`` that exists.
    ///
    /// Items are checked against the safety policy here as well as at removal, so
    /// the user is not shown anything that would later be refused.
    public func scanCatalog() async -> [ScanGroup] {
        let results = await CleanupCatalog.all.concurrentMap { target in (target, items(for: target)) }
        return CleanupTarget.Category.allCases.compactMap { category in
            let found = results.filter { $0.0.category == category }.flatMap(\.1)
            guard !found.isEmpty else { return nil }
            return ScanGroup(id: category.rawValue, title: category.title, detail: category.detail,
                             symbol: category.symbol, items: found)
        }
    }

    private func items(for target: CleanupTarget) -> [ScanItem] {
        let scope = RemovalScope.catalog(targetID: target.id)
        let paths = target.patterns.flatMap { PathRules.expandWildcards(locations.expand($0)) }
        return paths.compactMap { path in
            guard !Task.isCancelled, (try? policy.check(path: path, scope: scope)) != nil else { return nil }
            if let days = target.minimumAgeInDays {
                guard let identity = FileIdentity(path: path),
                      identity.modificationDate < .now.addingTimeInterval(-Double(days) * 86_400) else { return nil }
            }
            let name = (path as NSString).lastPathComponent
            // A cache named after its app's identifier says which app has to be closed.
            let isIdentifier = target.owners.isEmpty && NameMatching.isBundleIdentifier(name)
            guard let item = ScanItem(
                path: path,
                name: displayName(name, target: target),
                note: target.note, risk: target.risk, scope: scope,
                owners: isIdentifier ? [name] : target.owners
            ), item.size > 0 else { return nil }
            return item
        }
    }

    /// The file name where that says enough, and otherwise the app it belongs to.
    private func displayName(_ name: String, target: CleanupTarget) -> String {
        let hasOwnNames = target.patterns.contains { ($0 as NSString).lastPathComponent.contains("*") }
        if hasOwnNames, target.category != .browsers { return name }
        if target.patterns.count == 1, !hasOwnNames { return target.name }
        return target.name.localizedCaseInsensitiveContains(name) ? target.name : "\(target.name): \(name)"
    }

    /// Finds build folders of projects that have not changed for a while.
    public func scanProjects(untouchedForDays days: Int = 30) async -> [ScanGroup] {
        let cutoff = Date.now.addingTimeInterval(-Double(days) * 86_400)
        let found = ProjectFolder.discover(in: locations, before: cutoff)
        let measured = await found.concurrentMap { kind, path -> (ProjectFolder, ScanItem)? in
            guard (try? policy.check(path: path, scope: .projectArtifact)) != nil,
                  let item = ScanItem(
                      path: path,
                      name: ((path as NSString).deletingLastPathComponent as NSString).lastPathComponent
                          + "/" + (path as NSString).lastPathComponent,
                      note: kind.advice, risk: .review, scope: .projectArtifact),
                  item.size > 0 else { return nil }
            return (kind, item)
        }.compactMap { $0 }
        return ProjectFolder.allCases.compactMap { kind in
            let items = measured.filter { $0.0 == kind }.map(\.1)
            guard !items.isEmpty else { return nil }
            return ScanGroup(id: kind.rawValue, title: kind.title, detail: kind.advice, symbol: kind.symbol, items: items)
        }
    }
}
