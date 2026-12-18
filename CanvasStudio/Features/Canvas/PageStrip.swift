import SwiftUI
import UniformTypeIdentifiers

/// The project's pages as a vertical slide column on the left of the canvas (Canva / Keynote style):
/// numbered slide cards with the page title, a border on the current page, a long-press menu
/// (Rename Page, Duplicate, Delete …), drag to reorder, and + Add Page at the bottom.
struct PageStrip: View {
    let pages: [CanvasPage]
    let currentPageID: UUID?
    let onSelect: (UUID) -> Void
    /// + Add Page: pick a type here (Moodboard / Sketch / Blank); the canvas then asks for the page name.
    let onAddPage: (PageKind) -> Void
    let onRename: (CanvasPage) -> Void
    let onDuplicate: (CanvasPage) -> Void
    let onAddToPortfolio: (CanvasPage) -> Void
    let onMove: (CanvasPage, Int) -> Void
    /// Drag-and-drop reorder: (page, new index, first move of this drag?). The first move of a
    /// drag records one Undo step; later moves in the same drag join it.
    let onReorder: (UUID, Int, Bool) -> Void
    let onDelete: (CanvasPage) -> Void
    /// The page being dragged (owned by the canvas so a drop anywhere can end the drag).
    @Binding var draggingID: UUID?

    @State private var dragRecorded = false

    /// Slide card size (120 pt wide, slide proportions).
    private let thumbSize = CGSize(width: 120, height: 82)
    static let panelWidth: CGFloat = 152

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: 14) {
                        ForEach(Array(pages.enumerated()), id: \.element.id) { index, page in
                            slide(page, index: index)
                                .id(page.id)
                                .opacity(draggingID == page.id ? 0.45 : 1)
                                .onDrag {
                                    draggingID = page.id
                                    dragRecorded = false
                                    return NSItemProvider(object: PageStrip.dragPrefix + page.id.uuidString as NSString)
                                } preview: {
                                    SlideThumbnailImage(page: page)
                                        .frame(width: thumbSize.width, height: thumbSize.height)
                                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                }
                                .onDrop(of: [.plainText], delegate: PageReorderDropDelegate(
                                    targetID: page.id,
                                    pages: pages,
                                    draggingID: $draggingID,
                                    recorded: $dragRecorded,
                                    onReorder: onReorder
                                ))
                        }
                    }
                    .padding(.vertical, 16)
                    .padding(.horizontal, 10)
                    // Dropped between slides: the order is already applied, end the drag.
                    .onDrop(of: [.plainText], isTargeted: nil) { _ in
                        let wasDragging = draggingID != nil
                        draggingID = nil
                        dragRecorded = false
                        return wasDragging
                    }
                }
                .animation(.spring(response: 0.3, dampingFraction: 0.85), value: pages.map(\.id))
                .onChange(of: currentPageID) { _, id in
                    guard let id = id else { return }
                    withAnimation { proxy.scrollTo(id, anchor: .center) }
                }
                .onAppear {
                    if let id = currentPageID { proxy.scrollTo(id, anchor: .center) }
                }
            }

            Rectangle().fill(Theme.border).frame(height: 1)
            addButton
                .padding(10)
        }
        .frame(width: PageStrip.panelWidth)
        .frame(maxHeight: .infinity)
        .background(Theme.softWhite.opacity(0.96))
        .overlay(alignment: .trailing) { Rectangle().fill(Theme.border).frame(width: 1) }
    }

    private func slide(_ page: CanvasPage, index: Int) -> some View {
        let isCurrent = page.id == currentPageID
        return Button { onSelect(page.id) } label: {
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .top, spacing: 6) {
                    // Slide number
                    Text("\(index + 1)")
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(isCurrent ? Theme.primary : Theme.inkSecondary)
                        .frame(width: 14, alignment: .trailing)
                    // A cached snapshot image (not a live mini-canvas), re-rendered only when the page changed.
                    SlideThumbnailImage(page: page)
                        .frame(width: thumbSize.width - 20, height: (thumbSize.width - 20) * thumbSize.height / thumbSize.width)
                        .background(Theme.background)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(isCurrent ? Theme.primary : Theme.border, lineWidth: isCurrent ? 3 : 1)
                        )
                        .shadow(color: Theme.darkPlum.opacity(isCurrent ? 0.18 : 0.06), radius: 5, y: 2)
                }
                Text(page.title.isEmpty ? page.kind.addMenuName : page.title)
                    .font(.caption.weight(isCurrent ? .semibold : .regular))
                    .foregroundStyle(isCurrent ? Theme.ink : Theme.inkSecondary)
                    .lineLimit(1)
                    .padding(.leading, 20)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: isCurrent)
        .contextMenu {
            // Long-press a slide: Rename Page, Duplicate, Delete (plus move and portfolio).
            Button { onRename(page) } label: { Label("Rename Page", systemImage: "pencil") }
            Button { onDuplicate(page) } label: { Label("Duplicate", systemImage: "plus.square.on.square") }
            Button { onAddToPortfolio(page) } label: { Label("Add to Portfolio", systemImage: "rectangle.stack.badge.plus") }
            if index > 0 {
                Button { onMove(page, -1) } label: { Label("Move Up", systemImage: "arrow.up") }
            }
            if index < pages.count - 1 {
                Button { onMove(page, 1) } label: { Label("Move Down", systemImage: "arrow.down") }
            }
            if pages.count > 1 {
                Divider()
                Button(role: .destructive) { onDelete(page) } label: { Label("Delete", systemImage: "trash") }
            }
        }
        .accessibilityLabel("Slide \(index + 1), \(page.title)")
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
        .accessibilityAction(named: "Rename Page") { onRename(page) }
    }

    /// + Add Page at the bottom of the column: Moodboard, Sketch or Blank, then the name prompt.
    private var addButton: some View {
        Menu {
            ForEach(PageKind.addMenuOrder) { kind in
                Button { onAddPage(kind) } label: {
                    Label(kind.addMenuName, systemImage: kind == .blank ? "square" : kind.icon)
                }
            }
        } label: {
            Label("Add Page", systemImage: "plus")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.primary)
                .frame(maxWidth: .infinity)
                .frame(height: 40)
                .liquidGlass(cornerRadius: 12)
        }
        .menuOrder(.fixed)
        .accessibilityLabel("Add page")
        .accessibilityHint("Choose Moodboard, Sketch or Blank, then name the page")
    }
}

