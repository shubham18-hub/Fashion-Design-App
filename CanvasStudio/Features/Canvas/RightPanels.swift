import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

// MARK: - Library: References | Elements (one panel on the right)

enum LibraryTab: String, CaseIterable, Identifiable {
    case references = "References"
    case elements = "My Elements"
    var id: String { rawValue }
}

/// The right-hand panel: a segmented picker switches between your References (every Inspiration
/// tab picture plus pictures added here with + from Photos or Files) and Elements (cutouts extracted
/// in the Inspiration tab, then ready-made pictures). Both come live from the shared store.
/// Drag anything onto the canvas, or tap it to place it.
struct LibraryPanel: View {
    @Binding var tab: LibraryTab
    let onPlace: (ImageRef) -> Void
    let onClose: () -> Void

    @EnvironmentObject private var store: StudioStore
    @State private var showPhotos = false
    @State private var showFiles = false
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var importing = false
    /// Sort order for References and My Elements.
    @State private var sort: LibrarySort = .created
    /// Set when a photo should open straight in Extract (unused while My Elements has no + button).
    @State private var importForElement = false
    @State private var extractTarget: InspirationItem?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                // Liquid Glass tab pills: References / My Elements.
                ForEach(LibraryTab.allCases) { option in
                    Button { tab = option } label: {
                        Text(option.rawValue)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(tab == option ? Theme.softWhite : Theme.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                    .buttonStyle(LiquidGlassButtonStyle(tint: tab == option ? Theme.primary : nil, cornerRadius: 16, compact: true))
                    .accessibilityAddTraits(tab == option ? .isSelected : [])
                }
                Spacer(minLength: 0)
                CloseButton(accessibilityText: "Close library", action: onClose)
            }
            .padding(.horizontal, 14)
            .padding(.top, 18)
            .padding(.bottom, 8)

            HStack {
                LibrarySortMenu(sort: $sort)
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 10)

            if tab == .references {
                references
            } else {
                elements
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Theme.softWhite.opacity(0.97))
        .clipShape(UnevenRoundedRectangle(topLeadingRadius: 24, bottomLeadingRadius: 24, bottomTrailingRadius: 0, topTrailingRadius: 0, style: .continuous))
        .shadow(color: Theme.darkPlum.opacity(0.1), radius: 16, x: -6)
        .animation(.easeInOut(duration: 0.2), value: tab)
        .photosPicker(isPresented: $showPhotos, selection: $photoItems, maxSelectionCount: 20, matching: .images)
        .onChange(of: photoItems) { _, items in
            guard !items.isEmpty else { return }
            importPhotos(items)
        }
        .fileImporter(isPresented: $showFiles, allowedContentTypes: [.image], allowsMultipleSelection: true) { result in
            if case .success(let urls) = result {
                for url in urls {
                    if let image = loadImage(fromFileURL: url) { store.addReference(image) }
                }
            }
        }
        .fullScreenCover(item: $extractTarget) { item in
            ExtractElementFlow(inspiration: item) { _ in
                tab = .elements
            }
        }
    }

