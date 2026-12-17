// Inspiration module look-and-feel, ported from FashionAtelier-Fixed 3 (Core/Theme.swift and
// Components/Components.swift). Renamed with an Insp prefix so it lives beside CanvasStudio's own
// Theme and components without clashing. Shared, identical helpers (Color(hex:), Font.editorial,
// Haptics, ImageStore, UIImage helpers, aspectFitRect, loadImage, PhotosPickerItem.loadUIImage)
// come from CanvasStudio.

import SwiftUI
import UIKit
import PhotosUI

/// Visual identity: deep burgundy, dark plum, dusty rose, blush pink, warm ivory, soft white.
/// The HEX values are approximations of the approved reference; change them here and the whole app follows.
enum InspTheme {
    // CanvasStudio 9: the Inspiration tab now uses the Studio (ProjectsHomeView) palette 1:1 –
    // same background, card fill, hairlines, ink and primary – so both tabs read as one app.
    static let burgundy = Theme.primary
    static let plum = Theme.darkPlum
    static let dustyRose = Theme.dustyMauve
    static let blush = Theme.selectedTab
    static let ivory = Theme.background
    static let softWhite = Theme.softWhite
    /// Card fill (Studio project cards).
    static let card = Theme.card
    static let ink = Theme.ink
    static let inkSecondary = Theme.inkSecondary
    static let border = Theme.border
    static let selection = Theme.selection

    static let radius: CGFloat = Theme.radius
    static let smallRadius: CGFloat = Theme.smallRadius

    static let presetSwatches: [String] = Theme.presetSwatches
}

// MARK: - Button styles (Inspiration look)

struct InspPrimaryButtonStyle: ButtonStyle {
    var compact = false

    func makeBody(configuration: Configuration) -> some View {
        LiquidGlassButtonStyle(tint: Theme.primary, cornerRadius: compact ? 18 : 22, compact: compact)
            .makeBody(configuration: configuration)
    }
}

struct InspSecondaryButtonStyle: ButtonStyle {
    var compact = false

    func makeBody(configuration: Configuration) -> some View {
        LiquidGlassButtonStyle(tint: nil, cornerRadius: compact ? 18 : 22, compact: compact)
            .makeBody(configuration: configuration)
    }
}

struct InspCircleIconButtonStyle: ButtonStyle {
    var size: CGFloat = 40
    var filled = false

    func makeBody(configuration: Configuration) -> some View {
        CircleIconButtonStyle(size: size, filled: filled).makeBody(configuration: configuration)
    }
}

// MARK: - Surfaces

extension View {
    func inspCardStyle(padding: CGFloat = 18, radius: CGFloat = InspTheme.radius) -> some View {
        self
            .padding(padding)
            .background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(InspTheme.card)
                .shadow(color: InspTheme.plum.opacity(0.08), radius: 10, y: 5))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).stroke(InspTheme.border, lineWidth: 1))
    }

    func inspFieldStyle() -> some View {
        self
            .textFieldStyle(.plain)
            .font(.system(size: 15))
            .foregroundStyle(InspTheme.ink)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(InspTheme.softWhite, in: RoundedRectangle(cornerRadius: InspTheme.smallRadius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: InspTheme.smallRadius, style: .continuous).stroke(InspTheme.border, lineWidth: 1))
    }
}

// MARK: - Images

struct InspAppImage: View {
    let ref: ImageRef?
    var contentMode: ContentMode = .fill

    /// Same background loading as AppImage (never reads the disk in `body`).
    var body: some View {
        AppImage(ref: ref, contentMode: contentMode)
    }
}

/// Fills whatever frame it is given and clips the overflow (use with .frame or .aspectRatio).
struct InspCoverImage: View {
    let ref: ImageRef?
    var contentMode: ContentMode = .fill

    var body: some View {
        Color.clear
            .overlay(InspAppImage(ref: ref, contentMode: contentMode))
            .clipped()
            .contentShape(Rectangle())
    }
}

struct InspCheckerboard: View {
    var body: some View {
        Canvas { context, size in
            let cell: CGFloat = 12
            let cols = Int(size.width / cell) + 1
            let rows = Int(size.height / cell) + 1
            for r in 0..<rows {
                for c in 0..<cols where (r + c) % 2 == 0 {
                    let rect = CGRect(x: CGFloat(c) * cell, y: CGFloat(r) * cell, width: cell, height: cell)
                    context.fill(Path(rect), with: .color(Color.gray.opacity(0.12)))
                }
            }
        }
        .background(Color.white)
    }
}

