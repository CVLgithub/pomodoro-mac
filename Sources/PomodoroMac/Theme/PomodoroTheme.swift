import AppKit
import PomodoroCore

extension NSColor {
    static func fromHex(_ hex: String) -> NSColor? {
        guard let rgb = RGBColor.fromHexString(hex) else { return nil }
        return NSColor(srgbRed: CGFloat(rgb.r), green: CGFloat(rgb.g), blue: CGFloat(rgb.b), alpha: CGFloat(rgb.a))
    }

    static func hex(_ value: UInt32, alpha: CGFloat = 1.0) -> NSColor {
        NSColor(
            srgbRed: CGFloat((value >> 16) & 0xFF) / 255.0,
            green: CGFloat((value >> 8) & 0xFF) / 255.0,
            blue: CGFloat(value & 0xFF) / 255.0,
            alpha: alpha
        )
    }
}

/// Exact 1:1 port of the five Web App color themes from `src/theme/palettes.ts`.
struct PomodoroPalette {
    let name: PomodoroThemeName
    let isDark: Bool
    let bg: NSColor
    let glows: (NSColor, NSColor, NSColor)
    let fg: NSColor
    let sub: NSColor
    let muted: NSColor
    let glass: NSColor
    let glassInner: NSColor
    let line: NSColor
    let hairline: NSColor
    let track: NSColor
    /// Web App primary accent = pure dark ink in Nebel, pure white in all dark themes.
    let primaryBg: NSColor
    let primaryFg: NSColor
    /// Alias matching `colors.accent` in the Web App (same as `primaryBg`).
    var accent: NSColor { primaryBg }
    let success: NSColor
    let warning: NSColor
    let danger: NSColor
    let sheet: NSColor

