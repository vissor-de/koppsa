// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Tools",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "library-build", targets: ["library-build"]),
        .executable(name: "library-validate", targets: ["library-validate"]),
        .executable(name: "library-report", targets: ["library-report"]),
    ],
    dependencies: [
        .package(path: "../Packages/KoppsaLibrary"),
        .package(path: "../Packages/KoppsaTopic"),
    ],
    targets: [
        .target(
            name: "LibraryBuildCore",
            dependencies: [
                "LibraryValidateCore",
                .product(name: "KoppsaLibrary", package: "KoppsaLibrary"),
            ]
        ),
        .executableTarget(
            name: "library-build",
            dependencies: ["LibraryBuildCore"]
        ),
        .target(
            name: "LibraryValidateCore",
            dependencies: [
                .product(name: "KoppsaLibrary", package: "KoppsaLibrary"),
                .product(name: "KoppsaTopic", package: "KoppsaTopic"),
            ]
        ),
        .executableTarget(
            name: "library-validate",
            dependencies: [
                "LibraryValidateCore",
                .product(name: "KoppsaLibrary", package: "KoppsaLibrary"),
                .product(name: "KoppsaTopic", package: "KoppsaTopic"),
            ]
        ),
        .target(
            name: "LibraryReportCore",
            dependencies: [.product(name: "KoppsaLibrary", package: "KoppsaLibrary")]
        ),
        .executableTarget(
            name: "library-report",
            dependencies: ["LibraryReportCore"]
        ),
        .testTarget(
            name: "ToolsTests",
            dependencies: ["LibraryValidateCore", "LibraryBuildCore", "LibraryReportCore",
                           .product(name: "KoppsaLibrary", package: "KoppsaLibrary")]
        ),
    ],
    swiftLanguageModes: [.v6]
)
