// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "T3KanbanMenuBar",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "KanbanCore"),
        .executableTarget(name: "T3KanbanApp", dependencies: ["KanbanCore"]),
        .testTarget(name: "KanbanCoreTests", dependencies: ["KanbanCore"]),
    ]
)
