// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "VaultKlip",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "VaultKlipCore",
            targets: ["VaultKlipCore"]
        ),
        .executable(
            name: "VaultKlip",
            targets: ["VaultKlip"]
        )
    ],
    targets: [
        .target(
            name: "VaultKlipCore",
            dependencies: [],
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ],
            linkerSettings: [
                .linkedLibrary("sqlite3"),
                .linkedFramework("AppKit"),
                .linkedFramework("Vision"),
                .linkedFramework("CryptoKit"),
                .linkedFramework("UniformTypeIdentifiers")
            ]
        ),
        .executableTarget(
            name: "VaultKlip",
            dependencies: ["VaultKlipCore"],
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("Carbon"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("ServiceManagement")
            ]
        ),
        .testTarget(
            name: "VaultKlipTests",
            dependencies: ["VaultKlipCore"],
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        )
    ]
)
