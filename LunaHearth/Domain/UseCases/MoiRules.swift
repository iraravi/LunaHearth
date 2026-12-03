import Foundation

enum MoiKey: Hashable, Sendable {
    case digit(Int), decimal, delete
}

/// How the suggested return is worked out. The family always decides the final amount.
enum GiveBackRule: String, CaseIterable, Identifiable, Sendable {
    case same, plusFixed, roundUp
    var id: String { rawValue }
    var label: String {
        switch self {
        case .same: "Same as they gave"
        case .plusFixed: "Same plus a fixed amount"
        case .roundUp: "Round up to 101, 501, 1001…"
        }
    }
}

/// Where a received moi stands: matched by what we gave the same family, oldest first.
enum MoiReturnStatus: String, Sendable {
    case givenBack, partly, notYet
    var label: String {
        switch self {
        case .givenBack: "Given back"
        case .partly: "Partly given back"
        case .notYet: "Not given back yet"
        }
    }
}

struct MoiEntryDraft: Equatable {
    /// A person picked from the suggestions. Otherwise found or added by name and village.
    var contactID: UUID?
    var name = ""
    var village = ""
    var relation = ""
    var phone = ""
    var amount = ""
    var currency = ExpenseRules.defaultCurrency
    var giftItem = ""
    var giftValue = ""
    var jointWith = ""
    var needsCheck = false
    var settled = false
    var addToExpenses = false
    var notes = ""
}

struct MoiEntryRecord: Identifiable, Equatable, Sendable {
    let id: UUID
    let functionID: UUID
    let contactID: UUID?
    let amount: Int
    let currency: String
    let gift: String
    let giftValue: Int?
    let jointWith: String
    let settled: Bool
    let needsCheck: Bool
    let addedBy: String
    let notes: String
    /// True when the entry belongs to a function we hosted.
    let received: Bool
    let day: String
    let createdAt: Date
    /// Unknown giver, no amount or gift, or marked for checking.
    var isIncomplete: Bool { contactID == nil || needsCheck || (amount == 0 && gift.isEmpty) }
}

struct MoiFunctionSummary: Equatable, Sendable {
    let count: Int
    let totals: [String: Int]
    let gifts: Int
    let giftValues: [String: Int]
    let incomplete: Int
}

struct MoiLedgerRow: Identifiable, Equatable, Sendable {
    let person: ContactRecord
    let received: [String: Int]
    let given: [String: Int]
    /// Received amounts the family marked as already given back outside the app.
    let settled: [String: Int]
    let receivedGifts: [String]
    let givenGifts: [String]
    let settledGifts: Int
    let lastDay: String?
    var id: UUID { person.id }
    /// What they gave us that is not yet matched, per currency.
    var toGiveBack: [String: Int] { MoiRules.positiveDifference(MoiRules.positiveDifference(received, settled), given) }
    /// What we gave beyond what they gave us, per currency.
    var givenMore: [String: Int] { MoiRules.positiveDifference(given, received) }
    var giftsToGiveBack: Int { max(0, receivedGifts.count - settledGifts - givenGifts.count) }
    var owesReturn: Bool { !toGiveBack.isEmpty || giftsToGiveBack > 0 }
}

struct MoiYearTotal: Identifiable, Equatable, Sendable {
    let year: String
    let received: [String: Int]
    let given: [String: Int]
    var id: String { year }
}

struct MoiExportRow: Equatable, Sendable {
    let number: Int
    let name: String
    let village: String
    let phone: String
    let relation: String
    let amount: Int
    let currency: String
    let gift: String
    let giftValue: Int?
    let jointWith: String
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

/// A line typed or pasted from an old paper notebook, before the family confirms it.
struct MoiNotebookLine: Identifiable, Equatable, Sendable {
    let id: Int
    let source: String
    var draft: MoiEntryDraft
}

enum MoiError: LocalizedError, Equatable {
    case nothingToSave, invalidAmount, tooLong
    var errorDescription: String? {
        switch self {
        case .nothingToSave: "Enter a name, an amount or a gift."
        case .invalidAmount: "Enter an amount with up to two decimal places, for example 501."
        case .tooLong: "Keep names, places and gifts under 200 characters and notes under 1,000 characters."
        }
    }
}

enum MoiRules {
    static let maxText = FunctionRules.maxText
    static let maxNotes = FunctionRules.maxNotes
    static let maxIntegerDigits = 10

    // MARK: Validation

