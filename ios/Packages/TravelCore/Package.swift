// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TravelCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "TravelCore", targets: ["TravelCore"]),
        .library(name: "TravelInfrastructure", targets: ["TravelInfrastructure"])
    ],
    targets: [
        .target(name: "TravelCore"),
        .testTarget(name: "TravelCoreTests", dependencies: ["TravelCore"]),
        .target(name: "TravelInfrastructure", dependencies: ["TravelCore"]),
        .testTarget(name: "TravelInfrastructureTests", dependencies: ["TravelInfrastructure", "TravelCore"]),
        .executableTarget(name: "StorageProbe", dependencies: ["TravelInfrastructure", "TravelCore"], path: "Tests/StorageProbe")
    ]
)
