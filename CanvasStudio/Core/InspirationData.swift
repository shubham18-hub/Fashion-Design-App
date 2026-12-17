import SwiftUI
import UIKit

// Inspiration module data, ported from FashionAtelier-Fixed 3 (Core/Models.swift and Core/AppStore.swift).
// The models and router are unchanged. The store functions now live on CanvasStudio's StudioStore,
// so the Inspiration tab and the Studio canvas share one live store and one Images folder.

/// The Inspiration views refer to the store as `AppStore`; in the merged app that is CanvasStudio's store.
typealias AppStore = StudioStore

// MARK: - Inspiration models

enum InspirationCategory: String, Codable, CaseIterable, Identifiable {
    case fabric = "Fabric"
    case colour = "Colour"
    case silhouette = "Silhouette"
    case detail = "Detail"
    case texture = "Texture"
    case print = "Print"
    var id: String { rawValue }
}

struct InspirationItem: Codable, Identifiable, Hashable {
    var id = UUID()
    var title: String
    var image: ImageRef
    var category: InspirationCategory = .detail
    var notes: String = ""
    var tags: [String] = []
    var source: String = "Photos"
    var addedAt = Date()
    /// Last edit (title, notes, tags…). Optional so older saves load; nil = never edited.
    var modifiedAt: Date? = nil

    var lastModified: Date { modifiedAt ?? addedAt }
}

struct DesignElement: Codable, Identifiable, Hashable {
    /// True for cutouts made in the extraction flow with a transparent background (Trace or
    /// Remove Background). Those are saved as PNG; plain rectangular crops are saved as JPEG.
    var isTransparentCutout: Bool {
        image.lowercased().hasSuffix(".png") || image.hasPrefix("asset:element_")
    }

    var id = UUID()
    var name: String
    var image: ImageRef
    var sourceInspirationID: UUID? = nil
    var sourceReferenceID: UUID? = nil
    var sourceImage: ImageRef? = nil
    var notes: String = ""
    var tags: [String] = []
    var category: InspirationCategory = .detail
    var projectID: UUID? = nil
    var createdAt = Date()
    /// Last edit. Optional so older saves load; nil = never edited.
    var modifiedAt: Date? = nil

    var lastModified: Date { modifiedAt ?? createdAt }
}

// MARK: - Settings

struct UserProfile: Codable, Hashable {
    var name: String = "Designer"
    var role: String = "Fashion Design Student"
    var school: String = ""
    var email: String = ""

    var initials: String {
        let parts = name.split(separator: " ").prefix(2)
        let letters = parts.compactMap { $0.first }.map { String($0) }.joined()
        return letters.isEmpty ? "D" : letters.uppercased()
    }
}

struct Preferences: Codable, Hashable {
    var autosave = true
    var showGrid = false
    var pencilOnly = false
    var haptics = true
    var defaultTemplate: PortfolioTemplate = .editorial
}

// MARK: - Navigation

enum AppSection: String, CaseIterable, Identifiable {
    case studio = "Studio"
    case inspiration = "Inspiration"
    case canvases = "Canvases"
    case portfolio = "Portfolio"
    case settings = "Settings"

    var id: String { rawValue }

    /// The three top-level destinations: Studio | Inspiration | Portfolio.
    static let tabs: [AppSection] = [.studio, .inspiration, .portfolio]

    var icon: String {
        switch self {
        case .studio: return "square.grid.2x2"
        case .inspiration: return "lightbulb"
        case .canvases: return "scribble.variable"
        case .portfolio: return "book.closed"
        case .settings: return "gearshape"
        }
    }
}

enum InspirationImportSource: String, CaseIterable, Identifiable {
    case photos = "Photo Library"
    case camera = "Camera"
    case files = "Files"
    var id: String { rawValue }

    var icon: String {
        switch self {
        case .photos: return "photo.on.rectangle"
        case .files: return "folder"
        case .camera: return "camera"
        }
    }
}

/// Screen actions sent to their owning workspace.
enum NavAction: Equatable {
    case newProject
    case addInspiration(InspirationImportSource)
    case newCanvas
    case newPortfolio
    case openSettings
}

