import Foundation
import CoreGraphics
import UIKit

enum TemplateCategory: String, CaseIterable, Identifiable {
    case moodboard = "Moodboard"
    case sketch = "Sketch"
    var id: String { rawValue }
}

/// A page layout. `build` returns items placed on the default artboard (centre of the board).
struct CanvasTemplate: Identifiable {
    let id: String
    let name: String
    let category: TemplateCategory
    let build: () -> [BoardItem]

    var items: [BoardItem] { build() }
}

/// Builds items with coordinates relative to the artboard's top-left corner.
private struct LayoutBuilder {
    let origin = Board.artboard.origin
    var items: [BoardItem] = []
    private var z = 0

    private mutating func next() -> Int { z += 1; return z }

    mutating func artboard() {
        var item = BoardItem(kind: .artboard, x: Double(Board.artboard.midX), y: Double(Board.artboard.midY),
                             w: Double(Board.artboard.width), h: Double(Board.artboard.height))
        item.colorHex = "FFFFFF"
        item.z = next()
        items.append(item)
    }

    private func center(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> (Double, Double) {
        (Double(origin.x) + x + w / 2, Double(origin.y) + y + h / 2)
    }

    mutating func image(_ asset: String, _ x: Double, _ y: Double, _ w: Double, _ h: Double, rotation: Double = 0) {
        let c = center(x, y, w, h)
        var item = BoardItem(kind: .image, x: c.0, y: c.1, w: w, h: h)
        item.image = "asset:" + asset
        item.rotation = rotation
        item.z = next()
        items.append(item)
    }

    mutating func frame(_ style: FrameStyle, _ asset: String?, _ x: Double, _ y: Double, _ w: Double, _ h: Double, rotation: Double = 0) {
        let c = center(x, y, w, h)
        var item = BoardItem(kind: .photoFrame, x: c.0, y: c.1, w: w, h: h)
        item.frameStyle = style
        item.image = asset.map { "asset:" + $0 }
        item.rotation = rotation
        item.z = next()
        items.append(item)
    }

    mutating func text(_ value: String, _ style: TextStyleKind, _ x: Double, _ y: Double, _ w: Double, _ h: Double, size: Double, color: String = "60305F") {
        let c = center(x, y, w, h)
        var item = BoardItem(kind: .text, x: c.0, y: c.1, w: w, h: h)
        item.text = value
        item.textStyle = style
        item.fontSize = size
        item.colorHex = color
        item.z = next()
        items.append(item)
    }

    mutating func shape(_ kind: ShapeKind, _ x: Double, _ y: Double, _ w: Double, _ h: Double, color: String, rotation: Double = 0) {
        let c = center(x, y, w, h)
        var item = BoardItem(kind: .shape, x: c.0, y: c.1, w: w, h: h)
        item.shape = kind
        item.colorHex = color
        item.rotation = rotation
        item.z = next()
        items.append(item)
    }

    mutating func swatch(_ hex: String, _ x: Double, _ y: Double, _ w: Double, _ h: Double) {
        let c = center(x, y, w, h)
        var item = BoardItem(kind: .swatch, x: c.0, y: c.1, w: w, h: h)
        item.colorHex = hex
        item.z = next()
        items.append(item)
    }

    mutating func sticker(_ kind: StickerKind, _ x: Double, _ y: Double, _ w: Double, _ h: Double, color: String, rotation: Double = 0) {
        let c = center(x, y, w, h)
        var item = BoardItem(kind: .sticker, x: c.0, y: c.1, w: w, h: h)
        item.sticker = kind
        item.colorHex = color
        item.rotation = rotation
        item.z = next()
        items.append(item)
    }

    /// Slides no longer get a page-name header ("MOODBOARD", "SKETCH" …). Kept as a no-op so the
    /// template layouts stay unchanged.
    mutating func pageTitle(_ value: String) {}

    /// Large, bold, clearly visible page type label (e.g. "MOODBOARD") at the slide's top-left.
    mutating func pageLabel(_ value: String) {
        text(value, .spacedCaps, 70, 52, 900, 84, size: 60, color: "2D102F")
        last { $0.fontBold = true }
    }

    /// A picture fitted inside a box (keeps its real proportions), centred in that box.
    mutating func fitImage(_ ref: ImageRef, _ x: Double, _ y: Double, _ maxW: Double, _ maxH: Double, rotation: Double = 0) {
        let aspect = max(0.1, Double(ImageStore.aspectRatio(for: ref)))
        var w = maxW, h = maxW / aspect
        if h > maxH { h = maxH; w = maxH * aspect }
        let c = center(x + (maxW - w) / 2, y + (maxH - h) / 2, w, h)
        var item = BoardItem(kind: .image, x: c.0, y: c.1, w: w, h: h)
        item.image = ref
        item.rotation = rotation
        item.z = next()
        items.append(item)
    }

    /// Changes the item just added.
    mutating func last(_ change: (inout BoardItem) -> Void) {
        guard !items.isEmpty else { return }
        change(&items[items.count - 1])
    }
}

enum TemplateLibrary {
    static let plumSwatches = ["481D49", "794B78", "C29CAF", "D5B3C4"]

