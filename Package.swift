// swift-tools-version:6.2

import PackageDescription

let package = Package(
  name: "todo_or_die",
  platforms: [
    .iOS(.v26),
    .macOS(.v26),
    .watchOS(.v26),
    .tvOS(.v26),
    .visionOS(.v26)
  ],
  products: [
    .library(name: "TodoOrDie", targets: ["TodoOrDie"])
  ],
  targets: [
    .target(name: "TodoOrDie"),
    .testTarget(name: "TodoOrDieTests", dependencies: ["TodoOrDie"])
  ]
)
