import Foundation
import CoreGraphics
import PencilKit

/// Element-based layers: every item on a page – photo, stroke, shape, text, sticker, frame –
/// is its own layer, stacked by `z` (higher = on top).
extension CanvasPage {

    // MARK: Migration & copies

    /// Turns legacy page layers and drawings into independent elements and gives every element
    /// a unique, gap-free stacking order.
    mutating func normalizeLayers() {
        // Already element-based: just make the stacking order unique and gap-free.
        if layers.isEmpty && drawing.isEmpty {
            let ordered = items.sorted { $0.z < $1.z }.map(\.id)
            restack(topFirst: Array(ordered.reversed()))
            for index in items.indices { items[index].layerID = nil }
            return
        }
        var ordered: [BoardItem] = []
        let layerIDs = Set(layers.map(\.id))
        // Frames first (they used to sit below every layer).
        ordered += items.filter { $0.kind == .artboard }.sorted { $0.z < $1.z }
        if !drawing.isEmpty {
            ordered += CanvasPage.strokeElements(fromBoardDrawing: drawing)
            drawing = Data()
        }
        for layer in layers {
            var layerItems = items.filter { $0.layerID == layer.id && $0.kind != .artboard }.sorted { $0.z < $1.z }
            layerItems += CanvasPage.strokeElements(fromBoardDrawing: layer.drawing)
            for index in layerItems.indices {
                let combined = (layerItems[index].opacity ?? 1) * layer.opacity
                layerItems[index].opacity = combined >= 0.999 ? nil : combined
                if !layer.isVisible { layerItems[index].isHidden = true }
                if layer.isLocked { layerItems[index].isLocked = true }
            }
            ordered += layerItems
        }
        ordered += items.filter { item in
            item.kind != .artboard && (item.layerID.map { !layerIDs.contains($0) } ?? true)
        }.sorted { $0.z < $1.z }
        for index in ordered.indices {
            ordered[index].layerID = nil
            ordered[index].z = index + 1
        }
        items = ordered
        layers = []
    }

    /// A full copy with new IDs for the page and its elements.
    func duplicated(title newTitle: String? = nil) -> CanvasPage {
        var copy = self
        copy.normalizeLayers()
        copy.id = UUID()
        if let newTitle = newTitle { copy.title = newTitle }
        copy.items = copy.items.map { item in
            var i = item
            i.id = UUID()
            return i
        }
        return copy
    }

    var topZ: Int { items.map(\.z).max() ?? 0 }

    /// Re-stacks the elements in the given order (first = top) without gaps.
    mutating func restack(topFirst ids: [UUID]) {
        let count = ids.count
        var rank: [UUID: Int] = [:]
        for (offset, id) in ids.enumerated() { rank[id] = count - offset }
        for index in items.indices {
            if let z = rank[items[index].id] { items[index].z = z }
        }
    }

    /// Default mirror line: centre of the first frame, or of the board.
    var defaultSymmetryX: CGFloat {
        if let frame = items.first(where: { $0.kind == .artboard }) { return CGFloat(frame.x) }
        return Board.center.x
    }

    /// The vertical symmetry axis. It can be moved anywhere, inside or outside the frame.
    var symmetryAxisX: CGFloat {
        symmetryX.map { CGFloat($0) } ?? defaultSymmetryX
    }

    // MARK: Stroke elements

    /// One element per stroke, from a drawing stored in board coordinates.
    static func strokeElements(fromBoardDrawing data: Data) -> [BoardItem] {
        guard !data.isEmpty, let drawing = try? PKDrawing(data: data) else { return [] }
        return drawing.strokes.compactMap { strokeElement(from: $0) }
    }

    /// Makes a stroke element from a stroke in board coordinates.
    static func strokeElement(from stroke: PKStroke) -> BoardItem? {
        let bounds = stroke.renderBounds.insetBy(dx: -2, dy: -2)
        guard bounds.width.isFinite, bounds.height.isFinite, bounds.width > 0, bounds.height > 0 else { return nil }
        var local = stroke
        local.transform = stroke.transform.concatenating(CGAffineTransform(translationX: -bounds.minX, y: -bounds.minY))
        var item = BoardItem(kind: .stroke, x: Double(bounds.midX), y: Double(bounds.midY),
                             w: Double(max(bounds.width, 4)), h: Double(max(bounds.height, 4)))
        item.drawing = PKDrawing(strokes: [local]).dataRepresentation()
        item.baseW = Double(bounds.width)
        item.baseH = Double(bounds.height)
        return item
    }

