//
// Tevorix VNC
// Copyright (c) 2026 Tevorix Labs
// SPDX-License-Identifier: GPL-2.0-or-later
//
// See LICENSE for licensing details.
//

import SwiftUI
import AppKit
import CoreText

struct Brand {
    var dark: Bool
    private func c(_ hex: UInt32) -> Color {
        Color(red: Double((hex >> 16) & 255) / 255, green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255)
    }
    var bg: Color { c(dark ? 0x0a0a0a : 0xf2f1ed) }
    var surface: Color { c(dark ? 0x141414 : 0xfafaf8) }
    var elevated: Color { c(dark ? 0x1f1f1f : 0xffffff) }
    var border: Color { c(dark ? 0x2a2a2a : 0xe2e0d8) }
    var strongBorder: Color { c(dark ? 0x404040 : 0xcbc8bc) }
    var accent: Color { c(dark ? 0xd4a017 : 0x9a7b12) }
    var onAccent: Color { c(dark ? 0x0a0a0a : 0xffffff) }
    var text: Color { c(dark ? 0xffffff : 0x0a0a0a) }
    var secondary: Color { c(dark ? 0xa3a3a3 : 0x5c5a52) }
    var success: Color { c(dark ? 0x4ade80 : 0x166534) }
    var danger: Color { c(dark ? 0xf87171 : 0x991b1b) }
    static func resource(_ name: String, ext: String) -> URL? {
        Bundle.main.url(forResource: name, withExtension: ext, subdirectory: "Brand") ?? Bundle.module.url(forResource: name, withExtension: ext, subdirectory: "Brand")
    }
    static func image(_ name: String) -> Image {
        if let url = resource(name, ext: "png"), let image = NSImage(contentsOf: url) { return Image(nsImage: image) }
        return Image(systemName: "display")
    }
    static func loadFonts() {
        guard let folder = Bundle.main.url(forResource: "Brand", withExtension: nil) ?? Bundle.module.url(forResource: "Brand", withExtension: nil),
              let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) else { return }
        for file in files where ["ttf", "otf"].contains(file.pathExtension.lowercased()) {
            CTFontManagerRegisterFontsForURL(file as CFURL, .process, nil)
        }
    }
    static func body(_ size: CGFloat = 14, weight: Font.Weight = .regular) -> Font {
        NSFont(name: "SourceSans3-Regular", size: size) != nil
        ? .custom("SourceSans3-Regular", size: size).weight(weight) : .system(size: size, weight: weight)
    }
    static func heading(_ size: CGFloat = 29) -> Font {
        NSFont(name: "SourceSerif4-Semibold", size: size) != nil
        ? .custom("SourceSerif4-Semibold", size: size) : .system(size: size, weight: .semibold, design: .serif)
    }
}
