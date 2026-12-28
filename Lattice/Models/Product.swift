import Foundation
import FirebaseFirestore

/// A product assigned to the signed-in client, read from the coach's
/// `users/{ownerUid}/assignments/{assignmentId}` documents (see `ProductService`).
///
/// Field names follow the Lattice web portal's schema (`src/types`, `src/lib/assignments.ts`).
/// A document can be shaped like an assignment, with individualized usage fields at the top
/// level, a `productSnapshot` map copied from the coach's catalog and a `fieldValues` map of
/// per-client optional fields. It can also be a flat product record. Both are supported.
///
/// **Dosage:** only the individualized `dosage` field is read. The catalog's `defaultDosage`
/// (top level or inside `productSnapshot`) is never used, so a coach's default can't be shown in
/// place of the client's own dosage. The same applies to every other usage field: frequency,
/// timing, duration and instructions come only from the client's record, never the snapshot.
nonisolated struct Product: Identifiable, Hashable, Sendable {
    /// One displayable value, used for optional fields the coach chose to include.
    struct Field: Hashable, Sendable, Identifiable {
        let key: String
        let label: String
        let value: String
        /// Set for web links, so the detail screen can open them.
        let url: URL?

        var id: String { key }
    }

    let id: String

    // Product information
    let name: String
    let brand: String?
    let category: String?
    let description: String?
    let ingredients: String?

    // Assigned usage (individualized for this client)
    let dosage: String?
    let dosageUnit: String?
    let frequency: String?
    let recommendedTime: String?
    let duration: String?
    let startDate: Date?
    let endDate: Date?

    // Instructions
    let instructions: String?
    let additionalInstructions: String?
    let storageInstructions: String?
    let warnings: String?
    let notes: String?

    /// The raw `status` value, e.g. `active`. `nil` when the document has none.
    let status: String?

    /// Set once the client has asked for this product to be reordered.
    let reorderRequested: Bool

    /// Optional fields that don't belong to a fixed section, e.g. SKU or website.
    let additionalFields: [Field]

    let updatedAt: Date?

    /// The client only sees products that are currently in effect. Both the assignment model
    /// (`active` / `completed` / `discontinued`) and the catalog model (`active` / `inactive` /
    /// `archived`) mark live records `active`, and the web portal treats a missing status as
    /// `active`.
    var isVisibleToClient: Bool {
        status == nil || status == "active"
    }

    /// e.g. "2 capsules". `nil` when no dosage was assigned; the unit alone isn't shown.
    var dosageText: String? {
        guard let dosage else { return nil }
        return [dosage, dosageUnit].compactMap(\.self).joined(separator: " ")
    }

    /// Human-readable status from the schema's known values.
    var statusLabel: String? {
        switch status {
        case nil: nil
        case "active": String(localized: "Active")
        case "completed": String(localized: "Completed")
        case "discontinued": String(localized: "Discontinued")
        case "inactive": String(localized: "Inactive")
        case "archived": String(localized: "Archived")
        case let other?: other.capitalized
        }
    }
}

// MARK: - Firestore mapping

