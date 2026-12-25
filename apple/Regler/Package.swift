// swift-tools-version: 5.9
import PackageDescription

// Reglene for når en post er tatt. Ingen andres kode, og ingenting fra Apple, så de kan prøves på Linux.
let package = Package(
    name: "OkartRegler",
    platforms: [.iOS(.v16), .watchOS(.v9)],
    products: [
        .library(name: "OkartRegler", targets: ["OkartRegler"]),
    ],
    targets: [
        .target(name: "OkartRegler"),
        .testTarget(name: "OkartReglerTests", dependencies: ["OkartRegler"]),
    ]
)
