import SwiftUI
import UIKit
import PencilKit

/// Draws one board object (no interaction). Shared by the editor, thumbnails and exports.
/// Mirrored objects (`flipX` / `flipY`) are flipped here so every renderer agrees.
struct BoardItemContent: View, Equatable {
    let item: BoardItem

    static func == (a: BoardItemContent, b: BoardItemContent) -> Bool { a.item == b.item }
    /// False in Present mode: frames lose their rounded corners and shadow (edge-to-edge slides).
    @Environment(\.boardChrome) private var boardChrome

    var body: some View {
        content
            .scaleEffect(x: item.flipX ? -1 : 1, y: item.flipY ? -1 : 1)
            .pictureAdjustments(item)
    }

    @ViewBuilder
    private var content: some View {
        switch item.kind {
        case .artboard:
            RoundedRectangle(cornerRadius: boardChrome ? 10 : 0, style: .continuous)
                .fill(Color(hex: item.colorHex))
                .overlay(
                    PaperTextureView(texture: item.paper ?? .none)
                        .clipShape(RoundedRectangle(cornerRadius: boardChrome ? 10 : 0, style: .continuous))
                )
                .background(boardChrome ? CheapShadow(radius: 10, offset: 8) : nil)
        case .image:
            CoverImage(ref: item.image)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        case .text:
            // Canva-style: colour, optional highlight fill with padding and corner radius, alignment.
            textView
                .multilineTextAlignment((item.textAlign ?? .leading).textAlignment)
                .padding(CGFloat(item.textBackgroundHex == nil ? 0 : (item.textPadding ?? 0)))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: (item.textAlign ?? .leading).frameAlignment)
                .background {
                    if let hex = item.textBackgroundHex {
                        RoundedRectangle(cornerRadius: CGFloat(item.textCornerRadius ?? 0), style: .continuous)
                            .fill(Color(hex: hex))
                    }
                }
        case .shape:
            shapeView
        case .sticker:
            stickerView
        case .swatch:
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(Color(hex: item.colorHex))
        case .photoFrame:
            photoFrameView
        case .stroke:
            StrokeContent(item: item)
        }
    }

    @ViewBuilder
    private var textView: some View {
        let color = Color(hex: item.colorHex)
        let size = CGFloat(item.fontSize)
        if item.hasCustomFont {
            // Text panel fonts: New York / SF Pro / SF Mono, bold, italic, underline.
            let caps = item.textStyle == .spacedCaps
            Text(caps ? item.text.uppercased() : item.text)
                .font(item.editingFont)
                .underline(item.effectiveUnderline)
                .tracking(caps ? size * 0.16 : 0)
                .foregroundStyle(color)
                .lineSpacing(item.textStyle == .body ? size * 0.2 : 0)
                .minimumScaleFactor(0.2)
        } else {
            styledText(color: color, size: size)
        }
    }

    @ViewBuilder
    private func styledText(color: Color, size: CGFloat) -> some View {
        switch item.textStyle {
        case .heading:
            Text(item.text).font(.system(size: size, weight: .bold, design: .serif)).foregroundStyle(color).minimumScaleFactor(0.2)
        case .subheading:
            Text(item.text).font(.system(size: size, weight: .semibold)).foregroundStyle(color).minimumScaleFactor(0.2)
        case .body:
            Text(item.text).font(.system(size: size)).foregroundStyle(color).lineSpacing(size * 0.2).minimumScaleFactor(0.2)
        case .spacedCaps:
            Text(item.text.uppercased()).font(.system(size: size, weight: .semibold)).tracking(size * 0.16).foregroundStyle(color).minimumScaleFactor(0.2)
        case .serifItalic:
            Text(item.text).font(.system(size: size, design: .serif)).italic().foregroundStyle(color).minimumScaleFactor(0.2)
        }
    }

    @ViewBuilder
    private var shapeView: some View {
        let color = Color(hex: item.colorHex)
        switch item.shape ?? .rectangle {
        case .rectangle: Rectangle().fill(color)
        case .roundedRect: RoundedRectangle(cornerRadius: CGFloat(min(item.w, item.h)) * 0.12, style: .continuous).fill(color)
        case .circle: Ellipse().fill(color)
        case .triangle: TriangleShape().fill(color)
        case .star: StarShape().fill(color)
        case .arch: ArchShape().fill(color)
        case .line: Capsule().fill(color)
        }
    }

    @ViewBuilder
    private var stickerView: some View {
        let color = Color(hex: item.colorHex)
        switch item.sticker ?? .heart {
        case .washiTape:
            WashiTapeShape().fill(color.opacity(0.8))
                .overlay(WashiTapeShape().fill(LinearGradient(colors: [Color.white.opacity(0.25), .clear], startPoint: .top, endPoint: .bottom)))
        case .washiPlum:
            WashiTapeShape().fill(Theme.mauvePlum.opacity(0.75))
        case .leafBranch:
            LeafBranch(color: color)
        case .flower:
            FlowerSticker(color: color)
        default:
            Image(systemName: item.sticker?.symbol ?? "heart.fill")
                .resizable()
                .scaledToFit()
                .foregroundStyle(color)
        }
    }

    @ViewBuilder
    private var photoFrameView: some View {
        let picture = Group {
            if item.image != nil {
                CoverImage(ref: item.image)
            } else {
                ZStack {
                    Theme.card
                    Image(systemName: "photo.badge.plus")
                        .font(.system(size: CGFloat(min(item.w, item.h)) * 0.18))
                        .foregroundStyle(Theme.dustyMauve)
                }
            }
        }
        switch item.frameStyle ?? .polaroid {
        case .polaroid:
            picture
                .padding(.horizontal, CGFloat(item.w) * 0.05)
                .padding(.top, CGFloat(item.w) * 0.05)
                .padding(.bottom, CGFloat(item.h) * 0.12)
                .background(Color.white)
                .background(CheapShadow(radius: 2, offset: 5))
        case .paper:
            AppImage(ref: item.image, contentMode: .fit)
                .padding(CGFloat(min(item.w, item.h)) * 0.06)
                .background(Color(hex: "FBF4EF"))
                .background(CheapShadow(radius: 2, offset: 5))
        case .circle:
            picture
                .clipShape(Circle())
                .overlay(Circle().stroke(Color.white, lineWidth: CGFloat(item.w) * 0.03))
        case .arch:
            picture
                .clipShape(ArchShape())
                .overlay(ArchShape().stroke(Color.white, lineWidth: CGFloat(item.w) * 0.025))
        case .scallop:
            picture
                .padding(CGFloat(item.w) * 0.06)
                .background(Color.white)
                .overlay(
                    Rectangle()
                        .stroke(Color.white, style: StrokeStyle(lineWidth: CGFloat(item.w) * 0.05, lineCap: .round, dash: [0.1, CGFloat(item.w) * 0.07]))
                )
                .background(CheapShadow(radius: 2, offset: 5))
        }
    }
}

