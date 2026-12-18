// swift-tools-version: 6.0
// xtool (SwiftPM) manifest for building SpringBox on Linux/macOS without Xcode.
// The XcodeGen project (project.yml) is kept alongside for macOS/Xcode builds.

import PackageDescription

let package = Package(
    name: "SpringBox",
    platforms: [
        .iOS(.v17),
        .macOS(.v14),
    ],
    products: [
        // An xtool project should contain exactly one library product,
        // representing the main app.
        .library(
            name: "SpringBox",
            targets: ["SpringBox"]
        ),
    ],
    targets: [
        .target(
            name: "SpringBox",
            path: "Sources",
            linkerSettings: [
                // DebExtractor uses zlib (inflateInit2_/inflate) for gzip .deb members.
                .linkedLibrary("z"),
            ]
        ),
    ],
    swiftLanguageModes: [.v5]
)
