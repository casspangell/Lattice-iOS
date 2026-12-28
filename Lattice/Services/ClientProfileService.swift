import Foundation
import FirebaseFirestore

enum ClientProfileError: LocalizedError, Equatable {
    /// The Firebase account has no client record linked to its UID.
    case notLinked
    /// The linked client record has been archived by the coach.
    case inactive
    /// Firestore couldn't be reached or returned an unexpected error.
    case unavailable

    var errorDescription: String? {
        switch self {
        case .notLinked:
            "We couldn't find a client with this email address. Use the email your coach has on file for you, or ask your coach to add you in Lattice."
        case .inactive:
            "This client profile is no longer active. Contact your coach if you need access."
        case .unavailable:
            "We couldn't load your profile. Check your connection and try again."
        }
    }
}

/// Resolves the signed-in client's profile from the web portal's Firestore data.
///
/// Lookup is read-only. If `clientLinks/{uid}` is missing, the profile comes from the coach's
/// client record at `coaches/{coachId}/clients` whose `email` matches the login email.
/// Otherwise it is UID-based:
/// 1. `clientLinks/{uid}` maps the Auth UID to `ownerUid` + `clientId`. This document is only
///    written by the `redeemClientInvite` Cloud Function, so it can't be forged by a client.
/// 2. `users/{ownerUid}/clients/{clientId}` is the full client record. Current security rules
///    restrict it to the coach, so a permission error here is expected and tolerated.
/// 3. `users/{ownerUid}/conversations/{conversationId}` is readable by the linked client and
///    provides `clientName` when the client record itself isn't readable.
///
/// Both records must carry `clientUid == uid`; anything else is treated as not linked.
/// This service never creates or modifies client records.
struct ClientProfileService {
    private var db: Firestore { Firestore.firestore() }
    private let clientLookup = CoachClientLookupService()

    func fetchProfile(for user: AuthUser) async throws(ClientProfileError) -> ClientProfile {
        var profile = try await fetchClientProfile(for: user)
        profile.coachName = await fetchCoachName(coachId: profile.ownerUid)
        return profile
    }

    /// Reads the coach's name from `coaches/{coachId}`. Returns `nil` if it can't be read, so a
    /// missing name never blocks sign-in.
    private func fetchCoachName(coachId: String) async -> String? {
        guard !coachId.isEmpty,
              let data = try? await readIfPermitted(db.collection("coaches").document(coachId))
        else { return nil }

        let first = (data["firstName"] as? String ?? "").trimmingCharacters(in: .whitespaces)
        let last = (data["lastName"] as? String ?? "").trimmingCharacters(in: .whitespaces)
        let name = "\(first) \(last)".trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? nil : name
    }

    private func fetchClientProfile(for user: AuthUser) async throws(ClientProfileError) -> ClientProfile {
        let linkReference = db.collection("clientLinks").document(user.uid)
        guard
            let linkData = try await readIfPermitted(linkReference),
            let link = ClientLink(clientUid: user.uid, data: linkData)
        else {
            // No UID link: use the coach's client record that matches the login email.
            return try await profileFromEmailMatch(for: user)
        }

        let workspace = db.collection("users").document(link.ownerUid)

        // Prefer the full client record when security rules permit the client to read it.
        if let clientData = try await readIfPermitted(workspace.collection("clients").document(link.clientId)),
           let profile = ClientProfile(link: link, clientData: clientData, authEmail: user.email) {
            guard profile.status != .archived else { throw .inactive }
            return profile
        }

        if let conversationData = try await readIfPermitted(
            workspace.collection("conversations").document(link.conversationId)
        ), let profile = ClientProfile(link: link, conversationData: conversationData, authEmail: user.email) {
            return profile
        }

        throw .notLinked
    }

    /// Finds the client record a coach created at `coaches/{coachId}/clients` with this email.
    private func profileFromEmailMatch(for user: AuthUser) async throws(ClientProfileError) -> ClientProfile {
        let match: CoachClientMatch
        do {
            match = try await clientLookup.findClient(email: user.email ?? "")
        } catch .notFound {
            throw .notLinked
        } catch {
            throw .unavailable
        }

        let profile = ClientProfile(uid: user.uid, match: match)
        guard profile.status != .archived else { throw .inactive }
        return profile
    }

    /// Reads a document, returning `nil` if it doesn't exist or the rules deny access.
    /// Other failures (offline, server errors) are surfaced as `.unavailable`.
    private func readIfPermitted(_ reference: DocumentReference) async throws(ClientProfileError) -> [String: Any]? {
        do {
            let snapshot = try await reference.getDocument()
            return snapshot.exists ? snapshot.data() : nil
        } catch let error as FirestoreErrorCode where error.code == .permissionDenied || error.code == .notFound {
            return nil
        } catch {
            throw .unavailable
        }
    }
}
