// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "TrackerKit",
    defaultLocalization: "en",
    platforms: [
        .iOS("27.2"),
        // macOS is supported so the unit tests can run quickly with `swift test`.
        .macOS("27.0"),
    ],
    products: [
        .library(name: "TrackerKit", targets: ["TrackerKit"])
    ],
    targets: [
        .target(
            name: "TrackerKit",
            resources: [.process("Resources")],
            swiftSettings: [
                .enableUpcomingFeature("MemberImportVisibility"),
                .enableUpcomingFeature("InferIsolatedConformances"),
                .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
            ]
        ),
        .testTarget(
            name: "TrackerKitTests",
            dependencies: ["TrackerKit"],
            resources: [.copy("Fixtures")],
            swiftSettings: [
                .enableUpcomingFeature("MemberImportVisibility"),
                .enableUpcomingFeature("InferIsolatedConformances"),
                .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
            ]
        ),
    ],
    swiftLanguageModes: [.v6]
)
