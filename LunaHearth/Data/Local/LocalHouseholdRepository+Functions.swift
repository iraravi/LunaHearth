import Foundation
import SwiftData

extension LocalHouseholdRepository {
    // MARK: Plain values for rules and views

    var functionRecords: [FunctionRecord] { functions.map(FunctionRecord.init) }
    var contactRecords: [ContactRecord] { functionContacts.map(ContactRecord.init) }
    var moiEntryRecords: [MoiEntryRecord] {
        let byID = Dictionary(uniqueKeysWithValues: functions.map { ($0.id, $0) })
        return moiEntries.compactMap { entry in byID[entry.functionID].map { MoiEntryRecord(entry, function: $0) } }
    }
    var moiLedger: [MoiLedgerRow] { MoiRules.ledger(people: contactRecords, entries: moiEntryRecords) }

    func function(_ id: UUID) -> FamilyFunction? { functions.first { $0.id == id } }
    func contact(_ id: UUID?) -> FunctionContact? { id.flatMap { id in functionContacts.first { $0.id == id } } }
    func guestRecords(for functionID: UUID) -> [GuestRecord] { functionGuests.filter { $0.functionID == functionID }.map(GuestRecord.init) }
    func vendorRecords(for functionID: UUID) -> [VendorRecord] { functionVendors.filter { $0.functionID == functionID }.map(VendorRecord.init) }
    func functionSpending(_ functionID: UUID) -> [ExpenseReportItem] {
        let ids = Set(functionExpenses.filter { $0.functionID == functionID }.map(\.id))
        return functionExpenseReportItems.filter { ids.contains($0.id) }
    }
    var functionExpenseReportItems: [ExpenseReportItem] {
        functionExpenses.map { ExpenseReportItem(id: $0.id, merchant: $0.merchant, day: $0.day, amount: $0.amountMinorUnits,
            currency: $0.currencyCode, category: ExpenseCategory(rawValue: $0.categoryRawValue) ?? .other, isRefund: $0.isRefund, notes: $0.notes ?? "") }
    }

    func moiExportSheet(for functionID: UUID) -> MoiExportSheet? {
        guard let function = function(functionID) else { return nil }
        let people = Dictionary(uniqueKeysWithValues: contactRecords.map { ($0.id, $0) })
        return MoiRules.exportSheet(function: FunctionRecord(function), entries: moiEntryRecords, people: people)
    }

    // MARK: Functions

    @discardableResult func saveFunction(_ draft: FunctionDraft, editing id: UUID? = nil) throws -> UUID {
        guard let home = household?.id else { throw HouseholdValidation.invalidReference }
        try FunctionRules.validate(draft)
        let existing = id.flatMap(function)
        guard id == nil || existing != nil else { throw HouseholdValidation.invalidReference }
        let name = try HouseholdRules.requiredName(draft.name)
        let day = HouseholdDay(draft.date).key
        let function = existing ?? FamilyFunction(householdID: home, name: name, kindRawValue: draft.kind.rawValue, day: day,
                                                  hostedByUs: draft.hostedByUs, currencyCode: draft.currency)
        try commit {
            function.name = name
            function.kindRawValue = draft.kind.rawValue
            function.customKind = draft.kind == .other ? FunctionRules.clean(draft.customKind) : nil
            function.day = day
            function.startMinutes = draft.hasTime ? FunctionRules.minutes(of: draft.time) : nil
            function.venue = FunctionRules.clean(draft.venue)
            function.hosts = FunctionRules.clean(draft.hosts)
            function.hostedByUs = draft.hostedByUs
            function.currencyCode = draft.currency
            function.moiEnabled = draft.moiEnabled
            function.sharedWithFamily = draft.sharedWithFamily
            function.shareMoi = draft.sharedWithFamily && draft.shareMoi
            function.showOnHomeLists = draft.showOnHomeLists
            function.countInHomeSpending = draft.countInHomeSpending
            function.returnGiftsPlanned = try FunctionRules.count(draft.returnGiftsPlanned)
            function.budgetMinorUnits = try FunctionRules.optionalAmount(draft.budget)
            function.notes = FunctionRules.clean(draft.notes)
            function.modifiedAt = .now
            if existing == nil { context.insert(function) }
            syncCalendarEvent(for: function, show: draft.showInCalendar)
        }
        return function.id
    }

