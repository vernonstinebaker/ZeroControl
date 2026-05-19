// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ZeroControl",
    platforms: [.macOS(.v15), .iOS(.v26)],
    products: [
        .library(name: "ZeroControlUI", targets: ["ZeroControlUI"]),
        .executable(name: "ZeroControlMac", targets: ["ZeroControlMac"]),
        .executable(name: "ZeroControliOS", targets: ["ZeroControliOS"])
    ],
    targets: [
        .target(
            name: "ZeroControlUI",
            path: "Sources/ZeroControlUI",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .executableTarget(
            name: "ZeroControlMac",
            dependencies: ["ZeroControlUI"],
            path: "Sources/ZeroControlMac",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .executableTarget(
            name: "ZeroControliOS",
            dependencies: ["ZeroControlUI"],
            path: "Sources/ZeroControliOS",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "ZeroControlUITests",
            dependencies: ["ZeroControlUI"],
            path: "Tests/ZeroControlUITests",
            swiftSettings: [.swiftLanguageMode(.v6)]
        )
    ]
)
