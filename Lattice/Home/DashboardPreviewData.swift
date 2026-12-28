import Foundation

/// Sample data for SwiftUI previews only. Never used at runtime.
extension ClientProfile {
    static let preview = ClientProfile(
        uid: "preview-uid",
        ownerUid: "preview-owner",
        clientId: "preview-client",
        firstName: "Jane",
        lastName: "Doe",
        email: "jane@example.com",
        phone: nil,
        status: .active,
        coachName: "Jordan Rivera"
    )
}

extension DashboardStore {
    static var preview: DashboardStore {
        let now = Date.now
        let assignments = [
            ProductAssignment(
                id: "a1", productName: "Magnesium Glycinate", brand: "Thorne",
                dosage: "2 capsules", frequency: "Daily", status: .active,
                history: [.init(id: "h1", type: "created", createdAt: now.addingTimeInterval(-86_400 * 2))],
                createdAt: now.addingTimeInterval(-86_400 * 2)
            ),
            ProductAssignment(
                id: "a2", productName: "Vitamin D3 + K2", dosage: "1 softgel",
                frequency: "Every morning", status: .active,
                history: [.init(id: "h2", type: "dosage_changed", createdAt: now.addingTimeInterval(-86_400 * 5))],
                createdAt: now.addingTimeInterval(-86_400 * 9)
            ),
        ]
        let conversation = ConversationSummary(
            id: "preview-client",
            lastMessage: "How are you feeling since starting the magnesium?",
            lastMessageAt: now.addingTimeInterval(-3_600),
            unreadCount: 1
        )
        let messages = [
            ClientMessage(
                id: "m1", conversationId: "preview-client", sender: .owner,
                body: "How are you feeling since starting the magnesium?",
                date: now.addingTimeInterval(-3_600)
            ),
        ]
        return DashboardStore(
            profile: .preview,
            snapshot: DashboardSnapshot(
                assignments: .loaded(assignments),
                conversations: .loaded([conversation]),
                recentMessages: .loaded(messages)
            )
        )
    }

    static var emptyPreview: DashboardStore {
        DashboardStore(
            profile: .preview,
            snapshot: DashboardSnapshot(
                assignments: .unavailable,
                conversations: .loaded([]),
                recentMessages: .loaded([])
            )
        )
    }
}

extension MessagesStore {
    static var preview: MessagesStore {
        let now = Date.now
        return MessagesStore(previewMessages: [
            ClientMessage(
                id: "m0", conversationId: "preview-client", sender: .client,
                body: "Thanks! I started the magnesium on Monday.",
                date: now.addingTimeInterval(-86_400)
            ),
            ClientMessage(
                id: "m1", conversationId: "preview-client", sender: .owner,
                subject: "Checking in",
                body: "How are you feeling since starting the magnesium? Any changes in your sleep?",
                status: "delivered",
                date: now.addingTimeInterval(-3_600)
            ),
            ClientMessage(
                id: "m2", conversationId: "preview-client", sender: .client,
                subject: "Re: Checking in",
                body: "Sleeping much better, thanks! Falling asleep faster too.",
                date: now.addingTimeInterval(-1_800),
                replyToId: "m1"
            ),
        ])
    }
}
