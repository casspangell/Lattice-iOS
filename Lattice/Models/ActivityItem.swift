import Foundation

/// A single entry in the home screen's Recent Activity list.
///
/// Built only from real records — message documents and assignment history events — never
/// synthesized.
struct ActivityItem: Identifiable, Equatable, Sendable {
    enum Kind: Equatable, Sendable {
        case messageReceived
        case messageSent
        case productAssigned
        case productUpdated
        case productCompleted
        case productDiscontinued

        var systemImage: String {
            switch self {
            case .messageReceived: "envelope.fill"
            case .messageSent: "paperplane.fill"
            case .productAssigned: "shippingbox.fill"
            case .productUpdated: "slider.horizontal.3"
            case .productCompleted: "checkmark.circle.fill"
            case .productDiscontinued: "pause.circle.fill"
            }
        }
    }

    let id: String
    let kind: Kind
    let title: String
    let detail: String?
    let date: Date

    /// Builds activity from the client's messages and product assignments, newest first.
    static func timeline(
        messages: [ClientMessage],
        assignments: [ProductAssignment],
        coachName: String?,
        limit: Int = 6
    ) -> [ActivityItem] {
        let coach = coachName ?? String(localized: "your coach")

        let messageItems: [ActivityItem] = messages.compactMap { message in
            guard let date = message.date else { return nil }
            let received = message.sender == .owner
            return ActivityItem(
                id: "message-\(message.conversationId)-\(message.id)",
                kind: received ? .messageReceived : .messageSent,
                title: received
                    ? String(localized: "New message from \(coach)")
                    : String(localized: "You sent a message"),
                detail: message.subject ?? message.body,
                date: date
            )
        }

        let assignmentItems: [ActivityItem] = assignments.flatMap { assignment in
            let events = assignment.history.compactMap { event -> ActivityItem? in
                guard let date = event.createdAt else { return nil }
                return item(for: event, assignment: assignment, date: date)
            }
            // Older assignments may have no history; fall back to their creation time.
            if events.isEmpty, let createdAt = assignment.createdAt {
                return [ActivityItem(
                    id: "assignment-\(assignment.id)-created",
                    kind: .productAssigned,
                    title: String(localized: "\(assignment.productName) was added to your plan"),
                    detail: assignment.brand,
                    date: createdAt
                )]
            }
            return events
        }

        return (messageItems + assignmentItems)
            .sorted { $0.date > $1.date }
            .prefix(limit)
            .map { $0 }
    }

    private static func item(
        for event: ProductAssignment.HistoryEvent,
        assignment: ProductAssignment,
        date: Date
    ) -> ActivityItem {
        let name = assignment.productName
        let kind: Kind
        let title: String

        switch event.type {
        case "created":
            kind = .productAssigned
            title = String(localized: "\(name) was added to your plan")
        case "completed":
            kind = .productCompleted
            title = String(localized: "\(name) was marked complete")
        case "discontinued":
            kind = .productDiscontinued
            title = String(localized: "\(name) was discontinued")
        case "dosage_changed":
            kind = .productUpdated
            title = String(localized: "Dosage updated for \(name)")
        case "frequency_changed":
            kind = .productUpdated
            title = String(localized: "Frequency updated for \(name)")
        case "instructions_changed":
            kind = .productUpdated
            title = String(localized: "Instructions updated for \(name)")
        default:
            kind = .productUpdated
            title = String(localized: "\(name) was updated")
        }

        return ActivityItem(
            id: "assignment-\(assignment.id)-\(event.id)",
            kind: kind,
            title: title,
            detail: nil,
            date: date
        )
    }
}
