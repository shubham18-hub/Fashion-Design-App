import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

/// Left toolbar. Templates only on Moodboard pages; Tools and Mannequin only on Sketch pages.
/// Library opens References | Elements on the right; Draw shows Apple's palette; Eraser erases
/// photos and strokes.
/// Every tool on the left rail, plus Pages. The canvas keeps ONE `activeTool: StudioTool?`, so only
/// one of them can be selected / open at a time.
enum StudioTool: Hashable {
    case templates, text, frames, library, tools, mannequin, draw, eraser, pages

    init(_ tool: LeftTool) {
        switch tool {
        case .templates: self = .templates
        case .text: self = .text
        case .frames: self = .frames
        case .library: self = .library
        case .tools: self = .tools
        case .mannequin: self = .mannequin
        case .draw: self = .draw
        case .eraser: self = .eraser
        }
    }

    /// The left-side panel this tool opens, if any.
    var panel: LeftTool? {
        switch self {
        case .templates: return .templates
        case .text: return .text
        case .frames: return .frames
        case .tools: return .tools
        case .mannequin: return .mannequin
        case .library, .draw, .eraser, .pages: return nil
        }
    }
}

enum LeftTool: String, CaseIterable, Identifiable {
    case templates = "Templates"
    case text = "Text"
    case frames = "Frames"
    case library = "Library"
    case tools = "Tools"
    case mannequin = "Mannequin"
    case draw = "Draw"
    case eraser = "Eraser"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .templates: return "rectangle.split.2x2"
        case .text: return "textformat"
        case .frames: return "photo.artframe"
        case .library: return "photo.on.rectangle.angled"
        case .tools: return "lasso"
        case .mannequin: return "figure.stand.dress"
        case .draw: return "pencil.tip.crop.circle"
        case .eraser: return "eraser"
        }
    }

    func isAvailable(on kind: PageKind) -> Bool {
        switch self {
        case .templates: return kind == .moodboard
        case .tools, .mannequin: return kind == .sketch
        default: return true
        }
    }
}

/// Images offered in the Elements panel (from the Figma assets).
enum ElementLibrary {
    static let assets: [String] = [
        "sample_fashion_basics", "sample_architectural_study", "sample_fabric_texture",
        "sketch_ruffle_blouse", "insp_ruffle_cuff", "element_ruffle_cuff", "insp_linen_drape",
        "insp_folded_linen", "insp_crewel_embroidery", "insp_squiggle_print", "insp_abstract_print",
        "insp_curved_facade", "insp_marble_jali", "insp_teddy_jacket", "insp_tech_pack_shirt",
        "insp_editorial_sketch", "insp_tree", "project_tulle_gown", "project_lilac_bloom",
        "project_lavender_textile", "project_heritage_drape", "project_sage_garden",
        "project_magnolia_evening", "cover_moodboard", "cover_collection"
    ].map { "asset:" + $0 }

    struct Swatch: Hashable {
        let name: String
        let hex: String
    }

    static let palette: [Swatch] = [
        Swatch(name: "Pale Mauve", hex: "D5B3C4"), Swatch(name: "Dusty Mauve", hex: "C29CAF"),
        Swatch(name: "Muted Mauve", hex: "A982A0"), Swatch(name: "Soft Plum", hex: "906887"),
        Swatch(name: "Mauve Plum", hex: "794B78"), Swatch(name: "Deep Plum", hex: "60305F"),
        Swatch(name: "Dark Plum", hex: "481D49"), Swatch(name: "Midnight Plum", hex: "2D102F"),
        Swatch(name: "Card", hex: "F3E8EF"), Swatch(name: "Background", hex: "FAF6F8"),
        Swatch(name: "White", hex: "FFFFFF")
    ]
}

/// Actions a panel can ask the canvas to perform.
struct PanelActions {
    var applyTemplate: (CanvasTemplate) -> Void
    var addImage: (ImageRef) -> Void
    var addText: (String, TextStyleKind, Double) -> Void
    var addArtboard: (CGSize) -> Void
    var addPhotoFrame: (FrameStyle) -> Void
}

