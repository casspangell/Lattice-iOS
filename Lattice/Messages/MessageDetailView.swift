import SwiftUI

/// One message in full. Opening a new coach message marks it read.
///
/// Looks the message up by ID in `MessagesStore`, so status changes from the listener appear
/// here too.
struct MessageDetailView: View {
    @Environment(MessagesStore.self) private var store
    @Environment(DashboardStore.self) private var dashboard

    let messageID: ClientMessage.ID

    @State private var isReplying = false

    var body: some View {
        Group {
            if let message = store.message(withID: messageID) {
                ScrollView {
                    content(for: message)
                        .padding(20)
                        .frame(maxWidth: 600)
                        .frame(maxWidth: .infinity)
                }
                .toolbar { toolbar(for: message) }
                .sheet(isPresented: $isReplying) {
                    ReplyComposerView(original: message)
                }
            } else {
                ContentUnavailableView(
                    "Message unavailable",
                    systemImage: "envelope",
                    description: Text("This message is no longer available.")
                )
                .foregroundStyle(LatticeTheme.secondaryText)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(LatticeTheme.background.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .task(id: messageID) {
            // Opening the message is what marks it read.
            if let message = store.message(withID: messageID) {
                store.markRead(message)
            }
        }
    }

    private func content(for message: ClientMessage) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text(message.subject ?? String(localized: "Message"))
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(LatticeTheme.primaryText)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 8) {
                    Text(message.senderName(coachName: dashboard.profile.coachName))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(message.sender == .owner ? LatticeTheme.secondaryAccent : LatticeTheme.primaryText)
                    if let date = message.date {
                        Text(date, format: .dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute())
                            .font(.subheadline)
                            .foregroundStyle(LatticeTheme.secondaryText)
                    }
                }
            }

            Divider().overlay(LatticeTheme.border)

            Text(message.body)
                .font(.body)
                .foregroundStyle(LatticeTheme.primaryText)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)

            if message.sender == .client, message.status == "failed" {
                Label("Not delivered", systemImage: "exclamationmark.circle")
                    .font(.footnote)
                    .foregroundStyle(LatticeTheme.error)
            }

            let replies = store.replies(to: message)
            if !replies.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(replies) { reply in
                        ReplyBubble(reply: reply)
                    }
                }
                .padding(.top, 16)
            }

            // Any message can be replied to; replies always go to the coach.
            Button {
                isReplying = true
            } label: {
                Label("Reply", systemImage: "arrowshape.turn.up.left")
                    .font(.body.weight(.semibold))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .tint(LatticeTheme.accent)
            .padding(.top, 32)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ToolbarContentBuilder
    private func toolbar(for message: ClientMessage) -> some ToolbarContent {
        // Keep as New and Archive side by side in one group on the right.
        ToolbarItemGroup(placement: .topBarTrailing) {
            // Always reachable, even when a long message pushes the bottom button off screen.
            Button {
                isReplying = true
            } label: {
                Label("Reply", systemImage: "arrowshape.turn.up.left")
                    .foregroundStyle(LatticeTheme.secondaryAccent)
            }
            .tint(LatticeTheme.secondaryAccent)
            if message.sender == .owner {
                Button {
                    store.keepAsNew(message)
                } label: {
                    Label("Keep as New", systemImage: "envelope.badge")
                        .foregroundStyle(LatticeTheme.keepAsNew)
                }
                .tint(LatticeTheme.keepAsNew)
                .disabled(message.isUnreadFromCoach)
            }
            if store.archivedIDs.contains(message.id) {
                Button { store.unarchive(message) } label: {
                    Label("Unarchive", systemImage: "tray.and.arrow.up")
                        .foregroundStyle(LatticeTheme.newMessage)
                }
                .tint(LatticeTheme.newMessage)
            } else {
                Button { store.archive(message) } label: {
                    Label("Archive", systemImage: "archivebox")
                        .foregroundStyle(LatticeTheme.newMessage)
                }
                .tint(LatticeTheme.newMessage)
            }
        }
    }
}

