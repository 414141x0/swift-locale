// swift-tools-version: 6.4

import PackageDescription

let settings: [SwiftSetting] = [
    .enableExperimentalFeature("Lifetimes"), .enableUpcomingFeature("InternalImportsByDefault"), .swiftLanguageMode(.v6), .strictMemorySafety(),
]

let package = Package(
    name: "swift-locale",
    platforms: [.macOS("27.0"), .iOS("27.0"), .tvOS("27.0"), .watchOS("27.0"), .visionOS("27.0")],
    products: [.library(name: "LocaleKit", targets: ["LocaleKit"])],
    targets: [
        .target(name: "LocaleKit", swiftSettings: settings),
        .testTarget(name: "LocaleKitTests", dependencies: ["LocaleKit"], resources: [.copy("Files")], swiftSettings: settings),
    ]
)