    /// Only cutouts extracted in Inspiration (transparent background) – no raw photos or built-in pictures.
    private var elements: some View {
        let cutouts = store.sortedElements(store.extractedCutouts, by: sort)
        return VStack(alignment: .leading, spacing: 0) {
            Text(cutouts.isEmpty ? "No cutouts yet." : "Your extracted cutouts. Tap to place, or drag onto your canvas.")
                .font(.system(size: 12))
                .foregroundStyle(Theme.inkSecondary)
                .padding(.horizontal, 18)
                .padding(.bottom, 12)
            if cutouts.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Image(systemName: "scissors")
                        .font(.system(size: 26, weight: .light))
                        .foregroundStyle(Theme.dustyMauve)
                    Text("In Inspiration, tap a picture, then Trace it with Apple Pencil or use Remove Background and save the element. It appears here.")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 18)
                Spacer()
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                        ForEach(cutouts) { element in
                            extractedElementCell(element)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 30)
                }
            }
        }
    }

    private var references: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Label("References", systemImage: "photo.on.rectangle")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.inkSecondary)
                Spacer()
                addMenu {
                    Image(systemName: "plus")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.softWhite)
                        .frame(width: 32, height: 32)
                        .liquidGlass(cornerRadius: 16, tint: Theme.primary)
                }
                .accessibilityLabel("Add reference pictures")
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 8)

            Text("Drag a picture onto your canvas, or tap to place it.")
                .font(.system(size: 12))
                .foregroundStyle(Theme.inkSecondary)
                .padding(.horizontal, 18)
                .padding(.bottom, 12)

            ScrollView {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    ForEach(store.sortedLibraryReferences(by: sort), id: \.self) { ref in
                        referenceCell(ref)
                    }
                    addMenu {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Theme.card)
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(Theme.dustyMauve, style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                            )
                            .overlay(
                                Image(systemName: importing ? "hourglass" : "plus")
                                    .font(.system(size: 26, weight: .regular))
                                    .foregroundStyle(Theme.primary)
                            )
                            .aspectRatio(0.8, contentMode: .fit)
                    }
                    .accessibilityLabel("Add reference pictures")
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 30)
            }
        }
    }

    private func addMenu<MenuLabel: View>(@ViewBuilder label: () -> MenuLabel) -> some View {
        let built = label()
        return Menu {
            Button {
                importForElement = false
                showPhotos = true
            } label: { Label("From Photos", systemImage: "photo.on.rectangle") }
            Button { showFiles = true } label: { Label("From Files", systemImage: "folder") }
        } label: {
            built
        }
    }

    private func referenceCell(_ ref: ImageRef) -> some View {
        Button { onPlace(ref) } label: {
            // Fills the card edge to edge (scaled to fill, clipped) – no dark letterbox bars.
            Color.clear
                .aspectRatio(0.8, contentMode: .fit)
                .overlay(ThumbnailImage(ref: ref, maxPixel: 400))
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .shadow(color: Theme.darkPlum.opacity(0.08), radius: 4, y: 2)
                .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .onDrag { NSItemProvider(object: ref as NSString) }
        .contextMenu {
            Button { onPlace(ref) } label: { Label("Place on Canvas", systemImage: "square.and.arrow.down.on.square") }
            if let item = store.data.inspirations.first(where: { $0.image == ref }) {
                Button { extractTarget = item } label: { Label("Extract Element", systemImage: "scissors") }
            }
            if store.data.references.contains(ref) {
                Button(role: .destructive) { store.removeReference(ref) } label: { Label("Remove from References", systemImage: "trash") }
            } else {
                Label("From your Inspiration tab", systemImage: "lightbulb")
            }
        }
        .accessibilityLabel("Reference picture")
        .accessibilityHint("Tap to place, or drag onto the canvas")
    }

    /// A cutout from the Inspiration tab, shown whole on a checkerboard so its transparency is visible.
    private func extractedElementCell(_ element: DesignElement) -> some View {
        Button { onPlace(element.image) } label: {
            Checkerboard()
                .overlay(ThumbnailImage(ref: element.image, maxPixel: 400, contentMode: .fit).padding(6))
                .aspectRatio(1, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(alignment: .bottomLeading) {
                    Text(element.name)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(Theme.softWhite.opacity(0.9), in: Capsule())
                        .padding(5)
                }
                .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .onDrag { NSItemProvider(object: element.image as NSString) }
        .accessibilityLabel("Extracted element \(element.name)")
        .accessibilityHint("Tap to place, or drag onto the canvas")
    }

    private func importPhotos(_ items: [PhotosPickerItem]) {
        importing = true
        if importForElement {
            importForElement = false
            Task {
                let image = await items.first?.loadUIImage()
                await MainActor.run {
                    importing = false
                    photoItems = []
                    if let image = image,
                       let item = store.addInspiration(image: image, title: "New Element Source", category: .detail, source: "Photos") {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { extractTarget = item }
                    }
                }
            }
            return
        }
        Task {
            for item in items {
                if let image = await item.loadUIImage() { store.addReference(image) }
            }
            await MainActor.run {
                importing = false
                photoItems = []
            }
        }
    }
}

// MARK: - Layers: every element is its own layer

struct ElementLayerActions {
    var select: (UUID) -> Void
    /// New order, top layer first.
    var reorder: ([UUID]) -> Void
    var toggleHidden: (UUID) -> Void
    var toggleLock: (UUID) -> Void
    /// A slider started moving (records one undo step for the whole drag).
    var editBegan: () -> Void
    var setOpacity: (UUID, Double) -> Void
    var setRotation: (UUID, Double) -> Void
    var duplicate: (UUID) -> Void
    var mergeDown: (UUID) -> Void
    var delete: (UUID) -> Void
}

/// A small preview of one element.
struct ElementThumbnail: View, Equatable {
    let item: BoardItem

    var body: some View {
        let w = max(CGFloat(item.w), 1), h = max(CGFloat(item.h), 1)
        let fit = min(36 / w, 36 / h)
        BoardItemContent(item: item)
            .frame(width: w, height: h)
            .environment(\.boardZoom, fit)
            .scaleEffect(fit)
            .frame(width: 44, height: 44)
            .clipped()
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .allowsHitTesting(false)
    }
}

/// Lists every element on the page (top layer first) – photos, strokes, shapes, text, stickers and
/// frames. Drag the handles to reorder; the eye hides, the lock locks. The selected element gets
/// Opacity (0–100 %) and Rotation (−180…+180°) sliders, plus Duplicate, Merge Down (strokes) and Delete.
struct ElementLayersPanel: View {
    let page: CanvasPage
    let selection: UUID?
    let actions: ElementLayerActions
    let onClose: () -> Void

    @State private var sliderActive = false

    private var topFirst: [BoardItem] { page.items.sorted { $0.z > $1.z } }
    private var selected: BoardItem? { selection.flatMap { id in page.items.first { $0.id == id } } }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Layers (\(page.items.count))")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(Theme.ink)
                    Text("\(page.items.count) elements · drag ≡ to reorder")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.inkSecondary)
                }
                Spacer()
                CloseButton(accessibilityText: "Close layers", action: onClose)
            }
            .padding(.horizontal, 14)
            .padding(.top, 16)
            .padding(.bottom, 8)

            List {
                ForEach(topFirst) { item in
                    row(item)
                        .listRowInsets(EdgeInsets(top: 4, leading: 8, bottom: 4, trailing: 4))
                        .listRowBackground(item.id == selection ? Theme.selectedTab.opacity(0.5) : Color.clear)
                }
                .onMove { source, destination in
                    var ids = topFirst.map(\.id)
                    ids.move(fromOffsets: source, toOffset: destination)
                    actions.reorder(ids)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .environment(\.editMode, .constant(.active))

            if let item = selected {
                inspector(item)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Theme.softWhite.opacity(0.97))
        .overlay(alignment: .leading) { Rectangle().fill(Theme.border).frame(width: 1) }
    }

    private func row(_ item: BoardItem) -> some View {
        HStack(spacing: 8) {
            Button { actions.select(item.id) } label: {
                HStack(spacing: 8) {
                    ElementThumbnail(item: item)
                        .equatable()
                        .opacity(item.hidden ? 0.4 : 1)
                    VStack(alignment: .leading, spacing: 2) {
                        Label(item.displayName, systemImage: item.symbolName)
                            .font(.system(size: 13, weight: item.id == selection ? .semibold : .regular))
                            .foregroundStyle(Theme.ink)
                            .lineLimit(1)
                        if (item.opacity ?? 1) < 1 {
                            Text("\(Int(((item.opacity ?? 1) * 100).rounded()))% opacity")
                                .font(.system(size: 10))
                                .foregroundStyle(Theme.inkSecondary)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("\(item.displayName) layer")
            .accessibilityAddTraits(item.id == selection ? .isSelected : [])

            Button { actions.toggleLock(item.id) } label: {
                Image(systemName: item.isLocked ? "lock.fill" : "lock.open")
                    .font(.system(size: 13))
                    .foregroundStyle(item.isLocked ? Theme.primary : Theme.inkSecondary.opacity(0.6))
                    .frame(width: 28, height: 32)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(item.isLocked ? "Unlock" : "Lock")

            Button { actions.toggleHidden(item.id) } label: {
                Image(systemName: item.hidden ? "eye.slash" : "eye")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 28, height: 32)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(item.hidden ? "Show" : "Hide")
        }
    }

    private func inspector(_ item: BoardItem) -> some View {
        let below = topFirst.firstIndex { $0.id == item.id }.flatMap { index in index + 1 < topFirst.count ? topFirst[index + 1] : nil }
        let canMerge = item.kind == .stroke && below?.kind == .stroke
        return VStack(alignment: .leading, spacing: 10) {
            Label(item.displayName, systemImage: item.symbolName)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
            sliderRow("Opacity", value: Binding(get: { item.opacity ?? 1 }, set: { actions.setOpacity(item.id, $0) }),
                      range: 0...1, text: "\(Int(((item.opacity ?? 1) * 100).rounded()))%")
            sliderRow("Rotation", value: Binding(get: { BoardItem.signedAngle(item.rotation) },
                                                 set: { actions.setRotation(item.id, $0) }),
                      range: -180...180, text: "\(Int(BoardItem.signedAngle(item.rotation).rounded()))°")
            HStack(spacing: 6) {
                inspectorButton("Duplicate", icon: "plus.square.on.square") { actions.duplicate(item.id) }
                inspectorButton("Merge Down", icon: "square.stack.3d.down.right", enabled: canMerge) { actions.mergeDown(item.id) }
                inspectorButton("Delete", icon: "trash", destructive: true) { actions.delete(item.id) }
            }
        }
        .padding(12)
        .background(Theme.card)
    }

    private func sliderRow(_ title: String, value: Binding<Double>, range: ClosedRange<Double>, text: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(title).font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.inkSecondary)
                Spacer()
                Text(text).font(.system(size: 11, weight: .semibold, design: .monospaced)).foregroundStyle(Theme.ink)
            }
            Slider(value: value, in: range, onEditingChanged: { editing in
                if editing && !sliderActive { actions.editBegan() }
                sliderActive = editing
            })
            .tint(Theme.primary)
        }
    }

    private func inspectorButton(_ title: String, icon: String, enabled: Bool = true, destructive: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: icon).font(.system(size: 14))
                Text(title).font(.system(size: 9, weight: .medium)).lineLimit(1).minimumScaleFactor(0.7)
            }
            .foregroundStyle(destructive ? Color.red.opacity(0.85) : Theme.ink)
            .frame(maxWidth: .infinity, minHeight: 40)
            .background(Theme.softWhite, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .opacity(enabled ? 1 : 0.35)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(title)
    }
}

// MARK: - Mannequin (left toolbar): Body and Garments

/// Croquis body types (all drawn for the app). Menswear types use the male croquis.
enum MannequinType: String, CaseIterable, Identifiable {
    case standard = "Standard / Runway"
    case slim = "Slim"
    case petite = "Petite"
    case tall = "Tall"
    case athletic = "Athletic"
    case curvy = "Curvy"
    case plus = "Plus Size"
    case menswear = "Menswear"
    case menswearAthletic = "Menswear Athletic"
    case menswearPlus = "Menswear Plus"
    var id: String { rawValue }

    var key: String {
        switch self {
        case .standard: return "standard"
        case .slim: return "slim"
        case .petite: return "petite"
        case .tall: return "tall"
        case .athletic: return "athletic"
        case .curvy: return "curvy"
        case .plus: return "plus"
        case .menswear: return "menswear"
        case .menswearAthletic: return "menswear_athletic"
        case .menswearPlus: return "menswear_plus"
        }
    }

    static func from(key: String?) -> MannequinType? {
        allCases.first { $0.key == key }
    }
}

enum MannequinView: String, CaseIterable, Identifiable {
    case front = "Front"
    case back = "Back"
    case side = "Side"
    var id: String { rawValue }
    var key: String { rawValue.lowercased() }

    static func from(key: String?) -> MannequinView? {
        allCases.first { $0.key == key }
    }
}

/// 9-head fashion croquis drawn for the app (not from photos).
enum Mannequins {
    static func asset(_ type: MannequinType, _ view: MannequinView) -> ImageRef {
        "asset:mannequin_\(type.key)_\(view.key)"
    }
}

struct GarmentOption: Identifiable {
    let id: String
    let name: String
    let image: ImageRef

    static let all: [GarmentOption] = [
        GarmentOption(id: "tshirt", name: "T-Shirt", image: "asset:flat_tshirt"),
        GarmentOption(id: "shirt", name: "Shirt", image: "asset:flat_shirt"),
        GarmentOption(id: "trousers", name: "Trousers", image: "asset:flat_trousers"),
        GarmentOption(id: "skirt", name: "A-Line Skirt", image: "asset:flat_skirt"),
        GarmentOption(id: "dress", name: "Dress", image: "asset:flat_dress"),
        GarmentOption(id: "blazer", name: "Blazer", image: "asset:flat_blazer")
    ]
}

/// Mannequin panel: Body (croquis to draw over) and Garments (flat drawings).
struct MannequinPanel: View {
    /// The body type of the selected mannequin on the canvas (tapping a type switches it).
    let selectedType: MannequinType?
    let onBodies: (MannequinType, [MannequinView]) -> Void
    let onSwitchType: (MannequinType) -> Void
    let onGarment: (GarmentOption) -> Void
    let onClose: () -> Void

    private enum Tab: String, CaseIterable, Identifiable {
        case body = "Body"
        case garments = "Garments"
        var id: String { rawValue }
    }

    @State private var tab: Tab = .body
    @State private var bodyType: MannequinType = .standard

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Mannequin")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                CloseButton(accessibilityText: "Close mannequin", action: onClose)
            }
            .padding(.horizontal, 20)
            .padding(.top, 22)
            .padding(.bottom, 12)

            HStack(spacing: 6) {
                ForEach(Tab.allCases) { option in
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) { tab = option }
                    } label: {
                        Text(option.rawValue)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(tab == option ? Theme.softWhite : Theme.ink)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(tab == option ? Theme.primary : Theme.card, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(tab == option ? .isSelected : [])
                }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 14)

            ScrollView {
                Group {
                    switch tab {
                    case .body: bodies
                    case .garments: garments
                    }
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 30)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Theme.softWhite.opacity(0.96))
        .clipShape(UnevenRoundedRectangle(topLeadingRadius: 0, bottomLeadingRadius: 0, bottomTrailingRadius: 24, topTrailingRadius: 24, style: .continuous))
        .shadow(color: Theme.darkPlum.opacity(0.1), radius: 16, x: 6)
    }

    private var bodies: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Adds a faded mannequin to draw over. Select one on the canvas and tap a body type to switch it.")
                .font(.system(size: 12))
                .foregroundStyle(Theme.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)

            if selectedType != nil {
                Label("Selected mannequin – tap a body type to switch it", systemImage: "figure.stand")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.primary)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.selectedTab.opacity(0.4), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            sectionLabel("BODY TYPE")
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(MannequinType.allCases) { option in
                    chip(option.rawValue, selected: (selectedType ?? bodyType) == option) {
                        bodyType = option
                        if selectedType != nil { onSwitchType(option) }
                    }
                }
            }

            sectionLabel("VIEW – TAP TO ADD")
            HStack(spacing: 10) {
                ForEach(MannequinView.allCases) { view in
                    let ref = Mannequins.asset(bodyType, view)
                    Button { onBodies(bodyType, [view]) } label: {
                        VStack(spacing: 6) {
                            AppImage(ref: ref, contentMode: .fit)
                                .frame(height: 200)
                                .frame(maxWidth: .infinity)
                                .padding(6)
                                .background(Color.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Theme.border))
                            Text(view.rawValue).font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.ink)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(bodyType.rawValue) mannequin, \(view.rawValue) view")
                }
            }
            Button { onBodies(bodyType, MannequinView.allCases) } label: {
                Label("Add front, back and side", systemImage: "person.3")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(PrimaryButtonStyle(compact: true))
        }
        .onAppear { if let selectedType = selectedType { bodyType = selectedType } }
        .onChange(of: selectedType) { _, newValue in if let newValue = newValue { bodyType = newValue } }
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .tracking(1)
            .foregroundStyle(Theme.inkSecondary)
            .padding(.top, 4)
    }

    private func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(selected ? Theme.softWhite : Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(selected ? Theme.mauvePlum : Theme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var garments: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Flat drawings. Each one goes on its own layer – move, resize, lock and erase it.")
                .font(.system(size: 12))
                .foregroundStyle(Theme.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                ForEach(GarmentOption.all) { option in
                    Button { onGarment(option) } label: {
                        VStack(spacing: 6) {
                            AppImage(ref: option.image, contentMode: .fit)
                                .padding(12)
                                .frame(height: 120)
                                .frame(maxWidth: .infinity)
                                .background(Color.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Theme.border))
                            Text(option.name).font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.ink).lineLimit(1)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .onDrag { NSItemProvider(object: option.image as NSString) }
                    .accessibilityLabel(option.name)
                    .accessibilityHint("Tap to add, or drag onto the canvas")
                }
            }
        }
    }
}

