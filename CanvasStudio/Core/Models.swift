import Foundation
import CoreGraphics

/// "asset:<name>" for images in Assets.xcassets, "file:<filename>" for user images.
typealias ImageRef = String

// MARK: - Project

enum ProjectCategory: String, Codable, CaseIterable, Identifiable {
    case collection = "Collection"
    case garment = "Garment Design"
    case textile = "Textile & Pattern"
    case moodboardStudy = "Moodboard Study"

    var id: String { rawValue }

    var defaultCover: ImageRef {
        switch self {
        case .collection: return "asset:sample_fashion_basics"
        case .garment: return "asset:sketch_ruffle_blouse"
        case .textile: return "asset:sample_fabric_texture"
        case .moodboardStudy: return "asset:sample_architectural_study"
        }
    }

    var icon: String {
        switch self {
        case .collection: return "square.stack.3d.up"
        case .garment: return "tshirt"
        case .textile: return "square.grid.3x3.fill"
        case .moodboardStudy: return "rectangle.3.group"
        }
    }
}

/// A design project. Each page is its own infinite canvas.
struct CanvasProject: Codable, Identifiable, Hashable {
    var id = UUID()
    var title: String
    var summary: String = ""
    var category: ProjectCategory = .collection
    var cover: ImageRef? = nil
    var pages: [CanvasPage] = []
    var createdAt = Date()
    var updatedAt = Date()

    /// Inspiration items linked to this project from the Inspiration tab ("Add to Project").
    var linkedInspirationIDs: [UUID]? = nil

    /// True when the cover was picked with Edit Cover (a preset or upload). Otherwise the cover is a
    /// live snapshot of the last slide worked on. Optional so older saves load.
    var coverIsCustom: Bool? = nil

    var coverImage: ImageRef { cover ?? category.defaultCover }

    /// Same name the Inspiration module uses for linked inspiration.
    var inspirationIDs: [UUID] {
        get { linkedInspirationIDs ?? [] }
        set { linkedInspirationIDs = newValue.isEmpty ? nil : newValue }
    }

    static let placeholder = CanvasProject(title: "Project")
}

enum PageKind: String, Codable, CaseIterable, Identifiable {
    case blank = "Blank Page"
    case title = "Title Page"
    case moodboard = "Moodboard"
    case sketch = "Sketch"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .blank: return "square"
        case .title: return "textformat"
        case .moodboard: return "photo"
        case .sketch: return "figure.stand.dress"
        }
    }

    var defaultTitle: String {
        switch self {
        case .blank: return "Page"
        case .title: return "Story"
        case .moodboard: return "Moodboard"
        case .sketch: return "Sketch"
        }
    }

    /// Name in the + Add Page menu and the type label written on Story / Moodboard / Sketch pages.
    var addMenuName: String {
        switch self {
        case .title: return "Story"
        case .moodboard: return "Moodboard"
        case .sketch: return "Sketch"
        case .blank: return "Blank"
        }
    }

    /// + Add Page menu: Moodboard, Sketch, Blank (Story is not offered).
    static let addMenuOrder: [PageKind] = [.moodboard, .sketch, .blank]

    /// Name shown in the Create New Canvas sheet's Canvas Type choice.
    var canvasTypeName: String {
        switch self {
        case .title: return "Story"
        case .moodboard: return "Moodboard"
        case .sketch: return "Sketch"
        case .blank: return "Canvas"
        }
    }

    /// Canvas Type order in the Create New Canvas sheet: Story / Moodboard / Sketch / Canvas.
    static let canvasTypes: [PageKind] = [.title, .moodboard, .sketch, .blank]

    /// Example title shown in the Page Title field.
    var titlePlaceholder: String {
        switch self {
        case .title: return "e.g. Look 01 — Draped Collar Study"
        case .moodboard: return "e.g. Moodboard — Lilac Dusk"
        case .sketch: return "e.g. Sketch — Bias-cut Slip Dress"
        case .blank: return "e.g. Fabric Notes"
        }
    }
}

/// Text alignment inside a text box.
enum TextAlignKind: String, Codable, CaseIterable, Identifiable {
    case leading = "Left"
    case center = "Centre"
    case trailing = "Right"
    var id: String { rawValue }

