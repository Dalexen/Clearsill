// SPDX-License-Identifier: GPL-3.0-only
// Part of Clearsill.
//
// A small command line front end. It uses the same engine as the app, so the same
// safety checks apply.

import ClearsillCore
import Foundation

let help = """
Usage: clearsill-cli <command>

  scan [--json]    List files that can be recreated. Changes nothing.
  projects         List build folders of projects untouched for 30 days.
  leftovers        List files of apps that are no longer installed.
  clean [--yes]    Move everything graded Safe to the Trash.
                   Without --yes, only shows what would be moved.
  history          List past cleans.
  restore <id>     Put the items of a clean back.
"""

/// Prints groups as text, largest first.
func show(_ groups: [ScanGroup]) {
    for group in groups {
        print("\n\(group.title)  \(group.size.byteText)")
        for item in group.items {
            let size = item.size.byteText.padding(toLength: 10, withPad: " ", startingAt: 0)
            print("  \(size) [\(item.risk.label)] \(Locations.current.abbreviate(item.path))")
        }
    }
    print("\nTotal: \(groups.reduce(0) { $0 + $1.size }.byteText)")
}

/// The stable shape of `scan --json`.
struct JSONItem: Encodable {
    let category, name, path, risk: String
    let bytes: Int64
}

let arguments = Array(CommandLine.arguments.dropFirst())
switch arguments.first {
case "scan":
    let groups = await JunkScanner().scanCatalog()
    if arguments.contains("--json") {
        let items = groups.flatMap { group in
            group.items.map { JSONItem(category: group.id, name: $0.name, path: $0.path, risk: $0.risk.label.lowercased(), bytes: $0.size) }
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        print(String(decoding: try encoder.encode(items), as: UTF8.self))
    } else { show(groups) }
case "projects": show(await JunkScanner().scanProjects())
case "leftovers": show(await AppInventory().leftovers())
case "clean":
    let items = await JunkScanner().scanCatalog().flatMap(\.items).filter { $0.risk == .safe }
    guard arguments.contains("--yes") else {
        items.forEach { print($0.size.byteText, Locations.current.abbreviate($0.path)) }
        print("\n\(items.count) items would move to the Trash. Run again with --yes to do it.")
        break
    }
    let report = await Cleaner().remove(items, source: "Command line")
    for failure in report.failures { print("Kept \(Locations.current.abbreviate(failure.path)): \(failure.reason)") }
    print("Moved \(report.removed.count) items (\(report.size.byteText)) to the Trash. Empty it to free the space.")
case "history":
    for record in await History().records() {
        print(record.id, record.date.formatted(), record.source, record.size.byteText)
    }
case "restore":
    guard arguments.count > 1, let id = UUID(uuidString: arguments[1]) else { print(help); exit(64) }
    let kept = try await History().restore(id)
    print(kept.isEmpty ? "Everything was put back." : "\(kept.count) items could not be put back.")
default:
    print(help)
    exit(arguments.isEmpty || ["help", "--help", "-h"].contains(arguments[0]) ? 0 : 64)
}
