import Foundation
import Observation

/// Loads, filters and searches the signed-in client's products for the Products tab.
@MainActor
@Observable
final class ProductsViewModel {
    enum LoadState: Equatable {
        case loading
        case loaded
        case failed(ProductServiceError)
    }

    private(set) var state: LoadState
    /// Every product visible to the client, sorted by name.
    private(set) var products: [Product]
    /// Set when a pull-to-refresh fails while products are already on screen.
    private(set) var refreshError: ProductServiceError?
    var searchText = ""

    @ObservationIgnored private let uid: String
    @ObservationIgnored private let service: ProductService?

    init(uid: String, service: ProductService = ProductService()) {
        self.uid = uid
        self.service = service
        state = .loading
        products = []
    }

    /// For previews: fixed data, no Firestore.
    init(previewProducts: [Product], state: LoadState = .loaded) {
        uid = ""
        service = nil
        self.state = state
        products = Self.prepare(previewProducts)
    }

    /// Products matching the search text by name or brand.
    var filteredProducts: [Product] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return products }
        return products.filter {
            $0.name.localizedStandardContains(query) || ($0.brand?.localizedStandardContains(query) ?? false)
        }
    }

    func product(withID id: Product.ID) -> Product? {
        products.first { $0.id == id }
    }

    // MARK: - Loading

    /// Listens for live changes until the calling task is cancelled (the view disappears).
    func listen() async {
        guard let service else { return }
        if case .failed = state { state = .loading }

        do {
            for try await latest in service.products(for: uid) {
                products = Self.prepare(latest)
                state = .loaded
                refreshError = nil
            }
        } catch {
            guard !Task.isCancelled else { return }
            let failure = error as? ProductServiceError ?? .failed
            if products.isEmpty {
                state = .failed(failure)
            } else {
                // Keep what's on screen; the next refresh will retry.
                refreshError = failure
            }
        }
    }

    /// Pull-to-refresh: re-reads from the server.
    func refresh() async {
        guard let service else { return }
        do {
            products = Self.prepare(try await service.fetchProducts(for: uid))
            state = .loaded
            refreshError = nil
        } catch {
            if products.isEmpty {
                state = .failed(error)
            } else {
                refreshError = error
            }
        }
    }

    /// Hides products that aren't currently assigned and sorts the rest alphabetically.
    private static func prepare(_ products: [Product]) -> [Product] {
        products
            .filter(\.isVisibleToClient)
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}
