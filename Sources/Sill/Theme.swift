import SwiftUI

/// Sill's colours when they follow the glow. Each glow colour has a palette
/// chosen by hand: a deep background that white text stays readable on, and
/// a light accent for icons, bars and dots.
struct Theme {
    let top: Color
    let middle: Color
    let bottom: Color
    let accent: Color

    init(_ top: UInt32, _ middle: UInt32, _ bottom: UInt32, accent: UInt32) {
        func color(_ v: UInt32) -> Color {
            Color(.sRGB, red: Double(v >> 16 & 255) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255)
        }
        self.top = color(top); self.middle = color(middle); self.bottom = color(bottom); self.accent = color(accent)
    }

    /// The same recipe for a hue you picked yourself.
    init(hue: Double) {
        top = Color(hue: hue, saturation: 0.68, brightness: 0.42)
        middle = Color(hue: hue, saturation: 0.72, brightness: 0.27)
        bottom = Color(hue: hue, saturation: 0.7, brightness: 0.1)
        accent = Color(hue: hue, saturation: 0.4, brightness: 1)
    }

    /// In the order of `SillSettings.glowColors`.
    static let all: [Theme] = [
        Theme(0x24406B, 0x3B2860, 0x2A1026, accent: 0xDCD0FF),   // Prism: blue into violet into rose
        Theme(0x1B3F73, 0x10264C, 0x060D1F, accent: 0x93C2FF),   // Blue: late evening
        Theme(0x43287A, 0x291650, 0x100720, accent: 0xC9ADFF),   // Purple: amethyst
        Theme(0x6B1F50, 0x431233, 0x1A0613, accent: 0xFFA3D0),   // Pink: dark cherry
        Theme(0x16503F, 0x0D3329, 0x041410, accent: 0x86E8BA),   // Green: pine
        Theme(0x693115, 0x421D0D, 0x1B0B05, accent: 0xFFBB85),   // Orange: embers
    ]

    /// nil for the classic look.
    static var current: Theme? {
        let settings = SillSettings.shared
        guard settings.colorScheme == 1 else { return nil }
        if settings.glowColor == SillSettings.customColor { return Theme(hue: settings.customHue) }
        guard all.indices.contains(settings.glowColor) else { return nil }
        return all[settings.glowColor]
    }

    /// The theme's accent, or `classic` when Sill looks the way it always did.
    static func accent(_ classic: Color) -> Color { current?.accent ?? classic }

    var panel: LinearGradient {
        LinearGradient(colors: [top.opacity(0.94), middle.opacity(0.95), bottom.opacity(0.97)], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    var pill: LinearGradient {
        LinearGradient(colors: [middle, bottom], startPoint: .top, endPoint: .bottom)
    }
}
