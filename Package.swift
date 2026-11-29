// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "NexusEngine",
    platforms: [
        .iOS(.v17),
    ],
    products: [
        .library(
            name: "NexusEngine",
            targets: ["NexusEngine"]
        ),
    ],
    targets: [
        .target(
            name: "NexusEngine",
            path: "Sources/NexusEngine"
        ),
    ]
)
