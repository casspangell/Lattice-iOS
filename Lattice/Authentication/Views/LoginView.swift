import SwiftUI

/// Email and password sign-in for clients whose accounts were created through the web portal.
/// New clients can create an account from here (see `RegistrationView`).
struct LoginView: View {
    @Environment(SessionStore.self) private var session

    @State private var email = ""
    @State private var password = ""
    @State private var isPasswordVisible = false
    @State private var isSigningIn = false
    @State private var errorMessage: String?
    @State private var isShowingPasswordReset = false
    @State private var isShowingRegistration = false
    @FocusState private var focusedField: Field?

    private enum Field: Hashable {
        case email, password
    }

    private var canSubmit: Bool {
        !email.trimmingCharacters(in: .whitespaces).isEmpty && !password.isEmpty
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                LatticeLogo()
                    .padding(.top, 48)

                VStack(alignment: .leading, spacing: 8) {
                    Text("Welcome")
                        .font(.largeTitle.weight(.semibold))
                        .foregroundStyle(LatticeTheme.primaryText)
                    Text("Sign in with the account your coach set up for you.")
                        .font(.body)
                        .foregroundStyle(LatticeTheme.secondaryText)
                }

                VStack(alignment: .leading, spacing: 20) {
                    emailField
                    passwordField

                    Button("Forgot password?") {
                        isShowingPasswordReset = true
                    }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(LatticeTheme.secondaryAccent)
                    .frame(maxWidth: .infinity, alignment: .trailing)

                    if let message = errorMessage ?? session.loginNotice {
                        LatticeErrorMessage(message: message)
                            .transition(.opacity)
                    }

                    LatticePrimaryButton(title: "Log In", isLoading: isSigningIn) {
                        Task { await signIn() }
                    }
                    .disabled(!canSubmit)
                    .padding(.top, 4)

                    VStack(alignment: .center, spacing: 4) {
                        Text("Don't have an account yet?")
                            .foregroundStyle(LatticeTheme.secondaryText)
                            .multilineTextAlignment(.center)
                        Button("Register Now") {
                            isShowingRegistration = true
                        }
                        .fontWeight(.medium)
                        .foregroundStyle(LatticeTheme.secondaryAccent)
                    }
                    .font(.subheadline)
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 32)
            .frame(maxWidth: 480)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(LatticeTheme.background.ignoresSafeArea())
        .animation(.easeOut(duration: 0.2), value: errorMessage)
        .sheet(isPresented: $isShowingPasswordReset) {
            ForgotPasswordView(initialEmail: email)
        }
        .sheet(isPresented: $isShowingRegistration) {
            RegistrationView(initialEmail: email)
        }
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
                .disabled(isSigningIn)
        }
    }

    private var passwordField: some View {
        LatticeFieldContainer(label: "Password", isFocused: focusedField == .password) {
            Group {
                if isPasswordVisible {
                    TextField("Password", text: $password, prompt: latticePrompt("Enter your password"))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } else {
                    SecureField("Password", text: $password, prompt: latticePrompt("Enter your password"))
                }
            }
            .labelsHidden()
            .textContentType(.password)
            .submitLabel(.go)
            .focused($focusedField, equals: .password)
            .onSubmit { Task { await signIn() } }
            .disabled(isSigningIn)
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
    }

    private func signIn() async {
        guard canSubmit, !isSigningIn else { return }
        focusedField = nil
        errorMessage = nil
        isSigningIn = true
        defer { isSigningIn = false }

        do {
            try await session.signIn(email: email, password: password)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

#Preview {
    LoginView()
        .environment(SessionStore(firebaseStatus: .missingConfigurationFile))
}