// MARK: - Headers & sections

struct InspScreenHeader<Trailing: View>: View {
    let title: String
    var subtitle: String = ""
    let trailing: () -> Trailing

    init(title: String, subtitle: String = "", @ViewBuilder trailing: @escaping () -> Trailing) {
        self.title = title
        self.subtitle = subtitle
        self.trailing = trailing
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .bottom, spacing: 16) {
                titleBlock
                    .fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 16)
                HStack(spacing: 12) { trailing() }
            }
            VStack(alignment: .leading, spacing: 14) {
                titleBlock
                HStack(spacing: 12) { trailing() }
            }
        }
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.editorial(46, weight: .bold))
                .foregroundStyle(InspTheme.ink)
            if !subtitle.isEmpty {
                Text(subtitle)
                    .font(.system(size: 18))
                    .foregroundStyle(InspTheme.inkSecondary)
            }
        }
    }
}

struct InspSettingsAccessButton: View {
    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var router: AppRouter

    var body: some View {
        CircleSymbolButton(systemName: "person.crop.circle", accessibilityText: "Profile") {
            router.trigger(.openSettings)
        }
    }
}

struct InspSectionHeader: View {
    let title: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        HStack {
            Text(title)
                .font(.editorial(22, weight: .semibold))
                .foregroundStyle(InspTheme.ink)
            Spacer()
            if let actionTitle = actionTitle, let action = action {
                Button(actionTitle, action: action)
                    .liquidGlassButton(cornerRadius: 16, compact: true)
            }
        }
    }
}

struct InspFieldLabel: View {
    let text: String
    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 11, weight: .semibold))
            .tracking(0.8)
            .foregroundStyle(InspTheme.inkSecondary)
    }
}

struct InspSearchField: View {
    @Binding var text: String
    var prompt: String = "Search"

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(InspTheme.inkSecondary)
            TextField(prompt, text: $text)
                .textFieldStyle(.plain)
                .font(.system(size: 15))
                .submitLabel(.search)
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(InspTheme.dustyRose)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(InspTheme.softWhite, in: Capsule())
        .overlay(Capsule().stroke(InspTheme.border, lineWidth: 1))
        .frame(minWidth: 180, idealWidth: 260, maxWidth: 300)
    }
}

struct InspChip: View {
    let title: String
    var icon: String? = nil
    var isSelected: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon = icon { Image(systemName: icon).font(.system(size: 12, weight: .semibold)) }
                Text(title)
            }
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(isSelected ? InspTheme.softWhite : InspTheme.ink)
        }
        .buttonStyle(LiquidGlassButtonStyle(tint: isSelected ? Theme.primary : nil, cornerRadius: 18, compact: true))
    }
}


struct InspEmptyStateView: View {
    let icon: String
    let title: String
    let message: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 36))
                .foregroundStyle(InspTheme.dustyRose)
            Text(title)
                .font(.editorial(22, weight: .semibold))
                .foregroundStyle(InspTheme.ink)
            Text(message)
                .font(.system(size: 14))
                .foregroundStyle(InspTheme.inkSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 360)
            if let actionTitle = actionTitle, let action = action {
                Button(actionTitle, action: action)
                    .buttonStyle(InspPrimaryButtonStyle())
                    .padding(.top, 4)
            }
        }
        .padding(40)
        .frame(maxWidth: .infinity)
    }
}

struct InspSwatchDot: View {
    let hex: String
    var size: CGFloat = 28
    var body: some View {
        Circle()
            .fill(Color(hex: hex))
            .frame(width: size, height: size)
            .overlay(Circle().stroke(Color.black.opacity(0.08), lineWidth: 1))
    }
}

// MARK: - Layout helpers

struct InspAdaptiveStack<Content: View>: View {
    @Environment(\.horizontalSizeClass) private var hSize
    var spacing: CGFloat
    let content: () -> Content

    init(spacing: CGFloat = 24, @ViewBuilder content: @escaping () -> Content) {
        self.spacing = spacing
        self.content = content
    }

