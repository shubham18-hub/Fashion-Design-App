import SwiftUI
import UIKit
import Vision
import CoreImage

/// What the picture editor hands back to the canvas.
struct ImageEditResult {
    /// New pixels, or nil when only adjustments / mirroring changed.
    var image: UIImage?
    var opacity: Double
    var brightness: Double
    var contrast: Double
    var saturation: Double
    var flipX: Bool
    var flipY: Bool
}

/// Full-screen picture editor for references, garments and mannequins:
/// Erase and Restore with finger or Apple Pencil, Crop, Remove Background, Remove White,
/// Rotate, Mirror, and Opacity / Brightness / Contrast / Saturation. Undo, redo and reset.
struct ImageEditorView: View {
    enum Tool: String, CaseIterable, Identifiable {
        case erase = "Erase"
        case restore = "Restore"
        case crop = "Crop"
        case adjust = "Adjust"
        var id: String { rawValue }
        var icon: String {
            switch self {
            case .erase: return "eraser"
            case .restore: return "paintbrush.pointed"
            case .crop: return "crop"
            case .adjust: return "slider.horizontal.3"
            }
        }
    }

    private struct Snapshot {
        let working: UIImage
        let base: UIImage
    }

    let onCancel: () -> Void
    let onDone: (ImageEditResult) -> Void

    private let original: UIImage
    @State private var working: UIImage
    /// The original picture with the same crop / rotation as `working` (what Restore paints back).
    @State private var base: UIImage
    @State private var pixelsChanged = false
    @State private var undoStack: [Snapshot] = []
    @State private var redoStack: [Snapshot] = []

    @State private var tool: Tool
    @State private var stroke: [CGPoint] = []
    @State private var opacity: Double
    @State private var brightness: Double
    @State private var contrast: Double
    @State private var saturation: Double
    @State private var flipX: Bool
    @State private var flipY: Bool
    @State private var cropRect = CGRect(x: 0, y: 0, width: 1, height: 1)
    @State private var cropStart: CGRect?
    @State private var busy = false
    @State private var message: String?

    private let brushWidth: CGFloat = 34

    init(item: BoardItem, startTool: Tool = .erase, onCancel: @escaping () -> Void, onDone: @escaping (ImageEditResult) -> Void) {
        self.onCancel = onCancel
        self.onDone = onDone
        let current = ImageEditorView.prepared(ImageStore.image(for: item.image))
        let first = ImageEditorView.prepared(ImageStore.image(for: item.originalImage ?? item.image))
        original = first
        _working = State(initialValue: current)
        _base = State(initialValue: first.size == current.size ? first : current)
        _tool = State(initialValue: startTool)
        _opacity = State(initialValue: item.opacity ?? 1)
        _brightness = State(initialValue: item.brightness ?? 0)
        _contrast = State(initialValue: item.contrast ?? 1)
        _saturation = State(initialValue: item.saturation ?? 1)
        _flipX = State(initialValue: item.flipX)
        _flipY = State(initialValue: item.flipY)
    }

