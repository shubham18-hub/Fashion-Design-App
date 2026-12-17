// Ported unchanged from FashionAtelier-Fixed 3 (Features/Inspiration/ExtractElementFlow.swift).
// Only clashing helper names carry an Insp prefix so both apps keep their own look.
import SwiftUI
import UIKit

enum CropAspect: String, CaseIterable, Identifiable {
    case free = "Free"
    case square = "1:1"
    case portrait = "4:5"
    case tall = "3:4"
    case wide = "16:9"

    var id: String { rawValue }

    var ratio: CGFloat? {
        switch self {
        case .free: return nil
        case .square: return 1
        case .portrait: return 4.0 / 5.0
        case .tall: return 3.0 / 4.0
        case .wide: return 16.0 / 9.0
        }
    }
}

enum SaveDestination {
    case library
    case existing(UUID)
    case newProject(String, ProjectCategory)
}

private struct SelectionRender {
    let image: UIImage
    let preview: UIImage
}

private struct CachedSelection {
    let source: UIImage
    let rect: CGRect
    let tracePoints: [CGPoint]
    let useTrace: Bool
    let image: UIImage

    func matches(source: UIImage, rect: CGRect, tracePoints: [CGPoint], useTrace: Bool) -> Bool {
        self.source === source && self.rect == rect && self.tracePoints == tracePoints && self.useTrace == useTrace
    }
}

private struct SelectionRequest {
    let source: UIImage
    let rect: CGRect
    let tracePoints: [CGPoint]
    let useTrace: Bool

    func matches(source: UIImage, rect: CGRect, tracePoints: [CGPoint], useTrace: Bool) -> Bool {
        self.source === source && self.rect == rect && self.tracePoints == tracePoints && self.useTrace == useTrace
    }
}

private enum SelectionImageProcessor {
    static func select(image: UIImage, rect: CGRect, tracePoints: [CGPoint], useTrace: Bool) -> UIImage? {
        if useTrace, let cutout = tracedCutout(image: image, points: tracePoints) { return cutout }
        return image.cropped(toNormalized: rect)
    }

    /// Safety margin (pixels) kept around the traced shape so anti-aliased edges are never cut.
    static let cutoutMargin: CGFloat = 8

    /// Freehand trace → transparent cutout.
    /// 1. The picture is made upright at scale 1, so its CGImage pixels match what was on screen.
    /// 2. Each traced point (0…1 of the rendered picture rect) is mapped to those true pixels.
    /// 3. The closed path is used as an alpha mask, and the result is cropped to the path's
    ///    bounding box plus an 8 px margin, clamped to the picture – tight, no offset, no cut-off.
    static func tracedCutout(image: UIImage, points: [CGPoint]) -> UIImage? {
        guard points.count >= 3 else { return nil }
        let upright = image.uprightPixelImage()
        guard let cgImage = upright.cgImage else { return nil }
        let pixelSize = CGSize(width: cgImage.width, height: cgImage.height)
        let imageBounds = CGRect(origin: .zero, size: pixelSize)

        let outline = CGMutablePath()
        outline.addLines(between: points.map { InspImageGeometry.pixelPoint($0, pixelSize: pixelSize) })
        outline.closeSubpath()

        let shapeBounds = outline.boundingBoxOfPath.intersection(imageBounds)
        guard !shapeBounds.isNull, shapeBounds.width > 2, shapeBounds.height > 2 else { return nil }
        let cropBounds = shapeBounds.insetBy(dx: -cutoutMargin, dy: -cutoutMargin).intersection(imageBounds).integral
        guard cropBounds.width > 2, cropBounds.height > 2 else { return nil }

        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: cropBounds.size, format: format).image { context in
            let cg = context.cgContext
            cg.translateBy(x: -cropBounds.minX, y: -cropBounds.minY)
            cg.addPath(outline)
            cg.clip()
            upright.draw(in: imageBounds)
        }
    }
}

/// Select a detail, trace it with Apple Pencil, then save it to the library or a project.
struct ExtractElementFlow: View {
    let inspiration: InspirationItem
    var onFinish: (UUID?) -> Void

    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var hSize
    private enum Step { case select, tag }

    @State private var step: Step = .select
    @State private var original: UIImage
    @State private var working: UIImage
    /// Whole picture by default – no rectangular crop box until Crop & Rotate is chosen.
    @State private var selection = CGRect(x: 0, y: 0, width: 1, height: 1)
    @State private var aspect: CropAspect = .free
    @State private var hasTransparency = false
    @State private var showRefine = false
    @State private var expanded = false
    @State private var isProcessing = false
    @State private var errorMessage: String?
    @State private var finalImage: UIImage?
    @State private var tracePoints: [CGPoint] = []
    /// Opens straight into freehand Trace (or Remove Background); Crop & Rotate is optional.
    @State private var traceEnabled = true
    @State private var cropPreview: UIImage?
    @State private var cropPreviewRevision = 0
    @State private var previewTask: Task<SelectionRender?, Never>?
    @State private var previewRequest: SelectionRequest?
    @State private var cachedSelection: CachedSelection?
    @State private var processingMessage = "Preparing image…"

