import Foundation
import FirebaseFirestore

/// A conversation between the client and their coach, from
/// `users/{ownerUid}/conversations/{conversationId}`.
nonisolated struct ConversationSummary: Identifiable, Equatable, Sendable {
    let id: String
    let lastMessage: String?
    let lastMessageAt: Date?
    /// Messages from the coach the client hasn't read yet.
    let unreadCount: Int
    let updatedAt: Date?

    init(id: String, data: [String: Any]) {
        self.id = id
        let lastMessage = (data["lastMessage"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.lastMessage = lastMessage?.isEmpty == false ? lastMessage : nil
        lastMessageAt = (data["lastMessageAt"] as? Timestamp)?.dateValue()
        unreadCount = max((data["unreadCountForClient"] as? Int) ?? 0, 0)
        updatedAt = (data["updatedAt"] as? Timestamp)?.dateValue()
    }

    init(id: String, lastMessage: String?, lastMessageAt: Date?, unreadCount: Int, updatedAt: Date? = nil) {
        self.id = id
        self.lastMessage = lastMessage
        self.lastMessageAt = lastMessageAt
        self.unreadCount = unreadCount
        self.updatedAt = updatedAt
    }
}

/// A message visible to the client, from
/// `users/{ownerUid}/conversations/{conversationId}/messages/{messageId}`.
nonisolated struct ClientMessage: Identifiable, Equatable, Sendable {
    enum Sender: String, Sendable {
        /// The coach who owns the workspace.
        case owner
        case client
    }

    /// Statuses the security rules allow a client to read. Drafts and scheduled messages are
    /// never shown.
    static let clientVisibleStatuses = ["sent", "delivered", "read", "failed"]
    /// Coach messages in these states haven't been read by the client yet.
    static let unreadStatuses: Set<String> = ["sent", "delivered"]

    let id: String
    let conversationId: String
    let sender: Sender
    /// The sender's Firebase Auth UID.
    let senderId: String?
    let subject: String?
    let body: String
    let status: String
    /// When the message was sent, falling back to when it was created.
    let date: Date?
    /// The message this one replies to, if it was sent as a reply.
    let replyToId: String?

    init?(id: String, conversationId: String, data: [String: Any]) {
        guard let body = data["body"] as? String, !body.isEmpty else { return nil }

        self.id = id
        self.conversationId = conversationId
        sender = data["senderType"] as? String == "client" ? .client : .owner
        senderId = data["senderId"] as? String
        let subject = (data["subject"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.subject = subject?.isEmpty == false ? subject : nil
        self.body = body
        status = data["status"] as? String ?? "sent"
        // Scheduled messages are created early and sent later, so prefer the send time.
        date = ((data["sentAt"] as? Timestamp) ?? (data["createdAt"] as? Timestamp))?.dateValue()
        replyToId = data["replyToId"] as? String
    }

    init(id: String, conversationId: String, sender: Sender, subject: String? = nil, body: String, status: String = "sent", date: Date?, replyToId: String? = nil) {
        self.id = id
        self.conversationId = conversationId
        self.sender = sender
        senderId = nil
        self.subject = subject
        self.body = body
        self.status = status
        self.date = date
        self.replyToId = replyToId
    }
}

nonisolated extension ClientMessage {
    /// A message from the coach the client hasn't read yet.
    var isUnreadFromCoach: Bool {
        sender == .owner && Self.unreadStatuses.contains(status)
    }
}
