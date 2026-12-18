import SwiftUI
import PencilKit
import UniformTypeIdentifiers

/// The project canvas (CanvasStudio 4).
/// • Every element on a page – photo, drawn stroke, shape, text, sticker, frame – is its own layer.
///   New elements always go on top; the Layers panel reorders them by drag and drop and sets
///   each one's opacity (0–100 %) and rotation (0–360°).
/// • Left rail: Templates (Moodboard) · Text · Frames · Library · Tools (Sketch) · Mannequin (Sketch)
///   · Draw · Eraser · Page Viewing.
/// • Right: Library panel with a References | Elements picker, and the Layers panel.
/// • Top: back · name · undo · redo · Share · Present · Layers · Add to Portfolio. Changes save automatically.
/// • One undo / redo history for the whole project.
struct CanvasScreen: View {
    let projectID: UUID
    var onClose: (Bool) -> Void

    @EnvironmentObject private var store: StudioStore
    @Environment(\.horizontalSizeClass) private var hSize

    /// One step of the project-wide history: every page, plus the page that was open.
    private struct HistoryState {
        let pages: [CanvasPage]
        let pageID: UUID?
    }

    private struct PortfolioTarget: Identifiable {
        let id = UUID()
        let image: UIImage
        let title: String
    }

    private struct EditTarget: Identifiable {
        let id: UUID
    }

    private enum LassoGesture {
        case idle, drawing, moving
    }

    // Page & viewport
    @State private var currentPageID: UUID?
    @State private var scale: CGFloat = 0.5
    @State private var offset: CGSize = .zero
    @State private var viewportSize: CGSize = .zero
    @State private var fitPending = true

    // Interface
    /// The ONE selected rail tool (Text, Frames, Library, Tools, Mannequin, Draw, Eraser, Pages …).
    /// The rail highlight, the open panel and the drawing / erasing mode all follow it.
    @State private var activeTool: StudioTool? = .pages
    private var activePanel: LeftTool? { activeTool?.panel }
    private var showLibrary: Bool { activeTool == .library }
    @State private var libraryTab: LibraryTab = .references
    @State private var showLayers = false
    /// The left vertical pages panel. Collapses by itself when you start working on the canvas;
    /// the Pages button on the tool rail opens / closes it.
    private var isPagesExpanded: Bool { activeTool == .pages }
    @State private var selection: UUID?
    @State private var currentColor = "60305F"
    @State private var highlightedTemplateID: String?
    @State private var pendingTemplate: CanvasTemplate?
    @State private var showPresent = false
    @State private var editingPicture: EditTarget?
    // Canva-style text styling and page background (one Undo step per popover session)
    @State private var showTextStyle = false
    @State private var showPageBackground = false
    @State private var styleEditRecorded = false

    // Drawing (Apple PencilKit palette) – every stroke becomes its own element
    @State private var isDrawing = false
    @State private var symmetryOn = false
    @StateObject private var ink = InkController()

    // Eraser (photos and strokes)
    @State private var eraserOn = false
    @State private var eraserFromPalette = false
    @State private var eraserPath: [CGPoint] = []
    /// True once the current rub has erased strokes (its single Undo step is recorded).
    @State private var eraserRubRecorded = false

    // Lasso & clipboard
    @State private var lassoOn = false
    @State private var lassoFromPalette = false
    @State private var lassoPoints: [CGPoint] = []
    @State private var lassoGesture: LassoGesture = .idle
    @State private var lassoMove: CGSize = .zero
    @State private var lassoSelection: LassoSelection?
    @State private var clipboard: CanvasClipboard?

    // Project-wide history
    @State private var undoStack: [HistoryState] = []
    @State private var redoStack: [HistoryState] = []

    // Sheets & dialogs
    @State private var portfolioTarget: PortfolioTarget?
    /// Text element being edited inline on the canvas (no sheet).
    @State private var editingTextID: UUID?
    @State private var imageTarget: EditTarget?
    @State private var shareItem: ShareItem?
    @State private var renamePageID: UUID?
    /// Slide being dragged in the page strip (drag-and-drop reorder).
    @State private var draggingPageID: UUID?
    @State private var renameText = ""
    @State private var deletePageID: UUID?
    @State private var toast: String?
    /// + Add Page: the Create New Canvas sheet (title + canvas type).
    @State private var showNewCanvas = false
    @State private var newPageName = ""
    /// Edits in this session: any change at all (decides whether a brand-new project is kept),
    /// and changes not yet captured in the live cover.
    @State private var didEdit = false
    @State private var coverDirty = false
    @State private var lastEditedPageID: UUID?
    /// Debounced cover snapshot (runs 2 s after edits settle, never mid-gesture or mid-typing).
    @State private var coverTask: Task<Void, Never>?
    @State private var openingTitle: String?
    /// Type chosen in the + Add Page menu (step 1); the name alert (step 2) creates the page.
    @State private var newPageKind: PageKind = .title

    private let minScale: CGFloat = 0.05
    private let maxScale: CGFloat = 4
    private let historyLimit = 60
    /// Eraser width (screen points) when not set by Apple's palette.
    private let defaultEraserWidth: CGFloat = 26

    /// The open project's working copy. Canvas edits land here, so only the canvas redraws while you
    /// draw, type or drag. It is written to the shared store when editing pauses (0.6 s), right away
    /// for page add / delete / reorder / rename and undo, and when you leave – so Studio, Inspiration,
    /// Portfolio and the slide thumbnails no longer re-render on every stroke or keystroke.
    @State private var working: CanvasProject?
    @State private var commitTask: Task<Void, Never>?

    private var projectBinding: Binding<CanvasProject> {
        Binding(
            get: { project },
            set: { newValue in
                working = newValue
                scheduleCommit()
            }
        )
    }
    private var project: CanvasProject { working ?? store.project(projectID) ?? CanvasProject.placeholder }
    /// Pages as last written to the store (the slide column redraws its thumbnails only at commits).
    private var committedPages: [CanvasPage] { store.project(projectID)?.pages ?? project.pages }
    private var pageIndex: Int? { project.pages.firstIndex { $0.id == currentPageID } }
    private var page: CanvasPage {
        if let index = pageIndex { return project.pages[index] }
        return CanvasPage(title: "")
    }
    private var selectedItem: BoardItem? { selection.flatMap { id in page.items.first { $0.id == id } } }
    private var visibleTools: [LeftTool] { LeftTool.allCases.filter { $0.isAvailable(on: page.kind) } }
    /// Panning, zooming and object gestures are off while drawing, erasing or using the lasso.
    private var boardInteractive: Bool { !isDrawing && !lassoOn && !eraserOn }
    private var eraserWidth: CGFloat { eraserFromPalette ? ink.eraserWidth : defaultEraserWidth }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            HStack(spacing: 0) {
                leftToolbar
                // [Tool rail] → [Pages] → [Canvas] → [Inspector]
                if isPagesExpanded {
                    PageStrip(
                        pages: committedPages,
                        currentPageID: currentPageID,
                        onSelect: { id in selectPage(id) },
                        onAddPage: { kind in
                            newPageKind = kind
                            newPageName = ""
                            showNewCanvas = true
                        },
                        onRename: { p in
                            renameText = p.title
                            renamePageID = p.id
                        },
                        onDuplicate: { p in duplicatePage(p.id) },
                        onAddToPortfolio: { p in addPageToPortfolio(p) },
                        onMove: { p, direction in movePage(p.id, by: direction) },
                        onReorder: { id, index, first in reorderPage(id, to: index, recordHistory: first) },
                        onDelete: { p in deletePageID = p.id },
                        draggingID: $draggingPageID
                    )
                    .transition(.move(edge: .leading).combined(with: .opacity))
                }
                if let panel = activePanel {
                    leftPanel(panel)
                        .frame(width: hSize == .compact ? 250 : 300)
                        .transition(.move(edge: .leading).combined(with: .opacity))
                        .zIndex(1)
                }
                canvasArea
                if showLayers {
                    ElementLayersPanel(page: page, selection: selection, actions: layerActions) {
                        showLayers = false
                    }
                    .frame(width: 250)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
                }
                if showLibrary {
                    LibraryPanel(tab: $libraryTab, onPlace: { ref in addImage(ref) }, onClose: { selectTool(nil) })
                        .frame(width: hSize == .compact ? 240 : 300)
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
        }
        .background(Theme.background.ignoresSafeArea())
        .animation(Motion.panel, value: showLayers)
        .onAppear {
            if project.pages.contains(where: { !$0.layers.isEmpty || !$0.drawing.isEmpty }) {
                store.updateProject(projectID) { project in
                    for index in project.pages.indices { project.pages[index].normalizeLayers() }
                }
            }
            if working == nil { working = store.project(projectID) }
            if currentPageID == nil { currentPageID = project.pages.first?.id }
            // Decode the opening page's photos in the background before they are drawn.
            ImageStore.prefetch(page.items.compactMap(\.image))
            if openingTitle == nil { openingTitle = project.title }
        }
        .onDisappear {
            commitInk()
            commitNow()
            coverTask?.cancel()
            refreshLiveCover()
            store.saveNow()
        }
        .onChange(of: currentPageID) { _, _ in
            editingTextID = nil
            // Decode the new page's photos in the background before they are drawn.
            ImageStore.prefetch(page.items.compactMap(\.image))
            selection = nil
            lassoSelection = nil
            eraserPath = []
            enforceToolAvailability()
            fitPending = true
            if viewportSize.width > 0 { fit(animated: false) }
        }
        .onChange(of: page.kind) { _, _ in enforceToolAvailability() }
        // Eraser picked (tool rail or Apple's palette): a short notice at the top of the canvas.
        // One tool at a time: switching tools also switches the drawing / erasing mode.
        .onChange(of: activeTool) { old, new in applyToolMode(from: old, to: new) }
        // Layers (top bar) opening closes the Pages panel.
        .onChange(of: showLayers) { _, on in if on && activeTool == .pages { selectTool(nil) } }
        .sheet(item: $portfolioTarget) { target in
            AddContentSheet(image: target.image, defaultTitle: target.title, projectTitle: project.title) { name in
                toast = "Added to \(name)"
            }
        }
        .sheet(item: $imageTarget) { target in
            ImageChoiceSheet { ref in setImage(target.id, ref) }
        }
        .sheet(item: $shareItem) { item in
            ShareSheet(items: [item.url])
        }
        .fullScreenCover(item: $editingPicture) { target in
            if let item = page.items.first(where: { $0.id == target.id }) {
                ImageEditorView(item: item, onCancel: { editingPicture = nil }, onDone: { result in
                    applyEdit(target.id, result)
                    editingPicture = nil
                })
            } else {
                Color.clear.onAppear { editingPicture = nil }
            }
        }
        .fullScreenCover(isPresented: $showPresent) {
            PresentView(project: project, startPageID: currentPageID) { showPresent = false }
        }
        .confirmationDialog("Use this template?", isPresented: Binding(get: { pendingTemplate != nil }, set: { if !$0 { pendingTemplate = nil } }), titleVisibility: .visible) {
            Button("Replace this page") {
                if let template = pendingTemplate { applyTemplate(template, replace: true) }
                pendingTemplate = nil
            }
            Button("Add as new page") {
                if let template = pendingTemplate { applyTemplate(template, replace: false) }
                pendingTemplate = nil
            }
            Button("Cancel", role: .cancel) { pendingTemplate = nil }
        } message: {
            Text("This page already has content.")
        }
        .alert("Rename Page", isPresented: Binding(get: { renamePageID != nil }, set: { if !$0 { renamePageID = nil } })) {
            TextField("Page name", text: $renameText)
                .textInputAutocapitalization(.words)
            Button("Save") {
                let name = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
                if let id = renamePageID, !name.isEmpty {
                    mutatePages { pages in
                        if let index = pages.firstIndex(where: { $0.id == id }) { pages[index].rename(to: name) }
                    }
                }
                renamePageID = nil
            }
            Button("Cancel", role: .cancel) { renamePageID = nil }
        }
        // + Add Page: a simple name prompt; the page is added as soon as you confirm.
        .alert("New \(newPageKind.addMenuName) Page", isPresented: $showNewCanvas) {
            TextField("Page name", text: $newPageName)
                .textInputAutocapitalization(.words)
            Button("Add") {
                addPage(newPageKind, title: newPageName)
                newPageName = ""
            }
            Button("Cancel", role: .cancel) { newPageName = "" }
        } message: {
            Text("Name your new page.")
        }
        .confirmationDialog("Delete this page?", isPresented: Binding(get: { deletePageID != nil }, set: { if !$0 { deletePageID = nil } }), titleVisibility: .visible) {
            Button("Delete Page", role: .destructive) {
                if let id = deletePageID { deletePage(id) }
                deletePageID = nil
            }
            Button("Cancel", role: .cancel) { deletePageID = nil }
        }
        .toast($toast)
    }

