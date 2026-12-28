import SwiftUI

/// The client's profile details and sign-out. Editing is a later phase.
struct ProfileView: View {
    @Environment(SessionStore.self) private var session
    @Environment(DashboardStore.self) private var dashboard

    @State private var isConfirmingLogout = false

    private var profile: ClientProfile { dashboard.profile }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    VStack(spacing: 12) {
                        InitialsAvatar(profile: profile, size: 84)
                        Text(profile.fullName)
                            .font(.title2.weight(.semibold))
                            .foregroundStyle(LatticeTheme.primaryText)
                    }
                    .padding(.top, 8)

                    if let error = dashboard.profileError {
                        Text(error.localizedDescription)
                            .font(.footnote)
                            .foregroundStyle(LatticeTheme.error)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    LatticeCard {
                        detailRow("First name", value: profile.firstName)
                        Divider().overlay(LatticeTheme.border)
                        detailRow("Last name", value: profile.lastName)
                        Divider().overlay(LatticeTheme.border)
                        detailRow("Email", value: profile.email)
                    }

                    Button(role: .destructive) {
                        isConfirmingLogout = true
                    } label: {
                        Label("Log Out", systemImage: "rectangle.portrait.and.arrow.right")
                            .font(.headline)
                            .foregroundStyle(LatticeTheme.error)
                            .frame(maxWidth: .infinity, minHeight: 52)
                            .background(LatticeTheme.cardBackground, in: .rect(cornerRadius: LatticeTheme.cornerRadius))
                            .overlay {
                                RoundedRectangle(cornerRadius: LatticeTheme.cornerRadius)
                                    .strokeBorder(LatticeTheme.border)
                            }
                    }
                    .buttonStyle(.plain)
                    .confirmationDialog("Log out of Lattice?", isPresented: $isConfirmingLogout, titleVisibility: .visible) {
                        Button("Log Out", role: .destructive) { session.signOut() }
                    }
                }
                .padding(20)
                .frame(maxWidth: 600)
                .frame(maxWidth: .infinity)
            }
            .refreshable { await dashboard.refreshProfile() }
            .background(LatticeTheme.background.ignoresSafeArea())
            .navigationTitle("My Profile")
            .toolbar {
                if dashboard.isRefreshingProfile {
                    ToolbarItem(placement: .topBarTrailing) { ProgressView() }
                }
            }
        }
    }

    private func detailRow(_ title: LocalizedStringKey, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(LatticeTheme.secondaryText)
            Text(value.isEmpty ? String(localized: "Not provided") : value)
                .font(.body)
                .foregroundStyle(value.isEmpty ? LatticeTheme.secondaryText : LatticeTheme.primaryText)
                .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    ProfileView()
        .environment(SessionStore(firebaseStatus: .missingConfigurationFile))
        .environment(DashboardStore.preview)
        .preferredColorScheme(.dark)
}
