import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

/// Studio home: the + button opens Create Project, then the new canvas. Projects show their chosen
/// cover and can be sorted; deleting a project deletes it.
struct ProjectsHomeView: View {
    @EnvironmentObject private var store: StudioStore
    @EnvironmentObject private var router: AppRouter

    private struct OpenTarget: Identifiable {
        let id: UUID
    }

    /// Sort order for the project grid (Sort menu in the header).
    enum ProjectSort: String, CaseIterable, Identifiable {
        case createdNewest = "Newest → Oldest"
        case createdOldest = "Oldest → Newest"
        case modifiedNewest = "Recently Modified"
        case nameAZ = "Name (A–Z)"

        var icon: String {
            switch self {
            case .createdNewest: return "arrow.down"
            case .createdOldest: return "arrow.up"
            case .modifiedNewest: return "clock.arrow.circlepath"
            case .nameAZ: return "textformat.abc"
            }
        }
        var id: String { rawValue }
    }

    /// The project just made with + (discarded if it is closed without any change).
    @State private var freshProjectID: UUID?
    /// Edit Cover picker (from the card's ••• menu).
    @State private var coverTarget: CanvasProject?
    @State private var sort: ProjectSort = .modifiedNewest
    @State private var openTarget: OpenTarget?
    @State private var renameTarget: CanvasProject?
    @State private var renameText = ""
    @State private var deleteTarget: CanvasProject?
    @State private var shareItem: ShareItem?
    @State private var toast: String?

