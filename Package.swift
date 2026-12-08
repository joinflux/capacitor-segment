// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "JoinfluxCapacitorSegment",
    platforms: [.iOS(.v15)],
    products: [
        .library(
            name: "JoinfluxCapacitorSegment",
            targets: ["SegmentPlugin"])
    ],
    dependencies: [
        .package(url: "https://github.com/ionic-team/capacitor-swift-pm.git", from: "8.0.0"),
        .package(url: "https://github.com/segmentio/analytics-swift.git", from: "1.10.4")
    ],
    targets: [
        .target(
            name: "SegmentPlugin",
            dependencies: [
                .product(name: "Capacitor", package: "capacitor-swift-pm"),
                .product(name: "Cordova", package: "capacitor-swift-pm"),
                .product(name: "Segment", package: "analytics-swift")
            ],
            path: "ios/Sources/SegmentPlugin")
    ]
)