    /// Keeps the function's entry in the app's Calendar in step with its name, date and time.
    func syncCalendarEvent(for function: FamilyFunction, show: Bool) {
        let linked = function.calendarEventID.flatMap { id in events.first { $0.id == id } }
        guard show, let start = FunctionRules.date(day: function.day, minutes: function.startMinutes ?? 9 * 60) else {
            if let linked { removeCalendarEvent(linked) }
            function.calendarEventID = nil
            return
        }
        let event = linked ?? FamilyEvent(householdID: function.householdID, title: function.name, startAt: start,
                                          endAt: start.addingTimeInterval(3 * 3600))
        event.title = function.name
        event.startAt = start
        event.endAt = start.addingTimeInterval(3 * 3600)
        event.notes = function.venue
        event.modifiedAt = .now
        if linked == nil { context.insert(event) }
        function.calendarEventID = event.id
    }

    private func removeCalendarEvent(_ event: FamilyEvent) {
        if let link = calendarDeliveryLinks.first(where: { $0.eventID == event.id }) {
            link.enabled = false; link.deleteRequested = false; link.token = UUID(); link.attemptedAt = nil
        }
        context.delete(event)
    }

    /// Removes the function and everything planned for it. People stay while they have other history.
    func deleteFunction(_ id: UUID) throws {
        guard let function = function(id) else { throw HouseholdValidation.invalidReference }
        try commit { removeFunctionGraph(function) }
    }

    func removeFunctionGraph(_ function: FamilyFunction, keepingCalendar: Bool = false) {
        let id = function.id
        let people = Set(moiEntries.filter { $0.functionID == id }.compactMap(\.contactID) + functionGuests.filter { $0.functionID == id }.map(\.contactID))
        let removed = Set(moiEntries.filter { $0.functionID == id }.map(\.id) + functionGuests.filter { $0.functionID == id }.map(\.id))
        for entry in moiEntries where entry.functionID == id { context.delete(entry) }
        for guest in functionGuests where guest.functionID == id { context.delete(guest) }
        for vendor in functionVendors where vendor.functionID == id { context.delete(vendor) }
        for item in functionPlanItems where item.functionID == id { context.delete(item) }
        for wish in functionWishes where wish.functionID == id { context.delete(wish) }
        let tasks = functionTasks.filter { $0.functionID == id }
        for link in reminderDeliveryLinks where tasks.contains(where: { $0.id == link.taskID }) { context.delete(link) }
        for task in tasks { context.delete(task) }
        for item in functionGroceries where item.functionID == id { context.delete(item) }
        let spending = functionExpenses.filter { $0.functionID == id }
        unlinkPurchases(fromExpenses: Set(spending.map(\.id)))
        for item in spending { context.delete(item) }
        for meal in functionMeals where meal.functionID == id { context.delete(meal) }
        if !keepingCalendar, let event = function.calendarEventID.flatMap({ id in events.first { $0.id == id } }) { removeCalendarEvent(event) }
        context.delete(function)
        pruneContacts(people, removing: removed)
    }

    /// Everything that belongs to these functions, for leaving them out of a sync check.
    func functionChildIDs(_ ids: Set<UUID>) -> Set<UUID> {
        guard !ids.isEmpty else { return [] }
        var children = functionGuests.filter { ids.contains($0.functionID) }.map(\.id)
        children += moiEntries.filter { ids.contains($0.functionID) }.map(\.id)
        children += functionVendors.filter { ids.contains($0.functionID) }.map(\.id)
        children += functionPlanItems.filter { ids.contains($0.functionID) }.map(\.id)
        children += functionWishes.filter { ids.contains($0.functionID) }.map(\.id)
        children += functionTasks.filter { $0.functionID.map(ids.contains) == true }.map(\.id)
        children += functionGroceries.filter { $0.functionID.map(ids.contains) == true }.map(\.id)
        children += functionExpenses.filter { $0.functionID.map(ids.contains) == true }.map(\.id)
        children += functionMeals.filter { $0.functionID.map(ids.contains) == true }.map(\.id)
        return Set(children)
    }