    var icon: String {
        switch self {
        case .leading: return "text.alignleft"
        case .center: return "text.aligncenter"
        case .trailing: return "text.alignright"
        }
    }
}

/// Subtle paper finish for a slide background.
enum PaperTexture: String, Codable, CaseIterable, Identifiable {
    case none = "None"
    case dots = "Dot Grid"
    case grid = "Grid"
    case lined = "Lined"
    case grain = "Grain"
    var id: String { rawValue }
}

enum BoardBackground: String, Codable, CaseIterable, Identifiable {
    case dots = "Dots"
    case grid = "Grid"
    case plain = "Plain"
    var id: String { rawValue }

    var icon: String {
        switch self {
        case .dots: return "circle.grid.3x3"
        case .grid: return "grid"
        case .plain: return "square"
        }
    }
}

/// Legacy page layer (CanvasStudio 2). Kept only so older saves load; `normalizeLayers()`
/// turns every layer's strokes and objects into independent elements.
struct CanvasLayer: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    /// PencilKit strokes in board coordinates.
    var drawing: Data = Data()
    var isVisible = true
    var opacity: Double = 1
    var isLocked = false
}

struct CanvasPage: Codable, Identifiable, Hashable {
    var id = UUID()
    var title: String
    var kind: PageKind = .blank
    /// Every element on the page. Each one is its own layer; `z` is the stacking order.
    var items: [BoardItem] = []
    /// Legacy single drawing (turned into stroke elements by `normalizeLayers`).
    var drawing: Data = Data()
    var background: BoardBackground = .dots
    var layers: [CanvasLayer] = []
    /// Board x of the symmetry (mirror) line; nil = centre of the first frame.
    var symmetryX: Double? = nil
    /// Page (slide) background colour and paper texture. Also written to the page's frames;
    /// used as the backdrop on pages without a frame. nil = default.
    var backgroundHex: String? = nil
    var paper: PaperTexture? = nil

    var hasDrawing: Bool {
        !drawing.isEmpty || layers.contains { !$0.drawing.isEmpty } || items.contains { $0.kind == .stroke }
    }

    /// Elements from bottom to top.
    var elementsBottomUp: [BoardItem] { items.sorted { $0.z < $1.z } }

    /// True when the page only holds its frame, title text and divider line (a fresh page).
    var isEmpty: Bool {
        guard !hasDrawing else { return false }
        return !items.contains { item in
            switch item.kind {
            case .artboard, .text: return false
            case .shape: return item.shape != .line
            default: return true
            }
        }
    }

    /// Bounding box of everything on the page (or the default work area when empty).
    var contentBounds: CGRect {
        guard let first = items.first else {
            return CGRect(x: Board.center.x - 800, y: Board.center.y - 550, width: 1600, height: 1100)
        }
        return items.dropFirst().reduce(first.frame) { $0.union($1.frame) }
    }
}

/// Infinite board: a very large coordinate space; content starts around the centre.
enum Board {
    static let size = CGSize(width: 40000, height: 40000)
    static let center = CGPoint(x: 20000, y: 20000)
    /// Default artboard used by templates and new pages.
    static let artboard = CGRect(x: 20000 - 800, y: 20000 - 550, width: 1600, height: 1100)
}

// MARK: - Board items

enum BoardItemKind: String, Codable {
    case artboard, image, text, shape, sticker, swatch, photoFrame
    /// A drawn pen / pencil stroke (its own element and layer).
    case stroke
}

enum TextStyleKind: String, Codable, CaseIterable, Identifiable {
    case heading = "Heading"
    case subheading = "Subheading"
    case body = "Body"
    case spacedCaps = "Spaced Caps"
    case serifItalic = "Script"
    var id: String { rawValue }
}

/// Font family in the Text panel: New York (serif), SF Pro (sans), SF Mono.
enum TextFontDesign: String, Codable, CaseIterable, Identifiable {
    case serif = "New York"
    case sans = "SF Pro"
    case mono = "SF Mono"
    var id: String { rawValue }
}

