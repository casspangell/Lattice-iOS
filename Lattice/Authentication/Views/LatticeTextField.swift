import SwiftUI

/// A labeled, dark-themed input container used by the authentication screens.
struct LatticeFieldContainer<Content: View, Accessory: View>: View {
    let label: LocalizedStringKey
    let isFocused: Bool
    @ViewBuilder let content: Content
    @ViewBuilder let accessory: Accessory

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(LatticeTheme.secondaryText)

            HStack(spacing: 8) {
                content
                    .font(.body)
                    .foregroundStyle(LatticeTheme.primaryText)
                    .tint(LatticeTheme.secondaryAccent)
                accessory
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 52)
            .background(LatticeTheme.inputBackground, in: .rect(cornerRadius: LatticeTheme.cornerRadius))
            .overlay {
                RoundedRectangle(cornerRadius: LatticeTheme.cornerRadius)
                    .strokeBorder(isFocused ? LatticeTheme.accent : LatticeTheme.border, lineWidth: isFocused ? 1.5 : 1)
            }
            .animation(.easeOut(duration: 0.15), value: isFocused)
        }
    }
}

extension LatticeFieldContainer where Accessory == EmptyView {
    init(label: LocalizedStringKey, isFocused: Bool, @ViewBuilder content: () -> Content) {
        self.init(label: label, isFocused: isFocused, content: content, accessory: { EmptyView() })
    }
}

/// Placeholder text styled for the dark input background.
func latticePrompt(_ text: LocalizedStringKey) -> Text {
    Text(text).foregroundStyle(LatticeTheme.secondaryText.opacity(0.7))
}
