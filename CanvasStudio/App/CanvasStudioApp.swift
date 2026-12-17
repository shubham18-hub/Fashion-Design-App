import SwiftUI

@main
struct CanvasStudioApp: App {
    @StateObject private var store = StudioStore()
    @StateObject private var router = AppRouter()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            MainTabsView()
                .environmentObject(store)
                .environmentObject(router)
                .tint(Theme.primary)
                .preferredColorScheme(.light)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { store.saveNowAndWait() }
        }
    }
}

/// Studio | Inspiration | Portfolio in the system's adaptive tab bar (floating top bar on iPadOS 18+,
/// expandable into the sidebar; standard tab bar on iOS 17): on iPadOS 18 it floats at the
/// top and turns into a sidebar with the built-in control; on iOS 17 it is the standard tab bar.
/// Every tab reads the same StudioStore.
struct MainTabsView: View {
    @EnvironmentObject private var store: StudioStore
    @EnvironmentObject private var router: AppRouter
    @State private var showSettings = false

    private var selectedTab: Binding<AppSection> {
        Binding(
            get: { AppSection.tabs.contains(router.section) ? router.section : .studio },
            set: { section in
                guard router.section != section else { return }
                store.saveNow()
                router.section = section
            }
        )
    }

    var body: some View {
        tabs
            .onChange(of: router.pendingAction) { _, action in
                if action == .openSettings {
                    router.pendingAction = nil
                    showSettings = true
                }
            }
            .sheet(isPresented: $showSettings) {
                SettingsView()
            }

    }

    /// Each tab's screen gets a navigation bar whose trailing item is Profile. On iPadOS 18 that bar
    /// shares the top row with the floating Studio | Inspiration | Portfolio bar (system layout, so
    /// nothing overlaps or clips); on iOS 17 it is the top bar above the screen.
    private func tabRoot<Content: View>(_ content: Content) -> some View {
        NavigationStack {
            content
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        ProfileToolbarButton()
                    }
                }
        }
    }

    @ViewBuilder
    private var tabs: some View {
        if #available(iOS 18.0, *) {
            TabView(selection: selectedTab) {
                Tab(AppSection.studio.rawValue, systemImage: AppSection.studio.icon, value: AppSection.studio) {
                    tabRoot(ProjectsHomeView())
                }
                Tab(AppSection.inspiration.rawValue, systemImage: AppSection.inspiration.icon, value: AppSection.inspiration) {
                    tabRoot(InspirationLabView())
                }
                Tab(AppSection.portfolio.rawValue, systemImage: AppSection.portfolio.icon, value: AppSection.portfolio) {
                    tabRoot(PortfoliosTabView())
                }
            }
            .tabViewStyle(.sidebarAdaptable)
            // Croquis / editorial art in the expanded sidebar. iPadOS has no public API for the
            // sidebar's own background, so the art fills its header and the bottom of the sidebar,
            // clear of the Studio / Inspiration / Portfolio labels.
            .tabViewSidebarHeader { SidebarHeaderMark() }
            .tabViewSidebarBottomBar { SidebarCroquisArt() }
        } else {
            TabView(selection: selectedTab) {
                tabRoot(ProjectsHomeView())
                    .tabItem { Label(AppSection.studio.rawValue, systemImage: AppSection.studio.icon) }
                    .tag(AppSection.studio)
                tabRoot(InspirationLabView())
                    .tabItem { Label(AppSection.inspiration.rawValue, systemImage: AppSection.inspiration.icon) }
                    .tag(AppSection.inspiration)
                tabRoot(PortfoliosTabView())
                    .tabItem { Label(AppSection.portfolio.rawValue, systemImage: AppSection.portfolio.icon) }
                    .tag(AppSection.portfolio)
            }
            .tabViewStyle(.automatic)
        }
    }
}

/// Top-right Profile button (opens the Profile screen).
struct ProfileToolbarButton: View {
    @EnvironmentObject private var router: AppRouter

    var body: some View {
        // Symbol only, in a clean circle (no "Profile" text).
        CircleSymbolButton(systemName: "person.crop.circle", accessibilityText: "Profile", inToolbar: true) {
            router.trigger(.openSettings)
        }
    }
}
