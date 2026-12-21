// swift-tools-version: 6.4
import PackageDescription

let warnings: [SwiftSetting] =
  Context.environment["ASYNC_OBSERVABLE_STRICT"] == "1" ? [.treatAllWarnings(as: .error)] : []
let settings: [SwiftSetting] =
  [
    .enableUpcomingFeature("ApproachableConcurrency"),
    .enableUpcomingFeature("MemberImportVisibility"),
  ] + warnings
let state = Target.Dependency.product(name: "AsyncObservable", package: "AsyncObservable")

let package = Package(
  name: "ReadingCheck",
  platforms: [.iOS(.v18), .macOS(.v15)],
  dependencies: [.package(name: "AsyncObservable", path: "../..", traits: ["Macros"])],
  targets: [
    .target(
      name: "ReadingKit",
      dependencies: [state, .product(name: "AsyncEvents", package: "AsyncObservable")],
      swiftSettings: settings
    ),
    .executableTarget(
      name: "ReadingCheck",
      dependencies: ["ReadingKit", state],
      swiftSettings: settings + [.defaultIsolation(MainActor.self)]
    ),
  ]
)
