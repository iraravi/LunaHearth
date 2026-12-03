import Foundation

extension LocalHouseholdRepository {
    /// What the function's lists already hold, so the planner does not suggest the same line twice.
    func plannerExisting(for functionID: UUID) -> [PlannerSection: [String]] {
        [.checklist: functionTasks.filter { $0.functionID == functionID }.map(\.title),
         .dayPlan: functionPlanItems.filter { $0.functionID == functionID }.map(\.title),
         .menu: functionMeals.filter { $0.functionID == functionID }.map(\.title),
         .shopping: functionGroceries.filter { $0.functionID == functionID }.map(\.name)]
    }

    /// Adds the lines the family kept to the function's own lists. Lines already there are skipped.
    /// Returns how many were added.
    @discardableResult
    func addPlannerSuggestions(_ suggestions: [PlannerSuggestion], functionID: UUID, servings: Int,
                               today: String = HouseholdDay(.now).key) throws -> Int {
        guard let model = function(functionID) else { throw HouseholdValidation.invalidReference }
        let function = FunctionRecord(model)
        let fresh = FunctionPlannerRules.removingExisting(suggestions, existing: plannerExisting(for: functionID))
        let functionDate = ShoppingEntryRules.date(for: function.day) ?? .now
        var added = 0
        for item in fresh {
            switch item.section {
            case .checklist:
                var draft = EntryDraft(kind: .task, title: item.title)
                draft.functionID = functionID
                if let before = item.daysBefore,
                   let due = ShoppingEntryRules.date(for: FunctionPlannerRules.dueDay(daysBefore: before, functionDay: function.day, today: today)) {
                    draft.hasDate = true; draft.date = due
                }
                try add(draft)
            case .dayPlan:
                var draft = PlanItemDraft(title: item.title)
                let minutes = item.minutes ?? 9 * 60
                draft.time = Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: functionDate) ?? functionDate
                try savePlanItem(draft, functionID: functionID)
            case .menu:
                var draft = EntryDraft(kind: .meal, title: item.title, date: functionDate)
                draft.functionID = functionID; draft.mealType = "Lunch"
                draft.mealServings = min(max(servings, 1), MealCookingRules.functionMaxServings)
                try add(draft)
            case .shopping:
                var draft = EntryDraft(kind: .grocery, title: item.title, date: functionDate, quantityUnit: .piece)
                draft.functionID = functionID
                do { try add(draft) } catch ShoppingEntryError.duplicateItem { continue }
            }
            added += 1
        }
        return added
    }
}
