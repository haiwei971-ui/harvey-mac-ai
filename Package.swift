// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "HarveyMacAI",
    platforms: [.macOS("27.3")],
    products: [.library(name: "HarveyCore", targets: ["HarveyCore"]),
               .executable(name: "HarveyMacAI", targets: ["HarveyMacAI"])],
    targets: [
        .target(name: "HarveyCore"),
        .executableTarget(name: "HarveyMacAI", dependencies: ["HarveyCore"]),
        .testTarget(name: "HarveyCoreTests", dependencies: ["HarveyCore"])
    ]
)
