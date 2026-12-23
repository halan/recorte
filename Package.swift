// swift-tools-version: 6.0
import PackageDescription

let domains: [Target.Dependency] = ["Capture", "ImageEditing", "Privacy", "Sharing", "VideoStudio"]
let desktop = domains + ["MacAdapters"]
// The legacy desktop test harness drives AppKit callbacks in Swift 5 mode.
let testSettings: [SwiftSetting] = [.swiftLanguageMode(.v5)]

let package = Package(
  name: "Recorte",
  platforms: [.macOS(.v14)],
  products: [
    .library(name: "RecortePII", targets: ["RecortePII"]),
    .executable(name: "Recorte", targets: ["Recorte"]),
    .executable(name: "RecorteUITests", targets: ["RecorteUITests"]),
  ],
  targets: [
    .target(name: "Capture"),
    .target(name: "ImageEditing"),
    .target(name: "RecortePII"),
    .target(name: "Privacy", dependencies: ["RecortePII"]),
    .target(name: "Sharing"),
    .target(name: "VideoStudio"),
    .target(name: "MacAdapters", dependencies: domains + ["RecortePII"]),
    .target(name: "RecorteApp", dependencies: desktop),
    .executableTarget(name: "Recorte", dependencies: ["RecorteApp", "MacAdapters", "Sharing"]),
    .executableTarget(
      name: "RecorteUITests", dependencies: desktop + ["RecorteApp"],
      path: "Tests/RecorteUITests", swiftSettings: testSettings),
    .testTarget(
      name: "RecorteAppTests", dependencies: ["RecorteApp", "ImageEditing", "Capture", "MacAdapters"],
      swiftSettings: testSettings),
    .testTarget(name: "CaptureTests", dependencies: ["Capture"]),
    .testTarget(name: "ImageEditingTests", dependencies: ["ImageEditing"]),
    .testTarget(name: "PrivacyTests", dependencies: ["Privacy", "RecortePII"]),
    .testTarget(name: "SharingTests", dependencies: ["Sharing"]),
    .testTarget(name: "VideoStudioTests", dependencies: ["VideoStudio"]),
    .testTarget(name: "MacAdaptersTests", dependencies: desktop + ["RecortePII"]),
  ]
)