    // MARK: People

    /// Finds the person by name and village, or adds them. A picked person always wins.
    private func resolveContact(id: UUID?, name: String, village: String, relation: String = "", phone: String = "",
                                group: ContactGroup? = nil, home: UUID) throws -> FunctionContact? {
        if let id {
            guard let picked = contact(id) else { throw HouseholdValidation.invalidReference }
            return picked
        }
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        let name = try HouseholdRules.requiredName(name)
        let village = FunctionRules.clean(village)
        let key = MoiRules.personKey(name: name, village: village)
        if let match = functionContacts.first(where: { MoiRules.personKey(name: $0.name, village: $0.village) == key }) {
            if let relation = FunctionRules.clean(relation), match.relation == nil { match.relation = relation; match.modifiedAt = .now }
            if let phone = FunctionRules.clean(phone), match.phone == nil { match.phone = phone; match.modifiedAt = .now }
            return match
        }
        let person = FunctionContact(householdID: home, name: name, village: village)
        person.relation = FunctionRules.clean(relation)
        person.phone = FunctionRules.clean(phone)
        if let group { person.groupRawValue = group.rawValue }
        context.insert(person)
        return person
    }

    func saveContact(_ draft: ContactDraft, editing id: UUID) throws {
        guard let person = contact(id) else { throw HouseholdValidation.invalidReference }
        try FunctionRules.validate(draft)
        let name = try HouseholdRules.requiredName(draft.name)
        let village = FunctionRules.clean(draft.village)
        let key = MoiRules.personKey(name: name, village: village)
        guard !functionContacts.contains(where: { $0.id != id && MoiRules.personKey(name: $0.name, village: $0.village) == key }) else {
            throw FunctionError.duplicatePerson
        }
        try commit {
            person.name = name
            person.village = village
            person.relation = FunctionRules.clean(draft.relation)
            person.phone = FunctionRules.clean(draft.phone)
            person.groupRawValue = draft.group.rawValue
            person.nextFunctionDay = draft.hasNextFunction ? HouseholdDay(draft.nextFunctionDate).key : nil
            person.nextFunctionName = draft.hasNextFunction ? FunctionRules.clean(draft.nextFunctionName) : nil
            person.notes = FunctionRules.clean(draft.notes)
            person.modifiedAt = .now
        }
    }

    /// A person created only by an entry or invitation disappears with their last one, unless
    /// the family added their own details (next function or notes).
    func pruneContacts(_ ids: Set<UUID>, removing removed: Set<UUID>) {
        for person in functionContacts where ids.contains(person.id) {
            let used = moiEntries.contains { $0.contactID == person.id && !removed.contains($0.id) }
                || functionGuests.contains { $0.contactID == person.id && !removed.contains($0.id) }
            guard !used, person.nextFunctionDay == nil, person.notes == nil else { continue }
            context.delete(person)
        }
    }

    // MARK: Guests

    @discardableResult func saveGuest(_ draft: GuestDraft, functionID: UUID, editing id: UUID? = nil) throws -> UUID {
        guard let home = household?.id, function(functionID) != nil else { throw HouseholdValidation.invalidReference }
        try FunctionRules.validate(draft)
        let existing = id.flatMap { id in functionGuests.first { $0.id == id } }
        guard id == nil || existing?.functionID == functionID else { throw HouseholdValidation.invalidReference }
        var saved = existing?.id ?? UUID()
        try commit {
            guard let person = try resolveContact(id: draft.contactID ?? existing?.contactID, name: draft.name, village: draft.village,
                                                  phone: draft.phone, group: draft.group, home: home) else { throw HouseholdValidation.invalidReference }
            guard !functionGuests.contains(where: { $0.functionID == functionID && $0.contactID == person.id && $0.id != existing?.id }) else {
                throw FunctionError.duplicateGuest
            }
            let guest = existing ?? FunctionGuest(id: saved, householdID: home, functionID: functionID, contactID: person.id)
            guest.contactID = person.id
            guest.statusRawValue = draft.status.rawValue
            guest.headCount = draft.headCount
            guest.returnGiftGiven = draft.returnGiftGiven
            guest.notes = FunctionRules.clean(draft.notes)
            guest.modifiedAt = .now
            if existing == nil { context.insert(guest) }
            saved = guest.id
        }
        return saved
    }