/// A reply the client sent, shown under the message it answers.
private struct ReplyBubble: View {
    let reply: ClientMessage

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Label("You replied", systemImage: "arrowshape.turn.up.left.fill")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(LatticeTheme.secondaryAccent)
                Spacer(minLength: 0)
                if let date = reply.date {
                    Text(date, format: .dateTime.month(.abbreviated).day().hour().minute())
                        .font(.footnote)
                        .foregroundStyle(LatticeTheme.secondaryText)
                } else {
                    // Not confirmed by the server yet.
                    Text("Sending…")
                        .font(.footnote)
                        .foregroundStyle(LatticeTheme.secondaryText)
                }
            }

            Text(reply.body)
                .font(.body)
                .foregroundStyle(LatticeTheme.secondaryAccent)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)

            if reply.status == "failed" {
                Label("Not delivered", systemImage: "exclamationmark.circle")
                    .font(.footnote)
                    .foregroundStyle(LatticeTheme.error)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LatticeTheme.cardBackground, in: .rect(cornerRadius: LatticeTheme.cornerRadius))
        .overlay {
            RoundedRectangle(cornerRadius: LatticeTheme.cornerRadius)
                .stroke(LatticeTheme.border)
        }
        // Indent replies under the message they answer.
        .padding(.leading, 20)
        .accessibilityElement(children: .combine)
    }
}

/// Composes and sends the client's reply to a coach message.
struct ReplyComposerView: View {
    @Environment(MessagesStore.self) private var store
    @Environment(DashboardStore.self) private var dashboard
    @Environment(\.dismiss) private var dismiss

    let original: ClientMessage

    @State private var text = ""
    @State private var isSending = false
    @State private var error: MessageServiceError?
    @FocusState private var isFocused: Bool

    private var trimmedText: String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    // Replies always go to the coach, even when replying to the client's own message.
                    Text("To \(dashboard.profile.coachName ?? String(localized: "Your coach"))")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(LatticeTheme.secondaryAccent)
                    let subject = MessagesStore.replySubject(for: original.subject)
                    if !subject.isEmpty {
                        Text(subject)
                            .font(.subheadline)
                            .foregroundStyle(LatticeTheme.secondaryText)
                    }
                }

                TextEditor(text: $text)
                    .focused($isFocused)
                    .scrollContentBackground(.hidden)
                    .foregroundStyle(LatticeTheme.primaryText)
                    .padding(8)
                    .background(LatticeTheme.inputBackground, in: .rect(cornerRadius: LatticeTheme.cornerRadius))
                    .overlay {
                        RoundedRectangle(cornerRadius: LatticeTheme.cornerRadius)
                            .stroke(LatticeTheme.border)
                    }
                    .disabled(isSending)
                    .accessibilityLabel("Reply")

                if let error {
                    Label(error.sendDescription, systemImage: "exclamationmark.circle")
                        .font(.footnote)
                        .foregroundStyle(LatticeTheme.error)
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(LatticeTheme.background.ignoresSafeArea())
            .navigationTitle("Reply")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                        .disabled(isSending)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isSending {
                        ProgressView()
                    } else {
                        Button("Send", systemImage: "paperplane.fill") { send() }
                            .disabled(trimmedText.isEmpty)
                    }
                }
            }
            .onAppear { isFocused = true }
        }
        .interactiveDismissDisabled(isSending || !trimmedText.isEmpty)
    }

    private func send() {
        isSending = true
        error = nil
        Task {
            do {
                try await store.reply(to: original, body: trimmedText)
                dismiss()
            } catch {
                self.error = error as? MessageServiceError ?? .failed
            }
            isSending = false
        }
    }
}

private extension MessageServiceError {
    /// Wording for a failed send rather than a failed load.
    var sendDescription: String {
        switch self {
        case .notSignedIn: String(localized: "Your session has ended. Sign in again to reply.")
        case .notLinked: String(localized: "Your account isn't connected to a coach yet, so you can't reply.")
        case .permissionDenied: String(localized: "Your reply couldn't be sent from your account. Contact your coach if this continues.")
        case .failed: String(localized: "Your reply couldn't be sent. Check your connection and try again.")
        }
    }
}

#Preview {
    NavigationStack {
        MessageDetailView(messageID: "m1")
    }
    .environment(MessagesStore.preview)
    .environment(DashboardStore.preview)
    .preferredColorScheme(.dark)
}
