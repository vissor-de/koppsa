// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "KoppsaTopic",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "KoppsaTopic", targets: ["KoppsaTopic"]),
    ],
    dependencies: [
        .package(path: "../KoppsaEngine"),
    ],
    targets: [
        .target(
            name: "KoppsaTopic",
            dependencies: [
                .product(name: "KoppsaEngine", package: "KoppsaEngine"),
            ]
        ),
        .testTarget(
            name: "KoppsaTopicTests",
            dependencies: ["KoppsaTopic"]
        ),
    ],
    swiftLanguageModes: [.v6]
)
