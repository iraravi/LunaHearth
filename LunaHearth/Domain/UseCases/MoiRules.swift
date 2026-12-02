import Foundation

/// Kinds of family functions where moi is given and written down.
enum MoiFunctionKind: String, CaseIterable, Identifiable, Codable, Sendable {
    case wedding = "Wedding"
    case housewarming = "Housewarming"
    case earPiercing = "Ear-piercing"
    case comingOfAge = "Coming-of-age"
    case naming = "Naming ceremony"
    case milestoneBirthday = "60th or 80th birthday"
    case other = "Other"
    var id: String { rawValue }
    /// Familiar Tamil name, shown as a hint beside the English label.
    var localName: String? {
        switch self {
        case .wedding: "Kalyanam"
        case .housewarming: "Grihapravesam"
        case .earPiercing: "Kaadhu kuthu"
        case .comingOfAge: "Manjal neerattu"
        case .naming: "Peyar soottu"
        case .milestoneBirthday: "Sashtiabdhapoorthi"
        case .other: nil
        }
    }
    var symbol: String {
        switch self {
        case .wedding: "heart"
        case .housewarming: "house"
        case .earPiercing: "sparkles"
        case .comingOfAge: "leaf"
        case .naming: "textformat"
        case .milestoneBirthday: "birthday.cake"
        case .other: "gift"
        }
    }
}

enum MoiKey: Hashable, Sendable {
    case digit(Int), decimal, delete
}

struct MoiFunctionDraft {
    var name = ""
    var kind: MoiFunctionKind = .wedding
    var date = Date.now
    var place = ""
    var hostedByUs = true
    var currency = ExpenseRules.defaultCurrency
    var notes = ""
}

struct MoiEntryDraft: Equatable {
    var name = ""
    var village = ""
    var relation = ""
    var amount = ""
    var giftItem = ""
    var notes = ""
}

struct MoiPersonDraft {
    var name = ""
    var village = ""
    var relation = ""
    var hasNextFunction = false
    var nextFunctionDate = Date.now
    var nextFunctionName = ""
    var notes = ""
}

/// Plain values copied out of SwiftData so rules stay deterministic and testable.
struct MoiFunctionRecord: Identifiable, Equatable, Sendable {
    let id: UUID
    let name: String
    let kind: MoiFunctionKind
    let day: String
    let place: String
    let hostedByUs: Bool
    let currency: String
    let notes: String
}

struct MoiPersonRecord: Identifiable, Equatable, Sendable {
    let id: UUID
    let name: String
    let village: String
    let relation: String
    let nextFunctionDay: String?
    let nextFunctionName: String
    let notes: String
}

struct MoiEntryRecord: Identifiable, Equatable, Sendable {
    let id: UUID
    let functionID: UUID
    let personID: UUID
    let amount: Int
    let currency: String
    let gift: String
    let notes: String
    /// True when the entry belongs to a function we hosted.
    let received: Bool
    let day: String
    let createdAt: Date
}

struct MoiFunctionSummary: Equatable, Sendable {
    let count: Int
    let totals: [String: Int]
    let gifts: Int
}

struct MoiLedgerRow: Identifiable, Equatable, Sendable {
    let person: MoiPersonRecord
    let received: [String: Int]
    let given: [String: Int]
    let receivedGifts: [String]
    let givenGifts: [String]
    let lastDay: String?
    var id: UUID { person.id }
    /// What they gave us that we have not yet matched, per currency ("same amount" give-back).
    var toGiveBack: [String: Int] { MoiRules.positiveDifference(received, given) }
    /// What we gave beyond what they gave us, per currency.
    var givenMore: [String: Int] { MoiRules.positiveDifference(given, received) }
    var giftsToGiveBack: Int { max(0, receivedGifts.count - givenGifts.count) }
    var owesReturn: Bool { !toGiveBack.isEmpty || giftsToGiveBack > 0 }
}