    // MARK: - Top bar (no Done – everything saves automatically)

    private var topBar: some View {
        HStack(spacing: 12) {
            Button { close() } label: {
                Image(systemName: "arrow.left")
                    .font(.system(size: 19, weight: .semibold))
                    .frame(width: 44, height: 44)
            }
            .liquidGlassButton(cornerRadius: 22, iconOnly: true)
            .accessibilityLabel("Back to projects")
            .accessibilityHint("Your changes are saved automatically")

            TextField("Project name", text: projectBinding.title)
                .font(.system(size: 24, weight: .bold))
                .foregroundStyle(Theme.ink)
                .textFieldStyle(.plain)
                .frame(maxWidth: 320, alignment: .leading)
                .accessibilityLabel("Project name")

            Spacer(minLength: 12)

            HStack(spacing: 8) {
                topIcon("arrow.uturn.backward", label: "Undo", enabled: !undoStack.isEmpty, action: undo)
                topIcon("arrow.uturn.forward", label: "Redo", enabled: !redoStack.isEmpty, action: redo)
            }
            Menu {
                Button { exportPDF() } label: { Label("Export as PDF", systemImage: "doc.richtext") }
            } label: {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 19, weight: .regular))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 44, height: 44)
                    .liquidGlass(cornerRadius: 22)
            }
            .accessibilityLabel("Share")
            topIcon("play.rectangle", label: "Present", action: present)
            topIcon("square.3.layers.3d", label: "Layers", active: showLayers) {
                showLayers.toggle()
            }
            Button { addCurrentToPortfolio() } label: {
                HStack(spacing: 7) {
                    Image(systemName: "rectangle.stack.badge.plus")
                        .font(.system(size: 17, weight: .medium))
                    if hSize != .compact {
                        Text("Add to Portfolio")
                            .font(.system(size: 15, weight: .semibold))
                    }
                }
            }
            .liquidGlassButton(tint: Theme.primary, cornerRadius: 22)
            .accessibilityLabel("Add to Portfolio")
            .accessibilityHint("Adds the selected frame, or this page, to a portfolio")
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 8)
        .background(Theme.background)
    }

    private func topIcon(_ name: String, label: String, enabled: Bool = true, active: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name)
                .font(.system(size: 19, weight: .regular))
                .foregroundStyle(active ? Theme.softWhite : Theme.ink)
                .frame(width: 44, height: 44)
        }
        .buttonStyle(LiquidGlassButtonStyle(tint: active ? Theme.primary : nil, cornerRadius: 22, iconOnly: true))
        .disabled(!enabled)
        .accessibilityLabel(label)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    // MARK: - Left toolbar

    private var leftToolbar: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 6) {
                ForEach(visibleTools) { tool in
                    toolbarButton(tool.rawValue, icon: tool.icon, active: activeTool == StudioTool(tool)) {
                        tapTool(StudioTool(tool))
                    }
                }
                Rectangle()
                    .fill(Theme.softWhite.opacity(0.25))
                    .frame(height: 1)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                toolbarButton("Pages (\(project.pages.count))", icon: "rectangle.on.rectangle", active: activeTool == .pages) {
                    tapTool(.pages)
                }
                .accessibilityHint(isPagesExpanded ? "Hides the pages" : "Shows the project's pages")
            }
            .padding(.vertical, 18)
            .padding(.horizontal, 10)
        }
        .frame(width: 98)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(
            UnevenRoundedRectangle(topLeadingRadius: 0, bottomLeadingRadius: 0, bottomTrailingRadius: 0, topTrailingRadius: 26, style: .continuous)
                .fill(Theme.sidebar)
                .ignoresSafeArea(edges: .bottom)
        )
    }


    private func toolbarButton(_ title: String, icon: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 7) {
                Image(systemName: icon)
                    .font(.system(size: 24, weight: .light))
                Text(title)
                    .font(.system(size: 13, weight: .regular))
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
            }
            .foregroundStyle(Theme.softWhite.opacity(active ? 1 : 0.82))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            // Flat rail: icons and labels sit straight on the purple sidebar; only the active tool
            // gets a subtle tint (no glass boxes, borders or shadows).
            .background(active ? Theme.softWhite.opacity(0.14) : Color.clear, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    @ViewBuilder
    private func leftPanel(_ panel: LeftTool) -> some View {
        if panel == .mannequin {
            MannequinPanel(
                selectedType: MannequinType.from(key: selectedItem?.mannequinType),
                onBodies: { type, views in addMannequins(type, views) },
                onSwitchType: { type in switchMannequin(type: type) },
                onGarment: { option in addGarment(option) },
                onClose: closePanel
            )
        } else if panel == .tools {
            SketchToolsPanel(
                symmetryOn: symmetryOn,
                lassoOn: lassoOn,
                hasSelection: effectiveSelection != nil,
                canPaste: !(clipboard?.isEmpty ?? true),
                selectionLabel: selectionLabel,
                actions: sketchToolActions,
                onClose: closePanel
            )
        } else {
            ToolPanel(
                tool: panel,
                currentColor: currentColor,
                highlightedTemplateID: highlightedTemplateID,
                actions: panelActions,
                onClose: closePanel
            )
        }
    }

    // MARK: - Canvas area

    private var canvasArea: some View {
        GeometryReader { geo in
            ZStack {
                viewport

                VStack {
                    Group {
                        // No pop-up bar while drawing or erasing – tap Draw / Eraser on the rail to finish.
                        if eraserOn {
                            EmptyView()
                        } else if lassoOn || lassoSelection != nil {
                            lassoBar
                        } else if isDrawing {
                            EmptyView()
                        } else if let item = selectedItem {
                            contextBar(item)
                        } else if showsPinnedPageBar {
                            pageBar
                        }
                    }
                    .padding(.top, 14)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    Spacer()
                }

                VStack {
                    Spacer()
                    ZStack(alignment: .bottom) {
                        HStack {
                            Spacer()
                            zoomControls
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 18)
                }
            }
        }
    }

    // MARK: Viewport (infinite canvas)

    private var viewport: some View {
        ZoomPanBoard(
            scale: $scale,
            offset: $offset,
            interactive: boardInteractive,
            background: page.background,
            backdrop: page.backdropColor,
            minScale: minScale,
            maxScale: maxScale,
            content: boardContent.equatable(),
            foreground: foreground,
            screenOverlay: { s, off in screenOverlay(scale: s, offset: off) },
            onTapEmpty: {
                collapsePages()
                // Tapping outside the text box commits it and leaves text editing.
                endTextEditing()
                selection = nil
                lassoSelection = nil
            },
            onSize: { size in
                viewportSize = size
                if fitPending { fit(animated: false) }
            },
            onDrop: { providers, location in handleDrop(providers, at: location) },
            onInteraction: { collapsePages() }
        )
    }

    private var boardContent: BoardContentView {
        BoardContentView(
            page: page,
            scale: scale,
            selection: selection,
            interactive: boardInteractive,
            erasingItemID: nil,
            eraseStroke: [],
            eraseWidth: 0,
            editingTextID: editingTextID,
            callbacks: BoardCallbacks(
                select: { item in selectItem(item) },
                move: { id, delta in moveItem(id, by: delta) },
                resize: { id, size in resizeItem(id, to: size) },
                rotate: { id, angle in setRotation(id, angle, record: true) },
                doubleTap: { item in doubleTap(item) },
                textBinding: { id in liveTextBinding(id) },
                endTextEditing: { endTextEditing() }
            )
        )
    }

    /// Screen-space layers above the board: PencilKit while drawing, then the lasso and the eraser
    /// (they sit above PencilKit, so the palette's lasso and eraser use them).
    private var foreground: some View {
        ZStack {
            if isDrawing {
                InkOverlay(controller: ink, pencilOnly: store.data.pencilOnly)
                    .allowsHitTesting(activeTool == .draw || activeTool == .eraser)
            }
            if lassoOn {
                lassoCapture
            }
            if eraserOn {
                eraseCapture
            }
        }
    }

    /// Drawn with the live pan / zoom: the lasso selection box and the movable mirror line.
    @ViewBuilder
    private func screenOverlay(scale s: CGFloat, offset off: CGSize) -> some View {
        ZStack(alignment: .topLeading) {
            if let selected = lassoSelection, let bounds = page.bounds(of: selected) {
                let rect = CGRect(x: bounds.minX * s + off.width + lassoMove.width - 12,
                                  y: bounds.minY * s + off.height + lassoMove.height - 12,
                                  width: bounds.width * s + 24, height: bounds.height * s + 24)
                Rectangle()
                    .stroke(Theme.selection, style: StrokeStyle(lineWidth: 2, dash: [10, 6]))
                    .background(Theme.selection.opacity(0.06))
                    .frame(width: rect.width, height: rect.height)
                    .position(x: rect.midX, y: rect.midY)
                    .allowsHitTesting(false)
            }
            if symmetryOn && page.kind == .sketch {
                SymmetryAxisOverlay(
                    axisX: page.symmetryAxisX,
                    scale: s,
                    offset: off,
                    onMove: { x in moveSymmetryAxis(to: x) },
                    onReset: { moveSymmetryAxis(to: nil) }
                )
            }
        }
    }

    /// The eraser layer. Its trail lives in its own small view (EraserCaptureLayer), so rubbing does
    /// not redraw the whole canvas screen on every touch point; strokes are cut in small batches.
    private var eraseCapture: some View {
        EraserCaptureLayer(
            width: eraserWidth,
            onErase: { points in eraseStrokesLive(along: points) },
            onEnd: { points in
                // Photos are erased once, on lift (pixel work stays off the gesture path).
                commitEraser(points, strokesErasedLive: eraserRubRecorded)
                eraserRubRecorded = false
            }
        )
    }

    // MARK: Zoom controls

    private var zoomControls: some View {
        HStack(spacing: 14) {
            HStack(spacing: 0) {
                Button { zoom(by: 1 / 1.25) } label: { Image(systemName: "minus").frame(width: 48, height: 48) }
                    .accessibilityLabel("Zoom out")
                Text("\(Int((scale * 100).rounded()))%")
                    .font(.system(size: 17, weight: .medium))
                    .frame(width: 64)
                Button { zoom(by: 1.25) } label: { Image(systemName: "plus").frame(width: 48, height: 48) }
                    .accessibilityLabel("Zoom in")
            }
            .background(Theme.softWhite.opacity(0.92), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .shadow(color: Theme.darkPlum.opacity(0.1), radius: 8, y: 3)
            Button { fit(animated: true) } label: {
                Image(systemName: "viewfinder")
                    .frame(width: 48, height: 48)
                    .background(Theme.softWhite.opacity(0.92), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .shadow(color: Theme.darkPlum.opacity(0.1), radius: 8, y: 3)
            }
            .accessibilityLabel("Fit page to screen")
        }
        .font(.system(size: 18, weight: .medium))
        .foregroundStyle(Theme.ink)
        .buttonStyle(.plain)
    }

    // MARK: Context bar for the selected element

    private func contextBar(_ item: BoardItem) -> some View {
        HStack(spacing: 2) {
            if item.kind == .text {
                contextButton("Edit", icon: "character.cursor.ibeam") {
                    beginTextEditing(item.id)
                }
            }
            if item.kind == .photoFrame {
                contextButton("Replace", icon: "photo") { imageTarget = EditTarget(id: item.id) }
            }
            if let type = MannequinType.from(key: item.mannequinType) {
                Menu {
                    ForEach(MannequinType.allCases) { option in
                        Button { switchMannequin(type: option) } label: {
                            Label(option.rawValue, systemImage: option == type ? "checkmark" : "figure.stand")
                        }
                    }
                } label: {
                    contextLabel("Body Type", icon: "figure.stand", tint: nil)
                }
                Menu {
                    ForEach(MannequinView.allCases) { view in
                        Button { switchMannequin(view: view) } label: {
                            Label(view.rawValue, systemImage: view.key == item.mannequinView ? "checkmark" : "person.crop.rectangle")
                        }
                    }
                } label: {
                    contextLabel("View", icon: "arrow.triangle.2.circlepath", tint: nil)
                }
            }
            if item.kind == .image {
                contextButton("Edit", icon: "slider.horizontal.below.rectangle") { openEditor(item.id) }
            }
            if item.kind == .image || item.kind == .stroke {
                contextButton("Erase", icon: "eraser") { startErasing(item.id) }
            }
            if item.kind == .image, item.originalImage != nil {
                contextButton("Restore", icon: "arrow.counterclockwise") { restoreImage(item.id) }
            }
            if item.kind == .text {
                Button {
                    styleEditRecorded = false
                    showTextStyle = true
                } label: {
                    contextLabel("Text Style", icon: "textformat", tint: Color(hex: item.colorHex))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Text style")
                .popover(isPresented: $showTextStyle, arrowEdge: .top) {
                    if let current = selectedItem, current.kind == .text {
                        TextStylePanel(item: current) { change in editSelectedText(change) }
                            .presentationCompactAdaptation(.popover)
                    }
                }
            }
            if item.kind == .artboard {
                pageBackgroundButton
            }
            if ([.shape, .swatch, .sticker] as [BoardItemKind]).contains(item.kind) {
                Menu {
                    ForEach(ElementLibrary.palette, id: \.hex) { swatch in
                        Button(swatch.name) { applyColor(swatch.hex) }
                    }
                } label: {
                    contextLabel("Colour", icon: "paintpalette", tint: Color(hex: item.colorHex))
                }
            }
            if item.kind != .artboard {
                contextButton("Mirror", icon: "arrow.left.and.right.righttriangle.left.righttriangle.right") { mirrorSelection(horizontal: true) }
                contextButton("Copy", icon: "doc.on.doc") { copySelection() }
            }
            contextButton("Duplicate", icon: "plus.square.on.square") { duplicate(item.id) }
            contextButton("Opacity", icon: "circle.lefthalf.filled") { showLayers = true }
            Menu {
                Button { restack(item.id, .front) } label: { Label("Bring to Front", systemImage: "square.3.layers.3d.top.filled") }
                Button { restack(item.id, .forward) } label: { Label("Bring Forward", systemImage: "square.2.layers.3d.top.filled") }
                Button { restack(item.id, .backward) } label: { Label("Send Backward", systemImage: "square.2.layers.3d.bottom.filled") }
                Button { restack(item.id, .back) } label: { Label("Send to Back", systemImage: "square.3.layers.3d.bottom.filled") }
                Button { toggleLock(item.id) } label: {
                    Label(item.isLocked ? "Unlock" : "Lock", systemImage: item.isLocked ? "lock.open" : "lock")
                }
                if item.kind != .artboard {
                    Button { mirrorSelection(horizontal: false) } label: { Label("Mirror Vertically", systemImage: "arrow.up.and.down.righttriangle.up.righttriangle.down") }
                }
                if item.kind == .image {
                    Button { imageTarget = EditTarget(id: item.id) } label: { Label("Replace Picture", systemImage: "photo") }
                }
            } label: {
                contextLabel("Arrange", icon: "square.3.layers.3d", tint: nil)
            }
            contextButton("Delete", icon: "trash", destructive: true) { delete(item.id) }
        }
        .padding(6)
        .floatingBar()
    }

    /// Story, Moodboard and Sketch share one background model (CanvasStudio 9): the top stays clear
    /// and the background is edited by tapping the slide (the frame's context bar has Background).
    /// Only pages without a frame keep the small page bar so their backdrop can still be changed.
    private var showsPinnedPageBar: Bool {
        switch page.kind {
        case .title, .moodboard, .sketch: return !page.hasFrame
        case .blank: return true
        }
    }

    /// Shown when nothing is selected: the slide's own settings (Canva's "Background").
    private var pageBar: some View {
        HStack(spacing: 2) {
            pageBackgroundButton
        }
        .padding(6)
        .floatingBar()
    }

    private var pageBackgroundHex: String {
        page.items.filter { $0.kind == .artboard }.min { $0.z < $1.z }?.colorHex ?? page.backgroundHex ?? "FAF6F8"
    }

    private var pageBackgroundButton: some View {
        Button {
            styleEditRecorded = false
            showPageBackground = true
        } label: {
            contextLabel("Background", icon: "square.fill.on.square", tint: Color(hex: pageBackgroundHex))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Page background")
        .popover(isPresented: $showPageBackground, arrowEdge: .top) {
            PageBackgroundPanel(
                colorHex: pageBackgroundHex,
                paper: page.paper ?? .none,
                onColor: { hex in setPageBackground(hex: hex) },
                onPaper: { texture in setPageBackground(paper: texture) }
            )
            .presentationCompactAdaptation(.popover)
        }
    }

    private func contextButton(_ title: String, icon: String, destructive: Bool = false, enabled: Bool = true, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            contextLabel(title, icon: icon, tint: nil, destructive: destructive)
                .opacity(enabled ? 1 : 0.35)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(title)
    }

    private func contextLabel(_ title: String, icon: String, tint: Color?, destructive: Bool = false) -> some View {
        VStack(spacing: 3) {
            ZStack {
                Image(systemName: icon).font(.system(size: 16, weight: .medium))
                if let tint = tint {
                    Circle().fill(tint).frame(width: 9, height: 9)
                        .overlay(Circle().stroke(Color.white, lineWidth: 1.5))
                        .offset(x: 11, y: 9)
                }
            }
            Text(title).font(.system(size: 10, weight: .medium)).lineLimit(1).minimumScaleFactor(0.8)
        }
        .foregroundStyle(destructive ? Color.red.opacity(0.85) : Theme.ink)
        .frame(width: 58, height: 46)
        .contentShape(Rectangle())
    }

    // MARK: Lasso bar & capture

    private var selectionLabel: String {
        if let selected = lassoSelection, !selected.isEmpty {
            let n = selected.itemIDs.count
            return "\(n) element\(n == 1 ? "" : "s") selected"
        }
        if effectiveSelection != nil { return "1 element selected" }
        return lassoOn ? "Draw a loop on the canvas to select" : "Nothing selected"
    }

    private var lassoBar: some View {
        let hasSelection = effectiveSelection != nil
        return HStack(spacing: 2) {
            HStack(spacing: 8) {
                Image(systemName: "lasso")
                    .font(.system(size: 16, weight: .semibold))
                Text(selectionLabel)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 12)
            contextButton("Mirror ↔", icon: "arrow.left.and.right.righttriangle.left.righttriangle.right", enabled: hasSelection) { mirrorSelection(horizontal: true) }
            contextButton("Mirror ↕", icon: "arrow.up.and.down.righttriangle.up.righttriangle.down", enabled: hasSelection) { mirrorSelection(horizontal: false) }
            contextButton("Copy", icon: "doc.on.doc", enabled: hasSelection) { copySelection() }
            contextButton("Paste", icon: "doc.on.clipboard", enabled: !(clipboard?.isEmpty ?? true)) { pasteClipboard() }
            contextButton("Duplicate", icon: "plus.square.on.square", enabled: hasSelection) { duplicateSelection() }
            contextButton("Delete", icon: "trash", destructive: true, enabled: hasSelection) { deleteSelection() }
            Button { endLasso() } label: {
                Text("Done")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.softWhite)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Theme.primary, in: Capsule())
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 6)
        }
        .padding(6)
        .floatingBar()
    }

    /// Captures the lasso loop in screen space. Dragging inside the current selection moves it.
    private var lassoCapture: some View {
        ZStack(alignment: .topLeading) {
            Color.clear.contentShape(Rectangle())
            if lassoPoints.count > 1 {
                Path { path in path.addLines(lassoPoints) }
                    .stroke(Theme.primary, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round, dash: [8, 6]))
                Path { path in
                    path.addLines(lassoPoints)
                    path.closeSubpath()
                }
                .fill(Theme.paleMauve.opacity(0.18))
            }
        }
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .local)
                .onChanged { value in
                    if lassoGesture == .idle {
                        let start = screenToBoard(value.startLocation)
                        if let selected = lassoSelection, let bounds = page.bounds(of: selected),
                           bounds.insetBy(dx: -24 / max(scale, 0.01), dy: -24 / max(scale, 0.01)).contains(start) {
                            lassoGesture = .moving
                        } else {
                            lassoGesture = .drawing
                            lassoPoints = [value.startLocation]
                        }
                    }
                    switch lassoGesture {
                    case .moving: lassoMove = value.translation
                    case .drawing: lassoPoints.append(value.location)
                    case .idle: break
                    }
                }
                .onEnded { value in
                    if lassoGesture == .moving {
                        moveLassoSelection(by: CGSize(width: value.translation.width / max(scale, 0.01), height: value.translation.height / max(scale, 0.01)))
                    } else {
                        finishLasso()
                    }
                    lassoGesture = .idle
                    lassoMove = .zero
                    lassoPoints = []
                }
        )
    }

    // MARK: Eraser bar & drawing hint

    // MARK: - Panel wiring

    private var panelActions: PanelActions {
        PanelActions(
            applyTemplate: { template in requestTemplate(template) },
            addImage: { ref in addImage(ref) },
            addText: { text, style, size in addText(text, style: style, size: size) },
            addArtboard: { size in addArtboard(size) },
            addPhotoFrame: { style in addPhotoFrame(style) }
        )
    }

    private var sketchToolActions: SketchToolActions {
        SketchToolActions(
            toggleSymmetry: { toggleSymmetry() },
            toggleLasso: { toggleLasso() },
            mirrorHorizontal: { mirrorSelection(horizontal: true) },
            mirrorVertical: { mirrorSelection(horizontal: false) },
            copy: { copySelection() },
            paste: { pasteClipboard() },
            duplicate: { duplicateSelection() },
            delete: { deleteSelection() }
        )
    }

    private var layerActions: ElementLayerActions {
        ElementLayerActions(
            select: { id in
                selection = id
                lassoSelection = nil
            },
            reorder: { ids in
                mutatePage { page in page.restack(topFirst: ids) }
            },
            toggleHidden: { id in
                mutatePage { page in
                    if let index = page.items.firstIndex(where: { $0.id == id }) {
                        page.items[index].isHidden = page.items[index].hidden ? nil : true
                    }
                }
                if selectedItem?.hidden == true { selection = nil }
            },
            toggleLock: { id in toggleLock(id) },
            editBegan: { pushHistory() },
            setOpacity: { id, value in
                mutatePage(record: false) { page in
                    if let index = page.items.firstIndex(where: { $0.id == id }) {
                        page.items[index].opacity = value >= 0.999 ? nil : max(0, value)
                    }
                }
            },
            setRotation: { id, value in setRotation(id, value, record: false) },
            duplicate: { id in duplicate(id) },
            mergeDown: { id in mergeDown(id) },
            delete: { id in delete(id) }
        )
    }

    /// Rail tap: select this tool (everything else deselects), or deselect it if it was selected.
    private func tapTool(_ tool: StudioTool) {
        selectTool(activeTool == tool ? nil : tool)
    }

    private func selectTool(_ tool: StudioTool?) {
        guard activeTool != tool else { return }
        withAnimation(.easeInOut(duration: 0.18)) { activeTool = tool }
    }

    /// Keeps the drawing / erasing modes in step with `activeTool`.
    private func applyToolMode(from old: StudioTool?, to new: StudioTool?) {
        if old == .draw, new != .draw { commitInk() }
        if old == .eraser, new != .eraser, eraserOn { endEraser() }
        if new == .draw, !isDrawing { startInk() }
        if new == .eraser, !eraserOn { startErasing(nil) }
        if new != nil, new != .draw, lassoFromPalette { endLasso() }
    }

    private func closePanel() {
        if activeTool?.panel != nil { selectTool(nil) }
    }

    /// Tapping the canvas, or selecting / dragging an element, closes open panels and popovers
    /// (Draw and Eraser stay on until you tap them again).
    /// Closes the open panel when you start working on the board. No animation: an animated width
    /// change would re-lay-out the whole board for every frame of the slide, right as you pan or drag.
    private func collapsePages() {
        guard let tool = activeTool, tool != .draw, tool != .eraser else { return }
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { activeTool = nil }
    }

    /// Templates only on Moodboard pages; Tools and Mannequin only on Sketch pages.
    private func enforceToolAvailability() {
        if let panel = activePanel, !panel.isAvailable(on: page.kind) { selectTool(nil) }
        if page.kind != .sketch {
            symmetryOn = false
            if lassoOn { endLasso() }
        }
    }

    // MARK: - Mutations & project-wide history

    private func mutatePage(record: Bool = true, _ change: (inout CanvasPage) -> Void) {
        guard let index = pageIndex else { return }
        if record { pushHistory() }
        var updated = project.pages[index]
        change(&updated)
        guard updated != project.pages[index] else { return }
        projectBinding.wrappedValue.pages[index] = updated
        noteEdit(pageID: updated.id)
    }

    private func mutatePages(record: Bool = true, _ change: (inout [CanvasPage]) -> Void) {
        if record { pushHistory() }
        var pages = project.pages
        change(&pages)
        guard pages != project.pages else { return }
        projectBinding.wrappedValue.pages = pages
        noteEdit(pageID: currentPageID)
        // Page add / delete / reorder / rename: the slide column shows it at once.
        commitNow()
    }

    /// Writes the working copy to the store after a short pause in editing.
    private func scheduleCommit() {
        commitTask?.cancel()
        commitTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 600_000_000)
            guard !Task.isCancelled else { return }
            commitNow()
        }
    }

    /// Writes the working pages and title to the store now (cover and other fields stay the store's own).
    private func commitNow() {
        commitTask?.cancel()
        commitTask = nil
        guard let working = working, let stored = store.project(projectID) else { return }
        guard stored.pages != working.pages || stored.title != working.title else { return }
        store.updateProject(projectID) { project in
            project.pages = working.pages
            project.title = working.title
        }
    }

    private func noteEdit(pageID: UUID?) {
        didEdit = true
        coverDirty = true
        if let pageID = pageID { lastEditedPageID = pageID }
        // The cover snapshot is taken when you leave the canvas (close / disappear), not mid-session:
        // rendering a whole slide on the main thread every few seconds caused hitches while working.
    }

    /// Restarts the 2 s idle timer for the cover snapshot.
    private func scheduleCoverRefresh() {
        coverTask?.cancel()
        coverTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            guard !Task.isCancelled else { return }
            refreshLiveCoverWhenIdle()
        }
    }

    /// Still typing inline, drawing or erasing? Wait for the next pause (or leaving the canvas).
    private func refreshLiveCoverWhenIdle() {
        if editingTextID != nil || isDrawing || eraserOn || lassoOn {
            scheduleCoverRefresh()
            return
        }
        refreshLiveCover()
    }

    /// Snapshot of the most recently edited slide → the project's cover (unless Edit Cover pinned one).
    private func refreshLiveCover() {
        guard coverDirty else { return }
        coverDirty = false
        let pageID = lastEditedPageID ?? currentPageID
        guard let target = project.pages.first(where: { $0.id == pageID }) else { return }
        LiveCover.update(store: store, projectID: projectID, page: target)
    }

    /// Records the current state of every page (cheap: pages share storage until changed).
    private func pushHistory() {
        undoStack.append(HistoryState(pages: project.pages, pageID: currentPageID))
        if undoStack.count > historyLimit { undoStack.removeFirst() }
        redoStack.removeAll()
    }

    private func undo() {
        guard let previous = undoStack.popLast() else { return }
        redoStack.append(HistoryState(pages: project.pages, pageID: currentPageID))
        restore(previous)
    }

    private func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(HistoryState(pages: project.pages, pageID: currentPageID))
        restore(next)
    }

    private func restore(_ state: HistoryState) {
        projectBinding.wrappedValue.pages = state.pages
        commitNow()
        if let id = state.pageID, state.pages.contains(where: { $0.id == id }) {
            if id != currentPageID { currentPageID = id }
        } else if !state.pages.contains(where: { $0.id == currentPageID }) {
            currentPageID = state.pages.first?.id
        }
        lassoSelection = nil
        if let id = selection, !page.items.contains(where: { $0.id == id }) { selection = nil }
    }

    private func itemBinding(_ id: UUID) -> Binding<BoardItem> {
        Binding(
            get: { page.items.first { $0.id == id } ?? BoardItem(kind: .text, x: 0, y: 0, w: 1, h: 1) },
            set: { newValue in
                mutatePage(record: false) { page in
                    if let index = page.items.firstIndex(where: { $0.id == id }) { page.items[index] = newValue }
                }
            }
        )
    }

    // MARK: Elements

    private func selectItem(_ item: BoardItem) {
        guard boardInteractive else { return }
        collapsePages()
        if editingTextID != item.id { endTextEditing() }
        selection = item.id
        lassoSelection = nil
    }

    /// Every new element goes on top of the stack (one undo step).
    private func insert(_ newItems: [BoardItem], select: Bool = true) {
        guard !newItems.isEmpty else { return }
        mutatePage { page in
            var z = page.topZ
            for var item in newItems {
                z += 1
                item.z = z
                item.layerID = nil
                page.items.append(item)
            }
        }
        if select { selection = newItems.last?.id }
        Haptics.tap(store.data.haptics)
    }

    private func addImage(_ ref: ImageRef, at point: CGPoint? = nil) {
        let c = point.map { (x: Double($0.x), y: Double($0.y)) } ?? viewCenterInBoard()
        let aspect = Double(ImageStore.aspectRatio(for: ref))
        let w = 440.0
        var item = BoardItem(kind: .image, x: c.x, y: c.y, w: w, h: w / max(aspect, 0.2))
        item.image = ref
        // Keep the link back to the Inspiration reference / extracted element it came from.
        let lineage = store.lineage(for: ref)
        item.sourceReferenceID = lineage.referenceID
        item.sourceElementID = lineage.elementID
        insert([item])
    }

    private func addText(_ text: String, style: TextStyleKind, size: Double) {
        let c = viewCenterInBoard()
        let isBody = style == .body
        let w = isBody ? 620 : min(1400, max(320, Double(text.count) * size * (style == .spacedCaps ? 0.85 : 0.62)))
        let h = isBody ? size * 4.2 : size * 1.45
        var item = BoardItem(kind: .text, x: c.x, y: c.y, w: w, h: h)
        item.text = text
        item.textStyle = style
        item.fontSize = size
        item.colorHex = currentColor
        insert([item])
    }

    private func addArtboard(_ size: CGSize) {
        let c = viewCenterInBoard()
        var item = BoardItem(kind: .artboard, x: c.x, y: c.y, w: Double(size.width), h: Double(size.height))
        item.colorHex = "FFFFFF"
        insert([item])
        fitPending = true
        fit(animated: true)
    }

    private func addPhotoFrame(_ style: FrameStyle) {
        let c = viewCenterInBoard()
        let isRound = style == .circle
        var item = BoardItem(kind: .photoFrame, x: c.x, y: c.y, w: isRound ? 360 : 380, h: isRound ? 360 : 460)
        item.frameStyle = style
        insert([item])
        imageTarget = EditTarget(id: item.id)
    }

    /// Each finished stroke (screen coordinates) becomes its own element on top – plus its mirror
    /// image when Symmetry is on. One undo step per stroke.
    private func addStrokes(_ strokes: [PKStroke]) {
        let toBoard = boardToScreen.inverted()
        var elements: [BoardItem] = []
        for stroke in strokes {
            var boardStroke = stroke
            boardStroke.transform = stroke.transform.concatenating(toBoard)
            if let element = CanvasPage.strokeElement(from: boardStroke) { elements.append(element) }
            if symmetryOn && page.kind == .sketch {
                var mirrored = boardStroke
                mirrored.transform = boardStroke.transform.concatenating(CanvasGeometry.mirror(around: CGPoint(x: page.symmetryAxisX, y: 0), horizontal: true))
                if let element = CanvasPage.strokeElement(from: mirrored) { elements.append(element) }
            }
        }
        insert(elements, select: false)
    }

    /// Live text styling from the Text Style popover. The first change records one Undo step.
    private func editSelectedText(_ change: (inout BoardItem) -> Void) {
        guard let id = selection else { return }
        mutatePage(record: !styleEditRecorded) { page in
            if let index = page.items.firstIndex(where: { $0.id == id }) { change(&page.items[index]) }
        }
        styleEditRecorded = true
    }

    /// Page (slide) background: the colour / paper go on every frame of the page, so they fill
    /// the whole slide; pages without a frame show them behind their content.
    private func setPageBackground(hex: String? = nil, paper: PaperTexture? = nil) {
        mutatePage(record: !styleEditRecorded) { page in
            if let hex = hex { page.backgroundHex = hex }
            if let paper = paper { page.paper = paper == .none ? nil : paper }
            for index in page.items.indices where page.items[index].kind == .artboard {
                if let hex = hex { page.items[index].colorHex = hex }
                if let paper = paper { page.items[index].paper = paper == .none ? nil : paper }
            }
        }
        styleEditRecorded = true
    }

    private func applyColor(_ hex: String) {
        guard let id = selection else { return }
        mutatePage { page in
            if let index = page.items.firstIndex(where: { $0.id == id }) { page.items[index].colorHex = hex }
        }
    }

    private func setImage(_ id: UUID, _ ref: ImageRef) {
        mutatePage { page in
            guard let index = page.items.firstIndex(where: { $0.id == id }) else { return }
            page.items[index].image = ref
            page.items[index].originalImage = nil
            page.items[index].mannequinType = nil
            page.items[index].mannequinView = nil
            if page.items[index].kind == .image {
                let aspect = Double(ImageStore.aspectRatio(for: ref))
                page.items[index].h = page.items[index].w / max(aspect, 0.2)
            }
        }
    }

    private func moveItem(_ id: UUID, by delta: CGSize) {
        collapsePages()
        mutatePage { page in
            guard let index = page.items.firstIndex(where: { $0.id == id }), !page.items[index].isLocked else { return }
            let moving = page.items[index]
            var ids: Set<UUID> = [id]
            if moving.kind == .artboard {
                // A frame carries the unlocked elements stacked above it.
                let rect = moving.frame
                for other in page.items where other.id != id && other.z > moving.z && !other.isLocked && rect.contains(CGPoint(x: other.x, y: other.y)) {
                    ids.insert(other.id)
                }
            }
            for i in page.items.indices where ids.contains(page.items[i].id) {
                page.items[i].x += Double(delta.width)
                page.items[i].y += Double(delta.height)
            }
        }
        selection = id
    }

    private func resizeItem(_ id: UUID, to newSize: CGSize) {
        mutatePage { page in
            guard let index = page.items.firstIndex(where: { $0.id == id }), !page.items[index].isLocked else { return }
            let left = page.items[index].x - page.items[index].w / 2
            let top = page.items[index].y - page.items[index].h / 2
            page.items[index].w = Double(newSize.width)
            page.items[index].h = Double(newSize.height)
            page.items[index].x = left + Double(newSize.width) / 2
            page.items[index].y = top + Double(newSize.height) / 2
        }
    }

    /// Free rotation (0–360°, no snapping) from the handle or the Layers slider.
    private func setRotation(_ id: UUID, _ angle: Double, record: Bool) {
        var value = angle.truncatingRemainder(dividingBy: 360)
        if value < 0 { value += 360 }
        mutatePage(record: record) { page in
            guard let index = page.items.firstIndex(where: { $0.id == id }) else { return }
            page.items[index].rotation = value
        }
    }

    private func doubleTap(_ item: BoardItem) {
        guard boardInteractive else { return }
        selection = item.id
        switch item.kind {
        case .text:
            beginTextEditing(item.id)
        case .image:
            openEditor(item.id)
        case .photoFrame:
            imageTarget = EditTarget(id: item.id)
        default:
            break
        }
    }

    // MARK: Inline text editing

    /// Starts editing a text element right on the canvas (one Undo step for the whole edit).
    private func beginTextEditing(_ id: UUID) {
        collapsePages()
        guard editingTextID != id,
              let item = page.items.first(where: { $0.id == id }), item.kind == .text, !item.isLocked else { return }
        endTextEditing()
        selection = id
        pushHistory()
        editingTextID = id
    }

    /// Live text of the element being edited: every keystroke updates the element on the canvas.
    private func liveTextBinding(_ id: UUID) -> Binding<String> {
        Binding(
            get: { page.items.first { $0.id == id }?.text ?? "" },
            set: { value in
                mutatePage(record: false) { page in
                    if let index = page.items.firstIndex(where: { $0.id == id }) { page.items[index].text = value }
                }
            }
        )
    }

    /// Commits the inline edit: leaves editing mode and grows the box downwards if the lines no longer fit.
    private func endTextEditing() {
        guard let id = editingTextID else { return }
        editingTextID = nil
        mutatePage(record: false) { page in
            guard let index = page.items.firstIndex(where: { $0.id == id }) else { return }
            var item = page.items[index]
            let lines = max(1, item.text.components(separatedBy: "\n").count)
            let needed = item.fontSize * 1.32 * Double(lines) + (item.textBackgroundHex == nil ? 0 : 2 * (item.textPadding ?? 0))
            if item.h < needed {
                item.y += (needed - item.h) / 2
                item.h = needed
                page.items[index] = item
            }
        }
    }

    private func duplicate(_ id: UUID) {
        guard let original = page.items.first(where: { $0.id == id }) else { return }
        var copy = original
        copy.id = UUID()
        copy.x += 40
        copy.y += 40
        copy.isLocked = false
        copy.isHidden = nil
        insert([copy])
    }

    private enum StackMove { case front, forward, backward, back }

    private func restack(_ id: UUID, _ move: StackMove) {
        var ids = page.items.sorted { $0.z > $1.z }.map(\.id)
        guard let index = ids.firstIndex(of: id) else { return }
        ids.remove(at: index)
        switch move {
        case .front: ids.insert(id, at: 0)
        case .back: ids.append(id)
        case .forward: ids.insert(id, at: max(0, index - 1))
        case .backward: ids.insert(id, at: min(ids.count, index + 1))
        }
        mutatePage { page in page.restack(topFirst: ids) }
    }

    private func mergeDown(_ id: UUID) {
        let topFirst = page.items.sorted { $0.z > $1.z }
        guard let index = topFirst.firstIndex(where: { $0.id == id }), index + 1 < topFirst.count else { return }
        let below = topFirst[index + 1]
        var merged: UUID?
        mutatePage { page in merged = page.mergeStrokes(id, into: below.id) }
        if let merged = merged {
            selection = merged
            toast = "Strokes merged into one layer"
        }
    }

    private func delete(_ id: UUID) {
        mutatePage { page in page.items.removeAll { $0.id == id } }
        if selection == id { selection = nil }
    }

    private func toggleLock(_ id: UUID) {
        var nowLocked = false
        mutatePage { page in
            guard let index = page.items.firstIndex(where: { $0.id == id }) else { return }
            page.items[index].isLocked.toggle()
            nowLocked = page.items[index].isLocked
        }
        toast = nowLocked ? "Locked – it won't move (you can still erase it)" : "Unlocked"
    }

    // MARK: Eraser (photos and strokes)

    /// Turns the eraser on. With a photo or stroke selected, only that element is erased.
    private func startErasing(_ id: UUID?) {
        lassoOn = false
        lassoSelection = nil
        if let id = id { selection = id }
        eraserFromPalette = false
        eraserOn = true
        if isDrawing { ink.selectEraser() }
        // The rail shows Eraser (and nothing else).
        if activeTool != .eraser && !isDrawing { activeTool = .eraser }
        // Silent: no toast / banner when the eraser is selected.
    }

    private func endEraser() {
        eraserOn = false
        eraserPath = []
        if eraserFromPalette {
            eraserFromPalette = false
            ink.selectInk()
        } else if activeTool == .eraser {
            activeTool = nil
        }
    }

    /// Applies one eraser stroke (screen points) when the finger or Pencil lifts:
    /// • a selected photo or stroke: only that element;
    /// • otherwise: every stroke under the eraser is cut, or – if none – the topmost photo under it.
    /// Photos get real transparency (CGContext + clear blend mode); strokes are split. One undo step.
    /// Erases drawn strokes under one eraser segment immediately (screen points). The first change
    /// of a rub records one Undo step; the rest of the rub joins it.
    /// Cuts strokes under a short run of eraser points (screen) in ONE page change.
    private func eraseStrokesLive(along points: [CGPoint]) {
        guard scale > 0, let first = points.first else { return }
        if let target = selectedItem, target.kind == .image { return }   // a selected photo is erased on lift
        let radius = eraserWidth / 2 / scale
        let segment = points.count == 1 ? [screenToBoard(first), screenToBoard(first)] : points.map { screenToBoard($0) }
        let reach = segment.dropFirst().reduce(CGRect(origin: segment[0], size: .zero)) { $0.union(CGRect(origin: $1, size: .zero)) }
            .insetBy(dx: -radius, dy: -radius)
        let ids: Set<UUID>
        if let target = selectedItem, target.kind == .stroke {
            ids = [target.id]
        } else {
            ids = Set(page.items.filter { !$0.hidden && $0.kind == .stroke && ElementGeometry.boardBounds(of: $0).intersects(reach) }.map(\.id))
        }
        guard !ids.isEmpty else { return }
        var trial = page
        let whole = eraserFromPalette && ink.eraserIsVector
        guard trial.eraseStrokes(ids, along: segment, radius: radius, wholeStrokes: whole) else { return }
        mutatePage(record: !eraserRubRecorded) { page in page.items = trial.items }
        eraserRubRecorded = true
        if let id = selection, !page.items.contains(where: { $0.id == id }) { selection = nil }
    }

    private func commitEraser(_ path: [CGPoint], strokesErasedLive: Bool = false) {
        guard !path.isEmpty, scale > 0 else { return }
        let width = eraserWidth
        let boardPath = path.map { screenToBoard($0) }
        let radius = width / 2 / scale
        let reach = boardPath.dropFirst().reduce(CGRect(origin: boardPath[0], size: .zero)) { $0.union(CGRect(origin: $1, size: .zero)) }
            .insetBy(dx: -radius, dy: -radius)
        let visible = page.items.filter { !$0.hidden }

        var strokeIDs: Set<UUID> = []
        var photoTarget: BoardItem?
        if let target = selectedItem, target.kind == .image || target.kind == .stroke {
            if target.kind == .stroke { strokeIDs = [target.id] } else { photoTarget = target }
        } else {
            strokeIDs = Set(visible.filter { $0.kind == .stroke && ElementGeometry.boardBounds(of: $0).intersects(reach) }.map(\.id))
        }

        var trial = page
        let strokesChanged = !strokeIDs.isEmpty && trial.eraseStrokes(strokeIDs, along: boardPath, radius: radius,
                                                                       wholeStrokes: eraserFromPalette && ink.eraserIsVector)
        // Rubbing out strokes never erases the photo underneath as well.
        if !strokesChanged && !strokesErasedLive && photoTarget == nil && selectedItem == nil {
            photoTarget = visible.filter { item in
                item.kind == .image && boardPath.contains { ElementGeometry.contains(item, board: $0, padding: radius) }
            }.max { $0.z < $1.z }
        }

        var newImage: (UUID, ImageRef)?
        if let target = photoTarget,
           let image = ImageEraser.erase(target, path: path, width: width, screenToBoard: boardToScreen.inverted(), boardScale: scale) {
            newImage = (target.id, ImageStore.saveQuickly(image))
        }
        guard strokesChanged || newImage != nil else { return }
        mutatePage { page in
            if strokesChanged { page.items = trial.items }
            if let erased = newImage, let index = page.items.firstIndex(where: { $0.id == erased.0 }) {
                if page.items[index].originalImage == nil { page.items[index].originalImage = page.items[index].image }
                page.items[index].image = erased.1
            }
        }
        if let id = selection, !page.items.contains(where: { $0.id == id }) { selection = nil }
    }

    private func openEditor(_ id: UUID) {
        commitInk()
        if eraserOn { endEraser() }
        editingPicture = EditTarget(id: id)
    }

    /// Applies the picture editor's result: new pixels (kept with the original for Restore) and adjustments.
    private func applyEdit(_ id: UUID, _ result: ImageEditResult) {
        let ref = result.image.map { ImageStore.saveQuickly($0) }
        let aspect = result.image.map { $0.size.height > 0 ? Double($0.size.width / $0.size.height) : 1 }
        mutatePage { page in
            guard let index = page.items.firstIndex(where: { $0.id == id }) else { return }
            if let ref = ref {
                if page.items[index].originalImage == nil { page.items[index].originalImage = page.items[index].image }
                page.items[index].image = ref
            }
            if let aspect = aspect, aspect > 0 {
                page.items[index].h = page.items[index].w / max(aspect, 0.05)
            }
            page.items[index].opacity = result.opacity >= 0.999 ? nil : result.opacity
            page.items[index].brightness = result.brightness == 0 ? nil : result.brightness
            page.items[index].contrast = result.contrast == 1 ? nil : result.contrast
            page.items[index].saturation = result.saturation == 1 ? nil : result.saturation
            page.items[index].flipX = result.flipX
            page.items[index].flipY = result.flipY
        }
        selection = id
    }

    private func restoreImage(_ id: UUID) {
        mutatePage { page in
            guard let index = page.items.firstIndex(where: { $0.id == id }), let original = page.items[index].originalImage else { return }
            page.items[index].image = original
            page.items[index].originalImage = nil
        }
        toast = "Original picture restored"
    }

    // MARK: Selection tools (lasso, mirror, copy, paste)

    /// The lasso selection, or the single selected element.
    private var effectiveSelection: LassoSelection? {
        if let selected = lassoSelection, !selected.isEmpty { return selected }
        if let item = selectedItem, item.kind != .artboard {
            return LassoSelection(itemIDs: [item.id])
        }
        return nil
    }

    private func toggleLasso() {
        if lassoOn {
            endLasso()
        } else {
            if eraserOn { endEraser() }
            lassoOn = true
            lassoFromPalette = false
            selection = nil
            toast = "Draw a loop around what you want to select"
        }
    }

    private func endLasso() {
        lassoOn = false
        lassoSelection = nil
        if lassoFromPalette {
            lassoFromPalette = false
            ink.selectInk()
        }
    }

    private func finishLasso() {
        guard lassoPoints.count > 3 else {
            lassoSelection = nil
            return
        }
        let loop = lassoPoints.map { screenToBoard($0) }
        let result = page.lassoSelect(loop)
        lassoSelection = result.isEmpty ? nil : result
        if result.isEmpty { toast = "Nothing inside the loop" }
    }

    private func moveLassoSelection(by delta: CGSize) {
        guard let selected = lassoSelection, delta != .zero else { return }
        mutatePage { page in
            page.transformSelection(selected) { item in
                item.x += Double(delta.width)
                item.y += Double(delta.height)
            }
        }
    }

    private func mirrorSelection(horizontal: Bool) {
        guard let selected = effectiveSelection, let bounds = page.bounds(of: selected) else { return }
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        mutatePage { page in
            page.transformSelection(selected) { item in
                if horizontal {
                    item.x = Double(2 * center.x) - item.x
                    item.flipX.toggle()
                } else {
                    item.y = Double(2 * center.y) - item.y
                    item.flipY.toggle()
                }
                var angle = (-item.rotation).truncatingRemainder(dividingBy: 360)
                if angle < 0 { angle += 360 }
                item.rotation = angle
            }
        }
    }

    private func copySelection() {
        guard let selected = effectiveSelection else { return }
        clipboard = page.copySelection(selected)
        toast = "Copied – paste as many times as you like"
    }

    private func pasteClipboard() {
        guard var clip = clipboard, !clip.isEmpty else { return }
        clip.pasteCount += 1
        let shift = CGSize(width: 40 * clip.pasteCount, height: 40 * clip.pasteCount)
        var pasted = LassoSelection()
        mutatePage { page in pasted = page.paste(clip, shift: shift) }
        clipboard = clip
        selectPasted(pasted)
    }

    private func duplicateSelection() {
        guard let selected = effectiveSelection else { return }
        let copy = page.copySelection(selected)
        var pasted = LassoSelection()
        mutatePage { page in pasted = page.paste(copy, shift: CGSize(width: 40, height: 40)) }
        selectPasted(pasted)
    }

    private func selectPasted(_ pasted: LassoSelection) {
        if pasted.itemIDs.count == 1, !lassoOn {
            selection = pasted.itemIDs.first
            lassoSelection = nil
        } else {
            selection = nil
            lassoSelection = pasted.isEmpty ? nil : pasted
        }
    }

    private func deleteSelection() {
        guard let selected = effectiveSelection else { return }
        mutatePage { page in page.deleteSelection(selected) }
        lassoSelection = nil
        selection = nil
    }

    /// Moves the mirror line (nil = back to the frame's centre).
    private func moveSymmetryAxis(to x: CGFloat?) {
        mutatePage { page in page.symmetryX = x.map { Double($0) } }
    }

    private func toggleSymmetry() {
        symmetryOn.toggle()
        if symmetryOn {
            if !isDrawing { startInk() }
            toast = "Symmetry on – strokes mirror across the mirror line"
        }
    }

    // MARK: Mannequins & garments (Sketch pages)

    /// The frame under the middle of the screen, or a page-sized area around it.
    private func targetFrame() -> CGRect {
        let c = viewCenterInBoard()
        let point = CGPoint(x: c.x, y: c.y)
        if let frame = page.items.first(where: { $0.kind == .artboard && $0.frame.contains(point) })?.frame { return frame }
        if let frame = page.items.first(where: { $0.kind == .artboard })?.frame { return frame }
        return CGRect(x: point.x - 800, y: point.y - 550, width: 1600, height: 1100)
    }

    /// Adds faded mannequins on top (each its own layer) to draw over.
    private func addMannequins(_ type: MannequinType, _ views: [MannequinView]) {
        guard !views.isEmpty else { return }
        let frame = targetFrame()
        let height = Double(frame.height) * 0.88
        let spacing = Double(frame.width) / 3.4
        let count = Double(views.count)
        var bodies: [BoardItem] = []
        for (index, view) in views.enumerated() {
            let ref = Mannequins.asset(type, view)
            let aspect = Double(ImageStore.aspectRatio(for: ref))
            let x = Double(frame.midX) + (Double(index) - (count - 1) / 2) * spacing
            var item = BoardItem(kind: .image, x: x, y: Double(frame.midY), w: height * max(aspect, 0.1), h: height)
            item.image = ref
            item.opacity = 0.5
            item.mannequinType = type.key
            item.mannequinView = view.key
            bodies.append(item)
        }
        insert(bodies)
        toast = "\(type.rawValue) mannequin added – select it to switch body type"
    }

    /// Switches the selected mannequin's body type, keeping its height and position.
    private func switchMannequin(type: MannequinType) {
        guard let item = selectedItem, item.mannequinType != nil else { return }
        let view = MannequinView.from(key: item.mannequinView) ?? .front
        replaceMannequin(item.id, type: type, view: view)
    }

    private func switchMannequin(view: MannequinView) {
        guard let item = selectedItem, let type = MannequinType.from(key: item.mannequinType) else { return }
        replaceMannequin(item.id, type: type, view: view)
    }

    private func replaceMannequin(_ id: UUID, type: MannequinType, view: MannequinView) {
        let ref = Mannequins.asset(type, view)
        let aspect = Double(ImageStore.aspectRatio(for: ref))
        mutatePage { page in
            guard let index = page.items.firstIndex(where: { $0.id == id }) else { return }
            page.items[index].image = ref
            page.items[index].originalImage = nil
            page.items[index].w = page.items[index].h * max(aspect, 0.1)
            page.items[index].mannequinType = type.key
            page.items[index].mannequinView = view.key
        }
    }

    private func addGarment(_ option: GarmentOption) {
        let frame = targetFrame()
        let aspect = Double(ImageStore.aspectRatio(for: option.image))
        let h = Double(frame.height) * 0.55
        var item = BoardItem(kind: .image, x: Double(frame.midX), y: Double(frame.midY), w: h * max(aspect, 0.1), h: h)
        item.image = option.image
        insert([item])
        toast = "\(option.name) added on its own layer"
    }

    // MARK: Drag & drop

    private func handleDrop(_ providers: [NSItemProvider], at location: CGPoint) -> Bool {
        // Any drop on the board ends a slide drag; a slide's "page:" text is ignored below.
        draggingPageID = nil
        guard let provider = providers.first else { return false }
        let point = screenToBoard(location)
        if provider.canLoadObject(ofClass: NSString.self) {
            _ = provider.loadObject(ofClass: NSString.self) { object, _ in
                guard let text = object as? NSString else { return }
                let ref = String(text)
                DispatchQueue.main.async {
                    if (ref.hasPrefix("asset:") || ref.hasPrefix("file:")), ImageStore.image(for: ref) != nil {
                        addImage(ref, at: point)
                    }
                }
            }
            return true
        }
        if provider.canLoadObject(ofClass: UIImage.self) {
            _ = provider.loadObject(ofClass: UIImage.self) { object, _ in
                guard let image = object as? UIImage else { return }
                DispatchQueue.main.async {
                    if let ref = store.addReference(image) {
                        addImage(ref, at: point)
                        toast = "Added to your References"
                    }
                }
            }
            return true
        }
        return false
    }

    // MARK: Templates (Moodboard pages)

    private func requestTemplate(_ template: CanvasTemplate) {
        highlightedTemplateID = template.id
        if page.isEmpty {
            applyTemplate(template, replace: true)
        } else {
            pendingTemplate = template
        }
    }

    private func applyTemplate(_ template: CanvasTemplate, replace: Bool) {
        if replace {
            mutatePage { page in
                page.items = template.items
                page.drawing = Data()
                page.layers = []
                page.kind = .moodboard
                page.normalizeLayers()
            }
            selection = nil
            fitPending = true
            fit(animated: true)
        } else {
            var newPage = CanvasPage(title: uniquePageTitle(template.category.rawValue))
            newPage.kind = .moodboard
            newPage.items = template.items
            insertPage(newPage)
        }
    }

    // MARK: Pages

    private func selectPage(_ id: UUID) {
        guard id != currentPageID else { return }
        commitNow()
        store.saveNow()
        currentPageID = id
    }

    private func uniquePageTitle(_ base: String) -> String {
        let titles = Set(project.pages.map(\.title))
        if !titles.contains(base) { return base }
        var n = 2
        while titles.contains("\(base) \(n)") { n += 1 }
        return "\(base) \(n)"
    }

    private func insertPage(_ newPage: CanvasPage) {
        var added = newPage
        added.normalizeLayers()
        let index = pageIndex
        mutatePages { pages in
            if let index = index {
                pages.insert(added, at: index + 1)
            } else {
                pages.append(added)
            }
        }
        store.saveNow()
        currentPageID = added.id
    }

    /// New page from the Create New Canvas sheet: the chosen title (or a unique default) and type.
    private func addPage(_ kind: PageKind, title: String = "") {
        var newPage = store.makePage(kind, projectTitle: project.title)
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            newPage.title = uniquePageTitle(kind.defaultTitle)
        } else {
            // The name typed in the New Page prompt.
            newPage.rename(to: trimmed)
        }
        insertPage(newPage)
        toast = "\(newPage.title) added"
    }

    private func duplicatePage(_ id: UUID) {
        guard let original = project.pages.first(where: { $0.id == id }) else { return }
        insertPage(original.duplicated(title: uniquePageTitle(original.title)))
    }

    private func movePage(_ id: UUID, by direction: Int) {
        guard let index = project.pages.firstIndex(where: { $0.id == id }), project.pages.indices.contains(index + direction) else { return }
        withAnimation {
            mutatePages { pages in pages.swapAt(index, index + direction) }
        }
    }

    /// Drag-and-drop reorder from the page strip. Recorded once per drag (first move) so a whole
    /// drag is one Undo step; saved straight away.
    private func reorderPage(_ id: UUID, to newIndex: Int, recordHistory: Bool) {
        guard let from = project.pages.firstIndex(where: { $0.id == id }),
              project.pages.indices.contains(newIndex), from != newIndex else { return }
        mutatePages(record: recordHistory) { pages in
            let moved = pages.remove(at: from)
            pages.insert(moved, at: newIndex)
        }
        store.saveNow()
    }

    private func deletePage(_ id: UUID) {
        guard project.pages.count > 1, let index = project.pages.firstIndex(where: { $0.id == id }) else { return }
        let wasCurrent = currentPageID == id
        mutatePages { pages in pages.remove(at: index) }
        if wasCurrent { currentPageID = project.pages[min(index, project.pages.count - 1)].id }
    }

    // MARK: Portfolio

    /// Top-right Add to Portfolio: the selected frame, else the frame in view, else the whole page.
    private func addCurrentToPortfolio() {
        commitInk()
        if let item = selectedItem, item.kind == .artboard {
            addFrameToPortfolio(item)
            return
        }
        let c = viewCenterInBoard()
        let center = CGPoint(x: c.x, y: c.y)
        let frames = page.items.filter { $0.kind == .artboard && !$0.hidden }
        if let item = frames.first(where: { $0.frame.contains(center) }) ?? frames.first {
            addFrameToPortfolio(item)
        } else {
            addPageToPortfolio(page)
        }
    }

    private func addFrameToPortfolio(_ item: BoardItem) {
        guard let image = PageExporter.snapshot(page: page, rect: item.frame) else { return }
        portfolioTarget = PortfolioTarget(image: image, title: page.title)
    }

    private func addPageToPortfolio(_ target: CanvasPage) {
        guard let image = PageExporter.snapshot(page: target, rect: target.contentBounds.insetBy(dx: -40, dy: -40)) else { return }
        portfolioTarget = PortfolioTarget(image: image, title: target.title)
    }

    // MARK: Share, present, save, close

    private func exportPDF() {
        commitInk()
        if let url = PageExporter.pdf(for: project) {
            shareItem = ShareItem(url: url)
        } else {
            toast = "Couldn't create the PDF"
        }
    }

    private func present() {
        commitInk()
        // Decode every slide's photos in the background so Present mode never waits for them.
        ImageStore.prefetch(project.pages.flatMap { $0.items.compactMap(\.image) })
        if eraserOn { endEraser() }
        showPresent = true
    }


    /// Back: everything is already saved; flush to disk and leave.
    /// Back: everything is saved; tells Studio whether anything was changed (an untouched new project is discarded).
    private func close() {
        commitInk()
        endTextEditing()
        commitNow()
        refreshLiveCover()
        store.saveNow()
        let renamed = openingTitle != nil && project.title != openingTitle
        onClose(didEdit || renamed)
    }

    // MARK: - PencilKit (Apple's floating palette)

    private var boardToScreen: CGAffineTransform {
        CGAffineTransform(a: scale, b: 0, c: 0, d: scale, tx: offset.width, ty: offset.height)
    }

    private func screenToBoard(_ point: CGPoint) -> CGPoint {
        point.applying(boardToScreen.inverted())
    }


    /// Shows Apple's palette over the board. Strokes are turned into elements as they are drawn.
    private func startInk() {
        guard !isDrawing else { return }
        selection = nil
        if lassoOn { endLasso() }
        if eraserOn { endEraser() }
        ink.onStroke = { strokes in addStrokes(strokes) }
        ink.onToolChange = { tool in paletteToolChanged(tool) }
        isDrawing = true
        // The rail shows Draw (and nothing else).
        if activeTool != .draw { activeTool = .draw }
        DispatchQueue.main.async { paletteToolChanged(ink.currentTool) }
    }

    /// Hides Apple's palette (strokes are already on the page).
    private func commitInk() {
        guard isDrawing else { return }
        ink.hidePalette()
        isDrawing = false
        if activeTool == .draw { activeTool = nil }
        if eraserFromPalette { endEraser() }
        if lassoFromPalette { endLasso() }
    }

    /// The palette's eraser and lasso switch on the canvas's own eraser (photos + strokes) and lasso.
    private func paletteToolChanged(_ tool: InkToolKind) {
        guard isDrawing else { return }
        switch tool {
        case .eraser:
            lassoOn = false
            lassoFromPalette = false
            eraserFromPalette = true
            eraserOn = true
        case .lasso:
            eraserOn = false
            eraserFromPalette = false
            lassoFromPalette = true
            lassoOn = true
        case .ink:
            if eraserFromPalette {
                eraserOn = false
                eraserFromPalette = false
            }
            if lassoFromPalette {
                lassoOn = false
                lassoFromPalette = false
                lassoSelection = nil
            }
        }
    }

    // MARK: - Zoom helpers

    private var viewportCenter: CGPoint {
        CGPoint(x: viewportSize.width / 2, y: viewportSize.height / 2)
    }

    private func clampScale(_ value: CGFloat) -> CGFloat {
        min(maxScale, max(minScale, value))
    }

    private func zoom(by factor: CGFloat) {
        let newScale = clampScale(scale * factor)
        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
            offset = zoomedOffset(offset, from: scale, to: newScale, around: viewportCenter)
            scale = newScale
        }
    }

    private func fit(animated: Bool) {
        guard viewportSize.width > 0, viewportSize.height > 0 else { return }
        let bounds = page.contentBounds.insetBy(dx: -60, dy: -60)
        let reservedBottom: CGFloat = 50
        let available = CGSize(width: max(100, viewportSize.width - 120), height: max(100, viewportSize.height - reservedBottom - 30))
        let newScale = clampScale(min(available.width / bounds.width, available.height / bounds.height))
        let newOffset = CGSize(width: 30 + available.width / 2 - bounds.midX * newScale,
                               height: 20 + available.height / 2 - bounds.midY * newScale)
        if animated {
            withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) {
                scale = newScale
                offset = newOffset
            }
        } else {
            scale = newScale
            offset = newOffset
        }
        fitPending = false
    }

    private func viewCenterInBoard() -> (x: Double, y: Double) {
        guard scale > 0, viewportSize.width > 0 else { return (Double(Board.center.x), Double(Board.center.y)) }
        return (Double((viewportSize.width / 2 - offset.width) / scale), Double((viewportSize.height / 2 - offset.height) / scale))
    }
}

