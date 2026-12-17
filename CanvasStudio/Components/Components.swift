import SwiftUI
import UIKit
import PhotosUI

// MARK: - Images

/// A full-resolution picture. On screen it never reads the disk in `body`: a picture already decoded
/// in memory shows at once, otherwise it is loaded and decoded in the background (`.task(id:)`).
/// Inside exports / snapshots (`syncImageLoading`) it loads immediately so the render has it.
struct AppImage: View {
    let ref: ImageRef?
    var contentMode: ContentMode = .fill

    @Environment(\.syncImageLoading) private var syncLoading
    @State private var loaded: UIImage?
    @State private var loadedRef: ImageRef?
    @State private var missing = false

    private var resolved: UIImage? {
        if let cached = ImageStore.cachedImage(for: ref) { return cached }
        if loadedRef == ref, let loaded = loaded { return loaded }
        if syncLoading { return ImageStore.image(for: ref) }
        return nil
    }

    var body: some View {
        if let image = resolved {
            Image(uiImage: image)
                .resizable()
                .aspectRatio(contentMode: contentMode)
        } else if missing || syncLoading || (ref ?? "").isEmpty {
            ZStack {
                Theme.paleMauve
                Image(systemName: "photo")
                    .font(.system(size: 22))
                    .foregroundStyle(Theme.dustyMauve)
            }
        } else {
            Theme.paleMauve.opacity(0.35)
                .task(id: ref) {
                    let image = await ImageStore.loadImage(for: ref)
                    guard !Task.isCancelled else { return }
                    loaded = image
                    loadedRef = ref
                    missing = image == nil
                }
        }
    }
}

/// A downsampled picture for grids, the slide strip and the Library panel. Shows the cached
/// thumbnail at once; otherwise loads it off the main thread (`.task(id:)`) and fades it in.
struct ThumbnailImage: View {
    let ref: ImageRef?
    var maxPixel: CGFloat = 400
    var contentMode: ContentMode = .fill

    @State private var loaded: UIImage?
    @State private var loadedRef: ImageRef?
    @State private var failed = false

    private var current: UIImage? {
        if loadedRef == ref, let loaded = loaded { return loaded }
        return ImageStore.cachedThumbnail(for: ref, maxPixel: maxPixel)
    }

    var body: some View {
        ZStack {
            if let image = current {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
                    .transition(.opacity)
            } else if failed {
                Theme.paleMauve
                Image(systemName: "photo")
                    .font(.system(size: 22))
                    .foregroundStyle(Theme.dustyMauve)
            } else {
                Theme.paleMauve.opacity(0.35)
            }
        }
        .task(id: ref) {
            guard ImageStore.cachedThumbnail(for: ref, maxPixel: maxPixel) == nil else { return }
            let image = await ImageStore.thumbnail(for: ref, maxPixel: maxPixel)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.18)) {
                loaded = image
                loadedRef = ref
                failed = image == nil
            }
        }
    }
}

/// ThumbnailImage that fills its frame and clips the overflow.
struct ThumbnailCover: View {
    let ref: ImageRef?
    var maxPixel: CGFloat = 400

    var body: some View {
        Color.clear
            .overlay(ThumbnailImage(ref: ref, maxPixel: maxPixel, contentMode: .fill))
            .clipped()
            .contentShape(Rectangle())
    }
}

/// Shared motion: panels open / close with one spring; buttons press with a quick ease-out.
enum Motion {
    static let panel = Animation.spring(response: 0.28, dampingFraction: 0.86)
    static let press = Animation.easeOut(duration: 0.15)
}

/// Fills whatever frame it is given and clips the overflow (use with .frame or .aspectRatio).
struct CoverImage: View {
    let ref: ImageRef?
    var contentMode: ContentMode = .fill

    var body: some View {
        Color.clear
            .overlay(AppImage(ref: ref, contentMode: contentMode))
            .clipped()
            .contentShape(Rectangle())
    }
}

