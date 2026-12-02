import Foundation
import PDFKit
import SwiftData
import Testing
@testable import LunaHearth

@MainActor struct MoiNotebookTests {
    private func repo() throws -> LocalHouseholdRepository {
        let repo = LocalHouseholdRepository(container: try LocalStoreConfiguration.makeContainer(inMemory: true))
        try repo.createHousehold(name: "Home", owner: "", members: [])
        return repo
    }

    private func function(_ repo: LocalHouseholdRepository, _ name: String, hosted: Bool, day: String = "2026-11-15",
                          currency: String = "INR") throws -> UUID {
        var draft = MoiFunctionDraft()
        draft.name = name; draft.hostedByUs = hosted; draft.currency = currency
        draft.date = try #require(ShoppingEntryRules.date(for: day))
        return try repo.saveMoiFunction(draft)
    }

    private func person(_ name: String, village: String = "", next: String? = nil) -> MoiPersonRecord {
        MoiPersonRecord(id: UUID(), name: name, village: village, relation: "", nextFunctionDay: next, nextFunctionName: "", notes: "")
    }

    private func entry(_ person: MoiPersonRecord, _ amount: Int, received: Bool, gift: String = "", currency: String = "INR",
                       day: String = "2026-01-01") -> MoiEntryRecord {
        MoiEntryRecord(id: UUID(), functionID: UUID(), personID: person.id, amount: amount, currency: currency, gift: gift,
                       notes: "", received: received, day: day, createdAt: .now)
    }

    // MARK: Rules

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

    @Test func entriesNeedANameAndAnAmountOrGift() throws {
        #expect(throws: MoiError.amountOrGift) { try MoiRules.validate(MoiEntryDraft(name: "Selvi")) }
        #expect(throws: HouseholdValidation.self) { try MoiRules.validate(MoiEntryDraft(name: "  ", amount: "501")) }
        #expect(throws: MoiError.tooLong) { try MoiRules.validate(MoiEntryDraft(name: "Selvi", village: String(repeating: "a", count: 201), amount: "1")) }
        try MoiRules.validate(MoiEntryDraft(name: "Selvi", giftItem: "Silver lamp"))
        try MoiRules.validate(MoiEntryDraft(name: "Selvi", amount: "501"))
    }

    @Test func peopleMatchAcrossCaseAccentsAndSpacingButNotVillages() {
        #expect(MoiRules.personKey(name: "  Murugan  K ", village: "Melur") == MoiRules.personKey(name: "murugan k", village: "MELUR"))
        #expect(MoiRules.personKey(name: "Sélvi", village: nil) == MoiRules.personKey(name: "Selvi", village: ""))
        #expect(MoiRules.personKey(name: "Murugan", village: "Melur") != MoiRules.personKey(name: "Murugan", village: "Trichy"))
        let people = [person("Murugan", village: "Melur"), person("Muthu", village: "Trichy"), person("Kumar", village: "Mumbai"), person("Arumugam")]
        #expect(MoiRules.suggestions(for: "mu", people: people).map(\.name) == ["Murugan", "Muthu", "Arumugam", "Kumar"])
        #expect(MoiRules.suggestions(for: "", people: people).isEmpty)
        #expect(MoiRules.matches("melur", person: people[0]) && !MoiRules.matches("melur", person: people[1]))
    }

    @Test func ledgerSuggestsGivingBackTheSameAmountNetOfWhatWasGiven() {
        let murugan = person("Murugan", next: "2027-01-20")
        let senthil = person("Senthil")
        let lakshmi = person("Lakshmi", next: "2026-12-24")
        let anand = person("Anand")
        let entries = [
            entry(murugan, 100_100, received: true), entry(murugan, 50_100, received: true),
            entry(murugan, 50_100, received: false),
            entry(senthil, 20_100, received: true), entry(senthil, 50_100, received: false),
            entry(lakshmi, 0, received: true, gift: "Silver lamp"),
            entry(anand, 10_100, received: true, currency: "USD")
        ]
        let ledger = MoiRules.ledger(people: [senthil, murugan, anand, lakshmi], entries: entries)
        // Owing first, soonest known function first, then names; settled people last.
        #expect(ledger.map(\.person.name) == ["Lakshmi", "Murugan", "Anand", "Senthil"])
        let row = { (name: String) in ledger.first { $0.person.name == name }! }
        #expect(row("Murugan").toGiveBack == ["INR": 100_100])
        #expect(row("Senthil").toGiveBack.isEmpty && row("Senthil").givenMore == ["INR": 30_000] && !row("Senthil").owesReturn)
        #expect(row("Lakshmi").giftsToGiveBack == 1 && row("Lakshmi").owesReturn && row("Lakshmi").toGiveBack.isEmpty)
        #expect(row("Anand").toGiveBack == ["USD": 10_100])
        #expect(MoiRules.upcoming(ledger, today: "2026-12-01").map(\.person.name) == ["Lakshmi", "Murugan"])
        #expect(MoiRules.upcoming(ledger, today: "2027-01-01").map(\.person.name) == ["Murugan"])
    }

