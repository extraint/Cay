// swift-tools-version: 6.2
import PackageDescription

var targets: [Target] = [
    // Pure logic with no Apple-only frameworks, so it can be tested anywhere.
    .target(name: "CayCore", swiftSettings: [.swiftLanguageMode(.v5)]),
    .testTarget(name: "CayCoreTests", dependencies: ["CayCore"], swiftSettings: [.swiftLanguageMode(.v5)]),
]

#if os(macOS)
targets.append(
    .executableTarget(name: "Cay", dependencies: ["CayCore"], swiftSettings: [.swiftLanguageMode(.v5)])
)
targets.append(
    .testTarget(name: "CayTests", dependencies: ["Cay"], swiftSettings: [.swiftLanguageMode(.v5)])
)
#endif

let package = Package(name: "Cay", platforms: [.macOS("27.0")], targets: targets)
