// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "panchang",
    platforms: [.macOS(.v14)],
    products: [.library(name: "PanchangExt", targets: ["PanchangExt"])],
    dependencies: [.package(url: "https://github.com/rish139/riskell-kit", from: "0.6.0")],
    targets: [.target(name: "PanchangExt", dependencies: [.product(name: "RiskellKit", package: "riskell-kit")])]
)
