// swift-tools-version: 5.9
import PackageDescription

// Bare utregningen i måleappen, så den kan prøves uten telefon og uten Xcode. Selve appen bygges av Maaling.xcodeproj, som bruker de samme filene.
let package = Package(
    name: "Maaling",
    targets: [
        .target(name: "Regning", path: "Regning"),
        .testTarget(name: "RegningProver", dependencies: ["Regning"], path: "RegningProver"),
    ]
)
