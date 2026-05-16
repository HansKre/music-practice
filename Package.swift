// swift-tools-version: 5.10

import PackageDescription

let package = Package(
    name: "MusicPractice",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "MusicPractice",
            path: "MusicPractice",
            exclude: ["Resources"]
        ),
    ]
)
