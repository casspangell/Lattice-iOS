import SwiftUI

/// One message: sender, timestamp, subject and body. New (unread) coach messages are
/// highlighted in light orange.
/// When `marksAsRead` is set, the row reports when it's shown so the message is marked read.
struct MessageRowView: View {
    @Environment(MessagesStore.self) private var store
    @Environment(DashboardStore.self) private var dashboard

    let message: ClientMessage
    /// Dashboard previews truncate long messages; the Messages tab shows them in full.
    var bodyLineLimit: Int? = nil
    /// Only the Messages tab marks messages read. The dashboard preview leaves them unread so
    /// the unread count stays visible until the client opens the conversation.
    var marksAsRead = false
    /// Keeps the new highlight on a message that was just marked read, so it doesn't vanish
    /// while the client is still looking at it.
    var highlightsAsNew = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if isNew {
                    Circle()
                        .fill(LatticeTheme.newMessage)
                        .frame(width: 8, height: 8)
                        .accessibilityLabel("New")
                }
                Text(senderName)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(message.sender == .owner ? LatticeTheme.secondaryAccent : LatticeTheme.primaryText)
                Spacer(minLength: 8)
                if let date = message.date {
                    Text(date, format: .dateTime.month(.abbreviated).day().hour().minute())
                        .font(.caption)
                        .foregroundStyle(LatticeTheme.secondaryText)
                }
            }

            if let subject = message.subject {
                Text(subject)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(LatticeTheme.primaryText)
            }

            Text(message.body)
                .font(.subheadline)
                .foregroundStyle(message.subject == nil ? LatticeTheme.primaryText : LatticeTheme.secondaryText)
                .lineLimit(bodyLineLimit)
                .fixedSize(horizontal: false, vertical: true)

            if message.sender == .client, message.status == "failed" {
                Label("Not delivered", systemImage: "exclamationmark.circle")
                    .font(.caption)
                    .foregroundStyle(LatticeTheme.error)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 14)
                .fill(isNew ? LatticeTheme.newMessage.opacity(0.26) : LatticeTheme.background.opacity(0.6))
        }
        .overlay {
            if isNew {
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(LatticeTheme.newMessage.opacity(0.8))
            }
        }
        .animation(.easeInOut(duration: 0.25), value: isNew)
        .accessibilityElement(children: .combine)
        .onAppear {
            if marksAsRead { store.messageDisplayed(message) }
        }
    }

    private var isNew: Bool { message.isUnreadFromCoach || highlightsAsNew }

    private var senderName: String {
        switch message.sender {
        case .owner: dashboard.profile.coachName ?? String(localized: "Your coach")
        case .client: String(localized: "You")
        }
    }
}

/// Loading, error and empty states shared by the dashboard card and the Messages tab.
/// Renders nothing once messages are loaded and non-empty.
struct MessagesStatusView: View {
    @Environment(MessagesStore.self) private var store

    var body: some View {
        switch store.state {
        case .loading:
            CardLoading()
        case .failed(let error):
            VStack(alignment: .leading, spacing: 12) {
                CardMessage(systemImage: "exclamationmark.triangle", message: error.localizedDescription)
                if error != .notLinked {
                    Button("Try Again") { store.retry() }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(LatticeTheme.secondaryAccent)
                }
            }
        case .loaded where store.messages.isEmpty:
            CardMessage(
                systemImage: "bubble.left.and.bubble.right",
                message: String(localized: "No messages yet. Messages from your coach will appear here.")
            )
        case .loaded:
            EmptyView()
        }
    }
}
