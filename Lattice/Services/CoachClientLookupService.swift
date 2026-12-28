import Foundation
import FirebaseFirestore
import OSLog

/// A coach's client record that matches the registering client's email.
struct CoachClientMatch: Equatable, Sendable {
    let coachId: String
    let clientId: String
    let firstName: String
    let lastName: String
    let email: String
    let phone: String?
    let status: ClientStatus
}

enum ClientLookupError: LocalizedError, Equatable {
    /// No coach has a client record with this email.
    case notFound
    /// The lookup couldn't run (offline, or rules/indexes not deployed).
    case unavailable

    var errorDescription: String? {
        switch self {
        case .notFound:
            "We couldn't find a client with this email address. Use the email your coach has on file for you, or ask your coach to add you in Lattice."
        case .unavailable:
            "We couldn't check your email right now. Check your connection and try again."
        }
    }
}

/// Looks up the client records coaches create in the web portal at
/// `coaches/{coachId}/clients/{clientId}`, matching on the record's `email` field.
struct CoachClientLookupService {
    private var db: Firestore { Firestore.firestore() }
    private let logger = Logger(subsystem: "Lattice", category: "Registration")

    /// Must be called while signed in as the registering client: security rules only allow a
    /// client to query records whose `email` equals the email on their own login.
    func findClient(email: String) async throws(ClientLookupError) -> CoachClientMatch {
        // Compare emails case-insensitively: search with the lowercased address. Firebase Auth
        // also stores login emails in lowercase, which the security rules compare against.
        let email = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !email.isEmpty else { throw .notFound }

        logger.info("Searching coaches' clients for \(email, privacy: .private)")
        let snapshot: QuerySnapshot
        do {
            snapshot = try await db.collectionGroup("clients")
                .whereField("email", isEqualTo: email)
                .getDocuments()
        } catch {
            // permission-denied (7) usually means the rules aren't deployed; failed-precondition
            // (9) means the collection-group index on `email` is missing.
            let nsError = error as NSError
            logger.error("Client lookup failed: domain=\(nsError.domain, privacy: .public) code=\(nsError.code, privacy: .public) \(nsError.localizedDescription, privacy: .public)")
            throw .unavailable
        }
        logger.info("Client lookup returned \(snapshot.documents.count, privacy: .public) document(s)")

        // The "clients" collection group also contains `users/{uid}/clients` and the top-level
        // `clients/{uid}` registry, so keep only records stored under `coaches/{coachId}`.
        for document in snapshot.documents {
            guard let coach = document.reference.parent.parent,
                  coach.parent.collectionID == "coaches"
            else {
                logger.debug("Skipping non-coach record at \(document.reference.path, privacy: .public)")
                continue
            }

            logger.info("Matched client record at \(document.reference.path, privacy: .public)")
            let data = document.data()
            let phone = (data["phone"] as? String).flatMap { $0.isEmpty ? nil : $0 }
            return CoachClientMatch(
                coachId: data["coachId"] as? String ?? coach.documentID,
                clientId: data["clientId"] as? String ?? document.documentID,
                firstName: data["firstName"] as? String ?? "",
                lastName: data["lastName"] as? String ?? "",
                email: data["email"] as? String ?? email,
                phone: phone,
                status: (data["status"] as? String).flatMap(ClientStatus.init(rawValue:)) ?? .active
            )
        }

        logger.notice("No coach client record matches this email")
        throw .notFound
    }
}