    @Test func exportKeepsNotebookOrderAndNeutralisesSpreadsheetFormulas() {
        let selvi = person("Selvi", village: "Madurai"), hacker = person("=HYPERLINK(\"x\")")
        let functionID = UUID()
        let start = Date(timeIntervalSince1970: 1_000)
        let entries = [
            MoiEntryRecord(id: UUID(), functionID: functionID, personID: hacker.id, amount: 0, currency: "INR", gift: "Saree",
                           notes: "+1 \"best\"", received: true, day: "2026-11-15", createdAt: start.addingTimeInterval(5)),
            MoiEntryRecord(id: UUID(), functionID: functionID, personID: selvi.id, amount: 50_100, currency: "INR", gift: "",
                           notes: "", received: true, day: "2026-11-15", createdAt: start),
            MoiEntryRecord(id: UUID(), functionID: UUID(), personID: selvi.id, amount: 999, currency: "INR", gift: "",
                           notes: "", received: true, day: "2026-11-15", createdAt: start)
        ]
        let function = MoiFunctionRecord(id: functionID, name: "Our housewarming / 2026", kind: .housewarming, day: "2026-11-15",
                                         place: "Madurai", hostedByUs: true, currency: "INR", notes: "")
        let sheet = MoiRules.exportSheet(function: function, entries: entries, people: [selvi.id: selvi, hacker.id: hacker])
        #expect(sheet.rows.map(\.name) == ["Selvi", "=HYPERLINK(\"x\")"])
        #expect(sheet.rows.map(\.number) == [1, 2])
        #expect(sheet.summary.hasPrefix("2 entries · ") && sheet.summary.hasSuffix("1 gift"))
        #expect(sheet.fileName == "Moi 2026-11-15 Our housewarming 2026")
        let lines = MoiRules.csv(sheet).components(separatedBy: "\r\n")
        #expect(lines[0] == "No.,Name,Village or town,Relation,Type,Amount,Currency,Gift,Note")
        #expect(lines[1] == "1,\"Selvi\",\"Madurai\",\"\",\"Received\",501,\"INR\",\"\",\"\"")
        #expect(lines[2] == "2,\"'=HYPERLINK(\"\"x\"\")\",\"\",\"\",\"Received\",,,\"Saree\",\"'+1 \"\"best\"\"\"")
    }

    @Test func pdfIsRenderedOnDeviceAndPaginatesLongLists() throws {
        let rows = (1...90).map { MoiExportRow(number: $0, name: "Guest \($0)", village: "Madurai", relation: "", amount: 50_100,
                                                 currency: "INR", gift: $0 == 3 ? "Silver lamp" : "", notes: "") }
        let sheet = MoiExportSheet(title: "Our housewarming", subtitle: "Housewarming", received: true, rows: rows,
                                   summary: "90 entries", fileName: "Moi")
        let data = MoiPDFRenderer.render(sheet)
        #expect(data.starts(with: Data("%PDF".utf8)))
        let document = try #require(PDFDocument(data: data))
        #expect(document.pageCount >= 3)
        #expect(document.string?.contains("Guest 90") == true)
    }

    // MARK: Repository

    @Test func fastEntriesShareOnePersonAndTotalPerFunction() throws {
        let repo = try repo()
        let ours = try function(repo, "Our housewarming", hosted: true)
        let theirs = try function(repo, "Kavya's wedding", hosted: false, day: "2026-08-30")
        try repo.saveMoiEntry(MoiEntryDraft(name: "Murugan", village: "Melur", relation: "Uncle", amount: "1001"), functionID: ours)
        try repo.saveMoiEntry(MoiEntryDraft(name: "Selvi", amount: "501", giftItem: "Silver lamp"), functionID: ours)
        try repo.saveMoiEntry(MoiEntryDraft(name: " murugan ", village: "MELUR", amount: "501"), functionID: theirs)
        try repo.saveMoiEntry(MoiEntryDraft(name: "Murugan", village: "Trichy", amount: "201"), functionID: ours)
        #expect(repo.moiPeople.count == 3)
        let melur = try #require(repo.moiPeople.first { $0.village == "Melur" })
        #expect(melur.relation == "Uncle" && repo.moiEntries.filter { $0.personID == melur.id }.count == 2)
        let summary = MoiRules.summary(repo.moiEntryRecords.filter { $0.functionID == ours })
        #expect(summary == MoiFunctionSummary(count: 3, totals: ["INR": 170_300], gifts: 1))
        let row = try #require(repo.moiLedger.first { $0.id == melur.id })
        #expect(row.received == ["INR": 100_100] && row.given == ["INR": 50_100] && row.toGiveBack == ["INR": 50_000])
        #expect(repo.moiFunctions.first { $0.id == ours }?.day == "2026-11-15")
        #expect(throws: MoiError.amountOrGift) { try repo.saveMoiEntry(MoiEntryDraft(name: "Kumar"), functionID: ours) }
        #expect(throws: HouseholdValidation.self) { try repo.saveMoiEntry(MoiEntryDraft(name: "Kumar", amount: "5"), functionID: UUID()) }
    }

