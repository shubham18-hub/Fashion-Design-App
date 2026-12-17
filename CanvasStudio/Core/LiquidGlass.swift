import SwiftUI

// MARK: - Liquid Glass (CanvasStudio 9)
//
// One reusable glass look for every button in the app:
// • frosted `.ultraThinMaterial` (or a tinted glass fill for primary actions),
// • a specular hairline – white LinearGradient stroke, top-leading → bottom-trailing,
// • a soft top sheen and two layered ambient shadows,
// • continuous (squircle) corners.
// The shadows sit on the background shape only, so text and icons stay crisp, and nothing here
// animates except the press scale – cheap enough to keep 60 fps on long grids.

/// The glass surface, usable on any view (Menu labels, pills, toolbar chips).
struct LiquidGlassSurface: ViewModifier {
    var cornerRadius: CGFloat = 22
    /// nil = clear glass; a colour = tinted glass (primary / destructive actions).
    var tint: Color? = nil
    /// 0…1 – how strong the clear glass is (lower on dark surfaces such as the tool rail).
    var intensity: Double = 1
    var showsShadow = true

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .background {
                ZStack {
                    // Solid glass-white instead of a live blur (.ultraThinMaterial re-blurs whatever is
                    // behind it on every frame – with dozens of buttons that made the whole app laggy).
                    if let tint = tint {
                        shape.fill(tint)
                    } else {
                        shape.fill(Theme.softWhite.opacity(0.94))
                        shape.fill(Color.white.opacity(0.38 * intensity))
                    }
                    // Soft top sheen, like light caught in the glass.
                    shape.fill(
                        LinearGradient(
                            colors: [Color.white.opacity((tint == nil ? 0.42 : 0.26) * intensity), Color.white.opacity(0)],
                            startPoint: .top,
                            endPoint: .center
                        )
                    )
                }
                .compositingGroup()
                .shadow(color: showsShadow ? Theme.darkPlum.opacity(0.12 * intensity) : .clear, radius: 5, y: 3)
            }
            .overlay {
                // Specular border: bright top-left edge fading to the bottom-right.
                shape.strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.95 * intensity),
                            Color.white.opacity(0.18 * intensity),
                            Color.white.opacity(0.55 * intensity)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
                .allowsHitTesting(false)
            }
    }
}

/// The Liquid Glass button. Clear glass by default; pass a tint for primary (Theme.primary) or
/// destructive actions. `iconOnly` drops the text padding so a fixed-size icon frame can be used.
struct LiquidGlassButtonStyle: ButtonStyle {
    var tint: Color? = nil
    var cornerRadius: CGFloat = 22
    var compact = false
    var iconOnly = false
    var intensity: Double = 1

    func makeBody(configuration: Configuration) -> some View {
        LiquidGlassButtonBody(configuration: configuration, tint: tint, cornerRadius: cornerRadius,
                              compact: compact, iconOnly: iconOnly, intensity: intensity)
    }
}

/// The view behind LiquidGlassButtonStyle. A View (not the style) reads `isEnabled`, so wrapper
/// styles such as PrimaryButtonStyle that reuse `makeBody` still dim correctly when disabled.
struct LiquidGlassButtonBody: View {
    let configuration: ButtonStyleConfiguration
    var tint: Color?
    var cornerRadius: CGFloat
    var compact: Bool
    var iconOnly: Bool
    var intensity: Double

    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        configuration.label
            .font(.system(size: compact ? 14 : 15, weight: .semibold))
            .foregroundStyle(tint == nil ? Theme.primary : Theme.softWhite)
            .padding(.horizontal, iconOnly ? 0 : (compact ? 14 : 20))
            .padding(.vertical, iconOnly ? 0 : (compact ? 8 : 12))
            .modifier(LiquidGlassSurface(cornerRadius: cornerRadius, tint: tint, intensity: intensity))
            .contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(isEnabled ? (configuration.isPressed ? 0.85 : 1) : 0.45)
            .animation(Motion.press, value: configuration.isPressed)
    }
}

extension View {
    /// Liquid Glass surface for non-button views (Menu labels, pills, badges).
    func liquidGlass(cornerRadius: CGFloat = 22, tint: Color? = nil, intensity: Double = 1, shadow: Bool = true) -> some View {
        modifier(LiquidGlassSurface(cornerRadius: cornerRadius, tint: tint, intensity: intensity, showsShadow: shadow))
    }

    /// Applies the Liquid Glass button style.
    func liquidGlassButton(tint: Color? = nil, cornerRadius: CGFloat = 22, compact: Bool = false, iconOnly: Bool = false) -> some View {
        buttonStyle(LiquidGlassButtonStyle(tint: tint, cornerRadius: cornerRadius, compact: compact, iconOnly: iconOnly))
    }

    /// Form-sheet sizing on iPadOS 18+, the default (already a form sheet on iPad) on iOS 17.
    @ViewBuilder
    func formSheetSizing() -> some View {
        if #available(iOS 18.0, *) {
            presentationSizing(.form)
        } else {
            self
        }
    }
}

/// A small count bubble ("Projects  12").
struct CountBubble: View {
    let count: Int

    var body: some View {
        Text("\(count)")
            .font(.system(size: 12, weight: .bold).monospacedDigit())
            .foregroundStyle(Theme.primary)
            .padding(.horizontal, 9)
            .padding(.vertical, 3)
            .liquidGlass(cornerRadius: 10, tint: nil, shadow: false)
            .background(Theme.selectedTab.opacity(0.7), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .accessibilityLabel("\(count)")
    }
}

/// Icon-only sort button label (Apple's decreasing-lines symbol, no text).
struct SortMenuLabel: View {
    var body: some View {
        Image(systemName: "line.3.horizontal.decrease")
            .font(.system(size: 18, weight: .medium))
            .foregroundStyle(Theme.primary)
            .frame(width: 40, height: 40)
            .contentShape(Rectangle())
    }
}

/// Sort order for References and My Elements (Inspiration tab and the Studio Library panel).
enum LibrarySort: String, CaseIterable, Identifiable {
    case created = "Date Created (Newest First)"
    case createdOldest = "Date Created (Oldest First)"
    case modified = "Date Modified (Newest First)"
    case name = "Name (A–Z)"
    var id: String { rawValue }

    var icon: String {
        switch self {
        case .created: return "calendar.badge.plus"
        case .createdOldest: return "calendar"
        case .modified: return "clock.arrow.circlepath"
        case .name: return "textformat.abc"
        }
    }
}

/// The sort Menu itself.
struct LibrarySortMenu: View {
    @Binding var sort: LibrarySort
    /// true = the prominent glass capsule (Inspiration Lab header); false = the plain icon (Studio Library panel).
    var prominent = false

    var body: some View {
        Menu {
            Picker("Sort by", selection: $sort) {
                ForEach(LibrarySort.allCases) { option in
                    Label(option.rawValue, systemImage: option.icon).tag(option)
                }
            }
        } label: {
            if prominent {
                GlassIconButtonLabel(systemName: "line.3.horizontal.decrease")
            } else {
                SortMenuLabel()
            }
        }
        .menuOrder(.fixed)
        .accessibilityLabel("Sort")
        .accessibilityValue(sort.rawValue)
    }
}
