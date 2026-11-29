// swift-tools-version: 6.2
import PackageDescription
let package = Package(name: "DKAudioPlayer", platforms: [.iOS(.v17), .macOS(.v14)], products: [.library(name: "DKAudioPlayer", targets: ["DKAudioPlayer"])], targets: [.target(name: "DKAudioPlayer"), .testTarget(name: "DKAudioPlayerTests", dependencies: ["DKAudioPlayer"])])
