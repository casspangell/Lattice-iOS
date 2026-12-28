import Foundation
import UIKit
import Observation
import OSLog

/// The signed-in client's conversation with their coach, kept live by a Firestore listener and
/// shared by the Home dashboard, the Messages tab and the tab badge.
///
/// One instance is created per signed-in profile by `MainTabView`, so no messages outlive the
/// session.
@MainActor
@Observable
final class MessagesStore {
    enum LoadState: Equatable {
        case loading
        case loaded
        case failed(MessageServiceError)
    }

    private(set) var state: LoadState
    /// Client-visible messages, oldest first, including archived ones.
    private(set) var messages: [ClientMessage]
    /// Messages the client archived. Stored on this device only (see `LocalMessageFlags`).
    private(set) var archivedIDs: Set<ClientMessage.ID> {
        didSet { flags?.save(archivedIDs, as: .archived) }
    }
    /// Changing this restarts the listener; `MainTabView` keys its `.task` on it.
    private(set) var listenerGeneration = 0

    @ObservationIgnored private let profile: ClientProfile
    @ObservationIgnored private let service: MessageService?
    @ObservationIgnored private let logger = MessageService.logger
    @ObservationIgnored private let flags: LocalMessageFlags?
    @ObservationIgnored private let notifier: MessageNotifier?
    /// Message IDs already seen by the listener; `nil` until the first snapshot. Only messages
    /// that appear after that trigger a notification.
    @ObservationIgnored private var knownIDs: Set<ClientMessage.ID>?
    /// Messages older than this (e.g. ones that arrived while the app was closed) never notify.
    @ObservationIgnored private let notifyAfter = Date.now.addingTimeInterval(-60)

    init(profile: ClientProfile, service: MessageService = MessageService(), notifier: MessageNotifier? = nil) {
        self.profile = profile
        self.service = service
        self.notifier = notifier
        let flags = LocalMessageFlags(profile: profile)
        self.flags = flags
        archivedIDs = flags.load(.archived)
        state = .loading
        messages = []
        // Lets the background refresh check this conversation while the app isn't open.
        BackgroundMessageContext(profile: profile).save()
    }

    /// For previews: fixed messages, no Firestore.
    init(previewMessages: [ClientMessage], state: LoadState = .loaded) {
        profile = .preview
        service = nil
        flags = nil
        notifier = nil
        archivedIDs = []
        self.state = state
        messages = previewMessages
    }

    // MARK: - Derived values

    /// Messages that aren't archived, oldest first. Replies are shown inside the message they
    /// answer, not as rows of their own.
    var inboxMessages: [ClientMessage] {
        listedMessages.filter { !archivedIDs.contains($0.id) }
    }

    /// Archived messages, oldest first, without replies (see `inboxMessages`).
    var archivedMessages: [ClientMessage] {
        listedMessages.filter { archivedIDs.contains($0.id) }
    }

    /// IDs of messages the client has replied to.
    var repliedIDs: Set<ClientMessage.ID> {
        Set(messages.compactMap(\.replyToId))
    }

    /// Messages that get their own row: everything except replies whose original is still in
    /// the conversation (a reply to a deleted message stays visible).
    private var listedMessages: [ClientMessage] {
        let ids = Set(messages.map(\.id))
        return messages.filter { message in
            guard let original = message.replyToId else { return true }
            return !ids.contains(original)
        }
    }

    /// Coach messages in the inbox the client hasn't read yet.
    var unreadCount: Int {
        inboxMessages.count { $0.isUnreadFromCoach }
    }

    /// The newest inbox messages first, for the dashboard preview.
    func latest(_ count: Int) -> [ClientMessage] {
        Array(inboxMessages.suffix(count).reversed())
    }

    func message(withID id: ClientMessage.ID) -> ClientMessage? {
        messages.first { $0.id == id }
    }

    /// Replies sent to a message, oldest first.
    func replies(to message: ClientMessage) -> [ClientMessage] {
        messages.filter { $0.replyToId == message.id }
    }

    // MARK: - Loading

    /// Listens for message changes until the calling task is cancelled.
    func listen() async {
        guard let service else { return }
        do {
            for try await latest in service.messages(for: profile) {
                let previous = messages
                messages = latest
                state = .loaded
                notifyAboutNewMessages(in: latest)
                syncNotifications(previous: previous)
                // The background refresh only notifies about messages missing from this set.
                flags?.save(Set(latest.map(\.id)), as: .seen)
            }
        } catch {
            guard !Task.isCancelled else { return }
            let failure = error as? MessageServiceError ?? .failed
            logger.error("Messages unavailable: \(String(describing: failure), privacy: .public)")
            state = .failed(failure)
        }
    }

    /// Restarts the listener after a failure.
    func retry() {
        state = .loading
        listenerGeneration += 1
    }

    // MARK: - Notifications

