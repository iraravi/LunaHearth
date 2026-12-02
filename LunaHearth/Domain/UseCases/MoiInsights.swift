import Foundation

/// How the register lists one function's entries. The number always stays the order written.
enum MoiSort: String, CaseIterable, Identifiable, Sendable {
    case written, largest, name, village
    var id: String { rawValue }
    var label: String {
        switch self {
        case .written: "Order written"
        case .largest: "Largest first"
        case .name: "Name"
        case .village: "Village or town"
        }
    }
}

enum MoiFilter: String, CaseIterable, Identifiable, Sendable {
    case all, toCheck, notGivenBack, gifts
    var id: String { rawValue }
    var label: String {
        switch self {
        case .all: "All"
        case .toCheck: "To check"
        case .notGivenBack: "Not given back"
        case .gifts: "Gifts"
        }
    }
    /// "Not given back" only means something for moi we received.
    static func available(received: Bool) -> [MoiFilter] { received ? allCases : [.all, .toCheck, .gifts] }
}

enum MoiPeopleFilter: String, CaseIterable, Identifiable, Sendable {
    case everyone, toGiveBack, gaveMore
    var id: String { rawValue }
    var label: String {
        switch self {
        case .everyone: "Everyone"
        case .toGiveBack: "To give back"
        case .gaveMore: "We gave more"
        }
    }
}

enum MoiPeopleSort: String, CaseIterable, Identifiable, Sendable {
    case name, mostToGiveBack, recent
    var id: String { rawValue }
    var label: String {
        switch self {
        case .name: "Name"
        case .mostToGiveBack: "Most to give back"
        case .recent: "Most recent"
        }
    }
}

struct MoiNumberedEntry: Identifiable, Equatable, Sendable {
    let number: Int
    let entry: MoiEntryRecord
    var id: UUID { entry.id }
}

struct MoiEntryGroup: Identifiable, Equatable, Sendable {
    /// Empty when the list is not grouped.
    let title: String
    let rows: [MoiNumberedEntry]
    let totals: [String: Int]
    var id: String { title }
}

struct MoiAmountBand: Identifiable, Equatable, Sendable {
    let label: String
    let count: Int
    var id: String { label }
}

struct MoiPlaceTotal: Identifiable, Equatable, Sendable {
    let place: String
    let count: Int
    let totals: [String: Int]
    var id: String { place }
}

/// A quick read of one function's register, in its main currency.
struct MoiInsight: Equatable, Sendable {
    let people: Int
    let unknown: Int
    let currency: String
    let average: Int?
    let largest: Int?
    let common: Int?
    let bands: [MoiAmountBand]
    let places: [MoiPlaceTotal]
}

/// Earlier moi with one person at other functions.
struct MoiHistoryItem: Identifiable, Equatable, Sendable {
    let id: UUID
    let functionName: String
    let day: String
    let amount: Int
    let currency: String
    let gift: String
    let received: Bool
}

extension MoiRules {
    /// Entries come in the order they were written; the number never changes with sorting.
    static func numbered(_ entries: [MoiEntryRecord]) -> [MoiNumberedEntry] {
        entries.enumerated().map { MoiNumberedEntry(number: $0.offset + 1, entry: $0.element) }
    }

    static func keeps(_ entry: MoiEntryRecord, filter: MoiFilter, statuses: [UUID: MoiReturnStatus]) -> Bool {
        switch filter {
        case .all: true
        case .toCheck: entry.isIncomplete
        // An unknown giver cannot be given back, so it is left to "To check".
        case .notGivenBack: entry.received && entry.contactID != nil && statuses[entry.id] != .givenBack
        case .gifts: !entry.gift.isEmpty
        }
    }

    static func arrange(_ rows: [MoiNumberedEntry], filter: MoiFilter, sort: MoiSort,
                        statuses: [UUID: MoiReturnStatus], people: [UUID: ContactRecord]) -> [MoiEntryGroup] {
        let kept = rows.filter { keeps($0.entry, filter: filter, statuses: statuses) }
        guard !kept.isEmpty else { return [] }
        func name(_ row: MoiNumberedEntry) -> String? { row.entry.contactID.flatMap { people[$0]?.name } }
        switch sort {
        case .written:
            return [MoiEntryGroup(title: "", rows: kept, totals: totals(kept.map(\.entry)))]
        case .largest:
            let sorted = kept.sorted {
                let lhs = ($0.entry.amount, $0.entry.giftValue ?? 0), rhs = ($1.entry.amount, $1.entry.giftValue ?? 0)
                return lhs == rhs ? $0.number < $1.number : lhs > rhs
            }
            return [MoiEntryGroup(title: "", rows: sorted, totals: totals(kept.map(\.entry)))]
        case .name:
            let sorted = kept.sorted {
                switch (name($0), name($1)) {
                case let (lhs?, rhs?):
                    let order = lhs.localizedStandardCompare(rhs)
                    return order == .orderedSame ? $0.number < $1.number : order == .orderedAscending
                case (.some, nil): return true
                case (nil, .some): return false
                case (nil, nil): return $0.number < $1.number
                }
            }
            return [MoiEntryGroup(title: "", rows: sorted, totals: totals(kept.map(\.entry)))]
        case .village:
            let noPlace = "No village or town"
            var titles: [String: String] = [:]
            let grouped = Dictionary(grouping: kept) { row -> String in
                let place = row.entry.contactID.flatMap { people[$0]?.village } ?? ""
                let key = fold(place)
                if titles[key] == nil { titles[key] = place.isEmpty ? noPlace : place }
                return key
            }
            return grouped.keys.sorted { lhs, rhs in
                if lhs.isEmpty != rhs.isEmpty { return !lhs.isEmpty }
                return (titles[lhs] ?? "").localizedStandardCompare(titles[rhs] ?? "") == .orderedAscending
            }.map { key in
                let rows = (grouped[key] ?? []).sorted { $0.number < $1.number }
                return MoiEntryGroup(title: titles[key] ?? noPlace, rows: rows, totals: totals(rows.map(\.entry)))
            }
        }
    }

