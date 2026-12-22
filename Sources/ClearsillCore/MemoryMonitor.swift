// SPDX-License-Identifier: GPL-3.0-only
// Part of Clearsill.
//
// Reading memory use through host_statistics64 follows SystemStatsHelper.swift in
// Mintify (https://github.com/yellowstudio-labs/mintify-app), Copyright (c) 2024
// Mintify Contributors, MIT License. Adding up an app's helper processes, and
// quitting apps normally instead of purging memory, follow AppMemory.swift and
// the README of Dusty, Copyright (c) 2026 Toprak Yagcioglu, MIT License.
// Modified for Clearsill in December 2026.

import Darwin
import Foundation

/// How the Mac's memory is being used.
public struct MemoryUsage: Sendable, Hashable {
    public let total: Int64
    public let app: Int64
    public let wired: Int64
    public let compressed: Int64
    public var used: Int64 { min(total, app + wired + compressed) }
    public var fraction: Double { total > 0 ? Double(used) / Double(total) : 0 }

    public static func current() -> MemoryUsage? {
        var statistics = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        let result = withUnsafeMutablePointer(to: &statistics) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(host, HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        let page = Int64(getpagesize())
        // Activity Monitor's “App Memory” is anonymous memory that is not purgeable.
        let anonymous = Int64(statistics.internal_page_count) - Int64(statistics.purgeable_count)
        return MemoryUsage(
            total: Int64(ProcessInfo.processInfo.physicalMemory),
            app: max(0, anonymous) * page,
            wired: Int64(statistics.wire_count) * page,
            compressed: Int64(statistics.compressor_page_count) * page)
    }
}

/// Memory used by one app together with its helper processes.
public struct AppMemory: Identifiable, Sendable, Hashable {
    public let bundlePath: String
    public let bytes: Int64
    public let processCount: Int

    public var id: String { bundlePath }
    public var name: String { ((bundlePath as NSString).lastPathComponent as NSString).deletingPathExtension }

    /// Running apps, largest first.
    public static func current() -> [AppMemory] {
        var pids = [pid_t](repeating: 0, count: Int(proc_listallpids(nil, 0)) + 64)
        let count = Int(proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size)))
        var samples: [(path: String, bytes: Int64)] = []
        var buffer = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
        for pid in pids.prefix(max(0, count)) where pid > 0 {
            guard proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0 else { continue }
            var usage = rusage_info_v4()
            let status = withUnsafeMutablePointer(to: &usage) {
                $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                    proc_pid_rusage(pid, RUSAGE_INFO_V4, $0)
                }
            }
            guard status == 0 else { continue }
            let path = buffer.withUnsafeBufferPointer { String(cString: $0.baseAddress!) }
            samples.append((path, Int64(usage.ri_phys_footprint)))
        }
        return group(samples)
    }

    /// Adds up processes by the outermost app that contains them.
    static func group(_ samples: [(path: String, bytes: Int64)]) -> [AppMemory] {
        let apps = Dictionary(grouping: samples) { outermostApp(in: $0.path) }
        return apps.compactMap { bundle, processes in
            guard let bundle else { return nil }
            return AppMemory(bundlePath: bundle, bytes: processes.reduce(0) { $0 + $1.bytes },
                             processCount: processes.count)
        }.sorted { $0.bytes > $1.bytes }
    }

    /// `/Applications/A.app` for `/Applications/A.app/…/A Helper.app/…/A Helper`.
    static func outermostApp(in path: String) -> String? {
        guard let range = path.range(of: ".app/", options: .caseInsensitive) else { return nil }
        return String(path[..<path.index(before: range.upperBound)])
    }
}
