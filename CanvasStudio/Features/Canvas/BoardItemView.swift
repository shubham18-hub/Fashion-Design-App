import SwiftUI
import PencilKit

/// An interactive object on the board: tap to select, drag to move, corner handle to resize,
/// top handle to rotate (−180…+180°, live angle readout). Frames (artboards) only move once selected, so dragging a page
/// background still pans. Locked objects can be selected but not moved, resized or rotated.
struct BoardItemView: View {
    let item: BoardItem
    let scale: CGFloat
    let isSelected: Bool
    var layerOpacity: Double = 1
    /// The eraser stroke in progress (picture coordinates), shown live before it is applied.
    var eraseStroke: [CGPoint]? = nil
    var eraseWidth: CGFloat = 0
    let onSelect: () -> Void
    let onMove: (CGSize) -> Void
    let onResize: (CGSize) -> Void
    let onRotate: (Double) -> Void
    let onDoubleTap: () -> Void
    /// Set while this text element is being edited inline on the canvas.
    var editingText: Binding<String>? = nil
    /// Called when the inline editor loses focus.
    var onEndEditing: () -> Void = {}

    private var isEditingText: Bool { item.kind == .text && editingText != nil }

    @GestureState private var drag: CGSize = .zero
    @GestureState private var resize: CGSize = .zero
    @GestureState private var spin: Double = 0

    private var safeScale: CGFloat { max(scale, 0.01) }
    private var isFrame: Bool { item.kind == .artboard }
    private var canMove: Bool { !item.isLocked && (!isFrame || isSelected) }
    private let handleGap: CGFloat = 44

    private func liveSize(_ delta: CGSize) -> CGSize {
        let w = CGFloat(item.w), h = CGFloat(item.h)
        let newW = max(30, w + delta.width / safeScale)
        if item.keepsAspect && w > 0 {
            return CGSize(width: newW, height: max(30, newW * h / w))
        }
        return CGSize(width: newW, height: max(20, h + delta.height / safeScale))
    }

    var body: some View {
        let size = liveSize(resize)
        let shiftX = (size.width - CGFloat(item.w)) / 2
        let shiftY = (size.height - CGFloat(item.h)) / 2
        Group {
            if item.kind == .text, let binding = editingText {
                InlineTextEditor(item: item, text: binding, onEnd: onEndEditing)
            } else {
                // Equatable: a drag / resize / rotate frame does not re-draw the element itself.
                BoardItemContent(item: item).equatable()
            }
        }
            .frame(width: size.width, height: size.height)
            .modifier(LiveEraseMask(points: eraseStroke, width: eraseWidth))
            .opacity(layerOpacity)
            .overlay {
                if isSelected {
                    Rectangle()
                        .stroke(Theme.selection, lineWidth: 2 / safeScale)
                        .padding(-5 / safeScale)
                }
            }
            .overlay(alignment: .topLeading) {
                if isSelected && item.isLocked {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.softWhite)
                        .frame(width: 28, height: 28)
                        .background(Theme.primary, in: Circle())
                        .scaleEffect(1 / safeScale, anchor: .topLeading)
                        .offset(x: -10 / safeScale, y: -10 / safeScale)
                        .accessibilityLabel("Locked")
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if isSelected && !item.isLocked {
                    Circle()
                        .fill(Color.white)
                        .overlay(Circle().stroke(Theme.selection, lineWidth: 2 / safeScale))
                        .frame(width: 20 / safeScale, height: 20 / safeScale)
                        .frame(width: 46 / safeScale, height: 46 / safeScale)
                        .contentShape(Rectangle())
                        .offset(x: 16 / safeScale, y: 16 / safeScale)
                        .gesture(resizeGesture)
                        .accessibilityLabel("Resize")
                }
            }
            .overlay(alignment: .top) {
                if isSelected && !item.isLocked && !isFrame {
                    VStack(spacing: 0) {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(Theme.selection)
                            .frame(width: 26, height: 26)
                            .background(Color.white, in: Circle())
                            .overlay(Circle().stroke(Theme.selection, lineWidth: 2))
                        Rectangle().fill(Theme.selection).frame(width: 2, height: handleGap - 26)
                    }
                    .frame(width: 46, height: handleGap)
                    .contentShape(Rectangle())
                    .scaleEffect(1 / safeScale, anchor: .bottom)
                    .offset(y: -5 / safeScale)
                    .alignmentGuide(.top) { d in d[.bottom] }
                    .gesture(rotateGesture(height: size.height))
                    .accessibilityLabel("Rotate")
                }
            }
            .overlay(alignment: .bottom) {
                if isSelected && spin != 0 {
                    Text("\(Int(BoardItem.signedAngle(item.rotation + spin).rounded()))°")
                        .font(.system(size: 13, weight: .semibold).monospacedDigit())
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Theme.softWhite, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .scaleEffect(1 / safeScale, anchor: .top)
                        .offset(y: 28 / safeScale)
                        .rotationEffect(.degrees(-(item.rotation + spin)))
                        .allowsHitTesting(false)
                }
            }
            .rotationEffect(.degrees(item.rotation + spin))
            .contentShape(Rectangle())
            // While typing inline, the text field gets every touch (cursor, selection) – no move / tap gestures.
            .gesture(moveGesture, including: canMove && !isEditingText ? .all : .subviews)
            .gesture(TapGesture(count: 2).onEnded { onDoubleTap() }, including: isEditingText ? .subviews : .all)
            // Simultaneous: a single tap selects at once instead of waiting ~0.3 s to rule out a double tap.
            .simultaneousGesture(TapGesture().onEnded { onSelect() }, including: isEditingText ? .subviews : .all)
            .position(x: CGFloat(item.x) + shiftX + drag.width / safeScale,
                      y: CGFloat(item.y) + shiftY + drag.height / safeScale)
    }

