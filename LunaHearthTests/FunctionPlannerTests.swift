import Foundation
import PDFKit
import SwiftData
import Testing
@testable import LunaHearth

@MainActor struct FunctionPlannerTests {
    private func repo() throws -> LocalHouseholdRepository {
        let repo = LocalHouseholdRepository(container: try LocalStoreConfiguration.makeContainer(inMemory: true))
        try repo.createHousehold(name: "Home", owner: "Ravi", members: [])
        return repo
    }

    private func function(_ repo: LocalHouseholdRepository, _ name: String, hosted: Bool, day: String = "2026-11-15",
                          currency: String = "INR", calendar: Bool = false, shared: Bool = false, shareMoi: Bool = false) throws -> UUID {
        var draft = FunctionDraft()
        draft.name = name; draft.hostedByUs = hosted; draft.currency = currency; draft.showInCalendar = calendar
        draft.sharedWithFamily = shared; draft.shareMoi = shareMoi
        draft.date = try #require(ShoppingEntryRules.date(for: day))
        return try repo.saveFunction(draft)
    }

    private func person(_ name: String, village: String = "", phone: String = "", next: String? = nil) -> ContactRecord {
        ContactRecord(id: UUID(), name: name, village: village, relation: "", phone: phone, group: .person,
                      nextFunctionDay: next, nextFunctionName: "", notes: "")
    }

    private func entry(_ person: ContactRecord?, _ amount: Int, received: Bool, gift: String = "", currency: String = "INR",
                       day: String = "2026-01-01", settled: Bool = false, created: TimeInterval = 0) -> MoiEntryRecord {
        MoiEntryRecord(id: UUID(), functionID: UUID(), contactID: person?.id, amount: amount, currency: currency, gift: gift,
                       giftValue: nil, jointWith: "", settled: settled, needsCheck: false, addedBy: "", notes: "",
                       received: received, day: day, createdAt: Date(timeIntervalSince1970: created))
    }

    // MARK: Moi rules

    @Test func numberPadBuildsExactAmountsAndIgnoresInvalidKeys() throws {
        var amount = ""
        for key in [MoiKey.digit(0), .digit(5), .digit(0), .digit(1)] { amount = MoiRules.apply(key, to: amount) }
        #expect(amount == "501")
        amount = MoiRules.apply(.decimal, to: amount)
        amount = MoiRules.apply(.decimal, to: amount)
        for digit in [2, 5, 9] { amount = MoiRules.apply(.digit(digit), to: amount) }
        #expect(amount == "501.25")
        #expect(try MoiRules.amountMinorUnits(amount) == 50_125)
        #expect(MoiRules.apply(.delete, to: "501.25") == "501.2")
        #expect(MoiRules.apply(.decimal, to: "") == "0.")
        #expect(MoiRules.apply(.digit(7), to: "0") == "7")
        #expect(MoiRules.apply(.digit(1), to: "9999999999") == "9999999999")
        #expect(try MoiRules.amountMinorUnits("") == 0)
        #expect(try MoiRules.amountMinorUnits("1001.") == 100_100)
        for bad in ["0", "-5", "1.234", "abc"] {
            #expect(throws: MoiError.invalidAmount) { try MoiRules.amountMinorUnits(bad) }
        }
        #expect(MoiRules.quickAmounts(currency: "INR") == [101, 201, 501, 1001, 2001])
        #expect(MoiRules.plainAmount(100_100) == "1001" && MoiRules.plainAmount(1250) == "12.50")
    }

    @Test func entriesNeedSomethingAndAllowUnknownGivers() throws {
        #expect(throws: MoiError.nothingToSave) { try MoiRules.validate(MoiEntryDraft()) }
        #expect(throws: MoiError.tooLong) { try MoiRules.validate(MoiEntryDraft(name: "Selvi", village: String(repeating: "a", count: 201), amount: "1")) }
        #expect(throws: MoiError.invalidAmount) { try MoiRules.validate(MoiEntryDraft(name: "Selvi", currency: "XYZ")) }
        try MoiRules.validate(MoiEntryDraft(amount: "501"))
        try MoiRules.validate(MoiEntryDraft(name: "Selvi"))
        try MoiRules.validate(MoiEntryDraft(name: "Selvi", giftItem: "Gold coin", giftValue: "6500"))
        #expect(entry(nil, 50_100, received: true).isIncomplete)
        #expect(entry(person("Selvi"), 0, received: true).isIncomplete)
        #expect(!entry(person("Selvi"), 0, received: true, gift: "Saree").isIncomplete)
    }