    private var projects: [CanvasProject] {
        switch sort {
        case .modifiedNewest: return store.projects.sorted { $0.updatedAt > $1.updatedAt }
        case .createdNewest: return store.projects.sorted { $0.createdAt > $1.createdAt }
        case .createdOldest: return store.projects.sorted { $0.createdAt < $1.createdAt }
        case .nameAZ: return store.projects.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 40) {
                header
                projectsSection
            }
            .padding(.horizontal, 44)
            .padding(.top, 40)
            .padding(.bottom, 40)
        }
        .background(Theme.background.ignoresSafeArea())
        .sheet(item: $coverTarget) { project in
            EditCoverSheet(
                project: project,
                onPick: { ref in setCover(ref, for: project.id) },
                onUpload: { image in
                    if let ref = ImageStore.save(image) { setCover(ref, for: project.id) }
                }
            )
        }
        .fullScreenCover(item: $openTarget) { target in
            CanvasScreen(projectID: target.id) { edited in
                openTarget = nil
                if target.id == freshProjectID {
                    freshProjectID = nil
                    // Nothing added and nothing changed: don't keep an empty project.
                    if !edited { store.deleteProject(target.id) }
                }
            }
        }
        .sheet(item: $shareItem) { item in
            ShareSheet(items: [item.url])
        }
        .alert("Rename Project", isPresented: Binding(get: { renameTarget != nil }, set: { if !$0 { renameTarget = nil } })) {
            TextField("Project name", text: $renameText)
            Button("Save") {
                let name = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
                if let target = renameTarget, !name.isEmpty { store.updateProject(target.id) { $0.title = name } }
                renameTarget = nil
            }
            Button("Cancel", role: .cancel) { renameTarget = nil }
        }
        .confirmationDialog("Delete this project?", isPresented: Binding(get: { deleteTarget != nil }, set: { if !$0 { deleteTarget = nil } }), titleVisibility: .visible) {
            Button("Delete Project", role: .destructive) {
                if let target = deleteTarget {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { store.deleteProject(target.id) }
                    toast = "Project deleted"
                }
                deleteTarget = nil
            }
            Button("Cancel", role: .cancel) { deleteTarget = nil }
        } message: {
            Text("This can't be undone.")
        }
        .toast($toast)
        // "Open Project" from the Inspiration tab switches here and opens that project's canvas.
        .onAppear(perform: openRequestedProject)
        .onChange(of: router.openProjectID) { _, _ in openRequestedProject() }
    }

    private func openRequestedProject() {
        guard let id = router.openProjectID else { return }
        router.openProjectID = nil
        guard store.project(id) != nil else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { openTarget = OpenTarget(id: id) }
    }

    private var header: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top) {
                titleBlock.fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 16)
                headerActions
            }
            VStack(alignment: .leading, spacing: 18) {
                titleBlock
                headerActions
            }
        }
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                DressFormShape()
                    .stroke(Theme.primary, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    .frame(width: 24, height: 38)
                Text("Studio")
                    .font(.editorial(46, weight: .bold))
                    .foregroundStyle(Theme.ink)
            }
            Text("Plan, create and develop your fashion ideas.")
                .font(.system(size: 18))
                .foregroundStyle(Theme.inkSecondary)
        }
    }

    private var headerActions: some View {
        HStack(spacing: 12) {
            createButton
        }
    }

    /// Native sort Menu for the project grid.
    private var sortMenu: some View {
        Menu {
            Picker("Sort", selection: $sort) {
                ForEach(ProjectSort.allCases) { option in
                    Label(option.rawValue, systemImage: option.icon).tag(option)
                }
            }
        } label: {
            // Icon only (Apple's up/down arrows) in a Liquid Glass capsule.
            GlassIconButtonLabel(systemName: "arrow.up.arrow.down")
        }
        .menuOrder(.fixed)
        .accessibilityLabel("Sort")
        .accessibilityValue(sort.rawValue)
    }

    /// Liquid Glass + button – creates a new project straight away (default slides and cover) and opens it.
    private var createButton: some View {
        Button { createProjectNow() } label: {
            Image(systemName: "plus")
                .font(.system(size: 24, weight: .semibold))
                .frame(width: 56, height: 56)
        }
        .liquidGlassButton(tint: Theme.primary, cornerRadius: 28, iconOnly: true)
        .accessibilityLabel("Create Project")
    }

    // MARK: Projects

    private var projectsSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Subheading on the left; Sort pinned to the right edge of the grid, on the same line.
            HStack(alignment: .center, spacing: 12) {
                Text("Projects")
                    .font(.editorial(26, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Spacer(minLength: 16)
                sortMenu
            }
            if projects.isEmpty {
                EmptyStateView(icon: "scribble.variable", title: "No projects yet",
                               message: "Tap + to open a new canvas with Story, Moodboard and Sketch pages.")
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 28)], spacing: 28) {
                    ForEach(projects) { project in
                        projectCard(project)
                    }
                }
            }
        }
    }

    private func projectCard(_ project: CanvasProject) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            // The project's chosen cover (preset or upload) – what was picked in Create Project.
            ThumbnailCover(ref: project.coverImage, maxPixel: 720)
                .aspectRatio(1.7, contentMode: .fit)
                .background(Theme.background)
                .clipped()
                .overlay(alignment: .topTrailing) {
                    Menu {
                        Button {
                            renameText = project.title
                            renameTarget = project
                        } label: { Label("Rename", systemImage: "pencil") }
                        Button { coverTarget = project } label: { Label("Edit Cover", systemImage: "photo.on.rectangle") }
                        Button { store.duplicateProject(project.id) } label: { Label("Duplicate", systemImage: "plus.square.on.square") }
                        Button {
                            if let url = PageExporter.pdf(for: project) { shareItem = ShareItem(url: url) }
                        } label: { Label("Export PDF", systemImage: "doc.richtext") }
                        Divider()
                        Button(role: .destructive) { deleteTarget = project } label: { Label("Delete", systemImage: "trash") }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(Theme.ink)
                            .frame(width: 46, height: 30)
                            .background(Theme.softWhite, in: Capsule()).overlay(Capsule().stroke(Theme.border, lineWidth: 1))
                            .padding(12)
                    }
                }

            VStack(alignment: .leading, spacing: 10) {
                Text(project.title)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                HStack(spacing: 10) {
                    Image(systemName: "clock")
                    Text("Edited \(project.updatedAt.relativeText)").lineLimit(1)
                }
                .font(.system(size: 15))
                .foregroundStyle(Theme.inkSecondary)
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 18)
        }
        .background(Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Theme.border, lineWidth: 1))
        // Shadow on a plain shape behind the card (cheap), not on the cover picture + text.
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.card)
            .shadow(color: Theme.darkPlum.opacity(0.08), radius: 4, y: 2))
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .onTapGesture { openTarget = OpenTarget(id: project.id) }
        .accessibilityAddTraits(.isButton)
    }

    /// + : a new "Untitled Project N" with Story, Moodboard and Sketch pages and the default cover, opened at once.
    private func createProjectNow() {
        let project = store.createProject(title: store.nextUntitledName(), summary: "", category: .collection,
                                          cover: ProjectCoverPresets.all[0].ref)
        Haptics.success(store.data.haptics)
        freshProjectID = project.id
        openTarget = OpenTarget(id: project.id)
    }


    /// Edit Cover: replaces the cover (an uploaded cover that nothing else uses is removed from disk).
    private func setCover(_ ref: ImageRef, for id: UUID) {
        let old = store.project(id)?.cover
        store.updateProject(id) { project in
            project.cover = ref
            project.coverIsCustom = true
        }
        if let old = old, old != ref, old.hasPrefix("file:"), !store.isImageInUse(old) {
            ImageStore.deleteFile(old)
        }
        toast = "Cover updated"
    }

}

