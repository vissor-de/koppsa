// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "KoppsaLibrary",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "KoppsaLibrary", targets: ["KoppsaLibrary"]),
    ],
    dependencies: [
        .package(path: "../KoppsaColor"),
        .package(path: "../KoppsaEngine"),
        .package(path: "../KoppsaTopic"),
    ],
    targets: [
        .target(
            name: "KoppsaLibrary",
            dependencies: [
                .product(name: "KoppsaColor", package: "KoppsaColor"),
                .product(name: "KoppsaEngine", package: "KoppsaEngine"),
                .product(name: "KoppsaTopic", package: "KoppsaTopic"),
            ]
        ),
        .testTarget(
            name: "KoppsaLibraryTests",
            dependencies: ["KoppsaLibrary"],
            resources: [.copy("Fixtures")]
        ),
    ],
    swiftLanguageModes: [.v6]
)
