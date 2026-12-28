import SwiftUI

/// Read-only details for one assigned product.
///
/// Looks the product up by ID in the shared view model, so live Firestore changes appear here
/// too. Only fields with values are shown, and sections with no fields are left out entirely.
struct ProductDetailView: View {
    let productID: Product.ID
    let viewModel: ProductsViewModel

    var body: some View {
        Group {
            if let product = viewModel.product(withID: productID) {
                ProductDetailContent(product: product)
                    .navigationTitle(product.name)
            } else {
                // The product was unassigned or deactivated while this screen was open.
                ContentUnavailableView(
                    "Product unavailable",
                    systemImage: "shippingbox",
                    description: Text("This product is no longer assigned to you.")
                )
                .foregroundStyle(LatticeTheme.secondaryText)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(LatticeTheme.background.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .animation(.easeInOut(duration: 0.2), value: viewModel.product(withID: productID))
    }
}

private struct ProductDetailContent: View {
    let product: Product

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header

                DetailSection(title: "Product Information", systemImage: "shippingbox.fill", rows: [
                    .field("Brand", product.brand),
                    .field("Category", product.category),
                    .field("Description", product.description),
                    .field("Ingredients", product.ingredients),
                ])

                DetailSection(title: "Assigned Usage", systemImage: "pills.fill", rows: [
                    .field("Dosage", product.dosage),
                    .field("Dosage unit", product.dosage == nil ? nil : product.dosageUnit),
                    .field("Frequency", product.frequency),
                    .field("Recommended time", product.recommendedTime),
                    .field("Duration", product.duration),
                    .field("Start date", product.startDate?.formatted(date: .long, time: .omitted)),
                    .field("End date", product.endDate?.formatted(date: .long, time: .omitted)),
                ])

                DetailSection(title: "Instructions", systemImage: "list.bullet.clipboard.fill", rows: [
                    .field("Instructions for use", product.instructions),
                    .field("Additional instructions", product.additionalInstructions),
                    .field("Storage instructions", product.storageInstructions),
                    .field("Warnings or precautions", product.warnings, isWarning: true),
                    .field("Notes", product.notes),
                ])

                DetailSection(
                    title: "Additional Details",
                    systemImage: "info.circle.fill",
                    rows: product.additionalFields.map { .extra($0.label, $0.value, url: $0.url) }
                )
            }
            .padding(20)
            .frame(maxWidth: 600)
            .frame(maxWidth: .infinity)
        }
    }

    /// Name, maker and the assigned dosage at a glance.
    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(product.name)
                .font(.title2.weight(.semibold))
                .foregroundStyle(LatticeTheme.primaryText)
                .fixedSize(horizontal: false, vertical: true)

            if let brand = product.brand {
                Text(brand)
                    .font(.subheadline)
                    .foregroundStyle(LatticeTheme.secondaryText)
            }

            if product.dosageText != nil || product.statusLabel != nil {
                HStack(spacing: 8) {
                    if let dosage = product.dosageText {
                        DosagePill(text: dosage)
                    }
                    if let status = product.statusLabel {
                        StatusPill(text: status, isHighlighted: product.isVisibleToClient)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A titled card of label/value rows. Renders nothing when no row has a value.
private struct DetailSection: View {
    struct Row: Identifiable {
        let label: Text
        let value: String
        var url: URL?
        var isWarning = false
        let id: String

        /// A fixed field. `nil` values produce no row.
        static func field(_ label: LocalizedStringResource, _ value: String?, isWarning: Bool = false) -> Row? {
            guard let value else { return nil }
            return Row(label: Text(label), value: value, isWarning: isWarning, id: label.key)
        }

        /// A field whose label comes from data, e.g. a coach-selected optional field.
        static func extra(_ label: String, _ value: String, url: URL?) -> Row? {
            Row(label: Text(verbatim: label), value: value, url: url, id: label)
        }
    }

    let title: LocalizedStringKey
    let systemImage: String
    let rows: [Row]

    init(title: LocalizedStringKey, systemImage: String, rows: [Row?]) {
        self.title = title
        self.systemImage = systemImage
        self.rows = rows.compactMap(\.self)
    }

    var body: some View {
        if !rows.isEmpty {
            LatticeCard {
                CardHeader(title: title, systemImage: systemImage)

                ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                    if index > 0 {
                        Divider().overlay(LatticeTheme.border)
                    }
                    rowView(row)
                }
            }
        }
    }

    private func rowView(_ row: Row) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                if row.isWarning {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .imageScale(.small)
                        .accessibilityHidden(true)
                }
                row.label
            }
            .font(.subheadline)
            .foregroundStyle(row.isWarning ? LatticeTheme.error : LatticeTheme.secondaryText)

            if let url = row.url {
                Link(row.value, destination: url)
                    .font(.body)
                    .foregroundStyle(LatticeTheme.secondaryAccent)
            } else {
                Text(row.value)
                    .font(.body)
                    .foregroundStyle(LatticeTheme.primaryText)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

#Preview("Full") {
    NavigationStack {
        ProductDetailView(productID: "magnesium", viewModel: ProductsViewModel(previewProducts: Product.previews))
    }
    .preferredColorScheme(.dark)
}

#Preview("Sparse") {
    NavigationStack {
        ProductDetailView(productID: "tea", viewModel: ProductsViewModel(previewProducts: Product.previews))
    }
    .preferredColorScheme(.dark)
}
