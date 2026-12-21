// swift-tools-version: 6.4
import CompilerPluginSupport
import PackageDescription

let warnings: [SwiftSetting] =
  Context.environment["ASYNC_OBSERVABLE_STRICT"] == "1" ? [.treatAllWarnings(as: .error)] : []
let settings: [SwiftSetting] = [.enableUpcomingFeature("ApproachableConcurrency")] + warnings
let macros = TargetDependencyCondition.when(traits: ["Macros"])

let package = Package(
  name: "AsyncObservable",
  platforms: [.iOS(.v18), .macOS(.v15), .watchOS(.v11), .tvOS(.v18), .visionOS(.v2)],
  products: [
    .library(name: "AsyncObservable", targets: ["AsyncObservable"]),
    .library(name: "AsyncEvents", targets: ["AsyncEvents"]),
  ],
  traits: [.trait(name: "Macros", description: "Enable @StateFeed and @Events for publishers.")],
  dependencies: [
    .package(url: "https://github.com/swiftlang/swift-syntax.git", from: "604.0.0")
  ],
  targets: [
    .target(
      name: "AsyncObservable",
      dependencies: [.target(name: "AsyncObservableMacros", condition: macros)],
      swiftSettings: settings
    ),
    .target(
      name: "AsyncEvents",
      dependencies: [.target(name: "AsyncObservableMacros", condition: macros)],
      swiftSettings: settings
    ),
    .macro(
      name: "AsyncObservableMacros",
      dependencies: [
        .product(name: "SwiftCompilerPlugin", package: "swift-syntax", condition: macros),
        .product(name: "SwiftSyntax", package: "swift-syntax", condition: macros),
        .product(name: "SwiftSyntaxBuilder", package: "swift-syntax", condition: macros),
        .product(name: "SwiftSyntaxMacros", package: "swift-syntax", condition: macros),
      ],
      swiftSettings: warnings
    ),
    .testTarget(name: "AsyncObservableTests", dependencies: ["AsyncObservable"], swiftSettings: settings),
    .testTarget(name: "AsyncEventsTests", dependencies: ["AsyncEvents"], swiftSettings: settings),
  ]
)