    /// Makes one stroke element holding several strokes (board coordinates), e.g. after a merge.
    static func strokeElement(fromStrokes strokes: [PKStroke]) -> BoardItem? {
        guard !strokes.isEmpty else { return nil }
        let bounds = PKDrawing(strokes: strokes).bounds.insetBy(dx: -2, dy: -2)
        guard bounds.width > 0, bounds.height > 0 else { return nil }
        let shift = CGAffineTransform(translationX: -bounds.minX, y: -bounds.minY)
        let local = strokes.map { stroke -> PKStroke in
            var s = stroke
            s.transform = stroke.transform.concatenating(shift)
            return s
        }
        var item = BoardItem(kind: .stroke, x: Double(bounds.midX), y: Double(bounds.midY), w: Double(bounds.width), h: Double(bounds.height))
        item.drawing = PKDrawing(strokes: local).dataRepresentation()
        item.baseW = Double(bounds.width)
        item.baseH = Double(bounds.height)
        return item
    }

    /// Merges stroke element `upper` into stroke element `lower` (one element afterwards, in `lower`'s place).
    mutating func mergeStrokes(_ upper: UUID, into lower: UUID) -> UUID? {
        guard let a = items.first(where: { $0.id == upper }), let b = items.first(where: { $0.id == lower }),
              a.kind == .stroke, b.kind == .stroke else { return nil }
        let strokes = ElementGeometry.boardStrokes(of: b) + ElementGeometry.boardStrokes(of: a)
        guard var merged = CanvasPage.strokeElement(fromStrokes: strokes) else { return nil }
        merged.z = b.z
        merged.opacity = a.opacity ?? b.opacity
        items.removeAll { $0.id == upper || $0.id == lower }
        items.append(merged)
        return merged.id
    }

    // MARK: Eraser

    /// Erases along `path` (board points) with `radius` (board units) from stroke elements:
    /// strokes are cut where the eraser passes, and elements with nothing left are removed.
    /// Returns true when anything changed.
    /// `wholeStrokes` = Apple's object (vector) eraser: any stroke the eraser touches is removed whole.
    @discardableResult
    mutating func eraseStrokes(_ ids: Set<UUID>, along rawPath: [CGPoint], radius: CGFloat, wholeStrokes: Bool = false) -> Bool {
        // Fill the gaps between sampled points so a fast Pencil stroke erases continuously.
        let path = ElementGeometry.densified(rawPath, step: max(radius / 2, 0.5))
        var changed = false
        var removed: Set<UUID> = []
        for index in items.indices where ids.contains(items[index].id) && items[index].kind == .stroke {
            let item = items[index]
            guard let data = item.drawing, let drawing = try? PKDrawing(data: data),
                  let baseW = item.baseW, let baseH = item.baseH, item.w > 0, item.h > 0 else { continue }
            // Eraser path in the element's local drawing coordinates.
            let sx = CGFloat(baseW / item.w), sy = CGFloat(baseH / item.h)
            let local = path.map { point -> CGPoint in
                var p = ElementGeometry.localPoint(board: point, in: item)
                if item.flipX { p.x = CGFloat(item.w) - p.x }
                if item.flipY { p.y = CGFloat(item.h) - p.y }
                return CGPoint(x: p.x * sx, y: p.y * sy)
            }
            let r = radius * max(sx, sy)
            var output: [PKStroke] = []
            var touched = false
            for stroke in drawing.strokes {
                if wholeStrokes {
                    if ElementGeometry.touches(stroke, erasingAlong: local, radius: r) { touched = true } else { output.append(stroke) }
                    continue
                }
                let pieces = ElementGeometry.split(stroke, erasingAlong: local, radius: r)
                if pieces.count != 1 || pieces.first?.path.count != stroke.path.count { touched = true }
                output += pieces
            }
            guard touched else { continue }
            changed = true
            if output.isEmpty {
                removed.insert(item.id)
            } else {
                items[index].drawing = PKDrawing(strokes: output).dataRepresentation()
            }
        }
        items.removeAll { removed.contains($0.id) }
        return changed
    }

