import Foundation
import FirebaseFirestore
import OSLog

/// Records every client who registers in the app in the top-level `clients` collection.
///
/// Each document is keyed by the client's Firebase Auth UID (`clients/{uid}`) and stores the
/// email they registered with, so client accounts can later be matched to the records coaches
/// create in the web portal.
struct ClientRegistryService {
    private var db: Firestore { Firestore.firestore() }
    private let logger = Logger(subsystem: "Lattice", category: "ClientRegistry")

    /// Creates `clients/{uid}` if it doesn't exist yet. Failures are logged rather than thrown so
    /// a Firestore problem never blocks sign-up or sign-in; the next sign-in retries.
    func ensureRecord(for user: AuthUser) async {
        let reference = db.collection("clients").document(user.uid)

        do {
            if try await reference.getDocument().exists { return }

            let now = FieldValue.serverTimestamp()
            try await reference.setData([
                "uid": user.uid,
                "email": user.email ?? "",
                "createdAt": now,
                "updatedAt": now,
            ])
        } catch {
            logger.error("Couldn't save client record: \(error.localizedDescription, privacy: .public)")
        }
    }
}
