import Foundation
import FirebaseFirestore

/// A product a coach has assigned to the client.
///
/// Read from the web portal's `users/{ownerUid}/assignments/{assignmentId}` documents, which
/// carry a `clientId` pointing at the coach's client record and a `productSnapshot` copied from
/// the product at assignment time.
struct ProductAssignment: Identifiable, Equatable, Sendable {
    enum Status: String, Sendable {
        case active, completed, discontinued

        var label: String {
            switch self {
            case .active: String(localized: "Active")
            case .completed: String(localized: "Completed")
            case .discontinued: String(localized: "Discontinued")
            }
        }
    }

    /// One entry from the assignment's `history` array.
    struct HistoryEvent: Equatable, Sendable {
        let id: String
        /// e.g. `created`, `dosage_changed`, `completed`, `discontinued`.
        let type: String
        let createdAt: Date?
    }

    let id: String
    let productName: String
    let brand: String?
    let dosage: String?
    let frequency: String?
    let status: Status
    let history: [HistoryEvent]
    let createdAt: Date?
    let updatedAt: Date?

    /// Returns `nil` for documents without a product name, which can't be shown meaningfully.
    init?(id: String, data: [String: Any]) {
        let snapshot = data["productSnapshot"] as? [String: Any] ?? [:]
        let fieldValues = data["fieldValues"] as? [String: Any] ?? [:]

        guard let name = Self.text(snapshot["name"]) else { return nil }

        self.id = id
        productName = name
        brand = Self.text(fieldValues["brand"]) ?? Self.text(snapshot["brand"])

        // The web portal stores the amount and unit separately, e.g. "2" + "capsules".
        let amount = Self.text(data["dosage"])
        let unit = Self.text(data["dosageUnit"])
        dosage = amount.map { amount in unit.map { "\(amount) \($0)" } ?? amount }

        frequency = Self.text(data["frequency"])
        status = (data["status"] as? String).flatMap(Status.init(rawValue:)) ?? .active
        createdAt = (data["createdAt"] as? Timestamp)?.dateValue()
        updatedAt = (data["updatedAt"] as? Timestamp)?.dateValue()

        let rawHistory = data["history"] as? [[String: Any]] ?? []
        history = rawHistory.enumerated().compactMap { index, event in
            guard let type = event["type"] as? String else { return nil }
            return HistoryEvent(
                id: event["id"] as? String ?? "\(id)-\(index)",
                type: type,
                createdAt: (event["createdAt"] as? Timestamp)?.dateValue()
            )
        }
    }

    init(
        id: String,
        productName: String,
        brand: String? = nil,
        dosage: String? = nil,
        frequency: String? = nil,
        status: Status = .active,
        history: [HistoryEvent] = [],
        createdAt: Date? = nil,
        updatedAt: Date? = nil
    ) {
        self.id = id
        self.productName = productName
        self.brand = brand
        self.dosage = dosage
        self.frequency = frequency
        self.status = status
        self.history = history
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    /// The most recent time anything happened to this assignment, for sorting.
    var lastActivityDate: Date? {
        updatedAt ?? createdAt
    }

    private static func text(_ value: Any?) -> String? {
        guard let string = (value as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !string.isEmpty
        else { return nil }
        return string
    }
}
