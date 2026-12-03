import Foundation
import SwiftData

/// A family function: one we host (wedding, housewarming…) or one we attend.
/// Private to this device unless the family chooses "Share with family" for it.
@Model final class FamilyFunction {
    @Attribute(.unique) var id: UUID
    var householdID: UUID
    var name: String
    var kindRawValue: String
    /// The family's own word for the function when the kind is Other.
    var customKind: String?
    /// Calendar-only date as `yyyy-MM-dd`, never shifted by time zone.
    var day: String
    /// Muhurtham or start time, in minutes after midnight on `day`.
    var startMinutes: Int?
    var venue: String?
    var hosts: String?
    var hostedByUs: Bool
    var currencyCode: String
    var moiEnabled: Bool
    var sharedWithFamily: Bool
    /// Moi amounts go to family phones only when this is also on.
    var shareMoi: Bool
    /// The matching entry in the app's own Calendar, when the family asked for one.
    var calendarEventID: UUID?
    /// The function's jobs and shopping also show on the home Reminders and Groceries lists.
    var showOnHomeLists: Bool = false
    /// The function's spending also counts in the monthly home expenses.
    var countInHomeSpending: Bool = false
    var returnGiftsPlanned: Int?
    var budgetMinorUnits: Int?
    var notes: String?
    // Invitation design. Nothing here is published: the card and files travel only in the
    // messages the family sends (ADR-053).
    var inviteStyleRawValue: String?
    var invitePaletteRawValue: String?
    var inviteLanguageRawValue: String?
    var inviteHeadline: String?
    var inviteMessage: String?
    /// Comma-separated sections the family chose to show: guests, menu, gifts, dayPlan.
    var inviteSectionsRawValue: String?
    /// Phone guests may reply to on WhatsApp or by message; nil keeps it off the card.
    var inviteReplyPhone: String?
    var inviteUsesOwnFlyer: Bool = false
    var inviteShowsAppNote: Bool = true
    /// For a function we were invited to: the host's invitation, so a resent card updates it.
    var receivedInvitationID: UUID?
    /// Guests' Nam Illam can send a sealed reply that updates the guest list (ADR-054).
    var inviteRepliesInApp: Bool = true
    /// Random mailbox name for sealed replies; never the function's ID.
    var inviteReplyBox: String?
    /// Curve25519 private key that opens sealed replies. Stays in this household's private data.
    var inviteReplyKey: Data?
    var createdAt: Date
    var modifiedAt: Date
    init(id: UUID = UUID(), householdID: UUID, name: String, kindRawValue: String, day: String,
         hostedByUs: Bool, currencyCode: String, createdAt: Date = .now) {
        self.id = id; self.householdID = householdID; self.name = name; self.kindRawValue = kindRawValue
        self.day = day; self.hostedByUs = hostedByUs; self.currencyCode = currencyCode
        self.moiEnabled = true; self.sharedWithFamily = false; self.shareMoi = false
        self.createdAt = createdAt; self.modifiedAt = createdAt
    }
}

/// A person, couple or family we invite or exchange moi with. Told apart by village and phone.
@Model final class FunctionContact {
    @Attribute(.unique) var id: UUID
    var householdID: UUID
    var name: String
    var village: String?
    var relation: String?
    var phone: String?
    /// person, couple or family.
    var groupRawValue: String
    /// Their next known function, calendar-only `yyyy-MM-dd`.
    var nextFunctionDay: String?
    var nextFunctionName: String?
    var notes: String?
    var createdAt: Date
    var modifiedAt: Date
    init(id: UUID = UUID(), householdID: UUID, name: String, village: String? = nil, createdAt: Date = .now) {
        self.id = id; self.householdID = householdID; self.name = name; self.village = village
        self.groupRawValue = "person"
        self.createdAt = createdAt; self.modifiedAt = createdAt
    }
}

