// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PasteFlow",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "PasteFlow", targets: ["PasteFlow"])
    ],
    targets: [
        .executableTarget(
            name: "PasteFlow",
            path: "Sources/PasteFlow",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("Carbon"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("LinkPresentation"),
                .linkedFramework("Vision"),
                .linkedFramework("QuickLookUI"),
                .linkedFramework("CoreSpotlight"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("ImageIO")
            ]
        ),
        .testTarget(
            name: "PasteFlowTests",
            dependencies: ["PasteFlow"],
            path: "Tests/PasteFlowTests",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        )
    ]
)
