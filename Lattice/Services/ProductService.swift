import Foundation
import FirebaseAuth
import FirebaseFirestore
import OSLog

/// Why the client's products couldn't be read.
enum ProductServiceError: LocalizedError, Equatable {
    /// No signed-in Firebase user, or it doesn't match the client being shown.
    case notSignedIn
    /// Firestore's security rules rejected the read.
    case permissionDenied
    /// Anything else, e.g. offline. Retrying may help.
    case failed

    var errorDescription: String? {
        switch self {
        case .notSignedIn: String(localized: "Your session has ended. Sign in again to see your products.")
        case .permissionDenied: String(localized: "Your products aren't available to your account yet. Contact your coach if this continues.")
        case .failed: String(localized: "Your products couldn't be loaded. Check your connection and try again.")
        }
    }

    init(_ error: Error) {
        let nsError = error as NSError
        if nsError.domain == FirestoreErrorDomain,
           FirestoreErrorCode.Code(rawValue: nsError.code) == .permissionDenied {
            self = .permissionDenied
        } else {
            self = .failed
        }
    }
}

/// Reads the signed-in client's assigned products from `users/{uid}/products`.
///
/// The path is always built from the UID of the current Firebase Auth session, never from a
/// caller-supplied value, so the app can't be pointed at another user's products. Firestore's
/// rules enforce the same thing server-side (`match /users/{uid}/products/{productId}` only allows
/// reads when `request.auth.uid == uid`).
struct ProductService: Sendable {
    private static let logger = Logger(subsystem: "Lattice", category: "Products")

    /// The signed-in user's products collection. Throws if `expectedUid` isn't the current user,
    /// e.g. because the session changed while the screen was open.
    private func collection(expectedUid: String) throws(ProductServiceError) -> CollectionReference {
        guard let uid = Auth.auth().currentUser?.uid, uid == expectedUid else { throw .notSignedIn }
        return Firestore.firestore().collection("users").document(uid).collection("products")
    }

    /// Live updates of the client's products, as delivered by a Firestore snapshot listener.
    ///
    /// The stream finishes with an error if the listener fails; cancelling the consuming task
    /// removes the listener.
    func products(for uid: String) -> AsyncThrowingStream<[Product], Error> {
        AsyncThrowingStream { continuation in
            let reference: CollectionReference
            do {
                reference = try collection(expectedUid: uid)
            } catch {
                continuation.finish(throwing: error)
                return
            }

            let registration = reference.addSnapshotListener { snapshot, error in
                if let error {
                    Self.logger.error("Products listener failed: \(String(describing: error), privacy: .public)")
                    continuation.finish(throwing: ProductServiceError(error))
                    return
                }
                guard let snapshot else { return }

                // An empty result served only from the local cache (e.g. first launch while
                // offline) isn't trustworthy; wait for the server rather than flashing the empty
                // state.
                if snapshot.isEmpty && snapshot.metadata.isFromCache { return }

                continuation.yield(Self.map(snapshot.documents))
            }

            continuation.onTermination = { _ in registration.remove() }
        }
    }

    /// One-off read straight from the server, used by pull-to-refresh.
    func fetchProducts(for uid: String) async throws(ProductServiceError) -> [Product] {
        let reference = try collection(expectedUid: uid)
        do {
            let snapshot = try await reference.getDocuments(source: .server)
            return Self.map(snapshot.documents)
        } catch {
            Self.logger.error("Products fetch failed: \(String(describing: error), privacy: .public)")
            throw ProductServiceError(error)
        }
    }

    private static func map(_ documents: [QueryDocumentSnapshot]) -> [Product] {
        documents.compactMap { Product(id: $0.documentID, data: $0.data()) }
    }
}