    var body: some View {
        if hSize == .compact {
            VStack(alignment: .leading, spacing: spacing, content: content)
        } else {
            HStack(alignment: .top, spacing: spacing, content: content)
        }
    }
}

struct InspFlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .greatestFiniteMagnitude
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var widest: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > maxWidth {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            widest = max(widest, x - spacing)
        }
        return CGSize(width: proposal.width ?? widest, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

struct InspMasonryGrid<Item: Identifiable, Content: View>: View {
    let items: [Item]
    let columns: Int
    var spacing: CGFloat = 14
    let aspect: (Item) -> CGFloat
    let content: (Item) -> Content

    init(items: [Item], columns: Int, spacing: CGFloat = 14, aspect: @escaping (Item) -> CGFloat, @ViewBuilder content: @escaping (Item) -> Content) {
        self.items = items
        self.columns = max(1, columns)
        self.spacing = spacing
        self.aspect = aspect
        self.content = content
    }

    private var split: [[Item]] {
        var result = Array(repeating: [Item](), count: columns)
        var heights = Array(repeating: CGFloat(0), count: columns)
        for item in items {
            let ratio = max(0.3, aspect(item))
            var target = 0
            for index in 1..<max(columns, 1) where heights[index] < heights[target] {
                target = index
            }
            result[target].append(item)
            heights[target] += 1 / ratio
        }
        return result
    }

    var body: some View {
        let columnsData = split
        HStack(alignment: .top, spacing: spacing) {
            ForEach(0..<columns, id: \.self) { column in
                LazyVStack(spacing: spacing) {
                    ForEach(columnsData[column]) { item in
                        content(item)
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
    }
}

// MARK: - Tags

struct InspTagEditor: View {
    @Binding var tags: [String]
    var suggestions: [String] = []
    @State private var newTag = ""
    @FocusState private var fieldFocused: Bool

    private var trimmed: String {
        newTag.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            InspFlowLayout(spacing: 8) {
                ForEach(tags, id: \.self) { tag in
                    HStack(spacing: 6) {
                        Text("#" + tag)
                        Button {
                            tags.removeAll { $0 == tag }
                        } label: {
                            Image(systemName: "xmark").font(.system(size: 9, weight: .bold))
                        }
                        .buttonStyle(.plain)
                    }
                    .font(.system(size: 13, weight: .medium))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .foregroundStyle(InspTheme.burgundy)
                    .background(InspTheme.blush, in: Capsule())
                }
                // Always active: tap anywhere on it to type; Return or + adds the tag.
                HStack(spacing: 6) {
                    TextField("", text: $newTag, prompt: Text("Add tag").foregroundStyle(InspTheme.inkSecondary))
                        .textFieldStyle(.plain)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(InspTheme.ink)
                        .tint(InspTheme.burgundy)
                        .frame(width: 96)
                        .focused($fieldFocused)
                        .submitLabel(.done)
                        .onSubmit {
                            add()
                            fieldFocused = true
                        }
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button {
                        if trimmed.isEmpty { fieldFocused = true } else { add() }
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.system(size: 17))
                            .foregroundStyle(InspTheme.burgundy)
                    }
                    .buttonStyle(.plain)
                    .disabled(false)
                    .accessibilityLabel("Add tag")
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(InspTheme.softWhite, in: Capsule())
                .overlay(Capsule().stroke(fieldFocused ? InspTheme.burgundy : InspTheme.dustyRose, lineWidth: fieldFocused ? 1.5 : 1))
                .contentShape(Capsule())
                .onTapGesture { fieldFocused = true }
            }
            let remaining = suggestions.filter { !tags.contains($0) }
            if !remaining.isEmpty {
                InspFlowLayout(spacing: 6) {
                    ForEach(remaining, id: \.self) { suggestion in
                        Button {
                            tags.append(suggestion)
                        } label: {
                            Text("+ " + suggestion)
                                .font(.system(size: 12, weight: .medium))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .foregroundStyle(InspTheme.inkSecondary)
                                .overlay(Capsule().stroke(InspTheme.border, style: StrokeStyle(lineWidth: 1, dash: [3])))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func add() {
        let tag = trimmed
        guard !tag.isEmpty else { return }
        if !tags.contains(tag) { tags.append(tag) }
        newTag = ""
    }
}

// MARK: - Toast

struct InspToastModifier: ViewModifier {
    @Binding var message: String?

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if let text = message {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                        Text(text)
                    }
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(InspTheme.softWhite)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                    .background(InspTheme.plum, in: Capsule())
                    .shadow(color: .black.opacity(0.15), radius: 10, y: 4)
                    .padding(.bottom, 28)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .task(id: text) {
                        try? await Task.sleep(nanoseconds: 2_200_000_000)
                        withAnimation { message = nil }
                    }
                }
            }
            .animation(.spring(response: 0.35, dampingFraction: 0.85), value: message)
    }
}

extension View {
    func inspToast(_ message: Binding<String?>) -> some View {
        modifier(InspToastModifier(message: message))
    }
}

// MARK: - UIKit bridges



struct InspCameraPicker: UIViewControllerRepresentable {
    var onImage: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: InspCameraPicker
        init(_ parent: InspCameraPicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage {
                parent.onImage(image)
            }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}


/// Wrapper so a UIImage can drive `.sheet(item:)`.
struct InspPendingImage: Identifiable {
    let id = UUID()
    let image: UIImage
    let source: String
}

// MARK: - Trace geometry (view ⇄ pixel mapping)

enum InspImageGeometry {
    /// Where an image is actually drawn when shown `.aspectFit` inside `bounds` (view points).
    static func renderedImageRect(imageSize: CGSize, in bounds: CGRect) -> CGRect {
        aspectFitRect(imageSize, in: bounds)
    }

    /// A view point → 0…1 position on the picture (not clamped, so a trace may run past the edges).
    static func normalizedPoint(_ viewPoint: CGPoint, in renderedRect: CGRect) -> CGPoint {
        CGPoint(x: (viewPoint.x - renderedRect.minX) / max(renderedRect.width, 1),
                y: (viewPoint.y - renderedRect.minY) / max(renderedRect.height, 1))
    }

    /// A 0…1 picture position → a pixel position in the upright CGImage.
    static func pixelPoint(_ normalized: CGPoint, pixelSize: CGSize) -> CGPoint {
        CGPoint(x: normalized.x * pixelSize.width, y: normalized.y * pixelSize.height)
    }
}

extension UIImage {
    /// The same picture with `imageOrientation == .up` at scale 1, so `cgImage.width × height`
    /// is exactly what is shown on screen (camera photos are often stored rotated). Returns self
    /// when it already is.
    func uprightPixelImage() -> UIImage {
        if imageOrientation == .up, scale == 1, let cg = cgImage,
           CGFloat(cg.width) == size.width, CGFloat(cg.height) == size.height {
            return self
        }
        let pixelSize = CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
        guard pixelSize.width > 0, pixelSize.height > 0 else { return self }
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: pixelSize, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: pixelSize))
        }
    }
}

// MARK: - Read-only detail pieces (Library / My Elements details)

/// "LABEL  value" row, e.g. Date Created.
struct InspDetailRow: View {
    let label: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            InspFieldLabel(text: label)
            Text(value)
                .font(.system(size: 14))
                .foregroundStyle(InspTheme.ink)
        }
    }
}

/// A single value shown as a soft pill (e.g. the category).
struct InspValuePill: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(InspTheme.burgundy)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(InspTheme.blush, in: Capsule())
    }
}

/// Tags as #chips (read-only).
struct InspTagList: View {
    let tags: [String]

    var body: some View {
        if tags.isEmpty {
            Text("No tags")
                .font(.system(size: 14))
                .foregroundStyle(InspTheme.inkSecondary)
        } else {
            InspFlowLayout(spacing: 8) {
                ForEach(tags, id: \.self) { tag in
                    Text("#" + tag)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(InspTheme.burgundy)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(InspTheme.blush, in: Capsule())
                }
            }
        }
    }
}

/// Notes shown as text (read-only).
struct InspReadOnlyNotes: View {
    let text: String
    let placeholder: String

    var body: some View {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        Text(trimmed.isEmpty ? placeholder : trimmed)
            .font(.system(size: 15))
            .foregroundStyle(trimmed.isEmpty ? InspTheme.inkSecondary : InspTheme.ink)
            .lineSpacing(3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(InspTheme.softWhite, in: RoundedRectangle(cornerRadius: InspTheme.smallRadius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: InspTheme.smallRadius, style: .continuous).stroke(InspTheme.border, lineWidth: 1))
    }
}
