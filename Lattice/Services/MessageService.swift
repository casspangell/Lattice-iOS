import Foundation
import FirebaseAuth
import FirebaseFirestore
import OSLog

/// Why the client's messages couldn't be read.
enum MessageServiceError: LocalizedError, Equatable {
    /// No signed-in Firebase user, or it doesn't match the client being shown.
    case notSignedIn
    /// The profile isn't linked to a coach's client record.
    case notLinked
    /// Firestore's security rules rejected the read.
    case permissionDenied
    /// Anything else, e.g. offline. Retrying may help.
    case failed

    var errorDescription: String? {
        switch self {
        case .notSignedIn: String(localized: "Your session has ended. Sign in again to see your messages.")
        case .notLinked: String(localized: "Your account isn't connected to a coach yet, so there are no messages to show.")
        case .permissionDenied: String(localized: "Your messages aren't available to your account yet. Contact your coach if this continues.")
        case .failed: String(localized: "Your messages couldn't be loaded. Check your connection and try again.")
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

/// Reads and acknowledges the signed-in client's messages with their coach.
///
/// The conversation lives in the coach's workspace and is keyed by the coach's client document ID
/// (not the client's Auth UID): `users/{ownerUid}/conversations/{clientId}/messages`. Both IDs come
/// from the signed-in client's profile, whose UID must match the live Firebase Auth session.
/// Firestore's rules decide whether this client may read the conversation (linked by invite, or
/// signed in with the email on the coach's client record).
///
/// Message content is only ever read from Firestore.
nonisolated struct MessageService: Sendable {
    static let logger = Logger(subsystem: "Lattice", category: "Messages")
    private var logger: Logger { Self.logger }

    private var db: Firestore { Firestore.firestore() }

    /// `users/{ownerUid}/conversations/{clientId}`, after checking the profile belongs to the
    /// current Firebase user.
    private func conversation(for profile: ClientProfile) throws(MessageServiceError) -> DocumentReference {
        guard let uid = Auth.auth().currentUser?.uid else {
            logger.error("No Firebase Auth user; can't read messages")
            throw .notSignedIn
        }
        guard uid == profile.uid else {
            logger.error("Auth uid=\(uid, privacy: .private) doesn't match profile uid=\(profile.uid, privacy: .private); refusing to read")
            throw .notSignedIn
        }
        guard !profile.ownerUid.isEmpty, !profile.clientId.isEmpty else {
            logger.error("Profile has no coach (ownerUid) or clientId; can't locate the conversation")
            throw .notLinked
        }
        return db.collection("users").document(profile.ownerUid)
            .collection("conversations").document(profile.clientId)
    }

    // MARK: - Reading

    /// Live, client-visible messages in the conversation, oldest first.
    ///
    /// The `status` filter is required: the rules only let a client read sent, delivered, read and
    /// failed messages, so an unfiltered query would be rejected. Uses the existing
    /// (status ASC, createdAt ASC) index.
    func messages(for profile: ClientProfile) -> AsyncThrowingStream<[ClientMessage], Error> {
        AsyncThrowingStream { continuation in
            let conversation: DocumentReference
            do {
                conversation = try self.conversation(for: profile)
            } catch {
                continuation.finish(throwing: error)
                return
            }

            let query = conversation.collection("messages")
                .whereField("status", in: ClientMessage.clientVisibleStatuses)
                .order(by: "createdAt")
            logger.info("Listening to \(conversation.path, privacy: .private)/messages")

            let conversationId = conversation.documentID
            let registration = query.addSnapshotListener { snapshot, error in
                if let error {
                    Self.logError("Messages listener failed", error)
                    continuation.finish(throwing: MessageServiceError(error))
                    return
                }
                guard let snapshot else { return }

                Self.logger.info("""
                    Messages snapshot: \(snapshot.count, privacy: .public) doc(s), \
                    fromCache=\(snapshot.metadata.isFromCache, privacy: .public)
                    """)
                // An empty cache-only result (e.g. first launch offline) isn't trustworthy; wait
                // for the server instead of flashing the empty state.
                if snapshot.isEmpty && snapshot.metadata.isFromCache { return }

                let messages = snapshot.documents.compactMap { document in
                    let message = ClientMessage(id: document.documentID, conversationId: conversationId, data: document.data())
                    if message == nil {
                        Self.logger.warning("Skipped message \(document.documentID, privacy: .public): empty body")
                    }
                    return message
                }
                continuation.yield(messages)
            }

            continuation.onTermination = { _ in
                Self.logger.info("Messages listener stopped")
                registration.remove()
            }
        }
    }

    /// One server read of the client-visible messages, oldest first. Used by the background
    /// refresh, which can't keep a listener open.
    func fetchMessages(for profile: ClientProfile) async throws(MessageServiceError) -> [ClientMessage] {
        let conversation = try self.conversation(for: profile)
        do {
            let snapshot = try await conversation.collection("messages")
                .whereField("status", in: ClientMessage.clientVisibleStatuses)
                .order(by: "createdAt")
                .getDocuments(source: .server)
            logger.info("Fetched \(snapshot.count, privacy: .public) message(s)")
            return snapshot.documents.compactMap {
                ClientMessage(id: $0.documentID, conversationId: conversation.documentID, data: $0.data())
            }
        } catch {
            Self.logError("Fetching messages failed", error)
            throw MessageServiceError(error)
        }
    }

    // MARK: - Sending

    /// Sends a message from the client to their coach, optionally as a reply to `original`.
    ///
    /// Writes the same document shape the web app uses (every field `isValidMessage` requires),
    /// with `senderType = "client"`, `senderId` = the client's Auth UID and `status = "sent"`, as
    /// the rules require for a client. The conversation's preview and `unreadCountForOwner` are
    /// updated in the same transaction so the coach sees it in Follow-ups.
    func sendMessage(
        subject: String,
        body: String,
        replyingTo original: ClientMessage?,
        for profile: ClientProfile
    ) async throws(MessageServiceError) {
        let conversation = try self.conversation(for: profile)
        let subject = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let body = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return }

        let messageRef = conversation.collection("messages").document()
        var message: [String: Any] = [
            "senderId": profile.uid,
            "senderType": ClientMessage.Sender.client.rawValue,
            "subject": subject,
            "body": body,
            "status": "sent",
            "createdAt": FieldValue.serverTimestamp(),
            "sentAt": FieldValue.serverTimestamp(),
            "readAt": NSNull(),
            "scheduledAt": NSNull(),
            "updatedAt": FieldValue.serverTimestamp(),
        ]
        if let original {
            // Extra field; the rules allow it and the web app can use it to thread replies.
            message["replyToId"] = original.id
        }
        // Same preview rule as the web app: subject, else body, at most 140 characters.
        let preview = String((subject.isEmpty ? body : subject).prefix(140))

        do {
            _ = try await db.runTransaction { transaction, errorPointer -> Any? in
                do {
                    let snapshot = try transaction.getDocument(conversation)
                    let unreadForOwner = (snapshot.data()?["unreadCountForOwner"] as? NSNumber)?.intValue ?? 0
                    transaction.setData(message, forDocument: messageRef)
                    if snapshot.exists {
                        transaction.updateData([
                            "lastMessage": preview,
                            "lastMessageAt": FieldValue.serverTimestamp(),
                            "unreadCountForOwner": unreadForOwner + 1,
                            "updatedAt": FieldValue.serverTimestamp(),
                        ], forDocument: conversation)
                    }
                } catch {
                    errorPointer?.pointee = error as NSError
                }
                return nil
            }
        } catch {
            Self.logError("Sending message failed", error)
            throw MessageServiceError(error)
        }
        logger.info("Sent client message \(messageRef.documentID, privacy: .public)")
    }

    // MARK: - Read receipts

    /// Marks coach messages as read, then lowers the conversation's unread count to match.
    ///
    /// Each message is re-read inside a transaction and only updated if it's still an unread
    /// coach message, so the same message is never counted twice (e.g. across two devices). Only
    /// `status`, `readAt` and `updatedAt` are written, as the rules require.
    ///
    /// - Returns: How many messages were newly marked read.
    @discardableResult
    func markRead(_ messageIDs: [ClientMessage.ID], for profile: ClientProfile) async throws(MessageServiceError) -> Int {
        guard !messageIDs.isEmpty else { return 0 }
        let conversation = try self.conversation(for: profile)
        let references = messageIDs.map { conversation.collection("messages").document($0) }

        let marked: Int
        do {
            let result = try await db.runTransaction { transaction, errorPointer -> Any? in
                do {
                    // All reads must happen before any writes in a transaction.
                    var unread: [DocumentReference] = []
                    for reference in references {
                        let data = try transaction.getDocument(reference).data() ?? [:]
                        guard data["senderType"] as? String == ClientMessage.Sender.owner.rawValue,
                              let status = data["status"] as? String,
                              ClientMessage.unreadStatuses.contains(status)
                        else { continue }
                        unread.append(reference)
                    }
                    for reference in unread {
                        transaction.updateData([
                            "status": "read",
                            "readAt": FieldValue.serverTimestamp(),
                            "updatedAt": FieldValue.serverTimestamp(),
                        ], forDocument: reference)
                    }
                    return unread.count
                } catch {
                    errorPointer?.pointee = error as NSError
                    return nil
                }
            }
            marked = result as? Int ?? 0
        } catch {
            Self.logError("Marking messages read failed", error)
            throw MessageServiceError(error)
        }

        logger.info("Marked \(marked, privacy: .public) of \(messageIDs.count, privacy: .public) message(s) read")
        guard marked > 0 else { return 0 }

        // The messages are read either way; a failure here only leaves the badge count high.
        do {
            try await adjustUnreadCount(of: conversation, by: -marked)
        } catch {
            Self.logError("Decrementing unreadCountForClient failed", error)
        }
        return marked
    }

    /// "Keep as new": returns read coach messages to unread (`status = "delivered"`, `readAt`
    /// cleared), then raises the conversation's unread count to match. Only `status`, `readAt`
    /// and `updatedAt` are written; the rules let a client set `delivered` or `read`.
    ///
    /// - Returns: How many messages were newly marked unread.
    @discardableResult
    func markUnread(_ messageIDs: [ClientMessage.ID], for profile: ClientProfile) async throws(MessageServiceError) -> Int {
        guard !messageIDs.isEmpty else { return 0 }
        let conversation = try self.conversation(for: profile)
        let references = messageIDs.map { conversation.collection("messages").document($0) }

        let changed: Int
        do {
            let result = try await db.runTransaction { transaction, errorPointer -> Any? in
                do {
                    var read: [DocumentReference] = []
                    for reference in references {
                        let data = try transaction.getDocument(reference).data() ?? [:]
                        guard data["senderType"] as? String == ClientMessage.Sender.owner.rawValue,
                              data["status"] as? String == "read"
                        else { continue }
                        read.append(reference)
                    }
                    for reference in read {
                        transaction.updateData([
                            "status": "delivered",
                            "readAt": NSNull(),
                            "updatedAt": FieldValue.serverTimestamp(),
                        ], forDocument: reference)
                    }
                    return read.count
                } catch {
                    errorPointer?.pointee = error as NSError
                    return nil
                }
            }
            changed = result as? Int ?? 0
        } catch {
            Self.logError("Marking messages unread failed", error)
            throw MessageServiceError(error)
        }

        logger.info("Marked \(changed, privacy: .public) of \(messageIDs.count, privacy: .public) message(s) unread")
        guard changed > 0 else { return 0 }
        do {
            try await adjustUnreadCount(of: conversation, by: changed)
        } catch {
            Self.logError("Incrementing unreadCountForClient failed", error)
        }
        return changed
    }

    /// Changes `unreadCountForClient` by `delta`, never below 0. Only that field is written.
    private func adjustUnreadCount(of conversation: DocumentReference, by delta: Int) async throws {
        _ = try await db.runTransaction { transaction, errorPointer -> Any? in
            do {
                let snapshot = try transaction.getDocument(conversation)
                guard snapshot.exists else { return nil }
                let current = (snapshot.data()?["unreadCountForClient"] as? NSNumber)?.intValue ?? 0
                let updated = max(current + delta, 0)
                if updated != current {
                    transaction.updateData(["unreadCountForClient": updated], forDocument: conversation)
                }
                Self.logger.debug("unreadCountForClient \(current, privacy: .public) → \(updated, privacy: .public)")
            } catch {
                errorPointer?.pointee = error as NSError
            }
            return nil
        }
    }

    private static func logError(_ message: StaticString, _ error: Error) {
        let nsError = error as NSError
        let code = nsError.domain == FirestoreErrorDomain
            ? FirestoreErrorCode.Code(rawValue: nsError.code).map { String(describing: $0) } ?? "\(nsError.code)"
            : "\(nsError.code)"
        logger.error("""
            \(message, privacy: .public): domain=\(nsError.domain, privacy: .public) \
            code=\(code, privacy: .public) \(nsError.localizedDescription, privacy: .public)
            """)
    }
}