    static let all: [CanvasTemplate] = [
        // MARK: Moodboard templates
        CanvasTemplate(id: "mood-editorial", name: "Editorial Collage", category: .moodboard) {
            var b = LayoutBuilder()
            b.artboard()
            b.pageTitle("MOODBOARD")
            b.image("sample_fashion_basics", 70, 200, 490, 380)
            b.image("sample_fabric_texture", 70, 600, 380, 340)
            b.frame(.scallop, "insp_folded_linen", 380, 570, 210, 360)
            b.frame(.paper, "sketch_ruffle_blouse", 610, 190, 380, 760)
            b.sticker(.washiTape, 680, 165, 230, 60, color: "C29CAF", rotation: -4)
            b.image("sample_architectural_study", 1020, 230, 340, 620)
            for (i, hex) in TemplateLibrary.plumSwatches.enumerated() {
                b.swatch(hex, 1400, 230 + Double(i) * 125, 130, 110)
            }
            b.sticker(.leafBranch, 1180, 700, 380, 380, color: "A982A0", rotation: 8)
            return b.items
        },
        CanvasTemplate(id: "mood-grid", name: "Grid Story", category: .moodboard) {
            var b = LayoutBuilder()
            b.artboard()
            b.pageTitle("MOOD & PALETTE")
            let assets = ["sample_fashion_basics", "insp_ruffle_cuff", "sample_architectural_study",
                          "insp_linen_drape", "sample_fabric_texture", "insp_folded_linen"]
            for (i, asset) in assets.enumerated() {
                let col = Double(i % 3), row = Double(i / 3)
                b.image(asset, 70 + col * 500, 190 + row * 330, 470, 300)
            }
            let swatches = ["F3E8EF", "D5B3C4", "A982A0", "794B78", "481D49"]
            for (i, hex) in swatches.enumerated() {
                b.swatch(hex, 70 + Double(i) * 150, 880, 130, 160)
            }
            b.text("Soft florals, warm stone and fluid silk.", .serifItalic, 860, 900, 680, 120, size: 40)
            return b.items
        },
        CanvasTemplate(id: "mood-layers", name: "Soft Layers", category: .moodboard) {
            var b = LayoutBuilder()
            b.artboard()
            b.pageTitle("TEXTURE")
            b.image("sample_fabric_texture", 70, 190, 620, 850)
            b.image("insp_ruffle_cuff", 730, 190, 420, 410)
            b.image("insp_linen_drape", 730, 630, 420, 410)
            b.shape(.roundedRect, 1190, 190, 340, 300, color: "F3E8EF")
            b.text("Gathered volume,\nnatural linen,\ntactile feeling.", .serifItalic, 1215, 215, 300, 250, size: 34, color: "481D49")
            for (i, hex) in TemplateLibrary.plumSwatches.enumerated() {
                b.shape(.circle, 1215 + Double(i % 2) * 160, 540 + Double(i / 2) * 160, 130, 130, color: hex)
            }
            b.sticker(.flower, 1330, 880, 180, 180, color: "D5B3C4")
            return b.items
        },
        CanvasTemplate(id: "mood-palette", name: "Colour Story", category: .moodboard) {
            var b = LayoutBuilder()
            b.artboard()
            b.pageTitle("COLOUR STORY")
            let bars = ["F3E8EF", "D5B3C4", "C29CAF", "A982A0", "794B78", "481D49"]
            for (i, hex) in bars.enumerated() {
                b.swatch(hex, 70 + Double(i) * 245, 190, 225, 360)
            }
            let assets = ["sample_fashion_basics", "insp_crewel_embroidery", "sample_architectural_study", "insp_folded_linen"]
            for (i, asset) in assets.enumerated() {
                b.image(asset, 70 + Double(i) * 370, 600, 340, 430)
            }
            return b.items
        },

        // MARK: Sketch templates
        CanvasTemplate(id: "sketch-trio", name: "Croquis Trio", category: .sketch) {
            var b = LayoutBuilder()
            b.artboard()
            b.pageTitle("SKETCHES")
            for i in 0..<3 {
                let x = 110 + Double(i) * 480
                b.frame(.paper, "sketch_ruffle_blouse", x, 190, 400, 780, rotation: i == 1 ? 0 : (i == 0 ? -1.5 : 1.5))
                b.text("LOOK 0\(i + 1)", .spacedCaps, x, 990, 400, 60, size: 26, color: "794B78")
            }
            b.sticker(.washiTape, 260, 170, 200, 54, color: "D5B3C4", rotation: -6)
            b.sticker(.washiTape, 1170, 170, 200, 54, color: "C29CAF", rotation: 5)
            return b.items
        },
        CanvasTemplate(id: "sketch-front-back", name: "Front & Back", category: .sketch) {
            var b = LayoutBuilder()
            b.artboard()
            b.pageTitle("FRONT & BACK")
            b.frame(.polaroid, "sketch_ruffle_blouse", 90, 190, 470, 840)
            b.frame(.polaroid, "insp_tech_pack_shirt", 610, 190, 470, 840)
            b.text("FRONT", .spacedCaps, 90, 1035, 300, 50, size: 24, color: "794B78")
            b.text("BACK", .spacedCaps, 610, 1035, 300, 50, size: 24, color: "794B78")
            b.text("Fabric\nCream linen, 160 gsm\n\nDetails\nGathered cuff, 3-tier collar", .body, 1140, 220, 400, 420, size: 30, color: "2D102F")
            for (i, hex) in ["F3E9DC", "E6D3BE", "C9A98A"].enumerated() {
                b.swatch(hex, 1140 + Double(i) * 135, 720, 120, 150)
            }
            return b.items
        },
        CanvasTemplate(id: "sketch-detail", name: "Detail Study", category: .sketch) {
            var b = LayoutBuilder()
            b.artboard()
            b.pageTitle("DETAIL STUDY")
            b.frame(.paper, "sketch_ruffle_blouse", 80, 190, 560, 860)
            b.frame(.circle, "element_ruffle_cuff", 760, 220, 300, 300)
            b.frame(.circle, "insp_ruffle_cuff", 1130, 220, 300, 300)
            b.frame(.circle, "insp_linen_drape", 945, 560, 300, 300)
            b.text("Gathered cuff · elastic channel · soft flare", .serifItalic, 720, 900, 820, 120, size: 38)
            return b.items
        },
        CanvasTemplate(id: "sketch-tech", name: "Tech Flat", category: .sketch) {
            var b = LayoutBuilder()
            b.artboard()
            b.pageTitle("TECH FLAT")
            b.frame(.paper, "insp_tech_pack_shirt", 70, 190, 900, 860)
            b.text("Spec notes", .subheading, 1020, 210, 500, 60, size: 34, color: "481D49")
            b.text("• Camp collar\n• Chest pocket, 12 cm\n• Box pleat at back yoke\n• Shell buttons ×6\n• Straight hem, side vents", .body, 1020, 290, 520, 420, size: 30, color: "2D102F")
            for (i, hex) in ["F3E9DC", "C9A98A", "6E4B3A"].enumerated() {
                b.swatch(hex, 1020 + Double(i) * 140, 780, 120, 150)
            }
            return b.items
        }
    ]

