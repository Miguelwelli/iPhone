// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "Godot",
    platforms: [
        .iOS(.v17),
    ],
    products: [
        .library(
            name: "Godot",
            targets: ["Godot"]
        ),
    ],
    targets: [
        .target(
            name: "Godot",
            path: "Sources/Godot"
        ),
    ]
)
