import SwiftUI

// Demo of the Products tab, mirroring `ProductListScreen`, `ProductRowView` and
// `ProductDetailView`. Points passed to `DemoTouch` are in the 240 × 420 screen's coordinates
// and match the fixed layouts below.

/// Open a product, then request a reorder from the Reorder button at the top right.
struct ProductsDemo: View {
    let phase: Int

    static var captions: [LocalizedStringResource] {
        [
            "Products lists everything your coach has assigned to you.",
            "Tap a product to see its details.",
            "See your dosage, schedule and instructions.",
            "Running low? Tap Reorder at the top right.",
            "Your request is sent to your coach…",
            "…and you'll see a confirmation.",
            "Tap OK to close it.",
            "Reorder changes to Requested so you know it's been sent.",
        ]
    }

    /// The toolbar button's state, like `ProductDetailView.reorderButton(for:)`.
    enum ReorderState {
        case available, sending, requested
    }

    private var reorderState: ReorderState {
        switch phase {
        case ..<4: .available
        case 4: .sending
        default: .requested
        }
    }

    private var touch: DemoTouch {
        switch phase {
        case 1: DemoTouch(point: CGPoint(x: 150, y: 210))
        case 2: .hidden(at: CGPoint(x: 150, y: 210))
        case 3: DemoTouch(point: CGPoint(x: 196, y: 18))
        case 4, 5: .hidden(at: CGPoint(x: 196, y: 18))
        case 6: DemoTouch(point: CGPoint(x: 120, y: 245))
        case 7: .hidden(at: CGPoint(x: 120, y: 245))
        default: .hidden(at: CGPoint(x: 150, y: 210))
        }
    }

    private let products: [MockProduct] = [
        MockProduct(name: "Magnesium Glycinate", subtitle: "Lumen Labs · Supplement", dosage: "2 capsules", frequency: "Nightly"),
        MockProduct(name: "Vitamin D3 + K2", subtitle: "Northfield · Vitamin", dosage: "1 softgel", frequency: "Daily"),
        MockProduct(name: "Omega-3 Fish Oil", subtitle: "Clearwater · Supplement", dosage: "2 softgels", frequency: "With meals"),
    ]

    var body: some View {
        DemoScreen(tab: .products, touch: touch) {
            ZStack(alignment: .topLeading) {
                productList

                if phase >= 2 {
                    MockProductDetail(reorderState: reorderState)
                        .transition(.move(edge: .trailing))
                }
            }
        } cover: {
            if phase == 5 || phase == 6 {
                Color.black.opacity(0.45)
                    .transition(.opacity)
                reorderAlert
                    .position(x: DemoMetrics.screenWidth / 2, y: 200)
                    .transition(.scale(scale: 1.1).combined(with: .opacity))
            }
        }
    }

    /// Title and subtitle (y 12–54), search field (y 60–84), then rows from y 94,
    /// 72 tall with 8 spacing (row centers 130, 210, 290).
    private var productList: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("My Products")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(LatticeTheme.primaryText)
                .frame(height: 28, alignment: .leading)
                .padding(.top, 12)
            Text("Your assigned products")
                .font(.system(size: 10))
                .foregroundStyle(LatticeTheme.secondaryText)
                .frame(height: 14, alignment: .leading)

            HStack(spacing: 5) {
                Image(systemName: "magnifyingglass")
                Text("Search by name or brand")
                Spacer(minLength: 0)
            }
            .font(.system(size: 10))
            .foregroundStyle(LatticeTheme.secondaryText)
            .padding(.horizontal, 8)
            .frame(height: 24)
            .background(LatticeTheme.inputBackground, in: .capsule)
            .padding(.top, 6)

            VStack(spacing: 8) {
                ForEach(products.indices, id: \.self) { index in
                    MockProductRow(product: products[index], isPressed: index == 1 && phase == 1)
                }
            }
            .padding(.top, 10)
        }
        .padding(.horizontal, 12)
    }

    /// Like the "Reorder requested" alert: 190 wide, 125 tall, with OK centered at y 245
    /// when the alert is centered at y 200.
    private var reorderAlert: some View {
        VStack(spacing: 0) {
            VStack(spacing: 6) {
                Text("Reorder requested")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(LatticeTheme.primaryText)
                Text("Your coach has been notified that you need more of this product.")
                    .font(.system(size: 10))
                    .foregroundStyle(LatticeTheme.secondaryText)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 14)
            .frame(height: 88)

            Rectangle().fill(LatticeTheme.border).frame(height: 1)

            Text("OK")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(LatticeTheme.accent)
                .frame(maxWidth: .infinity)
                .frame(height: 36)
                .background(phase == 6 ? LatticeTheme.border.opacity(0.6) : .clear)
        }
        .frame(width: 190)
        .background(LatticeTheme.inputBackground, in: .rect(cornerRadius: 16))
        .clipShape(.rect(cornerRadius: 16))
        .shadow(color: .black.opacity(0.5), radius: 16)
    }
}

/// Sample product for the demo.
private struct MockProduct {
    let name: LocalizedStringKey
    let subtitle: String
    let dosage: LocalizedStringKey
    let frequency: LocalizedStringKey
}

