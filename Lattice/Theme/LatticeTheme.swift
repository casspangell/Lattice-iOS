import SwiftUI

/// The Lattice dark palette, shared across authentication and dashboard screens.
enum LatticeTheme {
    static let background = Color(hex: 0x111019)
    static let inputBackground = Color(hex: 0x211E2D)
    static let border = Color(hex: 0x383345)
    static let accent = Color(hex: 0x9875D1)
    static let secondaryAccent = Color(hex: 0xB69AE9)
    static let primaryText = Color(hex: 0xF5F3FA)
    static let secondaryText = Color(hex: 0xA7A3B4)
    static let error = Color(hex: 0xF29CAB)
    /// Highlights new (unread) messages from the coach.
    static let newMessage = Color(hex: 0xF7B97A)
    /// The "Keep as New" swipe action.
    static let keepAsNew = Color(hex: 0x9FD3F7)

    static let cornerRadius: CGFloat = 12

    /// Dashboard cards share the input surface color but use a softer, larger radius.
    static let cardBackground = inputBackground
    static let cardCornerRadius: CGFloat = 20
}

extension Color {
    /// Creates an sRGB color from a 24-bit hex value such as `0x9875D1`.
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: 1
        )
    }
}

/// The Lattice mark: a 2×2 grid of alternating accent tiles, matching the web portal logo.
struct LatticeLogo: View {
    var showsWordmark = true

    var body: some View {
        HStack(spacing: 12) {
            Grid(horizontalSpacing: 4, verticalSpacing: 4) {
                GridRow {
                    tile(LatticeTheme.accent)
                    tile(LatticeTheme.secondaryAccent)
                }
                GridRow {
                    tile(LatticeTheme.secondaryAccent)
                    tile(LatticeTheme.accent)
                }
            }
            .padding(6)
            .frame(width: 40, height: 40)
            .background(LatticeTheme.background, in: .rect(cornerRadius: 12))
            .overlay {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(LatticeTheme.border)
            }

            if showsWordmark {
                Text("Lattice")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(LatticeTheme.primaryText)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Lattice")
    }

    private func tile(_ color: Color) -> some View {
        RoundedRectangle(cornerRadius: 3)
            .fill(color)
    }
}

/// Full-width primary action button with a built-in loading state.
struct LatticePrimaryButton: View {
    let title: LocalizedStringKey
    var isLoading = false
    let action: () -> Void

    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            ZStack {
                Text(title)
                    .font(.headline)
                    .opacity(isLoading ? 0 : 1)
                if isLoading {
                    ProgressView()
                        .tint(LatticeTheme.primaryText)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 52)
            .foregroundStyle(LatticeTheme.primaryText)
            .background(
                LatticeTheme.accent.opacity(isEnabled || isLoading ? 1 : 0.45),
                in: .rect(cornerRadius: LatticeTheme.cornerRadius)
            )
        }
        .buttonStyle(.plain)
        .disabled(isLoading)
    }
}

/// Inline error message used beneath forms.
struct LatticeErrorMessage: View {
    let message: String

    var body: some View {
        Label(message, systemImage: "exclamationmark.circle")
            .font(.subheadline)
            .foregroundStyle(LatticeTheme.error)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
    }
}