    @Test func peopleMatchByNameVillagePhoneAndTamilScript() {
        #expect(MoiRules.personKey(name: "  Murugan  K ", village: "Melur") == MoiRules.personKey(name: "murugan k", village: "MELUR"))
        #expect(MoiRules.personKey(name: "Sélvi", village: nil) == MoiRules.personKey(name: "Selvi", village: ""))
        #expect(MoiRules.personKey(name: "Murugan", village: "Melur") != MoiRules.personKey(name: "Murugan", village: "Trichy"))
        let people = [person("Murugan", village: "Melur", phone: "+91 98400 12345"), person("Muthu", village: "Trichy"),
                      person("Kumar", village: "Mumbai"), person("Arumugam"), person("முருகன்", village: "மேலூர்")]
        #expect(MoiRules.suggestions(for: "mu", people: people).map(\.name) == ["Murugan", "Muthu", "Arumugam", "Kumar"])
        #expect(MoiRules.suggestions(for: "", people: people).isEmpty)
        #expect(MoiRules.suggestions(for: "முரு", people: people).map(\.name) == ["முருகன்"])
        #expect(MoiRules.matches("melur", person: people[0]) && !MoiRules.matches("melur", person: people[1]))
        #expect(MoiRules.matches("9840012345", person: people[0]) && MoiRules.matches("12345", person: people[0]))
        #expect(!MoiRules.matches("12", person: people[0]))
        #expect(MoiRules.matches("மேலூர்", person: people[4]))
        #expect(people[0].detail == "Melur · +91 98400 12345")
    }

    @Test func ledgerNetsGivenAgainstReceivedAndCountsSettledMoi() {
        let murugan = person("Murugan", next: "2027-01-20")
        let senthil = person("Senthil")
        let lakshmi = person("Lakshmi", next: "2026-12-24")
        let anand = person("Anand")
        let ravi = person("Ravi")
        let entries = [
            entry(murugan, 100_100, received: true), entry(murugan, 50_100, received: true),
            entry(murugan, 50_100, received: false),
            entry(senthil, 20_100, received: true), entry(senthil, 50_100, received: false),
            entry(lakshmi, 0, received: true, gift: "Silver lamp"),
            entry(anand, 10_100, received: true, currency: "USD"),
            entry(ravi, 20_100, received: true, settled: true), entry(nil, 9_900, received: true)
        ]
        let ledger = MoiRules.ledger(people: [senthil, murugan, anand, lakshmi, ravi, person("Nobody")], entries: entries)
        // Owing first, soonest known function first, then names; settled people last; no moi, no row.
        #expect(ledger.map(\.person.name) == ["Lakshmi", "Murugan", "Anand", "Ravi", "Senthil"])
        let row = { (name: String) in ledger.first { $0.person.name == name }! }
        #expect(row("Murugan").toGiveBack == ["INR": 100_100])
        #expect(row("Senthil").toGiveBack.isEmpty && row("Senthil").givenMore == ["INR": 30_000] && !row("Senthil").owesReturn)
        #expect(row("Lakshmi").giftsToGiveBack == 1 && row("Lakshmi").owesReturn && row("Lakshmi").toGiveBack.isEmpty)
        #expect(row("Anand").toGiveBack == ["USD": 10_100])
        #expect(!row("Ravi").owesReturn)
        #expect(MoiRules.upcoming(ledger, today: "2026-12-01").map(\.person.name) == ["Lakshmi", "Murugan"])
    }

    @Test func receivedMoiIsMatchedOldestFirstForItsStatus() {
        let murugan = person("Murugan")
        let first = entry(murugan, 100_100, received: true, day: "2024-02-01")
        let second = entry(murugan, 50_100, received: true, day: "2025-06-01")
        let third = entry(murugan, 20_100, received: true, day: "2026-01-01")
        let settled = entry(murugan, 30_000, received: true, day: "2026-02-01", settled: true)
        let gift = entry(murugan, 0, received: true, gift: "Saree", day: "2026-03-01")
        let given = entry(murugan, 120_000, received: false, day: "2026-05-01")
        let statuses = MoiRules.returnStatuses([third, given, second, first, settled, gift])
        #expect(statuses[first.id] == .givenBack)
        #expect(statuses[second.id] == .partly)
        #expect(statuses[third.id] == .notYet)
        #expect(statuses[settled.id] == .givenBack)
        #expect(statuses[gift.id] == .notYet)
        #expect(statuses[given.id] == nil)
    }

