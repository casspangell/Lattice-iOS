import SwiftUI

/// A rounded content card in the Lattice palette.
struct LatticeCard<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            content
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LatticeTheme.cardBackground, in: .rect(cornerRadius: LatticeTheme.cardCornerRadius))
        .overlay {
            RoundedRectangle(cornerRadius: LatticeTheme.cardCornerRadius)
                .strokeBorder(LatticeTheme.border)
        }
    }
}

/// Card title row with an icon, and a chevron when the card is tappable.
struct CardHeader: View {
    let title: LocalizedStringKey
    let systemImage: String
    var showsChevron = false

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(LatticeTheme.secondaryAccent)
                .frame(width: 30, height: 30)
                .background(LatticeTheme.accent.opacity(0.18), in: .circle)
                .accessibilityHidden(true)

            Text(title)
                .font(.headline)
                .foregroundStyle(LatticeTheme.primaryText)

            Spacer(minLength: 8)

            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(LatticeTheme.secondaryText)
                    .accessibilityHidden(true)
            }
        }
    }
}

/// A large number with a caption, e.g. "3 active products".
struct StatValue: View {
    let value: Int
    let caption: LocalizedStringKey

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(value, format: .number)
                .font(.system(.largeTitle, design: .rounded).weight(.semibold))
                .foregroundStyle(LatticeTheme.primaryText)
                .contentTransition(.numericText())
            Text(caption)
                .font(.subheadline)
                .foregroundStyle(LatticeTheme.secondaryText)
        }
        .accessibilityElement(children: .combine)
    }
}

/// A small capsule label, used for assignment and account status.
struct StatusPill: View {
    let text: String
    var isHighlighted = true

    var body: some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .foregroundStyle(isHighlighted ? LatticeTheme.secondaryAccent : LatticeTheme.secondaryText)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(
                (isHighlighted ? LatticeTheme.accent.opacity(0.18) : LatticeTheme.border.opacity(0.6)),
                in: .capsule
            )
    }
}

/// A quiet in-card message for loading, empty, and error states.
struct CardMessage: View {
    let systemImage: String
    let message: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: systemImage)
                .font(.body)
                .foregroundStyle(LatticeTheme.secondaryText)
                .accessibilityHidden(true)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(LatticeTheme.secondaryText)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

/// In-card loading indicator.
struct CardLoading: View {
    var body: some View {
        HStack(spacing: 12) {
            ProgressView()
                .tint(LatticeTheme.secondaryAccent)
            Text("Loading…")
                .font(.subheadline)
                .foregroundStyle(LatticeTheme.secondaryText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// Circular initials badge for the client.
struct InitialsAvatar: View {
    let profile: ClientProfile
    var size: CGFloat = 52

    private var initials: String {
        let letters = [profile.firstName.first, profile.lastName.first].compactMap { $0 }
        if !letters.isEmpty { return String(letters).uppercased() }
        return profile.email.first.map { String($0).uppercased() } ?? "?"
    }

    var body: some View {
        Text(initials)
            .font(.system(size: size * 0.38, weight: .semibold, design: .rounded))
            .foregroundStyle(LatticeTheme.primaryText)
            .frame(width: size, height: size)
            .background(
                LinearGradient(
                    colors: [LatticeTheme.accent, LatticeTheme.secondaryAccent.opacity(0.7)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                in: .circle
            )
            .accessibilityHidden(true)
    }
}

/// Makes a whole card tappable while keeping its custom look and adding a press effect.
struct CardButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(.rect(cornerRadius: LatticeTheme.cardCornerRadius))
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}
