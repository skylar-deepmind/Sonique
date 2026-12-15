// swift-tools-version: 6.0
import PackageDescription

let package = Package(
  name: "Sonique",
  platforms: [.macOS(.v14), .iOS(.v17)],
  targets: [
    .target(name: "SoniqueKit", path: "Sources", resources: [.copy("MacIcons")]),
    .testTarget(name: "SoniqueTests", dependencies: ["SoniqueKit"], path: "Tests"),
  ]
)
