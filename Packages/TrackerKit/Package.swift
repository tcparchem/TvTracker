// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "TrackerKit",
    defaultLocalization: "en",
    platforms: [
        .iOS("27.2"),
        // macOS is supported so the unit tests can run quickly with `swift test`.
        .macCatalyst("27.2"),
        .macOS("27.0"),
    ],
    products: [
        .library(name: "TrackerKit", targets: ["TrackerKit"]),
        .library(name: "TrackerWidgetUI", targets: ["TrackerWidgetUI"]),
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
        // SwiftUI views for the widgets, shared by the widget extension and the app's debug preview.
        .target(
            name: "TrackerWidgetUI",
            dependencies: ["TrackerKit"],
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
