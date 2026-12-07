// swift-tools-version: 5.9
import PackageDescription

// Alignment-only edition. The personal edition keeps a manifest with the
// writing-assistant targets appended; both share everything above them.
let package = Package(
    name: "BidiFix",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        // Alignment-only app.
        .executable(name: "BidiFix", targets: ["BidiFix"]),
        .executable(name: "BidiFixTestRunner", targets: ["BidiFixTestRunner"]),
        .library(name: "BidiFixCore", targets: ["BidiFixCore"]),
        // Shared alignment UI. Exposed as a library so the personal edition can
        // consume it without duplicating the alignment code.
        .library(name: "BidiFixKit", targets: ["BidiFixKit"])
    ],
    dependencies: [
        .package(url: "https://github.com/sindresorhus/KeyboardShortcuts", exact: "1.15.0")
    ],
    targets: [
        .target(
            name: "BidiFixCore",
            dependencies: [],
            path: "Sources/BidiFixCore"
        ),
        // Shared alignment UI. It never imports BidiFixAI.
        .target(
            name: "BidiFixKit",
            dependencies: [
                "BidiFixCore",
                "KeyboardShortcuts"
            ],
            path: "Sources/BidiFixKit",
            exclude: [
                "Resources/Info.plist",
                "Resources/AppIcon.icns",
                "Resources/MenuBarIcon.png",
                "Resources/MenuBarIcon@2x.png",
                "Resources/en.lproj",
                "Resources/ar.lproj"
            ]
        ),
        // Alignment-only app shell.
        .executableTarget(
            name: "BidiFix",
            dependencies: ["BidiFixKit"],
            path: "Apps/BidiFix"
        ),
        .executableTarget(
            name: "BidiFixTestRunner",
            dependencies: ["BidiFixCore"],
            path: "Sources/BidiFixTestRunner"
        ),
        .testTarget(
            name: "BidiFixTests",
            dependencies: ["BidiFixCore"],
            path: "Tests/BidiFixTests"
        )
    ]
)