    // MARK: Lasso, copy & paste (elements)

    /// Visible, unlocked elements whose centre lies inside `loop` (board coordinates).
    func lassoSelect(_ loop: [CGPoint]) -> LassoSelection {
        guard loop.count > 2 else { return LassoSelection() }
        let path = CGMutablePath()
        path.addLines(between: loop)
        path.closeSubpath()
        var result = LassoSelection()
        for item in items where item.kind != .artboard && !item.isLocked && !item.hidden {
            if path.contains(CGPoint(x: item.x, y: item.y)) { result.itemIDs.insert(item.id) }
        }
        return result
    }

    func bounds(of selection: LassoSelection) -> CGRect? {
        var rect: CGRect?
        for item in items where selection.itemIDs.contains(item.id) {
            let frame = ElementGeometry.boardBounds(of: item)
            rect = rect.map { $0.union(frame) } ?? frame
        }
        return rect
    }

    mutating func transformSelection(_ selection: LassoSelection, _ change: (inout BoardItem) -> Void) {
        for i in items.indices where selection.itemIDs.contains(items[i].id) {
            change(&items[i])
        }
    }

    mutating func deleteSelection(_ selection: LassoSelection) {
        items.removeAll { selection.itemIDs.contains($0.id) }
    }

    func copySelection(_ selection: LassoSelection) -> CanvasClipboard {
        CanvasClipboard(items: items.filter { selection.itemIDs.contains($0.id) }.sorted { $0.z < $1.z })
    }

    /// Pastes on top of everything, shifted by `shift`. Returns the pasted elements as a selection.
    mutating func paste(_ clipboard: CanvasClipboard, shift: CGSize) -> LassoSelection {
        var selection = LassoSelection()
        var z = topZ
        for item in clipboard.items {
            var copy = item
            copy.id = UUID()
            copy.x += Double(shift.width)
            copy.y += Double(shift.height)
            copy.isLocked = false
            copy.isHidden = nil
            z += 1
            copy.z = z
            items.append(copy)
            selection.itemIDs.insert(copy.id)
        }
        return selection
    }
}

/// What Copy puts on the canvas clipboard.
struct CanvasClipboard {
    var items: [BoardItem]
    var pasteCount = 0
    var isEmpty: Bool { items.isEmpty }
}

/// Elements chosen with the lasso.
struct LassoSelection: Equatable {
    var itemIDs: Set<UUID> = []
    var isEmpty: Bool { itemIDs.isEmpty }
}

enum CanvasGeometry {
    /// Reflection around a vertical line through `center` (horizontal flip) or a horizontal line (vertical flip).
    static func mirror(around center: CGPoint, horizontal: Bool) -> CGAffineTransform {
        horizontal
            ? CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: 2 * center.x, ty: 0)
            : CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: 2 * center.y)
    }
}

/// Geometry helpers shared by the eraser, lasso and merge.
enum ElementGeometry {
    /// Board point → the element's own frame coordinates (0…w × 0…h), undoing position and rotation.
    static func localPoint(board: CGPoint, in item: BoardItem) -> CGPoint {
        let angle = -CGFloat(item.rotation) * .pi / 180
        let dx = board.x - CGFloat(item.x), dy = board.y - CGFloat(item.y)
        return CGPoint(x: dx * cos(angle) - dy * sin(angle) + CGFloat(item.w) / 2,
                       y: dx * sin(angle) + dy * cos(angle) + CGFloat(item.h) / 2)
    }

    /// True when a board point lies on the element (inside its rotated frame).
    static func contains(_ item: BoardItem, board point: CGPoint, padding: CGFloat = 0) -> Bool {
        let p = localPoint(board: point, in: item)
        return p.x >= -padding && p.y >= -padding && p.x <= CGFloat(item.w) + padding && p.y <= CGFloat(item.h) + padding
    }

