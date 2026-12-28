import SwiftUI

/// Placeholder home screen for a signed-in, linked client.
struct DashboardView: View {
    @Environment(SessionStore.self) private var session

    let profile: ClientProfile

    var body: some View {
        VStack(alignment: .leading, spacing: 32) {
            LatticeLogo()

            VStack(alignment: .leading, spacing: 8) {
                Text("Welcome, \(profile.firstName.isEmpty ? profile.fullName : profile.firstName)")
                    .font(.largeTitle.weight(.semibold))
                    .foregroundStyle(LatticeTheme.primaryText)
                if let coachName = profile.coachName {
                    Text("Your coach is \(coachName)")
                        .font(.title3.weight(.medium))
                        .foregroundStyle(LatticeTheme.secondaryAccent)
                }
                Text("Your dashboard is coming soon.")
                    .font(.body)
                    .foregroundStyle(LatticeTheme.secondaryText)
            }

            VStack(alignment: .leading, spacing: 16) {
                detailRow(title: "Name", value: profile.fullName)
                Divider().overlay(LatticeTheme.border)
                detailRow(title: "Email", value: profile.email)
            }
            .padding(20)
            .background(LatticeTheme.inputBackground, in: .rect(cornerRadius: LatticeTheme.cornerRadius))
            .overlay {
                RoundedRectangle(cornerRadius: LatticeTheme.cornerRadius)
                    .strokeBorder(LatticeTheme.border)
            }

            Spacer()

            Button("Log Out") {
                session.signOut()
            }
            .font(.headline)
            .foregroundStyle(LatticeTheme.secondaryAccent)
            .frame(maxWidth: .infinity, minHeight: 52)
            .overlay {
                RoundedRectangle(cornerRadius: LatticeTheme.cornerRadius)
                    .strokeBorder(LatticeTheme.border)
            }
        }
        .padding(24)
        .frame(maxWidth: 480)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(LatticeTheme.background.ignoresSafeArea())
    }

    private func detailRow(title: LocalizedStringKey, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(LatticeTheme.secondaryText)
            Text(value)
                .font(.body)
                .foregroundStyle(LatticeTheme.primaryText)
                .textSelection(.enabled)
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    DashboardView(profile: ClientProfile(
        uid: "uid",
        ownerUid: "owner",
        clientId: "client",
        firstName: "Avery",
        lastName: "Lee",
        email: "avery@example.com",
        phone: nil,
        status: .active,
        coachName: "Jordan Rivera"
    ))
    .environment(SessionStore(firebaseStatus: .missingConfigurationFile))
}
