import Foundation

/// Functions the family chose to show on the home lists. Their items stay linked to the function
/// (and stay out of `tasks`, `groceries` and `expenses`), so home-only tools such as clearing the
/// shopping list or receipt matching never touch them.
extension LocalHouseholdRepository {
    /// Functions whose jobs and shopping also show on the home Reminders and Groceries lists, soonest first.
    var functionsOnHomeLists: [FamilyFunction] {
        functions.filter(\.showOnHomeLists).sorted { $0.day < $1.day }
    }

    func homeListTasks(for function: FamilyFunction) -> [HouseholdTask] {
        functionTasks.filter { $0.functionID == function.id }
    }

    func homeListGroceries(for function: FamilyFunction) -> [GroceryItem] {
        functionGroceries.filter { $0.functionID == function.id }
    }

    /// Spending from functions that count in home expenses, labelled with the function's name.
    var homeSpendingFromFunctions: [ExpenseReportItem] {
        let counted = Dictionary(uniqueKeysWithValues: functions.filter(\.countInHomeSpending).map { ($0.id, $0.name) })
        guard !counted.isEmpty else { return [] }
        return functionExpenses.compactMap { expense in
            guard let id = expense.functionID, let name = counted[id] else { return nil }
            return ExpenseReportItem(id: expense.id, merchant: "\(expense.merchant) · \(name)", day: expense.day,
                                     amount: expense.amountMinorUnits, currency: expense.currencyCode,
                                     category: ExpenseCategory(rawValue: expense.categoryRawValue) ?? .other,
                                     isRefund: expense.isRefund, notes: expense.notes ?? "")
        }
    }

    /// Turns "Show on home lists" on or off for one function, for example from the planner.
    func setShowOnHomeLists(_ on: Bool, functionID: UUID) throws {
        guard let model = function(functionID) else { throw HouseholdValidation.invalidReference }
        guard model.showOnHomeLists != on else { return }
        try commit { model.showOnHomeLists = on; model.modifiedAt = .now }
    }
}
