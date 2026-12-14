// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "Kilter",
    platforms: [.macOS(.v13)],
    targets: [
        // Pure logic (geometry, actions, shortcuts, layout memory). No AppKit, covered by tests.
        .target(name: "KilterCore"),
        // The menu bar app: Accessibility API, global shortcuts, menu, settings.
        .executableTarget(
            name: "Kilter",
            dependencies: ["KilterCore"],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("Carbon"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("SwiftUI"),
            ]
        ),
        .testTarget(name: "KilterCoreTests", dependencies: ["KilterCore"]),
    ]
)
