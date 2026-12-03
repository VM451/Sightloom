// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "Sightloom",
    platforms: [
        .macOS(.v27)
    ],
    products: [
        .executable(name: "sightloom", targets: ["sightloom"]),
        .library(name: "SightloomCore", targets: ["SightloomCore"])
    ],
    dependencies: [
        .package(url: "https://github.com/modelcontextprotocol/swift-sdk.git", exact: "0.12.1"),
        .package(url: "https://github.com/apple/swift-argument-parser.git", exact: "1.8.2")
    ],
    targets: [
        .target(
            name: "SightloomCore",
            dependencies: []
        ),
        .target(
            name: "SightloomMCP",
            dependencies: [
                "SightloomCore",
                .product(name: "MCP", package: "swift-sdk")
            ]
        ),
        .executableTarget(
            name: "sightloom",
            dependencies: [
                "SightloomCore",
                "SightloomMCP",
                .product(name: "ArgumentParser", package: "swift-argument-parser")
            ]
        ),
        .testTarget(
            name: "SightloomCoreTests",
            dependencies: ["SightloomCore"]
        ),
        .testTarget(
            name: "SightloomMCPTests",
            dependencies: ["SightloomMCP", "SightloomCore"]
        )
    ]
)