struct MoiExportRow: Equatable, Sendable {
    let number: Int
    let name: String
    let village: String
    let relation: String
    let amount: Int
    let currency: String
    let gift: String
    let notes: String
}

/// Everything needed to print or export one function's list, prepared on the main actor.
struct MoiExportSheet: Equatable, Sendable {
    let title: String
    let subtitle: String
    let received: Bool
    let rows: [MoiExportRow]
    let summary: String
    let fileName: String
}

enum MoiError: LocalizedError, Equatable {
    case amountOrGift, invalidAmount, tooLong, invalidDate, invalidCurrency, duplicatePerson
    var errorDescription: String? {
        switch self {
        case .amountOrGift: "Enter an amount or a gift."
        case .invalidAmount: "Enter an amount with up to two decimal places, for example 501."
        case .tooLong: "Keep names, places and gifts under 200 characters and notes under 1,000 characters."
        case .invalidDate: "Choose a valid date."
        case .invalidCurrency: "Choose a supported currency."
        case .duplicatePerson: "Someone with this name and village is already in your notebook."
        }
    }
}

enum MoiRules {
    static let maxText = 200
    static let maxNotes = 1_000
    static let maxIntegerDigits = 10

    // MARK: Validation

    static func validate(_ draft: MoiFunctionDraft) throws {
        _ = try HouseholdRules.requiredName(draft.name)
        guard draft.place.count <= maxText, draft.notes.count <= maxNotes else { throw MoiError.tooLong }
        guard ExpenseRules.currencies.contains(draft.currency) else { throw MoiError.invalidCurrency }
        guard ShoppingEntryRules.date(for: HouseholdDay(draft.date).key) != nil else { throw MoiError.invalidDate }
    }

    static func validate(_ draft: MoiEntryDraft) throws {
        _ = try HouseholdRules.requiredName(draft.name)
        guard [draft.village, draft.relation, draft.giftItem].allSatisfy({ $0.count <= maxText }),
              draft.notes.count <= maxNotes else { throw MoiError.tooLong }
        let amount = try amountMinorUnits(draft.amount)
        guard amount > 0 || clean(draft.giftItem) != nil else { throw MoiError.amountOrGift }
    }

    static func validate(_ draft: MoiPersonDraft) throws {
        _ = try HouseholdRules.requiredName(draft.name)
        guard [draft.village, draft.relation, draft.nextFunctionName].allSatisfy({ $0.count <= maxText }),
              draft.notes.count <= maxNotes else { throw MoiError.tooLong }
        if draft.hasNextFunction, ShoppingEntryRules.date(for: HouseholdDay(draft.nextFunctionDate).key) == nil { throw MoiError.invalidDate }
    }

    /// Empty means "gift only" (zero). Otherwise a positive amount with at most two decimals.
    static func amountMinorUnits(_ text: String) throws -> Int {
        var value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasSuffix(".") { value.removeLast() }
        guard !value.isEmpty else { return 0 }
        do { return try ExpenseRules.minorUnits(value) } catch { throw MoiError.invalidAmount }
    }

    static func clean(_ value: String) -> String? { InventoryRules.optional(value) }

    // MARK: People

    /// The same person is the same name in the same village, ignoring case, accents and spacing.
    static func personKey(name: String, village: String?) -> String {
        fold(name) + "|" + fold(village ?? "")
    }

    static func fold(_ value: String) -> String {
        value.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// Name suggestions while typing: names that start with the text first, then other matches.
    static func suggestions(for query: String, people: [MoiPersonRecord], limit: Int = 5) -> [MoiPersonRecord] {
        let text = fold(query)
        guard !text.isEmpty else { return [] }
        let starts = people.filter { fold($0.name).hasPrefix(text) }
        let contains = people.filter { !fold($0.name).hasPrefix(text) && (fold($0.name).contains(text) || fold($0.village).hasPrefix(text)) }
        let ordered = starts.sorted(by: byName) + contains.sorted(by: byName)
        return Array(ordered.prefix(limit))
    }

    static func matches(_ query: String, person: MoiPersonRecord) -> Bool {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return true }
        return [person.name, person.village, person.relation].contains { $0.localizedStandardContains(text) }
    }

