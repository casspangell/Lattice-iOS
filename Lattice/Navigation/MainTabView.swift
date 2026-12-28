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

    init(profile: ClientProfile) {
        _dashboard = State(initialValue: DashboardStore(profile: profile))
    }

    /// For previews: starts with already-loaded data.
    init(store: DashboardStore) {
        _dashboard = State(initialValue: store)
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
            .badge(dashboard.unreadMessageCount)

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
    }
}

#Preview {
    MainTabView(store: .preview)
        .environment(SessionStore(firebaseStatus: .missingConfigurationFile))
        .preferredColorScheme(.dark)
}
