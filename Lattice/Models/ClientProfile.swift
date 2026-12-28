import Foundation

/// The UID-based association created by the web portal's `redeemClientInvite` Cloud Function.
///
/// Stored at `clientLinks/{clientUid}`. The document ID *is* the client's Firebase Auth UID,
/// and it points at the coach's workspace (`ownerUid`) and the client record (`clientId`),
/// which is generally not the same as the UID. Only the Cloud Function can write this document.
struct ClientLink: Equatable, Sendable {
    let clientUid: String
    let ownerUid: String
    let clientId: String
    let conversationId: String

    /// Returns `nil` when the document is missing required fields.
    init?(clientUid: String, data: [String: Any]) {
        guard
            let ownerUid = data["ownerUid"] as? String, !ownerUid.isEmpty,
            let clientId = data["clientId"] as? String, !clientId.isEmpty
        else { return nil }

        self.clientUid = clientUid
        self.ownerUid = ownerUid
        self.clientId = clientId
        // The web portal uses the client ID as the conversation ID.
        let conversationId = data["conversationId"] as? String ?? ""
        self.conversationId = conversationId.isEmpty ? clientId : conversationId
    }
}

enum ClientStatus: String, Sendable {
    case active, inactive, archived
}

/// The signed-in client's profile, assembled from the web portal's Firestore records.
struct ClientProfile: Equatable, Sendable {
    let uid: String
    let ownerUid: String
    let clientId: String
    let firstName: String
    let lastName: String
    let email: String
    let phone: String?
    let status: ClientStatus
    /// The coach's display name from `coaches/{ownerUid}`, when it could be read.
    var coachName: String? = nil

    var fullName: String {
        let name = "\(firstName) \(lastName)".trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? email : name
    }
}

extension ClientProfile {
    /// Builds a profile from the coach's client record that matched the signed-in user's email
    /// (`coaches/{coachId}/clients/{clientId}`).
    init(uid: String, match: CoachClientMatch) {
        self.init(
            uid: uid,
            ownerUid: match.coachId,
            clientId: match.clientId,
            firstName: match.firstName,
            lastName: match.lastName,
            email: match.email,
            phone: match.phone,
            status: match.status
        )
    }

    /// Builds a profile from a `users/{ownerUid}/clients/{clientId}` document.
    ///
    /// Returns `nil` unless the record's `clientUid` matches the signed-in UID, so a record
    /// that belongs to someone else is never shown.
    init?(link: ClientLink, clientData data: [String: Any], authEmail: String?) {
        guard (data["clientUid"] as? String) == link.clientUid else { return nil }

        let email = (data["email"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        let phone = (data["phone"] as? String).flatMap { $0.isEmpty ? nil : $0 }

        self.init(
            uid: link.clientUid,
            ownerUid: link.ownerUid,
            clientId: link.clientId,
            firstName: data["firstName"] as? String ?? "",
            lastName: data["lastName"] as? String ?? "",
            email: email ?? authEmail ?? "",
            phone: phone,
            status: (data["status"] as? String).flatMap(ClientStatus.init(rawValue:)) ?? .active
        )
    }

    /// Builds a profile from the client-readable `users/{ownerUid}/conversations/{conversationId}`
    /// document, which carries the client's display name.
    init?(link: ClientLink, conversationData data: [String: Any], authEmail: String?) {
        guard (data["clientUid"] as? String) == link.clientUid else { return nil }

        let clientName = (data["clientName"] as? String ?? "").trimmingCharacters(in: .whitespaces)
        // `clientName` is "First Last"; split on the first space for display purposes.
        let parts = clientName.split(separator: " ", maxSplits: 1).map(String.init)

        self.init(
            uid: link.clientUid,
            ownerUid: link.ownerUid,
            clientId: link.clientId,
            firstName: parts.first ?? "",
            lastName: parts.count > 1 ? parts[1] : "",
            email: authEmail ?? "",
            phone: nil,
            status: .active
        )
    }
}
