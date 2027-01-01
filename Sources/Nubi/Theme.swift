import CoreText
import SwiftUI

// Colors of docs/mockups/2026-12-30-phone-app.html: dark first, then light.
enum Ink {
    static let from = pair(0x0d0c0b, 0xfdfcfa), to = pair(0x2a2621, 0xefe9dd), page = pair(0x171513, 0xf8f5ee)
    static let tile = pair(0x39342d, 0xe6dfd1), press = pair(0x464038, 0xdcd4c4), row = pair(0x262320, 0xefe9dd)
    static let track = pair(0x4d463d, 0xd0c7b6), edge = pair(0xfff0d2, 0x281e0a, 0.17, 0.15)
    static let text = pair(0xf7f2e8, 0x1d1b17), quiet = pair(0xb9b0a1, 0x635d52)
    static let act = pair(0xf5c842, 0xf5c842), onAct = pair(0x3a2e05, 0x3a2e05)
    static let ok = pair(0x4cd964, 0x1b7049), warn = pair(0xff9640, 0x8a5500), bad = pair(0xff7f78, 0xa83c38)
    static let need = pair(0x4a3019, 0xf7e0c2), needPress = pair(0x63411f, 0xefcfa4)
    static let claude = pair(0xe58b6d, 0xa8482a), codex = pair(0x86acf5, 0x2f5fb8)

    private static func pair(_ dark: UInt32, _ light: UInt32, _ darkAlpha: CGFloat = 1, _ lightAlpha: CGFloat = 1) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? hex(dark, darkAlpha) : hex(light, lightAlpha) })
    }

    private static func hex(_ v: UInt32, _ alpha: CGFloat) -> UIColor {
        UIColor(red: CGFloat(v >> 16 & 255) / 255, green: CGFloat(v >> 8 & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: alpha)
    }
}

extension Font {
    // Nubi's own type, growing with the text size set on the phone.
    static func nubi(_ size: CGFloat, bold: Bool = false) -> Font {
        let style: TextStyle = size >= 26 ? .title : size >= 20 ? .title3 : size >= 17 ? .body : size >= 15 ? .subheadline : .caption
        return .custom(bold ? FontFile.bold : FontFile.regular, size: size, relativeTo: style)
    }

    static func code(_ size: CGFloat) -> Font { .custom(FontFile.mono, size: size, relativeTo: .body) }
}

enum FontFile {
    static let regular = "NubiFigures-Regular", bold = "NubiFigures-SemiBold", mono = "JetBrainsMono-Regular"

    static func load() {
        for url in Bundle.module.urls(forResourcesWithExtension: "ttf", subdirectory: "Fonts") ?? [] {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }
}
