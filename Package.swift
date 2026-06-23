// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "ObsidianJournal",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "JournalCore", path: "Sources/JournalCore"),
        .executableTarget(
            name: "ObsidianJournal",
            dependencies: ["JournalCore"],
            path: "Sources/ObsidianJournal"
        ),
        .testTarget(
            name: "JournalCoreTests",
            dependencies: ["JournalCore"],
            path: "Tests/JournalCoreTests"
        ),
    ]
)