extension TextStyleKind {
    var defaultDesign: TextFontDesign {
        switch self {
        case .heading, .serifItalic: return .serif
        default: return .sans
        }
    }
    var defaultBold: Bool { self == .heading }
    var defaultItalic: Bool { self == .serifItalic }
}

enum ShapeKind: String, Codable, CaseIterable, Identifiable {
    case rectangle = "Rectangle"
    case roundedRect = "Rounded"
    case circle = "Circle"
    case triangle = "Triangle"
    case star = "Star"
    case arch = "Arch"
    case line = "Line"
    var id: String { rawValue }
}

enum StickerKind: String, Codable, CaseIterable, Identifiable {
    case washiTape = "Washi Tape"
    case washiPlum = "Plum Tape"
    case leafBranch = "Leaf Branch"
    case flower = "Flower"
    case heart = "Heart"
    case sparkle = "Sparkle"
    case star = "Star"
    case paperclip = "Paperclip"
    case pin = "Pin"
    case tag = "Tag"
    case scissors = "Scissors"
    case needle = "Needle"
    var id: String { rawValue }

    /// SF Symbol for symbol-based stickers (custom-drawn ones return nil).
    var symbol: String? {
        switch self {
        case .heart: return "heart.fill"
        case .sparkle: return "sparkles"
        case .star: return "star.fill"
        case .paperclip: return "paperclip"
        case .pin: return "pin.fill"
        case .tag: return "tag.fill"
        case .scissors: return "scissors"
        case .needle: return "line.diagonal"
        default: return nil
        }
    }
}

enum FrameStyle: String, Codable, CaseIterable, Identifiable {
    case polaroid = "Polaroid"
    case paper = "Paper"
    case circle = "Circle"
    case arch = "Arch"
    case scallop = "Scallop"
    var id: String { rawValue }
}

/// One object on a page. Position is the centre, in board points.
struct BoardItem: Codable, Identifiable, Hashable {
    var id = UUID()
    var kind: BoardItemKind
    var x: Double
    var y: Double
    var w: Double
    var h: Double
    var rotation: Double = 0
    var z: Int = 0
    var image: ImageRef? = nil
    var text: String = ""
    var textStyle: TextStyleKind = .body
    var colorHex: String = "2D102F"
    var fontSize: Double = 36
    var shape: ShapeKind? = nil
    var sticker: StickerKind? = nil
    var frameStyle: FrameStyle? = nil
    var layerID: UUID? = nil
    /// Locked objects can't be moved or resized (they can still be erased).
    var isLocked = false
    var flipX = false
    var flipY = false
    /// The picture before any erasing, so it can be restored.
    var originalImage: ImageRef? = nil
    /// Picture adjustments from the picture editor (nil = unchanged). Optional so older saves still load.
    var opacity: Double? = nil
    var brightness: Double? = nil
    var contrast: Double? = nil
    var saturation: Double? = nil
    /// Stroke elements: PencilKit strokes in local coordinates (0…baseW × 0…baseH).
    var drawing: Data? = nil
    var baseW: Double? = nil
    var baseH: Double? = nil
    /// Hidden in the Layers panel (eye off).
    var isHidden: Bool? = nil
    /// Mannequin elements: body type key and view, so they can be switched on the canvas.
    var mannequinType: String? = nil
    var mannequinView: String? = nil
    /// Lineage when placed from the Library panel: the Inspiration reference it came from,
    /// and the extracted element (cutout), if any.
    var sourceReferenceID: UUID? = nil
    var sourceElementID: UUID? = nil
    /// Canva-style text styling. All optional (nil = the old look), so older saves load unchanged.
    var textBackgroundHex: String? = nil
    var textCornerRadius: Double? = nil
    var textPadding: Double? = nil
    var textAlign: TextAlignKind? = nil
    /// Text panel font controls. nil = the text style's own look, so older saves load unchanged.
    var fontDesign: TextFontDesign? = nil
    var fontBold: Bool? = nil
    var fontItalic: Bool? = nil
    var fontUnderline: Bool? = nil
    /// Frames (slides): paper texture over the background colour.
    var paper: PaperTexture? = nil

    var frame: CGRect { CGRect(x: x - w / 2, y: y - h / 2, width: w, height: h) }