/// Present mode turns frame chrome (rounded corners, shadow) off.
private struct BoardChromeKey: EnvironmentKey {
    static let defaultValue = true
}

extension EnvironmentValues {
    var boardChrome: Bool {
        get { self[BoardChromeKey.self] }
        set { self[BoardChromeKey.self] = newValue }
    }
}

extension BoardItem {
    /// The text element's font, used by the inline editor so typing looks like the element.
    var editingFont: Font {
        let size = CGFloat(fontSize)
        if hasCustomFont {
            let caps = textStyle == .spacedCaps
            let base: Font.Weight = (textStyle == .subheading || caps) ? .semibold : .regular
            let font = Font.system(size: size, weight: effectiveBold ? .bold : base, design: effectiveDesign.fontDesign)
            return effectiveItalic ? font.italic() : font
        }
        switch textStyle {
        case .heading: return .system(size: size, weight: .bold, design: .serif)
        case .subheading: return .system(size: size, weight: .semibold)
        case .body: return .system(size: size)
        case .spacedCaps: return .system(size: size, weight: .semibold)
        case .serifItalic: return .system(size: size, design: .serif).italic()
        }
    }
}

extension TextAlignKind {
    var textAlignment: TextAlignment {
        switch self {
        case .leading: return .leading
        case .center: return .center
        case .trailing: return .trailing
        }
    }

