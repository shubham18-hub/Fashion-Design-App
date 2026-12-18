import SwiftUI
import UniformTypeIdentifiers

// MARK: - Board content (frames + layers), redrawn only when something on the page changes

struct BoardCallbacks {
    var select: (BoardItem) -> Void
    var move: (UUID, CGSize) -> Void
    var resize: (UUID, CGSize) -> Void
    var rotate: (UUID, Double) -> Void
    var doubleTap: (BoardItem) -> Void
    /// Inline text editing: the live text of the element being edited, and "editing ended".
    var textBinding: (UUID) -> Binding<String> = { _ in .constant("") }
    var endTextEditing: () -> Void = {}
}

/// Everything on the page at board coordinates, bottom to top by `z` (each element is its own layer).
/// Equatable, so panning and zooming (which only change the outer transform) never rebuild it.
struct BoardContentView: View, Equatable {
    let page: CanvasPage
    let scale: CGFloat
    let selection: UUID?
    let interactive: Bool
    let erasingItemID: UUID?
    let eraseStroke: [CGPoint]
    let eraseWidth: CGFloat
    /// The text element being edited inline on the canvas, if any.
    var editingTextID: UUID? = nil
    let callbacks: BoardCallbacks

    static func == (a: BoardContentView, b: BoardContentView) -> Bool {
        a.scale == b.scale && a.selection == b.selection && a.interactive == b.interactive
            && a.erasingItemID == b.erasingItemID && a.eraseStroke == b.eraseStroke
            && a.eraseWidth == b.eraseWidth && a.editingTextID == b.editingTextID && a.page == b.page
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(page.items.filter { !$0.hidden }.sorted { $0.z < $1.z }) { item in
                // One equatable cell per element: changing one element (or the selection) only
                // re-renders the elements that actually changed, not the whole page.
                BoardItemCell(
                    item: item,
                    scale: scale,
                    isSelected: selection == item.id,
                    eraseStroke: erasingItemID == item.id ? eraseStroke : nil,
                    eraseWidth: eraseWidth,
                    isEditing: editingTextID == item.id,
                    callbacks: callbacks
                )
                .equatable()
            }
        }
        .frame(width: Board.size.width, height: Board.size.height, alignment: .topLeading)
        .allowsHitTesting(interactive)
        .environment(\.boardZoom, scale)
    }
}

/// Wraps BoardItemView so SwiftUI can skip elements whose data did not change.
private struct BoardItemCell: View, Equatable {
    let item: BoardItem
    let scale: CGFloat
    let isSelected: Bool
    let eraseStroke: [CGPoint]?
    let eraseWidth: CGFloat
    let isEditing: Bool
    let callbacks: BoardCallbacks

    static func == (a: BoardItemCell, b: BoardItemCell) -> Bool {
        a.scale == b.scale && a.isSelected == b.isSelected && a.isEditing == b.isEditing
            && a.eraseWidth == b.eraseWidth && a.eraseStroke == b.eraseStroke && a.item == b.item
    }

    var body: some View {
        let id = item.id
        BoardItemView(
            item: item,
            scale: scale,
            isSelected: isSelected,
            eraseStroke: eraseStroke,
            eraseWidth: eraseWidth,
            onSelect: { [callbacks, item] in callbacks.select(item) },
            onMove: { [callbacks] delta in callbacks.move(id, delta) },
            onResize: { [callbacks] size in callbacks.resize(id, size) },
            onRotate: { [callbacks] angle in callbacks.rotate(id, angle) },
            onDoubleTap: { [callbacks, item] in callbacks.doubleTap(item) },
            editingText: isEditing ? callbacks.textBinding(id) : nil,
            onEndEditing: callbacks.endTextEditing
        )
    }
}

// MARK: - Pan & zoom container

/// Holds the live pan / pinch state itself, so a pan only re-renders this container
/// (the page content is passed in and skipped by `.equatable()`).
struct ZoomPanBoard<Content: View, Foreground: View, ScreenOverlay: View>: View {
    @Binding var scale: CGFloat
    @Binding var offset: CGSize
    let interactive: Bool
    let background: BoardBackground
    /// Colour under the dots / grid (the page colour on pages without a frame).
    var backdrop: Color = Theme.background
    let minScale: CGFloat
    let maxScale: CGFloat
    let content: Content
    let foreground: Foreground
    let screenOverlay: (CGFloat, CGSize) -> ScreenOverlay
    let onTapEmpty: () -> Void
    let onSize: (CGSize) -> Void
    let onDrop: ([NSItemProvider], CGPoint) -> Bool
    /// The user started panning or pinching the board.
    var onInteraction: () -> Void = {}

    @GestureState private var pan: CGSize = .zero
    @GestureState private var pinch: CGFloat = 1
    @State private var dropTargeted = false

