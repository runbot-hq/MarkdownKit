// swift-tools-version:6.2
import PackageDescription

let package = Package(
    name: "MarkdownKit",
    // macOS 13 is set by SwiftUI's `Grid`, used in MarkdownTableView. v12 fails to
    // build on that symbol alone; v13 and v14 are clean.
    platforms: [.macOS(.v13)],
    products: [
        .library(
            name: "MarkdownKit",
            targets: ["MarkdownKit"]
        ),
    ],
    dependencies: [
        // Pinned by revision, deliberately: a branch would let an upstream push change
        // what this package builds against without a commit here. Moving to a version
        // range is a separate decision (see issue #8) — but do not switch to a branch.
        .package(url: "https://github.com/swiftlang/swift-markdown", revision: "27b7fc1a19068bcea3d2072db0ce86360d1400ed"),
        .package(url: "https://github.com/raspu/Highlightr", revision: "05e7fcc63b33925cd0c1faaa205cdd5681e7bbef"),
    ],
    targets: [
        .target(
            name: "MarkdownKit",
            dependencies: [
                .product(name: "Markdown", package: "swift-markdown"),
                .product(name: "Highlightr", package: "Highlightr"),
            ],
            path: "Sources/MarkdownKit",
            swiftSettings: [
                .swiftLanguageMode(.v6),
                .enableUpcomingFeature("NonisolatedNonsendingByDefault"),

            ]
        ),
        .testTarget(
            name: "MarkdownKitTests",
            dependencies: [
                "MarkdownKit",
                .product(name: "Markdown", package: "swift-markdown"),
            ],
            path: "Tests/MarkdownKitTests",
            swiftSettings: [
                .swiftLanguageMode(.v6),
                .enableUpcomingFeature("NonisolatedNonsendingByDefault")
            ]
        ),
    ]
)