    // Undo / Redo for traces, crops, rotations and background removal (step by step, before saving).
    private struct ExtractState {
        var working: UIImage
        var hasTransparency: Bool
        var tracePoints: [CGPoint]
        var selection: CGRect
    }
    @State private var undoStack: [ExtractState] = []
    @State private var redoStack: [ExtractState] = []
    /// The state after the last recorded change (what Undo goes back from).
    @State private var committed: ExtractState?
    private let historyLimit = 20

    // Tag & Save
    @State private var name = ""
    @State private var notes = ""
    @State private var tags: [String] = []
    @State private var category: InspirationCategory
    @State private var savedProjectID: UUID?
    @State private var showSuccess = false
    @State private var savedName = ""

    init(inspiration: InspirationItem, onFinish: @escaping (UUID?) -> Void) {
        self.inspiration = inspiration
        self.onFinish = onFinish
        let image = ImageStore.image(for: inspiration.image)?.normalized(maxDimension: 2048) ?? UIImage()
        _original = State(initialValue: image)
        _working = State(initialValue: image)
        _category = State(initialValue: inspiration.category)
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            Rectangle().fill(InspTheme.border).frame(height: 1)
            Group {
                switch step {
                case .select: selectStep
                case .tag: tagStep
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(InspTheme.ivory.ignoresSafeArea())
        .overlay {
            if isProcessing {
                ZStack {
                    Color.black.opacity(0.2).ignoresSafeArea()
                    ProgressView(processingMessage)
                        .padding(24)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                }
            }
        }
        .overlay {
            if showSuccess { successCard }
        }
        .alert("Couldn't complete that", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK", role: .cancel) { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
        .onAppear {
            if committed == nil { committed = currentState }
            updateCropPreview()
        }
    }

    // MARK: Top bar

    private var topBar: some View {
        HStack(spacing: 14) {
            if step == .tag {
                CircleSymbolButton(systemName: "chevron.left", accessibilityText: "Back") {
                    withAnimation { step = .select }
                }
            } else {
                CloseButton(accessibilityText: "Close") { dismiss() }
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(step == .select ? "Refine your detail" : "Name your element")
                    .font(.editorial(22, weight: .semibold))
                    .foregroundStyle(InspTheme.ink)
                Text(inspiration.title)
                    .font(.system(size: 12))
                    .foregroundStyle(InspTheme.inkSecondary)
            }

            Spacer()

            // Top-right while refining: Undo · Redo · Continue. (Save Element is only at the bottom of the details step.)
            if step == .select {
                historyButton("arrow.uturn.backward", label: "Undo", enabled: !undoStack.isEmpty && !isProcessing, action: undo)
                historyButton("arrow.uturn.forward", label: "Redo", enabled: !redoStack.isEmpty && !isProcessing, action: redo)
                Button { goToTagStep() } label: {
                    Label("Continue", systemImage: "arrow.right")
                        .labelStyle(.titleAndIcon)
                }
                .buttonStyle(InspPrimaryButtonStyle(compact: true))
                .disabled(isProcessing)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(InspTheme.softWhite)
    }

    // MARK: Step 1 – select

    private var selectStep: some View {
        HStack(spacing: 18) {
            if !expanded && hSize != .compact {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Original Image")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(InspTheme.inkSecondary)
                    // Fills all the height of the panel – no empty space under the picture.
                    Image(uiImage: original)
                        .resizable()
                        .scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    Text(inspiration.category.rawValue)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(InspTheme.burgundy)
                }
                .frame(maxHeight: .infinity)
                .padding(14)
                .frame(width: 210)
                .background(InspTheme.softWhite, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(InspTheme.border))
                .transition(.move(edge: .leading).combined(with: .opacity))
            }

            ZStack(alignment: .topTrailing) {
                CropCanvas(
                    image: working,
                    selection: $selection,
                    aspect: aspect.ratio,
                    showsTransparency: hasTransparency,
                    tracing: traceEnabled,
                    tracePoints: $tracePoints,
                    onTraceClosed: {
                        commitChange()
                        updateCropPreview()
                    },
                    onSelectionCommit: {
                        commitChange()
                        updateCropPreview()
                    }
                )
                    .background(Color(hex: "EFE6E1"), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                Button {
                    withAnimation(.easeInOut(duration: 0.3)) { expanded.toggle() }
                } label: {
                    Image(systemName: expanded ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                }
                .buttonStyle(InspCircleIconButtonStyle(size: 36))
                .padding(14)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if !expanded {
                toolPanel
                    .frame(width: hSize == .compact ? 200 : 240)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .padding(20)
    }

    private var toolPanel: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                ZStack {
                    InspCheckerboard()
                    if let preview = cropPreview {
                        Image(uiImage: preview)
                            .resizable()
                            .scaledToFit()
                            .padding(8)
                    } else {
                        Image(systemName: "crop.rotate")
                            .font(.system(size: 26, weight: .light))
                            .foregroundStyle(InspTheme.inkSecondary.opacity(0.6))
                    }
                }
                .frame(height: 170)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                Text("Extracted Element")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(InspTheme.inkSecondary)
                    .padding(.bottom, 4)

                HStack(spacing: 8) {
                    modeButton("Trace", icon: "scribble.variable", selected: traceEnabled) {
                        setTraceMode(true)
                        updateCropPreview()
                    }
                    modeButton("Crop & Rotate", icon: "crop.rotate", selected: !traceEnabled) {
                        // Optional: the crop box only appears once this tool is chosen.
                        if selection == CGRect(x: 0, y: 0, width: 1, height: 1) {
                            selection = CGRect(x: 0.08, y: 0.08, width: 0.84, height: 0.84)
                        }
                        setTraceMode(false)
                        updateCropPreview()
                    }
                }
                if traceEnabled {
                    Text("Trace freely around the detail with Apple Pencil. Lift to close the shape – the enclosed area becomes the cutout.")
                        .font(.system(size: 12))
                        .foregroundStyle(InspTheme.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    toolIcon("Clear trace", icon: "eraser") { clearTrace() }
                    toolRow("Use traced shape", icon: "scissors", highlighted: !tracePoints.isEmpty) { applyTrace() }
                        .disabled(tracePoints.count < 3 || isProcessing)
                        .opacity(tracePoints.count < 3 || isProcessing ? 0.45 : 1)
                } else {
                    toolRow("Apply crop", icon: "crop", highlighted: false) { applyCrop() }
                    toolRow("Rotate 90°", icon: "rotate.right", highlighted: false) { rotateWorking() }
                    toolRow("Crop options", icon: "slider.horizontal.3", highlighted: showRefine) {
                        withAnimation { showRefine.toggle() }
                    }
                    if showRefine { refineOptions }
                }
                toolRow("Remove Background", icon: "scissors", highlighted: hasTransparency) { removeBackground() }

                Divider().padding(.vertical, 6)

                Button {
                    working = original
                    hasTransparency = false
                    aspect = .free
                    selection = CGRect(x: 0, y: 0, width: 1, height: 1)
                    tracePoints = []
                    cachedSelection = nil
                    setTraceMode(true)
                    commitChange()
                    updateCropPreview()
                } label: {
                    Label("Start over", systemImage: "arrow.counterclockwise")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(InspTheme.burgundy)
                }
                .buttonStyle(.plain)
            }
            .padding(14)
        }
        .background(InspTheme.softWhite, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(InspTheme.border))
    }

    private func modeButton(_ title: String, icon: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.system(size: 13, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .padding(.horizontal, 4)
                .foregroundStyle(selected ? InspTheme.softWhite : InspTheme.inkSecondary)
        }
        .buttonStyle(LiquidGlassButtonStyle(tint: selected ? Theme.primary : nil, cornerRadius: 12, iconOnly: true))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func toolIcon(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 15, weight: .medium))
                Text(title).font(.system(size: 10, weight: .medium))
            }
            .foregroundStyle(InspTheme.burgundy)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
        }
        .buttonStyle(LiquidGlassButtonStyle(cornerRadius: 12, iconOnly: true))
        .accessibilityLabel(title)
    }

    private func toolRow(_ title: String, icon: String, highlighted: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 16))
                    .frame(width: 24)
                    .foregroundStyle(highlighted ? InspTheme.selection : InspTheme.ink)
                Text(title)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(InspTheme.ink)
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 11)
            .background(highlighted ? InspTheme.selection.opacity(0.1) : Color.clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(LiquidGlassButtonStyle(cornerRadius: 12, iconOnly: true))
    }

    private var refineOptions: some View {
        VStack(alignment: .leading, spacing: 10) {
            InspFieldLabel(text: "Selection shape")
            InspFlowLayout(spacing: 6) {
                ForEach(CropAspect.allCases) { option in
                    Button {
                        aspect = option
                        selection = constrain(selection, to: option.ratio)
                        updateCropPreview()
                    } label: {
                        Text(option.rawValue)
                            .font(.system(size: 12, weight: .semibold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .foregroundStyle(aspect == option ? InspTheme.softWhite : InspTheme.ink)
                            .background(aspect == option ? InspTheme.burgundy : InspTheme.blush, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            Button {
                selection = CGRect(x: 0, y: 0, width: 1, height: 1)
                aspect = .free
                updateCropPreview()
            } label: { Label("Use full image", systemImage: "arrow.up.left.and.arrow.down.right") }
                .font(.system(size: 12, weight: .semibold))
                .buttonStyle(.bordered)
                .tint(InspTheme.burgundy)
        }
        .padding(10)
        .background(InspTheme.ivory, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    // MARK: Step 2 – tag

    private var tagStep: some View {
        ScrollView {
            InspAdaptiveStack(spacing: 28) {
                VStack(alignment: .leading, spacing: 14) {
                    ZStack {
                        InspCheckerboard()
                        if let image = finalImage {
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFit()
                                .padding(18)
                        }
                    }
                    .frame(height: 420)
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(InspTheme.border))

                    HStack(spacing: 10) {
                        Image(uiImage: original)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 52, height: 52)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Extracted from")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(InspTheme.inkSecondary)
                            Text(inspiration.title)
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(InspTheme.ink)
                        }
                        Spacer()
                        Button("Adjust Selection") { withAnimation { step = .select } }
                            .buttonStyle(InspSecondaryButtonStyle(compact: true))
                    }
                }
                .frame(maxWidth: 480)

                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 8) {
                        InspFieldLabel(text: "Element name")
                        TextField("e.g. Layered Petal Structure", text: $name).inspFieldStyle()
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
                        InspFieldLabel(text: "Tags")
                        InspTagEditor(tags: $tags, suggestions: ["floral", "texture", "detail", "silhouette", "colour", "print"])
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        InspFieldLabel(text: "Notes")
                        TextField("How could this element influence a garment?", text: $notes, axis: .vertical)
                            .lineLimit(4...8)
                            .inspFieldStyle()
                    }
                    Button {
                        // Saves straight to My Elements – no project picker.
                    save(to: .library)
                    } label: {
                        HStack {
                            Text("Save Element")
                            Spacer()
                            Image(systemName: "square.and.arrow.down")
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(InspPrimaryButtonStyle())
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .inspCardStyle(padding: 22)
            }
            .padding(24)
        }
    }

    private var successCard: some View {
        ZStack {
            Color.black.opacity(0.3).ignoresSafeArea()
            VStack(spacing: 16) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 48))
                    .foregroundStyle(InspTheme.burgundy)
                Text("Element saved")
                    .font(.editorial(26, weight: .semibold))
                    .foregroundStyle(InspTheme.ink)
                Text("\"\(savedName)\" is saved to \(store.project(savedProjectID)?.title ?? "My Library") and stays linked to its original reference.")
                    .font(.system(size: 14))
                    .foregroundStyle(InspTheme.inkSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 340)
                VStack(spacing: 10) {
                    if let projectID = savedProjectID {
                        Button {
                            dismiss()
                            onFinish(projectID)
                        } label: {
                            Text("Open Project").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(InspPrimaryButtonStyle())
                    }
                    Button {
                        showSuccess = false
                        resetForAnother()
                    } label: {
                        Text("Extract Another Element").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(InspSecondaryButtonStyle())
                    Button {
                        dismiss()
                        onFinish(nil)
                    } label: {
                        Text("Back to Inspiration Lab").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(InspSecondaryButtonStyle())
                }
                .frame(maxWidth: 320)
            }
            .padding(30)
            .background(InspTheme.softWhite, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .shadow(color: .black.opacity(0.15), radius: 30, y: 10)
        }
        .transition(.opacity)
    }

    // MARK: Actions

    private func applyCrop() {
        guard !isProcessing else { return }
        isProcessing = true
        processingMessage = "Applying crop…"
        Task {
            guard let cropped = await selectionImage(useTrace: false) else {
                isProcessing = false
                return
            }
            withAnimation(.easeInOut(duration: 0.25)) {
                working = cropped
                selection = CGRect(x: 0, y: 0, width: 1, height: 1)
                aspect = .free
            }
            setTraceMode(true)
            tracePoints = []
            cachedSelection = nil
            isProcessing = false
            commitChange()
            updateCropPreview()
        }
    }

    /// Crop & Rotate: turns the working picture a quarter turn clockwise.
    private func rotateWorking() {
        guard !isProcessing else { return }
        withAnimation(.easeInOut(duration: 0.25)) {
            working = working.rotatedClockwise()
            selection = CGRect(x: 0.08, y: 0.08, width: 0.84, height: 0.84)
        }
        tracePoints = []
        cachedSelection = nil
        commitChange()
        updateCropPreview()
    }

    private func applyTrace() {
        guard !isProcessing, tracePoints.count >= 3 else { return }
        isProcessing = true
        processingMessage = "Making cutout…"
        Task {
            guard let cutout = await selectionImage(useTrace: true) else {
                isProcessing = false
                errorMessage = "Draw a closed outline around the detail, then apply it."
                return
            }
            withAnimation(.easeInOut(duration: 0.25)) {
                working = cutout
                hasTransparency = true
                selection = CGRect(x: 0, y: 0, width: 1, height: 1)
                aspect = .free
            }
            setTraceMode(true)
            tracePoints = []
            cachedSelection = nil
            isProcessing = false
            commitChange()
            updateCropPreview()
        }
    }

    private func removeBackground() {
        guard !isProcessing else { return }
        isProcessing = true
        processingMessage = "Finding the subject…"
        Task {
            do {
                guard let source = await selectionImage(useTrace: traceEnabled) else {
                    isProcessing = false
                    errorMessage = "The selected area couldn't be prepared."
                    return
                }
                let cutout = try await SubjectExtractor.removeBackground(from: source)
                working = cutout
                hasTransparency = true
                selection = CGRect(x: 0, y: 0, width: 1, height: 1)
                aspect = .free
                tracePoints = []
                cachedSelection = nil
                setTraceMode(true)
                isProcessing = false
                commitChange()
                updateCropPreview()
            } catch {
                isProcessing = false
                errorMessage = error.localizedDescription
            }
        }
    }

    private func goToTagStep() {
        guard !isProcessing else { return }
        isProcessing = true
        processingMessage = "Preparing your element…"
        Task {
            let useTrace = traceEnabled && tracePoints.count >= 3
            let processed = await selectionImage(useTrace: useTrace)
            finalImage = processed ?? working
            if useTrace, processed != nil { hasTransparency = true }
            setTraceMode(false)
            if name.isEmpty { name = inspiration.title + " Detail" }
            if tags.isEmpty { tags = Array(inspiration.tags.prefix(3)) }
            isProcessing = false
            withAnimation(.easeInOut(duration: 0.25)) { step = .tag }
        }
    }

    private func resetForAnother() {
        working = original
        hasTransparency = false
        selection = CGRect(x: 0, y: 0, width: 1, height: 1)
        tracePoints = []
        cachedSelection = nil
        setTraceMode(true)
        name = ""
        notes = ""
        tags = []
        finalImage = nil
        undoStack = []
        redoStack = []
        committed = currentState
        withAnimation { step = .select }
        updateCropPreview()
    }

    private func setTraceMode(_ enabled: Bool) {
        traceEnabled = enabled
        if enabled {
            cachedSelection = nil
            cropPreview = nil
        }
    }

    private func clearTrace() {
        guard !tracePoints.isEmpty else { return }
        tracePoints = []
        cachedSelection = nil
        commitChange()
        updateCropPreview()
    }

    // MARK: Undo / Redo

    private var currentState: ExtractState {
        ExtractState(working: working, hasTransparency: hasTransparency, tracePoints: tracePoints, selection: selection)
    }

    /// Records one step: the state before this change goes on the Undo stack.
    private func commitChange() {
        if let before = committed {
            undoStack.append(before)
            if undoStack.count > historyLimit { undoStack.removeFirst() }
        }
        redoStack.removeAll()
        committed = currentState
    }

    private func undo() {
        guard let previous = undoStack.popLast() else { return }
        redoStack.append(committed ?? currentState)
        restore(previous)
    }

    private func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(committed ?? currentState)
        restore(next)
    }

    private func restore(_ state: ExtractState) {
        withAnimation(.easeInOut(duration: 0.2)) {
            working = state.working
            hasTransparency = state.hasTransparency
            selection = state.selection
        }
        tracePoints = state.tracePoints
        cachedSelection = nil
        committed = state
        updateCropPreview()
    }

    private func historyButton(_ icon: String, label: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        CircleSymbolButton(systemName: icon, accessibilityText: label, action: action)
            .disabled(!enabled)
            .opacity(enabled ? 1 : 0.35)
    }

    private func updateCropPreview() {
        cropPreviewRevision += 1
        let requestedRevision = cropPreviewRevision
        let currentSelection = selection
        let currentImage = working
        let currentPoints = tracePoints
        let useTrace = traceEnabled
        let request = SelectionRequest(source: currentImage, rect: currentSelection, tracePoints: currentPoints, useTrace: useTrace)
        previewTask?.cancel()
        let task = Task.detached(priority: .userInitiated) { () -> SelectionRender? in
            guard let image = SelectionImageProcessor.select(
                image: currentImage,
                rect: currentSelection,
                tracePoints: currentPoints,
                useTrace: useTrace
            ) else { return nil }
            return SelectionRender(image: image, preview: image.normalized(maxDimension: 700))
        }
        previewTask = task
        previewRequest = request
        Task {
            let result = await task.value
            guard cropPreviewRevision == requestedRevision,
                  previewRequest?.matches(source: currentImage, rect: currentSelection, tracePoints: currentPoints, useTrace: useTrace) == true else { return }
            guard let result else {
                cachedSelection = nil
                cropPreview = nil
                return
            }
            cachedSelection = CachedSelection(
                source: currentImage,
                rect: currentSelection,
                tracePoints: currentPoints,
                useTrace: useTrace,
                image: result.image
            )
            cropPreview = result.preview
        }
    }

    private func selectionImage(useTrace: Bool) async -> UIImage? {
        if let cachedSelection,
           cachedSelection.matches(source: working, rect: selection, tracePoints: tracePoints, useTrace: useTrace) {
            return cachedSelection.image
        }
        if let previewTask,
           previewRequest?.matches(source: working, rect: selection, tracePoints: tracePoints, useTrace: useTrace) == true,
           let result = await previewTask.value {
            cachedSelection = CachedSelection(source: working, rect: selection, tracePoints: tracePoints, useTrace: useTrace, image: result.image)
            cropPreview = result.preview
            return result.image
        }
        let source = working
        let rect = selection
        let points = tracePoints
        return await Task.detached(priority: .userInitiated) {
            SelectionImageProcessor.select(image: source, rect: rect, tracePoints: points, useTrace: useTrace)
        }.value
    }

    private func save(to destination: SaveDestination) {
        guard let image = finalImage, let ref = ImageStore.save(image, preferPNG: hasTransparency) else {
            errorMessage = "The element couldn't be saved."
            return
        }
        var projectID: UUID?
        switch destination {
        case .library:
            projectID = nil
        case .existing(let id):
            projectID = id
        case .newProject(let title, let projectCategory):
            projectID = store.createProject(title: title, category: projectCategory).id
        }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        var element = DesignElement(name: trimmed.isEmpty ? "Untitled Element" : trimmed, image: ref)
        element.sourceInspirationID = inspiration.id
        element.sourceReferenceID = inspiration.id
        element.sourceImage = inspiration.image
        element.notes = notes
        element.tags = tags
        element.category = category
        element.projectID = projectID
        store.addElement(element)
        if let projectID = projectID {
            store.link(inspirationID: inspiration.id, to: projectID)
        }
        Haptics.success(store.prefs.haptics)
        savedName = element.name
        savedProjectID = projectID
        withAnimation { showSuccess = true }
    }

    private func constrain(_ rect: CGRect, to ratio: CGFloat?) -> CGRect {
        guard let ratio = ratio, working.size.height > 0 else { return rect }
        let imageAspect = working.size.width / working.size.height
        var w = rect.width
        var h = w * imageAspect / ratio
        if h > 1 {
            h = 1
            w = h * ratio / imageAspect
        }
        if rect.minY + h > 1 || rect.minX + w > 1 {
            let x = max(0, min(rect.minX, 1 - w))
            let y = max(0, min(rect.minY, 1 - h))
            return CGRect(x: x, y: y, width: w, height: h)
        }
        return CGRect(x: rect.minX, y: rect.minY, width: w, height: h)
    }
}

// MARK: - Crop canvas

struct CropCanvas: View {
    let image: UIImage
    @Binding var selection: CGRect
    var aspect: CGFloat?
    var showsTransparency: Bool = false
    var tracing: Bool = false
    @Binding var tracePoints: [CGPoint]
    var onTraceClosed: () -> Void = {}
    var onSelectionCommit: () -> Void = {}

    private enum Handle: CaseIterable, Hashable {
        case topLeft, topRight, bottomRight, bottomLeft
        var isLeft: Bool { self == .topLeft || self == .bottomLeft }
        var isTop: Bool { self == .topLeft || self == .topRight }
    }

    @State private var startRect: CGRect?
    @State private var liveSelection: CGRect?
    @State private var draftTrace: [CGPoint] = []

    var body: some View {
        GeometryReader { geo in
            // The exact rectangle the picture is drawn in; trace points are measured against it.
            let fit = InspImageGeometry.renderedImageRect(imageSize: image.size, in: CGRect(origin: .zero, size: geo.size).insetBy(dx: 24, dy: 24))
            let currentSelection = liveSelection ?? selection
            let sel = CGRect(
                x: fit.minX + currentSelection.minX * fit.width,
                y: fit.minY + currentSelection.minY * fit.height,
                width: currentSelection.width * fit.width,
                height: currentSelection.height * fit.height
            )
            ZStack(alignment: .topLeading) {
                if showsTransparency {
                    InspCheckerboard()
                        .frame(width: fit.width, height: fit.height)
                        .offset(x: fit.minX, y: fit.minY)
                }
                // Drawn by SwiftUI at exactly `fit` (a wrapped UIImageView can lay itself out at its
                // own pixel size, which put the picture somewhere other than where the trace was measured).
                Image(uiImage: image)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: fit.width, height: fit.height)
                    .offset(x: fit.minX, y: fit.minY)
                    .allowsHitTesting(false)

                // The trace is drawn over the whole canvas (not just inside a box), so a freehand
                // outline can run right up to – and past – the picture's edges while drawing.
                Canvas { context, _ in
                    let drafting = !draftTrace.isEmpty
                    let points = drafting ? draftTrace : tracePoints
                    guard points.count > 1 else { return }
                    var path = Path()
                    for (index, point) in points.enumerated() {
                        let mapped = CGPoint(x: fit.minX + point.x * fit.width, y: fit.minY + point.y * fit.height)
                        if index == 0 { path.move(to: mapped) } else { path.addLine(to: mapped) }
                    }
                    // A finished trace is always closed (auto-closed on release).
                    if !drafting || traceIsClosed(points) {
                        path.closeSubpath()
                        context.fill(path, with: .color(InspTheme.selection.opacity(0.12)))
                    }
                    context.stroke(path, with: .color(InspTheme.selection), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                }
                .frame(width: geo.size.width, height: geo.size.height)
                .allowsHitTesting(false)

                if tracing {
                    // Full-canvas hit area: no crop box, nothing limits where the Pencil can draw.
                    Rectangle()
                        .fill(Color.white.opacity(0.001))
                        .frame(width: geo.size.width, height: geo.size.height)
                        .contentShape(Rectangle())
                        .gesture(traceGesture(fit: fit))
                }

                if !tracing {
                    Path { path in
                        path.addRect(fit)
                        path.addRect(sel)
                    }
                    .fill(Color.black.opacity(0.35), style: FillStyle(eoFill: true))
                    .allowsHitTesting(false)

                    Rectangle()
                        .fill(Color.white.opacity(0.001))
                        .frame(width: max(1, sel.width), height: max(1, sel.height))
                        .overlay(Rectangle().stroke(InspTheme.selection, lineWidth: 1.5))
                        .gesture(dragGesture(nil, fit: fit))
                        .position(x: sel.midX, y: sel.midY)

                    ForEach(Handle.allCases, id: \.self) { handle in
                        Circle()
                            .fill(Color.white)
                            .overlay(Circle().stroke(InspTheme.selection, lineWidth: 1.5))
                            .frame(width: 12, height: 12)
                            .frame(width: 30, height: 30)
                            .contentShape(Rectangle())
                            .gesture(dragGesture(handle, fit: fit))
                            .position(point(for: handle, in: sel))
                    }
                }
            }
            .clipped()
        }
    }

    private func point(for handle: Handle, in rect: CGRect) -> CGPoint {
        switch handle {
        case .topLeft: return CGPoint(x: rect.minX, y: rect.minY)
        case .topRight: return CGPoint(x: rect.maxX, y: rect.minY)
        case .bottomRight: return CGPoint(x: rect.maxX, y: rect.maxY)
        case .bottomLeft: return CGPoint(x: rect.minX, y: rect.maxY)
        }
    }

    private func dragGesture(_ handle: Handle?, fit: CGRect) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                if startRect == nil { startRect = selection }
                guard let start = startRect, fit.width > 0, fit.height > 0 else { return }
                let dx = value.translation.width / fit.width
                let dy = value.translation.height / fit.height
                liveSelection = adjusted(start, handle: handle, dx: dx, dy: dy)
            }
            .onEnded { _ in
                if let liveSelection { selection = liveSelection }
                liveSelection = nil
                startRect = nil
                onSelectionCommit()
            }
    }

    private func traceGesture(fit: CGRect) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .onChanged { value in
                guard fit.width > 0, fit.height > 0 else { return }
                // Picture-relative position, NOT clamped: the path moves freely while drawing.
                // Points outside the picture are clamped only when the cutout is made.
                let point = InspImageGeometry.normalizedPoint(value.location, in: fit)
                if draftTrace.isEmpty {
                    draftTrace = [point]
                } else if let last = draftTrace.last,
                          hypot((point.x - last.x) * fit.width, (point.y - last.y) * fit.height) > 1.5 {
                    // Only points more than 1.5 pt (on screen) from the last one: light paths, full frame rate.
                    draftTrace.append(point)
                }
            }
            .onEnded { _ in
                let finishedTrace = draftTrace
                draftTrace = []
                guard finishedTrace.count >= 3, let bounds = tightBounds(of: finishedTrace) else { return }
                // Close the freehand path and fit the selection tightly around it.
                tracePoints = finishedTrace
                selection = bounds
                onTraceClosed()
            }
    }

    /// Tight bounding rect of the closed freehand path, in picture units (0…1), clipped to the picture.
    private func tightBounds(of points: [CGPoint]) -> CGRect? {
        let outline = CGMutablePath()
        outline.addLines(between: points)
        outline.closeSubpath()
        let bounds = outline.boundingBoxOfPath.intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
        guard !bounds.isNull, bounds.width > 0.01, bounds.height > 0.01 else { return nil }
        return bounds
    }

    private func traceIsClosed(_ points: [CGPoint]) -> Bool {
        guard let first = points.first, let last = points.last else { return false }
        return distance(first, last) <= 0.03
    }

    private func distance(_ lhs: CGPoint, _ rhs: CGPoint) -> CGFloat {
        hypot(lhs.x - rhs.x, lhs.y - rhs.y)
    }

    private func adjusted(_ r: CGRect, handle: Handle?, dx: CGFloat, dy: CGFloat) -> CGRect {
        guard let handle = handle else {
            let x = min(max(0, r.minX + dx), 1 - r.width)
            let y = min(max(0, r.minY + dy), 1 - r.height)
            return CGRect(x: x, y: y, width: r.width, height: r.height)
        }
        let anchorX = handle.isLeft ? r.maxX : r.minX
        let anchorY = handle.isTop ? r.maxY : r.minY
        let draggedX = (handle.isLeft ? r.minX : r.maxX) + dx
        let draggedY = (handle.isTop ? r.minY : r.maxY) + dy
        let maxWidth = handle.isLeft ? anchorX : 1 - anchorX
        let maxHeight = handle.isTop ? anchorY : 1 - anchorY
        let minSize = min(0.06, min(maxWidth, maxHeight))

        var width = max(minSize, min(maxWidth, abs(draggedX - anchorX)))
        var height = max(minSize, min(maxHeight, abs(draggedY - anchorY)))
        if let ratio = aspect, image.size.height > 0 {
            let normalizedRatio = ratio / (image.size.width / image.size.height)
            width = max(width, height * normalizedRatio)
            height = width / normalizedRatio
            let scale = min(1, min(maxWidth / max(width, .leastNonzeroMagnitude), maxHeight / max(height, .leastNonzeroMagnitude)))
            width *= scale
            height *= scale
        }

        let minX = handle.isLeft ? anchorX - width : anchorX
        let minY = handle.isTop ? anchorY - height : anchorY
        return CGRect(x: minX, y: minY, width: width, height: height)
    }
}

// MARK: - Save to

struct SaveToProjectSheet: View {
    var suggestedName: String = ""
    var onSave: (SaveDestination) -> Void

    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    private enum Option { case existing, newProject, library }

    @State private var option: Option = .existing
    @State private var selectedProject: UUID?
    @State private var newTitle = ""
    /// Projects have no type in the UI; new projects keep the default.
    private let newCategory: ProjectCategory = .collection

    private var canSave: Bool {
        switch option {
        case .existing: return selectedProject != nil
        case .newProject, .library: return true
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Choose where this element belongs. It stays linked to its original reference.")
                        .font(.system(size: 14))
                        .foregroundStyle(InspTheme.inkSecondary)

                    optionCard(.existing, title: "Existing Project", subtitle: "Add it to a project you're working on", icon: "folder")
                    if option == .existing {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) {
                            ForEach(store.data.projects) { project in
                                Button {
                                    selectedProject = project.id
                                } label: {
                                    VStack(alignment: .leading, spacing: 6) {
                                        InspCoverImage(ref: project.coverImage)
                                            .frame(height: 80)
                                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                        Text(project.title)
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundStyle(InspTheme.ink)
                                            .lineLimit(1)
                                    }
                                    .padding(8)
                                    .background(selectedProject == project.id ? InspTheme.blush : InspTheme.softWhite, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(selectedProject == project.id ? InspTheme.burgundy : InspTheme.border, lineWidth: selectedProject == project.id ? 2 : 1))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.leading, 8)
                    }

                    optionCard(.newProject, title: "New Project", subtitle: "Start a new project with this element", icon: "folder.badge.plus")
                    if option == .newProject {
                        VStack(alignment: .leading, spacing: 10) {
                            TextField(store.nextUntitledName(), text: $newTitle).inspFieldStyle()
                        }
                        .padding(.leading, 8)
                    }

                    optionCard(.library, title: "My Library", subtitle: "Keep it in your personal element library", icon: "books.vertical")
                }
                .padding(24)
            }
            .background(InspTheme.ivory)
            .navigationTitle("Save to")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { CloseButton(accessibilityText: "Cancel", inToolbar: true) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let destination: SaveDestination
                        switch option {
                        case .existing: destination = .existing(selectedProject ?? UUID())
                        case .newProject: destination = .newProject(newTitle, newCategory)
                        case .library: destination = .library
                        }
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { onSave(destination) }
                    }
                    .liquidGlassButton(tint: Theme.primary, cornerRadius: 17, compact: true)
                    .disabled(!canSave)
                }
            }
            .onAppear {
                if selectedProject == nil { selectedProject = store.data.projects.first?.id }
                if store.data.projects.isEmpty { option = .newProject }
            }
        }
        .tint(InspTheme.burgundy)
    }

    private func optionCard(_ value: Option, title: String, subtitle: String, icon: String) -> some View {
        let isSelected = option == value
        return Button {
            withAnimation(.easeInOut(duration: 0.2)) { option = value }
        } label: {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.system(size: 18))
                    .foregroundStyle(isSelected ? InspTheme.softWhite : InspTheme.burgundy)
                    .frame(width: 42, height: 42)
                    .background(isSelected ? InspTheme.burgundy : InspTheme.blush, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 16, weight: .semibold)).foregroundStyle(InspTheme.ink)
                    Text(subtitle).font(.system(size: 13)).foregroundStyle(InspTheme.inkSecondary)
                }
                Spacer()
                Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                    .font(.system(size: 20))
                    .foregroundStyle(isSelected ? InspTheme.burgundy : InspTheme.border)
            }
            .padding(14)
            .background(InspTheme.softWhite, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(isSelected ? InspTheme.burgundy : InspTheme.border, lineWidth: isSelected ? 1.5 : 1))
        }
        .buttonStyle(.plain)
    }
}