    static func templates(for category: TemplateCategory) -> [CanvasTemplate] {
        all.filter { $0.category == category }
    }

    // MARK: Page starters (Add Page menu)

    static func titlePage(title: String, subtitle: String) -> [BoardItem] {
        var b = LayoutBuilder()
        b.artboard()
        b.text(title, .heading, 140, 330, 1100, 200, size: 120, color: "481D49")
        b.text(subtitle.isEmpty ? "Story" : subtitle, .serifItalic, 140, 540, 900, 120, size: 54)
        b.shape(.line, 140, 690, 300, 4, color: "60305F")
        b.sticker(.leafBranch, 1150, 520, 400, 520, color: "A982A0", rotation: -10)
        return b.items
    }

    /// A clean slide: just the frame, no page-name text.
    static func emptyArtboard() -> [BoardItem] {
        var b = LayoutBuilder()
        b.artboard()
        return b.items
    }

    /// Moodboard / Sketch (and Story): the frame plus a large, bold, high-contrast type label at the
    /// top-left. Blank: a clean frame with no label.
    static func starterItems(for kind: PageKind, projectTitle: String) -> [BoardItem] {
        switch kind {
        case .blank:
            // A pure blank sheet: no frame, no label.
            return []
        case .title, .moodboard, .sketch:
            var b = LayoutBuilder()
            b.artboard()
            b.pageLabel(kind.addMenuName)
            return b.items
        }
    }
}


// MARK: - Complete-flow sample project

/// "Ruffle Romance – Complete Flow": one project that walks the whole design journey, built from
/// the app's own pictures and linked like real work:
///   1. Inspiration     – the reference picture from the Inspiration Library, with its notes
///   2. Moodboard       – that reference with related Library pictures and a colour palette
///   3. Extracted Element – the reference beside the cutout traced from it (saved in My Elements)
///   4. Sketch          – a mannequin with the extracted cuff placed on the sleeve, plus the sketch
/// No portfolio is created.
enum FlowSample {
    static let projectTitle = "Ruffle Romance – Complete Flow"

