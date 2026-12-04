// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "AnelliCore",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "AnelliCore", targets: ["AnelliCore"]),
    ],
    targets: [
        .target(name: "AnelliCore"),
        .testTarget(
            name: "AnelliCoreTests",
            dependencies: ["AnelliCore"],
            resources: [.copy("Fixtures")]
        ),
    ]
)
