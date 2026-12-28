import SwiftUI

@main struct MyApp: App {
    @State private var session: SessionStore

    init() {
        // Firebase must be configured before any Auth or Firestore access.
        _session = State(initialValue: SessionStore(firebaseStatus: FirebaseSetup.configure()))
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(session)
        }
    }
}