nonisolated extension Product {
    /// Optional catalog fields shown in the detail screen's "Additional details" section, keyed
    /// by the web portal's field names. `imageUrl` is left out because products are text-only.
    private static let additionalFieldLabels: KeyValuePairs<String, String.LocalizationValue> = [
        "sku": "SKU / Product Code",
        "websiteUrl": "Website",
    ]

    /// Keys handled by a fixed section, or that aren't meant for display.
    private static let reservedKeys: Set<String> = [
        "name", "productName", "brand", "manufacturer", "category", "productCategory",
        "description", "ingredients", "dosage", "defaultDosage", "dosageUnit", "frequency",
        "recommendedTime", "duration", "startDate", "endDate", "instructions",
        "instructionsForUse", "additionalInstructions", "storageInstructions", "warnings",
        "precautions", "notes", "imageUrl", "image", "sku", "productCode", "websiteUrl", "website",
        "status", "selectedFields", "reorderRequested", "reorderRequestedAt",
    ]

    /// Returns `nil` for documents without a product name, which can't be shown meaningfully.
    init?(id: String, data: [String: Any]) {
        let snapshot = data["productSnapshot"] as? [String: Any] ?? [:]
        let fieldValues = data["fieldValues"] as? [String: Any] ?? [:]

        /// Product information: the client's own value, then the record's, then the snapshot of
        /// the catalog product taken at assignment time.
        func info(_ keys: String...) -> String? {
            for source in [fieldValues, data, snapshot] {
                for key in keys {
                    if let value = Self.text(source[key]) { return value }
                }
            }
            return nil
        }

        /// Usage and instructions: only the client's own record, never the catalog snapshot.
        func assigned(_ keys: String...) -> String? {
            for source in [fieldValues, data] {
                for key in keys {
                    if let value = Self.text(source[key]) { return value }
                }
            }
            return nil
        }

        guard let name = info("name", "productName") else { return nil }

        self.id = id
        self.name = name
        brand = info("brand", "manufacturer")
        category = info("category", "productCategory")
        description = info("description")
        ingredients = info("ingredients")

        // Deliberately not `defaultDosage`; see the type's documentation.
        dosage = Self.text(data["dosage"])
        dosageUnit = dosage == nil ? nil : assigned("dosageUnit")
        frequency = assigned("frequency")
        recommendedTime = assigned("recommendedTime")
        duration = assigned("duration")
        startDate = Self.calendarDate(data["startDate"])
        endDate = Self.calendarDate(data["endDate"])

        instructions = assigned("instructions", "instructionsForUse")
        additionalInstructions = assigned("additionalInstructions")
        storageInstructions = info("storageInstructions")
        warnings = info("warnings", "precautions")
        notes = assigned("notes")

        status = Self.text(data["status"])
        reorderRequested = data["reorderRequested"] as? Bool ?? false
        updatedAt = (data["updatedAt"] as? Timestamp)?.dateValue()

        var fields: [Field] = []
        for (key, label) in Self.additionalFieldLabels {
            let aliases = key == "sku" ? ["sku", "productCode"] : ["websiteUrl", "website"]
            guard let value = aliases.lazy.compactMap({ info($0) }).first else { continue }
            fields.append(Field(key: key, label: String(localized: label), value: value, url: Self.webURL(value)))
        }
        // Any other optional field the coach selected for this client.
        for key in fieldValues.keys.sorted() where !Self.reservedKeys.contains(key) {
            guard let value = Self.text(fieldValues[key]) else { continue }
            fields.append(Field(key: key, label: Self.label(forKey: key), value: value, url: Self.webURL(value)))
        }
        additionalFields = fields
    }

    /// Trims strings and formats numbers; anything empty becomes `nil`.
    static func text(_ value: Any?) -> String? {
        let string: String
        switch value {
        case let value as String: string = value
        case let value as NSNumber where CFGetTypeID(value) != CFBooleanGetTypeID():
            string = value.stringValue
        default: return nil
        }
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// The web portal stores start and end dates as midnight UTC. Converts those to the same
    /// calendar day in the local time zone so they don't display as the previous day.
    static func calendarDate(_ value: Any?) -> Date? {
        guard let date = (value as? Timestamp)?.dateValue() else { return nil }
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = .gmt
        let parts = utc.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        guard parts.hour == 0, parts.minute == 0, parts.second == 0 else { return date }
        return Calendar.current.date(from: DateComponents(year: parts.year, month: parts.month, day: parts.day))
    }

    /// "storageTemperature" → "Storage Temperature".
    static func label(forKey key: String) -> String {
        var words: [String] = []
        var current = ""
        for character in key.replacingOccurrences(of: "_", with: " ") {
            if character == " " {
                if !current.isEmpty { words.append(current) }
                current = ""
            } else if character.isUppercase, !current.isEmpty {
                words.append(current)
                current = String(character)
            } else {
                current.append(character)
            }
        }
        if !current.isEmpty { words.append(current) }
        return words.map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined(separator: " ")
    }

    private static func webURL(_ value: String) -> URL? {
        guard let url = URL(string: value), let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http", url.host() != nil
        else { return nil }
        return url
    }
}

// MARK: - Previews

nonisolated extension Product {
    /// Builds a product directly, for previews.
    init(
        id: String,
        name: String,
        brand: String? = nil,
        category: String? = nil,
        description: String? = nil,
        ingredients: String? = nil,
        dosage: String? = nil,
        dosageUnit: String? = nil,
        frequency: String? = nil,
        recommendedTime: String? = nil,
        duration: String? = nil,
        startDate: Date? = nil,
        endDate: Date? = nil,
        instructions: String? = nil,
        additionalInstructions: String? = nil,
        storageInstructions: String? = nil,
        warnings: String? = nil,
        notes: String? = nil,
        status: String? = "active",
        reorderRequested: Bool = false,
        additionalFields: [Field] = []
    ) {
        self.id = id
        self.name = name
        self.brand = brand
        self.category = category
        self.description = description
        self.ingredients = ingredients
        self.dosage = dosage
        self.dosageUnit = dosageUnit
        self.frequency = frequency
        self.recommendedTime = recommendedTime
        self.duration = duration
        self.startDate = startDate
        self.endDate = endDate
        self.instructions = instructions
        self.additionalInstructions = additionalInstructions
        self.storageInstructions = storageInstructions
        self.warnings = warnings
        self.notes = notes
        self.status = status
        self.reorderRequested = reorderRequested
        self.additionalFields = additionalFields
        updatedAt = nil
    }

    static let previews: [Product] = [
        Product(
            id: "magnesium",
            name: "Magnesium Glycinate",
            brand: "Thorne",
            category: "Supplements",
            description: "A highly absorbable form of magnesium that supports sleep and muscle recovery.",
            ingredients: "Magnesium (as magnesium bisglycinate chelate), hypromellose capsule.",
            dosage: "2",
            dosageUnit: "capsules",
            frequency: "Once daily",
            recommendedTime: "Evening",
            duration: "60 days",
            startDate: .now,
            instructions: "Take with water about an hour before bed.",
            storageInstructions: "Store in a cool, dry place.",
            warnings: "Consult your physician if pregnant or nursing.",
            additionalFields: [
                Field(key: "sku", label: "SKU / Product Code", value: "MG-240", url: nil),
            ]
        ),
        Product(
            id: "omega",
            name: "Omega-3 Fish Oil",
            brand: "Nordic Naturals",
            category: "Supplements",
            dosage: "1",
            dosageUnit: "softgel",
            frequency: "Twice daily"
        ),
        Product(id: "tea", name: "Calming Herbal Tea", category: "Wellness", frequency: "As needed"),
    ]
}
