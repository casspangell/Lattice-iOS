import Foundation
import Observation
import OSLog

/// Loads, filters and searches the signed-in client's products for the Products tab.
@MainActor
@Observable
final class ProductsViewModel {
    enum LoadState: Equatable {
        case loading
        case loaded
        case failed(ProductServiceError)
    }

    private(set) var state: LoadState {
        didSet {
            guard state != oldValue else { return }
            logger.info("State: \(String(describing: oldValue), privacy: .public) → \(String(describing: self.state), privacy: .public)")
        }
    }
    /// Every product visible to the client, sorted by name.
    private(set) var products: [Product]
    /// Set when a pull-to-refresh fails while products are already on screen.
    private(set) var refreshError: ProductServiceError?
    var searchText = ""
    /// Changing this restarts the live listener; the view keys its `.task` on it.
    private(set) var listenerGeneration = 0

    @ObservationIgnored private var isListening = false
    @ObservationIgnored private let logger = ProductService.logger
    @ObservationIgnored private let profile: ClientProfile?
    @ObservationIgnored private let service: ProductService?

    init(profile: ClientProfile, service: ProductService = ProductService()) {
        self.profile = profile
        self.service = service
        state = .loading
        products = []
    }

    /// For previews: fixed data, no Firestore.
    init(previewProducts: [Product], state: LoadState = .loaded) {
        profile = nil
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

    // MARK: - Reorder

    /// Marks the product as needing a reorder in Firestore. The live listener then delivers
    /// the updated product, which disables the button.
    func requestReorder(for productID: Product.ID) async throws(ProductServiceError) {
        guard let service, let profile else { return }
        try await service.requestReorder(productID: productID, for: profile)
    }

    /// Withdraws a pending reorder request. The live listener re-enables the Reorder button.
    func cancelReorder(for productID: Product.ID) async throws(ProductServiceError) {
        guard let service, let profile else { return }
        try await service.cancelReorder(productID: productID, for: profile)
    }

    // MARK: - Loading

    /// Listens for live changes until the calling task is cancelled (the view disappears).
    func listen() async {
        guard let service, let profile else { return }
        logger.info("listen() started (generation \(self.listenerGeneration, privacy: .public))")
        isListening = true
        defer {
            isListening = false
            logger.info("listen() ended")
        }

        do {
            for try await latest in service.products(for: profile) {
                products = Self.prepare(latest)
                state = .loaded
                refreshError = nil
            }
        } catch {
            guard !Task.isCancelled else { return }
            let failure = error as? ProductServiceError ?? .failed
            logger.error("Listener ended with \(String(describing: failure), privacy: .public); \(self.products.count, privacy: .public) product(s) on screen")
            if products.isEmpty {
                state = .failed(failure)
            } else {
                // Keep what's on screen; the next refresh will retry.
                refreshError = failure
            }
        }
    }

    /// Re-attempts loading after a failure, restarting the live listener.
    func retry() {
        logger.info("Retry requested")
        state = .loading
        refreshError = nil
        listenerGeneration += 1
    }

    /// Pull-to-refresh: re-reads from the server.
    func refresh() async {
        guard let service, let profile else { return }
        logger.info("Pull-to-refresh started")
        do {
            products = Self.prepare(try await service.fetchProducts(for: profile))
            state = .loaded
            refreshError = nil
            // A listener that failed earlier has stopped; start a new one for live updates.
            if !isListening {
                logger.info("Restarting stopped listener after successful refresh")
                listenerGeneration += 1
            }
        } catch {
            logger.error("Pull-to-refresh failed: \(String(describing: error), privacy: .public)")
            if products.isEmpty {
                state = .failed(error)
            } else {
                refreshError = error
            }
        }
    }

    /// Hides products that aren't currently assigned and sorts the rest alphabetically.
    private static func prepare(_ products: [Product]) -> [Product] {
        let visible = products.filter(\.isVisibleToClient)

        let hidden = products.filter { !$0.isVisibleToClient }
        if !hidden.isEmpty {
            let byStatus = Dictionary(grouping: hidden, by: { $0.status ?? "nil" })
                .map { "\($0.key)=\($0.value.count)" }
                .sorted()
                .joined(separator: ", ")
            ProductService.logger.info("Hid \(hidden.count, privacy: .public) non-active product(s): \(byStatus, privacy: .public)")
        }
        let missingDosage = visible.filter { $0.dosage == nil }.map(\.id)
        if !missingDosage.isEmpty {
            ProductService.logger.debug("No assigned dosage on: \(missingDosage.joined(separator: ", "), privacy: .public)")
        }
        ProductService.logger.info("Showing \(visible.count, privacy: .public) of \(products.count, privacy: .public) product(s)")

        return visible.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}