extension PageStrip {
    /// Marks a drag as a page from this strip (the board ignores it).
    static let dragPrefix = "page:"
}

/// Moves the dragged slide live as it passes over other slides; drop ends the drag.
private struct PageReorderDropDelegate: DropDelegate {
    let targetID: UUID
    let pages: [CanvasPage]
    @Binding var draggingID: UUID?
    @Binding var recorded: Bool
    let onReorder: (UUID, Int, Bool) -> Void

    func validateDrop(info: DropInfo) -> Bool { draggingID != nil }

    func dropEntered(info: DropInfo) {
        guard let dragging = draggingID, dragging != targetID,
              let from = pages.firstIndex(where: { $0.id == dragging }),
              let to = pages.firstIndex(where: { $0.id == targetID }), from != to else { return }
        let first = !recorded
        recorded = true
        onReorder(dragging, to, first)
    }

    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }

    func performDrop(info: DropInfo) -> Bool {
        let wasDragging = draggingID != nil
        draggingID = nil
        recorded = false
        return wasDragging
    }
}

/// One slide's thumbnail: the cached snapshot for this version of the page, else the previous
/// snapshot (or a light placeholder) while a fresh one renders just after the current interaction.
private struct SlideThumbnailImage: View {
    let page: CanvasPage
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Theme.background
            if let shown = SlideThumbnails.cached(page) ?? image {
                Image(uiImage: shown)
                    .resizable()
                    .scaledToFit()
            } else {
                Theme.card.opacity(0.6)
            }
        }
        .task(id: page) { @MainActor in
            guard SlideThumbnails.cached(page) == nil else { return }
            if image == nil { image = SlideThumbnails.previous(page) }
            // Render after the current gesture / tap has finished, not in the middle of it.
            // ~1 s after the last change, so a run of edits re-renders the slide once, not every time.
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            guard !Task.isCancelled else { return }
            image = SlideThumbnails.render(page)
        }
        .allowsHitTesting(false)
    }
}
