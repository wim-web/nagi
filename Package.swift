// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Nagi",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "NagiCore", targets: ["NagiCore"]),
        .executable(name: "Nagi", targets: ["Nagi"]),
    ],
    targets: [
        .target(name: "NagiCore"),
        .executableTarget(name: "Nagi", dependencies: ["NagiCore"]),
        .testTarget(name: "NagiCoreTests", dependencies: ["NagiCore"]),
    ]
)
