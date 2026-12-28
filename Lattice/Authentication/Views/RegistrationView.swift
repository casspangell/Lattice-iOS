import SwiftUI

/// Client sign-up on the phone with email and password. Registration only succeeds when a coach
/// has already added a client with the same email in the web portal.
struct RegistrationView: View {
    @Environment(SessionStore.self) private var session
    @Environment(\.dismiss) private var dismiss

    @State private var email: String
    @State private var password = ""
    @State private var confirmPassword = ""
    @State private var isPasswordVisible = false
    @State private var isSubmitting = false
    @State private var errorMessage: String?
    @State private var match: CoachClientMatch?
    @FocusState private var focusedField: Field?

    private enum Field: Hashable {
        case email, password, confirmPassword
    }

    /// Matches the web portal's minimum password length.
    private static let minimumPasswordLength = 8

    init(initialEmail: String = "") {
        _email = State(initialValue: initialEmail)
    }

    private var passwordsMatch: Bool { password == confirmPassword }

    /// Only flag a mismatch once the client has started typing the confirmation.
    private var showsMismatch: Bool { !confirmPassword.isEmpty && !passwordsMatch }

    private var canSubmit: Bool {
        !email.trimmingCharacters(in: .whitespaces).isEmpty
            && password.count >= Self.minimumPasswordLength
            && passwordsMatch
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 32) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Create your account")
                            .font(.largeTitle.weight(.semibold))
                            .foregroundStyle(LatticeTheme.primaryText)
                        Text("Use the email address your coach has on file for you.")
                            .font(.body)
                            .foregroundStyle(LatticeTheme.secondaryText)
                    }

                    if let match {
                        clientFound(match)
                    } else {
                        VStack(alignment: .leading, spacing: 20) {
                            emailField
                            passwordField
                            confirmPasswordField

                            if let errorMessage {
                                LatticeErrorMessage(message: errorMessage)
                                    .transition(.opacity)
                            }

                            LatticePrimaryButton(title: "Create Account", isLoading: isSubmitting) {
                                Task { await register() }
                            }
                            .disabled(!canSubmit)
                            .padding(.top, 4)
                        }
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 32)
                .frame(maxWidth: 480)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(LatticeTheme.background.ignoresSafeArea())
            .animation(.easeOut(duration: 0.2), value: errorMessage)
            .animation(.easeOut(duration: 0.2), value: match)
            .toolbar {
                // The account exists once a match is shown; leaving goes through Continue.
                if match == nil {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                            .disabled(isSubmitting)
                    }
                }
            }
        }
        .interactiveDismissDisabled(isSubmitting || match != nil)
    }

    private var emailField: some View {
        LatticeFieldContainer(label: "Email address", isFocused: focusedField == .email) {
            TextField("Email address", text: $email, prompt: latticePrompt("you@example.com"))
                .labelsHidden()
                .textContentType(.username)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.next)
                .focused($focusedField, equals: .email)
                .onSubmit { focusedField = .password }
                .disabled(isSubmitting)
        }
    }

    private var passwordField: some View {
        VStack(alignment: .leading, spacing: 6) {
            LatticeFieldContainer(label: "Password", isFocused: focusedField == .password) {
                Group {
                    if isPasswordVisible {
                        TextField("Password", text: $password, prompt: latticePrompt("At least 8 characters"))
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    } else {
                        SecureField("Password", text: $password, prompt: latticePrompt("At least 8 characters"))
                    }
                }
                .labelsHidden()
                .textContentType(.newPassword)
                .submitLabel(.next)
                .focused($focusedField, equals: .password)
                .onSubmit { focusedField = .confirmPassword }
                .disabled(isSubmitting)
            } accessory: {
                Button {
                    isPasswordVisible.toggle()
                } label: {
                    Image(systemName: isPasswordVisible ? "eye.slash" : "eye")
                        .foregroundStyle(LatticeTheme.secondaryText)
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isPasswordVisible ? "Hide password" : "Show password")
            }

            Text("Use at least 8 characters.")
                .font(.footnote)
                .foregroundStyle(LatticeTheme.secondaryText)
        }
    }

    private var confirmPasswordField: some View {
        VStack(alignment: .leading, spacing: 6) {
            LatticeFieldContainer(label: "Confirm password", isFocused: focusedField == .confirmPassword) {
                Group {
                    // Shares the visibility toggle on the password field above.
                    if isPasswordVisible {
                        TextField("Confirm password", text: $confirmPassword, prompt: latticePrompt("Re-enter your password"))
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    } else {
                        SecureField("Confirm password", text: $confirmPassword, prompt: latticePrompt("Re-enter your password"))
                    }
                }
                .labelsHidden()
                .textContentType(.newPassword)
                .submitLabel(.go)
                .focused($focusedField, equals: .confirmPassword)
                .onSubmit { Task { await register() } }
                .disabled(isSubmitting)
            }

            if showsMismatch {
                Text("Passwords don't match.")
                    .font(.footnote)
                    .foregroundStyle(LatticeTheme.error)
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.2), value: showsMismatch)
    }

    private func clientFound(_ match: CoachClientMatch) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            Label {
                VStack(alignment: .leading, spacing: 4) {
                    Text(match.firstName.isEmpty ? "Welcome!" : "Welcome, \(match.firstName)!")
                        .font(.headline)
                    Text("Your account has been created and matched to the client profile your coach set up for \(email.trimmingCharacters(in: .whitespaces)).")
                }
                .foregroundStyle(LatticeTheme.primaryText)
            } icon: {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(LatticeTheme.secondaryAccent)
            }
            .font(.body)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(LatticeTheme.inputBackground, in: .rect(cornerRadius: LatticeTheme.cornerRadius))
            .overlay {
                RoundedRectangle(cornerRadius: LatticeTheme.cornerRadius)
                    .strokeBorder(LatticeTheme.border)
            }

            LatticePrimaryButton(title: "Continue") {
                session.finishRegistration()
            }
        }
    }

    private func register() async {
        guard canSubmit, !isSubmitting else { return }
        focusedField = nil
        errorMessage = nil
        isSubmitting = true
        defer { isSubmitting = false }

        do {
            match = try await session.register(email: email, password: password)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

#Preview {
    RegistrationView()
        .environment(SessionStore(firebaseStatus: .missingConfigurationFile))
}