    var frameAlignment: Alignment {
        switch self {
        case .leading: return .topLeading
        case .center: return .top
        case .trailing: return .topTrailing
        }
    }
}

extension CanvasPage {
    var hasFrame: Bool { items.contains { $0.kind == .artboard && !$0.hidden } }

    /// Behind the page's content: the page colour on pages without a frame, else the app background.
    var backdropColor: Color {
        guard !hasFrame, let hex = backgroundHex else { return Theme.background }
        return Color(hex: hex)
    }

    /// The slide's own colour (first frame), for Present mode's letterbox.
    var slideColor: Color {
        if let frame = items.filter({ $0.kind == .artboard && !$0.hidden }).min(by: { $0.z < $1.z }) {
            return Color(hex: frame.colorHex)
        }
        return backdropColor
    }

    /// What a slide is in Present mode: its frames, or everything on a page without frames.
    var slideBounds: CGRect {
        let frames = items.filter { $0.kind == .artboard && !$0.hidden }
        guard let first = frames.first else { return contentBounds }
        return frames.dropFirst().reduce(ElementGeometry.boardBounds(of: first)) { $0.union(ElementGeometry.boardBounds(of: $1)) }
    }
}

/// Subtle paper finish drawn over a slide's background colour. Works on any colour (low-contrast ink).
struct PaperTextureView: View {
    let texture: PaperTexture

    var body: some View {
        if texture == .none {
            Color.clear
        } else if texture == .grain {
            GeometryReader { geo in
                PaperGrainImage(size: geo.size).equatable()
            }
            .allowsHitTesting(false)
        } else {
            Canvas { context, size in
                switch texture {
                case .none:
                    break
                case .dots:
                    var path = Path()
                    let step: CGFloat = 32
                    var x = step
                    while x < size.width {
                        var y = step
                        while y < size.height {
                            path.addEllipse(in: CGRect(x: x - 1.6, y: y - 1.6, width: 3.2, height: 3.2))
                            y += step
                        }
                        x += step
                    }
                    context.fill(path, with: .color(Color.black.opacity(0.10)))
                case .grid:
                    var path = Path()
                    let step: CGFloat = 40
                    var x = step
                    while x < size.width { path.move(to: CGPoint(x: x, y: 0)); path.addLine(to: CGPoint(x: x, y: size.height)); x += step }
                    var y = step
                    while y < size.height { path.move(to: CGPoint(x: 0, y: y)); path.addLine(to: CGPoint(x: size.width, y: y)); y += step }
                    context.stroke(path, with: .color(Color.black.opacity(0.06)), lineWidth: 1)
                case .lined:
                    var path = Path()
                    var y: CGFloat = 96
                    while y < size.height { path.move(to: CGPoint(x: 0, y: y)); path.addLine(to: CGPoint(x: size.width, y: y)); y += 44 }
                    context.stroke(path, with: .color(Color.black.opacity(0.07)), lineWidth: 1.2)
                    var margin = Path()
                    margin.move(to: CGPoint(x: 84, y: 0))
                    margin.addLine(to: CGPoint(x: 84, y: size.height))
                    context.stroke(margin, with: .color(Theme.dustyMauve.opacity(0.45)), lineWidth: 1.5)
                case .grain:
                    PaperGrain.draw(in: context, size: size)
                }
            }
            .allowsHitTesting(false)
        }
    }
}

/// The paper grain is thousands of tiny flecks: drawn ONCE per frame size into an image and reused,
/// instead of re-drawing every fleck whenever the board updates.
private struct PaperGrainImage: View, Equatable {
    let size: CGSize

    var body: some View {
        if let image = PaperGrain.image(size: size) {
            Image(uiImage: image).resizable()
        } else {
            Color.clear
        }
    }
}

@MainActor
enum PaperGrain {
    private static var cache: [String: UIImage] = [:]

