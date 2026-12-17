import SwiftUI
import PhotosUI

/// "Add to Portfolio" sheet: pick or name a portfolio and add a title (no note). No template step –
/// an existing portfolio keeps its own template, and new ones start as Editorial.
struct AddContentSheet: View {
    let image: UIImage
    let defaultTitle: String
    let projectTitle: String
    var onAdded: (String) -> Void

    @EnvironmentObject private var store: StudioStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var hSize

    @State private var portfolioName = ""
    @State private var template: PortfolioTemplate = .editorial
    @State private var pageTitle = ""
    @State private var note = ""
    @State private var didInit = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: 220)
                        .frame(maxWidth: .infinity)
                        .padding(14)
                        .background(Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                    VStack(alignment: .leading, spacing: 8) {
                        FieldLabel(text: "Name of portfolio")
                        HStack(spacing: 10) {
                            TextField("e.g. Graduate Portfolio", text: $portfolioName)
                                .fieldStyle()
                            if !store.data.portfolios.isEmpty {
                                Menu {
                                    ForEach(store.data.portfolios) { portfolio in
                                        Button(portfolio.name) {
                                            portfolioName = portfolio.name
                                            template = portfolio.template
                                        }
                                    }
                                } label: {
                                    Label("Existing", systemImage: "chevron.down")
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundStyle(Theme.primary)
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 12)
                                        .liquidGlass(cornerRadius: 22)
                                }
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        FieldLabel(text: "Page title")
                        TextField("Title shown on the portfolio page", text: $pageTitle)
                            .fieldStyle()
                    }

                    Button(action: add) {
                        Text("Add to Portfolio").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .padding(.top, 4)

                }
                .padding(24)
            }
            .background(Theme.softWhite)
            .navigationTitle("Add to Portfolio")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { CloseButton(accessibilityText: "Cancel", inToolbar: true) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Add", action: add).liquidGlassButton(tint: Theme.primary, cornerRadius: 17, compact: true) }
            }
            .onAppear {
                guard !didInit else { return }
                didInit = true
                pageTitle = defaultTitle
                portfolioName = store.data.portfolios.first?.name ?? ""
                template = store.data.portfolios.first?.template ?? .editorial
            }
        }
        .tint(Theme.primary)
    }

    private func add() {
        guard let ref = ImageStore.save(image) else { return }
        var entry = PortfolioEntry(pageTitle: pageTitle.isEmpty ? defaultTitle : pageTitle, image: ref)
        entry.note = note
        entry.projectTitle = projectTitle
        let name = portfolioName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "My Portfolio" : portfolioName
        let existing = store.data.portfolios.first { $0.name.caseInsensitiveCompare(name) == .orderedSame }
        store.addToPortfolio(name: name, template: existing?.template ?? .editorial, entry: entry)
        Haptics.success(store.data.haptics)
        dismiss()
        onAdded(name)
    }
}

/// Pick a picture for an image or photo frame.
struct ImageChoiceSheet: View {
    var onPick: (ImageRef) -> Void

    @EnvironmentObject private var store: StudioStore
    @Environment(\.dismiss) private var dismiss
    @State private var photoItem: PhotosPickerItem?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    PhotosPicker(selection: $photoItem, matching: .images) {
                        Label("Choose from Photos", systemImage: "photo.on.rectangle").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PrimaryButtonStyle(compact: true))
                    if !store.data.uploads.isEmpty {
                        FieldLabel(text: "Uploads")
                        grid(store.data.uploads)
                    }
                    FieldLabel(text: "Elements")
                    grid(ElementLibrary.assets)
                }
                .padding(20)
            }
            .background(Theme.background)
            .navigationTitle("Choose Image")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { CloseButton(accessibilityText: "Cancel", inToolbar: true) { dismiss() } }
            }
            .onChange(of: photoItem) { _, item in
                guard let item = item else { return }
                Task {
                    if let image = await item.loadUIImage(), let ref = store.addUpload(image) {
                        await MainActor.run {
                            onPick(ref)
                            dismiss()
                        }
                    }
                }
            }
        }
        .tint(Theme.primary)
    }

    private func grid(_ refs: [ImageRef]) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 10)], spacing: 10) {
            ForEach(refs, id: \.self) { ref in
                Button {
                    onPick(ref)
                    dismiss()
                } label: {
                    CoverImage(ref: ref)
                        .aspectRatio(1, contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }
}
