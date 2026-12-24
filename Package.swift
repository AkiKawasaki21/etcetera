// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Etcetera",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "EtceteraCore", targets: ["EtceteraCore"]),
        .executable(name: "Etcetera", targets: ["EtceteraApp"]),
        .executable(name: "etcetera-bench", targets: ["EtceteraBench"]),
    ],
    targets: [
        // Pure Swift, no UI: learns a loop from examples and predicts the rest.
        .target(name: "EtceteraCore"),
        // The Mac app: demo windows, ghost preview, Tab handling.
        .executableTarget(
            name: "EtceteraApp",
            dependencies: ["EtceteraCore"],
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
        .executableTarget(name: "EtceteraBench", dependencies: ["EtceteraCore"]),
        .testTarget(name: "EtceteraCoreTests", dependencies: ["EtceteraCore"]),
        .testTarget(
            name: "EtceteraAppTests",
            dependencies: ["EtceteraApp"],
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
    ]
)
