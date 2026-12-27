// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MathkuKit",
    platforms: [.iOS(.v17), .macOS(.v13)],
    products: [
        .library(name: "Model", targets: ["Model"]),
        .library(name: "Study", targets: ["Study"]),
        .library(name: "FileExchange", targets: ["FileExchange"]),
        .library(name: "SQLiteStore", targets: ["SQLiteStore"])
    ],
    targets: [
        .target(name: "Model"),
        .target(name: "Study", dependencies: ["Model"]),
        .target(name: "FileExchange", dependencies: ["Model"], resources: [.copy("content.json")]),
        .target(name: "SQLiteStore", dependencies: ["Model", "Study"], linkerSettings: [.linkedLibrary("sqlite3")]),
        .testTarget(name: "ModelTests", dependencies: ["Model"]),
        .testTarget(name: "StudyTests", dependencies: ["Study", "Model"]),
        .testTarget(name: "SQLiteStoreTests", dependencies: ["Model", "Study", "SQLiteStore", "FileExchange"])
    ]
)
