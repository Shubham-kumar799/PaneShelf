// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "PaneShelf",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "PaneShelf", targets: ["PaneShelf"]),
        .library(name: "PaneShelfCore", targets: ["PaneShelfCore"])
    ],
    targets: [
        .target(
            name: "PaneShelfCore",
            path: "Sources/PaneShelfCore"
        ),
        .executableTarget(
            name: "PaneShelf",
            dependencies: ["PaneShelfCore"],
            path: "Sources/PaneShelf"
        ),
        .testTarget(
            name: "PaneShelfCoreTests",
            dependencies: ["PaneShelfCore"],
            path: "Tests/PaneShelfCoreTests"
        )
    ]
)