    static func image(size: CGSize) -> UIImage? {
        guard size.width >= 1, size.height >= 1 else { return nil }
        let key = "\(Int(size.width.rounded()))x\(Int(size.height.rounded()))"
        if let hit = cache[key] { return hit }
        let renderer = ImageRenderer(content: Canvas { context, s in draw(in: context, size: s) }
            .frame(width: size.width, height: size.height))
        renderer.isOpaque = false
        // Enough pixels to stay crisp, capped so a huge frame stays light on memory.
        renderer.scale = min(2, max(0.5, sqrt(6_000_000 / (size.width * size.height))))
        guard let image = renderer.uiImage else { return nil }
        if cache.count > 24 { cache.removeAll() }
        cache[key] = image
        return image
    }

    nonisolated static func draw(in context: GraphicsContext, size: CGSize) {
        // Deterministic speckle (same every redraw), dark and light flecks.
        var seed: UInt64 = 0x9E3779B97F4A7C15
                    func next() -> CGFloat {
                        seed = seed &* 6364136223846793005 &+ 1442695040888963407
                        return CGFloat(seed >> 33) / CGFloat(UInt32.max >> 1)
                    }
                    let count = min(7000, Int(size.width * size.height / 320))
                    var dark = Path()
                    var light = Path()
                    for i in 0..<count {
                        let rect = CGRect(x: next() * size.width, y: next() * size.height, width: 1.6, height: 1.6)
                        if i % 2 == 0 { dark.addRect(rect) } else { light.addRect(rect) }
                    }
                    context.fill(dark, with: .color(Color.black.opacity(0.07)))
                    context.fill(light, with: .color(Color.white.opacity(0.18)))
    }
}

/// A soft offset shape instead of a blurred shadow: blurred shadows on a zoomed board are slow.
struct CheapShadow: View {
    var radius: CGFloat
    var offset: CGFloat

    var body: some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(Theme.darkPlum.opacity(0.07))
            .offset(y: offset)
    }
}

extension View {
    /// Opacity, brightness, contrast and saturation from the picture editor (only applied when changed).
    @ViewBuilder
    func pictureAdjustments(_ item: BoardItem) -> some View {
        let opacity = item.opacity ?? 1
        let brightness = item.brightness ?? 0
        let contrast = item.contrast ?? 1
        let saturation = item.saturation ?? 1
        if opacity == 1 && brightness == 0 && contrast == 1 && saturation == 1 {
            self
        } else {
            self
                .brightness(brightness)
                .contrast(contrast)
                .saturation(saturation)
                .opacity(opacity)
        }
    }
}

/// How far the board is zoomed in, so stroke elements render sharp enough (and no sharper).
private struct BoardZoomKey: EnvironmentKey {
    static let defaultValue: CGFloat = 1
}

extension EnvironmentValues {
    var boardZoom: CGFloat {
        get { self[BoardZoomKey.self] }
        set { self[BoardZoomKey.self] = newValue }
    }
}

/// A drawn stroke element: its strokes rendered once (cached) and stretched to the element's frame.
struct StrokeContent: View {
    let item: BoardItem
    @Environment(\.boardZoom) private var zoom

    var body: some View {
        if let data = item.drawing,
           let image = StrokeRenderer.image(for: data, itemID: item.id, size: CGSize(width: item.baseW ?? item.w, height: item.baseH ?? item.h),
                                            displayScale: zoom * max(CGFloat(item.w / max(item.baseW ?? item.w, 0.001)), 0.05)) {
            Image(uiImage: image)
                .resizable()
                .interpolation(.high)
        } else {
            Color.clear
        }
    }
}

