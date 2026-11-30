// swift-tools-version: 5.9
// 给自己的 App / 测试目标拷贝用的骨架。不调用 CLLocationManager。
import PackageDescription

let package = Package(
    name: "TrajectorySample",
    products: [
        .library(name: "TrajectorySample", targets: ["TrajectorySample"])
    ],
    dependencies: [
        .package(path: "../ios-location-logger")
    ],
    targets: [
        .target(
            name: "TrajectorySample",
            dependencies: [
                .product(name: "LocationLoggerCore", package: "ios-location-logger")
            ]
        ),
        .testTarget(
            name: "TrajectorySampleTests",
            dependencies: [
                "TrajectorySample",
                .product(name: "LocationLoggerCore", package: "ios-location-logger")
            ]
        )
    ]
)
