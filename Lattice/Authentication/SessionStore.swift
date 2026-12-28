import Foundation
import Observation
import OSLog

/// Owns the app's authentication state and drives top-level navigation.
///
/// Firebase restores any persisted session at launch and reports it through the auth state
/// listener, so the same code path handles fresh sign-ins and restored sessions.
@MainActor
@Observable
final class SessionStore {
    enum State: Equatable {
        /// Firebase isn't configured; the app can't authenticate.
        case configurationError(FirebaseSetup.Status)
        /// Waiting for Firebase to report whether a session was restored.
        case restoring
        case signedOut
        /// Signed in; resolving the linked client profile.
        case loadingProfile
        case signedIn(ClientProfile)
        /// Signed in, but the account can't be used to access client data.
        case profileUnavailable(ClientProfileError, email: String?)
    }

    private(set) var state: State
    /// Why the user was sent back to the login screen, e.g. their email isn't on any coach's
    /// client list. Shown by `LoginView` and cleared on the next sign-in attempt.
    var loginNotice: String?

    @ObservationIgnored private let logger = Logger(subsystem: "Lattice", category: "Registration")

    @ObservationIgnored private let authService: AuthService?
    @ObservationIgnored private let profileService = ClientProfileService()
    @ObservationIgnored private let clientRegistry = ClientRegistryService()
    @ObservationIgnored private let clientLookup = CoachClientLookupService()
    /// True from account creation until the client dismisses the registration result. Keeps the
    /// registration screen on display instead of navigating as soon as Firebase signs them in.
    @ObservationIgnored private var isRegistering = false
    @ObservationIgnored private var listenerHandle: NSObjectProtocol?
    @ObservationIgnored private var profileTask: Task<Void, Never>?
    @ObservationIgnored private var currentUser: AuthUser?

    init(firebaseStatus: FirebaseSetup.Status) {
        if firebaseStatus == .configured {
            authService = AuthService()
            state = .restoring
        } else {
            authService = nil
            state = .configurationError(firebaseStatus)
        }
    }

    /// Begins observing Firebase Auth. Safe to call more than once.
    func start() {
        guard let authService, listenerHandle == nil else { return }
        listenerHandle = authService.addStateListener { [weak self] user in
            self?.handleAuthChange(user)
        }
    }

    func signIn(email: String, password: String) async throws(AuthFailure) {
        guard let authService else { throw .unknown }
        loginNotice = nil
        try await authService.signIn(email: email, password: password)
        // Navigation continues from the auth state listener once Firebase reports the user.
    }

    /// Creates a client account, then checks that a coach has a client record with its email.
    ///
    /// The account is created first because only signed-in users may run the lookup. If no
    /// coach has this client, the account is deleted so the email can be used again.
    /// On success, call `finishRegistration()` once the client has seen the result.
    /// Throws `AuthFailure` or `ClientLookupError`.
    func register(email: String, password: String) async throws -> CoachClientMatch {
        guard let authService else { throw AuthFailure.unknown }

        logger.info("Registration started")
        isRegistering = true
        do {
            try await authService.createAccount(email: email, password: password)
            let registeredEmail = authService.currentUser?.email ?? email
            let match = try await clientLookup.findClient(email: registeredEmail)
            logger.info("Registration matched coach=\(match.coachId, privacy: .public) client=\(match.clientId, privacy: .public)")
            return match
        } catch {
            logger.error("Registration failed, rolling back: \(String(describing: error), privacy: .public)")
            await authService.deleteCurrentUser()
            isRegistering = false
            throw error
        }
    }

    /// Continues into the app after a successful registration.
    func finishRegistration() {
        logger.info("Registration finished; loading profile")
        isRegistering = false
        guard let currentUser else { return }
        Task { [clientRegistry] in await clientRegistry.ensureRecord(for: currentUser) }
        loadProfile(for: currentUser)
    }

    func sendPasswordReset(email: String) async throws(AuthFailure) {
        guard let authService else { throw .unknown }
        try await authService.sendPasswordReset(email: email)
    }

    func signOut() {
        profileTask?.cancel()
        // Stop server pushes to this device for the account that's signing out.
        PushRegistration.shared.unregister()
        do {
            try authService?.signOut()
        } catch {
            // Firebase only fails here if the Keychain is unavailable; reset local state anyway
            // so client data is no longer shown.
        }
        currentUser = nil
        state = .signedOut
    }

    /// Re-attempts the profile lookup after a transient failure.
    func retryProfile() {
        guard let currentUser else { return }
        loadProfile(for: currentUser)
    }

    // MARK: - Private

    private func handleAuthChange(_ user: AuthUser?) {
        guard let user else {
            profileTask?.cancel()
            currentUser = nil
            state = .signedOut
            return
        }

        // Firebase can emit repeated events for the same user (e.g. token refresh).
        if user == currentUser, case .signedIn = state { return }
        let isNewUser = user != currentUser
        currentUser = user
        // `register` shows its result first; `finishRegistration` continues from here.
        guard !isRegistering else { return }
        // Saves newly registered clients to `clients/{uid}`, and backfills the record for
        // existing accounts or a sign-up whose write failed.
        if isNewUser {
            Task { [clientRegistry] in await clientRegistry.ensureRecord(for: user) }
        }
        loadProfile(for: user)
    }

    private func loadProfile(for user: AuthUser) {
        profileTask?.cancel()
        state = .loadingProfile

        profileTask = Task { [weak self, profileService] in
            let result: Result<ClientProfile, ClientProfileError>
            do throws(ClientProfileError) {
                result = .success(try await profileService.fetchProfile(for: user))
            } catch {
                result = .failure(error)
            }

            // Ignore results for a user who has since signed out or been replaced.
            guard let self, !Task.isCancelled, self.currentUser == user else { return }

            switch result {
            case .success(let profile):
                self.state = .signedIn(profile)
            case .failure(.notLinked):
                // No coach has this client; return to login with the reason instead of
                // showing a separate "not linked" screen.
                self.signOut()
                self.loginNotice = ClientProfileError.notLinked.errorDescription
            case .failure(let error):
                self.state = .profileUnavailable(error, email: user.email)
            }
        }
    }
}
