import SwiftUI

/// A function's own checklist, shopping or menu. These are ordinary tasks, shopping items
/// and meals tagged with the function, edited with the same editor as at home, and kept
/// out of the home lists, Today, Reminders and the watch.
struct FunctionItemsView: View {
    let functionID: UUID
    let kind: EntryKind
    @Environment(LocalHouseholdRepository.self) private var repository
    @State private var editing: EntryDraft?
    @State private var deleting: EntryDraft?
    @State private var error: String?

    private var title: String {
        switch kind {
        case .task: "Checklist"
        case .grocery: "Shopping"
        default: "Menu"
        }
    }

    var body: some View {
        List {
            Section {
                Button { editing = newDraft() } label: {
                    Label(kind == .task ? "Add a job" : kind == .grocery ? "Add something to buy" : "Add a dish", systemImage: "plus")
                        .font(.headline).frame(maxWidth: .infinity, minHeight: 44)
                }.hearthGlassButton(prominent: true).listRowBackground(Color.clear).listRowInsets(EdgeInsets())
                    .accessibilityIdentifier("functionItems.add")
            } footer: { Text(footer).font(.caption) }
            switch kind {
            case .task: tasks
            case .grocery: shopping
            default: menu
            }
        }
        .scrollContentBackground(.hidden).background(AppTheme.canvas).tint(AppTheme.accent)
        .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editing) { QuickAddView(draft: $0) }
        .confirmationDialog("Delete \(deleting?.title ?? "")?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                guard let draft = deleting, let id = draft.recordID else { return }
                do { try repository.deletePlanningEntry(id: id, kind: draft.kind) } catch { self.error = userFacingError(error) }
                deleting = nil
            }
        }
        .saveError($error)
    }

    private var footer: String {
        switch kind {
        case .task: "Only for this function. Home reminders and Apple Reminders stay separate."
        case .grocery: "Only for this function. Your home shopping list stays separate."
        default: "Dishes for this function. Your weekly meal plan stays separate."
        }
    }

    private func newDraft() -> EntryDraft {
        let day = repository.function(functionID).flatMap { ShoppingEntryRules.date(for: $0.day) } ?? .now
        var draft = EntryDraft(kind: kind, date: day, quantityUnit: kind == .grocery ? .piece : .custom)
        draft.functionID = functionID
        if kind == .meal { draft.mealType = "Lunch"; draft.mealServings = 50 }
        return draft
    }

    @ViewBuilder private var tasks: some View {
        let items = repository.functionTasks.filter { $0.functionID == functionID }
        let open = items.filter { !$0.isCompleted }
        let done = items.filter(\.isCompleted)
        if items.isEmpty { empty("Add jobs like booking the hall, printing invitations or ordering flowers. Assign each to someone in the family.") }
        if !open.isEmpty { Section("To do") { ForEach(open) { taskRow($0) } } }
        if !done.isEmpty { Section("Done") { ForEach(done) { taskRow($0) } } }
    }

    private func taskRow(_ task: HouseholdTask) -> some View {
        HStack(spacing: 12) {
            Button { run { try repository.toggle(task) } } label: {
                Image(systemName: task.isCompleted ? "checkmark.circle.fill" : "circle").font(.title3)
            }.buttonStyle(.plain).foregroundStyle(AppTheme.accent)
                .accessibilityLabel(task.isCompleted ? "Mark not done" : "Mark done")
                .accessibilityIdentifier("functionItems.toggle.\(task.title)")
            Button { editing = .editing(task) } label: {
                VStack(alignment: .leading, spacing: 3) {
                    Text(task.title).strikethrough(task.isCompleted)
                    let detail = [task.assignedMemberID.map { repository.memberName($0) }, task.dueAt.map { $0.formatted(date: .abbreviated, time: .omitted) }].compactMap { $0 }
                    if !detail.isEmpty { Text(detail.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary) }
                }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            }.buttonStyle(.plain)
        }.frame(minHeight: 44).listRowBackground(AppTheme.surface)
            .swipeActions { Button("Delete", role: .destructive) { deleting = .editing(task) } }
            .accessibilityIdentifier("functionItems.task.\(task.title)")
    }

    @ViewBuilder private var shopping: some View {
        let items = repository.functionGroceries.filter { $0.functionID == functionID }
        let open = items.filter { !$0.isCompleted }
        let bought = items.filter(\.isCompleted)
        if items.isEmpty { empty("Add what to buy for the function: vessels, flowers, return gift bags, groceries for cooking.") }
        if !open.isEmpty { Section("To buy") { ForEach(open) { groceryRow($0) } } }
        if !bought.isEmpty { Section("Bought") { ForEach(bought) { groceryRow($0) } } }
    }

    private func groceryRow(_ item: GroceryItem) -> some View {
        HStack(spacing: 12) {
            Button { run { try repository.toggle(item) } } label: {
                Image(systemName: item.isCompleted ? "checkmark.circle.fill" : "circle").font(.title3)
            }.buttonStyle(.plain).foregroundStyle(AppTheme.accent)
                .accessibilityLabel(item.isCompleted ? "Mark not bought" : "Mark bought")
                .accessibilityIdentifier("functionItems.toggle.\(item.name)")
            Button { editing = .editing(item) } label: {
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.name).strikethrough(item.isCompleted)
                    let detail = [item.quantityText, item.storeName, item.assignedMemberID.map { repository.memberName($0) }].compactMap { $0 }.filter { !$0.isEmpty }
                    if !detail.isEmpty { Text(detail.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary) }
                }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            }.buttonStyle(.plain)
        }.frame(minHeight: 44).listRowBackground(AppTheme.surface)
            .swipeActions { Button("Delete", role: .destructive) { deleting = .editing(item) } }
            .accessibilityIdentifier("functionItems.grocery.\(item.name)")
    }

    @ViewBuilder private var menu: some View {
        let dishes = repository.functionMeals.filter { $0.functionID == functionID }
        if dishes.isEmpty { empty("Add the dishes for each meal of the function, with ingredients if you like.") }
        let groups = Dictionary(grouping: dishes, by: \.mealType)
        ForEach(groups.keys.sorted(), id: \.self) { type in
            Section(type) {
                ForEach(groups[type] ?? []) { meal in
                    Button { editing = .editing(meal) } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(meal.title)
                            let detail = [meal.servings.map { "Serves \($0)" }, meal.notes].compactMap { $0 }.filter { !$0.isEmpty }
                            if !detail.isEmpty { Text(detail.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary) }
                        }.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
                    }.buttonStyle(.plain).listRowBackground(AppTheme.surface)
                        .swipeActions { Button("Delete", role: .destructive) { deleting = .editing(meal) } }
                        .accessibilityIdentifier("functionItems.meal.\(meal.title)")
                }
            }
        }
    }

    private func empty(_ text: String) -> some View {
        Section { Text(text).font(.subheadline).foregroundStyle(.secondary).listRowBackground(AppTheme.surface) }
    }

    private func run(_ change: () throws -> Void) {
        do { try change() } catch { self.error = userFacingError(error) }
    }
}
