// SPDX-License-Identifier: GPL-3.0-only
// Part of Clearsill.
//
// The simulator and CocoaPods tasks come from cleanmymac.sh in HeminWon/CleanMyMac
// (https://github.com/HeminWon/CleanMyMac), MIT License. Homebrew cleanup and the
// Quick Look reset are also offered by Mole (GPL-3.0) and Mac Sai (BSD 3-Clause).

import Foundation

/// A housekeeping command run by the tool that owns the files.
public struct MaintenanceTask: Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let detail: String
    public let symbol: String
    /// Places the tool may be installed; the first that exists is used.
    let tools: [String]
    let arguments: [String]

    /// The tool on this Mac, or nil if it is not installed.
    public var tool: String? { tools.first(where: FileManager.default.isExecutableFile(atPath:)) }
    /// The command as it would be typed in Terminal.
    public var command: String {
        ([((tool ?? tools[0]) as NSString).lastPathComponent] + arguments).joined(separator: " ")
    }

    /// Runs the task and waits for it to finish.
    public func run() async -> CommandRunner.Result? {
        guard let tool else { return nil }
        let arguments = arguments
        return await Task.detached { CommandRunner.run(tool, arguments) }.value
    }

    public static let all: [MaintenanceTask] = [
        MaintenanceTask(
            id: "simulators", title: "Remove Unavailable Simulators",
            detail: "Deletes simulated devices whose system version is no longer installed. Their data can’t be recovered.",
            symbol: "iphone.slash", tools: ["/usr/bin/xcrun"], arguments: ["simctl", "delete", "unavailable"]),
        MaintenanceTask(
            id: "homebrew", title: "Clean Up Homebrew",
            detail: "Removes old versions of installed packages and outdated downloads.",
            symbol: "mug", tools: ["/opt/homebrew/bin/brew", "/usr/local/bin/brew"], arguments: ["cleanup"]),
        MaintenanceTask(
            id: "cocoapods", title: "Clear the CocoaPods Cache",
            detail: "Removes every cached pod. Projects download them again on the next install.",
            symbol: "leaf", tools: ["/opt/homebrew/bin/pod", "/usr/local/bin/pod"],
            arguments: ["cache", "clean", "--all"]),
        MaintenanceTask(
            id: "quicklook", title: "Reset Quick Look Previews",
            detail: "Clears stored thumbnails. Helpful when previews are blank or out of date.",
            symbol: "eye", tools: ["/usr/bin/qlmanage"], arguments: ["-r", "cache"]),
    ]
}
