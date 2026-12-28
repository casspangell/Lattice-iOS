import SwiftUI

@main struct MyApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @Environment(\.scenePhase) private var scenePhase
    @State private var session: SessionStore

    init() {
        // Firebase must be configured before any Auth or Firestore access.
        _session = State(initialValue: SessionStore(firebaseStatus: FirebaseSetup.configure()))
        // Must be the notification delegate before launch finishes, so notification taps aren't missed.
        MessageNotifier.shared.activate()
        PushRegistration.shared.configure()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(session)
        }
        .onChange(of: scenePhase) { _, phase in
            // Ask iOS to check for new messages while the app is in the background.
            if phase == .background { MessageBackgroundRefresh.schedule() }
        }
        .backgroundTask(.appRefresh(MessageBackgroundRefresh.taskIdentifier)) {
            await MessageBackgroundRefresh.run()
        }
    }
}
