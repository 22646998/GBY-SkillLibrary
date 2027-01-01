// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "KubaiIcons",
    platforms: [.macOS(.v14)],
    products: [.library(name: "KubaiIcons", targets: ["KubaiIcons"])],
    targets: [
        .target(name: "KubaiIcons", resources: [.copy("Resources/duotone.json.deflate"), .copy("Resources/line.json.deflate")]),
        .testTarget(name: "KubaiIconsTests", dependencies: ["KubaiIcons"]),
    ]
)
