// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "PingYi",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "PingYi"),
        .testTarget(name: "PingYiTests", dependencies: ["PingYi"])
    ],
    swiftLanguageModes: [.v5]
)
