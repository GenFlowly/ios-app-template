// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "IOSAppTemplate",
    platforms: [.iOS(.v18)],
    products: [
        .library(name: "ObservabilityKit", targets: ["ObservabilityKit"]),
        .library(name: "SentryAdapter", targets: ["SentryAdapter"]),
        .library(name: "ConfigKit", targets: ["ConfigKit"]),
    ],
    dependencies: [
        .package(url: "https://github.com/getsentry/sentry-cocoa.git", exact: "9.32.0"),
    ],
    targets: [
        .target(name: "ObservabilityKit"),
        .target(
            name: "SentryAdapter",
            dependencies: ["ObservabilityKit", .product(name: "Sentry", package: "sentry-cocoa")]
        ),
        .target(name: "ConfigKit"),
        .testTarget(name: "ObservabilityKitTests", dependencies: ["ObservabilityKit"]),
        .testTarget(name: "SentryAdapterTests", dependencies: ["SentryAdapter", "ObservabilityKit"]),
        .testTarget(name: "ConfigKitTests", dependencies: ["ConfigKit"]),
    ]
)