private extension View {
    /// Capsule used by the floating context, lasso and eraser bars. Solid (not a live blur), so the
    /// canvas moving underneath while panning or dragging costs nothing extra to draw.
    func floatingBar() -> some View {
        self
            .background(Theme.softWhite.opacity(0.97), in: Capsule())
            .overlay(Capsule().stroke(Theme.border, lineWidth: 1))
            .shadow(color: Theme.darkPlum.opacity(0.10), radius: 6, y: 3)
    }
}

/// Collects an eraser rub. The white trail is this view's own state (only it redraws while you rub);
/// stroke cutting is handed to the canvas in batches (every ~50 ms or 8 points), and the whole rub
/// on lift (for photos).
private struct EraserCaptureLayer: View {
    let width: CGFloat
    let onErase: ([CGPoint]) -> Void
    let onEnd: ([CGPoint]) -> Void

    @State private var trail: [CGPoint] = []
    @State private var pending: [CGPoint] = []
    @State private var anchor: CGPoint?
    @State private var lastFlush = Date.distantPast

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear.contentShape(Rectangle())
            if !trail.isEmpty {
                Path { path in
                    path.addLines(trail)
                    if trail.count == 1, let p = trail.first { path.addLine(to: CGPoint(x: p.x + 0.1, y: p.y)) }
                }
                .stroke(Color.white.opacity(0.8), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
                .allowsHitTesting(false)
            }
        }
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .local)
                .onChanged { value in
                    let point = value.location
                    if let last = trail.last, hypot(point.x - last.x, point.y - last.y) < 1.5 { return }
                    var transaction = Transaction()
                    transaction.disablesAnimations = true
                    withTransaction(transaction) { trail.append(point) }
                    pending.append(point)
                    if pending.count >= 8 || Date().timeIntervalSince(lastFlush) > 0.05 { flush() }
                }
                .onEnded { _ in
                    flush()
                    onEnd(trail)
                    trail = []
                    pending = []
                    anchor = nil
                    lastFlush = .distantPast
                }
        )
    }

    private func flush() {
        guard !pending.isEmpty else { return }
        let run = (anchor.map { [$0] } ?? []) + pending
        anchor = pending.last
        pending = []
        lastFlush = Date()
        onErase(run)
    }
}
