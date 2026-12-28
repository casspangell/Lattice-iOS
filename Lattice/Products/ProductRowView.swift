import SwiftUI

/// One product in the My Products list: a compact rounded card with the product name, its
/// maker and category, the client's assigned dosage and frequency, and a chevron.
struct ProductRowView: View {
    let product: Product

    var body: some View {
        // Matches the tutorial's product row: a single-line name with the status pill beside it,
        // "Brand · Category" just below, then the dosage pill and frequency on one line.
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .center, spacing: 8) {
                        Text(product.name)
                            .font(.headline)
                            .foregroundStyle(LatticeTheme.primaryText)
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)

                        if let status = product.statusLabel {
                            StatusPill(text: status, isHighlighted: product.isVisibleToClient)
                        }
                    }

                    if let subtitle {
                        Text(subtitle)
                            .font(.footnote)
                            .foregroundStyle(LatticeTheme.secondaryText)
                            .lineLimit(1)
                    }
                }

                if product.dosageText != nil || product.frequency != nil {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) { usageLabels }
                        VStack(alignment: .leading, spacing: 6) { usageLabels }
                    }
                }
            }

            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(LatticeTheme.secondaryText)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LatticeTheme.cardBackground, in: .rect(cornerRadius: LatticeTheme.cardCornerRadius - 4))
        .overlay {
            RoundedRectangle(cornerRadius: LatticeTheme.cardCornerRadius - 4)
                .strokeBorder(LatticeTheme.border)
        }
        .accessibilityElement(children: .combine)
    }

    /// "Brand · Category", using whichever are available.
    private var subtitle: String? {
        let parts = [product.brand, product.category].compactMap(\.self)
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    @ViewBuilder
    private var usageLabels: some View {
        if let dosage = product.dosageText {
            DosagePill(text: dosage)
        }
        if let frequency = product.frequency {
            Label(frequency, systemImage: "clock")
                .font(.footnote)
                .foregroundStyle(LatticeTheme.secondaryText)
                .lineLimit(1)
        }
    }
}

/// The client's assigned dosage, accented so it's easy to find.
struct DosagePill: View {
    let text: String

    var body: some View {
        Label(text, systemImage: "pills")
            .font(.footnote.weight(.semibold))
            .foregroundStyle(LatticeTheme.secondaryAccent)
            .labelStyle(DosageLabelStyle())
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(LatticeTheme.accent.opacity(0.16), in: .capsule)
            .overlay { Capsule().strokeBorder(LatticeTheme.accent.opacity(0.35)) }
            .accessibilityLabel(Text("Dosage: \(text)"))
    }
}

/// Icon and title with tighter spacing than the default label style.
private struct DosageLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 5) {
            configuration.icon.imageScale(.small)
            configuration.title.lineLimit(1)
        }
    }
}

#Preview {
    VStack(spacing: 12) {
        ForEach(Product.previews) { ProductRowView(product: $0) }
    }
    .padding()
    .background(LatticeTheme.background)
    .preferredColorScheme(.dark)
}