    @Test func giveBackSuggestionFollowsTheChosenRule() {
        #expect(MoiRules.suggestedReturn(50_100, rule: .same) == 50_100)
        #expect(MoiRules.suggestedReturn(50_100, rule: .plusFixed, extra: 100) == 60_100)
        #expect(MoiRules.suggestedReturn(45_000, rule: .roundUp) == 50_100)
        #expect(MoiRules.suggestedReturn(50_100, rule: .roundUp) == 50_100)
        #expect(MoiRules.suggestedReturn(110_000, rule: .roundUp) == 150_100)
        #expect(MoiRules.suggestedReturn(1_200_000, rule: .roundUp) == 1_500_100)
        #expect(MoiRules.suggestedReturn(0, rule: .plusFixed, extra: 100) == 0)
        #expect(MoiRules.suggestedReturns(["INR": 45_000, "USD": 2_000], rule: .roundUp) == ["INR": 50_100, "USD": 2_100])
    }

    @Test func notebookLinesAreReadForCheckingNotSaved() {
        let text = """
        Murugan, Melur, 1001
        Lakshmi, Madurai, Rs.501, silver lamp
        Senthil - Trichy - ₹2,001/-
        Kumar 251 vessel set
        ௫௦௧ Selvi

        Unreadable smudge
        """
        let lines = MoiRules.parseNotebook(text, currency: "INR")
        #expect(lines.count == 6)
        #expect(lines[0].draft.name == "Murugan" && lines[0].draft.village == "Melur" && lines[0].draft.amount == "1001")
        #expect(lines[1].draft.amount == "501" && lines[1].draft.giftItem == "silver lamp")
        #expect(lines[2].draft.village == "Trichy" && lines[2].draft.amount == "2001")
        #expect(lines[3].draft.name == "Kumar" && lines[3].draft.amount == "251" && lines[3].draft.giftItem == "vessel set")
        #expect(lines[4].draft.amount == "501" && lines[4].draft.name == "Selvi" && !lines[4].draft.needsCheck)
        #expect(lines[5].draft.name == "Unreadable smudge" && lines[5].draft.needsCheck)
        #expect(lines.allSatisfy { $0.draft.currency == "INR" })
        #expect(MoiRules.notebookAmount("abc") == nil && MoiRules.notebookAmount("0") == nil)
    }

    @Test func exportKeepsNotebookOrderAndNeutralisesSpreadsheetFormulas() {
        let selvi = person("Selvi", village: "Madurai", phone: "98400"), hacker = person("=HYPERLINK(\"x\")")
        let functionID = UUID()
        let start = Date(timeIntervalSince1970: 1_000)
        let entries = [
            MoiEntryRecord(id: UUID(), functionID: functionID, contactID: hacker.id, amount: 0, currency: "INR", gift: "Saree",
                           giftValue: 250_000, jointWith: "", settled: false, needsCheck: false, addedBy: "", notes: "+1 \"best\"",
                           received: true, day: "2026-11-15", createdAt: start.addingTimeInterval(5)),
            MoiEntryRecord(id: UUID(), functionID: functionID, contactID: selvi.id, amount: 50_100, currency: "INR", gift: "",
                           giftValue: nil, jointWith: "Kumar", settled: false, needsCheck: false, addedBy: "Meena", notes: "",
                           received: true, day: "2026-11-15", createdAt: start),
            MoiEntryRecord(id: UUID(), functionID: functionID, contactID: nil, amount: 10_100, currency: "USD", gift: "",
                           giftValue: nil, jointWith: "", settled: false, needsCheck: true, addedBy: "", notes: "",
                           received: true, day: "2026-11-15", createdAt: start.addingTimeInterval(9)),
            MoiEntryRecord(id: UUID(), functionID: UUID(), contactID: selvi.id, amount: 999, currency: "INR", gift: "",
                           giftValue: nil, jointWith: "", settled: false, needsCheck: false, addedBy: "", notes: "",
                           received: true, day: "2026-11-15", createdAt: start)
        ]
        let function = FunctionRecord(id: functionID, name: "Our housewarming / 2026", kind: .housewarming, customKind: "",
                                      day: "2026-11-15", startMinutes: nil, venue: "Madurai", hosts: "", hostedByUs: true,
                                      currency: "INR", moiEnabled: true, sharedWithFamily: false, shareMoi: false,
                                      returnGiftsPlanned: nil, budget: nil, notes: "")
        let sheet = MoiRules.exportSheet(function: function, entries: entries, people: [selvi.id: selvi, hacker.id: hacker])
        #expect(sheet.rows.map(\.name) == ["Selvi", "=HYPERLINK(\"x\")", "Unknown"])
        #expect(sheet.rows.map(\.number) == [1, 2, 3])
        #expect(sheet.summary.hasPrefix("3 entries · ") && sheet.summary.hasSuffix("1 gift") && sheet.summary.contains("$101"))
        #expect(sheet.fileName == "Gifts 2026-11-15 Our housewarming 2026")
        let lines = MoiRules.csv(sheet).components(separatedBy: "\r\n")
        #expect(lines[0] == "No.,Name,Village or town,Phone,Relation,Type,Amount,Currency,Gift,Gift value,Together with,Note")
        #expect(lines[1] == "1,\"Selvi\",\"Madurai\",\"98400\",\"\",\"Received\",501,\"INR\",\"\",,\"Kumar\",\"\"")
        #expect(lines[2] == "2,\"'=HYPERLINK(\"\"x\"\")\",\"\",\"\",\"\",\"Received\",,\"INR\",\"Saree\",2500,\"\",\"'+1 \"\"best\"\"\"")
        #expect(lines[3].hasPrefix("3,\"Unknown\""))
    }