    private func clamp(_ value: CGFloat) -> CGFloat { min(maxScale, max(minScale, value)) }

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let s = clamp(scale * pinch)
            let base = CGSize(width: offset.width + pan.width, height: offset.height + pan.height)
            let off = zoomedOffset(base, from: scale, to: s, around: CGPoint(x: size.width / 2, y: size.height / 2))
            ZStack(alignment: .topLeading) {
                BoardPattern(background: background, scale: s, offset: off, fill: backdrop)
                    .contentShape(Rectangle())
                    .onTapGesture(perform: onTapEmpty)

                content
                    .scaleEffect(s, anchor: .topLeading)
                    .offset(off)

                foreground
                    .frame(width: size.width, height: size.height)

                screenOverlay(s, off)
                    .frame(width: size.width, height: size.height, alignment: .topLeading)

                if dropTargeted {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(Theme.primary, style: StrokeStyle(lineWidth: 3, dash: [10, 8]))
                        .padding(10)
                        .allowsHitTesting(false)
                }
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .clipped()
            .contentShape(Rectangle())
            .gesture(panGesture, including: interactive ? .all : .subviews)
            .simultaneousGesture(zoomGesture(size), including: interactive ? .all : .subviews)
            .onDrop(of: [.plainText, .image], isTargeted: $dropTargeted) { providers, location in
                onDrop(providers, location)
            }
            .onAppear { onSize(size) }
            .onChange(of: size) { _, newSize in onSize(newSize) }
        }
    }

    private var panGesture: some Gesture {
        DragGesture(minimumDistance: 6, coordinateSpace: .global)
            .updating($pan) { value, state, transaction in
                transaction.animation = nil
                state = value.translation
            }
            .onChanged { _ in onInteraction() }
            .onEnded { value in
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    offset = CGSize(width: offset.width + value.translation.width, height: offset.height + value.translation.height)
                }
            }
    }

    private func zoomGesture(_ size: CGSize) -> some Gesture {
        MagnifyGesture()
            .updating($pinch) { value, state, transaction in
                transaction.animation = nil
                state = value.magnification
            }
            .onChanged { _ in onInteraction() }
            .onEnded { value in
                let newScale = clamp(scale * value.magnification)
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    offset = zoomedOffset(offset, from: scale, to: newScale, around: CGPoint(x: size.width / 2, y: size.height / 2))
                    scale = newScale
                }
            }
    }
}

/// Keeps `anchor` fixed on screen while zooming from `oldScale` to `newScale`.
func zoomedOffset(_ base: CGSize, from oldScale: CGFloat, to newScale: CGFloat, around anchor: CGPoint) -> CGSize {
    guard oldScale > 0 else { return base }
    let k = newScale / oldScale
    return CGSize(width: anchor.x - (anchor.x - base.width) * k, height: anchor.y - (anchor.y - base.height) * k)
}

// MARK: - Movable mirror line

/// The symmetry line in screen space with a handle at the top. Drag the handle to move the line
/// anywhere – inside or outside the frame. Double-tap the handle to put it back in the middle.
struct SymmetryAxisOverlay: View {
    let axisX: CGFloat
    let scale: CGFloat
    let offset: CGSize
    let onMove: (CGFloat) -> Void
    let onReset: () -> Void

    @GestureState private var drag: CGFloat = 0

    var body: some View {
        GeometryReader { geo in
            let x = axisX * scale + offset.width + drag
            ZStack(alignment: .topLeading) {
                Path { path in
                    path.move(to: CGPoint(x: x, y: 0))
                    path.addLine(to: CGPoint(x: x, y: geo.size.height))
                }
                .stroke(Theme.mutedMauve, style: StrokeStyle(lineWidth: 2, dash: [12, 9]))
                .allowsHitTesting(false)

                VStack(spacing: 2) {
                    Image(systemName: "arrow.left.and.right")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Theme.softWhite)
                        .frame(width: 40, height: 40)
                        .background(Theme.primary, in: Circle())
                        .shadow(color: Theme.darkPlum.opacity(0.25), radius: 4, y: 2)
                    Text("Mirror")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Theme.primary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Theme.softWhite.opacity(0.9), in: Capsule())
                }
                .frame(width: 64, height: 64)
                .contentShape(Rectangle())
                .position(x: x, y: 96)
                .gesture(
                    DragGesture(minimumDistance: 2, coordinateSpace: .global)
                        .updating($drag) { value, state, _ in state = value.translation.width }
                        .onEnded { value in
                            let screenX = axisX * scale + offset.width + value.translation.width
                            onMove((screenX - offset.width) / max(scale, 0.01))
                        }
                )
                .onTapGesture(count: 2, perform: onReset)
                .accessibilityLabel("Mirror line")
                .accessibilityHint("Drag to move the mirror line. Double-tap to centre it.")
            }
        }
    }
}
