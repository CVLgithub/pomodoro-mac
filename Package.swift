// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "PomodoroMac",
    defaultLocalization: "de",
    platforms: [
        .macOS(.v10_15)
    ],
    products: [
        .library(name: "PomodoroCore", targets: ["PomodoroCore"]),
        .executable(name: "PomodoroMac", targets: ["PomodoroMac"])
    ],
    targets: [
        // Updates from GitHub. 2.9.x is the last line of Sparkle that runs on macOS 10.15: 2.10 needs macOS 12.
        .binaryTarget(
            name: "Sparkle",
            url: "https://github.com/sparkle-project/Sparkle/releases/download/2.9.6/Sparkle-for-Swift-Package-Manager.zip",
            checksum: "8d5fb41d960b43f4a68aa14126bf62b098544ec8d191cdcc73eb14e63a8e7606"
        ),
        .target(
            name: "PomodoroCore",
            path: "Sources/PomodoroCore",
            linkerSettings: [
                .linkedLibrary("sqlite3"),
                .linkedFramework("Security")
            ]
        ),
        .executableTarget(
            name: "PomodoroMac",
            dependencies: ["PomodoroCore", "Sparkle"],
            path: "Sources/PomodoroMac",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("Carbon"),
                .linkedFramework("QuartzCore"),
                .linkedFramework("Security"),
                .linkedFramework("UserNotifications"),
                // Where the app bundle has Sparkle.
                .unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])
            ]
        ),
        .testTarget(
            name: "PomodoroCoreTests",
            dependencies: ["PomodoroCore"],
            path: "Tests/PomodoroCoreTests"
        )
    ]
)
