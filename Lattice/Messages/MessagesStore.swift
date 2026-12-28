import Foundation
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
    /// Messages the client chose to keep as new. These aren't marked read automatically when
    /// shown, until the client marks them read or archives them.
    private(set) var keptNewIDs: Set<ClientMessage.ID> {
        didSet { flags?.save(keptNewIDs, as: .keptNew) }
    }
    /// Changing this restarts the listener; `MainTabView` keys its `.task` on it.
    private(set) var listenerGeneration = 0

    @ObservationIgnored private let profile: ClientProfile
    @ObservationIgnored private let service: MessageService?
    @ObservationIgnored private let logger = MessageService.logger
    @ObservationIgnored private let flags: LocalMessageFlags?

    /// Coach messages that have been on screen and are waiting to be marked read.
    @ObservationIgnored private var pendingReads: Set<ClientMessage.ID> = []
    /// Messages already sent to Firestore as read, so they aren't submitted again while the
    /// listener catches up.
    @ObservationIgnored private var submittedReads: Set<ClientMessage.ID> = []
    @ObservationIgnored private var readTask: Task<Void, Never>?

    init(profile: ClientProfile, service: MessageService = MessageService()) {
        self.profile = profile
        self.service = service
        let flags = LocalMessageFlags(profile: profile)
        self.flags = flags
        archivedIDs = flags.load(.archived)
        keptNewIDs = flags.load(.keptNew)
        state = .loading
        messages = []
    }

    /// For previews: fixed messages, no Firestore.
    init(previewMessages: [ClientMessage], state: LoadState = .loaded) {
        profile = .preview
        service = nil
        flags = nil
        archivedIDs = []
        keptNewIDs = []
        self.state = state
        messages = previewMessages
    }

    // MARK: - Derived values

    /// Messages that aren't archived, oldest first.
    var inboxMessages: [ClientMessage] {
        messages.filter { !archivedIDs.contains($0.id) }
    }

    /// Archived messages, oldest first.
    var archivedMessages: [ClientMessage] {
        messages.filter { archivedIDs.contains($0.id) }
    }

    /// Coach messages in the inbox the client hasn't read yet.
    var unreadCount: Int {
        inboxMessages.count { $0.isUnreadFromCoach }
    }

    /// The newest inbox messages first, for the dashboard preview.
    func latest(_ count: Int) -> [ClientMessage] {
        Array(inboxMessages.suffix(count).reversed())
    }

    // MARK: - Loading

    /// Listens for message changes until the calling task is cancelled.
    func listen() async {
        guard let service else { return }
        do {
            for try await latest in service.messages(for: profile) {
                messages = latest
                state = .loaded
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

    // MARK: - Read receipts

    /// Call when a message is shown on screen. Unread coach messages are marked read shortly
    /// after, batched so scrolling through several messages makes one request.
    func messageDisplayed(_ message: ClientMessage) {
        guard service != nil, message.isUnreadFromCoach,
              !keptNewIDs.contains(message.id),
              !submittedReads.contains(message.id)
        else { return }

        pendingReads.insert(message.id)
        guard readTask == nil else { return }
        readTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            await self?.flushReads()
        }
    }

    private func flushReads() async {
        // Messages displayed from here on start a new batch.
        readTask = nil
        guard let service, !pendingReads.isEmpty else { return }

        let ids = Array(pendingReads)
        pendingReads.removeAll()
        submittedReads.formUnion(ids)

        do {
            try await service.markRead(ids, for: profile)
        } catch {
            // Allow another attempt the next time these messages are shown.
            submittedReads.subtract(ids)
            logger.error("Couldn't mark \(ids.count, privacy: .public) message(s) read: \(String(describing: error), privacy: .public)")
        }
    }

    // MARK: - Swipe actions

    /// Hides the message from the inbox on this device. An unread coach message is marked read,
    /// so archived messages don't keep the unread count up.
    func archive(_ message: ClientMessage) {
        archivedIDs.insert(message.id)
        keptNewIDs.remove(message.id)
        if message.sender == .owner {
            markRead(message)
        }
    }

    func unarchive(_ message: ClientMessage) {
        archivedIDs.remove(message.id)
    }

    /// Returns a read coach message to unread, and keeps it unread while it's on screen.
    func keepAsNew(_ message: ClientMessage) {
        guard message.sender == .owner else { return }
        keptNewIDs.insert(message.id)
        pendingReads.remove(message.id)
        submittedReads.remove(message.id)
        // The transaction only changes the message if it's currently read.
        guard let service else { return }
        Task {
            do {
                try await service.markUnread([message.id], for: profile)
            } catch {
                logger.error("Couldn't keep message as new: \(String(describing: error), privacy: .public)")
            }
        }
    }

    /// Marks a coach message read now, including one previously kept as new.
    func markRead(_ message: ClientMessage) {
        keptNewIDs.remove(message.id)
        // The transaction only changes the message if it's currently unread.
        guard let service, message.sender == .owner else { return }
        submittedReads.insert(message.id)
        Task {
            do {
                try await service.markRead([message.id], for: profile)
            } catch {
                submittedReads.remove(message.id)
                logger.error("Couldn't mark message read: \(String(describing: error), privacy: .public)")
            }
        }
    }
}

/// Per-client message flags that only exist on this device: archived messages, and messages
/// kept as new. Firestore's rules don't let a client store these on the message itself.
struct LocalMessageFlags {
    enum Kind: String {
        case archived, keptNew
    }

    private let keyPrefix: String
    private let defaults: UserDefaults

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