    private static func prepared(_ image: UIImage?) -> UIImage {
        guard let image = image else { return UIImage() }
        if image.isUprightScale1 && max(image.size.width, image.size.height) <= 2400 { return image }
        return image.normalized(maxDimension: 2400)
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            GeometryReader { geo in
                let area = CGRect(origin: .zero, size: geo.size).insetBy(dx: 30, dy: 24)
                let fit = aspectFitRect(working.size.width > 0 ? working.size : CGSize(width: 1, height: 1), in: area)
                ZStack(alignment: .topLeading) {
                    Checkerboard()
                        .frame(width: fit.width, height: fit.height)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                        .position(x: fit.midX, y: fit.midY)
                    picture(fit.size)
                        .frame(width: fit.width, height: fit.height)
                        .position(x: fit.midX, y: fit.midY)
                    if tool == .erase || tool == .restore {
                        Color.clear
                            .contentShape(Rectangle())
                            .frame(width: fit.width, height: fit.height)
                            .gesture(brushGesture(fit.size))
                            .position(x: fit.midX, y: fit.midY)
                    }
                    if tool == .crop {
                        cropOverlay(fit.size)
                            .frame(width: fit.width, height: fit.height)
                            .position(x: fit.midX, y: fit.midY)
                    }
                    if busy {
                        ProgressView()
                            .controlSize(.large)
                            .padding(24)
                            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
                            .position(x: geo.size.width / 2, y: geo.size.height / 2)
                    }
                }
            }
            .background(Theme.card.opacity(0.5))
            bottomBar
        }
        .background(Theme.background.ignoresSafeArea())
        .toast($message)
    }

    // MARK: Top bar

    private var topBar: some View {
        HStack(spacing: 16) {
            Button("Cancel", action: onCancel)
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(Theme.ink)
            Spacer()
            Text("Edit Picture")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(Theme.ink)
            Spacer()
            iconButton("arrow.uturn.backward", label: "Undo", enabled: !undoStack.isEmpty, action: undo)
            iconButton("arrow.uturn.forward", label: "Redo", enabled: !redoStack.isEmpty, action: redo)
            Button {
                onDone(ImageEditResult(image: pixelsChanged ? working : nil, opacity: opacity, brightness: brightness,
                                       contrast: contrast, saturation: saturation, flipX: flipX, flipY: flipY))
            } label: {
                Text("Done")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Theme.softWhite)
                    .padding(.horizontal, 26)
                    .padding(.vertical, 10)
                    .background(Theme.primary, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 10)
        .background(Theme.background)
    }

    private func iconButton(_ icon: String, label: String, enabled: Bool = true, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 20))
                .foregroundStyle(Theme.ink)
                .frame(width: 44, height: 44)
                .opacity(enabled ? 1 : 0.35)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(label)
    }

    // MARK: Picture with live preview

    private func displayPoints(_ size: CGSize) -> [CGPoint] {
        stroke.map { CGPoint(x: flipX ? size.width - $0.x : $0.x, y: flipY ? size.height - $0.y : $0.y) }
    }

    private func picture(_ size: CGSize) -> some View {
        let points = displayPoints(size)
        return ZStack {
            Image(uiImage: working)
                .resizable()
                .mask {
                    Canvas { context, canvasSize in
                        context.fill(Path(CGRect(origin: .zero, size: canvasSize)), with: .color(.black))
                        if tool == .erase, !points.isEmpty {
                            context.blendMode = .destinationOut
                            context.stroke(strokePath(points), with: .color(.black), style: StrokeStyle(lineWidth: brushWidth, lineCap: .round, lineJoin: .round))
                        }
                    }
                }
            if tool == .restore, !points.isEmpty {
                Image(uiImage: base)
                    .resizable()
                    .mask {
                        Canvas { context, _ in
                            context.stroke(strokePath(points), with: .color(.black), style: StrokeStyle(lineWidth: brushWidth, lineCap: .round, lineJoin: .round))
                        }
                    }
            }
        }
        .scaleEffect(x: flipX ? -1 : 1, y: flipY ? -1 : 1)
        .brightness(brightness)
        .contrast(contrast)
        .saturation(saturation)
        .opacity(opacity)
    }

    private func strokePath(_ points: [CGPoint]) -> Path {
        var path = Path()
        if points.count == 1, let p = points.first {
            path.move(to: p)
            path.addLine(to: CGPoint(x: p.x + 0.1, y: p.y))
        } else {
            path.addLines(points)
        }
        return path
    }

    // MARK: Brush (erase / restore)

    private func brushGesture(_ size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .onChanged { value in stroke.append(value.location) }
            .onEnded { _ in
                commitStroke(size)
                stroke = []
            }
    }

    private func commitStroke(_ size: CGSize) {
        guard !stroke.isEmpty, size.width > 0, working.size.width > 0 else { return }
        let k = working.size.width / size.width
        let points = stroke.map { p -> CGPoint in
            CGPoint(x: (flipX ? size.width - p.x : p.x) * k, y: (flipY ? size.height - p.y : p.y) * k)
        }
        let width = brushWidth * k
        let pixelSize = working.size
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = false
        let current = working
        let source = base
        let erase = tool == .erase
        let result = UIGraphicsImageRenderer(size: pixelSize, format: format).image { context in
            current.draw(in: CGRect(origin: .zero, size: pixelSize))
            let cg = context.cgContext
            cg.setLineCap(.round)
            cg.setLineJoin(.round)
            cg.setLineWidth(width)
            if points.count == 1 {
                cg.addEllipse(in: CGRect(x: points[0].x - width / 2, y: points[0].y - width / 2, width: width, height: width))
            } else {
                cg.addLines(between: points)
                cg.replacePathWithStrokedPath()
            }
            if erase {
                cg.setBlendMode(.clear)
                cg.fillPath()
            } else {
                cg.clip()
                cg.clear(CGRect(origin: .zero, size: pixelSize))
                source.draw(in: CGRect(origin: .zero, size: pixelSize))
            }
        }
        push()
        working = result
        pixelsChanged = true
    }

    // MARK: Crop

    private func cropOverlay(_ size: CGSize) -> some View {
        let rect = CGRect(x: cropRect.minX * size.width, y: cropRect.minY * size.height,
                          width: cropRect.width * size.width, height: cropRect.height * size.height)
        return ZStack(alignment: .topLeading) {
            Path { path in
                path.addRect(CGRect(origin: .zero, size: size))
                path.addRect(rect)
            }
            .fill(Color.black.opacity(0.45), style: FillStyle(eoFill: true))
            .allowsHitTesting(false)
            Rectangle()
                .stroke(Color.white, lineWidth: 2)
                .frame(width: rect.width, height: rect.height)
                .contentShape(Rectangle())
                .position(x: rect.midX, y: rect.midY)
                .gesture(cropGesture(size, corner: nil))
            ForEach(0..<4, id: \.self) { corner in
                let point = CGPoint(x: corner % 2 == 0 ? rect.minX : rect.maxX, y: corner < 2 ? rect.minY : rect.maxY)
                Circle()
                    .fill(Color.white)
                    .overlay(Circle().stroke(Theme.primary, lineWidth: 3))
                    .frame(width: 26, height: 26)
                    .frame(width: 54, height: 54)
                    .contentShape(Rectangle())
                    .position(point)
                    .gesture(cropGesture(size, corner: corner))
                    .accessibilityLabel("Crop corner")
            }
        }
    }

    /// Corner 0 = top-left, 1 = top-right, 2 = bottom-left, 3 = bottom-right, nil = move the whole box.
    private func cropGesture(_ size: CGSize, corner: Int?) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                if cropStart == nil { cropStart = cropRect }
                guard let start = cropStart, size.width > 0, size.height > 0 else { return }
                let dx = value.translation.width / size.width
                let dy = value.translation.height / size.height
                let minSide: CGFloat = 0.08
                var r = start
                switch corner {
                case .none:
                    r.origin.x = min(max(0, start.minX + dx), 1 - start.width)
                    r.origin.y = min(max(0, start.minY + dy), 1 - start.height)
                case .some(let c):
                    var minX = start.minX, minY = start.minY, maxX = start.maxX, maxY = start.maxY
                    if c % 2 == 0 { minX = min(max(0, start.minX + dx), maxX - minSide) } else { maxX = max(min(1, start.maxX + dx), minX + minSide) }
                    if c < 2 { minY = min(max(0, start.minY + dy), maxY - minSide) } else { maxY = max(min(1, start.maxY + dy), minY + minSide) }
                    r = CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
                }
                cropRect = r
            }
            .onEnded { _ in cropStart = nil }
    }

    private func applyCrop() {
        var r = cropRect
        if flipX { r.origin.x = 1 - r.minX - r.width }
        if flipY { r.origin.y = 1 - r.minY - r.height }
        guard r.width < 0.999 || r.height < 0.999,
              let newWorking = working.cropped(toNormalized: r),
              let newBase = base.cropped(toNormalized: r) else { return }
        push()
        working = newWorking
        base = newBase
        pixelsChanged = true
        cropRect = CGRect(x: 0, y: 0, width: 1, height: 1)
        message = "Cropped"
    }

    // MARK: Bottom bar

    private var bottomBar: some View {
        VStack(spacing: 12) {
            if tool == .adjust {
                adjustments
            } else if tool == .crop {
                HStack(spacing: 12) {
                    Button { cropRect = CGRect(x: 0, y: 0, width: 1, height: 1) } label: { Text("Reset Box").frame(maxWidth: 200) }
                        .buttonStyle(SecondaryButtonStyle(compact: true))
                    Button(action: applyCrop) { Label("Apply Crop", systemImage: "checkmark").frame(maxWidth: 200) }
                        .buttonStyle(PrimaryButtonStyle(compact: true))
                }
            } else {
                Text(tool == .erase ? "Rub over the picture with your finger or Apple Pencil to erase."
                                    : "Paint over erased parts to bring them back.")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.inkSecondary)
            }

            HStack(spacing: 8) {
                ForEach(Tool.allCases) { option in
                    Button { tool = option } label: {
                        VStack(spacing: 4) {
                            Image(systemName: option.icon).font(.system(size: 19))
                            Text(option.rawValue).font(.system(size: 11, weight: .semibold))
                        }
                        .foregroundStyle(tool == option ? Theme.softWhite : Theme.ink)
                        .frame(width: 76, height: 56)
                        .background(tool == option ? Theme.primary : Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(tool == option ? .isSelected : [])
                }
                Rectangle().fill(Theme.border).frame(width: 1, height: 40).padding(.horizontal, 6)
                actionButton("Remove BG", icon: "person.crop.rectangle.badge.plus", action: removeBackground)
                actionButton("Remove White", icon: "drop.halffull", action: removeWhite)
                actionButton("Rotate", icon: "rotate.right", action: rotate)
                actionButton("Mirror ↔", icon: "arrow.left.and.right.righttriangle.left.righttriangle.right") { flipX.toggle() }
                actionButton("Mirror ↕", icon: "arrow.up.and.down.righttriangle.up.righttriangle.down") { flipY.toggle() }
                actionButton("Reset", icon: "arrow.counterclockwise", action: resetAll)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 16)
        .frame(maxWidth: .infinity)
        .background(Theme.background)
    }

    private func actionButton(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 18))
                Text(title).font(.system(size: 10, weight: .medium)).lineLimit(1).minimumScaleFactor(0.7)
            }
            .foregroundStyle(Theme.ink)
            .frame(width: 74, height: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(busy)
        .accessibilityLabel(title)
    }

    private var adjustments: some View {
        VStack(spacing: 8) {
            slider("Opacity", value: $opacity, range: 0.1...1, format: { "\(Int(($0 * 100).rounded()))%" })
            slider("Brightness", value: $brightness, range: -0.4...0.4, format: { String(format: "%+.0f", $0 * 100) })
            slider("Contrast", value: $contrast, range: 0.5...1.8, format: { String(format: "%.0f%%", $0 * 100) })
            slider("Saturation", value: $saturation, range: 0...2, format: { String(format: "%.0f%%", $0 * 100) })
            Button("Reset adjustments") {
                opacity = 1; brightness = 0; contrast = 1; saturation = 1
            }
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(Theme.primary)
        }
        .frame(maxWidth: 620)
    }

    private func slider(_ title: String, value: Binding<Double>, range: ClosedRange<Double>, format: @escaping (Double) -> String) -> some View {
        HStack(spacing: 12) {
            Text(title).font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.ink).frame(width: 90, alignment: .leading)
            Slider(value: value, in: range).tint(Theme.primary)
            Text(format(value.wrappedValue)).font(.system(size: 12, design: .monospaced)).foregroundStyle(Theme.inkSecondary).frame(width: 54, alignment: .trailing)
        }
    }

    // MARK: Actions

    private func push() {
        undoStack.append(Snapshot(working: working, base: base))
        if undoStack.count > 15 { undoStack.removeFirst() }
        redoStack.removeAll()
    }

    private func undo() {
        guard let previous = undoStack.popLast() else { return }
        redoStack.append(Snapshot(working: working, base: base))
        working = previous.working
        base = previous.base
        pixelsChanged = true
    }

    private func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(Snapshot(working: working, base: base))
        working = next.working
        base = next.base
        pixelsChanged = true
    }

    private func rotate() {
        push()
        working = working.rotatedClockwise()
        base = base.rotatedClockwise()
        pixelsChanged = true
        cropRect = CGRect(x: 0, y: 0, width: 1, height: 1)
    }

    private func resetAll() {
        push()
        working = original
        base = original
        pixelsChanged = true
        opacity = 1; brightness = 0; contrast = 1; saturation = 1
        flipX = false; flipY = false
        cropRect = CGRect(x: 0, y: 0, width: 1, height: 1)
        message = "Back to the original picture"
    }

    private func removeBackground() {
        let source = working
        busy = true
        DispatchQueue.global(qos: .userInitiated).async {
            let result = PictureTools.liftSubject(source)
            DispatchQueue.main.async {
                busy = false
                if let result = result {
                    push()
                    working = result
                    pixelsChanged = true
                    message = "Background removed"
                } else {
                    message = "Couldn't find a subject – try Remove White or Erase"
                }
            }
        }
    }

    private func removeWhite() {
        let source = working
        busy = true
        DispatchQueue.global(qos: .userInitiated).async {
            let result = PictureTools.removeWhite(source)
            DispatchQueue.main.async {
                busy = false
                if let result = result {
                    push()
                    working = result
                    pixelsChanged = true
                    message = "White background removed"
                }
            }
        }
    }
}

