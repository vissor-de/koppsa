// swift-tools-version: 6.0
import PackageDescription

/// Wallpapers (doc 10, doc 08 section 18): the recipe model, the Metal compute renderer and the desktop picture
/// probe. The K0 renderer spike lives in the tests (docs/notes/wallpaper-k0.md).
let package = Package(
    name: "KoppsaWallpaper",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "KoppsaWallpaper", targets: ["KoppsaWallpaper"]),
    ],
    dependencies: [
        .package(path: "../KoppsaColor"),
        .package(path: "../KoppsaEngine"),
    ],
    targets: [
        .target(
            name: "KoppsaWallpaper",
            dependencies: [
                .product(name: "KoppsaColor", package: "KoppsaColor"),
                .product(name: "KoppsaEngine", package: "KoppsaEngine"),
            ],
            resources: [
                // Compiled at run time with makeLibrary(source:), so the build needs no Metal Toolchain (doc 10, 7).
                .copy("Render/Wallpaper.metal"),
                // K6: Describe it's built-in words (doc 10 5.6).
                .copy("Resources/wallpaper-words.json"),
            ]
        ),
        .testTarget(
            name: "KoppsaWallpaperTests",
            dependencies: ["KoppsaWallpaper"],
            resources: [.copy("Spike/Mesh16.metal")]
        ),
    ],
    swiftLanguageModes: [.v6]
)