/// Renders a stroke element's local drawing to an image, cached per zoom bucket.
@MainActor
enum StrokeRenderer {
    private static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 1500
        return cache
    }()

    /// Content key per stroke element, remembered while its drawing data is unchanged, so a redraw
    /// doesn't re-hash every byte of every stroke on the page (that was a big cost per edit).
    private struct KeyEntry {
        let count: Int
        let head: Int
        let key: String
    }
    private static var keys: [UUID: KeyEntry] = [:]

    private static func contentKey(_ data: Data, itemID: UUID?) -> String {
        guard let id = itemID else { return data.contentKey }
        // Cheap fingerprint: size, first and last 64 bytes and 256 bytes sampled evenly across the
        // data. A changed drawing (new stroke, erased points) changes it; if it matches, the stored
        // full key is reused instead of hashing every byte again.
        var hasher = Hasher()
        hasher.combine(data.count)
        hasher.combine(data.prefix(64))
        hasher.combine(data.suffix(64))
        let step = max(1, data.count / 256)
        data.withUnsafeBytes { raw in
            var index = 0
            while index < raw.count {
                hasher.combine(raw[index])
                index += step
            }
        }
        let head = hasher.finalize()
        if let entry = keys[id], entry.count == data.count, entry.head == head { return entry.key }
        let key = data.contentKey
        keys[id] = KeyEntry(count: data.count, head: head, key: key)
        return key
    }

    static func image(for data: Data, itemID: UUID? = nil, size: CGSize, displayScale: CGFloat) -> UIImage? {
        guard !data.isEmpty, size.width > 0, size.height > 0 else { return nil }
        // Buckets keep re-renders rare while zooming; 2× for Retina, capped at 4096 px.
        let wanted = displayScale * 2
        let bucket = [0.25, 0.5, 1, 2, 4, 8].first { CGFloat($0) >= wanted } ?? 8
        let longest = max(size.width, size.height)
        let renderScale = min(CGFloat(bucket), 4096 / max(longest, 1))
        let key = "\(contentKey(data, itemID: itemID))-\(Int(renderScale * 100))" as NSString
        if let cached = cache.object(forKey: key) { return cached }
        guard let drawing = try? PKDrawing(data: data) else { return nil }
        var image = UIImage()
        UITraitCollection(userInterfaceStyle: .light).performAsCurrent {
            image = drawing.image(from: CGRect(origin: .zero, size: size), scale: renderScale)
        }
        cache.setObject(image, forKey: key)
        return image
    }
}

/// All items of a page laid out at board coordinates (no interaction). Hidden elements are skipped.
struct BoardItemsLayer: View {
    let items: [BoardItem]

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(items.filter { !$0.hidden }.sorted { $0.z < $1.z }) { item in
                BoardItemContent(item: item)
                    .frame(width: CGFloat(item.w), height: CGFloat(item.h))
                    .rotationEffect(.degrees(item.rotation))
                    .position(x: CGFloat(item.x), y: CGFloat(item.y))
            }
        }
        .frame(width: Board.size.width, height: Board.size.height, alignment: .topLeading)
    }
}

/// A page drawn element by element, bottom to top (every element is its own layer).
struct PageLayersView: View {
    let page: CanvasPage
    let scale: CGFloat
    /// Draw only this element (used for single-element thumbnails).
    var onlyLayer: UUID? = nil

    var body: some View {
        ZStack(alignment: .topLeading) {
            if !page.drawing.isEmpty && onlyLayer == nil {
                DrawingLayer(data: page.drawing, scale: scale)
            }
            BoardItemsLayer(items: onlyLayer.map { id in page.items.filter { $0.id == id } } ?? page.items)
        }
        .frame(width: Board.size.width, height: Board.size.height, alignment: .topLeading)
        .environment(\.boardZoom, scale)
    }
}

/// Dot or grid paper drawn in screen space so it stays crisp at any zoom.
struct BoardPattern: View {
    let background: BoardBackground
    let scale: CGFloat
    let offset: CGSize
    /// Colour under the pattern (the page colour on pages without a frame).
    var fill: Color = Theme.background

    /// Dot / grid spacing on screen for a zoom level (never denser than 18 pt).
    static func spacing(for scale: CGFloat) -> CGFloat {
        var spacing: CGFloat = 40 * scale
        while spacing < 18 { spacing *= 2 }
        return spacing
    }

    var body: some View {
        GeometryReader { geo in
            if background != .plain, scale > 0 {
                let spacing = Self.spacing(for: scale)
                // Phase of the pattern in (−spacing, 0]: the tile is drawn once and only slid while
                // panning (a cheap transform), instead of rebuilding every dot on every frame.
                let rawX = offset.width.truncatingRemainder(dividingBy: spacing)
                let rawY = offset.height.truncatingRemainder(dividingBy: spacing)
                let phaseX = rawX > 0 ? rawX - spacing : rawX
                let phaseY = rawY > 0 ? rawY - spacing : rawY
                PatternTile(background: background, spacing: spacing,
                            size: CGSize(width: geo.size.width + spacing * 2, height: geo.size.height + spacing * 2))
                    .equatable()
                    .offset(x: phaseX, y: phaseY)
            }
        }
        .background(fill)
        .clipped()
    }
}