    @Test func pdfIsRenderedOnDeviceAndPaginatesLongLists() throws {
        let rows = (1...90).map { MoiExportRow(number: $0, name: "Guest \($0)", village: "Madurai", phone: "", relation: "", amount: 50_100,
                                                 currency: "INR", gift: $0 == 3 ? "Silver lamp" : "", giftValue: nil, jointWith: "", notes: "") }
        let sheet = MoiExportSheet(title: "Our housewarming", subtitle: "Housewarming", received: true, rows: rows,
                                   summary: "90 entries", fileName: "Moi")
        let data = MoiPDFRenderer.render(sheet)
        #expect(data.starts(with: Data("%PDF".utf8)))
        let document = try #require(PDFDocument(data: data))
        #expect(document.pageCount >= 3)
        #expect(document.string?.contains("Guest 90") == true)
    }

    // MARK: Planner rules

    @Test func plannerInputsAreValidatedAndSummarised() throws {
        var draft = FunctionDraft(); draft.name = "Wedding"
        draft.budget = "5,00,000"
        #expect(throws: FunctionError.invalidAmount) { try FunctionRules.validate(draft) }
        draft.budget = "500000"; draft.returnGiftsPlanned = "150.5"
        #expect(throws: FunctionError.invalidNumber) { try FunctionRules.validate(draft) }
        draft.returnGiftsPlanned = "150"; draft.currency = "XYZ"
        #expect(throws: FunctionError.invalidCurrency) { try FunctionRules.validate(draft) }
        #expect(throws: FunctionError.invalidHeadCount) { try FunctionRules.validate(GuestDraft(name: "Ravi", headCount: 0)) }
        #expect(throws: FunctionError.advanceTooHigh) { try FunctionRules.validate(VendorDraft(name: "Hall", agreed: "1000", advance: "2000")) }
        try FunctionRules.validate(VendorDraft(name: "Priest", advance: "1001"))

        let id = UUID()
        let guests = [GuestRecord(id: UUID(), functionID: id, contactID: UUID(), status: .confirmed, headCount: 4, returnGiftGiven: true),
                      GuestRecord(id: UUID(), functionID: id, contactID: UUID(), status: .invited, headCount: 2, returnGiftGiven: false,
                                  invitedAt: .now, inviteMethod: .call),
                      GuestRecord(id: UUID(), functionID: id, contactID: UUID(), status: .invited, headCount: 1, returnGiftGiven: false),
                      GuestRecord(id: UUID(), functionID: id, contactID: UUID(), status: .declined, headCount: 3, returnGiftGiven: false)]
        #expect(guests.map(\.stage) == [.coming, .invited, .toInvite, .notComing], "Not invited yet until the family marks it")
        #expect(FunctionRules.guestSummary(guests) == GuestSummary(families: 4, invited: 1, confirmed: 1, declined: 1,
                                                                   expectedPeople: 7, confirmedPeople: 4, returnGiftsGiven: 1, toInvite: 1))
        let vendors = [VendorRecord(id: UUID(), functionID: id, role: .hall, name: "Hall", agreed: 10_000_000, advance: 2_500_000, currency: "INR"),
                       VendorRecord(id: UUID(), functionID: id, role: .priest, name: "Priest", agreed: 500_000, advance: 500_000, currency: "INR")]
        let summary = FunctionRules.vendorSummary(vendors)
        #expect(summary.agreed == ["INR": 10_500_000] && summary.advance == ["INR": 3_000_000] && summary.balance == ["INR": 7_500_000])
        let functions = [("A", "2026-12-20"), ("B", "2026-12-02"), ("C", "2026-10-01"), ("D", "2026-11-30")].map { name, day in
            FunctionRecord(id: UUID(), name: name, kind: .other, customKind: "Seer", day: day, startMinutes: nil, venue: "", hosts: "",
                           hostedByUs: true, currency: "INR", moiEnabled: true, sharedWithFamily: false, shareMoi: false,
                           returnGiftsPlanned: nil, budget: nil, notes: "")
        }
        let ordered = FunctionRules.ordered(functions, today: "2026-12-01")
        #expect(ordered.upcoming.map(\.name) == ["B", "A"] && ordered.past.map(\.name) == ["D", "C"])
        #expect(functions[0].kindLabel == "Seer")
    }

    // MARK: Repository

    @Test func moiEntriesShareOnePersonAndCanBeUnknownOrPicked() throws {
        let repo = try repo()
        let ours = try function(repo, "Our housewarming", hosted: true)
        let theirs = try function(repo, "Kavya's wedding", hosted: false, day: "2026-08-30")
        try repo.saveMoiEntry(MoiEntryDraft(name: "Murugan", village: "Melur", relation: "Uncle", amount: "1001", currency: "INR"), functionID: ours, addedBy: "Meena")
        try repo.saveMoiEntry(MoiEntryDraft(name: "Selvi", amount: "501", currency: "INR", giftItem: "Silver lamp", giftValue: "1500"), functionID: ours)
        try repo.saveMoiEntry(MoiEntryDraft(name: " murugan ", village: "MELUR", amount: "501", currency: "INR"), functionID: theirs)
        try repo.saveMoiEntry(MoiEntryDraft(name: "Murugan", village: "Trichy", amount: "100", currency: "USD"), functionID: ours)
        let unknown = try repo.saveMoiEntry(MoiEntryDraft(amount: "201", currency: "INR"), functionID: ours)
        #expect(repo.functionContacts.count == 3)
        let melur = try #require(repo.functionContacts.first { $0.village == "Melur" })
        // A suggestion the person picked wins over the typed text.
        try repo.saveMoiEntry(MoiEntryDraft(contactID: melur.id, name: "M", amount: "51", currency: "INR"), functionID: theirs)
        #expect(melur.relation == "Uncle" && repo.moiEntries.filter { $0.contactID == melur.id }.count == 3)
        #expect(repo.moiEntries.first?.addedBy == "Meena")
        let summary = MoiRules.summary(repo.moiEntryRecords.filter { $0.functionID == ours })
        #expect(summary == MoiFunctionSummary(count: 4, totals: ["INR": 170_300, "USD": 10_000], gifts: 1, giftValues: ["INR": 150_000], incomplete: 1))
        #expect(repo.moiEntries.first { $0.id == unknown }?.needsCheck == true)
        let row = try #require(repo.moiLedger.first { $0.id == melur.id })
        #expect(row.received == ["INR": 100_100] && row.given == ["INR": 55_200] && row.toGiveBack == ["INR": 44_900])
        #expect(throws: MoiError.nothingToSave) { try repo.saveMoiEntry(MoiEntryDraft(), functionID: ours) }
        #expect(throws: HouseholdValidation.self) { try repo.saveMoiEntry(MoiEntryDraft(name: "Kumar", amount: "5"), functionID: UUID()) }
        #expect(throws: HouseholdValidation.self) { try repo.saveMoiEntry(MoiEntryDraft(contactID: UUID(), amount: "5"), functionID: ours) }
    }

    @Test func editingDeletingAndGivingBackKeepTheRegisterConsistent() throws {
        let repo = try repo()
        let ours = try function(repo, "Our wedding", hosted: true)
        let id = try repo.saveMoiEntry(MoiEntryDraft(name: "Selvy", amount: "501", currency: "INR"), functionID: ours)
        // Fixing a misspelt name moves the entry and drops the empty person it leaves behind.
        try repo.saveMoiEntry(MoiEntryDraft(name: "Selvi", amount: "1001", currency: "USD"), functionID: ours, editing: id)
        #expect(repo.functionContacts.map(\.name) == ["Selvi"])
        #expect(repo.moiEntries.first?.amountMinorUnits == 100_100 && repo.moiEntries.first?.currencyCode == "USD")
        try repo.setMoiSettled(id, settled: true)
        #expect(repo.moiLedger.first?.owesReturn == false)
        // People with their own details stay after their last entry goes.
        let selvi = try #require(repo.functionContacts.first)
        var details = ContactDraft(selvi); details.hasNextFunction = true; details.phone = "98400 12345"
        details.nextFunctionDate = try #require(ShoppingEntryRules.date(for: "2027-02-01"))
        try repo.saveContact(details, editing: selvi.id)
        try repo.deleteMoiEntry(id)
        #expect(repo.moiEntries.isEmpty && repo.functionContacts.first?.nextFunctionDay == "2027-02-01")
        try repo.saveMoiEntry(MoiEntryDraft(name: "Kumar", amount: "51"), functionID: ours)
        let kumar = try #require(repo.functionContacts.first { $0.name == "Kumar" })
        var rename = ContactDraft(kumar); rename.name = "SELVI"
        #expect(throws: FunctionError.duplicatePerson) { try repo.saveContact(rename, editing: kumar.id) }
        try repo.saveMoiNotebook(MoiRules.parseNotebook("Anitha, Chennai, 501\nAnitha, Chennai, 101\n,,", currency: "INR").map(\.draft), functionID: ours)
        #expect(repo.functionContacts.filter { $0.name == "Anitha" }.count == 1)
        #expect(repo.moiEntries.count == 3, "The empty line is skipped")
    }

    @Test func moiGivenCanBeKeptAsFunctionSpendingOnly() throws {
        let repo = try repo()
        let theirs = try function(repo, "Kavya's wedding", hosted: false)
        let id = try repo.saveMoiEntry(MoiEntryDraft(name: "Kavya", amount: "1001", currency: "INR", addToExpenses: true), functionID: theirs)
        #expect(repo.expenses.isEmpty && repo.functionExpenses.count == 1)
        #expect(repo.functionSpending(theirs).first?.amount == 100_100)
        try repo.saveMoiEntry(MoiEntryDraft(name: "Kavya", amount: "2001", currency: "INR", addToExpenses: true), functionID: theirs, editing: id)
        #expect(repo.functionExpenses.first?.amountMinorUnits == 200_100)
        try repo.deleteMoiEntry(id)
        #expect(repo.functionExpenses.isEmpty)
    }

    @Test func functionListsStayApartFromHomeLists() throws {
        let repo = try repo()
        let wedding = try function(repo, "Priya's wedding", hosted: true)
        try repo.configureReminderDelivery(enabled: true, listID: "list")
        var task = EntryDraft(kind: .task, title: "Book hall"); task.functionID = wedding
        try repo.add(task)
        try repo.add(EntryDraft(kind: .task, title: "Pay electricity"))
        var buy = EntryDraft(kind: .grocery, title: "Milk", quantityUnit: .piece); buy.functionID = wedding
        try repo.add(buy)
        try repo.add(EntryDraft(kind: .grocery, title: "Milk", quantityUnit: .piece))
        #expect(throws: ShoppingEntryError.duplicateItem) { try repo.add(buy) }
        var dish = EntryDraft(kind: .meal, title: "Sambar"); dish.functionID = wedding; dish.mealServings = 150
        try repo.add(dish)
        var spend = ExpenseDraft(); spend.merchant = "Hall"; spend.amount = "25000"; spend.currency = "INR"; spend.functionID = wedding
        try repo.saveExpense(spend)

        #expect(repo.tasks.map(\.title) == ["Pay electricity"] && repo.functionTasks.map(\.title) == ["Book hall"])
        #expect(repo.groceries.count == 1 && repo.functionGroceries.count == 1)
        #expect(repo.meals.isEmpty && repo.functionMeals.first?.servings == 150)
        var big = EntryDraft(kind: .meal, title: "Payasam"); big.mealServings = 150
        #expect(throws: MealCookingError.invalidRecipe) { try repo.add(big) }
        #expect(repo.expenses.isEmpty && repo.expenseReportItems.isEmpty && FunctionRules.spent(repo.functionSpending(wedding)) == ["INR": 2_500_000])
        // Only home tasks go to Apple Reminders.
        #expect(repo.reminderDeliveryLinks.count == 1)

        let hall = try #require(repo.functionTasks.first)
        try repo.toggle(hall)
        var edited = EntryDraft.editing(hall); edited.title = "Book Sri Meenakshi Hall"
        try repo.add(edited)
        #expect(repo.functionTasks.first?.title == "Book Sri Meenakshi Hall" && repo.functionTasks.first?.isCompleted == true)
        #expect(repo.tasks.count == 1)
        try repo.deletePlanningEntry(id: try #require(repo.functionGroceries.first?.id), kind: .grocery)
        #expect(repo.functionGroceries.isEmpty && repo.groceries.count == 1)
        var wrong = EntryDraft(kind: .event, title: "Party"); wrong.functionID = wedding
        #expect(throws: HouseholdValidation.self) { try repo.add(wrong) }
    }

    @Test func guestsVendorsAndDayPlanBelongToTheirFunction() throws {
        let repo = try repo()
        let wedding = try function(repo, "Priya's wedding", hosted: true)
        let other = try function(repo, "Seer", hosted: true)
        let ravi = try repo.saveGuest(GuestDraft(name: "Ravi & family", village: "Salem", phone: "98400", group: .family, headCount: 5), functionID: wedding)
        #expect(throws: FunctionError.duplicateGuest) { try repo.saveGuest(GuestDraft(name: "ravi & FAMILY", village: "salem"), functionID: wedding) }
        try repo.saveGuest(GuestDraft(name: "Ravi & family", village: "Salem"), functionID: other)
        #expect(repo.functionContacts.count == 1 && repo.functionContacts.first?.phone == "98400")
        try repo.setGuestStatus(ravi, .confirmed)
        try repo.setReturnGift(ravi, given: true)
        let summary = FunctionRules.guestSummary(repo.guestRecords(for: wedding))
        #expect(summary.confirmedPeople == 5 && summary.returnGiftsGiven == 1)
        // Moi from a guest is written against the same person.
        let contact = try #require(repo.functionContacts.first)
        try repo.saveMoiEntry(MoiEntryDraft(contactID: contact.id, amount: "1001", currency: "INR"), functionID: wedding)
        #expect(repo.moiEntries.first?.contactID == contact.id)

        try repo.saveVendor(VendorDraft(role: .caterer, name: "Annapoorna", agreed: "180000", advance: "50000"), functionID: wedding)
        #expect(repo.vendorRecords(for: wedding).first?.balance == 13_000_000)
        let early = try #require(Calendar.current.date(bySettingHour: 5, minute: 30, second: 0, of: .now))
        let late = try #require(Calendar.current.date(bySettingHour: 7, minute: 0, second: 0, of: .now))
        try repo.savePlanItem(PlanItemDraft(time: late, title: "Muhurtham"), functionID: wedding)
        let priest = try repo.savePlanItem(PlanItemDraft(time: early, title: "Priest arrives"), functionID: wedding)
        try repo.togglePlanItem(priest)
        #expect(repo.functionPlanItems.map(\.title) == ["Priest arrives", "Muhurtham"] && repo.functionPlanItems.first?.isDone == true)
        #expect(repo.functionPlanItems.first?.minutes == 330)

        try repo.deleteGuest(ravi)
        #expect(repo.functionContacts.count == 1, "Still a guest elsewhere and a moi giver")
        try repo.deleteFunction(wedding)
        #expect(repo.moiEntries.isEmpty && repo.functionVendors.isEmpty && repo.functionPlanItems.isEmpty)
        #expect(repo.functionGuests.count == 1 && repo.functionContacts.count == 1)
    }

    @Test func calendarEntryFollowsTheFunction() throws {
        let repo = try repo()
        var draft = FunctionDraft()
        draft.name = "Priya's wedding"; draft.date = try #require(ShoppingEntryRules.date(for: "2027-01-20"))
        draft.hasTime = true; draft.time = try #require(Calendar.current.date(bySettingHour: 7, minute: 30, second: 0, of: .now))
        draft.venue = "Sri Meenakshi Hall"
        let id = try repo.saveFunction(draft)
        let event = try #require(repo.events.first)
        #expect(repo.function(id)?.calendarEventID == event.id && event.title == "Priya's wedding" && event.notes == "Sri Meenakshi Hall")
        #expect(HouseholdDay(event.startAt).key == "2027-01-20" && FunctionRules.minutes(of: event.startAt) == 450)
        var edited = FunctionDraft(try #require(repo.function(id)))
        #expect(edited.hasTime && edited.showInCalendar)
        edited.name = "Priya & Arun's wedding"
        try repo.saveFunction(edited, editing: id)
        #expect(repo.events.count == 1 && repo.events.first?.title == "Priya & Arun's wedding")
        edited.showInCalendar = false
        try repo.saveFunction(edited, editing: id)
        #expect(repo.events.isEmpty && repo.function(id)?.calendarEventID == nil)
        edited.showInCalendar = true
        try repo.saveFunction(edited, editing: id)
        try repo.deleteFunction(id)
        #expect(repo.events.isEmpty)
    }

    @Test func backupsKeepEverythingAndFamilySyncOnlyWhatIsShared() throws {
        let repo = try repo()
        let ours = try function(repo, "Our housewarming", hosted: true)
        try repo.saveMoiEntry(MoiEntryDraft(name: "Selvi", village: "Madurai", amount: "501", currency: "INR", giftItem: "Silver lamp", notes: "Came early"),
                              functionID: ours)
        try repo.saveGuest(GuestDraft(name: "Anitha", village: "Chennai"), functionID: ours)
        var job = EntryDraft(kind: .task, title: "Clean house"); job.functionID = ours
        try repo.add(job)
        let backup = try repo.makeBackup()
        #expect(Set(backup.records.map(\.kind)).isSuperset(of: ["FamilyFunction", "FunctionContact", "FunctionGuest", "MoiEntry"]))
        #expect(backup.records.contains { $0.kind == "HouseholdTask" })
        #expect(try repo.portableBackupSources().0.records.contains { $0.kind == "MoiEntry" })

        // Private by default: nothing of the function reaches family phones.
        let functionKinds: Set = ["FamilyFunction", "FunctionContact", "FunctionGuest", "MoiEntry", "FunctionVendor", "FunctionPlanItem"]
        var sync = try repo.makeSyncSnapshot()
        #expect(sync.records.allSatisfy { !functionKinds.contains($0.kind) } && !sync.records.contains { $0.kind == "HouseholdTask" })
        // Shared: the plan and invited people go, the moi register and its givers do not.
        var shared = FunctionDraft(try #require(repo.function(ours))); shared.sharedWithFamily = true
        try repo.saveFunction(shared, editing: ours)
        sync = try repo.makeSyncSnapshot()
        #expect(sync.records.contains { $0.kind == "FamilyFunction" } && sync.records.contains { $0.kind == "HouseholdTask" })
        #expect(!sync.records.contains { $0.kind == "MoiEntry" })
        #expect(sync.records.filter { $0.kind == "FunctionContact" }.count == 1)
        shared.shareMoi = true
        try repo.saveFunction(shared, editing: ours)
        sync = try repo.makeSyncSnapshot()
        #expect(sync.records.contains { $0.kind == "MoiEntry" } && sync.records.filter { $0.kind == "FunctionContact" }.count == 2)

        let restored = LocalHouseholdRepository(container: try LocalStoreConfiguration.makeContainer(inMemory: true))
        try restored.restoreBackup(backup)
        let entry = try #require(restored.moiEntries.first)
        #expect(entry.amountMinorUnits == 50_100 && entry.giftItem == "Silver lamp" && entry.notes == "Came early")
        #expect(restored.functions.first?.name == "Our housewarming" && restored.functionTasks.count == 1 && restored.tasks.isEmpty)

        // An entry whose function is missing is a damaged backup, not a partial restore.
        let damaged = HouseholdBackup(version: backup.version, householdID: backup.householdID, name: backup.name,
                                      savedAt: backup.savedAt, records: backup.records.filter { $0.kind != "FamilyFunction" })
        #expect(throws: BackupError.self) { try BackupCodec.validate(damaged) }
    }

    @Test func cleanupClearsFunctionsButNotHomeLists() throws {
        let repo = try repo()
        let ours = try function(repo, "Our housewarming", hosted: true, calendar: true)
        try repo.saveMoiEntry(MoiEntryDraft(name: "Selvi", amount: "501"), functionID: ours)
        var buy = EntryDraft(kind: .grocery, title: "Flowers", quantityUnit: .piece); buy.functionID = ours
        try repo.add(buy)
        try repo.add(EntryDraft(kind: .grocery, title: "Rice", quantityUnit: .piece))
        var expense = ExpenseDraft(); expense.merchant = "Market"; expense.amount = "10"
        try repo.saveExpense(expense)
        try repo.clearCategory(try repo.cleanupPreview(.expenses), confirmation: "CLEAR")
        try repo.clearCategory(try repo.cleanupPreview(.shopping), confirmation: "CLEAR")
        #expect(repo.moiEntries.count == 1 && repo.functionGroceries.count == 1 && repo.groceries.isEmpty)
        let preview = try repo.cleanupPreview(.functions)
        #expect(preview.count == 4)
        try repo.clearCategory(preview, confirmation: "CLEAR")
        #expect(repo.functions.isEmpty && repo.functionContacts.isEmpty && repo.moiEntries.isEmpty && repo.functionGroceries.isEmpty)
        #expect(repo.household != nil && repo.events.count == 1, "The Calendar entry stays")
    }
}