    /// Bands follow the customary amounts so the chart reads like the notebook does.
    static let bandLimits = [101, 251, 501, 1001, 2001]

    static func insight(_ entries: [MoiEntryRecord], people: [UUID: ContactRecord], currency preferred: String) -> MoiInsight {
        let paid = entries.filter { $0.amount > 0 }
        let counts = Dictionary(grouping: paid, by: \.currency).mapValues(\.count)
        let currency = counts[preferred] != nil || counts.isEmpty ? preferred
            : counts.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }[0].key
        let amounts = paid.filter { $0.currency == currency }.map(\.amount)
        let frequency = Dictionary(grouping: amounts, by: { $0 }).mapValues(\.count)
        let common = frequency.max { $0.value == $1.value ? $0.key < $1.key : $0.value < $1.value }
        var bands: [MoiAmountBand] = []
        var lower = 0
        for limit in bandLimits.map({ $0 * 100 }) {
            let count = amounts.filter { $0 > lower && $0 <= limit }.count
            if count > 0 { bands.append(MoiAmountBand(label: "Up to \(money(limit, currency: currency))", count: count)) }
            lower = limit
        }
        let above = amounts.filter { $0 > lower }.count
        if above > 0 { bands.append(MoiAmountBand(label: "Over \(money(lower, currency: currency))", count: above)) }

        var placeTitles: [String: String] = [:]
        var byPlace: [String: [(String, MoiEntryRecord)]] = [:]
        for entry in entries {
            guard let id = entry.contactID, let place = people[id]?.village, !place.isEmpty else { continue }
            let key = fold(place)
            if placeTitles[key] == nil { placeTitles[key] = place }
            byPlace[key, default: []].append((key, entry))
        }
        let unsorted: [MoiPlaceTotal] = byPlace.map { key, pairs in
            MoiPlaceTotal(place: placeTitles[key] ?? key, count: pairs.count, totals: totals(pairs.map(\.1)))
        }
        let places = unsorted.sorted { lhs, rhs in
            lhs.count == rhs.count ? lhs.place.localizedStandardCompare(rhs.place) == .orderedAscending : lhs.count > rhs.count
        }

        let givers: Set<UUID> = Set(entries.compactMap(\.contactID))
        let unknown: Int = entries.filter { $0.contactID == nil }.count
        let sum: Int = amounts.reduce(0, +)
        let average: Int? = amounts.isEmpty ? nil : Int((Double(sum) / Double(amounts.count)).rounded())
        let repeated: Int? = (common?.value ?? 0) > 1 ? common?.key : nil
        return MoiInsight(people: givers.count, unknown: unknown, currency: currency, average: average,
                          largest: amounts.max(), common: repeated, bands: bands, places: Array(places.prefix(5)))
    }

    /// What this person gave us and we gave them at other functions, newest first.
    static func history(contactID: UUID, entries: [MoiEntryRecord], excluding functionID: UUID,
                        functionNames: [UUID: String]) -> [MoiHistoryItem] {
        entries.filter { $0.contactID == contactID && $0.functionID != functionID }
            .sorted { $0.day == $1.day ? $0.createdAt > $1.createdAt : $0.day > $1.day }
            .map { MoiHistoryItem(id: $0.id, functionName: functionNames[$0.functionID] ?? "", day: $0.day,
                                  amount: $0.amount, currency: $0.currency, gift: $0.gift, received: $0.received) }
    }

    /// Entries already written for the same person at this function, so a giver is not written twice by mistake.
    static func duplicates(contactID: UUID?, name: String, village: String, functionID: UUID, editing: UUID?,
                           entries: [MoiEntryRecord], people: [UUID: ContactRecord]) -> [MoiEntryRecord] {
        let key = personKey(name: name, village: village)
        guard contactID != nil || !fold(name).isEmpty else { return [] }
        return entries.filter { entry in
            guard entry.functionID == functionID, entry.id != editing, let other = entry.contactID else { return false }
            if let contactID { return other == contactID }
            return people[other].map { personKey(name: $0.name, village: $0.village) } == key
        }
    }

    /// The person whose name and village match what was typed, when the family did not pick one.
    static func exactPerson(name: String, village: String, people: [ContactRecord]) -> ContactRecord? {
        guard !fold(name).isEmpty else { return nil }
        let key = personKey(name: name, village: village)
        return people.first { personKey(name: $0.name, village: $0.village) == key }
    }

    static func arrangePeople(_ rows: [MoiLedgerRow], filter: MoiPeopleFilter, sort: MoiPeopleSort) -> [MoiLedgerRow] {
        let kept = rows.filter { row in
            switch filter {
            case .everyone: true
            case .toGiveBack: row.owesReturn
            case .gaveMore: !row.givenMore.isEmpty
            }
        }
        switch sort {
        case .name:
            return kept.sorted(by: { byName($0.person, $1.person) })
        case .mostToGiveBack:
            return kept.sorted {
                let lhs = $0.toGiveBack.values.reduce(0, +), rhs = $1.toGiveBack.values.reduce(0, +)
                return lhs == rhs ? byName($0.person, $1.person) : lhs > rhs
            }
        case .recent:
            return kept.sorted {
                ($0.lastDay ?? "") == ($1.lastDay ?? "") ? byName($0.person, $1.person) : ($0.lastDay ?? "") > ($1.lastDay ?? "")
            }
        }
    }
}