    static func palette(for name: PomodoroThemeName) -> PomodoroPalette {
        switch name {
        case .nebel:
            return PomodoroPalette(
                name: .nebel,
                isDark: false,
                bg: .hex(0xE7E8EC),
                glows: (.hex(0xFFFFFF, alpha: 0.70), .hex(0xC3C9D6, alpha: 0.65), .hex(0xDCD3C6, alpha: 0.50)),
                fg: .hex(0x0B0B0F),
                sub: .hex(0x3F4450),
                muted: .hex(0x5A6070),
                glass: NSColor(white: 1.0, alpha: 0.55),
                glassInner: NSColor(white: 1.0, alpha: 0.55),
                line: NSColor(white: 1.0, alpha: 0.90),
                hairline: .hex(0x0B0B0F, alpha: 0.10),
                track: .hex(0x0B0B0F, alpha: 0.16),
                primaryBg: .hex(0x0B0B0F),
                primaryFg: .hex(0xFFFFFF),
                success: .hex(0x17783C),
                warning: .hex(0x8A5A00),
                danger: .hex(0xA8141D),
                sheet: .hex(0xF0F1F5)
            )
        case .graphit:
            return PomodoroPalette(
                name: .graphit,
                isDark: true,
                bg: .hex(0x08090B),
                glows: (.hex(0x6B7280, alpha: 0.70), .hex(0x3F4654, alpha: 0.65), .hex(0x9AA3B2, alpha: 0.50)),
                fg: .hex(0xFFFFFF),
                sub: .hex(0xCDD1D8),
                muted: .hex(0xA9AEB8),
                glass: NSColor(white: 1.0, alpha: 0.10),
                glassInner: NSColor(white: 1.0, alpha: 0.09),
                line: NSColor(white: 1.0, alpha: 0.18),
                hairline: NSColor(white: 1.0, alpha: 0.12),
                track: NSColor(white: 1.0, alpha: 0.24),
                primaryBg: .hex(0xFFFFFF),
                primaryFg: .hex(0x08090B),
                success: .hex(0x6EE7A0),
                warning: .hex(0xFFC766),
                danger: .hex(0xFF8A80),
                sheet: .hex(0x16171B)
            )
        case .schwarz:
            return PomodoroPalette(
                name: .schwarz,
                isDark: true,
                bg: .hex(0x000000),
                glows: (.hex(0x2C2C32, alpha: 0.70), .hex(0x1E1E22, alpha: 0.65), .hex(0x38383E, alpha: 0.50)),
                fg: .hex(0xFFFFFF),
                sub: .hex(0xD4D4D8),
                muted: .hex(0xA9AEB8),
                glass: NSColor(white: 1.0, alpha: 0.08),
                glassInner: NSColor(white: 1.0, alpha: 0.07),
                line: NSColor(white: 1.0, alpha: 0.14),
                hairline: NSColor(white: 1.0, alpha: 0.10),
                track: NSColor(white: 1.0, alpha: 0.24),
                primaryBg: .hex(0xFFFFFF),
                primaryFg: .hex(0x000000),
                success: .hex(0x6EE7A0),
                warning: .hex(0xFFC766),
                danger: .hex(0xFF8A80),
                sheet: .hex(0x0F0F11)
            )
        case .glut:
            return PomodoroPalette(
                name: .glut,
                isDark: true,
                bg: .hex(0x0B0605),
                glows: (.hex(0xD9481F, alpha: 0.70), .hex(0xA3241C, alpha: 0.65), .hex(0xE89A32, alpha: 0.50)),
                fg: .hex(0xFFFFFF),
                sub: .hex(0xF0DED6),
                muted: .hex(0xA9AEB8),
                glass: NSColor(white: 1.0, alpha: 0.10),
                glassInner: NSColor(white: 1.0, alpha: 0.09),
                line: NSColor(white: 1.0, alpha: 0.18),
                hairline: NSColor(white: 1.0, alpha: 0.12),
                track: NSColor(white: 1.0, alpha: 0.24),
                primaryBg: .hex(0xFFFFFF),
                primaryFg: .hex(0x0B0605),
                success: .hex(0x6EE7A0),
                warning: .hex(0xFFC766),
                danger: .hex(0xFF8A80),
                sheet: .hex(0x1B100D)
            )
        case .wald:
            return PomodoroPalette(
                name: .wald,
                isDark: true,
                bg: .hex(0x030A08),
                glows: (.hex(0x0E8F6E, alpha: 0.70), .hex(0x0B5E63, alpha: 0.65), .hex(0x5FBF8F, alpha: 0.50)),
                fg: .hex(0xFFFFFF),
                sub: .hex(0xD5E7E0),
                muted: .hex(0xA9AEB8),
                glass: NSColor(white: 1.0, alpha: 0.10),
                glassInner: NSColor(white: 1.0, alpha: 0.09),
                line: NSColor(white: 1.0, alpha: 0.18),
                hairline: NSColor(white: 1.0, alpha: 0.12),
                track: NSColor(white: 1.0, alpha: 0.24),
                primaryBg: .hex(0xFFFFFF),
                primaryFg: .hex(0x030A08),
                success: .hex(0x6EE7A0),
                warning: .hex(0xFFC766),
                danger: .hex(0xFF8A80),
                sheet: .hex(0x0B1714)
            )
        }
    }
}

enum PomodoroTypography {
    static let pageTitle = NSFont.systemFont(ofSize: 28, weight: .bold)
    static let sectionTitle = NSFont.systemFont(ofSize: 13, weight: .semibold)
    static let cardTitle = NSFont.systemFont(ofSize: 17, weight: .semibold)
    static let body = NSFont.systemFont(ofSize: 15, weight: .regular)
    static let bodyMedium = NSFont.systemFont(ofSize: 15, weight: .semibold)
    static let meta = NSFont.systemFont(ofSize: 13, weight: .regular)
    static let metaBold = NSFont.systemFont(ofSize: 13, weight: .semibold)
    static let micro = NSFont.systemFont(ofSize: 10.5, weight: .semibold)
    static let stageClockLarge = NSFont.monospacedDigitSystemFont(ofSize: 124, weight: .bold)
    static let stageClockCompact = NSFont.monospacedDigitSystemFont(ofSize: 94, weight: .bold)
    static let statsHero = NSFont.monospacedDigitSystemFont(ofSize: 80, weight: .bold)
    static let popoverClock = NSFont.monospacedDigitSystemFont(ofSize: 54, weight: .bold)
    static let menuBarClock = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .medium)
}

enum TagColorSwatches {
    static let hexColors: [String] = [
        "#5EA2FF", "#4F46E5", "#0EA5E9", "#10B981", "#22C55E",
        "#F59E0B", "#F97316", "#EF4444", "#EC4899", "#A855F7",
        "#6366F1", "#14B8A6"
    ]
}