    func setGuestStatus(_ id: UUID, _ status: GuestStatus) throws {
        guard let guest = functionGuests.first(where: { $0.id == id }) else { throw HouseholdValidation.invalidReference }
        try commit { guest.statusRawValue = status.rawValue; guest.modifiedAt = .now }
    }

    func setReturnGift(_ id: UUID, given: Bool) throws {
        guard let guest = functionGuests.first(where: { $0.id == id }) else { throw HouseholdValidation.invalidReference }
        try commit { guest.returnGiftGiven = given; guest.modifiedAt = .now }
    }

    func deleteGuest(_ id: UUID) throws {
        guard let guest = functionGuests.first(where: { $0.id == id }) else { throw HouseholdValidation.invalidReference }
        try commit { context.delete(guest); pruneContacts([guest.contactID], removing: [guest.id]) }
    }

    // MARK: Moi

    @discardableResult func saveMoiEntry(_ draft: MoiEntryDraft, functionID: UUID, editing id: UUID? = nil, addedBy: String? = nil) throws -> UUID {
        guard let home = household?.id, let function = function(functionID) else { throw HouseholdValidation.invalidReference }
        try MoiRules.validate(draft)
        let existing = id.flatMap { id in moiEntries.first { $0.id == id } }
        guard id == nil || existing?.functionID == functionID else { throw HouseholdValidation.invalidReference }
        let amount = try MoiRules.amountMinorUnits(draft.amount)
        var saved = existing?.id ?? UUID()
        try commit {
            let person = try resolveContact(id: draft.contactID, name: draft.name, village: draft.village,
                                            relation: draft.relation, phone: draft.phone, home: home)
            let previous = existing?.contactID
            let entry = existing ?? MoiEntry(id: saved, householdID: home, functionID: functionID, contactID: person?.id,
                                             amountMinorUnits: amount, currencyCode: draft.currency)
            try applyMoi(draft, amount: amount, person: person, to: entry)
            if existing == nil { entry.addedBy = FunctionRules.clean(addedBy ?? ""); context.insert(entry) }
            linkMoiExpense(entry, function: function, person: person, wanted: draft.addToExpenses)
            if let previous, previous != person?.id { pruneContacts([previous], removing: [entry.id]) }
            saved = entry.id
        }
        return saved
    }

    private func applyMoi(_ draft: MoiEntryDraft, amount: Int, person: FunctionContact?, to entry: MoiEntry) throws {
        entry.contactID = person?.id
        entry.amountMinorUnits = amount
        entry.currencyCode = draft.currency
        entry.giftItem = MoiRules.clean(draft.giftItem)
        entry.giftValueMinorUnits = entry.giftItem == nil ? nil : try MoiRules.giftValue(draft.giftValue)
        entry.jointWith = MoiRules.clean(draft.jointWith)
        entry.settledManually = draft.settled
        entry.needsCheck = draft.needsCheck || person == nil || (amount == 0 && entry.giftItem == nil)
        entry.notes = MoiRules.clean(draft.notes)
        entry.modifiedAt = .now
    }

