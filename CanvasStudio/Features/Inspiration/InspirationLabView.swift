// Ported unchanged from FashionAtelier-Fixed 3 (Features/Inspiration/InspirationLabView.swift).
// Only clashing helper names carry an Insp prefix so both apps keep their own look.
import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

struct InspirationLabView: View {
    enum Mode: String, CaseIterable, Identifiable {
        case library = "Library"
        case elements = "My Elements"
        var id: String { rawValue }
    }

    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var router: AppRouter

    @State private var mode: Mode = .library
    @State private var category: InspirationCategory?
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var showPhotos = false
    @State private var showFiles = false
    @State private var showCamera = false
    @State private var pendingImport: InspPendingImage?
    @State private var extracting: InspirationItem?
    @State private var detail: InspirationItem?
    @State private var elementDetail: DesignElement?
    @State private var deleteTarget: InspirationItem?
    @State private var alertMessage: String?
    @State private var toast: String?
    @State private var extractAfterDetail: InspirationItem?
    /// Sort order for References and My Elements.
    @State private var sort: LibrarySort = .created
    /// The next photo picked becomes a new element source (My Elements +), opened straight in Extract.
    @State private var importForElement = false

    private var filteredInspirations: [InspirationItem] {
        store.sortedInspirations(store.data.inspirations.filter { item in
            if let category = category, item.category != category { return false }
            return true
        }, by: sort)
    }

    private var filteredElements: [DesignElement] {
        store.sortedElements(store.data.elements.filter { element in
            if let category = category, element.category != category { return false }
            return true
        }, by: sort)
    }

    var body: some View {
        GeometryReader { geo in
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        // Profile now lives in the top-right navigation bar (see MainTabsView).
                        InspScreenHeader(title: "Inspiration Lab", subtitle: "Collect references, extract details and keep the thought behind them.") {
                            EmptyView()
                        }

                        // Liquid Glass nav pills (References / My Elements) and the sort Menu.
                        // Library | My Elements on the left; Sort / filter pinned to the right edge, same line.
                        HStack(alignment: .center, spacing: 12) {
                            ForEach(Mode.allCases) { m in
                                Button {
                                    withAnimation(.easeInOut(duration: 0.2)) { mode = m }
                                } label: {
                                    Text(m.rawValue)
                                        .font(.system(size: 16, weight: .semibold))
                                        .foregroundStyle(mode == m ? Theme.softWhite : Theme.ink)
                                        .fixedSize()
                                }
                                .buttonStyle(LiquidGlassButtonStyle(tint: mode == m ? Theme.primary : nil, cornerRadius: 20, compact: true))
                                .accessibilityAddTraits(mode == m ? .isSelected : [])
                            }
                            Spacer(minLength: 16)
                            LibrarySortMenu(sort: $sort, prominent: true)
                        }

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                InspChip(title: "All", isSelected: category == nil) { category = nil }
                                ForEach(InspirationCategory.allCases) { c in
                                    InspChip(title: c.rawValue, isSelected: category == c) { category = c }
                                }
                            }
                            .padding(.vertical, 2)
                        }

