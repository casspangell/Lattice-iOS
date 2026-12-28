import SwiftUI

/// One message in full. Opening a new coach message marks it read.
///
/// Looks the message up by ID in `MessagesStore`, so status changes from the listener appear
/// here too.
struct MessageDetailView: View {
    @Environment(MessagesStore.self) private var store
    @Environment(DashboardStore.self) private var dashboard

    let messageID: ClientMessage.ID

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
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ToolbarContentBuilder
    private func toolbar(for message: ClientMessage) -> some ToolbarContent {
        // Keep as New and Archive side by side in one group on the right.
        ToolbarItemGroup(placement: .topBarTrailing) {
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

#Preview {
    NavigationStack {
        MessageDetailView(messageID: "m1")
    }
    .environment(MessagesStore.preview)
    .environment(DashboardStore.preview)
    .preferredColorScheme(.dark)
}
