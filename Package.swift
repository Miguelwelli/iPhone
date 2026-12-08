// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "VrJogoBlood",
    platforms: [
        .iOS(.v16)
    ],
    products: [
        .library(
            name: "VrJogoBlood",
            targets: ["VrJogoBlood"]
        )
    ],
    targets: [
        .target(
            name: "VrJogoBlood",
            path: "Sources/VrJogoBlood"
        )
    ]
)
