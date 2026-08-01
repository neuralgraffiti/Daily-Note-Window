// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "DailyNoteWindowV2",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "DailyNoteWindowV2Launcher", targets: ["DailyNoteWindowV2Launcher"]),
    ],
    targets: [
        .executableTarget(name: "DailyNoteWindowV2Launcher"),
        .testTarget(
            name: "DailyNoteWindowV2LauncherTests",
            dependencies: ["DailyNoteWindowV2Launcher"]
        ),
    ]
)
