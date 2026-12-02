import Foundation

/// Kinds of family functions. Condolence is included so moi given at a loss can be kept too.
enum FunctionKind: String, CaseIterable, Identifiable, Codable, Sendable {
    case wedding = "Wedding"
    case engagement = "Engagement"
    case housewarming = "Housewarming"
    case earPiercing = "Ear-piercing"
    case comingOfAge = "Coming-of-age"
    case babyShower = "Baby shower"
    case naming = "Naming ceremony"
    case milestoneBirthday = "60th or 80th birthday"
    case condolence = "Condolence"
    case other = "Other"
    var id: String { rawValue }
    /// Familiar Tamil name, shown as a hint beside the English label.
    var localName: String? {
        switch self {
        case .wedding: "Kalyanam"
        case .engagement: "Nichayathartham"
        case .housewarming: "Grihapravesam"
        case .earPiercing: "Kaadhu kuthu"
        case .comingOfAge: "Manjal neerattu"
        case .babyShower: "Valaikappu"
        case .naming: "Peyar soottu"
        case .milestoneBirthday: "Sashtiabdhapoorthi"
        case .condolence, .other: nil
        }
    }
    var symbol: String {
        switch self {
        case .wedding: "heart"
        case .engagement: "circle.circle"
        case .housewarming: "house"
        case .earPiercing: "sparkles"
        case .comingOfAge: "sun.max"
        case .babyShower: "figure.and.child.holdinghands"
        case .naming: "textformat"
        case .milestoneBirthday: "birthday.cake"
        case .condolence: "leaf"
        case .other: "gift"
        }
    }
}

enum GuestStatus: String, CaseIterable, Identifiable, Codable, Sendable {
    case invited, confirmed, declined
    var id: String { rawValue }
    var label: String {
        switch self {
        case .invited: "Invited"
        case .confirmed: "Coming"
        case .declined: "Not coming"
        }
    }
}

enum ContactGroup: String, CaseIterable, Identifiable, Codable, Sendable {
    case person, couple, family
    var id: String { rawValue }
    var label: String {
        switch self {
        case .person: "Person"
        case .couple: "Couple"
        case .family: "Family"
        }
    }
}

enum VendorRole: String, CaseIterable, Identifiable, Codable, Sendable {
    case hall, caterer, decorator, priest, photographer, music, other
    var id: String { rawValue }
    var label: String {
        switch self {
        case .hall: "Hall"
        case .caterer: "Caterer"
        case .decorator: "Decorator"
        case .priest: "Priest"
        case .photographer: "Photographer"
        case .music: "Nadaswaram or music"
        case .other: "Other"
        }
    }
    var symbol: String {
        switch self {
        case .hall: "building.columns"
        case .caterer: "fork.knife"
        case .decorator: "camera.macro"
        case .priest: "flame"
        case .photographer: "camera"
        case .music: "music.note"
        case .other: "person.crop.rectangle"
        }
    }
}

// MARK: Drafts

struct FunctionDraft {
    var name = ""
    var kind: FunctionKind = .wedding
    var customKind = ""
    var date = Date.now
    var hasTime = false
    var time = Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: .now) ?? .now
    var venue = ""
    var hosts = ""
    var hostedByUs = true
    var currency = ExpenseRules.defaultCurrency
    var moiEnabled = true
    var sharedWithFamily = false
    var shareMoi = false
    var showInCalendar = true
    var returnGiftsPlanned = ""
    var budget = ""
    var notes = ""
}

struct ContactDraft {
    var name = ""
    var village = ""
    var relation = ""
    var phone = ""
    var group: ContactGroup = .person
    var hasNextFunction = false
    var nextFunctionDate = Date.now
    var nextFunctionName = ""
    var notes = ""
}

struct GuestDraft {
    /// An existing person picked from the list; otherwise one is found or added by name and village.
    var contactID: UUID?
    var name = ""
    var village = ""
    var phone = ""
    var group: ContactGroup = .family
    var status: GuestStatus = .invited
    var headCount = 2
    var returnGiftGiven = false
    var notes = ""
}

struct VendorDraft {
    var role: VendorRole = .caterer
    var name = ""
    var phone = ""
    var agreed = ""
    var advance = ""
    var notes = ""
}

struct PlanItemDraft {
    var time = Calendar.current.date(bySettingHour: 6, minute: 0, second: 0, of: .now) ?? .now
    var title = ""
    var notes = ""
}

// MARK: Plain records

