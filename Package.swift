// swift-tools-version: 6.2
// Clearsill: a native macOS cleanup utility. SPDX-License-Identifier: GPL-3.0-only
//
// The package is split so that everything able to delete a file lives in
// `ClearsillCore`, which has no user interface and is covered by tests. The app
// and the command line tool are thin layers over it.
import PackageDescription

let package = Package(
    name: "Clearsill",
    // macOS 14 is the oldest release with the Observation framework the app uses.
    // Liquid Glass is adopted at run time on macOS 26 and later.
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Clearsill", targets: ["Clearsill"]),
        .executable(name: "clearsill-cli", targets: ["clearsill-cli"]),
        .library(name: "ClearsillCore", targets: ["ClearsillCore"]),
    ],
    targets: [
        .target(name: "ClearsillCore"),
        .executableTarget(name: "Clearsill", dependencies: ["ClearsillCore"]),
        .executableTarget(name: "clearsill-cli", dependencies: ["ClearsillCore"]),
        .testTarget(name: "ClearsillCoreTests", dependencies: ["ClearsillCore"]),
    ],
    swiftLanguageModes: [.v6]
)