    /// Moi we give can also be kept as the function's spending. It never reaches monthly home totals.
    private func linkMoiExpense(_ entry: MoiEntry, function: FamilyFunction, person: FunctionContact?, wanted: Bool) {
        let linked = entry.expenseID.flatMap { id in functionExpenses.first { $0.id == id } }
        guard wanted, !function.hostedByUs, entry.amountMinorUnits > 0 else {
            if let linked, !wanted { context.delete(linked) }
            if !wanted { entry.expenseID = nil }
            return
        }
        let merchant = "Gift to " + (person?.name ?? function.name)
        let expense = linked ?? HouseholdExpense(householdID: function.householdID, merchant: merchant, day: function.day,
                                                 amountMinorUnits: entry.amountMinorUnits, currencyCode: entry.currencyCode,
                                                 categoryRawValue: ExpenseCategory.other.rawValue)
        expense.merchant = String(merchant.prefix(FunctionRules.maxText))
        expense.day = function.day
        expense.amountMinorUnits = entry.amountMinorUnits
        expense.currencyCode = entry.currencyCode
        expense.functionID = function.id
        expense.modifiedAt = .now
        if linked == nil { context.insert(expense) }
        entry.expenseID = expense.id
    }

    /// Saves checked lines from a paper notebook together; one bad line saves nothing.
    func saveMoiNotebook(_ drafts: [MoiEntryDraft], functionID: UUID, addedBy: String? = nil) throws {
        guard let home = household?.id, function(functionID) != nil else { throw HouseholdValidation.invalidReference }
        for draft in drafts { try MoiRules.validate(draft) }
        try commit {
            var created: [String: FunctionContact] = [:]
            for draft in drafts {
                let key = MoiRules.personKey(name: draft.name, village: FunctionRules.clean(draft.village))
                let person = try created[key] ?? resolveContact(id: draft.contactID, name: draft.name, village: draft.village,
                                                                relation: draft.relation, phone: draft.phone, home: home)
                if let person { created[key] = person }
                let amount = try MoiRules.amountMinorUnits(draft.amount)
                let entry = MoiEntry(householdID: home, functionID: functionID, contactID: person?.id, amountMinorUnits: amount, currencyCode: draft.currency)
                try applyMoi(draft, amount: amount, person: person, to: entry)
                entry.addedBy = FunctionRules.clean(addedBy ?? "")
                context.insert(entry)
            }
        }
    }

    func setMoiSettled(_ id: UUID, settled: Bool) throws {
        guard let entry = moiEntries.first(where: { $0.id == id }) else { throw HouseholdValidation.invalidReference }
        try commit { entry.settledManually = settled; entry.modifiedAt = .now }
    }

    func deleteMoiEntry(_ id: UUID) throws {
        guard let entry = moiEntries.first(where: { $0.id == id }) else { throw HouseholdValidation.invalidReference }
        try commit {
            if let expense = entry.expenseID.flatMap({ id in functionExpenses.first { $0.id == id } }) { context.delete(expense) }
            context.delete(entry)
            if let person = entry.contactID { pruneContacts([person], removing: [entry.id]) }
        }
    }

    // MARK: Vendors and day plan

    @discardableResult func saveVendor(_ draft: VendorDraft, functionID: UUID, editing id: UUID? = nil) throws -> UUID {
        guard let home = household?.id, let function = function(functionID) else { throw HouseholdValidation.invalidReference }
        try FunctionRules.validate(draft)
        let existing = id.flatMap { id in functionVendors.first { $0.id == id } }
        guard id == nil || existing?.functionID == functionID else { throw HouseholdValidation.invalidReference }
        let name = try HouseholdRules.requiredName(draft.name)
        let vendor = existing ?? FunctionVendor(householdID: home, functionID: functionID, roleRawValue: draft.role.rawValue,
                                                name: name, currencyCode: function.currencyCode)
        try commit {
            vendor.roleRawValue = draft.role.rawValue
            vendor.name = name
            vendor.phone = FunctionRules.clean(draft.phone)
            vendor.agreedMinorUnits = try FunctionRules.optionalAmount(draft.agreed) ?? 0
            vendor.advanceMinorUnits = try FunctionRules.optionalAmount(draft.advance) ?? 0
            vendor.currencyCode = function.currencyCode
            vendor.notes = FunctionRules.clean(draft.notes)
            vendor.modifiedAt = .now
            if existing == nil { context.insert(vendor) }
        }
        return vendor.id
    }

