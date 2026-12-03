import Foundation
import Testing
@testable import LunaHearth

@MainActor struct AIFunctionPlannerTests {
    private func repo() throws -> LocalHouseholdRepository {
        let repo = LocalHouseholdRepository(container: try LocalStoreConfiguration.makeContainer(inMemory: true))
        try repo.createHousehold(name: "Home", owner: "Ravi", members: [])
        return repo
    }

    private func function(_ repo: LocalHouseholdRepository, kind: FunctionKind = .housewarming, day: String = "2026-11-15") throws -> UUID {
        var draft = FunctionDraft()
        draft.name = "Our function"; draft.kind = kind; draft.hostedByUs = true
        draft.date = try #require(ShoppingEntryRules.date(for: day))
        return try repo.saveFunction(draft)
    }

    @Test func starterPlanFollowsTheAnswers() {
        var answers = PlannerAnswers(kind: .housewarming, kindLabel: "Housewarming")
        answers.food = .none
        answers.extras = [.pooja, .returnGifts]
        let plan = FunctionPlannerRules.starter(answers)
        let titles = Set(plan.map(\.title))
        #expect(plan.contains { $0.section == .checklist })
        #expect(!plan.contains { $0.section == .menu }, "No food means no menu")
        #expect(titles.contains("Book the priest"))
        #expect(titles.contains("Buy return gifts"))
        #expect(titles.contains("Pooja items"))
        #expect(!titles.contains("Book the caterer or cooks"))
        #expect(Set(plan.map(\.id)).count == plan.count, "No line twice")
        let times = plan.filter { $0.section == .dayPlan }.compactMap(\.minutes)
        #expect(times == times.sorted())
    }

    @Test func weddingPlanHasNoSecondCaterer() {
        var answers = PlannerAnswers(kind: .wedding, kindLabel: "Wedding")
        answers.food = .mixed
        let titles = FunctionPlannerRules.starter(answers).map(\.title)
        #expect(titles.contains("Book the caterer"))
        #expect(!titles.contains("Book the caterer or cooks"))
    }

    @Test func lateJobsMoveToBeforeTheDay() {
        var answers = PlannerAnswers(kind: .wedding, kindLabel: "Wedding")
        answers.daysAway = 10
        let checklist = FunctionPlannerRules.starter(answers).filter { $0.section == .checklist }
        #expect(checklist.allSatisfy { ($0.daysBefore ?? 0) <= 9 })
    }

    @Test func cleanedDropsJunkCapsAndDeduplicates() {
        var lines = (0..<20).map { PlannerSuggestion(section: .shopping, title: "Item \($0)") }
        lines += [PlannerSuggestion(section: .shopping, title: "  item 0. "),
                  PlannerSuggestion(section: .checklist, title: "1234"),
                  PlannerSuggestion(section: .checklist, title: String(repeating: "a", count: 81)),
                  PlannerSuggestion(section: .checklist, title: "Book hall", daysBefore: 900),
                  PlannerSuggestion(section: .dayPlan, title: "Late", minutes: 24 * 60),
                  PlannerSuggestion(section: .dayPlan, title: "Lunch", minutes: 750)]
        let cleaned = FunctionPlannerRules.cleaned(lines, daysAway: nil)
        #expect(cleaned.filter { $0.section == .shopping }.count == FunctionPlannerRules.maxPerSection)
        #expect(cleaned.filter { $0.section == .checklist }.map(\.title) == ["Book hall"])
        #expect(cleaned.first { $0.title == "Book hall" }?.daysBefore == 365)
        #expect(cleaned.filter { $0.section == .dayPlan }.map(\.title) == ["Lunch"])
    }

    @Test func existingLinesAreNotSuggestedAgain() {
        let lines = [PlannerSuggestion(section: .shopping, title: "Flowers"), PlannerSuggestion(section: .shopping, title: "Milk"),
                     PlannerSuggestion(section: .menu, title: "Flowers")]
        let left = FunctionPlannerRules.removingExisting(lines, existing: [.shopping: ["  flowers "]])
        #expect(left.map(\.id) == ["Shopping|milk", "Menu|flowers"])
    }

    @Test func dueDayIsBeforeTheFunctionButNeverBeforeToday() {
        #expect(FunctionPlannerRules.dueDay(daysBefore: 30, functionDay: "2026-11-15", today: "2026-09-01") == "2026-10-16")
        #expect(FunctionPlannerRules.dueDay(daysBefore: 30, functionDay: "2026-11-15", today: "2026-11-01") == "2026-11-01")
        #expect(FunctionPlannerRules.dueDay(daysBefore: 0, functionDay: "2026-11-15", today: "2026-11-15") == "2026-11-15")
    }

    @Test func crowdComesFromHeadCount() {
        #expect(PlannerCrowd.from(headCount: 0) == nil)
        #expect(PlannerCrowd.from(headCount: 49) == .small)
        #expect(PlannerCrowd.from(headCount: 150) == .large)
        #expect(PlannerCrowd.from(headCount: 300) == .huge)
    }

