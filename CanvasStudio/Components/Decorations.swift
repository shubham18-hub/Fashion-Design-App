import SwiftUI

/// Dress-form (mannequin) outline – app mark and the Sketch page icon.
struct DressFormShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * w, y: rect.minY + y * h) }
        var path = Path()
        path.addEllipse(in: CGRect(x: rect.minX + 0.42 * w, y: rect.minY, width: 0.16 * w, height: 0.1 * h))
        path.move(to: p(0.5, 0.1))
        path.addLine(to: p(0.5, 0.16))
        path.move(to: p(0.38, 0.16))
        path.addLine(to: p(0.62, 0.16))
        path.addQuadCurve(to: p(0.86, 0.26), control: p(0.8, 0.17))
        path.addQuadCurve(to: p(0.68, 0.52), control: p(0.86, 0.42))
        path.addQuadCurve(to: p(0.84, 0.76), control: p(0.66, 0.64))
        path.addQuadCurve(to: p(0.16, 0.76), control: p(0.5, 0.84))
        path.addQuadCurve(to: p(0.32, 0.52), control: p(0.34, 0.64))
        path.addQuadCurve(to: p(0.14, 0.26), control: p(0.14, 0.42))
        path.addQuadCurve(to: p(0.38, 0.16), control: p(0.2, 0.17))
        path.move(to: p(0.5, 0.8))
        path.addLine(to: p(0.5, 0.97))
        path.move(to: p(0.3, 0.98))
        path.addLine(to: p(0.7, 0.98))
        return path
    }
}

struct LeafShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: rect.midX, y: rect.maxY), control: CGPoint(x: rect.maxX + rect.width * 0.1, y: rect.midY))
        path.addQuadCurve(to: CGPoint(x: rect.midX, y: rect.minY), control: CGPoint(x: rect.minX - rect.width * 0.1, y: rect.midY))
        path.closeSubpath()
        return path
    }
}

struct LeafVein: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY + rect.height * 0.08))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        for t in stride(from: 0.25, through: 0.8, by: 0.18) {
            let y = rect.minY + rect.height * CGFloat(t)
            path.move(to: CGPoint(x: rect.midX, y: y + rect.height * 0.08))
            path.addLine(to: CGPoint(x: rect.midX + rect.width * 0.3, y: y))
            path.move(to: CGPoint(x: rect.midX, y: y + rect.height * 0.08))
            path.addLine(to: CGPoint(x: rect.midX - rect.width * 0.3, y: y))
        }
        return path
    }
}

/// Botanical branch sticker (like the leaves in the moodboard mockup).
struct LeafBranch: View {
    var color: Color

    private struct Leaf {
        let x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat, angle: Double
    }

    private let leaves: [Leaf] = [
        Leaf(x: 0.62, y: 0.12, w: 0.2, h: 0.26, angle: 30),
        Leaf(x: 0.36, y: 0.24, w: 0.2, h: 0.28, angle: -40),
        Leaf(x: 0.7, y: 0.38, w: 0.22, h: 0.28, angle: 60),
        Leaf(x: 0.3, y: 0.5, w: 0.22, h: 0.3, angle: -55),
        Leaf(x: 0.66, y: 0.64, w: 0.22, h: 0.28, angle: 70),
        Leaf(x: 0.28, y: 0.76, w: 0.2, h: 0.26, angle: -65)
    ]

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack {
                Path { path in
                    path.move(to: CGPoint(x: 0.42 * w, y: h))
                    path.addQuadCurve(to: CGPoint(x: 0.6 * w, y: 0.02 * h), control: CGPoint(x: 0.4 * w, y: 0.45 * h))
                }
                .stroke(color.opacity(0.9), lineWidth: max(1.5, w * 0.012))
                ForEach(Array(leaves.enumerated()), id: \.offset) { _, leaf in
                    ZStack {
                        LeafShape()
                            .fill(LinearGradient(colors: [color.opacity(0.65), color], startPoint: .top, endPoint: .bottom))
                        LeafVein()
                            .stroke(Color.white.opacity(0.35), lineWidth: max(0.5, w * 0.004))
                    }
                    .frame(width: leaf.w * w, height: leaf.h * h)
                    .rotationEffect(.degrees(leaf.angle))
                    .position(x: leaf.x * w, y: leaf.y * h)
                }
            }
        }
    }
}

