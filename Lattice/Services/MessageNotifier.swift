import Foundation
import Observation
import OSLog
import UserNotifications

/// Shows a local notification when a new coach message arrives, and routes taps on it back to
/// the message.
///
/// The notification is posted by the app itself from the Firestore messages listener; there is
/// no server push, so it only fires while the app is running (foreground, or briefly after it
/// moves to the background). The notification's text is taken from the message already read
/// from Firestore.
@MainActor
@Observable
final class MessageNotifier: NSObject {
    static let shared = MessageNotifier()

    /// Set when the client taps a message notification; `MainTabView` opens it and clears this.
    var openedMessageID: ClientMessage.ID?

    @ObservationIgnored private let logger = Logger(subsystem: "Lattice", category: "Notifications")
    @ObservationIgnored private var center: UNUserNotificationCenter { .current() }

    /// Becomes the notification center's delegate. Call once at launch, before the app finishes
    /// launching, so taps that launch the app aren't missed.
    func activate() {
        center.delegate = self
    }

    /// Asks for permission the first time; later calls return the saved choice without a prompt.
    /// - Returns: Whether notifications are allowed.
    @discardableResult
    func requestAuthorization() async -> Bool {
        do {
            let granted = try await center.requestAuthorization(options: [.alert, .sound, .badge])
            logger.info("Notification permission granted=\(granted, privacy: .public)")
            return granted
        } catch {
            logger.error("Notification permission request failed: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }

    /// Posts a notification for a new coach message.
    func notify(about message: ClientMessage, coachName: String?, badge: Int) async {
        let content = UNMutableNotificationContent()
        content.title = coachName ?? String(localized: "Your coach")
        content.body = message.subject ?? message.body
        content.sound = .default
        content.badge = NSNumber(value: badge)
        content.threadIdentifier = message.conversationId
        content.userInfo = ["messageID": message.id]

        // The message ID as the identifier means the same message is never shown twice.
        let request = UNNotificationRequest(identifier: message.id, content: content, trigger: nil)
        do {
            try await center.add(request)
            logger.info("Posted notification for message \(message.id, privacy: .public)")
        } catch {
            logger.error("Couldn't post notification: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Removes notifications for messages that have been read, and updates the app icon badge.
    func messagesWereRead(_ ids: [ClientMessage.ID], unreadCount: Int) {
        if !ids.isEmpty {
            center.removeDeliveredNotifications(withIdentifiers: ids)
            // Server pushes have their own identifiers; match them by the message ID they carry.
            let read = Set(ids)
            Task {
                let pushed = await center.deliveredNotifications()
                    .filter { Self.messageID(in: $0).map(read.contains) ?? false }
                    .map(\.request.identifier)
                if !pushed.isEmpty { center.removeDeliveredNotifications(withIdentifiers: pushed) }
            }
        }
        center.setBadgeCount(unreadCount)
    }
}

extension MessageNotifier: UNUserNotificationCenterDelegate {
    /// Shows the app's own banner even while it's open. A server push that arrives while the
    /// app is open is hidden: the live listener has already posted a notification for it.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        if notification.request.trigger is UNPushNotificationTrigger { return [] }
        return [.banner, .list, .sound, .badge]
    }

    /// Tapping the notification opens the message.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        guard let id = Self.messageID(in: response.notification) else { return }
        await MainActor.run { self.openedMessageID = id }
    }

    /// The message a notification is about: `messageID` in the app's own notifications,
    /// `messageId` in the Cloud Function's push data.
    nonisolated static func messageID(in notification: UNNotification) -> String? {
        let info = notification.request.content.userInfo
        return (info["messageID"] ?? info["messageId"]) as? String
    }
}