    @Test func editingDeletingAndCurrencyChangesKeepTheNotebookConsistent() throws {
        let repo = try repo()
        let ours = try function(repo, "Our wedding", hosted: true)
        let id = try repo.saveMoiEntry(MoiEntryDraft(name: "Selvy", amount: "501"), functionID: ours)
        // Fixing a misspelt name moves the entry and drops the empty person it leaves behind.
        try repo.saveMoiEntry(MoiEntryDraft(name: "Selvi", amount: "1001"), functionID: ours, editing: id)
        #expect(repo.moiPeople.map(\.name) == ["Selvi"] && repo.moiEntries.first?.amountMinorUnits == 100_100)
        var edited = MoiFunctionDraft(try #require(repo.moiFunctions.first))
        edited.currency = "USD"
        try repo.saveMoiFunction(edited, editing: ours)
        #expect(repo.moiEntries.allSatisfy { $0.currencyCode == "USD" })
        // People with their own details stay after their last entry goes.
        let selvi = try #require(repo.moiPeople.first)
        var details = MoiPersonDraft(selvi); details.hasNextFunction = true
        details.nextFunctionDate = try #require(ShoppingEntryRules.date(for: "2027-02-01"))
        try repo.saveMoiPerson(details, editing: selvi.id)
        try repo.deleteMoiEntry(id)
        #expect(repo.moiEntries.isEmpty && repo.moiPeople.first?.nextFunctionDay == "2027-02-01")
        try repo.saveMoiEntry(MoiEntryDraft(name: "Kumar", amount: "51"), functionID: ours)
        try repo.deleteMoiFunction(ours)
        #expect(repo.moiFunctions.isEmpty && repo.moiEntries.isEmpty && repo.moiPeople.map(\.name) == ["Selvi"])
        try repo.saveMoiEntry(MoiEntryDraft(name: "Kumar", amount: "51"), functionID: try function(repo, "Again", hosted: true))
        let kumar = try #require(repo.moiPeople.first { $0.name == "Kumar" })
        var rename = MoiPersonDraft(kumar); rename.name = "SELVI"
        #expect(throws: MoiError.duplicatePerson) { try repo.saveMoiPerson(rename, editing: kumar.id) }
    }

    @Test func backupsCarryTheNotebookButFamilySyncNeverDoes() throws {
        let repo = try repo()
        let ours = try function(repo, "Our housewarming", hosted: true)
        try repo.saveMoiEntry(MoiEntryDraft(name: "Selvi", village: "Madurai", amount: "501", giftItem: "Silver lamp", notes: "Came early"),
                              functionID: ours)
        let backup = try repo.makeBackup()
        #expect(Set(backup.records.map(\.kind)).isSuperset(of: ["MoiFunction", "MoiPerson", "MoiEntry"]))
        #expect(try repo.makeSyncSnapshot().records.allSatisfy { !$0.kind.hasPrefix("Moi") })
        #expect(try repo.portableBackupSources().0.records.contains { $0.kind == "MoiEntry" })

        let restored = LocalHouseholdRepository(container: try LocalStoreConfiguration.makeContainer(inMemory: true))
        try restored.restoreBackup(backup)
        let entry = try #require(restored.moiEntries.first)
        #expect(entry.amountMinorUnits == 50_100 && entry.giftItem == "Silver lamp" && entry.notes == "Came early")
        #expect(restored.moiFunctions.first?.name == "Our housewarming" && restored.moiPeople.first?.village == "Madurai")

        // An entry whose function is missing is a damaged backup, not a partial restore.
        let damaged = HouseholdBackup(version: backup.version, householdID: backup.householdID, name: backup.name,
                                      savedAt: backup.savedAt, records: backup.records.filter { $0.kind != "MoiFunction" })
        #expect(throws: BackupError.self) { try BackupCodec.validate(damaged) }
    }

    @Test func cleanupClearsOnlyTheNotebookWhenChosen() throws {
        let repo = try repo()
        let ours = try function(repo, "Our housewarming", hosted: true)
        try repo.saveMoiEntry(MoiEntryDraft(name: "Selvi", amount: "501"), functionID: ours)
        var expense = ExpenseDraft(); expense.merchant = "Market"; expense.amount = "10"
        try repo.saveExpense(expense)
        let expensesPreview = try repo.cleanupPreview(.expenses)
        try repo.clearCategory(expensesPreview, confirmation: "CLEAR")
        #expect(repo.moiEntries.count == 1)
        let preview = try repo.cleanupPreview(.moi)
        #expect(preview.count == 3)
        try repo.clearCategory(preview, confirmation: "CLEAR")
        #expect(repo.moiFunctions.isEmpty && repo.moiPeople.isEmpty && repo.moiEntries.isEmpty)
        #expect(repo.household != nil)
    }
}
