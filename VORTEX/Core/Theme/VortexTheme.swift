import SwiftUI

/// Centralized design tokens for VORTEX's dark, minimalistic interface.
enum VortexTheme {
    // MARK: - Colors
    static let background = Color(hex: "#080808")
    static let surface = Color(hex: "#141414")
    static let surfaceElevated = Color(hex: "#1C1C1F")
    static let border = Color.white.opacity(0.08)
    static let borderFocused = Color(hex: "#8B5CF6").opacity(0.65)

    static let accent = Color(hex: "#8B5CF6")
    static let accentSoft = Color(hex: "#8B5CF6").opacity(0.16)
    static let textPrimary = Color.white
    static let textSecondary = Color(hex: "#9CA3AF")
    static let textMuted = Color(hex: "#6B7280")

    static let success = Color(hex: "#10B981")
    static let warning = Color(hex: "#F59E0B")
    static let destructive = Color(hex: "#EF4444")

    // MARK: - Spacing & Layout
    enum Spacing {
        static let xs: CGFloat = 6
        static let sm: CGFloat = 10
        static let md: CGFloat = 16
        static let lg: CGFloat = 20
        static let xl: CGFloat = 28
        static let bottomBarClearance: CGFloat = 96
    }

    enum Radius {
        static let sm: CGFloat = 10
        static let md: CGFloat = 14
        static let lg: CGFloat = 18
        static let xl: CGFloat = 24
        static let pill: CGFloat = 999
    }

    // MARK: - Typography (Dynamic Type compatible)
    enum Typography {
        static let brandTitle = Font.system(.title2, design: .rounded).weight(.bold)
        static let screenTitle = Font.system(.title, design: .default).weight(.bold)
        static let sectionHeader = Font.system(.headline, design: .default).weight(.semibold)
        static let cardTitle = Font.system(.subheadline, design: .default).weight(.semibold)
        static let body = Font.system(.subheadline, design: .default)
        static let caption = Font.system(.footnote, design: .default).weight(.medium)
        static let micro = Font.system(.caption2, design: .default).weight(.semibold)
    }

    // MARK: - Animations
    static let springSmooth = Animation.spring(response: 0.34, dampingFraction: 0.82)
    static let easeQuick = Animation.easeOut(duration: 0.2)
}