struct ToolPanel: View {
    let tool: LeftTool
    var currentColor: String
    var highlightedTemplateID: String?
    let actions: PanelActions
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(tool.rawValue)
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                CloseButton(accessibilityText: "Close \(tool.rawValue)", action: onClose)
            }
            .padding(.horizontal, 20)
            .padding(.top, 22)
            .padding(.bottom, 14)

            ScrollView {
                content
                    .padding(.horizontal, 18)
                    .padding(.bottom, 30)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Theme.softWhite.opacity(0.96))
        .clipShape(UnevenRoundedRectangle(topLeadingRadius: 0, bottomLeadingRadius: 0, bottomTrailingRadius: 24, topTrailingRadius: 24, style: .continuous))
        .shadow(color: Theme.darkPlum.opacity(0.1), radius: 16, x: 6)
    }

    @ViewBuilder
    private var content: some View {
        switch tool {
        case .templates: templates
        case .text: textOptions
        case .frames: frames
        case .library, .tools, .draw, .mannequin, .eraser: EmptyView()
        }
    }

    // MARK: Templates (Moodboard pages only)

    private var templates: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("MOODBOARD TEMPLATES")
                .font(.system(size: 11, weight: .semibold))
                .tracking(1)
                .foregroundStyle(Theme.inkSecondary)
            ForEach(TemplateLibrary.templates(for: .moodboard)) { template in
                Button {
                    actions.applyTemplate(template)
                } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        PageThumbnail(page: CanvasPage(title: template.name, items: template.items))
                            .aspectRatio(1.45, contentMode: .fit)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(highlightedTemplateID == template.id ? Theme.primary : Theme.border,
                                            lineWidth: highlightedTemplateID == template.id ? 3 : 1)
                            )
                            .shadow(color: Theme.darkPlum.opacity(0.08), radius: 6, y: 3)
                        Text(template.name)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Theme.inkSecondary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: Text

    private var textOptions: some View {
        VStack(alignment: .leading, spacing: 12) {
            textButton("Add a heading", font: .system(size: 26, weight: .bold, design: .serif)) {
                actions.addText("Heading", .heading, 96)
            }
            textButton("Add a subheading", font: .system(size: 19, weight: .semibold)) {
                actions.addText("Subheading", .subheading, 48)
            }
            textButton("Add body text", font: .system(size: 15)) {
                actions.addText("Write your notes here", .body, 30)
            }
            Text("STYLES")
                .font(.system(size: 11, weight: .semibold))
                .tracking(1)
                .foregroundStyle(Theme.inkSecondary)
                .padding(.top, 8)
            textButton("MOODBOARD", font: .system(size: 17, weight: .semibold)) {
                actions.addText("MOODBOARD", .spacedCaps, 54)
            }
            textButton("Story", font: .system(size: 24, design: .serif).italic()) {
                actions.addText("Story", .serifItalic, 64)
            }
            textButton("LOOK 01", font: .system(size: 13, weight: .semibold)) {
                actions.addText("LOOK 01", .spacedCaps, 26)
            }
        }
    }

    private func textButton(_ title: String, font: Font, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(font)
                .foregroundStyle(Theme.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func previewItem(kind: BoardItemKind, shape: ShapeKind? = nil, sticker: StickerKind? = nil, frame: FrameStyle? = nil, w: Double, h: Double) -> BoardItem {
        var item = BoardItem(kind: kind, x: 0, y: 0, w: w, h: h)
        item.shape = shape
        item.sticker = sticker
        item.frameStyle = frame
        item.colorHex = kind == .sticker ? stickerColor(sticker) : currentColor
        if kind == .photoFrame { item.image = "asset:sample_fashion_basics" }
        return item
    }

    private func stickerColor(_ sticker: StickerKind?) -> String {
        switch sticker {
        case .washiTape: return "C29CAF"
        case .leafBranch: return "A982A0"
        case .flower: return "D5B3C4"
        default: return currentColor
        }
    }

    // MARK: Frames

    private var frames: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("PAGE FRAMES")
                .font(.system(size: 11, weight: .semibold))
                .tracking(1)
                .foregroundStyle(Theme.inkSecondary)
            HStack(spacing: 10) {
                artboardButton("Landscape", size: CGSize(width: 1600, height: 1100), preview: CGSize(width: 64, height: 44))
                artboardButton("Portrait", size: CGSize(width: 1100, height: 1500), preview: CGSize(width: 40, height: 54))
                artboardButton("Square", size: CGSize(width: 1200, height: 1200), preview: CGSize(width: 48, height: 48))
            }
            Text("Each frame has an Add to Portfolio button.")
                .font(.system(size: 12))
                .foregroundStyle(Theme.inkSecondary)
            Text("PHOTO FRAMES")
                .font(.system(size: 11, weight: .semibold))
                .tracking(1)
                .foregroundStyle(Theme.inkSecondary)
                .padding(.top, 6)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                ForEach(FrameStyle.allCases) { style in
                    Button { actions.addPhotoFrame(style) } label: {
                        VStack(spacing: 8) {
                            BoardItemContent(item: previewItem(kind: .photoFrame, frame: style, w: 80, h: 96))
                                .frame(width: 80, height: 96)
                            Text(style.rawValue).font(.system(size: 11)).foregroundStyle(Theme.inkSecondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(Theme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            Text("Double-tap a photo frame on the canvas to choose its picture.")
                .font(.system(size: 12))
                .foregroundStyle(Theme.inkSecondary)
        }
    }

    private func artboardButton(_ title: String, size: CGSize, preview: CGSize) -> some View {
        Button { actions.addArtboard(size) } label: {
            VStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.white)
                    .frame(width: preview.width, height: preview.height)
                    .shadow(color: Theme.darkPlum.opacity(0.12), radius: 3, y: 2)
                    .frame(height: 58)
                Text(title).font(.system(size: 11)).foregroundStyle(Theme.inkSecondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Canva-style text styling

/// Colours offered for text, highlights and page backgrounds: the theme palette plus design swatches.
enum StyleSwatches {
    static let all: [String] = {
        var seen = Set<String>()
        return (["000000", "FFFFFF"] + ElementLibrary.palette.map(\.hex) + Theme.presetSwatches).filter { seen.insert($0).inserted }
    }()
}

/// Text Color, Text Background (highlight) with padding and corner radius, size and alignment.
/// Every control updates the selected text element live.
struct TextStylePanel: View {
    let item: BoardItem
    /// Applies a change to the selected text element.
    let apply: ((inout BoardItem) -> Void) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Text")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(Theme.ink)

                section("Font") {
                    // Family: New York (serif), SF Pro (sans), SF Mono – each shown in its own face.
                    HStack(spacing: 6) {
                        ForEach(TextFontDesign.allCases) { design in
                            let on = item.effectiveDesign == design
                            Button { apply { $0.fontDesign = design } } label: {
                                Text(design.rawValue)
                                    .font(.system(size: 13, weight: .semibold, design: design.fontDesign))
                                    .foregroundStyle(on ? Theme.softWhite : Theme.ink)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 34)
                                    .background(on ? Theme.primary : Theme.card, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(design.rawValue) font")
                            .accessibilityAddTraits(on ? .isSelected : [])
                        }
                    }
                    // Weight & style.
                    HStack(spacing: 8) {
                        styleToggle("bold", label: "Bold", on: item.effectiveBold) { $0.fontBold = !$0.effectiveBold }
                        styleToggle("italic", label: "Italic", on: item.effectiveItalic) { $0.fontItalic = !$0.effectiveItalic }
                        styleToggle("underline", label: "Underline", on: item.effectiveUnderline) { $0.fontUnderline = !$0.effectiveUnderline }
                        Spacer(minLength: 0)
                    }
                }

                section("Text Color") {
                    swatchGrid(selected: item.colorHex, includesNone: false) { hex in
                        apply { $0.colorHex = hex ?? $0.colorHex }
                    }
                    ColorPicker("", selection: Binding(
                        get: { Color(hex: item.colorHex) },
                        set: { color in apply { $0.colorHex = color.hexString } }
                    ), supportsOpacity: false)
                    .labelsHidden()
                    .accessibilityLabel("Custom colour")
                }

                section("Pill Highlight") {
                    swatchGrid(selected: item.textBackgroundHex, includesNone: true) { hex in
                        apply { item in
                            item.textBackgroundHex = hex
                            if hex != nil && item.textPadding == nil { item.textPadding = 14 }
                            if hex != nil && item.textCornerRadius == nil { item.textCornerRadius = 10 }
                        }
                    }
                    ColorPicker("", selection: Binding(
                        get: { Color(hex: item.textBackgroundHex ?? "FFFFFF") },
                        set: { color in apply { item in
                            item.textBackgroundHex = color.hexString
                            if item.textPadding == nil { item.textPadding = 14 }
                            if item.textCornerRadius == nil { item.textCornerRadius = 10 }
                        } }
                    ), supportsOpacity: false)
                    .labelsHidden()
                    .accessibilityLabel("Custom highlight")
                    if item.textBackgroundHex != nil {
                        slider("Padding", value: item.textPadding ?? 0, range: 0...80) { v in apply { $0.textPadding = v } }
                        slider("Corner radius", value: item.textCornerRadius ?? 0, range: 0...60) { v in apply { $0.textCornerRadius = v } }
                    }
                }

                section("Size") {
                    HStack(spacing: 12) {
                        stepButton("minus") { resize(to: item.fontSize - 2) }
                        Text("\(Int(item.fontSize.rounded())) pt")
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .foregroundStyle(Theme.ink)
                            .frame(minWidth: 56)
                        stepButton("plus") { resize(to: item.fontSize + 2) }
                    }
                    Slider(value: Binding(get: { item.fontSize }, set: { resize(to: $0) }), in: 12...240)
                }

                section("Alignment") {
                    Picker("Alignment", selection: Binding(
                        get: { item.textAlign ?? .leading },
                        set: { value in apply { $0.textAlign = value } }
                    )) {
                        ForEach(TextAlignKind.allCases) { kind in
                            Image(systemName: kind.icon).accessibilityLabel(kind.rawValue).tag(kind)
                        }
                    }
                    .pickerStyle(.segmented)
                }
            }
            .padding(20)
        }
        .frame(width: 320)
        .frame(maxHeight: 560)
        .background(Theme.softWhite)
        .tint(Theme.primary)
    }

    /// Changing the size also grows / shrinks the text box, so the new size actually shows
    /// (the text no longer gets squeezed back down to fit the old box).
    private func resize(to newSize: Double) {
        let size = min(240, max(12, newSize.rounded()))
        apply { item in
            let ratio = size / max(item.fontSize, 1)
            item.fontSize = size
            item.w = max(40, item.w * ratio)
            item.h = max(20, item.h * ratio)
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.inkSecondary)
            content()
        }
    }

    private func swatchGrid(selected: String?, includesNone: Bool, pick: @escaping (String?) -> Void) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(30), spacing: 8), count: 7), alignment: .leading, spacing: 8) {
            if includesNone {
                Button { pick(nil) } label: {
                    Circle()
                        .stroke(Theme.border, lineWidth: 1.5)
                        .overlay(Rectangle().fill(Color.red.opacity(0.7)).frame(width: 1.5).rotationEffect(.degrees(45)))
                        .frame(width: 28, height: 28)
                        .overlay(Circle().stroke(selected == nil ? Theme.primary : Color.clear, lineWidth: 2.5).padding(-3))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("No background")
            }
            ForEach(StyleSwatches.all, id: \.self) { hex in
                Button { pick(hex) } label: {
                    SwatchDot(hex: hex, size: 28)
                        .overlay(Circle().stroke(selected?.uppercased() == hex ? Theme.primary : Color.clear, lineWidth: 2.5).padding(-3))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Colour \(hex)")
            }
        }
    }

    private func slider(_ title: String, value: Double, range: ClosedRange<Double>, set: @escaping (Double) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(title) \(Int(value.rounded()))")
                .font(.system(size: 13))
                .foregroundStyle(Theme.inkSecondary)
            Slider(value: Binding(get: { value }, set: { set($0.rounded()) }), in: range)
        }
    }

    private func styleToggle(_ icon: String, label: String, on: Bool, change: @escaping (inout BoardItem) -> Void) -> some View {
        Button { apply(change) } label: {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(on ? Theme.softWhite : Theme.ink)
                .frame(width: 40, height: 34)
                .background(on ? Theme.primary : Theme.card, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func stepButton(_ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.ink)
                .frame(width: 36, height: 32)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Page / screen background

/// Background colour and a subtle paper texture for the current slide (applied across the whole frame).
struct PageBackgroundPanel: View {
    let colorHex: String
    let paper: PaperTexture
    let onColor: (String) -> Void
    let onPaper: (PaperTexture) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Page Background")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(Theme.ink)

            VStack(alignment: .leading, spacing: 10) {
                Text("Colour")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.inkSecondary)
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(30), spacing: 8), count: 7), alignment: .leading, spacing: 8) {
                    ForEach(StyleSwatches.all, id: \.self) { hex in
                        Button { onColor(hex) } label: {
                            SwatchDot(hex: hex, size: 28)
                                .overlay(Circle().stroke(colorHex.uppercased() == hex ? Theme.primary : Color.clear, lineWidth: 2.5).padding(-3))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Background \(hex)")
                    }
                }
                ColorPicker("", selection: Binding(
                    get: { Color(hex: colorHex) },
                    set: { onColor($0.hexString) }
                ), supportsOpacity: false)
                .labelsHidden()
                .accessibilityLabel("Custom colour")
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("Paper")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.inkSecondary)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 82), spacing: 10)], spacing: 10) {
                    ForEach(PaperTexture.allCases) { texture in
                        Button { onPaper(texture) } label: {
                            VStack(spacing: 6) {
                                ZStack {
                                    Color(hex: colorHex)
                                    PaperTextureView(texture: texture)
                                }
                                .frame(height: 52)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .stroke(paper == texture ? Theme.primary : Theme.border, lineWidth: paper == texture ? 2.5 : 1))
                                Text(texture.rawValue)
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(paper == texture ? Theme.primary : Theme.inkSecondary)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(20)
        .frame(width: 320)
        .background(Theme.softWhite)
        .tint(Theme.primary)
    }
}
