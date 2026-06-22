// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "ObsidianJournal",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "ObsidianJournal",
            path: "Sources/ObsidianJournal"
        )
    ]
)
