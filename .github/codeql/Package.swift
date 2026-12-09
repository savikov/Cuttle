// swift-tools-version: 5.9
import PackageDescription

// The workflow copies this manifest to the repository root for Swift analysis.
let package = Package(
    name: "CuttleCodeQL",
    platforms: [.macOS("15.0")],
    dependencies: [
        .package(path: "Vendor/BorderBeamKit"),
        .package(path: "Vendor/DistortionWavesKit")
    ],
    targets: [
        .executableTarget(
            name: "Cuttle",
            dependencies: [
                .product(name: "BorderBeamKit", package: "BorderBeamKit"),
                .product(name: "DistortionWavesKit", package: "DistortionWavesKit")
            ],
            path: ".",
            exclude: [
                "App/Assets.xcassets", "Converter.xcodeproj", "Scripts", "Tests", "Vendor", "docs",
                "CHANGELOG.md", "CONTRIBUTING.md", "LICENSE", "README.md", "SECURITY.md",
                "THIRD_PARTY_NOTICES.md", "project.yml"
            ],
            sources: ["App", "Core", "Engines"]
        )
    ]
)
