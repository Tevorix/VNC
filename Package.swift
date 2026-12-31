// swift-tools-version: 5.9
//
// Tevorix VNC
// Copyright (c) 2026 Tevorix Labs
// SPDX-License-Identifier: GPL-2.0-or-later
//
// See LICENSE for licensing details.
//

import PackageDescription
import Foundation

// Xcode launched from Finder may not inherit the shell's pkg-config path.
#if arch(arm64)
let defaultPrefix = "/opt/homebrew"
#else
let defaultPrefix = "/usr/local"
#endif
let brew = ProcessInfo.processInfo.environment["HOMEBREW_PREFIX"] ?? defaultPrefix
let vnc = brew + "/opt/libvncserver"

let crypto = ProcessInfo.processInfo.environment["TEVORIX_SSL"] ?? brew + "/opt/openssl@3"
let package = Package(
    name: "TevorixRemote",
    platforms: [.macOS("27.0")],
    products: [.executable(name: "TevorixRemote", targets: ["TevorixRemote"])],
    targets: [
        .target(
            name: "VNCBridge",
            cSettings: [
                .unsafeFlags(["-I" + brew + "/opt/libgcrypt/include", "-I" + brew + "/opt/libgpg-error/include", "-I" + crypto + "/include", "-I" + vnc + "/include", "-I" + brew + "/include"])
            ]
        ),
        .executableTarget(
            name: "TevorixRemote",
            dependencies: ["VNCBridge"],
            resources: [.copy("Resources/Brand")],
            linkerSettings: [
                .unsafeFlags(["-L" + brew + "/opt/libgcrypt/lib", "-L" + crypto + "/lib", "-L" + vnc + "/lib", "-L" + brew + "/lib"]),
                .linkedLibrary("gcrypt"), .linkedLibrary("vncclient"), .linkedLibrary("ssl"), .linkedLibrary("crypto"),
                .linkedFramework("Security"),
                .linkedFramework("CoreText")
            ]
        )
    ],
    swiftLanguageVersions: [.v5]
)