    static func matches(_ query: String, function: MoiFunctionRecord) -> Bool {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return true }
        return [function.name, function.place, function.kind.rawValue].contains { $0.localizedStandardContains(text) }
    }

    private static func byName(_ lhs: MoiPersonRecord, _ rhs: MoiPersonRecord) -> Bool {
        let order = lhs.name.localizedStandardCompare(rhs.name)
        return order == .orderedSame ? lhs.village.localizedStandardCompare(rhs.village) == .orderedAscending : order == .orderedAscending
    }

    // MARK: Totals and ledger

    static func summary(_ entries: [MoiEntryRecord]) -> MoiFunctionSummary {
        MoiFunctionSummary(count: entries.count, totals: totals(entries),
                           gifts: entries.filter { !$0.gift.isEmpty }.count)
    }

    static func totals(_ entries: [MoiEntryRecord]) -> [String: Int] {
        entries.filter { $0.amount > 0 }.reduce(into: [:]) { $0[$1.currency, default: 0] += $1.amount }
    }

    static func positiveDifference(_ lhs: [String: Int], _ rhs: [String: Int]) -> [String: Int] {
        lhs.reduce(into: [:]) { result, item in
            let difference = item.value - (rhs[item.key] ?? 0)
            if difference > 0 { result[item.key] = difference }
        }
    }

    /// People who owe a return come first, soonest known function first, then everyone by name.
    static func ledger(people: [MoiPersonRecord], entries: [MoiEntryRecord]) -> [MoiLedgerRow] {
        let grouped = Dictionary(grouping: entries, by: \.personID)
        let rows = people.map { person in
            let mine = grouped[person.id] ?? []
            return MoiLedgerRow(person: person,
                                received: totals(mine.filter(\.received)),
                                given: totals(mine.filter { !$0.received }),
                                receivedGifts: mine.filter { $0.received && !$0.gift.isEmpty }.map(\.gift),
                                givenGifts: mine.filter { !$0.received && !$0.gift.isEmpty }.map(\.gift),
                                lastDay: mine.map(\.day).max())
        }
        return rows.sorted { lhs, rhs in
            if lhs.owesReturn != rhs.owesReturn { return lhs.owesReturn }
            if lhs.owesReturn {
                switch (lhs.person.nextFunctionDay, rhs.person.nextFunctionDay) {
                case let (left?, right?) where left != right: return left < right
                case (.some, nil): return true
                case (nil, .some): return false
                default: break
                }
            }
            return byName(lhs.person, rhs.person)
        }
    }

    /// Known functions from today on, soonest first.
    static func upcoming(_ rows: [MoiLedgerRow], today: String) -> [MoiLedgerRow] {
        rows.filter { ($0.person.nextFunctionDay ?? "") >= today }
            .sorted { ($0.person.nextFunctionDay ?? "", $0.person.name) < ($1.person.nextFunctionDay ?? "", $1.person.name) }
    }

    // MARK: Entry pad

    /// Customary amounts end in 1 (101, 501, 1001). Values are in whole currency units.
    static func quickAmounts(currency: String) -> [Int] {
        ["INR", "LKR", "NPR", "BDT", "PKR"].contains(currency) ? [101, 201, 501, 1001, 2001] : [21, 51, 101, 201, 501]
    }

    /// Applies one number-pad key. Invalid keys leave the amount unchanged.
    static func apply(_ key: MoiKey, to amount: String) -> String {
        switch key {
        case .delete:
            return String(amount.dropLast())
        case .decimal:
            guard !amount.contains(".") else { return amount }
            return (amount.isEmpty ? "0" : amount) + "."
        case .digit(let digit):
            guard (0...9).contains(digit) else { return amount }
            if let dot = amount.firstIndex(of: ".") {
                return amount[amount.index(after: dot)...].count < 2 ? amount + String(digit) : amount
            }
            if amount == "0" { return String(digit) }
            if amount.isEmpty, digit == 0 { return amount }
            return amount.count < maxIntegerDigits ? amount + String(digit) : amount
        }
    }

    // MARK: Formatting

    static func money(_ minor: Int, currency: String) -> String {
        (Decimal(minor) / 100).formatted(.currency(code: currency).precision(.fractionLength(minor % 100 == 0 ? 0 : 2)))
    }

    static func moneyList(_ totals: [String: Int]) -> String {
        totals.keys.sorted().compactMap { code in totals[code].map { money($0, currency: code) } }.joined(separator: " + ")
    }

    /// "501" for whole amounts, "12.50" otherwise; for amount fields and CSV cells.
    static func plainAmount(_ minor: Int) -> String {
        minor % 100 == 0 ? String(minor / 100) : ExpenseRules.amountText(minor)
    }

    static func dayLabel(_ day: String) -> String {
        guard let date = ShoppingEntryRules.date(for: day) else { return day }
        return date.formatted(.dateTime.day().month(.abbreviated).year())
    }

    // MARK: Export

    static func exportSheet(function: MoiFunctionRecord, entries: [MoiEntryRecord], people: [UUID: MoiPersonRecord]) -> MoiExportSheet {
        let ordered = entries.filter { $0.functionID == function.id }.sorted { $0.createdAt < $1.createdAt }
        let rows = ordered.enumerated().map { index, entry in
            let person = people[entry.personID]
            return MoiExportRow(number: index + 1, name: person?.name ?? "", village: person?.village ?? "",
                                relation: person?.relation ?? "", amount: entry.amount, currency: entry.currency,
                                gift: entry.gift, notes: entry.notes)
        }
        let summary = summary(ordered)
        var parts = ["\(summary.count) \(summary.count == 1 ? "entry" : "entries")"]
        if !summary.totals.isEmpty { parts.append(moneyList(summary.totals)) }
        if summary.gifts > 0 { parts.append("\(summary.gifts) \(summary.gifts == 1 ? "gift" : "gifts")") }
        let subtitle = [function.kind.rawValue, dayLabel(function.day), function.place,
                        function.hostedByUs ? "Moi received" : "Moi given"].filter { !$0.isEmpty }.joined(separator: " · ")
        return MoiExportSheet(title: function.name, subtitle: subtitle, received: function.hostedByUs, rows: rows,
                              summary: parts.joined(separator: " · "), fileName: fileName(function))
    }

    static func fileName(_ function: MoiFunctionRecord) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: " -"))
        let safe = String(String.UnicodeScalarView(function.name.unicodeScalars.map { allowed.contains($0) ? $0 : " " }))
            .split(separator: " ").joined(separator: " ")
        return "Moi \(function.day) \(safe.prefix(60))".trimmingCharacters(in: .whitespaces)
    }

    static func csv(_ sheet: MoiExportSheet) -> String {
        func cell(_ value: String) -> String {
            // Spreadsheet formula prefixes in user-entered text must stay literal.
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            let safe = ["=", "+", "-", "@", "\t", "\r"].contains(where: { trimmed.hasPrefix($0) }) ? "'" + value : value
            return "\"" + safe.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        let type = sheet.received ? "Received" : "Given"
        let lines = sheet.rows.map { row in
            [String(row.number), cell(row.name), cell(row.village), cell(row.relation), cell(type),
             row.amount > 0 ? plainAmount(row.amount) : "", row.amount > 0 ? cell(row.currency) : "",
             cell(row.gift), cell(row.notes)].joined(separator: ",")
        }
        return (["No.,Name,Village or town,Relation,Type,Amount,Currency,Gift,Note"] + lines).joined(separator: "\r\n")
    }
}