/// Background removal helpers (run off the main thread).
enum PictureTools {
    /// Cuts out the main subject with Vision (iOS 17). Needs a real device; returns nil if no subject is found.
    static func liftSubject(_ image: UIImage) -> UIImage? {
        guard let cg = image.cgImage else { return nil }
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cgImage: cg, options: [:])
        do {
            try handler.perform([request])
            guard let observation = request.results?.first else { return nil }
            let buffer = try observation.generateMaskedImage(ofInstances: observation.allInstances, from: handler, croppedToInstancesExtent: false)
            let ci = CIImage(cvPixelBuffer: buffer)
            guard let output = CIContext().createCGImage(ci, from: ci.extent) else { return nil }
            return UIImage(cgImage: output)
        } catch {
            return nil
        }
    }

    /// Makes white and near-white pixels transparent (soft edge), e.g. for sketches and flats on white paper.
    static func removeWhite(_ image: UIImage) -> UIImage? {
        guard let cg = image.cgImage else { return nil }
        let w = cg.width, h = cg.height
        guard let context = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let raw = context.data else { return nil }
        context.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        let pixels = raw.bindMemory(to: UInt8.self, capacity: w * h * 4)
        let lower = 205.0, upper = 248.0
        for i in stride(from: 0, to: w * h * 4, by: 4) {
            let a = Double(pixels[i + 3])
            guard a > 0 else { continue }
            // Un-premultiply to judge how white the pixel really is.
            let r = Double(pixels[i]) * 255 / a, g = Double(pixels[i + 1]) * 255 / a, b = Double(pixels[i + 2]) * 255 / a
            let m = min(r, g, b)
            guard m > lower else { continue }
            let keep = max(0, min(1, (upper - m) / (upper - lower)))
            pixels[i] = UInt8(Double(pixels[i]) * keep)
            pixels[i + 1] = UInt8(Double(pixels[i + 1]) * keep)
            pixels[i + 2] = UInt8(Double(pixels[i + 2]) * keep)
            pixels[i + 3] = UInt8(a * keep)
        }
        guard let output = context.makeImage() else { return nil }
        return UIImage(cgImage: output)
    }
}
