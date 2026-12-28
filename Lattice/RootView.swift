import SwiftUI

/// Routes between the login, profile-status, and main tab screens based on session state.
struct RootView: View {
    @Environment(SessionStore.self) private var session
    @State private var showsSplash = true

    var body: some View {
        ZStack {
            // Built only once the splash is done, so the screen underneath (e.g. the login
            // screen's animated background) doesn't compete with the wordmark animation.
            // The session itself still starts restoring immediately, below.
            if !showsSplash {
                content
            }

            if showsSplash {
                SplashView {
                    withAnimation(.easeInOut(duration: 0.4)) { showsSplash = false }
                }
                .transition(.opacity)
                .zIndex(1)
            }
        }
        .preferredColorScheme(.dark)
        .task { session.start() }
    }

    private var content: some View {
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
    }
}