// MARK: - Cover presets (Edit Cover)

/// The three curated editorial covers; the first is the default for new projects.
enum ProjectCoverPresets {
    struct Preset: Identifiable, Hashable {
        let id: String
        let ref: ImageRef
        let label: String
    }

    static let all: [Preset] = [
        Preset(id: "preset-1", ref: "asset:project_magnolia_evening", label: "Magnolia Evening"),
        Preset(id: "preset-2", ref: "asset:project_tulle_gown", label: "Tulle Gown"),
        Preset(id: "preset-3", ref: "asset:project_heritage_drape", label: "Heritage Drape")
    ]
}

// MARK: - Edit Cover picker

/// Edit Cover: tap any Library picture (Inspiration references and pictures added in the canvas
/// Library), a curated preset, or upload a photo.
struct EditCoverSheet: View {
    let project: CanvasProject
    let onPick: (ImageRef) -> Void
    let onUpload: (UIImage) -> Void

    @EnvironmentObject private var store: StudioStore
    @Environment(\.dismiss) private var dismiss
    @State private var photoItem: PhotosPickerItem?
    @State private var loading = false

    private let columns = [GridItem(.adaptive(minimum: 150, maximum: 210), spacing: 14)]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    // Current cover
                    HStack(spacing: 14) {
                        CoverImage(ref: project.coverImage)
                            .frame(width: 150, height: 92)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        VStack(alignment: .leading, spacing: 6) {
                            Text(project.title)
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(Theme.ink)
                            Text("Current project cover")
                                .font(.system(size: 13))
                                .foregroundStyle(Theme.inkSecondary)
                        }
                    }

                    HStack(spacing: 12) {
                        PhotosPicker(selection: $photoItem, matching: .images) {
                            Label(loading ? "Loading…" : "Upload Photo", systemImage: "photo.badge.plus")
                        }
                        .buttonStyle(SecondaryButtonStyle(compact: true))
                    }

                    section("Presets") {
                        LazyVGrid(columns: columns, spacing: 14) {
                            ForEach(ProjectCoverPresets.all) { preset in
                                tile(preset.ref, label: preset.label)
                            }
                        }
                    }

