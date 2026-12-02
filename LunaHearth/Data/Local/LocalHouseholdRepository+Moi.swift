import Foundation
import SwiftData

extension LocalHouseholdRepository {
    // MARK: Plain values for rules and views

    var moiFunctionRecords: [MoiFunctionRecord] { moiFunctions.map(MoiFunctionRecord.init) }
    var moiPersonRecords: [MoiPersonRecord] { moiPeople.map(MoiPersonRecord.init) }
    var moiEntryRecords: [MoiEntryRecord] {
        let functions = Dictionary(uniqueKeysWithValues: moiFunctions.map { ($0.id, $0) })
        return moiEntries.compactMap { entry in
            functions[entry.functionID].map { MoiEntryRecord(entry, function: $0) }
        }
    }
    var moiLedger: [MoiLedgerRow] { MoiRules.ledger(people: moiPersonRecords, entries: moiEntryRecords) }

    func moiExportSheet(for functionID: UUID) -> MoiExportSheet? {
        guard let function = moiFunctions.first(where: { $0.id == functionID }) else { return nil }
        let people = Dictionary(uniqueKeysWithValues: moiPersonRecords.map { ($0.id, $0) })
        return MoiRules.exportSheet(function: MoiFunctionRecord(function), entries: moiEntryRecords, people: people)
    }

    // MARK: Functions

    @discardableResult func saveMoiFunction(_ draft: MoiFunctionDraft, editing id: UUID? = nil) throws -> UUID {
        guard let home = household?.id else { throw HouseholdValidation.invalidReference }
        try MoiRules.validate(draft)
        let existing = id.flatMap { id in moiFunctions.first { $0.id == id } }
        guard id == nil || existing != nil else { throw HouseholdValidation.invalidReference }
        let name = try HouseholdRules.requiredName(draft.name)
        let function = existing ?? MoiFunction(householdID: home, name: name, kindRawValue: draft.kind.rawValue,
                                               day: HouseholdDay(draft.date).key, hostedByUs: draft.hostedByUs, currencyCode: draft.currency)
        try commit {
            function.name = name
            function.kindRawValue = draft.kind.rawValue
            function.day = HouseholdDay(draft.date).key
            function.place = MoiRules.clean(draft.place)
            function.hostedByUs = draft.hostedByUs
            function.notes = MoiRules.clean(draft.notes)
            if function.currencyCode != draft.currency {
                // Amounts were typed in the function's currency; a corrected currency relabels them.
                for entry in moiEntries where entry.functionID == function.id {
                    entry.currencyCode = draft.currency; entry.modifiedAt = .now
                }
            }
            function.currencyCode = draft.currency
            function.modifiedAt = .now
            if existing == nil { context.insert(function) }
        }
        return function.id
    }

    /// Removes the function and its entries. People stay when they still have other history.
    func deleteMoiFunction(_ id: UUID) throws {
        guard let function = moiFunctions.first(where: { $0.id == id }) else { throw HouseholdValidation.invalidReference }
        let removed = moiEntries.filter { $0.functionID == id }
        try commit {
            for entry in removed { context.delete(entry) }
            context.delete(function)
            prunePeople(Set(removed.map(\.personID)), removedEntries: Set(removed.map(\.id)))
        }
    }

    // MARK: Entries

    @discardableResult func saveMoiEntry(_ draft: MoiEntryDraft, functionID: UUID, editing id: UUID? = nil) throws -> UUID {
        guard let home = household?.id,
              let function = moiFunctions.first(where: { $0.id == functionID }) else { throw HouseholdValidation.invalidReference }
        try MoiRules.validate(draft)
        let existing = id.flatMap { id in moiEntries.first { $0.id == id } }
        guard id == nil || existing?.functionID == functionID else { throw HouseholdValidation.invalidReference }
        let name = try HouseholdRules.requiredName(draft.name)
        let village = MoiRules.clean(draft.village)
        let amount = try MoiRules.amountMinorUnits(draft.amount)
        let key = MoiRules.personKey(name: name, village: village)
        let match = moiPeople.first { MoiRules.personKey(name: $0.name, village: $0.village) == key }
        let person = match ?? MoiPerson(householdID: home, name: name, village: village)
        let previousPerson = existing?.personID
        let entry = existing ?? MoiEntry(householdID: home, functionID: functionID, personID: person.id,
                                         amountMinorUnits: amount, currencyCode: function.currencyCode)
        try commit {
            if match == nil { context.insert(person) }
            if let relation = MoiRules.clean(draft.relation), person.relation != relation {
                person.relation = relation; person.modifiedAt = .now
            }
            entry.personID = person.id
            entry.amountMinorUnits = amount
            entry.currencyCode = function.currencyCode
            entry.giftItem = MoiRules.clean(draft.giftItem)
            entry.notes = MoiRules.clean(draft.notes)
            entry.modifiedAt = .now
            if existing == nil { context.insert(entry) }
            if let previousPerson, previousPerson != person.id { prunePeople([previousPerson], movedEntry: entry.id) }
        }
        return entry.id
    }

