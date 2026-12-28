import Foundation
import FirebaseFirestore
import OSLog

/// The outcome of loading one dashboard data source.
enum SectionResult<Value: Equatable>: Equatable {
    case loaded(Value)
    /// Firestore's security rules don't let this client read the data (yet). Not an error the
    /// client can fix by retrying.
    case unavailable
    /// The request failed, e.g. offline. Retrying may help.
    case failed

    var value: Value? {
        if case .loaded(let value) = self { value } else { nil }
    }
}

/// Everything the home dashboard shows, loaded in one pass.
struct DashboardSnapshot: Equatable {
    var assignments: SectionResult<[ProductAssignment]>
    var conversations: SectionResult<[ConversationSummary]>
    /// Recent client-visible messages across the client's conversations, newest first.
    var recentMessages: SectionResult<[ClientMessage]>
}

/// Read-only queries for the client's home dashboard, against the web portal's existing data.
///
/// All data lives in the coach's workspace, `users/{ownerUid}`:
/// - `assignments` where `clientId == profile.clientId`
/// - `conversations/{profile.clientId}` (the conversation ID is the client ID)
/// - `conversations/{id}/messages` where `status in [sent, delivered, read, failed]`, ordered by
///   `createdAt` (indexed). These are the only statuses the rules let a client read.
struct DashboardService {
    private var db: Firestore { Firestore.firestore() }
    private let logger = Logger(subsystem: "Lattice", category: "Dashboard")

    /// How many conversations to pull recent messages from, and how many messages from each.
    private let conversationsForActivity = 3
    private let messagesPerConversation = 10

    func loadDashboard(for profile: ClientProfile) async -> DashboardSnapshot {
        async let assignments = fetchAssignments(for: profile)
        async let conversations = fetchConversations(for: profile)

        let conversationResult = await conversations
        let recentMessages = await fetchRecentMessages(
            in: conversationResult.value ?? [],
            ownerUid: profile.ownerUid,
            fallback: conversationResult
        )

        return DashboardSnapshot(
            assignments: await assignments,
            conversations: conversationResult,
            recentMessages: recentMessages
        )
    }

    // MARK: - Queries

    private func fetchAssignments(for profile: ClientProfile) async -> SectionResult<[ProductAssignment]> {
        guard !profile.ownerUid.isEmpty, !profile.clientId.isEmpty else { return .unavailable }

        let query = db.collection("users").document(profile.ownerUid)
            .collection("assignments")
            .whereField("clientId", isEqualTo: profile.clientId)

        return await run("assignments") {
            let snapshot = try await query.getDocuments()
            return snapshot.documents
                .compactMap { ProductAssignment(id: $0.documentID, data: $0.data()) }
                .sorted { ($0.lastActivityDate ?? .distantPast) > ($1.lastActivityDate ?? .distantPast) }
        }
    }

    private func fetchConversations(for profile: ClientProfile) async -> SectionResult<[ConversationSummary]> {
        guard !profile.ownerUid.isEmpty, !profile.clientId.isEmpty else { return .unavailable }

        // The client's conversation is keyed by the coach's client document ID, not the Auth UID.
        let reference = db.collection("users").document(profile.ownerUid)
            .collection("conversations").document(profile.clientId)

        return await run("conversations") {
            let snapshot = try await reference.getDocument()
            guard let data = snapshot.data() else { return [] }
            return [ConversationSummary(id: snapshot.documentID, data: data)]
        }
    }

    private func fetchRecentMessages(
        in conversations: [ConversationSummary],
        ownerUid: String,
        fallback: SectionResult<[ConversationSummary]>
    ) async -> SectionResult<[ClientMessage]> {
        // Without conversations there's nothing to read; mirror why.
        switch fallback {
        case .unavailable: return .unavailable
        case .failed: return .failed
        case .loaded: break
        }

        let conversationIds = conversations.prefix(conversationsForActivity).map(\.id)
        guard !conversationIds.isEmpty else { return .loaded([]) }

        let workspace = db.collection("users").document(ownerUid)
        var messages: [ClientMessage] = []
        var anyFailed = false

        for conversationId in conversationIds {
            // Uses the existing (status ASC, createdAt ASC) index. `limit(toLast:)` would run the
            // query descending and need a separate index, so take the newest messages in code.
            let query = workspace.collection("conversations").document(conversationId)
                .collection("messages")
                .whereField("status", in: ClientMessage.clientVisibleStatuses)
                .order(by: "createdAt")

            let result = await run("messages") {
                try await query.getDocuments().documents.suffix(messagesPerConversation).compactMap {
                    ClientMessage(id: $0.documentID, conversationId: conversationId, data: $0.data())
                }
            }

            switch result {
            case .loaded(let page): messages += page
            case .unavailable, .failed: anyFailed = true
            }
        }

        if anyFailed && messages.isEmpty { return .failed }
        return .loaded(messages.sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) })
    }

    // MARK: - Error handling

    /// Runs a query, mapping permission errors to `.unavailable` and everything else to `.failed`.
    private func run<Value: Equatable>(
        _ source: StaticString,
        _ operation: () async throws -> Value
    ) async -> SectionResult<Value> {
        do {
            return .loaded(try await operation())
        } catch let error as FirestoreErrorCode where error.code == .permissionDenied {
            logger.notice("\(source, privacy: .public) not readable by this client (permission denied)")
            return .unavailable
        } catch {
            let nsError = error as NSError
            logger.error("\(source, privacy: .public) failed: code=\(nsError.code, privacy: .public) \(nsError.localizedDescription, privacy: .public)")
            return .failed
        }
    }
}
