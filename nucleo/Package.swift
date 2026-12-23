// swift-tools-version: 6.0
import Foundation
import PackageDescription

// Sul PC le prove girano ottimizzate, altrimenti il confronto di migliaia di foto dura minuti.
let veloce: [SwiftSetting] = ProcessInfo.processInfo.environment["LARGO_PC"] == nil ? [] : [.unsafeFlags(["-Ounchecked"])]

let package = Package(
    name: "Nucleo",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [.library(name: "Nucleo", targets: ["Nucleo"])],
    targets: [
        .target(name: "Nucleo", swiftSettings: [.swiftLanguageMode(.v5)] + veloce),
        .testTarget(name: "NucleoTests", dependencies: ["Nucleo"], swiftSettings: [.swiftLanguageMode(.v5)]),
    ]
)
