// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "KoppsaTokens",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "KoppsaTokens", targets: ["KoppsaTokens"]),
    ],
    dependencies: [
        .package(path: "../KoppsaColor"),
        .package(path: "../KoppsaEngine"),
        .package(path: "../KoppsaTopic"),
    ],
    targets: [
        .target(
            name: "KoppsaTokens",
            dependencies: [
                .product(name: "KoppsaColor", package: "KoppsaColor"),
                .product(name: "KoppsaEngine", package: "KoppsaEngine"),
                .product(name: "KoppsaTopic", package: "KoppsaTopic"),
            ]
        ),
        .testTarget(
            name: "KoppsaTokensTests",
            dependencies: ["KoppsaTokens"],
            resources: [.copy("Golden")]
        ),
    ],
    swiftLanguageModes: [.v6]
)
