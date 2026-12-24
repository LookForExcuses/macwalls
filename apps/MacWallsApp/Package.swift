// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "MacWallsApp",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .library(name: "MacWallsCore", targets: ["MacWallsCore"]),
        .executable(name: "MacWallsApp", targets: ["MacWallsApp"]),
    ],
    targets: [
        .target(
            name: "MacWallsCore",
            path: "Sources/MacWallsCore"
        ),
        .executableTarget(
            name: "MacWallsApp",
            dependencies: ["MacWallsCore"],
            path: "Sources/MacWallsApp"
        ),
        .testTarget(
            name: "MacWallsCoreTests",
            dependencies: ["MacWallsCore"],
            path: "Tests/MacWallsCoreTests"
        ),
    ]
)