struct Checkerboard: View {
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

struct ScreenHeader<Trailing: View>: View {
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
                .font(.editorial(38, weight: .semibold))
                .foregroundStyle(Theme.ink)
            if !subtitle.isEmpty {
                Text(subtitle)
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.inkSecondary)
            }
        }
    }
}

struct SectionHeader: View {
    let title: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        HStack {
            Text(title)
                .font(.editorial(22, weight: .semibold))
                .foregroundStyle(Theme.ink)
            Spacer()
            if let actionTitle = actionTitle, let action = action {
                Button(actionTitle, action: action)
                    .liquidGlassButton(cornerRadius: 16, compact: true)
            }
        }
    }
}

struct FieldLabel: View {
    let text: String
    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 11, weight: .semibold))
            .tracking(0.8)
            .foregroundStyle(Theme.inkSecondary)
    }
}

struct SearchField: View {
    @Binding var text: String
    var prompt: String = "Search"

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(Theme.inkSecondary)
            TextField(prompt, text: $text)
                .textFieldStyle(.plain)
                .font(.system(size: 15))
                .submitLabel(.search)
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.dustyMauve)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Theme.softWhite, in: Capsule())
        .overlay(Capsule().stroke(Theme.border, lineWidth: 1))
        .frame(minWidth: 180, idealWidth: 260, maxWidth: 300)
    }
}

struct Chip: View {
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
            .foregroundStyle(isSelected ? Theme.softWhite : Theme.ink)
        }
        .buttonStyle(LiquidGlassButtonStyle(tint: isSelected ? Theme.primary : nil, cornerRadius: 18, compact: true))
    }
}

struct EmptyStateView: View {
    let icon: String
    let title: String
    let message: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 36))
                .foregroundStyle(Theme.dustyMauve)
            Text(title)
                .font(.editorial(22, weight: .semibold))
                .foregroundStyle(Theme.ink)
            Text(message)
                .font(.system(size: 14))
                .foregroundStyle(Theme.inkSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 360)
            if let actionTitle = actionTitle, let action = action {
                Button(actionTitle, action: action)
                    .buttonStyle(PrimaryButtonStyle())
                    .padding(.top, 4)
            }
        }
        .padding(40)
        .frame(maxWidth: .infinity)
    }
}

struct SwatchDot: View {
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

struct AdaptiveStack<Content: View>: View {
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

struct FlowLayout: Layout {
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

struct MasonryGrid<Item: Identifiable, Content: View>: View {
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

struct TagEditor: View {
    @Binding var tags: [String]
    var suggestions: [String] = []
    @State private var newTag = ""
    @FocusState private var fieldFocused: Bool

