import SwiftUI

/// Routes between the login, profile-status, and main tab screens based on session state.
struct RootView: View {
    @Environment(SessionStore.self) private var session

    var body: some View {
        Group {
            switch session.state {
            case .configurationError(let status):
                FirebaseConfigurationErrorView(status: status)
            case .restoring, .loadingProfile:
                SessionLoadingView()
            case .signedOut:
                LoginView()
            case .signedIn(let profile):
                // Keyed by UID so a different client never sees the previous one's data.
                MainTabView(profile: profile)
                    .id(profile.uid)
            case .profileUnavailable(let error, let email):
                AccountLinkingView(error: error, email: email)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: session.state)
        .preferredColorScheme(.dark)
        .task { session.start() }
    }
}
