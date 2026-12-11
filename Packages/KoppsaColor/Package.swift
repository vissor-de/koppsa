// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "KoppsaColor",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "KoppsaColor", targets: ["KoppsaColor"]),
    ],
    dependencies: [
    ],
    targets: [
        .target(
            name: "KoppsaColor",
            dependencies: [
            ]
        ),
        .testTarget(
            name: "KoppsaColorTests",
            dependencies: ["KoppsaColor"]
        ),
    ],
    swiftLanguageModes: [.v6]
)
