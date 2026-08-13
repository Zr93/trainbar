import Foundation
import SwiftUI

/// The small set of palettes exposed by the menu-bar UI.
///
/// Keeping the palette as a value (rather than reading an environment object)
/// lets the host app choose it from its persisted configuration and keeps the
/// views below usable in previews and tests.
public struct TrainBarTheme: Identifiable, Equatable, Sendable {
    public enum Palette: String, CaseIterable, Identifiable, Sendable {
        case midnight
        case graphite
        case light

        public var id: String { rawValue }
    }

    public let palette: Palette
    public let accentHex: String?
    public let glassOpacity: Double

    public var id: String { "\(palette.rawValue)-\(accentHex ?? "default")-\(glassOpacity)" }

    public static let midnight = TrainBarTheme(palette: .midnight)
    public static let graphite = TrainBarTheme(palette: .graphite)
    public static let light = TrainBarTheme(palette: .light)

    public init(palette: Palette, accentHex: String? = nil, glassOpacity: Double = 0.68) {
        self.palette = palette
        self.accentHex = accentHex
        self.glassOpacity = min(max(glassOpacity, 0.15), 1)
    }

    /// A forgiving config-facing initializer. Unknown values intentionally
    /// fall back to the default dark palette.
    public init(configValue: String?, accentHex: String? = nil, glassOpacity: Double = 0.68) {
        palette = Palette(rawValue: configValue?.lowercased() ?? "") ?? .midnight
        self.accentHex = accentHex
        self.glassOpacity = min(max(glassOpacity, 0.15), 1)
    }

    public var isDark: Bool { palette != .light }
    public var colorScheme: ColorScheme { isDark ? .dark : .light }

    public var canvas: Color {
        switch palette {
        case .midnight: Color(hex: "#050D1A")
        case .graphite: Color(hex: "#0D1117")
        case .light: Color(hex: "#F4F7FB")
        }
    }

    public var surface: Color {
        switch palette {
        case .midnight: Color(hex: "#0B1729")
        case .graphite: Color(hex: "#141B24")
        case .light: Color(hex: "#FFFFFF")
        }
    }

    public var surfaceElevated: Color {
        switch palette {
        case .midnight: Color(hex: "#13233A")
        case .graphite: Color(hex: "#1C2632")
        case .light: Color(hex: "#EDF2F8")
        }
    }

    /// Tinted glass layers are intentionally translucent: the material below
    /// remains visible while the navy/graphite tint prevents a flat grey film.
    public var glassFill: Color {
        switch palette {
        case .midnight: Color(hex: "#081A31")
        case .graphite: Color(hex: "#101A26")
        case .light: Color(hex: "#F7FAFF")
        }
    }

    /// A restrained top wash keeps the material legible without an embossed
    /// white cap on every panel.
    public var glassHighlight: Color {
        isDark ? .white.opacity(0.08) : .white.opacity(0.38)
    }

    public var glassEdge: Color {
        switch palette {
        case .midnight: accent.opacity(0.20)
        case .graphite: accent.opacity(0.18)
        case .light: Color(hex: "#B9D4ED", opacity: 0.58)
        }
    }

    public var glassShadow: Color {
        isDark ? .black.opacity(0.14) : Color(hex: "#5B7690", opacity: 0.09)
    }

    public var menuFill: Color {
        switch palette {
        case .midnight: Color(hex: "#041326")
        case .graphite: Color(hex: "#09131F")
        case .light: Color(hex: "#F3F8FF")
        }
    }

    /// The persisted setting controls the dark tint over the system material.
    /// At 100% the selected surface is genuinely opaque; lower values retain
    /// the blur without allowing a light desktop to wash the UI into grey.
    public var glassTintOpacity: Double {
        if isDark {
            return min(max(0.56 + glassOpacity * 0.44, 0.62), 1)
        }
        return min(max(0.42 + glassOpacity * 0.50, 0.48), 0.92)
    }

    /// The shell stays slightly deeper than cards so content remains layered.
    public var menuTintOpacity: Double {
        if isDark {
            return min(max(0.62 + glassOpacity * 0.38, 0.68), 1)
        }
        return min(max(0.48 + glassOpacity * 0.48, 0.54), 0.96)
    }

