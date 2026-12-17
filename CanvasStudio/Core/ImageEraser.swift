import UIKit

/// Erases parts of a picture on the canvas (used for locked reference pictures and the Body croquis).
/// The eraser path is recorded in screen space while Apple's eraser is in use; it is mapped back
/// into the picture's own pixels (position, size, rotation and mirroring) and cleared there.
@MainActor
enum ImageEraser {
    /// - Parameters:
    ///   - item: the picture being erased.
    ///   - path: the eraser path in screen coordinates.
    ///   - width: eraser width in screen points.
    ///   - screenToBoard: converts screen points to board points.
    ///   - boardScale: current zoom (screen points per board point).
    static func erase(_ item: BoardItem, path: [CGPoint], width: CGFloat, screenToBoard: CGAffineTransform, boardScale: CGFloat) -> UIImage? {
        guard let source = ImageStore.image(for: item.image), !path.isEmpty,
              item.w > 0, item.h > 0, boardScale > 0 else { return nil }
        let base = source.isUprightScale1 && max(source.size.width, source.size.height) <= 2400 ? source : source.normalized(maxDimension: 2400)
        let pixelSize = base.size
        guard pixelSize.width > 0, pixelSize.height > 0 else { return nil }

        // The picture fills its frame (aspect fill), centred.
        let w = CGFloat(item.w), h = CGFloat(item.h)
        let pixelsPerPoint = max(pixelSize.width / w, pixelSize.height / h)
        let angle = -CGFloat(item.rotation) * .pi / 180
        let cosA = cos(angle), sinA = sin(angle)
        let center = CGPoint(x: item.x, y: item.y)

        func toPixel(_ screen: CGPoint) -> CGPoint {
            let board = screen.applying(screenToBoard)
            let dx = board.x - center.x, dy = board.y - center.y
            var lx = dx * cosA - dy * sinA
            var ly = dx * sinA + dy * cosA
            if item.flipX { lx = -lx }
            if item.flipY { ly = -ly }
            return CGPoint(x: lx * pixelsPerPoint + pixelSize.width / 2,
                           y: ly * pixelsPerPoint + pixelSize.height / 2)
        }

        let pixelWidth = max(2, width / boardScale * pixelsPerPoint)
        let points = path.map(toPixel)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: pixelSize, format: format).image { context in
            base.draw(in: CGRect(origin: .zero, size: pixelSize))
            let cg = context.cgContext
            cg.setBlendMode(.clear)
            cg.setLineCap(.round)
            cg.setLineJoin(.round)
            cg.setLineWidth(pixelWidth)
            if points.count == 1 {
                let p = points[0]
                cg.fillEllipse(in: CGRect(x: p.x - pixelWidth / 2, y: p.y - pixelWidth / 2, width: pixelWidth, height: pixelWidth))
            } else {
                cg.addLines(between: points)
                cg.strokePath()
            }
        }
    }

    /// Converts a screen point into the picture's own (unrotated, unflipped-frame) coordinates,
    /// 0...w × 0...h in board units – used to preview erasing live on the canvas.
    static func localPoint(_ screen: CGPoint, in item: BoardItem, screenToBoard: CGAffineTransform) -> CGPoint {
        let board = screen.applying(screenToBoard)
        let angle = -CGFloat(item.rotation) * .pi / 180
        let dx = board.x - CGFloat(item.x), dy = board.y - CGFloat(item.y)
        return CGPoint(x: dx * cos(angle) - dy * sin(angle) + CGFloat(item.w) / 2,
                       y: dx * sin(angle) + dy * cos(angle) + CGFloat(item.h) / 2)
    }

    /// Board-space bounding box of a picture, including rotation.
    static func boardBounds(of item: BoardItem) -> CGRect {
        let r = item.frame
        guard item.rotation != 0 else { return r }
        let transform = CGAffineTransform(translationX: r.midX, y: r.midY)
            .rotated(by: CGFloat(item.rotation) * .pi / 180)
            .translatedBy(x: -r.midX, y: -r.midY)
        return r.applying(transform)
    }
}
