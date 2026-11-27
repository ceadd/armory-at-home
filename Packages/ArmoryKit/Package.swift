// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "ArmoryKit",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "ArmoryKit", targets: ["ArmoryKit"])
    ],
    targets: [
        .target(name: "ArmoryKit"),
        .testTarget(
            name: "ArmoryKitTests",
            dependencies: ["ArmoryKit"],
            resources: [.copy("Fixtures")]
        )
    ]
)
