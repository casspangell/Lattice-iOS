import BackgroundTasks
import FirebaseAuth
import Foundation
import OSLog

/// Checks for new coach messages while the app isn't open, using Background App Refresh.
///
/// iOS decides when this runs (typically every 15 minutes to several hours, depending on how the
/// app is used), and never after the user force-quits the app. Each run does one Firestore read
/// and posts a local notification for any new, unread coach message the app hasn't seen yet.
nonisolated enum MessageBackgroundRefresh {
    /// Must match `BGTaskSchedulerPermittedIdentifiers` in the target's Info.plist.
    static let taskIdentifier = "com.casspangell.lattice.messages-refresh"

    private static let logger = Logger(subsystem: "Lattice", category: "BackgroundRefresh")

    /// Asks iOS to run the refresh again, no sooner than 15 minutes from now. Replaces any
    /// earlier request.
    static func schedule() {
        let request = BGAppRefreshTaskRequest(identifier: taskIdentifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        BGTaskScheduler.shared.submitTaskRequest(request) { error in
            if let error {
                logger.error("Couldn't schedule background message check: \(error.localizedDescription, privacy: .public)")
            } else {
                logger.info("Scheduled background message check")
            }
        }
    }

    /// The background task's work. Always schedules the next run first.
    static func run() async {
        schedule()
        logger.info("Background message check started")

        // Only check for the client who is still signed in on this device.
        guard let context = BackgroundMessageContext.load(),
              let uid = Auth.auth().currentUser?.uid,
              uid == context.uid
        else {
            logger.info("No signed-in client; skipping background message check")
            return
        }
        let profile = context.profile

        let messages: [ClientMessage]
        do {
            messages = try await MessageService().fetchMessages(for: profile)
        } catch {
            logger.error("Background message check failed: \(String(describing: error), privacy: .public)")
            return
        }

        let flags = LocalMessageFlags(profile: profile)
        let seen = flags.load(.seen)
        let archived = flags.load(.archived)
        let inboxUnread = messages.filter { $0.isUnreadFromCoach && !archived.contains($0.id) }
        let arrived = inboxUnread.filter { !seen.contains($0.id) }

        logger.info("Background message check: \(arrived.count, privacy: .public) new message(s)")
        // When server push is set up it has already alerted the client about these.
        let pushCovers = await PushRegistration.shared.isRegistered
        for message in arrived where !pushCovers {
            await MessageNotifier.shared.notify(
                about: message,
                coachName: context.coachName,
                badge: inboxUnread.count
            )
        }
        flags.save(Set(messages.map(\.id)), as: .seen)
    }
}

/// The few profile fields the background refresh needs to find the client's conversation,
/// saved when a client signs in. Contains IDs and the coach's name only, never message content.
nonisolated struct BackgroundMessageContext: Codable, Sendable {
    let uid: String
    let ownerUid: String
    let clientId: String
    let coachName: String?

    private static let key = "messages.backgroundContext"

    init(profile: ClientProfile) {
        uid = profile.uid
        ownerUid = profile.ownerUid
        clientId = profile.clientId
        coachName = profile.coachName
    }

    /// A minimal profile for locating the conversation; the name fields aren't used.
    var profile: ClientProfile {
        ClientProfile(
            uid: uid,
            ownerUid: ownerUid,
            clientId: clientId,
            firstName: "",
            lastName: "",
            email: "",
            phone: nil,
            status: .active,
            coachName: coachName
        )
    }

    func save() {
        guard let data = try? JSONEncoder().encode(self) else { return }
        UserDefaults.standard.set(data, forKey: Self.key)
    }

    static func load() -> BackgroundMessageContext? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(Self.self, from: data)
    }
}
