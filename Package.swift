// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Palette",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/Dacryoserum/sesame-swift.git", from: "0.1.2")
    ],
    targets: [
        .executableTarget(name: "Palette", dependencies: [
            .product(name: "Sesame", package: "sesame-swift")
        ]),
        .testTarget(name: "PaletteTests", dependencies: ["Palette"])
    ]
)
