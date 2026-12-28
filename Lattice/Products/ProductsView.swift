import SwiftUI

/// Placeholder for the client's product list. The full Products experience is a later phase.
struct ProductsView: View {
    var body: some View {
        NavigationStack {
            PlaceholderScreen(
                systemImage: "shippingbox",
                description: "Products assigned to the client will appear here."
            )
            .navigationTitle("My Products")
        }
    }
}

/// Shared centered placeholder content for tabs that aren't built yet.
struct PlaceholderScreen: View {
    let systemImage: String
    let description: LocalizedStringKey

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: systemImage)
                .font(.system(size: 44, weight: .light))
                .foregroundStyle(LatticeTheme.secondaryAccent)
                .frame(width: 96, height: 96)
                .background(LatticeTheme.cardBackground, in: .circle)
                .overlay { Circle().strokeBorder(LatticeTheme.border) }
                .accessibilityHidden(true)

            Text(description)
                .font(.body)
                .foregroundStyle(LatticeTheme.secondaryText)
                .multilineTextAlignment(.center)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(LatticeTheme.background.ignoresSafeArea())
    }
}

#Preview {
    ProductsView()
        .preferredColorScheme(.dark)
}
