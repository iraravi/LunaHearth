import Foundation
import Testing
@testable import LunaHearth

/// Register sorting, filters, insights, quick-entry hints, countdowns, progress and layout.
struct FunctionInsightTests {
    private let here = UUID()
    private let earlier = UUID()

    private func person(_ name: String, village: String = "") -> ContactRecord {
        ContactRecord(id: UUID(), name: name, village: village, relation: "", phone: "", group: .person,
                      nextFunctionDay: nil, nextFunctionName: "", notes: "")
    }

    private func entry(_ person: ContactRecord?, _ amount: Int, function: UUID? = nil, received: Bool = true, gift: String = "",
                       currency: String = "INR", day: String = "2026-11-15", settled: Bool = false, created: TimeInterval = 0) -> MoiEntryRecord {
        MoiEntryRecord(id: UUID(), functionID: function ?? here, contactID: person?.id, amount: amount, currency: currency, gift: gift,
                       giftValue: nil, jointWith: "", settled: settled, needsCheck: false, addedBy: "", notes: "",
                       received: received, day: day, createdAt: Date(timeIntervalSince1970: created))
    }

    @Test func registerSortsAndFiltersButKeepsTheWrittenNumber() {
        let murugan = person("Murugan", village: "Melur"), lakshmi = person("Lakshmi", village: "Madurai"),
            anitha = person("anitha", village: "madurai ")
        let entries = [entry(murugan, 100_100), entry(nil, 20_100), entry(lakshmi, 50_100, gift: "Silver lamp", settled: true),
                       entry(anitha, 50_100)]
        let people = Dictionary(uniqueKeysWithValues: [murugan, lakshmi, anitha].map { ($0.id, $0) })
        let rows = MoiRules.numbered(entries)
        let statuses = MoiRules.returnStatuses(entries)

        let written = MoiRules.arrange(rows, filter: .all, sort: .written, statuses: statuses, people: people)
        #expect(written.count == 1 && written[0].rows.map(\.number) == [1, 2, 3, 4] && written[0].totals == ["INR": 220_400])

        let largest = MoiRules.arrange(rows, filter: .all, sort: .largest, statuses: statuses, people: people)[0].rows
        #expect(largest.map(\.number) == [1, 3, 4, 2], "Ties keep the written order")

        let byName = MoiRules.arrange(rows, filter: .all, sort: .name, statuses: statuses, people: people)[0].rows
        #expect(byName.map(\.number) == [4, 3, 1, 2], "Names ignore case; the unknown giver goes last")

        let byPlace = MoiRules.arrange(rows, filter: .all, sort: .village, statuses: statuses, people: people)
        #expect(byPlace.map(\.title) == ["Madurai", "Melur", "No village or town"])
        #expect(byPlace[0].rows.map(\.number) == [3, 4] && byPlace[0].totals == ["INR": 100_200])

        #expect(MoiRules.arrange(rows, filter: .toCheck, sort: .written, statuses: statuses, people: people)[0].rows.map(\.number) == [2])
        #expect(MoiRules.arrange(rows, filter: .gifts, sort: .written, statuses: statuses, people: people)[0].rows.map(\.number) == [3])
        #expect(MoiRules.arrange(rows, filter: .notGivenBack, sort: .written, statuses: statuses, people: people)[0].rows.map(\.number) == [1, 4],
                "The unknown giver has no status to give back and Lakshmi's is marked given back")
        #expect(MoiFilter.available(received: false) == [.all, .toCheck, .gifts])
        #expect(MoiRules.arrange([], filter: .all, sort: .written, statuses: [:], people: [:]).isEmpty)
    }

    @Test func insightReadsTheMainCurrencyOnly() throws {
        let murugan = person("Murugan", village: "Melur"), selvi = person("Selvi", village: "Madurai"),
            kumar = person("Kumar", village: "Madurai"), guest = person("Guest")
        let entries = [entry(murugan, 100_100), entry(selvi, 50_100), entry(kumar, 50_100), entry(nil, 10_100),
                       entry(guest, 300_100), entry(guest, 5_000, currency: "USD"), entry(selvi, 0, gift: "Saree")]
        let people = Dictionary(uniqueKeysWithValues: [murugan, selvi, kumar, guest].map { ($0.id, $0) })
        let insight = MoiRules.insight(entries, people: people, currency: "INR")
        #expect(insight.currency == "INR" && insight.people == 4 && insight.unknown == 1)
        #expect(insight.largest == 300_100 && insight.common == 50_100)
        #expect(insight.average == (100_100 + 50_100 + 50_100 + 10_100 + 300_100) / 5)
        #expect(insight.bands.map(\.count) == [1, 2, 1, 1], "₹101, two ₹501, ₹1,001 and one over ₹2,001")
        #expect(insight.bands.last?.label.hasPrefix("Over") == true)
        #expect(insight.places.first?.place == "Madurai" && insight.places.first?.count == 3)
        #expect(insight.places.first?.totals == ["INR": 100_200])

        let dollars = MoiRules.insight([entry(guest, 5_000, currency: "USD"), entry(guest, 5_000, currency: "USD")],
                                       people: people, currency: "INR")
        #expect(dollars.currency == "USD" && dollars.common == 5_000, "Falls back to the currency most entries use")
        #expect(MoiRules.insight([entry(guest, 0, gift: "Lamp")], people: people, currency: "INR").average == nil)
    }

    @Test func quickEntryKnowsTheGiverAndWarnsAboutRepeats() {
        let murugan = person("Murugan", village: "Melur"), other = person("Murugan", village: "Trichy")
        let people = Dictionary(uniqueKeysWithValues: [murugan, other].map { ($0.id, $0) })
        let gaveUs = entry(murugan, 100_100, function: earlier, day: "2025-05-01")
        let weGave = entry(murugan, 50_100, function: UUID(), received: false, day: "2026-02-01")
        let today = entry(murugan, 20_100)
        let all = [gaveUs, weGave, today, entry(other, 1_100)]

        let history = MoiRules.history(contactID: murugan.id, entries: all, excluding: here, functionNames: [earlier: "Housewarming"])
        #expect(history.map(\.amount) == [50_100, 100_100] && history[1].functionName == "Housewarming" && history[0].received == false)

        #expect(MoiRules.duplicates(contactID: murugan.id, name: "", village: "", functionID: here, editing: nil, entries: all, people: people) == [today])
        #expect(MoiRules.duplicates(contactID: murugan.id, name: "", village: "", functionID: here, editing: today.id, entries: all, people: people).isEmpty,
                "The entry being edited is not its own repeat")
        #expect(MoiRules.duplicates(contactID: nil, name: " murugan ", village: "MELUR", functionID: here, editing: nil, entries: all, people: people) == [today])
        #expect(MoiRules.duplicates(contactID: nil, name: "", village: "", functionID: here, editing: nil, entries: all, people: people).isEmpty)

        #expect(MoiRules.exactPerson(name: "murugan", village: "trichy", people: [murugan, other])?.id == other.id)
        #expect(MoiRules.exactPerson(name: "Murugan", village: "", people: [murugan, other]) == nil, "Same name, unknown village: not guessed")
    }

    @Test func peopleFilterAndSort() {
        let anitha = person("Anitha"), bala = person("Bala"), chitra = person("Chitra")
        let entries = [entry(anitha, 50_100, day: "2026-01-01"), entry(bala, 100_100, day: "2025-01-01"),
                       entry(chitra, 20_100, received: false, day: "2026-06-01")]
        let ledger = MoiRules.ledger(people: [anitha, bala, chitra], entries: entries)
        #expect(MoiRules.arrangePeople(ledger, filter: .everyone, sort: .name).map(\.person.name) == ["Anitha", "Bala", "Chitra"])
        #expect(MoiRules.arrangePeople(ledger, filter: .toGiveBack, sort: .mostToGiveBack).map(\.person.name) == ["Bala", "Anitha"])
        #expect(MoiRules.arrangePeople(ledger, filter: .gaveMore, sort: .name).map(\.person.name) == ["Chitra"])
        #expect(MoiRules.arrangePeople(ledger, filter: .everyone, sort: .recent).map(\.person.name) == ["Chitra", "Anitha", "Bala"])
    }

    @Test func countdownCountsCivilDays() {
        #expect(FunctionRules.daysBetween("2026-12-31", "2027-01-01") == 1)
        #expect(FunctionRules.daysBetween("2026-03-07", "2026-03-09") == 2, "Daylight saving never shifts a day")
        #expect(FunctionRules.countdown(day: "2026-12-02", today: "2026-12-02") == "Today")
        #expect(FunctionRules.countdown(day: "2026-12-03", today: "2026-12-02") == "Tomorrow")
        #expect(FunctionRules.countdown(day: "2027-01-15", today: "2026-12-02") == "In 44 days")
        #expect(FunctionRules.countdown(day: "2026-12-01", today: "2026-12-02") == "Yesterday")
        #expect(FunctionRules.countdown(day: "2026-11-11", today: "2026-12-02") == "21 days ago")
        #expect(FunctionRules.countdown(day: "soon", today: "2026-12-02") == nil)
    }

    @Test func gettingReadyShowsOnlyWhatIsPlanned() {
        let guests = GuestSummary(families: 4, invited: 2, confirmed: 1, declined: 1, expectedPeople: 6, confirmedPeople: 3, returnGiftsGiven: 1)
        let lines = FunctionRules.progress(tasksDone: 1, tasksTotal: 4, guests: guests, returnGiftsPlanned: 150,
                                           spent: ["INR": 600_000, "USD": 2_000], budget: 500_000, currency: "INR")
        #expect(lines.map(\.id) == ["tasks", "guests", "returnGifts", "budget"])
        #expect(lines[0].fraction == 0.25 && lines[1].detail == "2 of 4 · 1 coming" && lines[2].detail == "1 of 150 given")
        let budget = lines[3]
        #expect(budget.over && budget.title == "Over budget" && budget.fraction == 1 && budget.detail.contains("also"))

        let empty = GuestSummary(families: 0, invited: 0, confirmed: 0, declined: 0, expectedPeople: 0, confirmedPeople: 0, returnGiftsGiven: 0)
        #expect(FunctionRules.progress(tasksDone: 0, tasksTotal: 0, guests: empty, returnGiftsPlanned: nil, spent: [:], budget: nil, currency: "INR").isEmpty)
    }

    @Test func layoutFollowsSpaceNotDevice() {
        #expect(!FunctionLayout.isWide(width: 402, accessibilityText: false), "Phone in portrait")
        #expect(FunctionLayout.isWide(width: 874, accessibilityText: false), "Phone sideways, open Duo or iPad")
        #expect(!FunctionLayout.isWide(width: 1024, accessibilityText: true), "Large text keeps one column")
        #expect(!FunctionLayout.isWide(width: .infinity, accessibilityText: false))
        #expect(FunctionLayout.isShort(height: 667) && !FunctionLayout.isShort(height: 874) && !FunctionLayout.isShort(height: 0))
        #expect(MealCookingRules.maxServings(forFunction: true) == 2_000 && MealCookingRules.maxServings(forFunction: false) == 20)
    }
}
