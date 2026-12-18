// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ReviewHub",
    platforms: [.macOS(.v14)],
    products: [.library(name: "ReviewHubPlugin", targets: ["ReviewHubPlugin"])],
    dependencies: [.package(path: "../../packages/MenoPluginKit")],
    targets: [
        .target(name: "ReviewHubPlugin", dependencies: [.product(name: "MenoPluginKit", package: "MenoPluginKit")]),
    ],
    swiftLanguageModes: [.v5]
)