    static func add(to data: inout StudioData) {
        defer { data.flowSampleAdded = true }
        guard !data.projects.contains(where: { $0.title == projectTitle }) else { return }

        // 1. The Library pictures the flow uses (reuse the user's copies when they exist).
        let samples = InspirationSamples.make()
        func libraryItem(_ asset: String) -> InspirationItem? {
            let ref = "asset:" + asset
            if let existing = data.inspirations.first(where: { $0.image == ref }) { return existing }
            guard let sample = samples.inspirations.first(where: { $0.image == ref }) else { return nil }
            data.inspirations.append(sample)
            return sample
        }
        guard let cuff = libraryItem("insp_ruffle_cuff") else { return }
        let linen = libraryItem("insp_linen_drape")
        let folded = libraryItem("insp_folded_linen")
        let editorial = libraryItem("insp_editorial_sketch")
        let sketchRef = libraryItem("sketch_ruffle_blouse")

        // 2. The element traced from the cuff reference (My Elements).
        var project = CanvasProject(title: projectTitle)
        let elementRef = "asset:element_ruffle_cuff"
        var element: DesignElement
        if let index = data.elements.firstIndex(where: { $0.image == elementRef }) {
            if data.elements[index].projectID == nil { data.elements[index].projectID = project.id }
            element = data.elements[index]
        } else {
            element = DesignElement(name: "Gathered Cuff", image: elementRef)
            element.sourceInspirationID = cuff.id
            element.sourceReferenceID = cuff.id
            element.sourceImage = cuff.image
            element.notes = "Traced around the gathered cuff with Apple Pencil – the sleeve finish for this project."
            element.tags = ["ruffle", "sleeve", "detail"]
            element.category = .detail
            element.projectID = project.id
            data.elements.insert(element, at: 0)
        }

        func lineage(_ ref: InspirationItem?) -> (inout BoardItem) -> Void {
            { item in item.sourceReferenceID = ref?.id }
        }
        let fromElement: (inout BoardItem) -> Void = { item in
            item.sourceReferenceID = cuff.id
            item.sourceElementID = element.id
        }

        // Page 1 – Inspiration
        var p1 = LayoutBuilder()
        p1.artboard()
        p1.pageLabel("Inspiration")
        p1.fitImage(cuff.image, 70, 170, 760, 860)
        p1.last(lineage(cuff))
        p1.text(cuff.title, .heading, 900, 190, 640, 90, size: 54, color: "2D102F")
        p1.text("From the Inspiration Library · " + cuff.category.rawValue, .spacedCaps, 900, 300, 640, 40, size: 18, color: "794B78")
        p1.text(cuff.notes, .body, 900, 370, 620, 260, size: 30, color: "2D102F")
        p1.text(cuff.tags.map { "#" + $0 }.joined(separator: "  "), .body, 900, 660, 620, 50, size: 26, color: "794B78")
        p1.shape(.line, 900, 740, 300, 4, color: "60305F")
        p1.text("Why it matters: soft, gathered volume at the wrist becomes the signature of the look.", .serifItalic, 900, 770, 620, 160, size: 30, color: "481D49")

        // Page 2 – Moodboard
        var p2 = LayoutBuilder()
        p2.artboard()
        p2.pageLabel("Moodboard")
        p2.fitImage(cuff.image, 70, 170, 470, 560)
        p2.last(lineage(cuff))
        if let linen = linen {
            p2.fitImage(linen.image, 570, 170, 460, 400)
            p2.last(lineage(linen))
        }
        if let folded = folded {
            p2.fitImage(folded.image, 570, 600, 460, 330)
            p2.last(lineage(folded))
        }
        if let editorial = editorial {
            p2.fitImage(editorial.image, 1060, 170, 470, 560)
            p2.last(lineage(editorial))
        }
        p2.text("Soft volume · natural linen · sage & cream", .serifItalic, 70, 770, 470, 120, size: 34, color: "481D49")
        for (index, hex) in ["F3E9DC", "E6D3BE", "A3B18A", "C29CAF", "60305F"].enumerated() {
            p2.swatch(hex, 1060 + Double(index) * 96, 790, 80, 80)
        }
        p2.text("Palette", .spacedCaps, 1060, 890, 400, 40, size: 18, color: "794B78")

        // Page 3 – Extracted Element
        var p3 = LayoutBuilder()
        p3.artboard()
        p3.pageLabel("Extracted Element")
        p3.fitImage(cuff.image, 70, 190, 560, 680)
        p3.last(lineage(cuff))
        p3.text("Reference", .spacedCaps, 70, 890, 560, 40, size: 18, color: "794B78")
        p3.shape(.line, 680, 528, 180, 5, color: "60305F")
        p3.text("→", .heading, 840, 480, 80, 100, size: 72, color: "60305F")
        p3.fitImage(elementRef, 940, 190, 590, 680)
        p3.last(fromElement)
        p3.text(element.name + " · My Elements", .spacedCaps, 940, 890, 590, 40, size: 18, color: "794B78")
        p3.text("Traced with Apple Pencil in Inspiration, then saved to My Elements – it stays linked to its reference.", .body, 70, 960, 1460, 80, size: 26, color: "2D102F")

        // Page 4 – Sketch
        var p4 = LayoutBuilder()
        p4.artboard()
        p4.pageLabel("Sketch")
        let mannequin = "asset:mannequin_standard_front"
        p4.fitImage(mannequin, 120, 150, 520, 920)
        p4.last { item in
            item.opacity = 0.5
            item.mannequinType = "standard"
            item.mannequinView = "front"
        }
        p4.fitImage(elementRef, 470, 560, 200, 200, rotation: -12)
        p4.last(fromElement)
        if let sketchRef = sketchRef {
            p4.fitImage(sketchRef.image, 760, 150, 460, 880)
            p4.last(lineage(sketchRef))
        }
        p4.text("Gathered cuff from My Elements, placed on the sleeve", .serifItalic, 1240, 560, 300, 160, size: 28, color: "481D49")
        p4.shape(.line, 680, 650, 120, 4, color: "60305F")
        p4.text("Bishop sleeve · ruffle collar · linen base", .body, 1240, 760, 300, 140, size: 24, color: "2D102F")

        func page(_ title: String, _ kind: PageKind, _ builder: LayoutBuilder) -> CanvasPage {
            var page = CanvasPage(title: title)
            page.kind = kind
            page.items = builder.items
            page.normalizeLayers()
            return page
        }

        project.summary = "One complete flow: an Inspiration reference, the moodboard it led to, the element extracted from it, and the sketch that uses it."
        project.category = .garment
        project.cover = "asset:project_ruffle_romance"
        project.pages = [
            page("Inspiration", .moodboard, p1),
            page("Moodboard", .moodboard, p2),
            page("Extracted Element", .moodboard, p3),
            page("Sketch", .sketch, p4)
        ]
        project.inspirationIDs = [cuff, linen, folded, editorial, sketchRef].compactMap { $0?.id }
        project.createdAt = Date().addingTimeInterval(-30 * 60)
        project.updatedAt = Date().addingTimeInterval(-10 * 60)
        data.projects.insert(project, at: 0)
    }
}