/// The dot / grid pattern itself. Equatable on its inputs, so it redraws only when the zoom level
/// or the viewport size changes – never during a pan.
private struct PatternTile: View, Equatable {
    let background: BoardBackground
    let spacing: CGFloat
    let size: CGSize

    var body: some View {
        Canvas { context, size in
            var path = Path()
            if background == .dots {
                var x: CGFloat = 0
                while x < size.width {
                    var y: CGFloat = 0
                    while y < size.height {
                        path.addEllipse(in: CGRect(x: x - 1.4, y: y - 1.4, width: 2.8, height: 2.8))
                        y += spacing
                    }
                    x += spacing
                }
                context.fill(path, with: .color(Theme.dustyMauve.opacity(0.4)))
            } else {
                var x: CGFloat = 0
                while x < size.width {
                    path.move(to: CGPoint(x: x, y: 0))
                    path.addLine(to: CGPoint(x: x, y: size.height))
                    x += spacing
                }
                var y: CGFloat = 0
                while y < size.height {
                    path.move(to: CGPoint(x: 0, y: y))
                    path.addLine(to: CGPoint(x: size.width, y: y))
                    y += spacing
                }
                context.stroke(path, with: .color(Theme.border.opacity(0.9)), lineWidth: 0.7)
            }
        }
        .frame(width: size.width, height: size.height)
        .allowsHitTesting(false)
    }
}

/// Renders PencilKit strokes (board coordinates) to an image, cached.
@MainActor
enum DrawingRenderer {
    private static let cache = NSCache<NSString, UIImage>()

    static func image(for data: Data, scale: CGFloat) -> (UIImage, CGRect)? {
        guard !data.isEmpty, let drawing = try? PKDrawing(data: data), !drawing.strokes.isEmpty else { return nil }
        let bounds = drawing.bounds
        guard bounds.width > 0, bounds.height > 0 else { return nil }
        // Cap the bitmap so big drawings at high zoom don't create huge images.
        let longest = max(bounds.width, bounds.height)
        let renderScale = min(4, max(0.25, scale), 4096 / max(longest, 1))
        let key = "\(data.contentKey)-\(Int(renderScale * 20))" as NSString
        if let cached = cache.object(forKey: key) { return (cached, bounds) }
        var image = UIImage()
        UITraitCollection(userInterfaceStyle: .light).performAsCurrent {
            image = drawing.image(from: bounds, scale: renderScale)
        }
        cache.setObject(image, forKey: key)
        return (image, bounds)
    }
}

/// Strokes layer positioned on the board.
struct DrawingLayer: View {
    let data: Data
    let scale: CGFloat
    var opacity: Double = 1

    var body: some View {
        ZStack(alignment: .topLeading) {
            if let rendered = DrawingRenderer.image(for: data, scale: scale * 2) {
                Image(uiImage: rendered.0)
                    .resizable()
                    .frame(width: rendered.1.width, height: rendered.1.height)
                    .opacity(opacity)
                    .position(x: rendered.1.midX, y: rendered.1.midY)
            }
        }
        .frame(width: Board.size.width, height: Board.size.height, alignment: .topLeading)
        .allowsHitTesting(false)
    }
}

/// Static preview of a page (items + strokes), fitted to its content.
/// Equatable, so lists of thumbnails don't redraw unless the page changed.
struct PageThumbnail: View, Equatable {
    let page: CanvasPage
    var showsPattern = false
    var onlyLayer: UUID? = nil

