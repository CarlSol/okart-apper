// swift-tools-version: 5.9
import PackageDescription

// Kjernen i O-kart-appen: broen, løpet og lagringen, uten noe fra Apple. Slik kan alt prøves uten telefon og uten Xcode. Selve appen bygges av Okart.xcodeproj, som bruker de samme filene.
let package = Package(
    name: "Okart",
    platforms: [.iOS(.v16), .macOS(.v13)],
    dependencies: [.package(path: "../Regler")],
    targets: [
        .target(name: "Kjerne", dependencies: [.product(name: "OkartRegler", package: "Regler")], path: "Kjerne"),
        .testTarget(name: "KjerneProver", dependencies: ["Kjerne"], path: "KjerneProver"),
    ]
)
