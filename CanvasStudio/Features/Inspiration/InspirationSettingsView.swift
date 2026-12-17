// Ported unchanged from FashionAtelier-Fixed 3 (Features/Settings/SettingsView.swift).
// Only clashing helper names carry an Insp prefix so both apps keep their own look.
import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var showEditProfile = false
    @State private var showReset = false
    @State private var toast: String?

    private var version: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(v) (\(b))"
    }

    var body: some View {
        ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    InspScreenHeader(title: "Profile", subtitle: "Your details, preferences and help.") {
                        CloseButton(accessibilityText: "Close profile") { dismiss() }
                    }

                    InspAdaptiveStack(spacing: 24) {
                        VStack(spacing: 24) {
                            profileCard
                            preferencesCard
                        }
                        .frame(maxWidth: .infinity)
                        VStack(spacing: 24) {
                            helpCard
                            aboutCard
                            dataCard
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .padding(.horizontal, 32)
                .padding(.vertical, 28)
            }
        .background(InspTheme.ivory.ignoresSafeArea())
        .sheet(isPresented: $showEditProfile) {
            EditProfileSheet()
        }
        .confirmationDialog("Reset to sample content?", isPresented: $showReset, titleVisibility: .visible) {
            Button("Reset All Content", role: .destructive) {
                store.resetSampleData()
                toast = "Sample content restored"
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes your projects, inspiration and portfolios and restores the original sample content.")
        }
        .inspToast($toast)
    }

    private func card<Content: View>(_ title: String, icon: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Label(title, systemImage: icon)
                .font(.editorial(20, weight: .semibold))
                .foregroundStyle(InspTheme.ink)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .inspCardStyle(padding: 20)
    }

    private var profileCard: some View {
        card("Profile", icon: "person.crop.circle") {
            HStack(spacing: 16) {
                Text(store.data.profile.initials)
                    .font(.editorial(26, weight: .semibold))
                    .foregroundStyle(InspTheme.softWhite)
                    .frame(width: 68, height: 68)
                    .background(InspTheme.burgundy, in: Circle())
                VStack(alignment: .leading, spacing: 4) {
                    Text(store.data.profile.name)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(InspTheme.ink)
                    Text(store.data.profile.role)
                        .font(.system(size: 14))
                        .foregroundStyle(InspTheme.inkSecondary)
                    if !store.data.profile.school.isEmpty {
                        Text(store.data.profile.school)
                            .font(.system(size: 13))
                            .foregroundStyle(InspTheme.inkSecondary)
                    }
                    if !store.data.profile.email.isEmpty {
                        Text(store.data.profile.email)
                            .font(.system(size: 13))
                            .foregroundStyle(InspTheme.burgundy)
                    }
                }
                Spacer()
            }
            HStack(spacing: 10) {
                stat("\(store.data.projects.count)", "Projects")
                stat("\(store.data.inspirations.count)", "Inspiration")
                stat("\(store.data.elements.count)", "Elements")
                stat("\(store.data.portfolios.count)", "Portfolios")
            }
            Button { showEditProfile = true } label: { Label("Edit Profile", systemImage: "pencil") }
                .buttonStyle(InspSecondaryButtonStyle(compact: true))
        }
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.editorial(20, weight: .semibold)).foregroundStyle(InspTheme.burgundy)
            Text(label).font(.system(size: 11)).foregroundStyle(InspTheme.inkSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(InspTheme.blush.opacity(0.5), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private var preferencesCard: some View {
        card("Preferences", icon: "slider.horizontal.3") {
            Toggle(isOn: $store.data.preferences.autosave) {
                settingLabel("Autosave sketches", "Save automatically when you close the sketch editor.")
            }
            Divider()
            Toggle(isOn: $store.data.preferences.pencilOnly) {
                settingLabel("Draw with Apple Pencil only", "Fingers scroll and select; only the Pencil draws.")
            }
            Divider()
            Toggle(isOn: $store.data.preferences.showGrid) {
                settingLabel("Show canvas grid", "Guide lines on moodboards and the sketch canvas.")
            }
            Divider()
            Toggle(isOn: $store.data.preferences.haptics) {
                settingLabel("Haptic feedback", "A gentle tap when something is saved.")
            }
            Divider()
            HStack {
                settingLabel("Default portfolio template", "Pre-selected when you create a portfolio.")
                Spacer()
                Picker("Template", selection: $store.data.preferences.defaultTemplate) {
                    ForEach(PortfolioTemplate.allCases) { t in Text(t.rawValue).tag(t) }
                }
                .pickerStyle(.menu)
            }
        }
        .tint(InspTheme.burgundy)
    }

    private func settingLabel(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 15, weight: .medium)).foregroundStyle(InspTheme.ink)
            Text(detail).font(.system(size: 12)).foregroundStyle(InspTheme.inkSecondary)
        }
    }

    private var helpCard: some View {
        card("Help & Support", icon: "questionmark.circle") {
            faq("How do I save just one detail of an image?",
                "Open Inspiration Lab and tap an image. Drag the handles around the detail, tap Crop or Remove Background, then Save Element and choose a project or My Library.")
            faq("Where do my sketches go?",
                "Each sketch belongs to a project. Open a project, go to Sketches and tap New Sketch. Your moodboard and story references appear beside the canvas.")
            faq("How do I build a portfolio?",
                "Open a project canvas and tap Add to Portfolio on any frame or page, then open the Portfolio tab to review it, remove items and export a PDF.")
            faq("Is my work saved?",
                "Yes. Everything is saved on this device automatically and is still there when you reopen the app.")
            HStack(spacing: 10) {
                if let mail = URL(string: "mailto:support@example.com?subject=App%20Name%20Support") {
                    Link(destination: mail) {
                        Label("Contact Support", systemImage: "envelope")
                    }
                    .buttonStyle(InspSecondaryButtonStyle(compact: true))
                }
            }
        }
    }

    private func faq(_ question: String, _ answer: String) -> some View {
        DisclosureGroup {
            Text(answer)
                .font(.system(size: 14))
                .foregroundStyle(InspTheme.inkSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 6)
        } label: {
            Text(question)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(InspTheme.ink)
        }
        .tint(InspTheme.burgundy)
    }

    private var aboutCard: some View {
        card("About App Name", icon: "info.circle") {
            Text("A beginner-friendly workspace for fashion designers: collect inspiration, develop projects in the Studio and turn your work into a portfolio.")
                .font(.system(size: 14))
                .foregroundStyle(InspTheme.inkSecondary)
            HStack {
                Text("Version").font(.system(size: 14)).foregroundStyle(InspTheme.inkSecondary)
                Spacer()
                Text(version).font(.system(size: 14, weight: .medium)).foregroundStyle(InspTheme.ink)
            }
        }
    }

    private var dataCard: some View {
        card("Data", icon: "externaldrive") {
            Text("Restore the original sample projects, inspiration and portfolios.")
                .font(.system(size: 14))
                .foregroundStyle(InspTheme.inkSecondary)
            Button(role: .destructive) { showReset = true } label: {
                Label("Reset Sample Content", systemImage: "arrow.counterclockwise")
            }
            .buttonStyle(InspSecondaryButtonStyle(compact: true))
        }
    }
}

struct EditProfileSheet: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var profile = UserProfile()
    @State private var loaded = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Name") {
                    TextField("Your name", text: $profile.name)
                }
                Section("About you") {
                    TextField("Role (e.g. Fashion Design Student)", text: $profile.role)
                    TextField("School or studio", text: $profile.school)
                    TextField("Email", text: $profile.email)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                }
            }
            .scrollContentBackground(.hidden)
            .background(InspTheme.ivory)
            .navigationTitle("Edit Profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { CloseButton(accessibilityText: "Cancel", inToolbar: true) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        var updated = profile
                        if updated.name.trimmingCharacters(in: .whitespaces).isEmpty { updated.name = "Designer" }
                        store.data.profile = updated
                        dismiss()
                    }
                    .liquidGlassButton(tint: Theme.primary, cornerRadius: 17, compact: true)
                }
            }
            .onAppear {
                if !loaded {
                    profile = store.data.profile
                    loaded = true
                }
            }
        }
        .tint(InspTheme.burgundy)
    }
}