    var body: some View {
        GeometryReader { geo in
            let bounds = page.contentBounds.insetBy(dx: -40, dy: -40)
            let fit = min(geo.size.width / max(bounds.width, 1), geo.size.height / max(bounds.height, 1))
            let offset = CGSize(width: geo.size.width / 2 - bounds.midX * fit, height: geo.size.height / 2 - bounds.midY * fit)
            ZStack(alignment: .topLeading) {
                if showsPattern {
                    BoardPattern(background: page.background, scale: fit, offset: offset, fill: page.backdropColor)
                } else {
                    page.backdropColor
                }
                PageLayersView(page: page, scale: fit, onlyLayer: onlyLayer)
                    .scaleEffect(fit, anchor: .topLeading)
                .offset(offset)
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            .clipped()
        }
        .allowsHitTesting(false)
    }
}

/// Snapshots and PDF export.
@MainActor
enum PageExporter {
    /// Renders the part of a page inside `rect` (board coordinates) to an image.
    static func snapshot(page: CanvasPage, rect: CGRect, maxDimension: CGFloat = 1800) -> UIImage? {
        guard rect.width > 0, rect.height > 0 else { return nil }
        let factor = min(2, maxDimension / max(rect.width, rect.height))
        let view = ZStack(alignment: .topLeading) {
            page.backdropColor
            PageLayersView(page: page, scale: factor)
                .offset(x: -rect.minX, y: -rect.minY)
        }
        .frame(width: rect.width, height: rect.height, alignment: .topLeading)
        .clipped()
        .environment(\.colorScheme, .light)
        // Exports and snapshots render once, synchronously: load pictures right away.
        .environment(\.syncImageLoading, true)

        let renderer = ImageRenderer(content: view)
        renderer.scale = factor
        return renderer.uiImage
    }

    /// One PDF page per canvas page, each fitted to its content.
    static func pdf(for project: CanvasProject) -> URL? {
        let safe = project.title.components(separatedBy: CharacterSet.alphanumerics.union(.whitespaces).inverted).joined()
        let url = FileManager.default.temporaryDirectory.appendingPathComponent((safe.isEmpty ? "Project" : safe) + ".pdf")
        try? FileManager.default.removeItem(at: url)
        let pageSize = CGSize(width: 1600, height: 1100)
        var mediaBox = CGRect(origin: .zero, size: pageSize)
        guard let context = CGContext(url as CFURL, mediaBox: &mediaBox, nil) else { return nil }
        for page in project.pages {
            guard let image = snapshot(page: page, rect: page.contentBounds.insetBy(dx: -40, dy: -40)),
                  let cg = image.cgImage else { continue }
            context.beginPDFPage(nil)
            context.setFillColor(UIColor(page.backdropColor).cgColor)
            context.fill(mediaBox)
            let target = aspectFitRect(image.size, in: mediaBox.insetBy(dx: 40, dy: 40))
            context.draw(cg, in: target)
            context.endPDFPage()
        }
        context.closePDF()
        return url
    }

    static func pdf(for portfolio: Portfolio) -> URL? {
        let safe = portfolio.name.components(separatedBy: CharacterSet.alphanumerics.union(.whitespaces).inverted).joined()
        let url = FileManager.default.temporaryDirectory.appendingPathComponent((safe.isEmpty ? "Portfolio" : safe) + ".pdf")
        try? FileManager.default.removeItem(at: url)
        var mediaBox = CGRect(x: 0, y: 0, width: 1600, height: 1100)
        guard let context = CGContext(url as CFURL, mediaBox: &mediaBox, nil) else { return nil }
        for entry in portfolio.entries {
            let view = PortfolioEntryPage(entry: entry, template: portfolio.template)
                .frame(width: 1600, height: 1100)
                .environment(\.colorScheme, .light)
                // Exports render once, synchronously: load pictures right away.
                .environment(\.syncImageLoading, true)
            let renderer = ImageRenderer(content: view)
            renderer.proposedSize = ProposedViewSize(width: 1600, height: 1100)
            context.beginPDFPage(nil)
            renderer.render { _, draw in draw(context) }
            context.endPDFPage()
        }
        context.closePDF()
        return url
    }
}

/// A portfolio page made from an "Add to Portfolio" entry.
struct PortfolioEntryPage: View {
    let entry: PortfolioEntry
    let template: PortfolioTemplate

