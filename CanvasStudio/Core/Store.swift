import SwiftUI
import UIKit

/// Single source of truth for the whole app – Studio projects, portfolios, canvas references and the
/// Inspiration tab's references and extracted elements – saved as one JSON file in Documents
/// (user pictures in Documents/Images).
final class StudioStore: ObservableObject {
    @Published var data: StudioData {
        didSet { scheduleSave() }
    }

    private var pendingSave: DispatchWorkItem?

    private static var fileURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("canvas_studio4.json")
    }

    init() {
        if let raw = try? Data(contentsOf: StudioStore.fileURL),
           var decoded = try? JSONDecoder().decode(StudioData.self, from: raw) {
            StudioStore.normalize(&decoded)
            // Existing saves get the complete-flow sample project once.
            if !decoded.flowSampleAdded { FlowSample.add(to: &decoded) }
            data = decoded
        } else {
            data = StudioStore.sampleData()
        }
    }

    /// Every page gets at least one layer and every item a layer.
    private static func normalize(_ data: inout StudioData) {
        // Once: remove the old page-name headers ("STORY", "SKETCH", the Story title block) from saved slides.
        let stripHeaders = !data.pageHeadersRemoved
        for p in data.projects.indices {
            let projectTitle = data.projects[p].title
            for g in data.projects[p].pages.indices {
                data.projects[p].pages[g].normalizeLayers()
                if stripHeaders { data.projects[p].pages[g].removeStarterHeader(projectTitle: projectTitle) }
            }
        }
        data.pageHeadersRemoved = true
    }

    /// One serial utility queue for every save: JSON encoding and the disk write never run on the main
    /// thread, and saves land in order (an older snapshot can't overwrite a newer one).
    private static let saveQueue = DispatchQueue(label: "StudioStore.save", qos: .utility)

    /// Debounced (600 ms): each change cancels the save that was still waiting.
    private func scheduleSave() {
        pendingSave?.cancel()
        let snapshot = data
        let work = DispatchWorkItem { StudioStore.write(snapshot) }
        pendingSave = work
        StudioStore.saveQueue.asyncAfter(deadline: .now() + 0.6, execute: work)
    }

    /// Saves straight away, in the background.
    func saveNow() {
        pendingSave?.cancel()
        let snapshot = data
        StudioStore.saveQueue.async { StudioStore.write(snapshot) }
    }

    /// Saves and waits until it is on disk – used when the app goes to the background.
    func saveNowAndWait() {
        pendingSave?.cancel()
        let snapshot = data
        StudioStore.saveQueue.sync { StudioStore.write(snapshot) }
    }

    private static func write(_ snapshot: StudioData) {
        do {
            try JSONEncoder().encode(snapshot).write(to: fileURL, options: .atomic)
        } catch {
            print("Save failed: \(error)")
        }
    }

    // MARK: Projects

    func project(_ id: UUID?) -> CanvasProject? {
        guard let id = id else { return nil }
        return data.projects.first { $0.id == id }
    }

    func projectBinding(_ id: UUID) -> Binding<CanvasProject> {
        Binding(
            get: { [weak self] in self?.data.projects.first(where: { $0.id == id }) ?? CanvasProject.placeholder },
            set: { [weak self] newValue in
                guard let self = self, let index = self.data.projects.firstIndex(where: { $0.id == id }) else { return }
                var updated = newValue
                updated.updatedAt = Date()
                self.data.projects[index] = updated
            }
        )
    }

    func updateProject(_ id: UUID, _ change: (inout CanvasProject) -> Void) {
        guard let index = data.projects.firstIndex(where: { $0.id == id }) else { return }
        var project = data.projects[index]
        change(&project)
        project.updatedAt = Date()
        data.projects[index] = project
    }

    func nextUntitledName() -> String {
        var n = 1
        let titles = Set(data.projects.map(\.title))
        while titles.contains("Untitled Project \(n)") { n += 1 }
        return "Untitled Project \(n)"
    }

    /// New projects start with Story, Moodboard and Sketch pages.
    @discardableResult
    func createProject(title: String, summary: String, category: ProjectCategory, cover: ImageRef?) -> CanvasProject {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        var project = CanvasProject(title: trimmed.isEmpty ? nextUntitledName() : trimmed)
        project.summary = summary
        project.category = category
        project.cover = cover
        project.pages = [
            makePage(.title, projectTitle: project.title),
            makePage(.moodboard, projectTitle: project.title),
            makePage(.sketch, projectTitle: project.title)
        ]
        data.projects.insert(project, at: 0)
        return project
    }

    func makePage(_ kind: PageKind, projectTitle: String) -> CanvasPage {
        var page = CanvasPage(title: kind.defaultTitle)
        page.kind = kind
        page.items = TemplateLibrary.starterItems(for: kind, projectTitle: projectTitle)
        // Blank: no dot / grid guides either – a completely clean sheet.
        if kind == .blank { page.background = .plain }
        page.normalizeLayers()
        return page
    }

    func duplicateProject(_ id: UUID) {
        guard let original = project(id) else { return }
        var copy = original
        copy.id = UUID()
        copy.title = original.title + " Copy"
        copy.pages = original.pages.map { $0.duplicated() }
        copy.createdAt = Date()
        copy.updatedAt = Date()
        data.projects.insert(copy, at: 0)
    }

    /// Live project list for the Studio screen.
    var projects: [CanvasProject] { data.projects }

    /// Deletes the project straight away (and its uploaded cover, if no other project uses it).
    func deleteProject(_ id: UUID) {
        guard let project = data.projects.first(where: { $0.id == id }) else { return }
        data.projects.removeAll { $0.id == id }
        if let cover = project.cover, cover.hasPrefix("file:"), !isImageInUse(cover) {
            ImageStore.deleteFile(cover)
        }
    }

    // MARK: Uploads

    @discardableResult
    func addUpload(_ image: UIImage) -> ImageRef? {
        guard let ref = ImageStore.save(image) else { return nil }
        data.uploads.insert(ref, at: 0)
        return ref
    }

    // MARK: References (shared by every project)

    @discardableResult
    func addReference(_ image: UIImage) -> ImageRef? {
        guard let ref = ImageStore.save(image, preferPNG: true) else { return nil }
        data.references.insert(ref, at: 0)
        return ref
    }

    func addReference(ref: ImageRef) {
        guard !data.references.contains(ref) else { return }
        data.references.insert(ref, at: 0)
    }

    func removeReference(_ ref: ImageRef) {
        data.references.removeAll { $0 == ref }
    }

    // MARK: Portfolios

    func addToPortfolio(name: String, template: PortfolioTemplate, entry: PortfolioEntry) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalName = trimmed.isEmpty ? "My Portfolio" : trimmed
        if let index = data.portfolios.firstIndex(where: { $0.name.caseInsensitiveCompare(finalName) == .orderedSame }) {
            data.portfolios[index].entries.append(entry)
            data.portfolios[index].template = template
            data.portfolios[index].updatedAt = Date()
        } else {
            var portfolio = Portfolio(name: finalName)
            portfolio.template = template
            portfolio.entries = [entry]
            data.portfolios.insert(portfolio, at: 0)
        }
    }

    func deletePortfolio(_ id: UUID) {
        data.portfolios.removeAll { $0.id == id }
    }

    func deleteEntry(_ entryID: UUID, from portfolioID: UUID) {
        guard let index = data.portfolios.firstIndex(where: { $0.id == portfolioID }) else { return }
        data.portfolios[index].entries.removeAll { $0.id == entryID }
    }

    // MARK: Sample content

    static func sampleData() -> StudioData {
        var data = StudioData()
        // Sample pages are built without the old headers, so the one-time header clean-up is not needed.
        data.pageHeadersRemoved = true
        var summer = CanvasProject(title: "Summer Capsule")
        summer.summary = "Soft florals, tiered tulle and warm stone arches for a summer evening capsule."
        summer.category = .collection
        summer.cover = "asset:sample_fashion_basics"
        var story = CanvasPage(title: "Story")
        story.kind = .title
        story.items = TemplateLibrary.emptyArtboard()
        var mood = CanvasPage(title: "Moodboard")
        mood.kind = .moodboard
        mood.items = TemplateLibrary.all.first { $0.id == "mood-editorial" }?.items ?? []
        var sketch = CanvasPage(title: "Sketch")
        sketch.kind = .sketch
        sketch.items = TemplateLibrary.all.first { $0.id == "sketch-trio" }?.items ?? []
        summer.pages = [story, mood, sketch]
        summer.createdAt = Date().addingTimeInterval(-3 * 3600)
        summer.updatedAt = Date().addingTimeInterval(-3600)

        var basics = CanvasProject(title: "Fabric & Texture Lab")
        basics.summary = "A textile study of prints and surface texture."
        basics.category = .textile
        basics.cover = "asset:sample_fabric_texture"
        var layers = CanvasPage(title: "Moodboard")
        layers.kind = .moodboard
        layers.items = TemplateLibrary.all.first { $0.id == "mood-layers" }?.items ?? []
        var tech = CanvasPage(title: "Sketch")
        tech.kind = .sketch
        tech.items = TemplateLibrary.all.first { $0.id == "sketch-tech" }?.items ?? []
        basics.pages = [layers, tech]
        basics.createdAt = Date().addingTimeInterval(-48 * 3600)
        basics.updatedAt = Date().addingTimeInterval(-26 * 3600)

        data.projects = [summer, basics]
        data.references = [
            "insp_teddy_jacket", "insp_tech_pack_shirt", "insp_ruffle_cuff", "insp_editorial_sketch",
            "insp_linen_drape", "insp_crewel_embroidery", "insp_abstract_print", "insp_squiggle_print",
            "insp_curved_facade", "insp_marble_jali", "insp_folded_linen", "insp_tree"
        ].map { "asset:" + $0 }
        let inspiration = InspirationSamples.make()
        data.inspirations = inspiration.inspirations
        data.elements = inspiration.elements
        normalize(&data)
        FlowSample.add(to: &data)
        return data
    }
}