/// Someone on a function's guest list.
@Model final class FunctionGuest {
    @Attribute(.unique) var id: UUID
    var householdID: UUID
    var functionID: UUID
    var contactID: UUID
    /// invited, confirmed or declined.
    var statusRawValue: String
    /// How many people are expected to come.
    var headCount: Int
    var returnGiftGiven: Bool
    var notes: String?
    /// When this guest was invited; nil while they are still to invite.
    var invitedAt: Date?
    /// How they were invited: inPerson, call or card.
    var inviteMethodRawValue: String?
    /// Private code in this guest's own invitation, so their reply matches them exactly.
    var inviteCode: String?
    /// When this guest's sealed reply last updated their status.
    var repliedAt: Date?
    var createdAt: Date
    var modifiedAt: Date
    init(id: UUID = UUID(), householdID: UUID, functionID: UUID, contactID: UUID, headCount: Int = 1, createdAt: Date = .now) {
        self.id = id; self.householdID = householdID; self.functionID = functionID; self.contactID = contactID
        self.statusRawValue = "invited"; self.headCount = headCount; self.returnGiftGiven = false
        self.createdAt = createdAt; self.modifiedAt = createdAt
    }
}

/// One line in a function's moi register: cash (integer minor units) and/or a gift item.
@Model final class MoiEntry {
    @Attribute(.unique) var id: UUID
    var householdID: UUID
    var functionID: UUID
    /// Nil when the giver is not known yet.
    var contactID: UUID?
    /// Zero when the moi was a gift item only, or the amount is not known yet.
    var amountMinorUnits: Int
    var currencyCode: String
    var giftItem: String?
    var giftValueMinorUnits: Int?
    /// Others who gave this together, as written ("Ravi, Kumar").
    var jointWith: String?
    /// The family marked this received moi as already given back outside the app.
    var settledManually: Bool
    /// Kept for checking later: unreadable or partly known.
    var needsCheck: Bool
    /// Who wrote it down, so two phones recording at once can be told apart.
    var addedBy: String?
    /// The matching function spending, when the family chose to add it.
    var expenseID: UUID?
    var notes: String?
    var createdAt: Date
    var modifiedAt: Date
    init(id: UUID = UUID(), householdID: UUID, functionID: UUID, contactID: UUID?, amountMinorUnits: Int,
         currencyCode: String, createdAt: Date = .now) {
        self.id = id; self.householdID = householdID; self.functionID = functionID; self.contactID = contactID
        self.amountMinorUnits = amountMinorUnits; self.currencyCode = currencyCode
        self.settledManually = false; self.needsCheck = false
        self.createdAt = createdAt; self.modifiedAt = createdAt
    }
}

/// A caterer, decorator, priest, photographer or hall booked for a function.
@Model final class FunctionVendor {
    @Attribute(.unique) var id: UUID
    var householdID: UUID
    var functionID: UUID
    var roleRawValue: String
    var name: String
    var phone: String?
    var agreedMinorUnits: Int
    var advanceMinorUnits: Int
    var currencyCode: String
    var notes: String?
    var createdAt: Date
    var modifiedAt: Date
    init(id: UUID = UUID(), householdID: UUID, functionID: UUID, roleRawValue: String, name: String,
         currencyCode: String, createdAt: Date = .now) {
        self.id = id; self.householdID = householdID; self.functionID = functionID; self.roleRawValue = roleRawValue
        self.name = name; self.agreedMinorUnits = 0; self.advanceMinorUnits = 0; self.currencyCode = currencyCode
        self.createdAt = createdAt; self.modifiedAt = createdAt
    }
}

/// One gift the hosts would like, shown on the invitation only when the family chooses.
@Model final class FunctionWish {
    @Attribute(.unique) var id: UUID
    var householdID: UUID
    var functionID: UUID
    var title: String
    var notes: String?
    var createdAt: Date
    var modifiedAt: Date
    init(id: UUID = UUID(), householdID: UUID, functionID: UUID, title: String, createdAt: Date = .now) {
        self.id = id; self.householdID = householdID; self.functionID = functionID; self.title = title
        self.createdAt = createdAt; self.modifiedAt = createdAt
    }
}

/// One step in the function day's timeline.
@Model final class FunctionPlanItem {
    @Attribute(.unique) var id: UUID
    var householdID: UUID
    var functionID: UUID
    /// Minutes after midnight on the function day.
    var minutes: Int
    var title: String
    var notes: String?
    var isDone: Bool
    var createdAt: Date
    var modifiedAt: Date
    init(id: UUID = UUID(), householdID: UUID, functionID: UUID, minutes: Int, title: String, createdAt: Date = .now) {
        self.id = id; self.householdID = householdID; self.functionID = functionID; self.minutes = minutes
        self.title = title; self.isDone = false
        self.createdAt = createdAt; self.modifiedAt = createdAt
    }
}
