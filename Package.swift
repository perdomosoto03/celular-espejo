// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "CelularEspejo",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "PhoneKit", swiftSettings: [.enableUpcomingFeature("BareSlashRegexLiterals")]),
        .executableTarget(name: "CelularEspejo", dependencies: ["PhoneKit"]),
        .testTarget(name: "PhoneKitTests", dependencies: ["PhoneKit"]),
    ],
    swiftLanguageModes: [.v5]
)