    func deleteVendor(_ id: UUID) throws {
        guard let vendor = functionVendors.first(where: { $0.id == id }) else { throw HouseholdValidation.invalidReference }
        try commit { context.delete(vendor) }
    }

    @discardableResult func savePlanItem(_ draft: PlanItemDraft, functionID: UUID, editing id: UUID? = nil) throws -> UUID {
        guard let home = household?.id, function(functionID) != nil else { throw HouseholdValidation.invalidReference }
        try FunctionRules.validate(draft)
        let existing = id.flatMap { id in functionPlanItems.first { $0.id == id } }
        guard id == nil || existing?.functionID == functionID else { throw HouseholdValidation.invalidReference }
        let title = try HouseholdRules.requiredName(draft.title)
        let minutes = FunctionRules.minutes(of: draft.time)
        let item = existing ?? FunctionPlanItem(householdID: home, functionID: functionID, minutes: minutes, title: title)
        try commit {
            item.minutes = minutes; item.title = title; item.notes = FunctionRules.clean(draft.notes); item.modifiedAt = .now
            if existing == nil { context.insert(item) }
        }
        return item.id
    }

    func togglePlanItem(_ id: UUID) throws {
        guard let item = functionPlanItems.first(where: { $0.id == id }) else { throw HouseholdValidation.invalidReference }
        try commit { item.isDone.toggle(); item.modifiedAt = .now }
    }

    func deletePlanItem(_ id: UUID) throws {
        guard let item = functionPlanItems.first(where: { $0.id == id }) else { throw HouseholdValidation.invalidReference }
        try commit { context.delete(item) }
    }
}

extension FunctionRecord {
    @MainActor init(_ model: FamilyFunction) {
        self.init(id: model.id, name: model.name, kind: FunctionKind(rawValue: model.kindRawValue) ?? .other,
                  customKind: model.customKind ?? "", day: model.day, startMinutes: model.startMinutes,
                  venue: model.venue ?? "", hosts: model.hosts ?? "", hostedByUs: model.hostedByUs,
                  currency: model.currencyCode, moiEnabled: model.moiEnabled, sharedWithFamily: model.sharedWithFamily,
                  shareMoi: model.shareMoi, returnGiftsPlanned: model.returnGiftsPlanned, budget: model.budgetMinorUnits,
                  notes: model.notes ?? "", showOnHomeLists: model.showOnHomeLists,
                  countInHomeSpending: model.countInHomeSpending)
    }
}

extension ContactRecord {
    @MainActor init(_ model: FunctionContact) {
        self.init(id: model.id, name: model.name, village: model.village ?? "", relation: model.relation ?? "",
                  phone: model.phone ?? "", group: ContactGroup(rawValue: model.groupRawValue) ?? .person,
                  nextFunctionDay: model.nextFunctionDay, nextFunctionName: model.nextFunctionName ?? "", notes: model.notes ?? "")
    }
}

extension GuestRecord {
    @MainActor init(_ model: FunctionGuest) {
        self.init(id: model.id, functionID: model.functionID, contactID: model.contactID,
                  status: GuestStatus(rawValue: model.statusRawValue) ?? .invited, headCount: model.headCount,
                  returnGiftGiven: model.returnGiftGiven, invitedAt: model.invitedAt,
                  inviteMethod: model.inviteMethodRawValue.flatMap(InviteMethod.init))
    }
}

extension VendorRecord {
    @MainActor init(_ model: FunctionVendor) {
        self.init(id: model.id, functionID: model.functionID, role: VendorRole(rawValue: model.roleRawValue) ?? .other,
                  name: model.name, agreed: model.agreedMinorUnits, advance: model.advanceMinorUnits, currency: model.currencyCode)
    }
}