/// Like `ProductRowView`: name and status, "Brand · Category", dosage pill and frequency. 216 × 72.
private struct MockProductRow: View {
    let product: MockProduct
    var isPressed = false

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 6) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(product.name)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(LatticeTheme.primaryText)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        MockStatusPill()
                    }
                    Text(verbatim: product.subtitle)
                        .font(.system(size: 9.5))
                        .foregroundStyle(LatticeTheme.secondaryText)
                        .lineLimit(1)
                }
                HStack(spacing: 6) {
                    MockDosagePill(text: product.dosage)
                    Label(product.frequency, systemImage: "clock")
                        .font(.system(size: 9))
                        .foregroundStyle(LatticeTheme.secondaryText)
                        .lineLimit(1)
                }
            }
            Image(systemName: "chevron.right")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(LatticeTheme.secondaryText)
        }
        .padding(.horizontal, 10)
        .frame(height: 72)
        .background(LatticeTheme.cardBackground, in: .rect(cornerRadius: 14))
        .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(LatticeTheme.border) }
        .scaleEffect(isPressed ? 0.98 : 1)
        .opacity(isPressed ? 0.85 : 1)
    }
}

/// Like `ProductDetailView`: inline title with Reorder at the top right (centered at 196, 18),
/// the header, then the Assigned Usage and Instructions cards.
private struct MockProductDetail: View {
    let reorderState: ProductsDemo.ReorderState

    var body: some View {
        ZStack(alignment: .topLeading) {
            LatticeTheme.background

            VStack(alignment: .leading, spacing: 0) {
                // Navigation bar, y 6–30.
                HStack(spacing: 0) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(LatticeTheme.accent)
                        .frame(width: 40, alignment: .leading)
                    Text("Vitamin D3 + K2")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(LatticeTheme.primaryText)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity)
                    reorderButton
                        .frame(width: 64)
                }
                .frame(height: 24)
                .padding(.top, 6)

                // Header, y 42–104.
                Text("Vitamin D3 + K2")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(LatticeTheme.primaryText)
                    .frame(height: 22)
                    .padding(.top, 12)
                Text(verbatim: "Northfield")
                    .font(.system(size: 10))
                    .foregroundStyle(LatticeTheme.secondaryText)
                    .frame(height: 12)
                    .padding(.top, 4)
                HStack(spacing: 6) {
                    MockDosagePill(text: "1 softgel")
                    MockStatusPill()
                }
                .padding(.top, 6)

                MockDetailSection(title: "Assigned Usage", systemImage: "pills.fill") {
                    detailRow("Dosage", value: "1 softgel")
                    divider
                    detailRow("Frequency", value: "Daily")
                    divider
                    detailRow("Recommended time", value: "Morning, with food")
                }
                .padding(.top, 12)

                MockDetailSection(title: "Instructions", systemImage: "list.bullet.clipboard.fill") {
                    VStack(alignment: .leading, spacing: 6) {
                        MockLine(width: 170)
                        MockLine(width: 140)
                    }
                }
                .padding(.top, 10)
            }
            .padding(.horizontal, 12)
        }
        .frame(width: DemoMetrics.screenWidth, height: DemoMetrics.contentHeight)
    }

    /// Orange "Reorder" capsule, a spinner while sending, then a disabled "Requested".
    @ViewBuilder
    private var reorderButton: some View {
        switch reorderState {
        case .available:
            Text("Reorder")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(LatticeTheme.background)
                .padding(.horizontal, 10)
                .frame(height: 22)
                .background(LatticeTheme.newMessage, in: .capsule)
                .transition(.opacity)
        case .sending:
            ProgressView()
                .controlSize(.small)
                .tint(LatticeTheme.secondaryAccent)
                .transition(.opacity)
        case .requested:
            Text("Requested")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(LatticeTheme.background)
                .padding(.horizontal, 8)
                .frame(height: 22)
                .background(LatticeTheme.secondaryText, in: .capsule)
                .transition(.opacity)
        }
    }

    private var divider: some View {
        Rectangle().fill(LatticeTheme.border).frame(height: 1)
    }

    private func detailRow(_ label: LocalizedStringKey, value: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 9))
                .foregroundStyle(LatticeTheme.secondaryText)
            Text(value)
                .font(.system(size: 11))
                .foregroundStyle(LatticeTheme.primaryText)
        }
    }
}

/// Like `DetailSection`: a card with a `CardHeader`-style title and rows.
private struct MockDetailSection<Content: View>: View {
    let title: LocalizedStringKey
    let systemImage: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 7) {
                Image(systemName: systemImage)
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(LatticeTheme.secondaryAccent)
                    .frame(width: 20, height: 20)
                    .background(LatticeTheme.accent.opacity(0.18), in: .circle)
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(LatticeTheme.primaryText)
            }
            content
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LatticeTheme.cardBackground, in: .rect(cornerRadius: 16))
        .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(LatticeTheme.border) }
    }
}

/// Like `DosagePill`.
private struct MockDosagePill: View {
    let text: LocalizedStringKey

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "pills")
                .imageScale(.small)
            Text(text)
                .lineLimit(1)
        }
        .font(.system(size: 9, weight: .semibold))
        .foregroundStyle(LatticeTheme.secondaryAccent)
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(LatticeTheme.accent.opacity(0.16), in: .capsule)
        .overlay { Capsule().strokeBorder(LatticeTheme.accent.opacity(0.35)) }
    }
}

/// Like `StatusPill` for an active product.
private struct MockStatusPill: View {
    var body: some View {
        Text("Active")
            .font(.system(size: 8, weight: .semibold))
            .foregroundStyle(LatticeTheme.secondaryAccent)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(LatticeTheme.accent.opacity(0.18), in: .capsule)
    }
}

#Preview("List – tap") { ProductsDemo(phase: 1).padding().background(LatticeTheme.background) }
#Preview("Detail – reorder") { ProductsDemo(phase: 3).padding().background(LatticeTheme.background) }
#Preview("Alert – OK") { ProductsDemo(phase: 6).padding().background(LatticeTheme.background) }
#Preview("Requested") { ProductsDemo(phase: 7).padding().background(LatticeTheme.background) }
