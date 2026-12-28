import SwiftUI

/// The client's conversation with their coach, oldest first. Read-only: sending messages is a
/// later phase.
///
/// Swipe a message left to archive it (on this device), or right to keep a coach message as
/// new. A toolbar toggle switches to archived messages, where swiping left restores them.
struct MessagesView: View {
    @Environment(MessagesStore.self) private var store
    @State private var showsArchived = false
    /// Messages that were new during this visit to the tab. They stay highlighted until the
    /// client leaves the tab, even though they're marked read as soon as they're shown.
    @State private var newThisVisit: Set<ClientMessage.ID> = []

    private var shownMessages: [ClientMessage] {
        showsArchived ? store.archivedMessages : store.inboxMessages
    }

    var body: some View {
        NavigationStack {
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
                .defaultScrollAnchor(.bottom)
                .onChange(of: store.inboxMessages.last?.id) { _, newest in
                    // Follow new messages as they arrive.
                    guard let newest, !showsArchived else { return }
                    withAnimation { proxy.scrollTo(newest, anchor: .bottom) }
                }
            }
            .background(LatticeTheme.background.ignoresSafeArea())
            .onAppear { rememberNewMessages() }
            .onChange(of: store.messages) { rememberNewMessages() }
            .onDisappear { newThisVisit.removeAll() }
            .navigationTitle(showsArchived ? "Archived" : "Messages")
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

    private func rememberNewMessages() {
        newThisVisit.formUnion(store.messages.filter(\.isUnreadFromCoach).map(\.id))
    }

    private func row(for message: ClientMessage) -> some View {
        // Archived messages aren't marked read automatically.
        MessageRowView(
            message: message,
            marksAsRead: !showsArchived,
            highlightsAsNew: newThisVisit.contains(message.id)
        )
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
            // Swipe right: keep a coach message as new, or mark a kept message read. Only coach
            // messages have a read state for the client.
            .swipeActions(edge: .leading) {
                if message.sender == .owner {
                    if store.keptNewIDs.contains(message.id) {
                        Button {
                            newThisVisit.remove(message.id)
                            store.markRead(message)
                        } label: {
                            Label("Mark as Read", systemImage: "envelope.open")
                        }
                        .tint(LatticeTheme.secondaryAccent)
                    } else {
                        Button { store.keepAsNew(message) } label: {
                            Label("Keep as New", systemImage: "envelope.badge")
                        }
                        .tint(LatticeTheme.newMessage)
                    }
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