    @Test func addingPutsLinesOnTheFunctionListsOnce() throws {
        let repo = try repo()
        let id = try function(repo)
        let lines = [PlannerSuggestion(section: .checklist, title: "Book the priest", daysBefore: 30),
                     PlannerSuggestion(section: .dayPlan, title: "Pooja", minutes: 390),
                     PlannerSuggestion(section: .menu, title: "Sweet"),
                     PlannerSuggestion(section: .shopping, title: "Flowers")]
        let added = try repo.addPlannerSuggestions(lines, functionID: id, servings: 100, today: "2026-09-01")
        #expect(added == 4)
        let existing = repo.plannerExisting(for: id)
        #expect(existing[.checklist] == ["Book the priest"])
        #expect(existing[.dayPlan] == ["Pooja"])
        #expect(existing[.menu] == ["Sweet"])
        #expect(existing[.shopping] == ["Flowers"])
        #expect(repo.tasks.allSatisfy { $0.functionID == nil || $0.functionID == id })
        let again = try repo.addPlannerSuggestions(lines, functionID: id, servings: 100, today: "2026-09-01")
        #expect(again == 0, "Lines already there are skipped")
    }

    @Test func plannerReadyMadePlanWhenModelIsOff() async {
        let answers = PlannerAnswers(kind: .naming, kindLabel: "Naming ceremony")
        let result = await OnDeviceFunctionPlannerService().plan(answers)
        if !result.usedAI {
            #expect(result.suggestions == FunctionPlannerRules.starter(answers))
            #expect(result.message.hasSuffix("Showing a ready-made plan for this kind of function."))
        }
    }

    // MARK: Birthday, home lists and home spending

    @Test func birthdayHasItsOwnEveningPlan() {
        let plan = FunctionPlannerRules.starter(PlannerAnswers(kind: .birthday, kindLabel: "Birthday"))
        let titles = plan.map(\.title)
        #expect(titles.contains("Order the cake") && titles.contains("Cake cutting") && titles.contains("Balloons"))
        #expect(plan.first { $0.title == "Guests arrive" }?.minutes == 17 * 60 + 30)
        #expect(FunctionKind.birthday.localName == nil)
    }

    @Test func functionShoppingAndJobsCanShowOnHomeLists() throws {
        let repo = try repo()
        let id = try function(repo, kind: .birthday)
        var task = EntryDraft(kind: .task, title: "Order the cake"); task.functionID = id
        try repo.add(task)
        var grocery = EntryDraft(kind: .grocery, title: "Balloons", date: .now, quantityUnit: .piece); grocery.functionID = id
        try repo.add(grocery)
        #expect(repo.functionsOnHomeLists.isEmpty)

        try repo.setShowOnHomeLists(true, functionID: id)
        let shown = try #require(repo.functionsOnHomeLists.first)
        #expect(repo.homeListTasks(for: shown).map(\.title) == ["Order the cake"])
        #expect(repo.homeListGroceries(for: shown).map(\.name) == ["Balloons"])
        #expect(repo.tasks.isEmpty && repo.groceries.isEmpty, "Home-only lists and tools never hold function items")

        var home = EntryDraft(kind: .grocery, title: "Balloons", date: .now, quantityUnit: .piece)
        home.allowDuplicateShoppingItem = false
        try repo.add(home)
        #expect(repo.groceries.map(\.name) == ["Balloons"], "The same thing can be on both lists")
    }

    @Test func functionSpendingCountsAtHomeOnlyWhenChosen() throws {
        let repo = try repo()
        let id = try function(repo)
        var spend = ExpenseDraft(); spend.merchant = "Caterer"; spend.amount = "5000"; spend.currency = "INR"; spend.functionID = id
        try repo.saveExpense(spend)
        #expect(repo.expenseReportItems.isEmpty)

        let model = try #require(repo.function(id))
        var draft = FunctionDraft(model)
        draft.countInHomeSpending = true
        try repo.saveFunction(draft, editing: id)
        #expect(repo.expenseReportItems.map(\.merchant) == ["Caterer · Our function"])
        #expect(FunctionDraft(try #require(repo.function(id))).countInHomeSpending)
    }

    @Test func everyCardDesignIsOfferedOnce() {
        let offered = InviteStyle.traditional + InviteStyle.modern
        #expect(Set(offered).count == offered.count)
        #expect(Set(offered) == Set(InviteStyle.allCases).subtracting([.photo]))
        #expect(InviteStyle.modern.allSatisfy(\.isModern) && !InviteStyle.traditional.contains(where: \.isModern))
        #expect(!InviteStyle.bold.usesLightCard && InviteStyle.minimal.usesLightCard && !InviteStyle.lotus.usesLightCard)
    }
}
