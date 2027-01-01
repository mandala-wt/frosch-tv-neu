// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "FroschKit",
    platforms: [
        .iOS(.v17),
        .tvOS(.v17),
        .macOS(.v14),
    ],
    products: [
        .library(name: "FroschKit", targets: ["FroschKit"]),
    ],
    targets: [
        .target(
            name: "FroschKit",
            path: "Sources/FroschKit"
        ),
        .testTarget(
            name: "FroschKitTests",
            dependencies: ["FroschKit"],
            path: "Tests/FroschKitTests"
        ),
    ]
)