    // Live drag / resize / rotate deltas stay in @GestureState (this view only); the store is written
    // once, on release (one Undo step). No implicit animation while the finger or Pencil is down, and
    // none on the commit either, so the element never lags or springs back.

    private var moveGesture: some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .global)
            .updating($drag) { value, state, transaction in
                transaction.animation = nil
                state = value.translation
            }
            .onEnded { value in
                let delta = CGSize(width: value.translation.width / safeScale, height: value.translation.height / safeScale)
                commitWithoutAnimation { onMove(delta) }
            }
    }

    private var resizeGesture: some Gesture {
        DragGesture(minimumDistance: 1, coordinateSpace: .global)
            .updating($resize) { value, state, transaction in
                transaction.animation = nil
                state = value.translation
            }
            .onEnded { value in
                let size = liveSize(value.translation)
                commitWithoutAnimation { onResize(size) }
            }
    }

    private func commitWithoutAnimation(_ change: () -> Void) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction, change)
    }

    /// Angle change from dragging the rotate handle (screen space). The result is kept in
    /// −180…+180° (no snapping).
    private func spinAngle(_ translation: CGSize, height: CGFloat) -> Double {
        let theta = item.rotation * .pi / 180
        let distance = height * safeScale / 2 + handleGap
        let startX = distance * sin(theta), startY = -distance * cos(theta)
        let endX = startX + translation.width, endY = startY + translation.height
        let delta = (atan2(endY, endX) - atan2(startY, startX)) * 180 / .pi
        let result = BoardItem.signedAngle(item.rotation + delta)
        return result - item.rotation
    }

    private func rotateGesture(height: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 1, coordinateSpace: .global)
            .updating($spin) { value, state, transaction in
                transaction.animation = nil
                state = spinAngle(value.translation, height: height)
            }
            .onEnded { value in
                let angle = item.rotation + spinAngle(value.translation, height: height)
                commitWithoutAnimation { onRotate(angle) }
            }
    }
}

/// Hides the part of a picture under the eraser stroke while it is being drawn.
private struct LiveEraseMask: ViewModifier {
    let points: [CGPoint]?
    let width: CGFloat

    func body(content: Content) -> some View {
        if let points = points, !points.isEmpty {
            content.mask {
                Canvas { context, size in
                    context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black))
                    context.blendMode = .destinationOut
                    var path = Path()
                    path.addLines(points)
                    if points.count == 1, let p = points.first {
                        path.addEllipse(in: CGRect(x: p.x - width / 2, y: p.y - width / 2, width: width, height: width))
                        context.fill(path, with: .color(.black))
                    } else {
                        context.stroke(path, with: .color(.black), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
                    }
                }
            }
        } else {
            content
        }
    }
}

// MARK: - PencilKit ink layer (Apple's floating tool palette)

/// What is selected in Apple's palette.
enum InkToolKind {
    case ink, eraser, lasso
}

/// Owns the screen-space PencilKit canvas and Apple's floating, draggable tool picker.
/// Every finished stroke is handed over (`onStroke`) and cleared from the canvas, so it becomes its
/// own element (and layer) on the page straight away. The palette's eraser and lasso switch the
/// canvas's own eraser and lasso on (`onToolChange`).
@MainActor
final class InkController: NSObject, ObservableObject, PKCanvasViewDelegate, PKToolPickerObserver {
    let canvasView = PKCanvasView()
    let toolPicker = PKToolPicker()
    var onStroke: (([PKStroke]) -> Void)?
    var onToolChange: ((InkToolKind) -> Void)?
    private var isClearing = false

    override init() {
        super.init()
        canvasView.delegate = self
        canvasView.backgroundColor = .clear
        canvasView.isOpaque = false
        canvasView.overrideUserInterfaceStyle = .light
        canvasView.isScrollEnabled = false
        canvasView.tool = PKInkingTool(.pen, color: UIColor(Theme.deepPlum), width: 4)
        toolPicker.selectedTool = canvasView.tool
        toolPicker.overrideUserInterfaceStyle = .light
        toolPicker.addObserver(canvasView)
        toolPicker.addObserver(self)
    }

