// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "WatchTogetherKit",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(name: "WatchTogetherKit", targets: ["WatchTogetherKit"]),
        .library(name: "WatchTogetherCore", targets: ["WatchTogetherCore"]),
        .library(name: "WatchTogetherBilibili", targets: ["WatchTogetherBilibili"]),
        .library(name: "WatchTogetherPlayback", targets: ["WatchTogetherPlayback"]),
        .library(name: "WatchTogetherVision", targets: ["WatchTogetherVision"]),
        .library(name: "WatchTogetherDanmaku", targets: ["WatchTogetherDanmaku"]),
        .library(name: "WatchTogetherAI", targets: ["WatchTogetherAI"]),
        .library(name: "WatchTogetherUI", targets: ["WatchTogetherUI"])
    ],
    targets: [
        .target(
            name: "WatchTogetherCore",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .target(
            name: "WatchTogetherBilibili",
            dependencies: ["WatchTogetherCore"],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .target(
            name: "WatchTogetherPlayback",
            dependencies: ["WatchTogetherCore"],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .target(
            name: "WatchTogetherVision",
            dependencies: ["WatchTogetherCore"],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .target(
            name: "WatchTogetherDanmaku",
            dependencies: ["WatchTogetherCore"],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .target(
            name: "WatchTogetherAI",
            dependencies: ["WatchTogetherCore", "WatchTogetherPlayback", "WatchTogetherVision", "WatchTogetherDanmaku"],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .target(
            name: "WatchTogetherUI",
            dependencies: [
                "WatchTogetherCore",
                "WatchTogetherPlayback",
                "WatchTogetherVision",
                "WatchTogetherDanmaku",
                "WatchTogetherAI",
                "WatchTogetherBilibili"
            ],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .target(
            name: "WatchTogetherKit",
            dependencies: [
                "WatchTogetherCore",
                "WatchTogetherBilibili",
                "WatchTogetherPlayback",
                "WatchTogetherVision",
                "WatchTogetherDanmaku",
                "WatchTogetherAI",
                "WatchTogetherUI"
            ],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "WatchTogetherKitTests",
            dependencies: ["WatchTogetherKit"],
            swiftSettings: [.swiftLanguageMode(.v6)]
        )
    ]
)
