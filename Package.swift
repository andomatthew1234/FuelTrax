// swift-tools-version: 6.0
import PackageDescription

let modules = ["FuelCore", "FuelTracking", "FuelIntegrations", "FuelReports"]
let package = Package(
    name: "FuelTraxKit",
    platforms: [.iOS(.v17), .macOS(.v15)],
    products: modules.map { .library(name: $0, targets: [$0]) },
    targets: [
        .target(name: "FuelCore"),
        .target(name: "FuelTracking", dependencies: ["FuelCore"]),
        .target(name: "FuelIntegrations", dependencies: ["FuelCore"], resources: [.copy("Resources/VehicleArtwork"), .copy("Resources/FuelTraxMark.png")]),
        .target(name: "FuelReports", dependencies: ["FuelCore"]),
    ] + modules.map { .testTarget(name: $0 + "Tests", dependencies: [.target(name: $0)]) },
    swiftLanguageModes: [.v5]
)