    var keepsAspect: Bool {
        switch kind {
        case .image, .sticker, .photoFrame, .stroke: return true
        default: return false
        }
    }

    var hidden: Bool { isHidden ?? false }

    /// Effective font settings (Text panel choice, else the text style's default).
    var effectiveDesign: TextFontDesign { fontDesign ?? textStyle.defaultDesign }
    var effectiveBold: Bool { fontBold ?? textStyle.defaultBold }
    var effectiveItalic: Bool { fontItalic ?? textStyle.defaultItalic }
    var effectiveUnderline: Bool { fontUnderline ?? false }
    var hasCustomFont: Bool { fontDesign != nil || fontBold != nil || fontItalic != nil || fontUnderline != nil }

    /// Any angle in degrees mapped to −180…+180 (the rotation handle and slider range).
    static func signedAngle(_ degrees: Double) -> Double {
        var a = degrees.truncatingRemainder(dividingBy: 360)
        if a > 180 { a -= 360 }
        if a <= -180 { a += 360 }
        return a
    }

    /// Name shown in the Layers panel.
    var displayName: String {
        switch kind {
        case .artboard: return "Frame"
        case .image:
            if mannequinType != nil { return "Mannequin" }
            return image?.hasPrefix("asset:flat_") == true ? "Garment" : "Photo"
        case .text:
            let line = text.split(separator: "\n").first.map(String.init) ?? ""
            return line.isEmpty ? "Text" : "Text · " + String(line.prefix(18))
        case .shape: return (shape?.rawValue ?? "Shape")
        case .sticker: return sticker?.rawValue ?? "Sticker"
        case .swatch: return "Swatch"
        case .photoFrame: return "Photo Frame"
        case .stroke: return "Stroke"
        }
    }

    var symbolName: String {
        switch kind {
        case .artboard: return "rectangle"
        case .image: return mannequinType != nil ? "figure.stand" : "photo"
        case .text: return "textformat"
        case .shape: return "circle.square"
        case .sticker: return "face.smiling"
        case .swatch: return "paintpalette"
        case .photoFrame: return "photo.artframe"
        case .stroke: return "scribble"
        }
    }
}

// MARK: - Portfolio

enum PortfolioTemplate: String, Codable, CaseIterable, Identifiable {
    case editorial = "Editorial"
    case process = "Design Process"
    case collection = "Collection"
    case sketchbook = "Sketchbook"

    var id: String { rawValue }

    var preview: ImageRef {
        switch self {
        case .editorial: return "asset:portfolio_cover_editorial"
        case .process: return "asset:portfolio_cover_process"
        case .collection: return "asset:portfolio_cover_collection"
        case .sketchbook: return "asset:portfolio_cover_sketchbook"
        }
    }
}

struct PortfolioEntry: Codable, Identifiable, Hashable {
    var id = UUID()
    var pageTitle: String
    var note: String = ""
    var image: ImageRef
    var projectTitle: String = ""
    var createdAt = Date()
}

struct Portfolio: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var template: PortfolioTemplate = .editorial
    var entries: [PortfolioEntry] = []
    var createdAt = Date()
    var updatedAt = Date()
}

// MARK: - App data

/// Everything the app saves, in one file: Studio projects and portfolios, and the Inspiration tab's
/// references and extracted elements. Both tabs read and write this same live store.
struct StudioData: Codable {
    var projects: [CanvasProject] = []
    /// The old on-slide page-name headers have been removed from saved pages.
    var pageHeadersRemoved = false
    /// The complete-flow sample project (Inspiration → Moodboard → Element → Sketch) has been added once.
    var flowSampleAdded = false
    var portfolios: [Portfolio] = []
    var uploads: [ImageRef] = []
    /// Reference images added from the canvas References panel (shared by all projects).
    /// The panel also lists every Inspiration image.
    var references: [ImageRef] = []
    var pencilOnly = false
    var haptics = true

    // Inspiration module (from FashionAtelier-Fixed 3)
    var inspirations: [InspirationItem] = []
    var elements: [DesignElement] = []
    var profile = UserProfile()
    var hasOnboarded = true
    var autosave = true
    var showGrid = false
    var defaultTemplate: PortfolioTemplate = .editorial

