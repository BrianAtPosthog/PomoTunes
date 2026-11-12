// swift-tools-version: 5.9
import PackageDescription

// Platform-neutral core shared by the Mac, iPhone, and Watch apps:
// the session model, the timer engine, link parsing, and the app-group storage.
let package = Package(
    name: "PomoCore",
    platforms: [.macOS(.v14), .iOS(.v17), .watchOS(.v10)],
    products: [.library(name: "PomoCore", targets: ["PomoCore"])],
    targets: [
        .target(name: "PomoCore", linkerSettings: [.linkedLibrary("sqlite3")]),
        .testTarget(name: "PomoCoreTests", dependencies: ["PomoCore"]),
    ]
)
