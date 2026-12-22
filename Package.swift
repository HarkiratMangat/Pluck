// swift-tools-version:5.10
import PackageDescription

let ort = "\(Context.packageDirectory)/Vendor/onnxruntime/lib"

let package = Package(
    name: "Pluck",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "COnnx", path: "Sources/COnnx", publicHeadersPath: "include",
            cSettings: [.define("ACCELERATE_NEW_LAPACK")], linkerSettings: [.linkedFramework("Accelerate")]),
        .target(
            name: "PluckCore", dependencies: ["COnnx"], path: "Sources/PluckCore",
            swiftSettings: [.unsafeFlags(["-Ounchecked"], .when(configuration: .release))],
            linkerSettings: [
                .unsafeFlags(["-L\(ort)", "-lonnxruntime"]),
                .linkedFramework("Accelerate"),
            ]),
        .executableTarget(
            name: "Pluck", dependencies: ["PluckCore"], path: "Sources/Pluck",
            linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])]),
        .executableTarget(
            name: "PluckBench", dependencies: ["PluckCore"], path: "Sources/PluckBench",
            linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", ort])]),
    ]
)
