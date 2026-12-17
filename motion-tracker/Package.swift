// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MotionTracker",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "MotionTracker", targets: ["MotionTracker"]),
        .executable(name: "MotionTrackerProbe", targets: ["MotionTrackerProbe"]),
    ],
    targets: [
        .executableTarget(
            name: "MotionTracker",
            path: "Sources",
            exclude: ["Probe", "Resources"],
            sources: ["App", "Camera", "PoseEstimation", "Diagnostics", "Calibration", "PoseProcessing", "Networking"],
            swiftSettings: [
                .swiftLanguageMode(.v5),
                .unsafeFlags([
                    "-Xlinker", "-sectcreate",
                    "-Xlinker", "__TEXT",
                    "-Xlinker", "__info_plist",
                    "-Xlinker", "Sources/Resources/Info.plist",
                ], .when(platforms: [.macOS])),
            ],
            linkerSettings: [
                .linkedFramework("AVFoundation"),
                .linkedFramework("Vision"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("AppKit"),
                .linkedFramework("CoreMedia"),
                .linkedFramework("CoreVideo"),
                .linkedFramework("Network"),
            ]
        ),
        .executableTarget(
            name: "MotionTrackerProbe",
            path: "Sources/Probe",
            swiftSettings: [.swiftLanguageMode(.v5)],
            linkerSettings: [
                .linkedFramework("AVFoundation"),
                .linkedFramework("Vision"),
                .linkedFramework("CoreMedia"),
            ]
        ),
    ]
)