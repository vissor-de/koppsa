// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "KoppsaEngine",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "KoppsaEngine", targets: ["KoppsaEngine"]),
    ],
    dependencies: [
        .package(path: "../KoppsaColor"),
    ],
    targets: [
        .target(
            name: "KoppsaEngine",
            dependencies: [
                .product(name: "KoppsaColor", package: "KoppsaColor"),
            ],
            // Always optimised: the Image door's 120 ms budget (doc 08, 6.2) holds in debug builds and tests too.
            swiftSettings: [.unsafeFlags(["-O"])]
        ),
        .testTarget(
            name: "KoppsaEngineTests",
            dependencies: ["KoppsaEngine"],
            resources: [.copy("Resources")]
        ),
    ],
    swiftLanguageModes: [.v6]
)
