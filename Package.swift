// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "TrainBar",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "TrainBar", targets: ["TrainBarApp"]),
        .library(name: "TrainBarCore", targets: ["TrainBarCore"]),
    ],
    targets: [
        .target(name: "TrainBarCore"),
        .executableTarget(
            name: "TrainBarApp",
            dependencies: ["TrainBarCore"]
        ),
        .testTarget(
            name: "TrainBarCoreTests",
            dependencies: ["TrainBarCore"]
        ),
    ]
)