    /// The Inspiration module's preferences, mapped onto the shared settings.
    var preferences: Preferences {
        get { Preferences(autosave: autosave, showGrid: showGrid, pencilOnly: pencilOnly, haptics: haptics, defaultTemplate: defaultTemplate) }
        set {
            autosave = newValue.autosave
            showGrid = newValue.showGrid
            pencilOnly = newValue.pencilOnly
            haptics = newValue.haptics
            defaultTemplate = newValue.defaultTemplate
        }
    }
}

extension StudioData {
    /// Tolerant decoding: saves made before the merge (no Inspiration keys) still open,
    /// and get the Inspiration sample content.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        projects = try c.decodeIfPresent([CanvasProject].self, forKey: .projects) ?? []
        pageHeadersRemoved = try c.decodeIfPresent(Bool.self, forKey: .pageHeadersRemoved) ?? false
        flowSampleAdded = try c.decodeIfPresent(Bool.self, forKey: .flowSampleAdded) ?? false
        portfolios = try c.decodeIfPresent([Portfolio].self, forKey: .portfolios) ?? []
        uploads = try c.decodeIfPresent([ImageRef].self, forKey: .uploads) ?? []
        references = try c.decodeIfPresent([ImageRef].self, forKey: .references) ?? []
        pencilOnly = try c.decodeIfPresent(Bool.self, forKey: .pencilOnly) ?? false
        haptics = try c.decodeIfPresent(Bool.self, forKey: .haptics) ?? true
        if let saved = try c.decodeIfPresent([InspirationItem].self, forKey: .inspirations) {
            inspirations = saved
            elements = try c.decodeIfPresent([DesignElement].self, forKey: .elements) ?? []
        } else {
            let samples = InspirationSamples.make()
            inspirations = samples.inspirations
            elements = samples.elements
        }
        profile = try c.decodeIfPresent(UserProfile.self, forKey: .profile) ?? UserProfile()
        hasOnboarded = try c.decodeIfPresent(Bool.self, forKey: .hasOnboarded) ?? true
        autosave = try c.decodeIfPresent(Bool.self, forKey: .autosave) ?? true
        showGrid = try c.decodeIfPresent(Bool.self, forKey: .showGrid) ?? false
        defaultTemplate = try c.decodeIfPresent(PortfolioTemplate.self, forKey: .defaultTemplate) ?? .editorial
    }
}

// MARK: - Page names (named in the page strip only; nothing is written on the slide)

extension CanvasPage {
    mutating func rename(to name: String) {
        title = name
    }

    /// Removes the page-name header older versions put on new slides: the large spaced-caps label at
    /// the top of the frame plus its rule, and on Story pages the project-title heading, the "Story"
    /// line and its rule. Matches only those starter items.
    mutating func removeStarterHeader(projectTitle: String) {
        guard let frame = items.filter({ $0.kind == .artboard }).min(by: { $0.z < $1.z })?.frame else { return }
        var remove = Set<UUID>()
        for item in items where item.kind == .text {
            let top = item.frame.midY - frame.minY
            let isHeaderLabel = item.textStyle == .spacedCaps && item.fontSize >= 40 && top >= 0 && top <= 220
            let isStoryTitle = kind == .title && item.textStyle == .heading && item.fontSize >= 100
                && item.text.trimmingCharacters(in: .whitespacesAndNewlines) == projectTitle.trimmingCharacters(in: .whitespacesAndNewlines)
            let isStorySubtitle = kind == .title && item.textStyle == .serifItalic && item.fontSize == 54
                && (item.text == "Story" || item.text == title)
            if isHeaderLabel || isStoryTitle || isStorySubtitle {
                remove.insert(item.id)
                for rule in items where rule.kind == .shape && rule.shape == .line && rule.h <= 6 && rule.w >= 250 && rule.w <= 320 {
                    if abs(rule.y - item.y) <= 90 || (isStorySubtitle && rule.y > item.y && rule.y - item.y <= 120) {
                        remove.insert(rule.id)
                    }
                }
            }
        }
        if !remove.isEmpty { items.removeAll { remove.contains($0.id) } }
    }
}
