import SwiftUI

// Demos of the Messages tab, mirroring `MessagesView`, `MessageRowView`, `MessageDetailView`
// and `ReplyComposerView`. Points passed to `DemoTouch` are in the 240 × 420 screen's
// coordinates and match the fixed layouts below.

// MARK: - Shared pieces

/// A sample inbox message.
struct InboxMessage: Identifiable, Equatable {
    let id: Int
    let subject: LocalizedStringKey
    let date: String
    var isNew: Bool
    var isReplied = false

    static func == (lhs: InboxMessage, rhs: InboxMessage) -> Bool {
        lhs.id == rhs.id && lhs.isNew == rhs.isNew && lhs.isReplied == rhs.isReplied
    }

    static var weekThree: InboxMessage { InboxMessage(id: 0, subject: "Week 3 check-in", date: "Dec 27, 9:41 AM", isNew: true) }
    static var newPlan: InboxMessage { InboxMessage(id: 1, subject: "Your new plan is ready", date: "Dec 26, 4:15 PM", isNew: true) }
    static var hydration: InboxMessage { InboxMessage(id: 2, subject: "Hydration tips", date: "Dec 22, 8:02 AM", isNew: false) }
}

/// A swipe action revealed behind a row.
struct MockSwipeAction {
    let title: LocalizedStringKey
    let icon: String
    let tint: Color
    let edge: HorizontalEdge
}

/// A Messages-tab row, like `MessageRowView` with `showsBody: false`: sender, replied marker,
/// date and subject. New coach messages are tinted orange with a dot. 216 × 50.
struct MockInboxRow: View {
    let message: InboxMessage
    var isPressed = false
    /// Revealed swipe action, if the row is swiped open.
    var swipeAction: MockSwipeAction?

    private var offset: CGFloat {
        guard let swipeAction else { return 0 }
        return swipeAction.edge == .trailing ? -76 : 76
    }

    var body: some View {
        ZStack(alignment: swipeAction?.edge == .leading ? .leading : .trailing) {
            if let swipeAction {
                VStack(spacing: 3) {
                    Image(systemName: swipeAction.icon)
                        .font(.system(size: 13))
                    Text(swipeAction.title)
                        .font(.system(size: 8, weight: .semibold))
                }
                .foregroundStyle(.white)
                .frame(width: 64, height: 50)
                .background(swipeAction.tint, in: .rect(cornerRadius: 10))
                .transition(.opacity)
            }

            row
                .offset(x: offset)
        }
        .frame(height: 50)
    }

    private var row: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                if message.isNew {
                    Circle()
                        .fill(LatticeTheme.newMessage)
                        .frame(width: 6, height: 6)
                }
                Text(verbatim: "Jordan Lee")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(LatticeTheme.secondaryAccent)
                if message.isReplied {
                    Image(systemName: "arrowshape.turn.up.left.fill")
                        .font(.system(size: 8))
                        .foregroundStyle(LatticeTheme.newMessage)
                }
                Spacer(minLength: 4)
                Text(verbatim: message.date)
                    .font(.system(size: 9))
                    .foregroundStyle(LatticeTheme.secondaryText)
                Image(systemName: "chevron.right")
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(LatticeTheme.secondaryText)
            }
            Text(message.subject)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(LatticeTheme.primaryText)
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: 50)
        .background {
            RoundedRectangle(cornerRadius: 10)
                .fill(message.isNew ? LatticeTheme.newMessage.opacity(0.26) : LatticeTheme.background.opacity(0.6))
                .background(LatticeTheme.background, in: .rect(cornerRadius: 10))
        }
        .overlay {
            if message.isNew {
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(LatticeTheme.newMessage.opacity(0.8))
            }
        }
        .scaleEffect(isPressed ? 0.98 : 1)
        .opacity(isPressed ? 0.85 : 1)
    }
}

