// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ColorValue",
    platforms: [
        .macOS("15.2")
    ],
    targets: [
        .executableTarget(
            name: "ColorValue",
            path: "Sources/ColorValue"
        ),
        .testTarget(
            name: "ColorValueTests",
            dependencies: ["ColorValue"],
            path: "Tests/ColorValueTests"
        )
    ]
)