// MARK: - Tools (Sketch pages only)

struct SketchToolActions {
    var toggleSymmetry: () -> Void
    var toggleLasso: () -> Void
    var mirrorHorizontal: () -> Void
    var mirrorVertical: () -> Void
    var copy: () -> Void
    var paste: () -> Void
    var duplicate: () -> Void
    var delete: () -> Void
}

struct SketchToolsPanel: View {
    let symmetryOn: Bool
    let lassoOn: Bool
    let hasSelection: Bool
    let canPaste: Bool
    let selectionLabel: String
    let actions: SketchToolActions
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Tools")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                CloseButton(accessibilityText: "Close tools", action: onClose)
            }
            .padding(.horizontal, 20)
            .padding(.top, 22)
            .padding(.bottom, 14)

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    sectionTitle("DRAWING")
                    toggleRow("Symmetry", detail: "Mirrors every stroke across the mirror line. Drag the line's handle anywhere – even outside the frame. Double-tap the handle to centre it.", icon: "square.split.2x1", isOn: symmetryOn, action: actions.toggleSymmetry)

                    sectionTitle("LASSO")
                    toggleRow("Lasso", detail: "Draw a loop around strokes, pictures or text to select them.", icon: "lasso", isOn: lassoOn, action: actions.toggleLasso)
                    Text(selectionLabel)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(hasSelection ? Theme.primary : Theme.inkSecondary)

                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                        toolButton("Mirror ↔", icon: "arrow.left.and.right.righttriangle.left.righttriangle.right", enabled: hasSelection, action: actions.mirrorHorizontal)
                        toolButton("Mirror ↕", icon: "arrow.up.and.down.righttriangle.up.righttriangle.down", enabled: hasSelection, action: actions.mirrorVertical)
                        toolButton("Copy", icon: "doc.on.doc", enabled: hasSelection, action: actions.copy)
                        toolButton("Paste", icon: "doc.on.clipboard", enabled: canPaste, action: actions.paste)
                        toolButton("Duplicate", icon: "plus.square.on.square", enabled: hasSelection, action: actions.duplicate)
                        toolButton("Delete", icon: "trash", enabled: hasSelection, destructive: true, action: actions.delete)
                    }
                    Text("Paste as many times as you like – each copy lands a little further along.")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.inkSecondary)

                    Text("Tip: picking the lasso in Apple's drawing palette starts this lasso too. Strokes, photos and text are all separate layers, so the lasso can pick any of them.")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.inkSecondary)
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 30)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Theme.softWhite.opacity(0.96))
        .clipShape(UnevenRoundedRectangle(topLeadingRadius: 0, bottomLeadingRadius: 0, bottomTrailingRadius: 24, topTrailingRadius: 24, style: .continuous))
        .shadow(color: Theme.darkPlum.opacity(0.1), radius: 16, x: 6)
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .tracking(1)
            .foregroundStyle(Theme.inkSecondary)
            .padding(.top, 6)
    }

    private func toggleRow(_ title: String, detail: String, icon: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .regular))
                    .foregroundStyle(isOn ? Theme.softWhite : Theme.primary)
                    .frame(width: 40, height: 40)
                    .background(isOn ? Theme.primary : Theme.card, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.ink)
                    Text(detail).font(.system(size: 11)).foregroundStyle(Theme.inkSecondary).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                Text(isOn ? "On" : "Off")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(isOn ? Theme.primary : Theme.inkSecondary)
            }
            .padding(10)
            .background(isOn ? Theme.selectedTab.opacity(0.35) : Theme.card.opacity(0.5), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(isOn ? "On" : "Off")
    }

    private func toolButton(_ title: String, icon: String, enabled: Bool, destructive: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 18, weight: .regular))
                Text(title).font(.system(size: 12, weight: .medium))
            }
            .foregroundStyle(destructive ? Color.red.opacity(0.85) : Theme.ink)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .opacity(enabled ? 1 : 0.4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(title)
    }
}