    public var border: Color {
        switch palette {
        case .midnight: Color(hex: "#294665")
        case .graphite: Color(hex: "#35475A")
        case .light: Color(hex: "#D7E0EB")
        }
    }

    public var textPrimary: Color {
        switch palette {
        case .midnight, .graphite: .white.opacity(0.94)
        case .light: Color(hex: "#172033")
        }
    }

    public var textSecondary: Color {
        switch palette {
        case .midnight, .graphite: .white.opacity(0.66)
        case .light: Color(hex: "#506078")
        }
    }

    public var textTertiary: Color {
        switch palette {
        case .midnight, .graphite: .white.opacity(0.43)
        case .light: Color(hex: "#74839A")
        }
    }

    // The accent deliberately stays blue/cyan in all three palettes.
    public var accent: Color {
        if let accentHex, Self.isValidHex(accentHex) {
            return Color(hex: accentHex)
        }
        switch palette {
        case .midnight: return Color(hex: "#63B9FF")
        case .graphite: return Color(hex: "#67C7E6")
        case .light: return Color(hex: "#147DC2")
        }
    }

    public var accentSecondary: Color {
        switch palette {
        case .midnight: Color(hex: "#5DE2D0")
        case .graphite: Color(hex: "#73D4C4")
        case .light: Color(hex: "#138C8A")
        }
    }

    public var success: Color {
        switch palette {
        case .midnight, .graphite: Color(hex: "#66D39C")
        case .light: Color(hex: "#178653")
        }
    }

    public var warning: Color {
        switch palette {
        case .midnight, .graphite: Color(hex: "#F2C56B")
        case .light: Color(hex: "#A36A00")
        }
    }

    public var danger: Color {
        switch palette {
        case .midnight, .graphite: Color(hex: "#F47F8E")
        case .light: Color(hex: "#B6384D")
        }
    }

    public var chartColors: [Color] {
        let defaults: [Color]
        switch palette {
        case .midnight:
            defaults = [Color(hex: "#6CC7FF"), Color(hex: "#61DED0"), Color(hex: "#B19BFF"), Color(hex: "#F3C56C")]
        case .graphite:
            defaults = [Color(hex: "#72D5F1"), Color(hex: "#6FD2B8"), Color(hex: "#B7A4FF"), Color(hex: "#F0C771")]
        case .light:
            defaults = [Color(hex: "#167BC1"), Color(hex: "#138C8A"), Color(hex: "#755BC4"), Color(hex: "#A36A00")]
        }
        guard let accentHex, Self.isValidHex(accentHex) else { return defaults }
        return [Color(hex: accentHex)] + defaults.dropFirst()
    }

    public func chartColor(at index: Int) -> Color {
        chartColors[index % chartColors.count]
    }

    private static func isValidHex(_ value: String) -> Bool {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "#", with: "")
        guard [3, 4, 6, 8].contains(trimmed.count) else { return false }
        return trimmed.allSatisfy(\.isHexDigit)
    }
}

public extension Color {
    /// Creates a Color from `#RGB`, `#RGBA`, `#RRGGBB`, or `#RRGGBBAA`.
    /// Invalid input resolves to clear, making this safe for config values.
    init(hex: String, opacity: Double = 1) {
        var value = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasPrefix("#") { value.removeFirst() }
        if value.lowercased().hasPrefix("0x") { value.removeFirst(2) }

        if value.count == 3 || value.count == 4 {
            value = value.map { "\($0)\($0)" }.joined()
        }

        guard value.count == 6 || value.count == 8,
              let raw = UInt64(value, radix: 16) else {
            self = .clear
            return
        }

        let red: UInt64
        let green: UInt64
        let blue: UInt64
        let alpha: UInt64
        if value.count == 8 {
            red = (raw >> 24) & 0xFF
            green = (raw >> 16) & 0xFF
            blue = (raw >> 8) & 0xFF
            alpha = raw & 0xFF
        } else {
            red = (raw >> 16) & 0xFF
            green = (raw >> 8) & 0xFF
            blue = raw & 0xFF
            alpha = 0xFF
        }

        self.init(
            red: Double(red) / 255,
            green: Double(green) / 255,
            blue: Double(blue) / 255,
            opacity: (Double(alpha) / 255) * min(max(opacity, 0), 1)
        )
    }
}