/// The Messages list: archive toggle at top right (y 4–28), large title (y 28–60) and rows
/// starting at y 70, 50 tall with 8 spacing (row centers 95, 153, 211).
struct MockMessagesList: View {
    var showsArchived = false
    let messages: [InboxMessage]
    var pressedID: Int?
    var swipe: (id: Int, action: MockSwipeAction)?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Spacer()
                Image(systemName: showsArchived ? "tray" : "archivebox")
                    .font(.system(size: 14))
                    .foregroundStyle(LatticeTheme.accent)
                    .frame(width: 24, height: 24)
            }
            .padding(.top, 4)

            Text(showsArchived ? "Archived" : "Messages")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(LatticeTheme.primaryText)
                .frame(height: 32, alignment: .leading)

            VStack(spacing: 8) {
                ForEach(messages) { message in
                    MockInboxRow(
                        message: message,
                        isPressed: message.id == pressedID,
                        swipeAction: swipe?.id == message.id ? swipe?.action : nil
                    )
                    .transition(.move(edge: .leading).combined(with: .opacity))
                }
            }
            .padding(.top, 10)
        }
        .padding(.horizontal, 12)
    }
}

// MARK: - Reading and replying

/// Open a new message, reply to it, and see the reply under the message.
struct MessagesDemo: View {
    let phase: Int

    static var captions: [LocalizedStringResource] {
        [
            "New messages from your coach are highlighted in orange and listed first.",
            "Tap a message to open it.",
            "Opening a message marks it as read.",
            "Tap Reply to answer your coach.",
            "Your reply goes to your coach. Write your message…",
            "…then tap Send.",
            "Your reply appears under the original message.",
        ]
    }

    private var touch: DemoTouch {
        switch phase {
        case 1: DemoTouch(point: CGPoint(x: 140, y: 95))
        case 2: .hidden(at: CGPoint(x: 140, y: 95))
        case 3: DemoTouch(point: CGPoint(x: 120, y: 192))
        case 4: .hidden(at: CGPoint(x: 120, y: 192))
        case 5: DemoTouch(point: CGPoint(x: 214, y: 38))
        case 6: .hidden(at: CGPoint(x: 214, y: 38))
        default: .hidden(at: CGPoint(x: 140, y: 95))
        }
    }

    private var showsComposer: Bool { phase == 4 || phase == 5 }

    var body: some View {
        DemoScreen(tab: .messages, badge: phase >= 2 ? 1 : 2, touch: touch) {
            ZStack(alignment: .topLeading) {
                MockMessagesList(
                    messages: [InboxMessage.weekThree, .newPlan, .hydration],
                    pressedID: phase == 1 ? 0 : nil
                )

                if phase >= 2 {
                    MockMessageDetail(hasReplied: phase >= 6)
                        .transition(.move(edge: .trailing))
                }
            }
        } cover: {
            if showsComposer {
                Color.black.opacity(0.45)
                    .transition(.opacity)
                composer
                    .frame(width: DemoMetrics.screenWidth, height: DemoMetrics.screenHeight, alignment: .bottom)
                    .transition(.move(edge: .bottom))
            }
        }
    }

    /// Like `ReplyComposerView`: a sheet spanning y 16–420 with Cancel, the "Reply" title and
    /// Send (centered at 214, 38).
    private var composer: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Cancel")
                    .font(.system(size: 11))
                    .foregroundStyle(LatticeTheme.primaryText)
                    .frame(width: 50, alignment: .leading)
                Spacer()
                Text("Reply")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(LatticeTheme.primaryText)
                Spacer()
                Image(systemName: "paperplane.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(LatticeTheme.primaryText)
                    .frame(width: 28, height: 28)
                    .background(LatticeTheme.accent, in: .circle)
                    .frame(width: 50, alignment: .trailing)
            }
            .frame(height: 44)

            Text("To Jordan Lee")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(LatticeTheme.secondaryAccent)
                .padding(.top, 6)
            Text("Re: Week 3 check-in")
                .font(.system(size: 10))
                .foregroundStyle(LatticeTheme.secondaryText)
                .padding(.top, 3)