// MARK: - Present (page by page)

/// Present mode: each slide edge-to-edge on the whole screen – no card, border, rounding, shadow
/// or margins. Swipe between slides. Tap to show the close control; it hides itself again.
struct PresentView: View {
    let project: CanvasProject
    let startPageID: UUID?
    let onClose: () -> Void

    @State private var index = 0
    @State private var controlsVisible = true
    @State private var hideWork: DispatchWorkItem?

    var body: some View {
        // The slides fill the screen (safe area ignored); the ✕ sits inside the safe area so it never
        // collides with the status bar area, the camera housing or rounded corners.
        ZStack(alignment: .topTrailing) {
            TabView(selection: $index) {
                ForEach(Array(project.pages.enumerated()), id: \.element.id) { offset, page in
                    PresentSlide(page: page)
                        .tag(offset)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .background(currentSlideColor)
            .ignoresSafeArea()
            .contentShape(Rectangle())
            .onTapGesture { toggleControls() }

            if controlsVisible {
                CloseButton(accessibilityText: "Close presentation", style: .onDark, action: onClose)
                    .padding(.top, 14)
                    .padding(.trailing, 18)
                    .transition(.opacity)
            }
        }
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        .onAppear {
            index = project.pages.firstIndex { $0.id == startPageID } ?? 0
            scheduleHide()
        }
        .onChange(of: index) { _, _ in
            if controlsVisible { scheduleHide() }
        }
        .animation(.easeInOut(duration: 0.25), value: controlsVisible)
    }

    private var currentSlideColor: Color {
        project.pages.indices.contains(index) ? project.pages[index].slideColor : Theme.background
    }

    private func toggleControls() {
        controlsVisible.toggle()
        if controlsVisible { scheduleHide() } else { hideWork?.cancel() }
    }

    /// The close control fades out after a moment so nothing sits on the slide.
    private func scheduleHide() {
        hideWork?.cancel()
        let work = DispatchWorkItem { controlsVisible = false }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5, execute: work)
    }
}

/// One slide fitted to the whole screen; the leftover band is filled with the slide's own colour,
/// so the slide reads edge-to-edge. Frames draw without rounded corners or shadow here.
private struct PresentSlide: View {
    let page: CanvasPage

    var body: some View {
        GeometryReader { geo in
            let bounds = page.slideBounds
            let fit = min(geo.size.width / max(bounds.width, 1), geo.size.height / max(bounds.height, 1))
            let offset = CGSize(width: geo.size.width / 2 - bounds.midX * fit, height: geo.size.height / 2 - bounds.midY * fit)
            ZStack(alignment: .topLeading) {
                page.slideColor
                PageLayersView(page: page, scale: fit)
                    .scaleEffect(fit, anchor: .topLeading)
                    .offset(offset)
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            .clipped()
        }
        .ignoresSafeArea()
        .environment(\.boardChrome, false)
    }
}
