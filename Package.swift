// swift-tools-version: 6.2
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription
import CompilerPluginSupport

let package = Package(
    name: "JavaScriptBridgeKit",
    platforms: [.iOS(.v15), .macOS(.v12)],
    products: [
        .library(name: "JavaScriptBridgeKit", targets: ["JavaScriptBridgeKit"]),
    ],
    dependencies: [
        .package(url: "https://github.com/swiftlang/swift-syntax.git", exact: "602.0.0"),
    ],
    targets: [
        .macro(name: "JavaScriptBridgeMacros", dependencies: [
            .product(name: "SwiftCompilerPlugin", package: "swift-syntax"),
            .product(name: "SwiftSyntaxMacros", package: "swift-syntax"),
            .product(name: "SwiftSyntaxBuilder", package: "swift-syntax"),
        ]),
        .target(
            name: "JavaScriptBridgeKit",
            dependencies: ["JavaScriptBridgeMacros"],
            resources: [.process("Resources")]
        ),
        
        .testTarget(name: "JavaScriptBridgeMacrosTests", dependencies: [
            "JavaScriptBridgeMacros",
            .product(name: "SwiftSyntaxMacrosGenericTestSupport", package: "swift-syntax"),
        ]),
        .testTarget(name: "JavaScriptBridgeKitTests", dependencies: ["JavaScriptBridgeKit"]),
    ],
    swiftLanguageModes: [.v6]
)