    var body: some View {
        ZStack {
            Color(hex: "FBF3F1")
            HStack(spacing: 50) {
                VStack(alignment: .leading, spacing: 22) {
                    Spacer()
                    Text(template.rawValue.uppercased())
                        .font(.system(size: 16, weight: .semibold))
                        .tracking(2)
                        .foregroundStyle(Theme.mutedMauve)
                    Text(entry.pageTitle)
                        .font(.system(size: 70, design: .serif))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(3)
                        .minimumScaleFactor(0.5)
                    Rectangle().fill(Theme.ink.opacity(0.8)).frame(width: 70, height: 1.5)
                    if !entry.note.isEmpty {
                        Text(entry.note)
                            .font(.system(size: 22))
                            .foregroundStyle(Theme.inkSecondary)
                            .lineSpacing(6)
                    }
                    if !entry.projectTitle.isEmpty {
                        Text(entry.projectTitle)
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(Theme.primary)
                    }
                    Spacer()
                }
                .frame(width: 420, alignment: .leading)
                AppImage(ref: entry.image, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding(70)
        }
    }
}

extension Data {
    /// Cache key over every byte. `Data.hashValue` only reads the length and the first 80 bytes, so two
    /// drawings of the same size (e.g. a stroke before and after erasing) could share a cached image.
    var contentKey: String {
        var hasher = Hasher()
        withUnsafeBytes { hasher.combine(bytes: $0) }
        return "\(count)-\(hasher.finalize())"
    }
}

// MARK: - Live project cover (last thing done)

/// Renders the most recently edited slide and makes it the project's cover, so Studio always
/// shows the latest work. Skipped while a cover chosen with Edit Cover is pinned.
@MainActor
enum LiveCover {
    static func snapshot(of page: CanvasPage) -> UIImage? {
        let frame = page.items.filter { $0.kind == .artboard && !$0.hidden }.min { $0.z < $1.z }?.frame
        let rect = frame ?? page.contentBounds.insetBy(dx: -40, dy: -40)
        return PageExporter.snapshot(page: page, rect: rect, maxDimension: 1000)
    }

    /// `force`: also replace a pinned (Edit Cover) cover.
    static func update(store: StudioStore, projectID: UUID, page: CanvasPage, force: Bool = false) {
        guard let project = store.project(projectID), force || project.coverIsCustom != true,
              let image = snapshot(of: page) else { return }
        // Cached at once; JPEG encoding and the disk write happen on the background writer.
        let ref = ImageStore.saveJPEGInBackground(image)
        let old = project.cover
        store.updateProject(projectID) { project in
            project.cover = ref
            project.coverIsCustom = nil
        }
        if let old = old, old != ref, old.hasPrefix("file:"), !store.isImageInUse(old) {
            ImageStore.deleteFile(old)
        }
    }
}

extension TextFontDesign {
    var fontDesign: Font.Design {
        switch self {
        case .serif: return .serif
        case .sans: return .default
        case .mono: return .monospaced
        }
    }
}

// MARK: - Image loading mode

private struct SyncImageLoadingKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// true inside PDF export / snapshots (ImageRenderer renders once, so pictures must load at once);
    /// false on screen, where pictures not yet in memory load in the background.
    var syncImageLoading: Bool {
        get { self[SyncImageLoadingKey.self] }
        set { self[SyncImageLoadingKey.self] = newValue }
    }
}

// MARK: - Slide thumbnails (left page column)

/// Each slide's thumbnail as a cached UIImage, re-rendered only when that page actually changed.
/// The page column shows these images instead of live mini-canvases.
@MainActor
enum SlideThumbnails {
    private struct Entry {
        let page: CanvasPage
        let image: UIImage
    }
    private static var entries: [UUID: Entry] = [:]

    /// The thumbnail for exactly this version of the page, if already rendered.
    static func cached(_ page: CanvasPage) -> UIImage? {
        guard let entry = entries[page.id], entry.page == page else { return nil }
        return entry.image
    }

    /// The last thumbnail of this page (possibly an older version) – shown while the new one renders.
    static func previous(_ page: CanvasPage) -> UIImage? { entries[page.id]?.image }

    static func render(_ page: CanvasPage) -> UIImage? {
        if let hit = cached(page) { return hit }
        let rect = page.contentBounds.insetBy(dx: -40, dy: -40)
        guard let image = PageExporter.snapshot(page: page, rect: rect, maxDimension: 320) else { return nil }
        entries[page.id] = Entry(page: page, image: image)
        return image
    }
}
