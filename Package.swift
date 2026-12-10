// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "SiliconVirt",
    platforms: [
        .macOS(.v26)
    ],
    products: [
        .library(name: "SiliconVirtKit", targets: ["SiliconVirtKit"]),
        .executable(name: "SiliconVirt", targets: ["SiliconVirtApp"]),
    ],
    targets: [
        .target(
            name: "SiliconVirtKit",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .executableTarget(
            name: "SiliconVirtApp",
            dependencies: ["SiliconVirtKit"],
            path: "Sources/SiliconVirtApp",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(
            name: "SiliconVirtKitTests",
            dependencies: ["SiliconVirtKit"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