/// Tracks the selected tab, the project to open and pending screen actions.
final class AppRouter: ObservableObject {
    @Published var section: AppSection = .studio
    @Published var openProjectID: UUID?
    @Published var openCanvasID: UUID?
    @Published var pendingAction: NavAction?
    @Published var portfolioRequest: UUID? = nil
    @Published var portfolioRequestPending = false

    private let spring = Animation.spring(response: 0.42, dampingFraction: 0.86)

    func select(_ newSection: AppSection) {
        withAnimation(spring) {
            openProjectID = nil
            section = newSection
        }
    }

    /// Switches to Studio and opens the project's canvas (Studio watches `openProjectID`).
    func openProject(_ id: UUID) {
        withAnimation(spring) {
            openCanvasID = nil
            section = .studio
            openProjectID = id
        }
    }

    func closeProject() {
        withAnimation(spring) { openProjectID = nil }
    }

    func openCanvas(_ id: UUID) {
        withAnimation(spring) { openCanvasID = id }
    }

    func closeCanvas() {
        withAnimation(spring) { openCanvasID = nil }
    }

    func createPortfolio(from projectID: UUID) {
        portfolioRequest = projectID
        portfolioRequestPending = true
        withAnimation(spring) {
            openCanvasID = nil
            openProjectID = nil
            section = .portfolio
        }
    }

    func trigger(_ action: NavAction) {
        pendingAction = action
    }
}

// MARK: - Store: Inspiration & Elements (shared with the Studio canvas)

extension StudioStore {
    var prefs: Preferences { data.preferences }

    @discardableResult
    func createProject(title: String, category: ProjectCategory) -> CanvasProject {
        createProject(title: title, summary: "", category: category, cover: nil)
    }

    func elements(for projectID: UUID) -> [DesignElement] {
        data.elements.filter { $0.projectID == projectID }
    }

    func linkedInspirations(for project: CanvasProject) -> [InspirationItem] {
        project.inspirationIDs.compactMap { id in data.inspirations.first { $0.id == id } }
    }

    func link(inspirationID: UUID, to projectID: UUID) {
        updateProject(projectID) { project in
            if !project.inspirationIDs.contains(inspirationID) {
                project.inspirationIDs.append(inspirationID)
            }
        }
    }

    @discardableResult
    func addInspiration(image: UIImage, title: String, category: InspirationCategory, notes: String = "", tags: [String] = [], source: String) -> InspirationItem? {
        guard let ref = ImageStore.save(image) else { return nil }
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        var item = InspirationItem(title: trimmed.isEmpty ? "Inspiration \(data.inspirations.count + 1)" : trimmed, image: ref)
        item.category = category
        item.notes = notes
        item.tags = tags
        item.source = source
        data.inspirations.insert(item, at: 0)
        return item
    }

    func inspiration(_ id: UUID?) -> InspirationItem? {
        guard let id = id else { return nil }
        return data.inspirations.first { $0.id == id }
    }

    func updateInspiration(_ id: UUID, _ change: (inout InspirationItem) -> Void) {
        guard let index = data.inspirations.firstIndex(where: { $0.id == id }) else { return }
        change(&data.inspirations[index])
        data.inspirations[index].modifiedAt = Date()
    }

    func deleteInspiration(_ id: UUID) {
        var copy = data
        if let item = copy.inspirations.first(where: { $0.id == id }), !copy.references.contains(item.image) {
            ImageStore.deleteFile(item.image)
        }
        copy.inspirations.removeAll { $0.id == id }
        for index in copy.projects.indices {
            copy.projects[index].inspirationIDs.removeAll { $0 == id }
        }
        data = copy
    }

    func element(_ id: UUID?) -> DesignElement? {
        guard let id = id else { return nil }
        return data.elements.first { $0.id == id }
    }

    func addElement(_ element: DesignElement) {
        data.elements.insert(element, at: 0)
    }

    func updateElement(_ id: UUID, _ change: (inout DesignElement) -> Void) {
        guard let index = data.elements.firstIndex(where: { $0.id == id }) else { return }
        change(&data.elements[index])
        data.elements[index].modifiedAt = Date()
    }

    func deleteElement(_ id: UUID) {
        data.elements.removeAll { $0.id == id }
    }

