// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "NativeTouch",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "NativeTouch"),
        .testTarget(name: "NativeTouchTests", dependencies: ["NativeTouch"]),
    ],
    swiftLanguageModes: [.v5]
)