struct FunctionRecord: Identifiable, Equatable, Sendable {
    let id: UUID
    let name: String
    let kind: FunctionKind
    let customKind: String
    let day: String
    let startMinutes: Int?
    let venue: String
    let hosts: String
    let hostedByUs: Bool
    let currency: String
    let moiEnabled: Bool
    let sharedWithFamily: Bool
    let shareMoi: Bool
    let returnGiftsPlanned: Int?
    let budget: Int?
    let notes: String
    /// "Wedding", or the family's own word when the kind is Other.
    var kindLabel: String { kind == .other && !customKind.isEmpty ? customKind : kind.rawValue }
}

struct ContactRecord: Identifiable, Equatable, Sendable {
    let id: UUID
    let name: String
    let village: String
    let relation: String
    let phone: String
    let group: ContactGroup
    let nextFunctionDay: String?
    let nextFunctionName: String
    let notes: String
    /// "Melur · Uncle · 98400…", enough to tell two people of the same name apart.
    var detail: String { [village, relation, phone].filter { !$0.isEmpty }.joined(separator: " · ") }
}

struct GuestRecord: Identifiable, Equatable, Sendable {
    let id: UUID
    let functionID: UUID
    let contactID: UUID
    let status: GuestStatus
    let headCount: Int
    let returnGiftGiven: Bool
}

struct VendorRecord: Identifiable, Equatable, Sendable {
    let id: UUID
    let functionID: UUID
    let role: VendorRole
    let name: String
    let agreed: Int
    let advance: Int
    let currency: String
    var balance: Int { max(0, agreed - advance) }
}

struct GuestSummary: Equatable, Sendable {
    let families: Int
    let invited: Int
    let confirmed: Int
    let declined: Int
    /// People expected: everyone not marked as not coming.
    let expectedPeople: Int
    let confirmedPeople: Int
    let returnGiftsGiven: Int
}

struct VendorSummary: Equatable, Sendable {
    let agreed: [String: Int]
    let advance: [String: Int]
    let balance: [String: Int]
}

enum FunctionError: LocalizedError, Equatable {
    case tooLong, invalidDate, invalidCurrency, invalidNumber, invalidHeadCount, invalidAmount, advanceTooHigh, duplicateGuest, duplicatePerson
    var errorDescription: String? {
        switch self {
        case .tooLong: "Keep names and places under 200 characters and notes under 1,000 characters."
        case .invalidDate: "Choose a valid date."
        case .invalidCurrency: "Choose a supported currency."
        case .invalidNumber: "Enter a whole number, for example 150."
        case .invalidHeadCount: "Enter how many people are coming, from 1 to 999."
        case .invalidAmount: "Enter an amount with up to two decimal places, for example 25000."
        case .advanceTooHigh: "The advance can't be more than the amount agreed."
        case .duplicateGuest: "This person is already on the guest list."
        case .duplicatePerson: "Someone with this name and village is already in your list."
        }
    }
}

enum FunctionRules {
    static let maxText = 200
    static let maxNotes = 1_000
    static let maxPhone = 30
    static let maxCount = 99_999

    // MARK: Validation

    static func validate(_ draft: FunctionDraft) throws {
        _ = try HouseholdRules.requiredName(draft.name)
        guard [draft.customKind, draft.venue, draft.hosts].allSatisfy({ $0.count <= maxText }),
              draft.notes.count <= maxNotes else { throw FunctionError.tooLong }
        guard ExpenseRules.currencies.contains(draft.currency) else { throw FunctionError.invalidCurrency }
        guard ShoppingEntryRules.date(for: HouseholdDay(draft.date).key) != nil else { throw FunctionError.invalidDate }
        _ = try count(draft.returnGiftsPlanned)
        _ = try optionalAmount(draft.budget)
    }

    static func validate(_ draft: ContactDraft) throws {
        _ = try HouseholdRules.requiredName(draft.name)
        guard [draft.village, draft.relation, draft.nextFunctionName].allSatisfy({ $0.count <= maxText }),
              draft.phone.count <= maxPhone, draft.notes.count <= maxNotes else { throw FunctionError.tooLong }
        if draft.hasNextFunction, ShoppingEntryRules.date(for: HouseholdDay(draft.nextFunctionDate).key) == nil { throw FunctionError.invalidDate }
    }

    static func validate(_ draft: GuestDraft) throws {
        if draft.contactID == nil { _ = try HouseholdRules.requiredName(draft.name) }
        guard [draft.name, draft.village].allSatisfy({ $0.count <= maxText }), draft.phone.count <= maxPhone,
              draft.notes.count <= maxNotes else { throw FunctionError.tooLong }
        guard (1...999).contains(draft.headCount) else { throw FunctionError.invalidHeadCount }
    }

