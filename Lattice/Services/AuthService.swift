import Foundation
import FirebaseAuth
import OSLog

/// A lightweight, Firebase-independent snapshot of the signed-in user.
struct AuthUser: Equatable, Sendable {
    let uid: String
    let email: String?
}

/// User-facing authentication failures. Messages mirror the Lattice web portal.
enum AuthFailure: LocalizedError, Equatable {
    case invalidCredentials
    case invalidEmail
    case missingEmail
    case missingPassword
    case userDisabled
    case tooManyRequests
    case network
    case notEnabled
    case emailInUse
    case weakPassword
    case unknown

    var errorDescription: String? {
        switch self {
        case .invalidCredentials: "The email or password is incorrect."
        case .invalidEmail: "Enter a valid email address."
        case .missingEmail: "Enter your email address."
        case .missingPassword: "Enter your password."
        case .userDisabled: "This account has been disabled. Contact your coach if you need help."
        case .tooManyRequests: "Too many attempts. Wait a moment and try again."
        case .network: "Network error. Check your connection and try again."
        case .notEnabled: "Email and password sign-in is not enabled for this project."
        case .emailInUse: "An account with this email already exists. Log in instead."
        case .weakPassword: "Password must be at least 8 characters."
        case .unknown: "Something went wrong. Please try again."
        }
    }

    /// Maps a Firebase Auth error to a user-facing failure.
    init(_ error: Error) {
        let nsError = error as NSError
        guard nsError.domain == AuthErrorDomain, let code = AuthErrorCode(rawValue: nsError.code) else {
            self = .unknown
            return
        }

        switch code {
        // `userNotFound` is folded into invalid credentials so the app doesn't reveal
        // which email addresses have accounts.
        case .wrongPassword, .invalidCredential, .userNotFound: self = .invalidCredentials
        case .invalidEmail: self = .invalidEmail
        case .missingEmail: self = .missingEmail
        case .userDisabled: self = .userDisabled
        case .tooManyRequests: self = .tooManyRequests
        case .networkError: self = .network
        case .operationNotAllowed: self = .notEnabled
        case .emailAlreadyInUse: self = .emailInUse
        case .weakPassword: self = .weakPassword
        default: self = .unknown
        }
    }
}

/// Thin wrapper around Firebase Authentication (email and password only).
///
/// Clients create their own accounts in the app (see `RegistrationView`); an account can only see
/// client data once it is linked to a coach's client record. Firebase Auth persists the session in
/// the Keychain, so a signed-in client stays signed in across app launches until they log out.
struct AuthService {
    private var auth: Auth { Auth.auth() }
    private let logger = Logger(subsystem: "Lattice", category: "Registration")

    var currentUser: AuthUser? {
        auth.currentUser.map { AuthUser(uid: $0.uid, email: $0.email) }
    }

    /// Observes sign-in and sign-out events, including the restored session at launch.
    /// Keep the returned handle alive for as long as updates are needed.
    func addStateListener(_ onChange: @escaping @MainActor (AuthUser?) -> Void) -> NSObjectProtocol {
        auth.addStateDidChangeListener { _, user in
            let snapshot = user.map { AuthUser(uid: $0.uid, email: $0.email) }
            MainActor.assumeIsolated { onChange(snapshot) }
        }
    }

    func signIn(email: String, password: String) async throws(AuthFailure) {
        let email = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !email.isEmpty else { throw .missingEmail }
        guard !password.isEmpty else { throw .missingPassword }

        do {
            _ = try await auth.signIn(withEmail: email, password: password)
        } catch {
            throw AuthFailure(error)
        }
    }

    /// Creates an email/password account and signs it in.
    func createAccount(email: String, password: String) async throws(AuthFailure) {
        let email = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !email.isEmpty else { throw .missingEmail }
        guard !password.isEmpty else { throw .missingPassword }

        logger.info("Creating Firebase account for \(email, privacy: .private)")
        do {
            let result = try await auth.createUser(withEmail: email, password: password)
            logger.info("Created Firebase account uid=\(result.user.uid, privacy: .public)")
        } catch {
            let nsError = error as NSError
            logger.error("Firebase account creation failed: domain=\(nsError.domain, privacy: .public) code=\(nsError.code, privacy: .public) \(nsError.localizedDescription, privacy: .public)")
            throw AuthFailure(error)
        }
    }

    /// Deletes the signed-in account. Used to roll back a registration whose email doesn't match
    /// any coach's client, so the email address can be used again.
    func deleteCurrentUser() async {
        guard let user = auth.currentUser else { return }
        do {
            try await user.delete()
            logger.info("Deleted Firebase account uid=\(user.uid, privacy: .public)")
        } catch {
            let nsError = error as NSError
            logger.error("Couldn't delete Firebase account uid=\(user.uid, privacy: .public): code=\(nsError.code, privacy: .public) \(nsError.localizedDescription, privacy: .public)")
        }
    }

    func sendPasswordReset(email: String) async throws(AuthFailure) {
        let email = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !email.isEmpty else { throw .missingEmail }

        do {
            try await auth.sendPasswordReset(withEmail: email)
        } catch {
            let failure = AuthFailure(error)
            // Don't reveal whether an account exists for this address.
            if failure == .invalidCredentials { return }
            throw failure
        }
    }

    func signOut() throws {
        try auth.signOut()
    }
}
