import SwiftUI

/// Shown while Firebase restores a session or the client profile is being resolved.
struct SessionLoadingView: View {
    var body: some View {
        VStack(spacing: 24) {
            LatticeLogo()
            ProgressView()
                .tint(LatticeTheme.secondaryAccent)
                .accessibilityLabel("Loading")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(LatticeTheme.background.ignoresSafeArea())
    }
}

/// Shown to signed-in users whose profile is inactive or couldn't be loaded. Accounts with no
/// matching client record are signed out instead (see `SessionStore`).
/// Never shows any client information.
struct AccountLinkingView: View {
    @Environment(SessionStore.self) private var session

    let error: ClientProfileError
    let email: String?

    private var title: LocalizedStringKey {
        switch error {
        case .notLinked: "Account not linked"
        case .inactive: "Profile inactive"
        case .unavailable: "Couldn't load your profile"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            LatticeLogo()

            VStack(alignment: .leading, spacing: 12) {
                Image(systemName: error == .unavailable ? "wifi.exclamationmark" : "link.badge.plus")
                    .font(.largeTitle)
                    .foregroundStyle(LatticeTheme.secondaryAccent)
                    .accessibilityHidden(true)

                Text(title)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(LatticeTheme.primaryText)

                Text(error.errorDescription ?? "")
                    .font(.body)
                    .foregroundStyle(LatticeTheme.secondaryText)

                if let email {
                    Text("Signed in as \(email)")
                        .font(.subheadline)
                        .foregroundStyle(LatticeTheme.secondaryText)
                }
            }

            VStack(spacing: 12) {
                if error == .unavailable {
                    LatticePrimaryButton(title: "Try Again") {
                        session.retryProfile()
                    }
                }

                Button("Log Out") {
                    session.signOut()
                }
                .font(.headline)
                .foregroundStyle(LatticeTheme.secondaryAccent)
                .frame(maxWidth: .infinity, minHeight: 44)
            }
        }
        .padding(24)
        .frame(maxWidth: 480)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(LatticeTheme.background.ignoresSafeArea())
    }
}

/// Shown if the app was built without the Lattice `GoogleService-Info.plist`.
struct FirebaseConfigurationErrorView: View {
    let status: FirebaseSetup.Status

    private var detail: String {
        switch status {
        case .configured:
            ""
        case .missingConfigurationFile:
            "GoogleService-Info.plist is missing from the app bundle. Register this iOS app in the \(FirebaseSetup.expectedProjectID) Firebase project and add the downloaded file to the Lattice target."
        case .wrongProject(let found):
            "GoogleService-Info.plist belongs to the Firebase project “\(found)”, but Lattice uses “\(FirebaseSetup.expectedProjectID)”. Replace it with the file from the Lattice project."
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            LatticeLogo()
            Text("Firebase isn't configured")
                .font(.title2.weight(.semibold))
                .foregroundStyle(LatticeTheme.primaryText)
            Text(detail)
                .font(.body)
                .foregroundStyle(LatticeTheme.secondaryText)
        }
        .padding(24)
        .frame(maxWidth: 480)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(LatticeTheme.background.ignoresSafeArea())
    }
}

#Preview("Unavailable") {
    AccountLinkingView(error: .unavailable, email: "client@example.com")
        .environment(SessionStore(firebaseStatus: .missingConfigurationFile))
}

#Preview("Configuration") {
    FirebaseConfigurationErrorView(status: .missingConfigurationFile)
}
