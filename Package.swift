// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "JoyKeys",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "JoyKeys",
            path: "Sources/JoyKeys",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("GameController"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("Carbon"),
            ]
        )
    ]
)
