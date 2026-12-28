import SwiftUI

/// The client's messages with their coach: unread coach messages first, then everything else,
/// each group newest first.
///
/// Tap a message to open it, which marks it read. Swipe left to archive it (on this device), or
/// right to keep a coach message as new / mark it read. A toolbar toggle switches to archived
/// messages, where swiping left restores them.
struct MessagesView: View {
    @Environment(MessagesStore.self) private var store
    @State private var showsArchived = false
    @State private var path: [MessageRoute] = []

    private var shownMessages: [ClientMessage] {
        Self.unreadFirst(showsArchived ? store.archivedMessages : store.inboxMessages)
    }

    /// Unread coach messages on top, then the rest; newest first within each group.
    /// `messages` is oldest first, so reversing gives newest first and the partition keeps that.
    private static func unreadFirst(_ messages: [ClientMessage]) -> [ClientMessage] {
        let newestFirst = messages.reversed()
        return newestFirst.filter(\.isUnreadFromCoach) + newestFirst.filter { !$0.isUnreadFromCoach }
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 10) {
                        if store.state == .loaded, !shownMessages.isEmpty {
                            ForEach(shownMessages) { message in
                                row(for: message)
                                    .id(message.id)
                            }
                        } else if store.state == .loaded, showsArchived {
                            LatticeCard {
                                CardMessage(systemImage: "archivebox", message: String(localized: "No archived messages."))
                            }
                        } else if store.state == .loaded, !store.messages.isEmpty {
                            LatticeCard {
                                CardMessage(
                                    systemImage: "tray",
                                    message: String(localized: "You're all caught up. Archived messages are in the archive.")
                                )
                            }
                        } else {
                            LatticeCard { MessagesStatusView() }
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                    .frame(maxWidth: 600)
                    .frame(maxWidth: .infinity)
                    .animation(.easeInOut(duration: 0.25), value: shownMessages)
                }
                // Lets rows in this ScrollView reveal swipe actions, one row at a time.
                .swipeActionsContainer()
                .onChange(of: store.inboxMessages.last?.id) { _, newest in
                    // New messages arrive at the top; bring them into view.
                    guard newest != nil, !showsArchived, let first = shownMessages.first else { return }
                    withAnimation { proxy.scrollTo(first.id, anchor: .top) }
                }
            }
            .background(LatticeTheme.background.ignoresSafeArea())
            .navigationTitle(showsArchived ? "Archived" : "Messages")
            .navigationDestination(for: MessageRoute.self) { route in
                MessageDetailView(messageID: route.id)
            }
            .onChange(of: MessageNotifier.shared.openedMessageID, initial: true) { _, id in
                // Opened from a notification: show that message.
                guard let id else { return }
                MessageNotifier.shared.openedMessageID = nil
                if let message = store.message(withID: id) {
                    showsArchived = store.archivedIDs.contains(message.id)
                }
                path = [MessageRoute(id: id)]
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        withAnimation { showsArchived.toggle() }
                    } label: {
                        Label(
                            showsArchived ? "Show Inbox" : "Show Archived",
                            systemImage: showsArchived ? "tray" : "archivebox"
                        )
                    }
                }
            }
        }
    }

    private func row(for message: ClientMessage) -> some View {
        NavigationLink(value: MessageRoute(id: message.id)) {
            MessageRowView(message: message, showsBody: false, isReplied: store.repliedIDs.contains(message.id))
        }
        .buttonStyle(CardButtonStyle())
            // Long press: the same actions as the swipes, in a menu.
            .contentShape(.contextMenuPreview, .rect(cornerRadius: 14))
            .contextMenu { contextMenuActions(for: message) }
            // Swipe left: archive, or restore when viewing the archive.
            .swipeActions(edge: .trailing) {
                if showsArchived {
                    Button { store.unarchive(message) } label: {
                        Label("Unarchive", systemImage: "tray.and.arrow.up")
                    }
                    .tint(LatticeTheme.accent)
                } else {
                    Button { store.archive(message) } label: {
                        Label("Archive", systemImage: "archivebox")
                    }
                    .tint(LatticeTheme.accent)
                }
            }
            // Swipe right: keep a read coach message as new, or mark a new one read. Only coach
            // messages have a read state for the client.
            .swipeActions(edge: .leading) {
                if message.sender == .owner {
                    if message.isUnreadFromCoach {
                        Button { store.markRead(message) } label: {
                            Label("Mark as Read", systemImage: "envelope.open")
                        }
                        .tint(LatticeTheme.secondaryAccent)
                    } else {
                        Button { store.keepAsNew(message) } label: {
                            Label("Keep as New", systemImage: "envelope.badge")
                        }
                        .tint(LatticeTheme.keepAsNew)
                    }
                }
            }
    }

    /// Mark as Read, Keep as New and Archive. Only coach messages have a read state, so the
    /// first two are offered for those only, and each is disabled when it wouldn't change anything.
    /// In the archive, Archive becomes Unarchive.
    @ViewBuilder
    private func contextMenuActions(for message: ClientMessage) -> some View {
        if message.sender == .owner {
            Button { store.markRead(message) } label: {
                Label("Mark as Read", systemImage: "envelope.open")
            }
            .disabled(!message.isUnreadFromCoach)

            Button { store.keepAsNew(message) } label: {
                Label("Keep as New", systemImage: "envelope.badge")
            }
            .disabled(message.isUnreadFromCoach)
        }

        if showsArchived {
            Button { store.unarchive(message) } label: {
                Label("Unarchive", systemImage: "tray.and.arrow.up")
            }
        } else {
            Button { store.archive(message) } label: {
                Label("Archive", systemImage: "archivebox")
            }
        }
    }
}

#Preview {
    MessagesView()
        .environment(MessagesStore.preview)
        .environment(DashboardStore.preview)
        .preferredColorScheme(.dark)
}
