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

/// Reads the signed-in client's assigned products.
///
/// The web portal stores a client's products as assignment documents in the coach's workspace:
/// `users/{ownerUid}/assignments`, one per assigned product, each tagged with the client's
/// `clientId` (see the web app's `createAssignment` and the client detail page). This queries that
/// collection filtered to `clientId == profile.clientId`.
///
/// `ownerUid` and `clientId` come from the signed-in client's profile, which is resolved from
/// `clientLinks/{authUid}`, and the profile's UID must match the live Firebase Auth session.
/// Firestore's rules must also allow the read; see `ProductServiceError.permissionDenied`.
nonisolated struct ProductService: Sendable {
    /// Filter the Xcode console (or Console.app) by category "Products" to follow loading.
    static let logger = Logger(subsystem: "Lattice", category: "Products")
    private var logger: Logger { Self.logger }

    /// The client's assignments in their coach's workspace. Throws if the profile doesn't belong
    /// to the current Firebase user (e.g. the session changed while the screen was open), or
    /// isn't linked to a coach's client record.
    private func assignments(for profile: ClientProfile) throws(ProductServiceError) -> CollectionReference {
        guard let uid = Auth.auth().currentUser?.uid else {
            logger.error("No Firebase Auth user; can't read products (profile uid=\(profile.uid, privacy: .private))")
            throw .notSignedIn
        }
        guard uid == profile.uid else {
            logger.error("Auth uid=\(uid, privacy: .private) doesn't match profile uid=\(profile.uid, privacy: .private); refusing to read")
            throw .notSignedIn
        }
        guard !profile.ownerUid.isEmpty, !profile.clientId.isEmpty else {
            logger.error("Profile has no coach (ownerUid) or clientId; can't locate assignments")
            throw .permissionDenied
        }

        return Firestore.firestore()
            .collection("users").document(profile.ownerUid)
            .collection("assignments")
    }

    private func query(for profile: ClientProfile) throws(ProductServiceError) -> Query {
        let collection = try assignments(for: profile)
        logger.debug("""
            Products query: \(collection.path, privacy: .private) where clientId == \(profile.clientId, privacy: .private)
            """)
        // The `clientId` filter is required: it limits results to this client, and Firestore
        // rules can only allow a client query that is constrained to their own records.
        return collection.whereField("clientId", isEqualTo: profile.clientId)
    }

    /// Live updates of the client's products, as delivered by a Firestore snapshot listener.
    ///
    /// The stream finishes with an error if the listener fails; cancelling the consuming task
    /// removes the listener.
    func products(for profile: ClientProfile) -> AsyncThrowingStream<[Product], Error> {
        AsyncThrowingStream { continuation in
            let reference: Query
            do {
                reference = try query(for: profile)
            } catch {
                continuation.finish(throwing: error)
                return
            }

            logger.info("Listener starting")
            let registration = reference.addSnapshotListener { snapshot, error in
                if let error {
                    Self.logError("Listener failed", error)
                    continuation.finish(throwing: ProductServiceError(error))
                    return
                }
                guard let snapshot else {
                    Self.logger.warning("Listener fired with neither a snapshot nor an error")
                    return
                }

                Self.logSnapshot("Listener", snapshot)

                // An empty result served only from the local cache (e.g. first launch while
                // offline) isn't trustworthy; wait for the server rather than flashing the empty
                // state.
                if snapshot.isEmpty && snapshot.metadata.isFromCache {
                    Self.logger.debug("Ignoring empty cache-only snapshot; waiting for the server")
                    return
                }

                continuation.yield(Self.map(snapshot.documents))
            }

            continuation.onTermination = { reason in
                Self.logger.info("Listener stopped (\(String(describing: reason), privacy: .public))")
                registration.remove()
            }
        }
    }

    /// One-off read straight from the server, used by pull-to-refresh.
    func fetchProducts(for profile: ClientProfile) async throws(ProductServiceError) -> [Product] {
        let reference = try query(for: profile)
        let started = ContinuousClock.now
        do {
            let snapshot = try await reference.getDocuments(source: .server)
            logger.info("Server fetch finished in \(started.duration(to: .now), privacy: .public)")
            Self.logSnapshot("Fetch", snapshot)
            return Self.map(snapshot.documents)
        } catch {
            Self.logError("Server fetch failed", error)
            throw ProductServiceError(error)
        }
    }

    /// Flags one of the client's assignments as needing a reorder, so the coach can see it.
    ///
    /// Firestore's rules only let the assigned client change `reorderRequested` and
    /// `reorderRequestedAt`; every other field stays coach-only.
    func requestReorder(productID: Product.ID, for profile: ClientProfile) async throws(ProductServiceError) {
        let document = try assignments(for: profile).document(productID)
        do {
            try await document.updateData([
                "reorderRequested": true,
                "reorderRequestedAt": FieldValue.serverTimestamp(),
            ])
            logger.info("Reorder requested for doc \(productID, privacy: .public)")
        } catch {
            Self.logError("Reorder request failed", error, isWrite: true)
            throw ProductServiceError(error)
        }
    }

    /// Withdraws a pending reorder request: clears the flag and removes its timestamp.
    func cancelReorder(productID: Product.ID, for profile: ClientProfile) async throws(ProductServiceError) {
        let document = try assignments(for: profile).document(productID)
        do {
            try await document.updateData([
                "reorderRequested": false,
                "reorderRequestedAt": FieldValue.delete(),
            ])
            logger.info("Reorder cancelled for doc \(productID, privacy: .public)")
        } catch {
            Self.logError("Reorder cancel failed", error, isWrite: true)
            throw ProductServiceError(error)
        }
    }

    private static func map(_ documents: [QueryDocumentSnapshot]) -> [Product] {
        let products = documents.compactMap { document -> Product? in
            let data = document.data()
            logDocument(document.documentID, data)
            guard let product = Product(id: document.documentID, data: data) else {
                logger.warning("Skipped doc \(document.documentID, privacy: .public): no name in name/productName/productSnapshot.name")
                return nil
            }
            return product
        }
        logger.info("Mapped \(products.count, privacy: .public) of \(documents.count, privacy: .public) document(s)")
        return products
    }

    // MARK: - Debug logging

    private static func logSnapshot(_ source: StaticString, _ snapshot: QuerySnapshot) {
        let changes = snapshot.documentChanges
        let added = changes.count { $0.type == .added }
        let modified = changes.count { $0.type == .modified }
        let removed = changes.count { $0.type == .removed }
        logger.info("""
            \(source, privacy: .public) snapshot: \(snapshot.count, privacy: .public) doc(s), \
            fromCache=\(snapshot.metadata.isFromCache, privacy: .public), \
            pendingWrites=\(snapshot.metadata.hasPendingWrites, privacy: .public), \
            changes +\(added, privacy: .public) ~\(modified, privacy: .public) -\(removed, privacy: .public)
            """)
    }

    /// Describes one document's shape: its keys and value types (public) and the fields that
    /// decide what's shown (private, visible in Xcode while the debugger is attached).
    private static func logDocument(_ id: String, _ data: [String: Any]) {
        let shape: String
        if data["productSnapshot"] != nil || data["clientId"] != nil {
            shape = "assignment"
        } else if data["defaultDosage"] != nil || data["selectedFields"] != nil {
            shape = "catalog"
        } else {
            shape = "unknown"
        }

        let keys = data.keys.sorted().map { "\($0):\(typeName(data[$0]))" }.joined(separator: ", ")
        let snapshotKeys = (data["productSnapshot"] as? [String: Any])?.keys.sorted().joined(separator: ", ") ?? "-"
        let fieldValueKeys = (data["fieldValues"] as? [String: Any])?.keys.sorted().joined(separator: ", ") ?? "-"

        logger.debug("Doc \(id, privacy: .public) shape=\(shape, privacy: .public) keys=[\(keys, privacy: .public)]")
        logger.debug("Doc \(id, privacy: .public) productSnapshot=[\(snapshotKeys, privacy: .public)] fieldValues=[\(fieldValueKeys, privacy: .public)]")

        let status = Product.text(data["status"]) ?? "nil"
        let dosage = Product.text(data["dosage"]) ?? "nil"
        let defaultDosage = Product.text(data["defaultDosage"]) ?? "nil"
        logger.debug("""
            Doc \(id, privacy: .public) status=\(status, privacy: .public) \
            dosage=\(dosage, privacy: .private) defaultDosage(ignored)=\(defaultDosage, privacy: .private)
            """)
    }

    private static func typeName(_ value: Any?) -> String {
        switch value {
        case nil, is NSNull: "null"
        case is String: "string"
        case let number as NSNumber where CFGetTypeID(number) == CFBooleanGetTypeID(): "bool"
        case is NSNumber: "number"
        case is Timestamp: "timestamp"
        case is [String: Any]: "map"
        case is [Any]: "array"
        case is DocumentReference: "reference"
        default: String(describing: type(of: value!))
        }
    }

    private static func logError(_ message: StaticString, _ error: Error, isWrite: Bool = false) {
        let nsError = error as NSError
        let code = nsError.domain == FirestoreErrorDomain
            ? FirestoreErrorCode.Code(rawValue: nsError.code).map { String(describing: $0) } ?? "\(nsError.code)"
            : "\(nsError.code)"
        logger.error("""
            \(message, privacy: .public): domain=\(nsError.domain, privacy: .public) \
            code=\(code, privacy: .public) \(nsError.localizedDescription, privacy: .public)
            """)
        if nsError.domain == FirestoreErrorDomain, nsError.code == FirestoreErrorCode.permissionDenied.rawValue {
            if isWrite {
                logger.error("Permission denied: the deployed rules must let the assigned client update only reorderRequested/reorderRequestedAt on users/{ownerUid}/assignments/{id}")
            } else {
                logger.error("Permission denied: the deployed rules must let a linked client read users/{ownerUid}/assignments where clientId matches clientLinks/{uid}.clientId")
            }
        }
    }
}