                        if mode == .library {
                            libraryGrid(width: geo.size.width - 64)
                        } else {
                            elementsGrid
                        }
                    }
                    .padding(.horizontal, 44)
                    .padding(.top, 40)
                    // Room under the last row so the floating + button never covers a tile.
                    .padding(.bottom, 108)
                }
            }
        // The floating + adds references; it isn't shown on My Elements.
        .overlay(alignment: .bottomTrailing) {
            if mode == .library { addButton }
        }
        .background(InspTheme.ivory.ignoresSafeArea())
        .onChange(of: router.pendingAction) { _, action in
            if case .addInspiration(let source)? = action {
                router.pendingAction = nil
                startImport(source)
            }
        }
        .photosPicker(isPresented: $showPhotos, selection: $photoItems, maxSelectionCount: 1, matching: .images)
        .onChange(of: photoItems) { _, items in
            guard !items.isEmpty else { return }
            handlePhotoItems(items)
        }
        .fileImporter(isPresented: $showFiles, allowedContentTypes: [.image], allowsMultipleSelection: false) { result in
            switch result {
            case .success(let urls):
                if let url = urls.first, let image = loadImage(fromFileURL: url) {
                    pendingImport = InspPendingImage(image: image, source: "Files")
                } else {
                    alertMessage = "That file couldn't be opened as an image."
                }
            case .failure:
                alertMessage = "The file couldn't be imported."
            }
        }
        .fullScreenCover(isPresented: $showCamera) {
            InspCameraPicker { image in
                pendingImport = InspPendingImage(image: image, source: "Camera")
            }
            .ignoresSafeArea()
        }
        .sheet(item: $pendingImport) { pending in
            AddInspirationSheet(pending: pending, defaultCategory: category ?? .detail) { item, extractNow in
                toast = "Added to your library"
                if extractNow {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { extracting = item }
                }
            }
        }
        .sheet(item: $detail, onDismiss: {
            if let next = extractAfterDetail {
                extractAfterDetail = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { extracting = next }
            }
        }) { item in
            InspirationDetailSheet(itemID: item.id, onExtract: { extractItem in
                extractAfterDetail = extractItem
            })
        }
        .sheet(item: $elementDetail) { element in
            ElementDetailSheet(elementID: element.id)
        }
        .fullScreenCover(item: $extracting) { item in
            ExtractElementFlow(inspiration: item) { projectToOpen in
                if let projectID = projectToOpen {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { router.openProject(projectID) }
                }
            }
        }
        .alert("Inspiration Lab", isPresented: Binding(get: { alertMessage != nil }, set: { if !$0 { alertMessage = nil } })) {
            Button("OK", role: .cancel) { alertMessage = nil }
        } message: {
            Text(alertMessage ?? "")
        }
        .confirmationDialog("Delete this inspiration?", isPresented: Binding(get: { deleteTarget != nil }, set: { if !$0 { deleteTarget = nil } }), titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                if let target = deleteTarget {
                    store.deleteInspiration(target.id)
                    toast = "Inspiration deleted"
                }
                deleteTarget = nil
            }
            Button("Cancel", role: .cancel) { deleteTarget = nil }
        } message: {
            Text("Elements already extracted from it will be kept.")
        }
        .inspToast($toast)
    }

    /// Native floating + button (bottom-right, inside the safe area): Photo Library, Camera, Files.
    private var addButton: some View {
        Menu {
            ForEach(InspirationImportSource.allCases) { source in
                Button { router.trigger(.addInspiration(source)) } label: {
                    Label(source.rawValue, systemImage: source.icon)
                }
            }
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(Theme.softWhite)
                .frame(width: 56, height: 56)
                .liquidGlass(cornerRadius: 28, tint: Theme.primary)
                .contentShape(Circle())
        }
        .menuOrder(.fixed)
        .accessibilityLabel("Add Inspiration")
        .padding(.trailing, 28)
        .padding(.bottom, 24)
    }

    private func startImport(_ source: InspirationImportSource) {
        mode = .library
        importForElement = false
        switch source {
        case .photos:
            showPhotos = true
        case .files:
            showFiles = true
        case .camera:
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                showCamera = true
            } else {
                alertMessage = "The camera isn't available on this device."
            }
        }
    }

    @ViewBuilder
    private func libraryGrid(width: CGFloat) -> some View {
        let items = filteredInspirations
        if items.isEmpty {
            InspEmptyStateView(icon: "lightbulb", title: store.data.inspirations.isEmpty ? "Start your library" : "No matches",
                           message: store.data.inspirations.isEmpty ? "Tap + to add references from your Photo Library, the camera or Files." : "Try another category.",
                           actionTitle: "Add from Photos", action: { showPhotos = true })
        } else {
            InspMasonryGrid(items: items, columns: max(2, Int(width / 250)), spacing: 14, aspect: { ImageStore.aspectRatio(for: $0.image) }) { item in
                inspirationTile(item)
            }
        }
    }

    private func inspirationTile(_ item: InspirationItem) -> some View {
        Color.clear
            .aspectRatio(ImageStore.aspectRatio(for: item.image), contentMode: .fit)
            .overlay(ThumbnailImage(ref: item.image, maxPixel: 600))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .onTapGesture { detail = item }
            .overlay(alignment: .topTrailing) {
                Menu {
                    tileMenuItems(item)
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(InspTheme.burgundy)
                        .frame(width: 30, height: 30)
                        .background(Theme.softWhite, in: Capsule()).overlay(Capsule().stroke(Theme.border, lineWidth: 1))
                }
                .padding(8)
            }
            .contextMenu { tileMenuItems(item) }
    }

    @ViewBuilder
    private func tileMenuItems(_ item: InspirationItem) -> some View {
        Button { extracting = item } label: { Label("Crop & Extract Element", systemImage: "crop") }
        Button { detail = item } label: { Label("Details & Notes", systemImage: "info.circle") }
        Menu {
            ForEach(store.data.projects) { project in
                Button(project.title) {
                    store.link(inspirationID: item.id, to: project.id)
                    toast = "Added to \(project.title)"
                }
            }
        } label: { Label("Add to Project", systemImage: "folder.badge.plus") }
        Divider()
        Button(role: .destructive) { deleteTarget = item } label: { Label("Delete", systemImage: "trash") }
    }

    @ViewBuilder
    private var elementsGrid: some View {
        let elements = filteredElements
        if elements.isEmpty {
            InspEmptyStateView(icon: "scissors", title: "No elements yet",
                           message: "Tap any inspiration image to crop a detail, remove its background and save it as a reusable element.",
                           actionTitle: "Go to Library", action: { mode = .library })
        } else {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), spacing: 16)], spacing: 16) {
                ForEach(elements) { element in
                    Button { elementDetail = element } label: {
                        VStack(alignment: .leading, spacing: 0) {
                            ZStack {
                                InspCheckerboard()
                                ThumbnailImage(ref: element.image, maxPixel: 400, contentMode: .fit).padding(10)
                            }
                            .frame(height: 170)
                            .clipped()
                            VStack(alignment: .leading, spacing: 4) {
                                Text(element.name)
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(InspTheme.ink)
                                    .lineLimit(1)
                                Text(store.project(element.projectID)?.title ?? "My Library")
                                    .font(.system(size: 12))
                                    .foregroundStyle(InspTheme.burgundy.opacity(0.8))
                                    .lineLimit(1)
                                if !element.tags.isEmpty {
                                    Text(element.tags.prefix(3).map { "#" + $0 }.joined(separator: " "))
                                        .font(.system(size: 11))
                                        .foregroundStyle(InspTheme.inkSecondary)
                                        .lineLimit(1)
                                }
                            }
                            .padding(12)
                        }
                        .background(InspTheme.card)
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(InspTheme.border, lineWidth: 1))
                        // Shadow on a plain shape behind the card (cheap), not on the card's picture + text.
                        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(InspTheme.card)
                            .shadow(color: Theme.darkPlum.opacity(0.08), radius: 4, y: 2))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func handlePhotoItems(_ items: [PhotosPickerItem]) {
        guard let item = items.first else {
            photoItems = []
            return
        }
        Task {
            let image = await item.loadUIImage()
            await MainActor.run {
                photoItems = []
                let forElement = importForElement
                importForElement = false
                if let image = image, forElement {
                    // My Elements +: save the photo as a reference and open Extract right away.
                    if let item = store.addInspiration(image: image, title: "New Element Source", category: category ?? .detail, source: "Photos") {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { extracting = item }
                    }
                } else if let image = image {
                    pendingImport = InspPendingImage(image: image, source: "Photos")
                } else {
                    alertMessage = "Those photos couldn't be loaded."
                }
            }
        }
    }
}