    /// Settings → Reset Sample Content: Studio and Inspiration sample content, keeping the profile.
    func resetSampleData() {
        ImageStore.removeAllUserImages()
        var fresh = StudioStore.sampleData()
        fresh.hasOnboarded = true
        fresh.profile = data.profile
        data = fresh
    }

    // MARK: Canvas Library panel

    /// References panel: every Inspiration image (newest first), then references added on the canvas.
    /// What the Studio Elements panel shows: only extracted cutouts with transparent backgrounds,
    /// newest first (no raw inspiration photos, no built-in pictures).
    var extractedCutouts: [DesignElement] {
        data.elements.filter(\.isTransparentCutout).sorted { $0.createdAt > $1.createdAt }
    }

    /// True when a picture is still used anywhere (covers, Library, elements, canvases, portfolios),
    /// so a replaced cover file is only deleted when nothing else needs it.
    func isImageInUse(_ ref: ImageRef) -> Bool {
        if data.projects.contains(where: { $0.cover == ref }) { return true }
        if data.inspirations.contains(where: { $0.image == ref }) || data.references.contains(ref) || data.uploads.contains(ref) { return true }
        if data.elements.contains(where: { $0.image == ref || $0.sourceImage == ref }) { return true }
        if data.portfolios.contains(where: { $0.entries.contains { $0.image == ref } }) { return true }
        return data.projects.contains { project in
            project.pages.contains { page in page.items.contains { $0.image == ref || $0.originalImage == ref } }
        }
    }

    var libraryReferences: [ImageRef] {
        (data.inspirations.map(\.image) + data.references).uniqued()
    }

    // MARK: Sorting (References / My Elements)

    func sortedInspirations(_ items: [InspirationItem], by sort: LibrarySort) -> [InspirationItem] {
        switch sort {
        case .created: return items.sorted { $0.addedAt > $1.addedAt }
        case .createdOldest: return items.sorted { $0.addedAt < $1.addedAt }
        case .modified: return items.sorted { $0.lastModified > $1.lastModified }
        case .name: return items.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        }
    }

    func sortedElements(_ items: [DesignElement], by sort: LibrarySort) -> [DesignElement] {
        switch sort {
        case .created: return items.sorted { $0.createdAt > $1.createdAt }
        case .createdOldest: return items.sorted { $0.createdAt < $1.createdAt }
        case .modified: return items.sorted { $0.lastModified > $1.lastModified }
        case .name: return items.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        }
    }

