// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "CursorDuckerCore",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .library(
            name: "CursorDuckerCore",
            targets: ["CursorDuckerCore"]
        )
    ],
    targets: [
        .target(
            name: "CursorDuckerCore",
            swiftSettings: [
                .enableUpcomingFeature("ExistentialAny")
            ]
        ),
        .testTarget(
            name: "CursorDuckerCoreTests",
            dependencies: ["CursorDuckerCore"]
        )
    ]
)