    static func validate(_ draft: VendorDraft) throws {
        _ = try HouseholdRules.requiredName(draft.name)
        guard draft.phone.count <= maxPhone, draft.notes.count <= maxNotes else { throw FunctionError.tooLong }
        let agreed = try optionalAmount(draft.agreed) ?? 0
        let advance = try optionalAmount(draft.advance) ?? 0
        guard agreed == 0 || advance <= agreed else { throw FunctionError.advanceTooHigh }
    }

    static func validate(_ draft: PlanItemDraft) throws {
        _ = try HouseholdRules.requiredName(draft.title)
        guard draft.notes.count <= maxNotes else { throw FunctionError.tooLong }
    }

    /// Empty is "not set". Otherwise a whole number up to 99,999.
    static func count(_ text: String) throws -> Int? {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return nil }
        guard let number = Int(value), (0...maxCount).contains(number) else { throw FunctionError.invalidNumber }
        return number
    }

    /// Empty is "not set". Otherwise a positive amount with at most two decimals, in minor units.
    static func optionalAmount(_ text: String) throws -> Int? {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return nil }
        do { return try ExpenseRules.minorUnits(value) } catch { throw FunctionError.invalidAmount }
    }

    static func clean(_ value: String) -> String? { InventoryRules.optional(value) }

    /// Phone numbers compared by digits only, so "+91 98400 12345" matches "9840012345".
    static func digits(_ value: String) -> String { value.filter(\.isASCII).filter(\.isNumber) }

    // MARK: Time

    static func minutes(of date: Date, calendar: Calendar = .current) -> Int {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }

    static func date(day: String, minutes: Int?, calendar: Calendar = .current) -> Date? {
        guard let start = ShoppingEntryRules.date(for: day) else { return nil }
        return calendar.date(byAdding: .minute, value: minutes ?? 0, to: calendar.startOfDay(for: start))
    }

    static func timeLabel(_ minutes: Int) -> String {
        let date = Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: .now) ?? .now
        return date.formatted(date: .omitted, time: .shortened)
    }

    static func whenLabel(_ function: FunctionRecord) -> String {
        let day = MoiRules.dayLabel(function.day)
        guard let minutes = function.startMinutes else { return day }
        return "\(day), \(timeLabel(minutes))"
    }

    // MARK: Lists

    /// Upcoming functions first (soonest first), then past ones (most recent first).
    static func ordered(_ functions: [FunctionRecord], today: String) -> (upcoming: [FunctionRecord], past: [FunctionRecord]) {
        let upcoming = functions.filter { $0.day >= today }.sorted { ($0.day, $0.startMinutes ?? 0, $0.name) < ($1.day, $1.startMinutes ?? 0, $1.name) }
        let past = functions.filter { $0.day < today }.sorted { $0.day == $1.day ? $0.name < $1.name : $0.day > $1.day }
        return (upcoming, past)
    }

    static func matches(_ query: String, function: FunctionRecord) -> Bool {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return true }
        return [function.name, function.venue, function.hosts, function.kindLabel].contains { $0.localizedStandardContains(text) }
    }

    static func guestSummary(_ guests: [GuestRecord]) -> GuestSummary {
        let coming = guests.filter { $0.status != .declined }
        return GuestSummary(families: guests.count,
                            invited: guests.filter { $0.status == .invited }.count,
                            confirmed: guests.filter { $0.status == .confirmed }.count,
                            declined: guests.filter { $0.status == .declined }.count,
                            expectedPeople: coming.reduce(0) { $0 + $1.headCount },
                            confirmedPeople: guests.filter { $0.status == .confirmed }.reduce(0) { $0 + $1.headCount },
                            returnGiftsGiven: guests.filter(\.returnGiftGiven).count)
    }

    static func vendorSummary(_ vendors: [VendorRecord]) -> VendorSummary {
        VendorSummary(agreed: vendors.reduce(into: [:]) { $0[$1.currency, default: 0] += $1.agreed },
                      advance: vendors.reduce(into: [:]) { $0[$1.currency, default: 0] += $1.advance },
                      balance: vendors.reduce(into: [:]) { if $1.balance > 0 { $0[$1.currency, default: 0] += $1.balance } })
    }

    /// Function spending per currency, refunds taken off.
    static func spent(_ items: [ExpenseReportItem]) -> [String: Int] {
        items.reduce(into: [String: Int]()) { $0[$1.currency, default: 0] += $1.signedAmount }.filter { $0.value != 0 }
    }
}
