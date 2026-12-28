import SwiftUI

/// The tabs of the signed-in app.
enum AppTab: Hashable {
    case home, products, messages, profile, tutorial
}

/// Bottom tab navigation for a signed-in client.
///
/// Each tab owns its own `NavigationStack`, and `TabView` keeps every tab alive, so scroll
/// position and navigation state survive switching tabs. The `DashboardStore` is shared with all
/// tabs through the environment so they show the same client data without re-querying.
struct MainTabView: View {
    @State private var selection: AppTab = .home
    @State private var dashboard: DashboardStore
    @State private var messages: MessagesStore

    init(profile: ClientProfile) {
        Self.styleTabBadges()
        _dashboard = State(initialValue: DashboardStore(profile: profile))
        _messages = State(initialValue: MessagesStore(profile: profile, notifier: .shared))
    }

    /// For previews: starts with already-loaded data.
    init(store: DashboardStore, messages: MessagesStore) {
        Self.styleTabBadges()
        _dashboard = State(initialValue: store)
        _messages = State(initialValue: messages)
    }

    /// SwiftUI's `badge` has no color option, so the tab bar's UIKit appearance sets it:
    /// the app's orange, with dark text so the count stays readable on the light orange.
    private static func styleTabBadges() {
        let badgeColor = UIColor(LatticeTheme.newMessage)
        let text: [NSAttributedString.Key: Any] = [.foregroundColor: UIColor(LatticeTheme.background)]

        // Keeps the system's default bar background; only the badge colors change.
        let appearance = UITabBarAppearance()
        appearance.configureWithDefaultBackground()
        for layout in [appearance.stackedLayoutAppearance, appearance.inlineLayoutAppearance, appearance.compactInlineLayoutAppearance] {
            for state in [layout.normal, layout.selected] {
                state.badgeBackgroundColor = badgeColor
                state.badgeTextAttributes = text
            }
        }
        UITabBar.appearance().standardAppearance = appearance
        UITabBar.appearance().scrollEdgeAppearance = appearance

        // Older tab bar layouts read the per-item settings instead.
        let item = UITabBarItem.appearance()
        item.badgeColor = badgeColor
        item.setBadgeTextAttributes(text, for: .normal)
        item.setBadgeTextAttributes(text, for: .selected)
    }

    var body: some View {
        TabView(selection: $selection) {
            Tab("Home", systemImage: "house", value: AppTab.home) {
                HomeView(selectTab: { selection = $0 })
            }

            Tab("Products", systemImage: "shippingbox", value: AppTab.products) {
                ProductsView()
            }

            Tab("Messages", systemImage: "message", value: AppTab.messages) {
                MessagesView()
            }
            // Counted from the live messages, so it updates as soon as messages are read.
            .badge(messages.unreadCount)

            Tab("Profile", systemImage: "person.crop.circle", value: AppTab.profile) {
                ProfileView()
            }

            Tab("Tutorial", systemImage: "questionmark.circle", value: AppTab.tutorial) {
                TutorialView(selectTab: { selection = $0 })
            }
        }
        .tint(LatticeTheme.accent)
        .onChange(of: selection) { _, newTab in
            // Fetch the latest profile from Firebase each time "My Profile" is opened.
            guard newTab == .profile else { return }
            Task { await dashboard.refreshProfile() }
        }
        .environment(dashboard)
        .environment(messages)
        // Live for the whole signed-in session; restarted by `MessagesStore.retry()`.
        .task(id: messages.listenerGeneration) { await messages.listen() }
        // Asks once for permission to show new-message notifications.
        .task {
            // Once allowed, also register for server push, which works while the app is closed.
            if await MessageNotifier.shared.requestAuthorization() {
                PushRegistration.shared.register()
            }
        }
        // A tapped notification opens the Messages tab; MessagesView then opens the message.
        .onChange(of: MessageNotifier.shared.openedMessageID, initial: true) { _, id in
            if id != nil { selection = .messages }
        }
    }
}

#Preview {
    MainTabView(store: .preview, messages: .preview)
        .environment(SessionStore(firebaseStatus: .missingConfigurationFile))
        .preferredColorScheme(.dark)
}