            TypingText(text: String(localized: "Sleeping much better, thanks!"))
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .frame(height: 120, alignment: .topLeading)
                .background(LatticeTheme.inputBackground, in: .rect(cornerRadius: 10))
                .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(LatticeTheme.border) }
                .padding(.top, 10)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .frame(width: DemoMetrics.screenWidth, height: 404)
        .background(LatticeTheme.background, in: .rect(topLeadingRadius: 18, topTrailingRadius: 18))
    }
}

/// Like `MessageDetailView`: back button, then Reply, Keep as New and Archive at the top right;
/// subject, sender and date, the body, any replies, and the Reply button.
/// The Reply button is centered at y 192, or y 266 once a reply is shown above it.
private struct MockMessageDetail: View {
    let hasReplied: Bool

    var body: some View {
        ZStack(alignment: .topLeading) {
            LatticeTheme.background

            VStack(alignment: .leading, spacing: 0) {
                // y 6–30
                HStack(spacing: 14) {
                    HStack(spacing: 2) {
                        Image(systemName: "chevron.left")
                        Text("Messages")
                    }
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(LatticeTheme.accent)
                    Spacer()
                    Image(systemName: "arrowshape.turn.up.left")
                        .foregroundStyle(LatticeTheme.secondaryAccent)
                    Image(systemName: "envelope.badge")
                        .foregroundStyle(LatticeTheme.keepAsNew)
                    Image(systemName: "archivebox")
                        .foregroundStyle(LatticeTheme.newMessage)
                }
                .font(.system(size: 13))
                .frame(height: 24)
                .padding(.top, 6)

                // y 40–62
                Text("Week 3 check-in")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(LatticeTheme.primaryText)
                    .frame(height: 22)
                    .padding(.top, 10)

                // y 66–80
                HStack(spacing: 6) {
                    Text(verbatim: "Jordan Lee")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(LatticeTheme.secondaryAccent)
                    Text(verbatim: "Sun, Dec 27, 9:41 AM")
                        .font(.system(size: 10))
                        .foregroundStyle(LatticeTheme.secondaryText)
                }
                .frame(height: 14)
                .padding(.top, 4)

                // y 89–90
                Rectangle()
                    .fill(LatticeTheme.border)
                    .frame(height: 1)
                    .padding(.top, 9)

                // y 98–150
                Text("Great progress this week! Keep up the evening routine and let me know how you're sleeping.")
                    .font(.system(size: 11))
                    .foregroundStyle(LatticeTheme.primaryText)
                    .frame(height: 52, alignment: .topLeading)
                    .padding(.top, 8)

                if hasReplied {
                    // y 160–224, indented like `ReplyBubble`.
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Label("You replied", systemImage: "arrowshape.turn.up.left.fill")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(LatticeTheme.secondaryAccent)
                            Spacer(minLength: 0)
                            Text(verbatim: "Dec 27, 9:52 AM")
                                .font(.system(size: 9))
                                .foregroundStyle(LatticeTheme.secondaryText)
                        }
                        Text(verbatim: String(localized: "Sleeping much better, thanks!"))
                            .font(.system(size: 11))
                            .foregroundStyle(LatticeTheme.secondaryAccent)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(height: 64)
                    .background(LatticeTheme.cardBackground, in: .rect(cornerRadius: 10))
                    .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(LatticeTheme.border) }
                    .padding(.leading, 14)
                    .padding(.top, 10)
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }

                // y 172–212, or 246–286 with a reply.
                Label("Reply", systemImage: "arrowshape.turn.up.left")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(LatticeTheme.primaryText)
                    .frame(maxWidth: .infinity)
                    .frame(height: 40)
                    .background(LatticeTheme.accent, in: .capsule)
                    .padding(.top, 22)
            }
            .padding(.horizontal, 12)
        }
        .frame(width: DemoMetrics.screenWidth, height: DemoMetrics.contentHeight)
    }
}

// MARK: - Organizing