    func deleteMoiEntry(_ id: UUID) throws {
        guard let entry = moiEntries.first(where: { $0.id == id }) else { throw HouseholdValidation.invalidReference }
        try commit {
            context.delete(entry)
            prunePeople([entry.personID], removedEntries: [entry.id])
        }
    }

    // MARK: People

    func saveMoiPerson(_ draft: MoiPersonDraft, editing id: UUID) throws {
        guard let person = moiPeople.first(where: { $0.id == id }) else { throw HouseholdValidation.invalidReference }
        try MoiRules.validate(draft)
        let name = try HouseholdRules.requiredName(draft.name)
        let village = MoiRules.clean(draft.village)
        let key = MoiRules.personKey(name: name, village: village)
        guard !moiPeople.contains(where: { $0.id != id && MoiRules.personKey(name: $0.name, village: $0.village) == key }) else {
            throw MoiError.duplicatePerson
        }
        try commit {
            person.name = name
            person.village = village
            person.relation = MoiRules.clean(draft.relation)
            person.nextFunctionDay = draft.hasNextFunction ? HouseholdDay(draft.nextFunctionDate).key : nil
            person.nextFunctionName = draft.hasNextFunction ? MoiRules.clean(draft.nextFunctionName) : nil
            person.notes = MoiRules.clean(draft.notes)
            person.modifiedAt = .now
        }
    }

    /// A person created only by an entry disappears with their last entry, unless the family
    /// added their own details (next function or notes).
    private func prunePeople(_ ids: Set<UUID>, removedEntries: Set<UUID> = [], movedEntry: UUID? = nil) {
        for person in moiPeople where ids.contains(person.id) {
            let stillUsed = moiEntries.contains { entry in
                entry.personID == person.id && !removedEntries.contains(entry.id) && entry.id != movedEntry
            }
            guard !stillUsed, person.nextFunctionDay == nil, person.notes == nil else { continue }
            context.delete(person)
        }
    }
}

extension MoiFunctionRecord {
    @MainActor init(_ model: MoiFunction) {
        self.init(id: model.id, name: model.name, kind: MoiFunctionKind(rawValue: model.kindRawValue) ?? .other,
                  day: model.day, place: model.place ?? "", hostedByUs: model.hostedByUs,
                  currency: model.currencyCode, notes: model.notes ?? "")
    }
}

extension MoiPersonRecord {
    @MainActor init(_ model: MoiPerson) {
        self.init(id: model.id, name: model.name, village: model.village ?? "", relation: model.relation ?? "",
                  nextFunctionDay: model.nextFunctionDay, nextFunctionName: model.nextFunctionName ?? "", notes: model.notes ?? "")
    }
}

extension MoiEntryRecord {
    @MainActor init(_ model: MoiEntry, function: MoiFunction) {
        self.init(id: model.id, functionID: model.functionID, personID: model.personID, amount: model.amountMinorUnits,
                  currency: model.currencyCode, gift: model.giftItem ?? "", notes: model.notes ?? "",
                  received: function.hostedByUs, day: function.day, createdAt: model.createdAt)
    }
}

extension MoiFunctionDraft {
    @MainActor init(_ model: MoiFunction) {
        name = model.name
        kind = MoiFunctionKind(rawValue: model.kindRawValue) ?? .other
        date = ShoppingEntryRules.date(for: model.day) ?? .now
        place = model.place ?? ""
        hostedByUs = model.hostedByUs
        currency = model.currencyCode
        notes = model.notes ?? ""
    }
}

extension MoiEntryDraft {
    @MainActor init(_ model: MoiEntry, person: MoiPerson?) {
        name = person?.name ?? ""
        village = person?.village ?? ""
        relation = person?.relation ?? ""
        amount = model.amountMinorUnits > 0 ? MoiRules.plainAmount(model.amountMinorUnits) : ""
        giftItem = model.giftItem ?? ""
        notes = model.notes ?? ""
    }
}

extension MoiPersonDraft {
    @MainActor init(_ model: MoiPerson) {
        name = model.name
        village = model.village ?? ""
        relation = model.relation ?? ""
        if let day = model.nextFunctionDay, let date = ShoppingEntryRules.date(for: day) {
            hasNextFunction = true; nextFunctionDate = date
        }
        nextFunctionName = model.nextFunctionName ?? ""
        notes = model.notes ?? ""
    }
}
