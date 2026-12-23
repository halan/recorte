// swift-tools-version: 6.0
import PackageDescription

let package = Package(
  name: "PIIExample",
  platforms: [.macOS(.v14)],
  dependencies: [.package(name: "Recorte", path: "../..")],
  targets: [
    .executableTarget(
      name: "Example", dependencies: [.product(name: "RecortePII", package: "Recorte")])
  ]
)
