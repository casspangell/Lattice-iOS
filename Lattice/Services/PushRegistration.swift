import Foundation
import OSLog
import UIKit
import FirebaseAuth
import FirebaseCore
import FirebaseFirestore
#if canImport(FirebaseMessaging)
import FirebaseMessaging
#endif

/// Registers this device for server push (Firebase Cloud Messaging), so a new coach message
/// alerts the client even when the app is closed.
///
/// The web app's `onOwnerMessageCreated` Cloud Function sends the push to the tokens saved at
/// `clientLinks/{clientUid}/devices/{deviceId}`. The push only says "You have a new message.";
/// the message itself is read from Firestore when the client opens the app.
///
/// Needs the FirebaseMessaging package product linked to the app target. Until it is, this does
/// nothing and the app relies on its own local notifications.
@MainActor
final class PushRegistration: NSObject {
    static let shared = PushRegistration()

    /// Whether this build can receive server push at all.
    static var isAvailable: Bool {
        #if canImport(FirebaseMessaging)
        true
        #else
        false
        #endif
    }

    /// Set once an FCM token has been saved for the signed-in client. While it's set, server
    /// push covers the app being in the background or closed, so the app doesn't post duplicate
    /// local notifications then.
    /// Saved across launches so the background refresh (a fresh launch) knows too.
    var isRegistered: Bool {
        get { UserDefaults.standard.bool(forKey: "push.registered") }
        set { UserDefaults.standard.set(newValue, forKey: "push.registered") }
    }

    private let logger = Logger(subsystem: "Lattice", category: "Push")
    private var db: Firestore { Firestore.firestore() }

    /// A stable ID for this install, used as the device document ID.
    private var deviceId: String {
        let key = "push.deviceId"
        if let id = UserDefaults.standard.string(forKey: key) { return id }
        let id = UUID().uuidString
        UserDefaults.standard.set(id, forKey: key)
        return id
    }

    /// Call at launch, before the app finishes launching.
    func configure() {
        #if canImport(FirebaseMessaging)
        // Messaging needs a configured Firebase app (it isn't when GoogleService-Info.plist is missing).
        guard FirebaseApp.app() != nil else { return }
        Messaging.messaging().delegate = self
        #endif
    }

    /// Asks iOS for an APNs token. FCM then issues its token and `save(token:)` stores it.
    /// Call after the client signs in and has allowed notifications.
    func register() {
        guard Self.isAvailable, FirebaseApp.app() != nil else {
            logger.info("FirebaseMessaging isn't linked; server push is off")
            return
        }
        UIApplication.shared.registerForRemoteNotifications()
    }

    /// Forwards the APNs token from the app delegate to FCM.
    func didRegister(apnsToken: Data) {
        #if canImport(FirebaseMessaging)
        Messaging.messaging().apnsToken = apnsToken
        Task { await fetchAndSaveToken() }
        #endif
    }

    func didFailToRegister(_ error: Error) {
        logger.error("APNs registration failed: \(error.localizedDescription, privacy: .public)")
    }

    /// Stops pushes to this device. Call before signing out: deleting the FCM token works
    /// without a signed-in user, and the Cloud Function marks the saved token invalid the next
    /// time a send to it fails.
    func unregister() {
        isRegistered = false
        #if canImport(FirebaseMessaging)
        guard FirebaseApp.app() != nil else { return }
        Messaging.messaging().deleteToken { [logger] error in
            if let error {
                logger.error("Couldn't delete FCM token: \(error.localizedDescription, privacy: .public)")
            } else {
                logger.info("Deleted FCM token")
            }
        }
        #endif
    }

    #if canImport(FirebaseMessaging)
    private func fetchAndSaveToken() async {
        do {
            let token = try await Messaging.messaging().token()
            await save(token: token)
        } catch {
            logger.error("Couldn't get FCM token: \(error.localizedDescription, privacy: .public)")
        }
    }
    #endif

    /// Saves the token where the Cloud Function looks for it. Only the signed-in client's own
    /// devices collection is written; the rules require exactly these fields.
    private func save(token: String) async {
        guard let uid = Auth.auth().currentUser?.uid else { return }
        do {
            try await db.collection("clientLinks").document(uid)
                .collection("devices").document(deviceId)
                .setData([
                    "token": token,
                    "platform": "ios",
                    "invalid": false,
                    "updatedAt": FieldValue.serverTimestamp(),
                ])
            isRegistered = true
            logger.info("Saved push token for this device")
        } catch {
            logger.error("Couldn't save push token: \(error.localizedDescription, privacy: .public)")
        }
    }
}

#if canImport(FirebaseMessaging)
extension PushRegistration: MessagingDelegate {
    /// FCM issued or rotated this device's token.
    nonisolated func messaging(_ messaging: Messaging, didReceiveRegistrationToken fcmToken: String?) {
        guard let fcmToken else { return }
        Task { @MainActor in await self.save(token: fcmToken) }
    }
}
#endif

/// Receives the APNs device token, which SwiftUI apps only get through an app delegate.
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
    ) {
        PushRegistration.shared.didRegister(apnsToken: deviceToken)
    }

    func application(
        _ application: UIApplication,
        didFailToRegisterForRemoteNotificationsWithError error: Error
    ) {
        PushRegistration.shared.didFailToRegister(error)
    }
}
