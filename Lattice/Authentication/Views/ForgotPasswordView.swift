import SwiftUI

/// Sends a Firebase password reset email.
struct ForgotPasswordView: View {
    @Environment(SessionStore.self) private var session
    @Environment(\.dismiss) private var dismiss

    @State private var email: String
    @State private var isSending = false
    @State private var errorMessage: String?
    @State private var didSend = false
    @FocusState private var isEmailFocused: Bool

    init(initialEmail: String = "") {
        _email = State(initialValue: initialEmail)
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 24) {
                Text("Enter the email address for your Lattice account and we'll send you a link to reset your password.")
                    .font(.body)
                    .foregroundStyle(LatticeTheme.secondaryText)

                if didSend {
                    confirmation
                } else {
                    LatticeFieldContainer(label: "Email address", isFocused: isEmailFocused) {
                        TextField("Email address", text: $email, prompt: latticePrompt("you@example.com"))
                            .labelsHidden()
                            .textContentType(.username)
                            .keyboardType(.emailAddress)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .submitLabel(.send)
                            .focused($isEmailFocused)
                            .onSubmit { Task { await sendReset() } }
                            .disabled(isSending)
                    }

                    if let errorMessage {
                        LatticeErrorMessage(message: errorMessage)
                    }

                    LatticePrimaryButton(title: "Send Reset Link", isLoading: isSending) {
                        Task { await sendReset() }
                    }
                    .disabled(email.trimmingCharacters(in: .whitespaces).isEmpty)
                }

                Spacer()
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(LatticeTheme.background.ignoresSafeArea())
            .navigationTitle("Reset Password")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(didSend ? "Done" : "Cancel") { dismiss() }
                        .tint(LatticeTheme.secondaryAccent)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .preferredColorScheme(.dark)
    }

    private var confirmation: some View {
        Label {
            Text("If an account exists for \(email.trimmingCharacters(in: .whitespaces)), a password reset link is on its way. Check your inbox and spam folder.")
                .foregroundStyle(LatticeTheme.primaryText)
        } icon: {
            Image(systemName: "envelope.badge")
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
    }

    private func sendReset() async {
        guard !isSending else { return }
        isEmailFocused = false
        errorMessage = nil
        isSending = true
        defer { isSending = false }

        do {
            try await session.sendPasswordReset(email: email)
            didSend = true
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

#Preview {
    ForgotPasswordView(initialEmail: "client@example.com")
        .environment(SessionStore(firebaseStatus: .missingConfigurationFile))
}
