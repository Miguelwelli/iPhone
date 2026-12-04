// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "MGPlay",
    platforms: [
        .iOS(.v17),
    ],
    products: [
        .library(
            name: "MGPlay",
            targets: ["MGPlay"]
        ),
    ],
    targets: [
        .target(
            name: "MGPlay",
            path: "Sources/MGPlay"
        ),
    ]
)
