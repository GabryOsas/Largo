// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Nucleo",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [.library(name: "Nucleo", targets: ["Nucleo"])],
    targets: [
        .target(name: "Nucleo", swiftSettings: [.swiftLanguageMode(.v5), .unsafeFlags(["-Ounchecked"], .when(platforms: [.windows]))]),
        .testTarget(name: "NucleoTests", dependencies: ["Nucleo"], swiftSettings: [.swiftLanguageMode(.v5)]),
    ]
)