    /// An entry needs at least one of name, amount or gift. Anything missing is flagged for checking.
    static func validate(_ draft: MoiEntryDraft) throws {
        guard [draft.name, draft.village, draft.relation, draft.giftItem, draft.jointWith].allSatisfy({ $0.count <= maxText }),
              draft.phone.count <= FunctionRules.maxPhone, draft.notes.count <= maxNotes else { throw MoiError.tooLong }
        guard ExpenseRules.currencies.contains(draft.currency) else { throw MoiError.invalidAmount }
        let amount = try amountMinorUnits(draft.amount)
        _ = try giftValue(draft.giftValue)
        let hasName = !draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        guard draft.contactID != nil || hasName || amount > 0 || clean(draft.giftItem) != nil else { throw MoiError.nothingToSave }
        if hasName { _ = try HouseholdRules.requiredName(draft.name) }
    }

    /// Empty means "gift only" or "not known" (zero). Otherwise a positive amount with at most two decimals.
    static func amountMinorUnits(_ text: String) throws -> Int {
        var value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasSuffix(".") { value.removeLast() }
        guard !value.isEmpty else { return 0 }
        do { return try ExpenseRules.minorUnits(value) } catch { throw MoiError.invalidAmount }
    }

    static func giftValue(_ text: String) throws -> Int? {
        let value = try amountMinorUnits(text)
        return value > 0 ? value : nil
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
    static func suggestions(for query: String, people: [ContactRecord], limit: Int = 5) -> [ContactRecord] {
        let text = fold(query)
        guard !text.isEmpty else { return [] }
        let starts = people.filter { fold($0.name).hasPrefix(text) }
        let contains = people.filter { !fold($0.name).hasPrefix(text) && (fold($0.name).contains(text) || fold($0.village).hasPrefix(text)) }
        let ordered = starts.sorted(by: byName) + contains.sorted(by: byName)
        return Array(ordered.prefix(limit))
    }

    /// Search by name (any script, including Tamil), village, relation or phone digits.
    static func matches(_ query: String, person: ContactRecord) -> Bool {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return true }
        let digits = FunctionRules.digits(text)
        if digits.count >= 3, FunctionRules.digits(person.phone).contains(digits) { return true }
        return [person.name, person.village, person.relation].contains { $0.localizedStandardContains(text) }
    }

    static func byName(_ lhs: ContactRecord, _ rhs: ContactRecord) -> Bool {
        let order = lhs.name.localizedStandardCompare(rhs.name)
        return order == .orderedSame ? lhs.village.localizedStandardCompare(rhs.village) == .orderedAscending : order == .orderedAscending
    }

    // MARK: Totals and ledger

