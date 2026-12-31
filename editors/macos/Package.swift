// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "DiffwcViewer",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "DiffwcViewer",
            path: "Sources/DiffwcViewer"
        ),
        .testTarget(
            name: "DiffwcViewerTests",
            dependencies: ["DiffwcViewer"]
        )
    ]
)
