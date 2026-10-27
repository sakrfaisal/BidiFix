// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "BidiFix",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "BidiFix", targets: ["BidiFix"]),
        .executable(name: "BidiFixTestRunner", targets: ["BidiFixTestRunner"]),
        .library(name: "BidiFixCore", targets: ["BidiFixCore"])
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
        .executableTarget(
            name: "BidiFix",
            dependencies: [
                "BidiFixCore",
                "KeyboardShortcuts"
            ],
            path: "Sources/BidiFix",
            exclude: ["Resources/Info.plist", "Resources/AppIcon.icns", "Resources/MenuBarIcon.png", "Resources/MenuBarIcon@2x.png"]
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
