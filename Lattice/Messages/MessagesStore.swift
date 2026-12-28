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
    /// Changing this restarts the listener; `MainTabView` keys its `.task` on it.
    private(set) var listenerGeneration = 0

    @ObservationIgnored private let profile: ClientProfile
    @ObservationIgnored private let service: MessageService?
    @ObservationIgnored private let logger = MessageService.logger
    @ObservationIgnored private let flags: LocalMessageFlags?

    init(profile: ClientProfile, service: MessageService = MessageService()) {
        self.profile = profile
        self.service = service
        let flags = LocalMessageFlags(profile: profile)
        self.flags = flags
        archivedIDs = flags.load(.archived)
        state = .loading
        messages = []
    }

    /// For previews: fixed messages, no Firestore.
    init(previewMessages: [ClientMessage], state: LoadState = .loaded) {
        profile = .preview
        service = nil
        flags = nil
        archivedIDs = []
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

    func message(withID id: ClientMessage.ID) -> ClientMessage? {
        messages.first { $0.id == id }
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
struct LocalMessageFlags {
    enum Kind: String {
        case archived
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
