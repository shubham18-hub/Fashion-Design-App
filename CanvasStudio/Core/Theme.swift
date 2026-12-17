import SwiftUI
import UIKit

/// Mauve & Plum palette – exact HEX codes confirmed by the user (20 Nov 2026).
/// Change colours only here; every screen reads from these tokens.
enum Theme {
    // MARK: Palette
    static let paleMauve = Color(hex: "D5B3C4")     // Pale Mauve – selected tabs, soft fills
    static let dustyMauve = Color(hex: "C29CAF")    // Dusty Mauve – accents, dashed outlines
    static let mutedMauve = Color(hex: "A982A0")    // Muted Mauve
    static let softPlum = Color(hex: "906887")      // Soft Plum
    static let mauvePlum = Color(hex: "794B78")     // Mauve Plum – selected navigation
    static let deepPlum = Color(hex: "60305F")      // Deep Plum – primary buttons
    static let darkPlum = Color(hex: "481D49")      // Dark Plum – sidebar / navigation bar
    static let midnightPlum = Color(hex: "2D102F")  // Midnight Plum – main text

    // MARK: Recommended usage
    static let background = Color(hex: "FAF6F8")    // Main background
    static let sidebar = darkPlum                   // Sidebar / nav rail / nav capsule
    static let primary = deepPlum                   // Primary buttons
    static let selectedNav = mauvePlum              // Selected navigation item
    static let card = Color(hex: "F3E8EF")          // Cards
    static let selectedTab = paleMauve              // Selected tabs
    static let border = Color(hex: "E3D2DE")        // Borders / dividers
    static let ink = midnightPlum                   // Main text
    static let inkSecondary = Color(hex: "806B7D")  // Secondary text

    // MARK: Supporting
    static let softWhite = Color(hex: "FFFFFF")     // Text on dark surfaces, input fields
    static let selection = Color(hex: "3B82F6")     // Crop / object selection handles

    // MARK: Sidebar art (iPadOS 18 sidebar)
    static let sidebarArtTint = paleMauve           // Croquis fill tint
    static let sidebarArtOpacity: Double = 0.28     // Low enough that tab labels stay crisp

    static let radius: CGFloat = 18
    static let smallRadius: CGFloat = 12

    /// Swatches sampled from the Figma imagery, offered as quick picks (design content, not UI colours).
    static let presetSwatches: [String] = [
        "F3E9DC", "E6D3BE", "C9A98A", "A27B5C", "6E4B3A",
        "EADCE6", "D9C6D8", "B79BB5", "8A6A88", "5B3A58",
        "A3B18A", "6B7F5A", "60305F", "2D102F"
    ]
}

extension Font {
    static func editorial(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .serif)
    }
}

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        if cleaned.count == 6 {
            let r = Double((value >> 16) & 0xFF) / 255.0
            let g = Double((value >> 8) & 0xFF) / 255.0
            let b = Double(value & 0xFF) / 255.0
            self.init(red: r, green: g, blue: b)
        } else {
            self.init(red: 0.5, green: 0.5, blue: 0.5)
        }
    }

    var hexString: String {
        let ui = UIColor(self)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        ui.getRed(&r, green: &g, blue: &b, alpha: &a)
        func c(_ v: CGFloat) -> Int { Int((max(0, min(1, v)) * 255).rounded()) }
        return String(format: "%02X%02X%02X", c(r), c(g), c(b))
    }
}

// MARK: - Button styles
// CanvasStudio 9: every shared style is Liquid Glass (see LiquidGlass.swift), so all screens that
// use them pick up the same glass look.

struct PrimaryButtonStyle: ButtonStyle {
    var compact = false

    func makeBody(configuration: Configuration) -> some View {
        LiquidGlassButtonStyle(tint: Theme.primary, cornerRadius: compact ? 18 : 22, compact: compact)
            .makeBody(configuration: configuration)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    var compact = false

    func makeBody(configuration: Configuration) -> some View {
        LiquidGlassButtonStyle(tint: nil, cornerRadius: compact ? 18 : 22, compact: compact)
            .makeBody(configuration: configuration)
    }
}

struct CircleIconButtonStyle: ButtonStyle {
    var size: CGFloat = 40
    var filled = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: size * 0.4, weight: .semibold))
            .foregroundStyle(filled ? Theme.softWhite : Theme.primary)
            .frame(width: size, height: size)
            .liquidGlass(cornerRadius: size / 2, tint: filled ? Theme.primary : nil)
            .contentShape(Circle())
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(Motion.press, value: configuration.isPressed)
    }
}

// MARK: - Surfaces

extension View {
    func cardStyle(padding: CGFloat = 18, radius: CGFloat = Theme.radius) -> some View {
        self
            .padding(padding)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).stroke(Theme.border, lineWidth: 1))
            .shadow(color: Theme.darkPlum.opacity(0.06), radius: 14, y: 5)
    }

    func fieldStyle() -> some View {
        self
            .textFieldStyle(.plain)
            .font(.system(size: 15))
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(Theme.softWhite, in: RoundedRectangle(cornerRadius: Theme.smallRadius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Theme.smallRadius, style: .continuous).stroke(Theme.border, lineWidth: 1))
    }
}

@MainActor
enum Haptics {
    static func success(_ enabled: Bool = true) {
        guard enabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    static func tap(_ enabled: Bool = true) {
        guard enabled else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
}

extension Date {
    var relativeText: String {
        let interval = Date().timeIntervalSince(self)
        if interval < 60 { return "just now" }
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        return formatter.localizedString(for: self, relativeTo: Date())
    }

    var shortText: String {
        formatted(date: .abbreviated, time: .omitted)
    }
}

extension Array where Element: Hashable {
    func uniqued() -> [Element] {
        var seen = Set<Element>()
        return filter { seen.insert($0).inserted }
    }
}

func aspectFitRect(_ content: CGSize, in bounds: CGRect) -> CGRect {
    guard content.width > 0, content.height > 0, bounds.width > 0, bounds.height > 0 else { return bounds }
    let scale = min(bounds.width / content.width, bounds.height / content.height)
    let size = CGSize(width: content.width * scale, height: content.height * scale)
    return CGRect(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2, width: size.width, height: size.height)
}