// MARK: - Add inspiration

struct AddInspirationSheet: View {
    let pending: InspPendingImage
    var defaultCategory: InspirationCategory = .detail
    var onSaved: (InspirationItem, Bool) -> Void

    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var category: InspirationCategory = .detail
    @State private var notes = ""
    @State private var tags: [String] = []
    @State private var didInit = false

    var body: some View {
        NavigationStack {
            ScrollView {
                InspAdaptiveStack(spacing: 24) {
                    Image(uiImage: pending.image)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: 380, maxHeight: 460)
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    VStack(alignment: .leading, spacing: 18) {
                        VStack(alignment: .leading, spacing: 8) {
                            InspFieldLabel(text: "Name")
                            TextField("e.g. Gathered linen cuff", text: $title).inspFieldStyle()
                        }
                        VStack(alignment: .leading, spacing: 8) {
                            InspFieldLabel(text: "Category")
                            InspFlowLayout(spacing: 8) {
                                ForEach(InspirationCategory.allCases) { c in
                                    InspChip(title: c.rawValue, isSelected: category == c) { category = c }
                                }
                            }
                        }
                        VStack(alignment: .leading, spacing: 8) {
                            InspFieldLabel(text: "What caught your eye?")
                            TextField("Your notes about this reference…", text: $notes, axis: .vertical)
                                .lineLimit(3...6)
                                .inspFieldStyle()
                        }
                        VStack(alignment: .leading, spacing: 8) {
                            InspFieldLabel(text: "Tags")
                            InspTagEditor(tags: $tags, suggestions: ["floral", "texture", "silhouette", "colour", "detail"])
                        }
                        HStack(spacing: 12) {
                            Button("Save to Library") { save(extract: false) }
                                .buttonStyle(InspSecondaryButtonStyle())
                            Button {
                                save(extract: true)
                            } label: {
                                Label("Save & Extract Element", systemImage: "crop")
                            }
                            .buttonStyle(InspPrimaryButtonStyle())
                        }
                        .padding(.top, 6)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(24)
            }
            .background(InspTheme.ivory)
            .navigationTitle("Add Inspiration")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { CloseButton(accessibilityText: "Cancel", inToolbar: true) { dismiss() } }
            }
            .onAppear {
                if !didInit {
                    didInit = true
                    category = defaultCategory
                }
            }
        }
        .tint(InspTheme.burgundy)
    }

