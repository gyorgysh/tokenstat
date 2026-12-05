// SPDX-License-Identifier: LicenseRef-tokenstat-source-available
import SwiftUI

struct AsciiPalette: Equatable {
    let bg: UInt32
    let accent: UInt32
    let secondary: UInt32
    let light: Bool
    let oled: Bool
    let ramp: [UInt32]
    let codeLow: UInt32
    let codeHigh: UInt32
    let codeInk: UInt32

    init(bg: UInt32, accent: UInt32, secondary: UInt32, light: Bool, oled: Bool) {
        self.bg = bg
        self.accent = accent
        self.secondary = secondary
        self.light = light
        self.oled = oled
        ramp = [AsciiKit.mix(bg, accent, 0.35), AsciiKit.mix(bg, accent, 0.6),
                accent, AsciiKit.mix(accent, secondary, 0.5), secondary]
        codeLow = AsciiKit.mix(bg, accent, light ? 0.3 : 0.45)
        codeHigh = AsciiKit.mix(bg, accent, light ? 0.85 : 1)
        codeInk = AsciiKit.mix(bg, accent, 0.75)
    }

    static func current(_ scheme: ColorScheme) -> AsciiPalette {
        let appearance = AppAppearance.shared
        let oled = appearance.mode == .oled
        let light = scheme == .light && !oled
        let colors = light ? appearance.theme.light : appearance.theme.dark
        let value: (String, UInt32) -> UInt32 = { AppearanceColors.rgb($0) ?? $1 }
        return AsciiPalette(
            bg: oled ? 0x000000 : value(colors.background, light ? 0xFBFBFD : 0x08070D),
            accent: value(colors.accent, light ? 0x6A3DFF : 0xA786FF),
            secondary: value(colors.secondary, light ? 0xA21CAF : 0xE879F9),
            light: light, oled: oled)
    }

    func tint(_ k: Double) -> UInt32 { AsciiKit.mix(bg, accent, k) }

    var glowStrength: Double { light ? 0.07 : oled ? 0.05 : 0.12 }
}

struct AsciiScene: Identifiable {
    let id: String
    var cell: ((Int, Int, Int, Int, Double, AsciiPalette) -> AsciiCell?)?
    var sprites: ((Int, Int, Double, AsciiPalette) -> [AsciiSprite])?

    static let all: [AsciiScene] = [AsciiScenes.dotWaves, AsciiScenes.dotCode]

    static func named(_ id: String) -> AsciiScene? { all.first { $0.id == id } }
}

enum AsciiColor {
    static func color(_ value: UInt32) -> Color {
        let (r, g, b) = AsciiKit.rgb(value)
        return Color(.sRGB, red: r, green: g, blue: b)
    }
}
