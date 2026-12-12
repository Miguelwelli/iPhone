// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "SessaoWine",
    platforms: [
        .iOS(.v16)
    ],
    products: [
        .library(
            name: "SessaoWine",
            targets: ["SessaoWine"]
        )
    ],
    targets: [
        .target(
            name: "SessaoWine",
            path: "Sources/SessaoWine"
        )
    ]
)