                    section("Library") {
                        let refs = store.libraryReferences
                        if refs.isEmpty {
                            Text("Add pictures in Inspiration to use them as covers.")
                                .font(.system(size: 14))
                                .foregroundStyle(Theme.inkSecondary)
                        } else {
                            LazyVGrid(columns: columns, spacing: 14) {
                                ForEach(refs, id: \.self) { ref in
                                    tile(ref, label: store.data.inspirations.first { $0.image == ref }?.title)
                                }
                            }
                        }
                    }
                }
                .padding(28)
            }
            .background(Theme.background)
            .navigationTitle("Edit Cover")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    CloseButton(accessibilityText: "Close", inToolbar: true) { dismiss() }
                }
            }
            .onChange(of: photoItem) { _, item in
                guard let item = item else { return }
                loading = true
                Task {
                    let image = await item.loadUIImage()
                    await MainActor.run {
                        loading = false
                        photoItem = nil
                        if let image = image {
                            onUpload(image)
                            dismiss()
                        }
                    }
                }
            }
        }
        .tint(Theme.primary)
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            FieldLabel(text: title)
            content()
        }
    }

    /// A cover choice: fills its card (no letterbox bars); tap to use it right away.
    private func tile(_ ref: ImageRef, label: String?) -> some View {
        let selected = project.coverImage == ref
        return Button {
            onPick(ref)
            dismiss()
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                Color.clear
                    .aspectRatio(1.5, contentMode: .fit)
                    .overlay(ThumbnailImage(ref: ref, maxPixel: 420))
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(selected ? Theme.primary : Theme.border, lineWidth: selected ? 3 : 1))
                if let label = label {
                    Text(label)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(selected ? Theme.primary : Theme.inkSecondary)
                        .lineLimit(1)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label ?? "Library picture")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: - Portfolio detail

struct PortfolioDetailSheet: View {
    let portfolioID: UUID

    @EnvironmentObject private var store: StudioStore
    @Environment(\.dismiss) private var dismiss
    @State private var shareItem: ShareItem?
    @State private var showDelete = false

    private var portfolio: Portfolio? { store.data.portfolios.first { $0.id == portfolioID } }

    var body: some View {
        NavigationStack {
            Group {
                if let portfolio = portfolio {
                    List {
                        Section {
                            HStack(spacing: 14) {
                                AppImage(ref: portfolio.template.preview, contentMode: .fill)
                                    .frame(width: 90, height: 64)
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(portfolio.template.rawValue + " template").font(.system(size: 15, weight: .semibold))
                                    Text("Updated \(portfolio.updatedAt.relativeText)").font(.system(size: 13)).foregroundStyle(Theme.inkSecondary)
                                }
                            }
                        }
                        Section("Content") {
                            ForEach(portfolio.entries) { entry in
                                HStack(spacing: 14) {
                                    AppImage(ref: entry.image, contentMode: .fit)
                                        .frame(width: 110, height: 76)
                                        .background(Theme.card)
                                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(entry.pageTitle).font(.system(size: 16, weight: .semibold)).foregroundStyle(Theme.ink)
                                        if !entry.note.isEmpty {
                                            Text(entry.note).font(.system(size: 13)).foregroundStyle(Theme.inkSecondary).lineLimit(2)
                                        }
                                        Text(entry.projectTitle + " · " + entry.createdAt.shortText)
                                            .font(.system(size: 12))
                                            .foregroundStyle(Theme.dustyMauve)
                                    }
                                }
                                .swipeActions {
                                    Button(role: .destructive) {
                                        store.deleteEntry(entry.id, from: portfolioID)
                                    } label: { Label("Remove", systemImage: "trash") }
                                }
                            }
                        }
                    }
                    .scrollContentBackground(.hidden)
                } else {
                    EmptyStateView(icon: "book.closed", title: "Portfolio removed", message: "")
                }
            }
            .background(Theme.background)
            .navigationTitle(portfolio?.name ?? "Portfolio")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    CloseButton(accessibilityText: "Close", inToolbar: true) { dismiss() }
                }
                ToolbarItemGroup(placement: .primaryAction) {
                    Button {
                        if let portfolio = portfolio, let url = PageExporter.pdf(for: portfolio) { shareItem = ShareItem(url: url) }
                    } label: { Image(systemName: "square.and.arrow.up").frame(width: 34, height: 34) }
                    .liquidGlassButton(cornerRadius: 17, iconOnly: true)
                    .disabled(portfolio?.entries.isEmpty ?? true)
                    .accessibilityLabel("Export PDF")
                    Button(role: .destructive) { showDelete = true } label: {
                        Image(systemName: "trash").frame(width: 34, height: 34)
                    }
                    .liquidGlassButton(cornerRadius: 17, iconOnly: true)
                    .accessibilityLabel("Delete portfolio")
                }
            }
            .sheet(item: $shareItem) { item in ShareSheet(items: [item.url]) }
            .confirmationDialog("Delete this portfolio?", isPresented: $showDelete, titleVisibility: .visible) {
                Button("Delete Portfolio", role: .destructive) {
                    store.deletePortfolio(portfolioID)
                    dismiss()
                }
                Button("Cancel", role: .cancel) {}
            }
        }
        .tint(Theme.primary)
    }
}
