// swift-tools-version: 6.4
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
// Copyright (c) 2026 The bare-swift Project Authors.

import PackageDescription

let package = Package(
    name: "swift-time",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "Time", targets: ["Time"])
    ],
    dependencies: [
        .package(url: "https://github.com/swiftlang/swift-docc-plugin.git", from: "1.4.0")
    ],
    targets: [
        .target(
            name: "Time",
            linkerSettings: [
                // Double.rounded() and truncatingRemainder(dividingBy:) lower to
                // libm's round/rint/fmod. Without Foundation nothing else links
                // libm on Linux, so an executable that uses Time fails to link.
                .linkedLibrary("m", .when(platforms: [.linux, .android]))
            ]
        ),
        .testTarget(
            name: "TimeTests",
            dependencies: ["Time"]
        )
    ]
)