    /// Library-panel references in the chosen order. Pictures added straight to the panel have no
    /// date of their own, so they keep their insertion order (newest first) and sort after dated ones by name.
    func sortedLibraryReferences(by sort: LibrarySort) -> [ImageRef] {
        let refs = libraryReferences
        let byRef = Dictionary(data.inspirations.map { ($0.image, $0) }, uniquingKeysWith: { first, _ in first })
        func name(_ ref: ImageRef) -> String {
            byRef[ref]?.title ?? (ref.split(separator: ":").last.map(String.init) ?? ref)
        }
        let order = Dictionary(refs.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
        switch sort {
        case .name:
            return refs.sorted { name($0).localizedCaseInsensitiveCompare(name($1)) == .orderedAscending }
        case .created, .createdOldest, .modified:
            let oldestFirst = sort == .createdOldest
            return refs.sorted { a, b in
                let da = sort == .modified ? byRef[a]?.lastModified : byRef[a]?.addedAt
                let db = sort == .modified ? byRef[b]?.lastModified : byRef[b]?.addedAt
                switch (da, db) {
                case let (x?, y?): return oldestFirst ? x < y : x > y
                case (_?, nil): return true
                case (nil, _?): return false
                // Pictures without a date keep their insertion order (newest first; reversed for oldest first).
                default: return oldestFirst ? (order[a] ?? 0) > (order[b] ?? 0) : (order[a] ?? 0) < (order[b] ?? 0)
                }
            }
        }
    }

    /// Lineage for a picture placed on the canvas from the Library panel.
    func lineage(for ref: ImageRef) -> (referenceID: UUID?, elementID: UUID?) {
        if let element = data.elements.first(where: { $0.image == ref }) {
            return (element.sourceReferenceID ?? element.sourceInspirationID, element.id)
        }
        if let inspiration = data.inspirations.first(where: { $0.image == ref }) {
            return (inspiration.id, nil)
        }
        return (nil, nil)
    }
}

// MARK: - Sample content (Inspiration Library)

enum InspirationSamples {
    /// The Inspiration Library sample content from FashionAtelier-Fixed 3.
    static func make() -> (inspirations: [InspirationItem], elements: [DesignElement]) {
        let now = Date()
        func ago(_ hours: Double) -> Date { now.addingTimeInterval(-hours * 3600) }
        func insp(_ title: String, _ asset: String, _ category: InspirationCategory, _ notes: String, _ tags: [String], _ hours: Double, source: String = "Photos") -> InspirationItem {
            var item = InspirationItem(title: title, image: "asset:" + asset)
            item.category = category
            item.notes = notes
            item.tags = tags
            item.source = source
            item.addedAt = ago(hours)
            return item
        }

        let cuff = insp("Gathered Ruffle Cuff", "insp_ruffle_cuff", .detail, "The elastic gathering creates soft volume at the wrist. Could become the signature sleeve detail.", ["ruffle", "sleeve", "volume"], 6)
        let linenDrape = insp("Linen Swirl", "insp_linen_drape", .texture, "Natural slub and soft drape. Good reference for a breathable summer base.", ["linen", "drape", "natural"], 10)
        let foldedLinen = insp("Folded Cream Linen", "insp_folded_linen", .fabric, "Warm cream tone with a crisp hand-feel.", ["linen", "cream"], 14)
        let editorial = insp("Editorial Fashion Sketch", "insp_editorial_sketch", .colour, "Sage, sand and ivory palette with layered volumes.", ["sage", "editorial", "palette"], 20, source: "Files")
        let teddy = insp("Cropped Teddy Jacket", "insp_teddy_jacket", .silhouette, "Boxy cropped shape with an oversized collar.", ["outerwear", "boxy"], 26)
        let facade = insp("Curved Facade", "insp_curved_facade", .silhouette, "A single sweeping curve. Could translate into a draped back panel.", ["architecture", "curve"], 30)
        let crewel = insp("Delft Crewel Embroidery", "insp_crewel_embroidery", .print, "Dense indigo motifs on ivory, ideal for a border print.", ["embroidery", "indigo", "motif"], 40)
        let abstract = insp("Abstract Brush Shapes", "insp_abstract_print", .print, "Earthy torn shapes for a scarf or lining print.", ["abstract", "earthy"], 48)
        let techPack = insp("Linen Shirt Tech Pack", "insp_tech_pack_shirt", .silhouette, "Clean camp-collar shirt with a flat technical drawing.", ["shirt", "tech pack"], 60)
        let jali = insp("Marble Jali Screen", "insp_marble_jali", .detail, "Pietra dura inlay and lattice. Possible cut-work pattern.", ["heritage", "lattice"], 72)
        let squiggle = insp("Blue Squiggle Print", "insp_squiggle_print", .print, "Playful hand-drawn repeat.", ["repeat", "playful"], 80)
        let tree = insp("Lone Oak Silhouette", "insp_tree", .colour, "Spreading canopy, fresh greens against a soft sky.", ["nature", "organic"], 96)
        let sketchInsp = insp("Ruffle Blouse Sketch", "sketch_ruffle_blouse", .silhouette, "Layered ruffle collar and bishop sleeves.", ["sketch", "blouse"], 4, source: "Files")

        var cuffElement = DesignElement(name: "Gathered Cuff", image: "asset:element_ruffle_cuff")
        cuffElement.sourceInspirationID = cuff.id
        cuffElement.sourceReferenceID = cuff.id
        cuffElement.sourceImage = cuff.image
        cuffElement.notes = "Isolated ruffle cuff to reuse as the sleeve finish."
        cuffElement.tags = ["ruffle", "sleeve", "detail"]
        cuffElement.category = .detail
        cuffElement.createdAt = ago(5)

        return ([sketchInsp, cuff, linenDrape, foldedLinen, editorial, teddy, facade, crewel, abstract, techPack, jali, squiggle, tree],
                [cuffElement])
    }
}
