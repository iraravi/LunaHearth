import Foundation
import SwiftData

/// A family function in the moi notebook. Functions we host collect moi we received;
/// functions we attend record moi we gave. Stays on this device and in backups only.
@Model final class MoiFunction {
    @Attribute(.unique) var id: UUID
    var householdID: UUID
    var name: String
    var kindRawValue: String
    /// Calendar-only date as `yyyy-MM-dd`, never shifted by time zone.
    var day: String
    var place: String?
    var hostedByUs: Bool
    var currencyCode: String
    var notes: String?
    var createdAt: Date
    var modifiedAt: Date
    init(id: UUID = UUID(), householdID: UUID, name: String, kindRawValue: String, day: String,
         hostedByUs: Bool, currencyCode: String, createdAt: Date = .now) {
        self.id = id; self.householdID = householdID; self.name = name; self.kindRawValue = kindRawValue
        self.day = day; self.hostedByUs = hostedByUs; self.currencyCode = currencyCode
        self.createdAt = createdAt; self.modifiedAt = createdAt
    }
}

/// A person or family we exchange moi with. Matched by name plus village or town.
@Model final class MoiPerson {
    @Attribute(.unique) var id: UUID
    var householdID: UUID
    var name: String
    var village: String?
    var relation: String?
    /// Their next known function, calendar-only `yyyy-MM-dd`.
    var nextFunctionDay: String?
    var nextFunctionName: String?
    var notes: String?
    var createdAt: Date
    var modifiedAt: Date
    init(id: UUID = UUID(), householdID: UUID, name: String, village: String? = nil, createdAt: Date = .now) {
        self.id = id; self.householdID = householdID; self.name = name; self.village = village
        self.createdAt = createdAt; self.modifiedAt = createdAt
    }
}

/// One line in the moi notebook: cash (integer minor units) and/or a gift item.
@Model final class MoiEntry {
    @Attribute(.unique) var id: UUID
    var householdID: UUID
    var functionID: UUID
    var personID: UUID
    /// Zero when the moi was a gift item only.
    var amountMinorUnits: Int
    var currencyCode: String
    var giftItem: String?
    var notes: String?
    var createdAt: Date
    var modifiedAt: Date
    init(id: UUID = UUID(), householdID: UUID, functionID: UUID, personID: UUID, amountMinorUnits: Int,
         currencyCode: String, createdAt: Date = .now) {
        self.id = id; self.householdID = householdID; self.functionID = functionID; self.personID = personID
        self.amountMinorUnits = amountMinorUnits; self.currencyCode = currencyCode
        self.createdAt = createdAt; self.modifiedAt = createdAt
    }
}
