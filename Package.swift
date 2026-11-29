// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "StormVR",
    platforms: [
        .iOS(.v17),
    ],
    products: [
        .library(
            name: "StormVR",
            targets: ["StormVR"]
        ),
    ],
    targets: [
        .target(
            name: "StormVR",
            path: "Sources/StormVR"
        ),
    ]
)
