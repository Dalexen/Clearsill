// SPDX-License-Identifier: GPL-3.0-only
// Part of Clearsill.

import Foundation

/// Runs the few system tools Clearsill relies on.
///
/// Tools are named by absolute path and given an argument list, so no shell is
/// involved and a file name can never be read as a command.
public enum CommandRunner {
    public struct Result: Sendable {
        public let status: Int32
        public let output: String
    }

    /// Runs a tool and waits for it. Error output is included in the result.
    public static func run(_ tool: String, _ arguments: [String], mergesErrors: Bool = true) -> Result? {
        guard FileManager.default.isExecutableFile(atPath: tool) else { return nil }
        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(filePath: tool)
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = pipe
        process.standardError = mergesErrors ? pipe : FileHandle.nullDevice
        do { try process.run() } catch { return nil }
        // Read before waiting, or a tool that fills the pipe would never finish.
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return Result(status: process.terminationStatus, output: String(decoding: data, as: UTF8.self))
    }

    /// The standard output of a tool, or nil if it failed.
    static func output(_ tool: String, _ arguments: [String]) -> String? {
        guard let result = run(tool, arguments, mergesErrors: false), result.status == 0 else { return nil }
        return result.output
    }
}
