// swift-tools-version: 5.9
// 核心库不含界面。Linux 上 `swift test` 只编译这一层。
// CoreLocation 适配放在 canImport 里，Linux 不会编译它。
import PackageDescription

let package = Package(
    name: "LocationLoggerCore",
    products: [
        .library(name: "LocationLoggerCore", targets: ["LocationLoggerCore"])
    ],
    targets: [
        .target(name: "LocationLoggerCore"),
        .testTarget(name: "LocationLoggerCoreTests", dependencies: ["LocationLoggerCore"])
    ]
)