/// Swipe left to archive, swipe right to mark as read, and view the archive.
struct OrganizingMessagesDemo: View {
    let phase: Int

    static var captions: [LocalizedStringResource] {
        [
            "Swipe messages to organize your inbox.",
            "Swipe left on a message…",
            "…to reveal Archive.",
            "Tap Archive to move it out of your inbox.",
            "Swipe right on a new message…",
            "…to reveal Mark as Read.",
            "Tap it to clear the orange highlight.",
            "Swipe right on a read message to keep it as new.",
            "Tap the archive button to see archived messages.",
            "Your archived messages are kept here.",
            "Swipe left to unarchive a message.",
        ]
    }

    private static var archive: MockSwipeAction { MockSwipeAction(title: "Archive", icon: "archivebox", tint: LatticeTheme.accent, edge: .trailing) }
    private static var markRead: MockSwipeAction { MockSwipeAction(title: "Mark as Read", icon: "envelope.open", tint: LatticeTheme.secondaryAccent, edge: .leading) }
    private static var keepAsNew: MockSwipeAction { MockSwipeAction(title: "Keep as New", icon: "envelope.badge", tint: LatticeTheme.keepAsNew, edge: .leading) }
    private static var unarchive: MockSwipeAction { MockSwipeAction(title: "Unarchive", icon: "tray.and.arrow.up", tint: LatticeTheme.accent, edge: .trailing) }

    /// The replied "Week 3 check-in" message, which gets archived.
    private static var checkIn: InboxMessage {
        InboxMessage(id: 0, subject: "Week 3 check-in", date: "Dec 27, 9:41 AM", isNew: false, isReplied: true)
    }

    private var touch: DemoTouch {
        switch phase {
        case 1: DemoTouch(point: CGPoint(x: 190, y: 153))
        case 2: DemoTouch(point: CGPoint(x: 100, y: 153))
        case 3: DemoTouch(point: CGPoint(x: 196, y: 153))
        case 4: DemoTouch(point: CGPoint(x: 50, y: 95))
        case 5: DemoTouch(point: CGPoint(x: 140, y: 95))
        case 6: DemoTouch(point: CGPoint(x: 44, y: 95))
        case 7: DemoTouch(point: CGPoint(x: 140, y: 95))
        case 8: DemoTouch(point: CGPoint(x: 216, y: 16))
        case 9: DemoTouch(point: CGPoint(x: 190, y: 95))
        case 10: DemoTouch(point: CGPoint(x: 100, y: 95))
        default: .hidden(at: CGPoint(x: 190, y: 153))
        }
    }

    private var messages: [InboxMessage] {
        if phase >= 9 { return [Self.checkIn] }
        var newPlan = InboxMessage.newPlan
        newPlan.isNew = phase < 7
        let inbox = phase >= 4 ? [newPlan, .hydration] : [newPlan, Self.checkIn, .hydration]
        return inbox
    }

    private var swipe: (id: Int, action: MockSwipeAction)? {
        switch phase {
        case 2, 3: (Self.checkIn.id, Self.archive)
        case 5, 6: (InboxMessage.newPlan.id, Self.markRead)
        case 7: (InboxMessage.newPlan.id, Self.keepAsNew)
        case 10: (Self.checkIn.id, Self.unarchive)
        default: nil
        }
    }

    var body: some View {
        DemoScreen(tab: .messages, badge: phase >= 7 ? 0 : 1, touch: touch) {
            MockMessagesList(
                showsArchived: phase >= 9,
                messages: messages,
                swipe: swipe
            )
        }
    }
}

#Preview("Messages – reply") { MessagesDemo(phase: 3).padding().background(LatticeTheme.background) }
#Preview("Messages – replied") { MessagesDemo(phase: 6).padding().background(LatticeTheme.background) }
#Preview("Organize – archive") { OrganizingMessagesDemo(phase: 3).padding().background(LatticeTheme.background) }
#Preview("Organize – mark read") { OrganizingMessagesDemo(phase: 6).padding().background(LatticeTheme.background) }
