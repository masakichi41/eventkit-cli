// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "eventkit-cli",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "eventkit", targets: ["eventkit"]),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser", from: "1.5.0"),
    ],
    targets: [
        .target(
            name: "EventKitCore",
            linkerSettings: [
                .linkedFramework("EventKit"),
                .linkedFramework("CoreLocation"),
            ]
        ),
        .target(
            name: "EventKitCLI",
            dependencies: [
                "EventKitCore",
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
            ],
            resources: [
                .copy("Skills"),
            ]
        ),
        .executableTarget(
            name: "eventkit",
            dependencies: ["EventKitCLI"],
            exclude: ["Info.plist"],
            linkerSettings: [
                .unsafeFlags([
                    "-Xlinker", "-sectcreate",
                    "-Xlinker", "__TEXT",
                    "-Xlinker", "__info_plist",
                    "-Xlinker", "Sources/eventkit/Info.plist",
                ]),
            ]
        ),
        .testTarget(
            name: "EventKitCoreTests",
            dependencies: ["EventKitCore"]
        ),
        .testTarget(
            name: "EventKitCLITests",
            dependencies: ["EventKitCLI"]
        ),
    ]
)