    /// Bounding box on the board, including rotation.
    static func boardBounds(of item: BoardItem) -> CGRect {
        let r = item.frame
        guard item.rotation != 0 else { return r }
        let t = CGAffineTransform(translationX: r.midX, y: r.midY)
            .rotated(by: CGFloat(item.rotation) * .pi / 180)
            .translatedBy(x: -r.midX, y: -r.midY)
        return r.applying(t)
    }

    /// Local drawing coordinates → board coordinates for a stroke element (size, mirroring, rotation, position).
    static func boardTransform(for item: BoardItem) -> CGAffineTransform {
        let w = CGFloat(item.w), h = CGFloat(item.h)
        let sx = w / CGFloat(max(item.baseW ?? item.w, 0.001))
        let sy = h / CGFloat(max(item.baseH ?? item.h, 0.001))
        var t = CGAffineTransform(translationX: CGFloat(item.x), y: CGFloat(item.y))
            .rotated(by: CGFloat(item.rotation) * .pi / 180)
            .translatedBy(x: -w / 2, y: -h / 2)
        if item.flipX { t = t.translatedBy(x: w, y: 0).scaledBy(x: -1, y: 1) }
        if item.flipY { t = t.translatedBy(x: 0, y: h).scaledBy(x: 1, y: -1) }
        return t.scaledBy(x: sx, y: sy)
    }

    /// A stroke element's strokes in board coordinates.
    static func boardStrokes(of item: BoardItem) -> [PKStroke] {
        guard let data = item.drawing, let drawing = try? PKDrawing(data: data) else { return [] }
        return drawing.transformed(using: boardTransform(for: item)).strokes
    }

    /// Adds points along each segment (at most `step` apart) so hit tests don't skip between samples.
    static func densified(_ path: [CGPoint], step: CGFloat) -> [CGPoint] {
        guard path.count > 1, step > 0 else { return path }
        var result: [CGPoint] = [path[0]]
        for (a, b) in zip(path, path.dropFirst()) {
            let distance = hypot(b.x - a.x, b.y - a.y)
            let count = Int(distance / step)
            if count > 0 {
                for i in 1...count {
                    let t = CGFloat(i) / CGFloat(count + 1)
                    result.append(CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t))
                }
            }
            result.append(b)
        }
        return result
    }

    /// True when the eraser path passes over any part of the stroke.
    static func touches(_ stroke: PKStroke, erasingAlong path: [CGPoint], radius: CGFloat) -> Bool {
        let bounds = stroke.renderBounds.insetBy(dx: -radius, dy: -radius)
        guard path.contains(where: { bounds.contains($0) }) else { return false }
        let r2 = radius * radius
        for point in stroke.path.interpolatedPoints(by: .distance(1.5)) {
            let p = point.location.applying(stroke.transform)
            if path.contains(where: { q in (q.x - p.x) * (q.x - p.x) + (q.y - p.y) * (q.y - p.y) <= r2 }) { return true }
        }
        return false
    }

    /// Cuts a stroke where the eraser passes; returns the remaining pieces (0, 1 or more).
    static func split(_ stroke: PKStroke, erasingAlong path: [CGPoint], radius: CGFloat) -> [PKStroke] {
        guard !path.isEmpty else { return [stroke] }
        let bounds = stroke.renderBounds.insetBy(dx: -radius, dy: -radius)
        guard path.contains(where: { bounds.contains($0) }) else { return [stroke] }
        let points = Array(stroke.path.interpolatedPoints(by: .distance(1.5)))
        let r2 = radius * radius
        func erased(_ p: CGPoint) -> Bool {
            path.contains { q in
                let dx = q.x - p.x, dy = q.y - p.y
                return dx * dx + dy * dy <= r2
            }
        }
        var runs: [[PKStrokePoint]] = []
        var current: [PKStrokePoint] = []
        var cut = false
        for point in points {
            if erased(point.location.applying(stroke.transform)) {
                cut = true
                if current.count > 1 { runs.append(current) }
                current = []
            } else {
                current.append(point)
            }
        }
        if current.count > 1 { runs.append(current) }
        guard cut else { return [stroke] }
        return runs.map { run in
            PKStroke(ink: stroke.ink, path: PKStrokePath(controlPoints: run, creationDate: stroke.path.creationDate), transform: stroke.transform, mask: nil)
        }
    }
}