extension MoiEntryRecord {
    @MainActor init(_ model: MoiEntry, function: FamilyFunction) {
        self.init(id: model.id, functionID: model.functionID, contactID: model.contactID, amount: model.amountMinorUnits,
                  currency: model.currencyCode, gift: model.giftItem ?? "", giftValue: model.giftValueMinorUnits,
                  jointWith: model.jointWith ?? "", settled: model.settledManually, needsCheck: model.needsCheck,
                  addedBy: model.addedBy ?? "", notes: model.notes ?? "",
                  received: function.hostedByUs, day: function.day, createdAt: model.createdAt)
    }
}

extension FunctionDraft {
    @MainActor init(_ model: FamilyFunction) {
        name = model.name
        kind = FunctionKind(rawValue: model.kindRawValue) ?? .other
        customKind = model.customKind ?? ""
        date = ShoppingEntryRules.date(for: model.day) ?? .now
        if let minutes = model.startMinutes, let time = FunctionRules.date(day: model.day, minutes: minutes) { hasTime = true; self.time = time }
        venue = model.venue ?? ""
        hosts = model.hosts ?? ""
        hostedByUs = model.hostedByUs
        currency = model.currencyCode
        moiEnabled = model.moiEnabled
        sharedWithFamily = model.sharedWithFamily
        shareMoi = model.shareMoi
        showInCalendar = model.calendarEventID != nil
        showOnHomeLists = model.showOnHomeLists
        countInHomeSpending = model.countInHomeSpending
        returnGiftsPlanned = model.returnGiftsPlanned.map(String.init) ?? ""
        budget = model.budgetMinorUnits.map(MoiRules.plainAmount) ?? ""
        notes = model.notes ?? ""
    }
}

extension MoiEntryDraft {
    @MainActor init(_ model: MoiEntry, person: FunctionContact?) {
        contactID = person?.id
        name = person?.name ?? ""
        village = person?.village ?? ""
        relation = person?.relation ?? ""
        phone = person?.phone ?? ""
        amount = model.amountMinorUnits > 0 ? MoiRules.plainAmount(model.amountMinorUnits) : ""
        currency = model.currencyCode
        giftItem = model.giftItem ?? ""
        giftValue = model.giftValueMinorUnits.map(MoiRules.plainAmount) ?? ""
        jointWith = model.jointWith ?? ""
        needsCheck = model.needsCheck
        settled = model.settledManually
        addToExpenses = model.expenseID != nil
        notes = model.notes ?? ""
    }
}

extension ContactDraft {
    @MainActor init(_ model: FunctionContact) {
        name = model.name
        village = model.village ?? ""
        relation = model.relation ?? ""
        phone = model.phone ?? ""
        group = ContactGroup(rawValue: model.groupRawValue) ?? .person
        if let day = model.nextFunctionDay, let date = ShoppingEntryRules.date(for: day) {
            hasNextFunction = true; nextFunctionDate = date
        }
        nextFunctionName = model.nextFunctionName ?? ""
        notes = model.notes ?? ""
    }
}

extension GuestDraft {
    @MainActor init(_ model: FunctionGuest, person: FunctionContact?) {
        contactID = model.contactID
        name = person?.name ?? ""
        village = person?.village ?? ""
        phone = person?.phone ?? ""
        group = person.flatMap { ContactGroup(rawValue: $0.groupRawValue) } ?? .family
        status = GuestStatus(rawValue: model.statusRawValue) ?? .invited
        headCount = model.headCount
        returnGiftGiven = model.returnGiftGiven
        notes = model.notes ?? ""
    }
}

extension VendorDraft {
    @MainActor init(_ model: FunctionVendor) {
        role = VendorRole(rawValue: model.roleRawValue) ?? .other
        name = model.name
        phone = model.phone ?? ""
        agreed = model.agreedMinorUnits > 0 ? MoiRules.plainAmount(model.agreedMinorUnits) : ""
        advance = model.advanceMinorUnits > 0 ? MoiRules.plainAmount(model.advanceMinorUnits) : ""
        notes = model.notes ?? ""
    }
}

extension PlanItemDraft {
    @MainActor init(_ model: FunctionPlanItem, day: String) {
        time = FunctionRules.date(day: day, minutes: model.minutes) ?? time
        title = model.title
        notes = model.notes ?? ""
    }
}
