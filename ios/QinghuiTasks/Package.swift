// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "QinghuiTasks",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "QinghuiTasksCore", targets: ["QinghuiTasksCore"]),
        .executable(name: "QinghuiCoreCheck", targets: ["QinghuiCoreCheck"]),
        .executable(name: "QinghuiTasksApp", targets: ["QinghuiTasksApp"]),
    ],
    targets: [
        .systemLibrary(name: "CSQLite"),
        .target(name: "QinghuiTasksCore", dependencies: ["CSQLite"]),
        .executableTarget(name: "QinghuiCoreCheck", dependencies: ["QinghuiTasksCore"]),
        .executableTarget(name: "QinghuiTasksApp", dependencies: ["QinghuiTasksCore"]),
    ]
)
