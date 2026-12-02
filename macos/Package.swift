// swift-tools-version: 5.9
// The macOS app. Build it with `macos/build.sh`, which first builds the Rust core
// (crates/rf-mac) and generates its Swift bindings into Sources/.
//
// 5.9 and macOS 14: the app builds and runs on Sonoma, with the Xcode that ships there.
// Liquid Glass is used on macOS 26 and later where the SDK declares it (see GlassView.swift).

import Foundation
import PackageDescription

let repoRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().path
// The Rust core: this Mac's own build, or the one for both Apple silicon and Intel that
// build.sh makes for a release (RF_UNIVERSAL=1).
let rustLib = ProcessInfo.processInfo.environment["RF_RUST_LIB"] ?? "\(repoRoot)/target/mac/release/librf_mac.a"

let package = Package(
    name: "RustyFiles",
    platforms: [.macOS("14.0")],
    targets: [
        // The C header UniFFI generates for the Rust core (copied in by build.sh).
        .target(name: "rf_macFFI", path: "Sources/rf_macFFI"),
        .executableTarget(
            name: "RustyFiles",
            dependencies: ["rf_macFFI"],
            path: "Sources/RustyFiles",
            linkerSettings: [
                // The static library by full path, so the linker never picks the .dylib next to it.
                .unsafeFlags([rustLib]),
                .linkedFramework("AppKit"),
                .linkedFramework("Quartz"),
                .linkedFramework("CoreWLAN"),
                .linkedFramework("CoreFoundation"),
                .linkedLibrary("iconv"),
            ]
        ),
    ],
    swiftLanguageVersions: [.v5]
)