    static func summary(_ entries: [MoiEntryRecord]) -> MoiFunctionSummary {
        MoiFunctionSummary(count: entries.count, totals: totals(entries),
                           gifts: entries.filter { !$0.gift.isEmpty }.count,
                           giftValues: entries.reduce(into: [:]) { if let value = $1.giftValue { $0[$1.currency, default: 0] += value } },
                           incomplete: entries.filter(\.isIncomplete).count)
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
    static func ledger(people: [ContactRecord], entries: [MoiEntryRecord]) -> [MoiLedgerRow] {
        let grouped = Dictionary(grouping: entries.filter { $0.contactID != nil }, by: { $0.contactID! })
        let rows = people.compactMap { person -> MoiLedgerRow? in
            guard let mine = grouped[person.id] else { return nil }
            let received = mine.filter(\.received)
            return MoiLedgerRow(person: person,
                                received: totals(received),
                                given: totals(mine.filter { !$0.received }),
                                settled: totals(received.filter(\.settled)),
                                receivedGifts: received.filter { !$0.gift.isEmpty }.map(\.gift),
                                givenGifts: mine.filter { !$0.received && !$0.gift.isEmpty }.map(\.gift),
                                settledGifts: received.filter { $0.settled && !$0.gift.isEmpty }.count,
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

    /// Status of each received entry. What we gave the same family is set against what they
    /// gave us, oldest first, per currency; gifts are matched by count.
    static func returnStatuses(_ entries: [MoiEntryRecord]) -> [UUID: MoiReturnStatus] {
        var result: [UUID: MoiReturnStatus] = [:]
        let byPerson = Dictionary(grouping: entries.filter { $0.contactID != nil }, by: { $0.contactID! })
        for (_, mine) in byPerson {
            var pool = totals(mine.filter { !$0.received })
            var giftPool = mine.filter { !$0.received && !$0.gift.isEmpty }.count
            let received = mine.filter(\.received).sorted { ($0.day, $0.createdAt) < ($1.day, $1.createdAt) }
            for entry in received {
                if entry.settled { result[entry.id] = .givenBack; continue }
                var cash: MoiReturnStatus? = nil
                if entry.amount > 0 {
                    let available = pool[entry.currency] ?? 0
                    cash = available >= entry.amount ? .givenBack : (available > 0 ? .partly : .notYet)
                    pool[entry.currency] = max(0, available - entry.amount)
                }
                var gift: MoiReturnStatus? = nil
                if !entry.gift.isEmpty {
                    gift = giftPool > 0 ? .givenBack : .notYet
                    giftPool = max(0, giftPool - 1)
                }
                switch (cash, gift) {
                case let (cash?, gift?): result[entry.id] = cash == gift ? cash : .partly
                case let (cash?, nil): result[entry.id] = cash
                case let (nil, gift?): result[entry.id] = gift
                default: break
                }
            }
        }
        return result
    }

    /// Received and given per calendar year, newest year first.
    static func yearTotals(_ entries: [MoiEntryRecord]) -> [MoiYearTotal] {
        Dictionary(grouping: entries, by: { String($0.day.prefix(4)) })
            .map { MoiYearTotal(year: $0.key, received: totals($0.value.filter(\.received)), given: totals($0.value.filter { !$0.received })) }
            .filter { !$0.received.isEmpty || !$0.given.isEmpty }
            .sorted { $0.year > $1.year }
    }

    /// Known functions from today on, soonest first.
    static func upcoming(_ rows: [MoiLedgerRow], today: String) -> [MoiLedgerRow] {
        rows.filter { ($0.person.nextFunctionDay ?? "") >= today }
            .sorted { ($0.person.nextFunctionDay ?? "", $0.person.name) < ($1.person.nextFunctionDay ?? "", $1.person.name) }
    }

    // MARK: Giving back

    /// Customary amounts end in 1. Beyond the list, the next 5,000 plus one.
    static let customaryAmounts = [11, 21, 51, 101, 151, 201, 251, 301, 501, 751, 1001, 1501, 2001, 2501, 3001, 5001, 7501, 10001]

    /// Suggested return in minor units for an outstanding amount. `extra` is in whole units.
    static func suggestedReturn(_ outstanding: Int, rule: GiveBackRule, extra: Int = 0) -> Int {
        guard outstanding > 0 else { return 0 }
        switch rule {
        case .same:
            return outstanding
        case .plusFixed:
            return outstanding + max(0, extra) * 100
        case .roundUp:
            let whole = (outstanding + 99) / 100
            if let next = customaryAmounts.first(where: { $0 >= whole }) { return next * 100 }
            return (((whole - 1) / 5_000 + 1) * 5_000 + 1) * 100
        }
    }

    static func suggestedReturns(_ outstanding: [String: Int], rule: GiveBackRule, extra: Int = 0) -> [String: Int] {
        outstanding.mapValues { suggestedReturn($0, rule: rule, extra: extra) }
    }

    // MARK: Paper notebook

    /// Reads one entry per line: "Murugan, Melur, 1001", "Lakshmi 501 silver lamp" or
    /// "Senthil - Trichy - ₹201". Nothing is saved until the family checks the lines.
    static func parseNotebook(_ text: String, currency: String) -> [MoiNotebookLine] {
        text.components(separatedBy: .newlines).enumerated().compactMap { index, raw in
            // "2,001" and "5,00,000" are one number, not two fields.
            let line = raw.trimmingCharacters(in: .whitespaces)
                .replacingOccurrences(of: #"(?<=\d),(?=\d)"#, with: "", options: .regularExpression)
            guard line.unicodeScalars.contains(where: CharacterSet.alphanumerics.contains) else { return nil }
            var draft = MoiEntryDraft(currency: currency)
            let separators = CharacterSet(charactersIn: ",\t;|")
            var parts = line.components(separatedBy: separators)
            if parts.count == 1 { parts = line.components(separatedBy: " - ") }
            parts = parts.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            var words: [String] = []
            if parts.count > 1 {
                for part in parts {
                    if draft.amount.isEmpty, let amount = notebookAmount(part) { draft.amount = amount } else { words.append(part) }
                }
                draft.name = words.first ?? ""
                draft.village = words.count > 1 ? words[1] : ""
                draft.giftItem = words.dropFirst(2).joined(separator: ", ")
            } else {
                // No separators: the first number is the amount, words before it the name, after it a gift.
                let tokens = line.split(separator: " ").map(String.init)
                if let at = tokens.firstIndex(where: { notebookAmount($0) != nil }) {
                    draft.amount = notebookAmount(tokens[at]) ?? ""
                    if at == 0 {
                        draft.name = tokens.dropFirst().joined(separator: " ")
                    } else {
                        draft.name = tokens[..<at].joined(separator: " ")
                        draft.giftItem = tokens[(at + 1)...].joined(separator: " ")
                    }
                } else {
                    draft.name = line
                }
            }
            draft.name = String(draft.name.prefix(maxText)); draft.village = String(draft.village.prefix(maxText))
            draft.giftItem = String(draft.giftItem.prefix(maxText))
            draft.needsCheck = draft.name.isEmpty || (draft.amount.isEmpty && draft.giftItem.isEmpty)
            return MoiNotebookLine(id: index, source: line, draft: draft)
        }
    }

    /// "₹1,001", "Rs.501", "501/-" or Tamil digits become "1001", "501". Not a number: nil.
    static func notebookAmount(_ text: String) -> String? {
        let tamil = Array("௦௧௨௩௪௫௬௭௮௯")
        var value = String(text.map { character in tamil.firstIndex(of: character).map { Character(String($0)) } ?? character })
        for mark in ["₹", "Rs.", "Rs", "rs.", "rs", "INR", "$", "/-", ","] { value = value.replacingOccurrences(of: mark, with: "") }
        value = value.trimmingCharacters(in: .whitespaces)
        guard !value.isEmpty, value.allSatisfy({ $0.isASCII && ($0.isNumber || $0 == ".") }),
              let minor = try? amountMinorUnits(value), minor > 0 else { return nil }
        return plainAmount(minor)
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

    static func exportSheet(function: FunctionRecord, entries: [MoiEntryRecord], people: [UUID: ContactRecord]) -> MoiExportSheet {
        let ordered = entries.filter { $0.functionID == function.id }.sorted { $0.createdAt < $1.createdAt }
        let rows = ordered.enumerated().map { index, entry in
            let person = entry.contactID.flatMap { people[$0] }
            return MoiExportRow(number: index + 1, name: person?.name ?? "Unknown", village: person?.village ?? "",
                                phone: person?.phone ?? "", relation: person?.relation ?? "", amount: entry.amount,
                                currency: entry.currency, gift: entry.gift, giftValue: entry.giftValue,
                                jointWith: entry.jointWith, notes: entry.notes)
        }
        let summary = summary(ordered)
        var parts = ["\(summary.count) \(summary.count == 1 ? "entry" : "entries")"]
        if !summary.totals.isEmpty { parts.append(moneyList(summary.totals)) }
        if summary.gifts > 0 { parts.append("\(summary.gifts) \(summary.gifts == 1 ? "gift" : "gifts")") }
        let subtitle = [function.kindLabel, dayLabel(function.day), function.venue,
                        function.hostedByUs ? "Gifts received" : "Gifts given"].filter { !$0.isEmpty }.joined(separator: " · ")
        return MoiExportSheet(title: function.name, subtitle: subtitle, received: function.hostedByUs, rows: rows,
                              summary: parts.joined(separator: " · "), fileName: fileName(function))
    }

    static func fileName(_ function: FunctionRecord) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: " -"))
        let safe = String(String.UnicodeScalarView(function.name.unicodeScalars.map { allowed.contains($0) ? $0 : " " }))
            .split(separator: " ").joined(separator: " ")
        return "Gifts \(function.day) \(safe.prefix(60))".trimmingCharacters(in: .whitespaces)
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
            [String(row.number), cell(row.name), cell(row.village), cell(row.phone), cell(row.relation), cell(type),
             row.amount > 0 ? plainAmount(row.amount) : "", row.amount > 0 || row.giftValue != nil ? cell(row.currency) : "",
             cell(row.gift), row.giftValue.map(plainAmount) ?? "", cell(row.jointWith), cell(row.notes)].joined(separator: ",")
        }
        return (["No.,Name,Village or town,Phone,Relation,Type,Amount,Currency,Gift,Gift value,Together with,Note"] + lines).joined(separator: "\r\n")
    }
}
