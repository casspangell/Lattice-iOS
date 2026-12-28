import SwiftUI

/// The Products tab: the signed-in client's assigned products, with search, pull-to-refresh and
/// live updates, opening into a read-only detail screen.
struct ProductsView: View {
    @Environment(DashboardStore.self) private var dashboard

    var body: some View {
        // The profile locates the client's assignments in their coach's workspace;
        // `ProductService` also checks its UID against the live Firebase Auth session.
        ProductListScreen(viewModel: ProductsViewModel(profile: dashboard.profile))
            .id(ProfileKey(profile: dashboard.profile))
    }
}

/// Restarts the product list only when the profile points at different data, not when
/// unrelated profile fields (e.g. the name) are refreshed.
private struct ProfileKey: Hashable {
    let uid: String
    let ownerUid: String
    let clientId: String

    init(profile: ClientProfile) {
        uid = profile.uid
        ownerUid = profile.ownerUid
        clientId = profile.clientId
    }
}

/// Navigation value for opening a product's details.
private struct ProductRoute: Hashable {
    let id: Product.ID
}

struct ProductListScreen: View {
    @State private var viewModel: ProductsViewModel

    init(viewModel: @autoclosure () -> ProductsViewModel) {
        _viewModel = State(wrappedValue: viewModel())
    }

    var body: some View {
        NavigationStack {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(LatticeTheme.background.ignoresSafeArea())
                .navigationTitle("My Products")
                .navigationSubtitle("Your assigned products")
                .searchable(
                    text: $viewModel.searchText,
                    placement: .navigationBarDrawer(displayMode: .always),
                    prompt: "Search by name or brand"
                )
                .navigationDestination(for: ProductRoute.self) { route in
                    ProductDetailView(productID: route.id, viewModel: viewModel)
                }
                .animation(.easeInOut(duration: 0.25), value: viewModel.state)
        }
        .task(id: viewModel.listenerGeneration) { await viewModel.listen() }
    }

    @ViewBuilder
    private var content: some View {
        switch viewModel.state {
        case .loading:
            ProgressView("Loading products…")
                .tint(LatticeTheme.secondaryAccent)
                .foregroundStyle(LatticeTheme.secondaryText)
                .transition(.opacity)

        case .failed(let error):
            ContentUnavailableView {
                Label("Couldn't load products", systemImage: "exclamationmark.triangle")
            } description: {
                Text(error.localizedDescription)
            } actions: {
                Button { viewModel.retry() } label: {
                    Text("Try Again").foregroundStyle(LatticeTheme.primaryText)
                }
                .buttonStyle(.borderedProminent)
                .tint(LatticeTheme.accent)
            }
            .foregroundStyle(LatticeTheme.secondaryText)
            .transition(.opacity)

        case .loaded:
            list
                .transition(.opacity)
        }
    }

    private var list: some View {
        let products = viewModel.filteredProducts

        return ScrollView {
            LazyVStack(spacing: 10) {
                if let error = viewModel.refreshError {
                    LatticeErrorMessage(message: error.localizedDescription)
                        .padding(.horizontal, 4)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }

                ForEach(products) { product in
                    NavigationLink(value: ProductRoute(id: product.id)) {
                        ProductRowView(product: product)
                    }
                    .buttonStyle(CardButtonStyle())
                    .accessibilityHint("Shows product details")
                    .transition(.opacity.combined(with: .scale(scale: 0.98)))
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .frame(maxWidth: 600)
            .frame(maxWidth: .infinity)
            .animation(.easeInOut(duration: 0.25), value: products.map(\.id))
            .animation(.easeInOut(duration: 0.25), value: viewModel.refreshError)
        }
        .refreshable { await viewModel.refresh() }
        .overlay {
            if viewModel.products.isEmpty {
                ContentUnavailableView(
                    "No products yet",
                    systemImage: "shippingbox",
                    description: Text("Products your coach assigns to you will appear here.")
                )
                .foregroundStyle(LatticeTheme.secondaryText)
            } else if products.isEmpty {
                ContentUnavailableView.search(text: viewModel.searchText)
                    .foregroundStyle(LatticeTheme.secondaryText)
            }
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

#Preview("Products") {
    ProductListScreen(viewModel: ProductsViewModel(previewProducts: Product.previews))
        .preferredColorScheme(.dark)
}

#Preview("Empty") {
    ProductListScreen(viewModel: ProductsViewModel(previewProducts: []))
        .preferredColorScheme(.dark)
}

#Preview("Error") {
    ProductListScreen(viewModel: ProductsViewModel(previewProducts: [], state: .failed(.failed)))
        .preferredColorScheme(.dark)
}