    private var trimmed: String {
        newTag.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            FlowLayout(spacing: 8) {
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
                    .foregroundStyle(Theme.primary)
                    .background(Theme.paleMauve, in: Capsule())
                }
                // Always active: tap anywhere on it to type; Return or + adds the tag.
                HStack(spacing: 6) {
                    TextField("", text: $newTag, prompt: Text("Add tag").foregroundStyle(Theme.inkSecondary))
                        .textFieldStyle(.plain)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Theme.ink)
                        .tint(Theme.primary)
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
                            .foregroundStyle(Theme.primary)
                    }
                    .buttonStyle(.plain)
                    .disabled(false)
                    .accessibilityLabel("Add tag")
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Theme.softWhite, in: Capsule())
                .overlay(Capsule().stroke(fieldFocused ? Theme.primary : Theme.dustyMauve, lineWidth: fieldFocused ? 1.5 : 1))
                .contentShape(Capsule())
                .onTapGesture { fieldFocused = true }
            }
            let remaining = suggestions.filter { !tags.contains($0) }
            if !remaining.isEmpty {
                FlowLayout(spacing: 6) {
                    ForEach(remaining, id: \.self) { suggestion in
                        Button {
                            tags.append(suggestion)
                        } label: {
                            Text("+ " + suggestion)
                                .font(.system(size: 12, weight: .medium))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .foregroundStyle(Theme.inkSecondary)
                                .overlay(Capsule().stroke(Theme.border, style: StrokeStyle(lineWidth: 1, dash: [3])))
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

struct ToastModifier: ViewModifier {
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
                    .foregroundStyle(Theme.softWhite)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                    .background(Theme.darkPlum, in: Capsule())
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
    func toast(_ message: Binding<String?>) -> some View {
        modifier(ToastModifier(message: message))
    }
}

// MARK: - UIKit bridges

struct ShareItem: Identifiable {
    let id = UUID()
    let url: URL
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

struct CameraPicker: UIViewControllerRepresentable {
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
        let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }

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

extension PhotosPickerItem {
    func loadUIImage() async -> UIImage? {
        guard let data = try? await loadTransferable(type: Data.self) else { return nil }
        return UIImage(data: data)
    }
}

/// Wrapper so a UIImage can drive `.sheet(item:)`.
struct PendingImage: Identifiable {
    let id = UUID()
    let image: UIImage
    let source: String
}

func loadImage(fromFileURL url: URL) -> UIImage? {
    let accessing = url.startAccessingSecurityScopedResource()
    defer { if accessing { url.stopAccessingSecurityScopedResource() } }
    guard let data = try? Data(contentsOf: url) else { return nil }
    return UIImage(data: data)
}

// MARK: - Circular symbol buttons (Close ✕, Profile)

/// One SF Symbol centred in a 36×36 pt circle – the tap target is the whole circle.
/// `inToolbar`: on iPadOS 26 the navigation bar already draws its own glass circle behind toolbar
/// items, so the button skips its own background there (no double ring, glyph stays centred).
struct CircleSymbolButton: View {
    enum Style { case light, onDark }

    let systemName: String
    let accessibilityText: String
    var style: Style = .light
    var inToolbar = false
    let action: () -> Void

    private static var systemDrawsToolbarGlass: Bool {
        if #available(iOS 26.0, *) { return true }
        return false
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: systemName == "xmark" ? 15 : 20, weight: systemName == "xmark" ? .semibold : .regular))
                .foregroundStyle(style == .onDark ? Color.white : Theme.ink)
                .frame(width: 36, height: 36, alignment: .center)
                .background {
                    if !(inToolbar && Self.systemDrawsToolbarGlass) {
                        Circle()
                            .fill(style == .onDark ? AnyShapeStyle(Color.black.opacity(0.4)) : AnyShapeStyle(Theme.softWhite.opacity(0.95)))
                            .overlay(Circle().stroke(style == .onDark ? Color.white.opacity(0.25) : Theme.border, lineWidth: 1))
                    }
                }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .frame(width: 36, height: 36)
        .accessibilityLabel(accessibilityText)
    }
}

/// The ✕ close button used by every sheet, panel and full-screen overlay. Calls `action`
/// (usually `dismiss()` or the panel's onClose) on tap.
struct CloseButton: View {
    var accessibilityText = "Close"
    var style: CircleSymbolButton.Style = .light
    var inToolbar = false
    let action: () -> Void

    var body: some View {
        CircleSymbolButton(systemName: "xmark", accessibilityText: accessibilityText, style: style, inToolbar: inToolbar, action: action)
    }
}

// MARK: - Glass icon button label (Sort / Filter)

/// A clearly tappable Liquid Glass capsule around an SF Symbol: frosted material with a white glass
/// tint, a 1 pt specular border and a soft elevation shadow. Used for the Sort and Filter menus.
struct GlassIconButtonLabel: View {
    let systemName: String

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: 16, weight: .semibold))
            .imageScale(.medium)
            .foregroundStyle(Theme.primary)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(minWidth: 38, minHeight: 38)
            .background {
                ZStack {
                    Capsule().fill(Theme.softWhite.opacity(0.95))
                    Capsule().fill(Color.white.opacity(0.65))
                }
                .shadow(color: Color.black.opacity(0.08), radius: 6, y: 3)
            }
            .overlay {
                Capsule()
                    .strokeBorder(
                        LinearGradient(colors: [Color.white.opacity(0.85), Color.black.opacity(0.08)],
                                       startPoint: .top, endPoint: .bottom),
                        lineWidth: 1
                    )
            }
            .contentShape(Capsule())
    }
}
