// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "KoppsaStore",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "KoppsaStore", targets: ["KoppsaStore"]),
    ],
    dependencies: [
        .package(path: "../KoppsaEngine"),
        .package(path: "../KoppsaTopic"),
        .package(path: "../KoppsaTokens"),
        .package(path: "../KoppsaLibrary"),
        .package(path: "../KoppsaWallpaper"),
    ],
    targets: [
        .target(
            name: "KoppsaStore",
            dependencies: [
                .product(name: "KoppsaEngine", package: "KoppsaEngine"),
                .product(name: "KoppsaTopic", package: "KoppsaTopic"),
                .product(name: "KoppsaTokens", package: "KoppsaTokens"),
                .product(name: "KoppsaLibrary", package: "KoppsaLibrary"),
                .product(name: "KoppsaWallpaper", package: "KoppsaWallpaper"),
            ]
        ),
        .testTarget(
            name: "KoppsaStoreTests",
            dependencies: ["KoppsaStore"]
        ),
    ],
    swiftLanguageModes: [.v6]
)