    /// Posts a notification for each new, unread coach message that wasn't in the previous
    /// snapshot. The first snapshot only records what's already there.
    private func notifyAboutNewMessages(in latest: [ClientMessage]) {
        let ids = Set(latest.map(\.id))
        defer { knownIDs = (knownIDs ?? []).union(ids) }
        guard let notifier, let knownIDs else { return }
        // In the background, server push (when set up) alerts the client; don't double up.
        guard UIApplication.shared.applicationState == .active || !PushRegistration.shared.isRegistered else { return }

        let arrived = latest.filter { message in
            !knownIDs.contains(message.id)
                && message.isUnreadFromCoach
                && !archivedIDs.contains(message.id)
                && (message.date ?? .now) >= notifyAfter
        }
        let badge = unreadCount
        let coachName = profile.coachName
        for message in arrived {
            logger.info("New coach message \(message.id, privacy: .public); notifying")
            Task { await notifier.notify(about: message, coachName: coachName, badge: badge) }
        }
    }

    /// Clears notifications for messages that are no longer unread and keeps the app icon badge
    /// in step with the unread count.
    private func syncNotifications(previous: [ClientMessage]) {
        guard let notifier else { return }
        let stillUnread = Set(messages.filter(\.isUnreadFromCoach).map(\.id))
        let noLongerUnread = previous
            .filter { $0.isUnreadFromCoach && !stillUnread.contains($0.id) }
            .map(\.id)
        notifier.messagesWereRead(noLongerUnread, unreadCount: unreadCount)
    }

    // MARK: - Read state

    /// Marks a coach message read. Called when the client opens it, swipes "Mark as Read", or
    /// archives it. Lists never mark messages read just by showing them.
    func markRead(_ message: ClientMessage) {
        // The transaction re-checks the message and only changes it if it's still unread.
        guard let service, message.isUnreadFromCoach else { return }
        Task {
            do {
                try await service.markRead([message.id], for: profile)
            } catch {
                logger.error("Couldn't mark message read: \(String(describing: error), privacy: .public)")
            }
        }
    }

    /// "Keep as New": returns a read coach message to unread.
    func keepAsNew(_ message: ClientMessage) {
        // The transaction re-checks the message and only changes it if it's currently read.
        guard let service, message.sender == .owner, !message.isUnreadFromCoach else { return }
        Task {
            do {
                try await service.markUnread([message.id], for: profile)
            } catch {
                logger.error("Couldn't keep message as new: \(String(describing: error), privacy: .public)")
            }
        }
    }

    // MARK: - Replying

    /// Sends the client's reply to `message`. The listener picks the new message up once it's
    /// saved, so nothing is added locally. Replying to an archived message moves it back to the
    /// inbox, since the conversation is active again.
    func reply(to message: ClientMessage, body: String) async throws(MessageServiceError) {
        guard let service else { return }
        try await service.sendMessage(
            subject: Self.replySubject(for: message.subject),
            body: body,
            replyingTo: message,
            for: profile
        )
        // Only after a successful send, so a failed reply leaves the message where it was.
        unarchive(message)
    }

    /// "Re: <subject>", without stacking prefixes on replies to replies.
    nonisolated static func replySubject(for subject: String?) -> String {
        guard let subject, !subject.isEmpty else { return "" }
        return subject.lowercased().hasPrefix("re:") ? subject : "Re: \(subject)"
    }

    // MARK: - Archive

    /// Hides the message from the inbox on this device. An unread coach message is marked read,
    /// so archived messages don't keep the unread count up.
    func archive(_ message: ClientMessage) {
        archivedIDs.insert(message.id)
        markRead(message)
    }

    func unarchive(_ message: ClientMessage) {
        archivedIDs.remove(message.id)
    }
}

/// Per-client message flags that only exist on this device. Firestore's rules don't let a
/// client store these on the message itself.
nonisolated struct LocalMessageFlags: Sendable {
    enum Kind: String {
        case archived
        /// Every message the app has already seen (and notified about, if needed).
        case seen
    }

    private let keyPrefix: String
    private nonisolated(unsafe) let defaults: UserDefaults

    init(profile: ClientProfile, defaults: UserDefaults = .standard) {
        // Scoped to the signed-in user and their conversation, so accounts don't share flags.
        keyPrefix = "messages.\(profile.uid).\(profile.ownerUid).\(profile.clientId)"
        self.defaults = defaults
    }

    func load(_ kind: Kind) -> Set<ClientMessage.ID> {
        Set(defaults.stringArray(forKey: key(kind)) ?? [])
    }

    func save(_ ids: Set<ClientMessage.ID>, as kind: Kind) {
        defaults.set(ids.sorted(), forKey: key(kind))
    }

    private func key(_ kind: Kind) -> String {
        "\(keyPrefix).\(kind.rawValue)"
    }
}
