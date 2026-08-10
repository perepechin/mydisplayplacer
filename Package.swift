// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "MyDisplayPlacer",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(
            name: "display-layout-restorer",
            targets: ["DisplayLayoutRestorer"]
        )
    ],
    targets: [
        .executableTarget(
            name: "DisplayLayoutRestorer"
        )
    ]
)
