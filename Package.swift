// swift-tools-version:6.2

import PackageDescription
import CompilerPluginSupport

let package = Package(
    name: "FlyingFoxMacros",
    platforms: [
        .macOS(.v10_15), .iOS(.v13), .tvOS(.v13), .watchOS(.v8)
    ],
    products: [
        .library(
            name: "FlyingFoxMacros",
            targets: ["FlyingFoxMacros"]
        ),
    ],
    dependencies: [
        .package(url: "https://github.com/swhitty/FlyingFox.git", from: "0.29.0"),
        .package(url: "https://github.com/swiftlang/swift-syntax", "510.0.0"..<"606.0.0")
    ],
    targets: [
        .target(
            name: "FlyingFoxMacros",
            dependencies: [
                "Plugins",
                .product(name: "FlyingFox", package: "FlyingFox")
            ],
            path: "Macros/Sources",
            swiftSettings: .upcomingFeatures
        ),
        .testTarget(
            name: "FlyingFoxMacrosTests",
            dependencies: [
                "FlyingFoxMacros"
            ],
            path: "Macros/Tests",
            swiftSettings: .upcomingFeatures
        ),
        .testTarget(
            name: "PluginsTests",
            dependencies: [
                "Plugins",
                .product(name: "SwiftSyntaxMacrosGenericTestSupport", package: "swift-syntax")
            ],
            path: "Plugins/Tests",
            swiftSettings: .upcomingFeatures
        ),
        .macro(
            name: "Plugins",
            dependencies: [
                .product(name: "SwiftSyntaxMacros", package: "swift-syntax"),
                .product(name: "SwiftCompilerPlugin", package: "swift-syntax")
            ],
            path: "Plugins/Sources",
            swiftSettings: .upcomingFeatures
        )
    ]
)

extension Array where Element == SwiftSetting {

    static var upcomingFeatures: [SwiftSetting] {
        [
            .swiftLanguageMode(.v6),
            .defaultIsolation(nil),
            .enableUpcomingFeature("ExistentialAny"),
            .enableUpcomingFeature("ImmutableWeakCaptures"),
            .enableUpcomingFeature("InferIsolatedConformances"),
            .enableUpcomingFeature("MemberImportVisibility"),
            .enableUpcomingFeature("NonisolatedNonsendingByDefault")
        ]
    }
}
