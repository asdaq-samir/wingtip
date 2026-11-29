// swift-tools-version: 6.2
// The iPhone app's logic (docs/NATIVE.md, "WingtipKit"): its screens' view
// models, the servers' clients and the engine's binding, with no SwiftUI,
// UIKit or MapKit, so `swift test` checks them on Linux in seconds
// (scripts/ci/ios_logic.sh, a pull request's ios-logic job). The app
// builds on it through project.yml's `packages:`; the Apple-only services
// a model uses (the Keychain, location, ...) are protocols here, the real
// types the app's. Swift is .tool-versions' (6.4.2): this line names the
// oldest tools that read the settings below.
import PackageDescription

/// The app's own Swift settings (project.yml's): main actor by default,
/// Approachable Concurrency, Swift 6's complete checking, warnings fatal.
let app: [SwiftSetting] = [
    .defaultIsolation(MainActor.self),
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
    .enableUpcomingFeature("InferIsolatedConformances"),
    .treatAllWarnings(as: .error),
]

/// The engine's C module: the XCFramework build-xcframework.sh writes on a
/// Mac, the static library and module map build-linux.sh writes on Linux.
/// Neither is committed.
#if os(Linux)
let engineFFI: Target = .systemLibrary(name: "WingtipEngineFFI", path: "Engine/linux")
let engineLink: [LinkerSetting] = [.unsafeFlags(["-L\(Context.packageDirectory)/Engine/linux"])]
#else
let engineFFI: Target = .binaryTarget(name: "WingtipEngineFFI", path: "Engine/apple/WingtipEngineFFI.xcframework")
let engineLink: [LinkerSetting] = []
#endif

let package = Package(
    name: "WingtipKit",
    platforms: [.iOS("27.0"), .macOS("27.0")],
    products: [
        .library(name: "WingtipKit", targets: ["WingtipKit"]),
        .library(name: "PlannerAPI", targets: ["PlannerAPI"]),
        .library(name: "GatewayAPI", targets: ["GatewayAPI"]),
        .library(name: "WingtipEngine", targets: ["WingtipEngine"]),
    ],
    // The versions project.yml names for the app (the repo's one place for
    // them): this package is the app's, so it pins them exactly too.
    dependencies: [
        .package(url: "https://github.com/apple/swift-openapi-runtime", exact: "1.13.4"),
        .package(url: "https://github.com/apple/swift-http-types", exact: "1.8.0"),
        .package(url: "https://github.com/apple/swift-openapi-urlsession", exact: "1.4.0"),
    ],
    targets: [
        engineFFI,
        // The Swift uniffi-bindgen writes over the C module (not committed:
        // copied here by build-xcframework.sh and build-linux.sh).
        .target(name: "WingtipEngine", dependencies: ["WingtipEngineFFI"], linkerSettings: engineLink),
        // The servers' clients, written by scripts/build/api-models-apps.sh
        // with swift-openapi-generator and committed.
        .target(name: "PlannerAPI", dependencies: openAPI, path: "API/PlannerAPI"),
        .target(name: "GatewayAPI", dependencies: openAPI, path: "API/GatewayAPI"),
        .target(
            name: "WingtipKit",
            dependencies: [
                "WingtipEngine", "PlannerAPI", "GatewayAPI",
                .product(name: "OpenAPIRuntime", package: "swift-openapi-runtime"),
                .product(name: "HTTPTypes", package: "swift-http-types"),
                .product(name: "OpenAPIURLSession", package: "swift-openapi-urlsession"),
            ],
            swiftSettings: app),
        .testTarget(name: "WingtipKitTests", dependencies: ["WingtipKit"], swiftSettings: app),
    ])

var openAPI: [Target.Dependency] {
    [
        .product(name: "OpenAPIRuntime", package: "swift-openapi-runtime"),
        .product(name: "HTTPTypes", package: "swift-http-types"),
    ]
}
