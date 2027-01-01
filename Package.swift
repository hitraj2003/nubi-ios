// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Nubi",
    platforms: [.iOS("17.5")],
    products: [.library(name: "Nubi", targets: ["Nubi"])],
    dependencies: [.package(url: "https://github.com/n0-computer/iroh-ffi", exact: "2.0.0")],
    targets: [.target(name: "Nubi", dependencies: [.product(name: "IrohLib", package: "iroh-ffi")], resources: [.copy("Fonts")])]
)
