// swift-tools-version: 5.9
import PackageDescription

// Klokkeappen uten skjermen: hva knappene gjør, hentingen, løpet, kartutsnittene og veien tilbake. Ingenting fra Apple, så alt kan prøves på Linux.
let package = Package(
    name: "KlokkeKjerne",
    platforms: [.iOS(.v16), .watchOS(.v10), .macOS(.v13)],
    products: [
        .library(name: "KlokkeKjerne", targets: ["KlokkeKjerne"]),
    ],
    dependencies: [
        .package(path: "../../Regler"),
    ],
    targets: [
        .target(name: "KlokkeKjerne", dependencies: [.product(name: "OkartRegler", package: "Regler")]),
        .testTarget(name: "KlokkeKjerneTests", dependencies: ["KlokkeKjerne"]),
    ]
)
