import SwiftUI

/// The tabs of the signed-in app.
enum AppTab: Hashable {
    case home, products, messages, profile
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
        _dashboard = State(initialValue: DashboardStore(profile: profile))
        _messages = State(initialValue: MessagesStore(profile: profile))
    }

    /// For previews: starts with already-loaded data.
    init(store: DashboardStore, messages: MessagesStore) {
        _dashboard = State(initialValue: store)
        _messages = State(initialValue: messages)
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
    }
}

#Preview {
    MainTabView(store: .preview, messages: .preview)
        .environment(SessionStore(firebaseStatus: .missingConfigurationFile))
        .preferredColorScheme(.dark)
}
