import SwiftUI

/// A message preview in a list: sender, timestamp, subject and, optionally, the start of the
/// body. New (unread) coach messages are highlighted in light orange. Tapping a row opens
/// `MessageDetailView`, which shows the whole message and marks it read; showing the row never
/// does.
struct MessageRowView: View {
    @Environment(DashboardStore.self) private var dashboard

    let message: ClientMessage
    /// The Messages tab shows only the subject; the Home card also previews the body.
    var showsBody = true
    var bodyLineLimit = 3
    /// Shows a marker when the client has replied to this message.
    var isReplied = false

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
                if isReplied {
                    Image(systemName: "arrowshape.turn.up.left.fill")
                        .font(.caption)
                        .foregroundStyle(LatticeTheme.newMessage)
                        .accessibilityLabel("Replied")
                }
                Spacer(minLength: 8)
                if let date = message.date {
                    Text(date, format: .dateTime.month(.abbreviated).day().hour().minute())
                        .font(.caption)
                        .foregroundStyle(LatticeTheme.secondaryText)
                }
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(LatticeTheme.secondaryText)
                    .accessibilityHidden(true)
            }

            if showsBody {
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
            } else {
                // Subject only. Messages without one fall back to the body's first line.
                Text(message.subject ?? message.body)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(LatticeTheme.primaryText)
                    .lineLimit(1)
            }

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
        .accessibilityHint("Opens the message")
    }

    private var isNew: Bool { message.isUnreadFromCoach }

    private var senderName: String {
        message.senderName(coachName: dashboard.profile.coachName)
    }
}

extension ClientMessage {
    /// "You", or the coach's name.
    func senderName(coachName: String?) -> String {
        switch sender {
        case .owner: coachName ?? String(localized: "Your coach")
        case .client: String(localized: "You")
        }
    }
}

/// Navigation value for opening a message.
struct MessageRoute: Hashable {
    let id: ClientMessage.ID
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
