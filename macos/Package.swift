// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ArabiziIME",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .library(name: "ArabiziCore", targets: ["ArabiziCore"]),
        .executable(name: "Arabizi", targets: ["Arabizi"]),
        .executable(name: "arabizi-ctl", targets: ["ArabiziCtl"])
    ],
    targets: [
        .target(
            name: "ArabiziCore",
            path: "Sources/ArabiziCore"
        ),
        .executableTarget(
            name: "Arabizi",
            dependencies: ["ArabiziCore"],
            path: "Sources/Arabizi",
            linkerSettings: [
                .linkedFramework("Cocoa"),
                .linkedFramework("InputMethodKit"),
                .linkedFramework("Carbon")
            ]
        ),
        .executableTarget(
            name: "ArabiziCtl",
            path: "Sources/ArabiziCtl",
            linkerSettings: [
                .linkedFramework("Carbon"),
                .linkedFramework("Foundation")
            ]
        ),
        .testTarget(
            name: "ArabiziCoreTests",
            dependencies: ["ArabiziCore"],
            path: "Tests/ArabiziCoreTests"
        )
    ]
)