    var currentTool: InkToolKind {
        if toolPicker.selectedTool is PKEraserTool { return .eraser }
        if toolPicker.selectedTool is PKLassoTool { return .lasso }
        return .ink
    }

    /// True when Apple's palette has the object eraser (removes whole strokes).
    var eraserIsVector: Bool {
        (toolPicker.selectedTool as? PKEraserTool)?.eraserType == .vector
    }

    /// Eraser width from Apple's palette (screen points).
    var eraserWidth: CGFloat {
        max(16, (toolPicker.selectedTool as? PKEraserTool)?.width ?? 24)
    }

    /// Shows Apple's floating palette (users can drag it anywhere or dock it).
    func showPalette() {
        canvasView.drawing = PKDrawing()
        toolPicker.addObserver(canvasView)
        toolPicker.setVisible(true, forFirstResponder: canvasView)
        canvasView.becomeFirstResponder()
    }

    func hidePalette() {
        toolPicker.setVisible(false, forFirstResponder: canvasView)
        canvasView.resignFirstResponder()
    }

    /// Puts Apple's palette (and the PencilKit canvas) on the eraser, e.g. when Eraser is tapped
    /// in the toolbar while drawing, so the palette shows what the Pencil will do.
    func selectEraser() {
        guard !(toolPicker.selectedTool is PKEraserTool) else { return }
        let eraser = PKEraserTool(.bitmap)
        toolPicker.selectedTool = eraser
        canvasView.tool = eraser
    }

    /// Picks a pen again (e.g. after the canvas eraser is closed).
    func selectInk() {
        guard !(toolPicker.selectedTool is PKInkingTool) else { return }
        let pen = PKInkingTool(.pen, color: UIColor(Theme.deepPlum), width: 4)
        toolPicker.selectedTool = pen
        canvasView.tool = pen
    }

    func toolPickerSelectedToolDidChange(_ toolPicker: PKToolPicker) {
        onToolChange?(currentTool)
    }

    func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
        guard !isClearing else { return }
        let strokes = canvasView.drawing.strokes
        guard !strokes.isEmpty else { return }
        onStroke?(strokes)
        // Clear on the next run loop, after the new elements are on the page.
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.isClearing = true
            self.canvasView.drawing = PKDrawing()
            self.isClearing = false
        }
    }
}

/// Hosts the shared PencilKit canvas over the board while drawing.
struct InkOverlay: UIViewRepresentable {
    let controller: InkController
    var pencilOnly: Bool

    func makeUIView(context: Context) -> PKCanvasView {
        let canvas = controller.canvasView
        // Never paint an opaque white sheet over the page background.
        canvas.isOpaque = false
        canvas.backgroundColor = .clear
        canvas.drawingPolicy = pencilOnly ? .pencilOnly : .anyInput
        DispatchQueue.main.async { controller.showPalette() }
        return canvas
    }

    /// Runs on every SwiftUI update of the canvas screen (toasts, panels …): only change the
    /// PKCanvasView when a value really differs, so an active Pencil stroke is never disturbed.
    func updateUIView(_ uiView: PKCanvasView, context: Context) {
        if uiView.isOpaque { uiView.isOpaque = false }
        if uiView.backgroundColor != .clear { uiView.backgroundColor = .clear }
        let policy: PKCanvasViewDrawingPolicy = pencilOnly ? .pencilOnly : .anyInput
        if uiView.drawingPolicy != policy { uiView.drawingPolicy = policy }
    }
}

// MARK: - Inline text editing (on the canvas, no sheet)

/// Edits a text element in place: same box, font, size, colour, alignment and highlight as the
/// element itself (it sits inside BoardItemView, so position, zoom and rotation match too).
/// Typing updates the element live; losing focus ends editing.
struct InlineTextEditor: View {
    let item: BoardItem
    @Binding var text: String
    let onEnd: () -> Void

    @FocusState private var focused: Bool

    var body: some View {
        TextField("", text: $text, axis: .vertical)
            .textFieldStyle(.plain)
            .font(item.editingFont)
            .tracking(item.textStyle == .spacedCaps ? CGFloat(item.fontSize) * 0.16 : 0)
            .foregroundStyle(Color(hex: item.colorHex))
            .multilineTextAlignment((item.textAlign ?? .leading).textAlignment)
            .tint(Theme.selection)
            .focused($focused)
            .padding(CGFloat(item.textBackgroundHex == nil ? 0 : (item.textPadding ?? 0)))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: (item.textAlign ?? .leading).frameAlignment)
            .background {
                if let hex = item.textBackgroundHex {
                    RoundedRectangle(cornerRadius: CGFloat(item.textCornerRadius ?? 0), style: .continuous)
                        .fill(Color(hex: hex))
                }
            }
            .onAppear {
                DispatchQueue.main.async { focused = true }
            }
            .onChange(of: focused) { _, isFocused in
                if !isFocused { onEnd() }
            }
            .accessibilityLabel("Edit text")
    }
}