    private func save(extract: Bool) {
        guard let item = store.addInspiration(image: pending.image, title: title, category: category, notes: notes, tags: tags, source: pending.source) else { return }
        Haptics.success(store.prefs.haptics)
        dismiss()
        onSaved(item, extract)
    }
}

// MARK: - Inspiration details

/// A Library picture: the full image and all its details. The pencil edits name, tags and notes in place (no Done button).
struct InspirationDetailSheet: View {
    let itemID: UUID
    var onExtract: ((InspirationItem) -> Void)? = nil

    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var isEditing = false
    @State private var draftTitle = ""
    @State private var draftTags: [String] = []
    @State private var draftNotes = ""

    var body: some View {
        NavigationStack {
            Group {
                if let item = store.inspiration(itemID) {
                    content(item)
                } else {
                    InspEmptyStateView(icon: "photo", title: "Not found", message: "This picture was removed.")
                }
            }
            .background(InspTheme.ivory)
            .navigationTitle("Library")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    // Only the pencil: tap to edit in place; it turns into a tick – tap the tick to save.
                    editButton
                }
            }
        }
        .tint(InspTheme.burgundy)
        // No Done button any more: closing the sheet mid-edit (swipe down) still saves the changes.
        .onDisappear { if isEditing { commit() } }
    }

    /// The pencil (square.and.pencil) turns the card's name, tags and notes into fields in place;
    /// while editing it becomes a tick (checkmark) – tap it to save.
    private var editButton: some View {
        Button {
            if isEditing { commit() } else { beginEditing() }
        } label: {
            Image(systemName: isEditing ? "checkmark" : "square.and.pencil")
                .font(.body.weight(.semibold))
                .foregroundStyle(isEditing ? Theme.softWhite : Theme.primary)
                .frame(width: 34, height: 34)
                .background(isEditing ? Theme.primary : Color.clear, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isEditing ? "Save changes" : "Edit")
    }

    private func beginEditing() {
        guard let item = store.inspiration(itemID) else { return }
        draftTitle = item.title
        draftTags = item.tags
        draftNotes = item.notes
        withAnimation(.easeInOut(duration: 0.2)) { isEditing = true }
    }

    private func commit() {
        let title = draftTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        store.updateInspiration(itemID) { item in
            if !title.isEmpty { item.title = title }
            item.tags = draftTags
            item.notes = draftNotes
        }
        withAnimation(.easeInOut(duration: 0.2)) { isEditing = false }
    }

    private func content(_ item: InspirationItem) -> some View {
        let extracted = store.data.elements.filter { $0.sourceInspirationID == itemID }
        let usedIn = store.data.projects.filter { $0.inspirationIDs.contains(itemID) }
        return ScrollView {
            InspAdaptiveStack(spacing: 28) {
                // Full-resolution picture.
                InspAppImage(ref: item.image, contentMode: .fit)
                    .frame(maxWidth: 540, maxHeight: 640)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .frame(maxWidth: .infinity)

                VStack(alignment: .leading, spacing: 18) {
                    if isEditing {
                        TextField("Name", text: $draftTitle)
                            .font(.editorial(26, weight: .semibold))
                            .inspFieldStyle()
                    } else {
                        Text(item.title)
                            .font(.editorial(28, weight: .semibold))
                            .foregroundStyle(InspTheme.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    HStack(alignment: .top, spacing: 28) {
                        InspDetailRow(label: "Date Created", value: item.addedAt.formatted(date: .abbreviated, time: .shortened))
                        InspDetailRow(label: "Source", value: item.source)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        InspFieldLabel(text: "Category")
                        InspValuePill(text: item.category.rawValue)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        InspFieldLabel(text: "Tags")
                        if isEditing {
                            InspTagEditor(tags: $draftTags, suggestions: ["floral", "texture", "silhouette", "colour", "detail"])
                        } else {
                            InspTagList(tags: item.tags)
                        }
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        InspFieldLabel(text: "Notes – the thought behind it")
                        if isEditing {
                            TextField("What caught your eye?", text: $draftNotes, axis: .vertical)
                                .lineLimit(3...8)
                                .inspFieldStyle()
                        } else {
                            InspReadOnlyNotes(text: item.notes, placeholder: "No notes.")
                        }
                    }
                    if !extracted.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            InspFieldLabel(text: "Extracted elements")
                            InspFlowLayout(spacing: 8) {
                                ForEach(extracted) { element in
                                    VStack(alignment: .leading, spacing: 4) {
                                        InspAppImage(ref: element.image, contentMode: .fit)
                                            .padding(4)
                                            .frame(width: 72, height: 72)
                                            .background(InspCheckerboard())
                                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                        Text(element.name)
                                            .font(.system(size: 11, weight: .medium))
                                            .foregroundStyle(InspTheme.inkSecondary)
                                            .lineLimit(1)
                                            .frame(width: 72, alignment: .leading)
                                    }
                                }
                            }
                        }
                    }
                    if !usedIn.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            InspFieldLabel(text: "Used in projects")
                            InspFlowLayout(spacing: 8) {
                                ForEach(usedIn) { project in
                                    InspValuePill(text: project.title)
                                }
                            }
                        }
                    }
                    if let onExtract = onExtract, !isEditing {
                        Button {
                            onExtract(item)
                            dismiss()
                        } label: { Label("Extract Element", systemImage: "crop") }
                        .buttonStyle(InspPrimaryButtonStyle(compact: true))
                        .padding(.top, 4)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(28)
        }
    }
}

// MARK: - Element details

/// A My Elements cutout: the full cutout and all its details. The pencil edits name, tags and notes in place (no Done button).
struct ElementDetailSheet: View {
    let elementID: UUID

    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var isEditing = false
    @State private var draftTitle = ""
    @State private var draftTags: [String] = []
    @State private var draftNotes = ""

    var body: some View {
        NavigationStack {
            Group {
                if let element = store.element(elementID) {
                    content(element)
                } else {
                    InspEmptyStateView(icon: "scissors", title: "Not found", message: "This element was removed.")
                }
            }
            .background(InspTheme.ivory)
            .navigationTitle("Element")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    // Only the pencil: tap to edit in place; it turns into a tick – tap the tick to save.
                    editButton
                }
            }
        }
        .tint(InspTheme.burgundy)
        // No Done button any more: closing the sheet mid-edit (swipe down) still saves the changes.
        .onDisappear { if isEditing { commit() } }
    }

    /// The pencil (square.and.pencil) turns the card's name, tags and notes into fields in place;
    /// while editing it becomes a tick (checkmark) – tap it to save.
    private var editButton: some View {
        Button {
            if isEditing { commit() } else { beginEditing() }
        } label: {
            Image(systemName: isEditing ? "checkmark" : "square.and.pencil")
                .font(.body.weight(.semibold))
                .foregroundStyle(isEditing ? Theme.softWhite : Theme.primary)
                .frame(width: 34, height: 34)
                .background(isEditing ? Theme.primary : Color.clear, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isEditing ? "Save changes" : "Edit")
    }

    private func beginEditing() {
        guard let element = store.element(elementID) else { return }
        draftTitle = element.name
        draftTags = element.tags
        draftNotes = element.notes
        withAnimation(.easeInOut(duration: 0.2)) { isEditing = true }
    }

    private func commit() {
        let title = draftTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        store.updateElement(elementID) { element in
            if !title.isEmpty { element.name = title }
            element.tags = draftTags
            element.notes = draftNotes
        }
        withAnimation(.easeInOut(duration: 0.2)) { isEditing = false }
    }

    private func content(_ element: DesignElement) -> some View {
        let source = store.inspiration(element.sourceInspirationID ?? element.sourceReferenceID)
        return ScrollView {
            InspAdaptiveStack(spacing: 28) {
                // Full cutout on a checkerboard, so its transparency shows.
                ZStack {
                    InspCheckerboard()
                    InspAppImage(ref: element.image, contentMode: .fit).padding(18)
                }
                .aspectRatio(1, contentMode: .fit)
                .frame(maxWidth: 520)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(InspTheme.border, lineWidth: 1))
                .frame(maxWidth: .infinity)

                VStack(alignment: .leading, spacing: 18) {
                    if isEditing {
                        TextField("Element name", text: $draftTitle)
                            .font(.editorial(26, weight: .semibold))
                            .inspFieldStyle()
                    } else {
                        Text(element.name)
                            .font(.editorial(28, weight: .semibold))
                            .foregroundStyle(InspTheme.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    InspDetailRow(label: "Date Created", value: element.createdAt.formatted(date: .abbreviated, time: .shortened))
                    VStack(alignment: .leading, spacing: 8) {
                        InspFieldLabel(text: "Category")
                        InspValuePill(text: element.category.rawValue)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        InspFieldLabel(text: "Tags")
                        if isEditing {
                            InspTagEditor(tags: $draftTags, suggestions: ["floral", "texture", "detail", "silhouette"])
                        } else {
                            InspTagList(tags: element.tags)
                        }
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        InspFieldLabel(text: "Linked source reference")
                        if let sourceRef = element.sourceImage ?? source?.image {
                            HStack(spacing: 12) {
                                InspCoverImage(ref: sourceRef)
                                    .frame(width: 64, height: 64)
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                Text(source?.title ?? "Original reference")
                                    .font(.system(size: 15, weight: .medium))
                                    .foregroundStyle(InspTheme.ink)
                            }
                        } else {
                            Text("None")
                                .font(.system(size: 14))
                                .foregroundStyle(InspTheme.inkSecondary)
                        }
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        InspFieldLabel(text: "Notes – the thought behind it")
                        if isEditing {
                            TextField("How could this influence a garment?", text: $draftNotes, axis: .vertical)
                                .lineLimit(3...8)
                                .inspFieldStyle()
                        } else {
                            InspReadOnlyNotes(text: element.notes, placeholder: "No notes.")
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(28)
        }
    }
}
