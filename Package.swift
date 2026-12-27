// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Orla",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(name: "Orla"),
        .testTarget(name: "OrlaTests", dependencies: ["Orla"], resources: [.copy("Fixtures")]),
    ]
)