/// Washi tape strip with zig-zag ends.
struct WashiTapeShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let teeth = 5
        let step = rect.height / CGFloat(teeth)
        let depth = min(rect.width * 0.04, step * 0.6)
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        for i in 0..<teeth {
            let y = rect.minY + CGFloat(i) * step
            path.addLine(to: CGPoint(x: rect.maxX - depth, y: y + step / 2))
            path.addLine(to: CGPoint(x: rect.maxX, y: y + step))
        }
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        for i in (0..<teeth).reversed() {
            let y = rect.minY + CGFloat(i) * step
            path.addLine(to: CGPoint(x: rect.minX + depth, y: y + step / 2))
            path.addLine(to: CGPoint(x: rect.minX, y: y))
        }
        path.closeSubpath()
        return path
    }
}

struct FlowerSticker: View {
    var color: Color

    var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height)
            ZStack {
                ForEach(0..<6, id: \.self) { i in
                    Ellipse()
                        .fill(color)
                        .frame(width: s * 0.32, height: s * 0.5)
                        .offset(y: -s * 0.22)
                        .rotationEffect(.degrees(Double(i) * 60))
                }
                Circle()
                    .fill(Theme.primary)
                    .frame(width: s * 0.24, height: s * 0.24)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }
}

struct StarShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let outer = min(rect.width, rect.height) / 2
        let inner = outer * 0.45
        for i in 0..<10 {
            let radius = i % 2 == 0 ? outer : inner
            let angle = Double(i) * .pi / 5 - .pi / 2
            let point = CGPoint(x: center.x + CGFloat(cos(angle)) * radius, y: center.y + CGFloat(sin(angle)) * radius)
            if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }
}

struct TriangleShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

/// Rounded-top arch (used for shapes and arch photo frames).
struct ArchShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let radius = rect.width / 2
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + radius))
        path.addArc(center: CGPoint(x: rect.midX, y: rect.minY + radius), radius: radius,
                    startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

// MARK: - Sidebar croquis art (iPadOS 18 adaptable sidebar)

/// Sidebar header: the dress-form mark and app name in the editorial serif.
struct SidebarHeaderMark: View {
    var body: some View {
        HStack(spacing: 10) {
            DressFormShape()
                .stroke(Theme.mauvePlum, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                .frame(width: 20, height: 32)
            Text("CanvasStudio")
                .font(.editorial(22, weight: .semibold))
                .foregroundStyle(Theme.ink)
        }
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// Faint fashion-croquis line art for the lower part of the sidebar, tinted with the theme.
/// Drawn from the app's own croquis artwork; decorative only (no hit-testing, hidden from VoiceOver).
struct SidebarCroquisArt: View {
    var body: some View {
        ZStack(alignment: .bottom) {
            // Editorial guide lines, like a croquis sheet.
            VStack(spacing: 26) {
                ForEach(0..<9, id: \.self) { _ in
                    Rectangle().fill(Theme.dustyMauve.opacity(0.35)).frame(height: 0.5)
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
            .padding(.top, 18)

            HStack(alignment: .bottom, spacing: -10) {
                figure("mannequin_curvy_side", height: 236)
                figure("mannequin_standard_front", height: 270)
                figure("mannequin_menswear_front", height: 254)
                figure("mannequin_petite_back", height: 222)
            }
            .padding(.bottom, -14)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 280)
        .clipped()
        .opacity(Theme.sidebarArtOpacity)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func figure(_ name: String, height: CGFloat) -> some View {
        Image(name)
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .frame(height: height)
            .colorMultiply(Theme.sidebarArtTint)
    }
}
