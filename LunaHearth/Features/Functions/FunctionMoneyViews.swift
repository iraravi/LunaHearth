import SwiftUI

/// A function's budget and spending: ordinary expenses tagged with the function, so they
/// never change the home's monthly totals.
struct FunctionSpendingView: View {
    let functionID: UUID
    @Environment(LocalHouseholdRepository.self) private var repository
    @State private var adding = false
    @State private var editing: HouseholdExpense?

    var body: some View {
        let function = repository.function(functionID).map(FunctionRecord.init)
        let items = repository.functionSpending(functionID).sorted { $0.day > $1.day }
        let spent = FunctionRules.spent(items)
        let vendors = FunctionRules.vendorSummary(repository.vendorRecords(for: functionID))
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Spent").font(.caption.weight(.medium)).foregroundStyle(.secondary)
                    Text(spent.isEmpty ? MoiRules.money(0, currency: function?.currency ?? ExpenseRules.defaultCurrency) : MoiRules.moneyList(spent))
                        .font(.largeTitle.weight(.semibold)).monospacedDigit().accessibilityIdentifier("spending.total")
                    if let budget = function?.budget, let currency = function?.currency {
                        let left = budget - (spent[currency] ?? 0)
                        ProgressView(value: Double(min(spent[currency] ?? 0, budget)), total: Double(max(budget, 1))).tint(left < 0 ? .red : AppTheme.accent)
                        Text(left >= 0 ? "\(MoiRules.money(left, currency: currency)) left of \(MoiRules.money(budget, currency: currency))"
                                       : "\(MoiRules.money(-left, currency: currency)) over the \(MoiRules.money(budget, currency: currency)) budget")
                            .font(.subheadline).accessibilityIdentifier("spending.budget")
                    }
                    if !vendors.balance.isEmpty {
                        Text("Vendors still to be paid: \(MoiRules.moneyList(vendors.balance))").font(.subheadline).foregroundStyle(.secondary)
                    }
                }.functionCard(padding: 20)
                if items.isEmpty {
                    Text(function?.countInHomeSpending == true
                         ? "Spending you add here also counts in your monthly home expenses. Change it in Edit function."
                         : "Spending you add here stays with this function and out of your monthly home expenses. To count it there, turn on Count in home expenses in Edit function.")
                        .font(.subheadline).foregroundStyle(.secondary)
                } else {
                    VStack(spacing: 0) {
                        ForEach(items, id: \.id) { item in
                            Button { editing = repository.functionExpenses.first { $0.id == item.id } } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(item.merchant).font(.headline)
                                        Text([MoiRules.dayLabel(item.day), item.category.rawValue].joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Text((item.isRefund ? "−" : "") + MoiRules.money(item.amount, currency: item.currency)).monospacedDigit()
                                }.padding(16).frame(minHeight: 44).contentShape(Rectangle())
                            }.buttonStyle(.plain).accessibilityIdentifier("spending.\(item.merchant)")
                            if item.id != items.last?.id { Divider().padding(.leading, 16) }
                        }
                    }.background(AppTheme.surface, in: RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius)).hearthGlow(0.5)
                }
            }.padding(20).frame(maxWidth: 900).frame(maxWidth: .infinity)
        }
        .hearthCanvas(AppTheme.canvas).tint(AppTheme.accent)
        .navigationTitle("Budget & spending").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { adding = true } label: { Image(systemName: "plus") }
                    .accessibilityLabel("Add spending").accessibilityIdentifier("spending.add")
            }
        }
        .sheet(isPresented: $adding) { ExpenseEditor(currency: function?.currency, functionID: functionID) }
        .sheet(item: $editing) { ExpenseEditor(item: $0) }
    }
}

/// Hall, caterer, priest, photographer and others: what was agreed, the advance and the balance.
struct FunctionVendorsView: View {
    let functionID: UUID
    @Environment(LocalHouseholdRepository.self) private var repository
    @State private var adding = false
    @State private var editing: FunctionVendor?

    var body: some View {
        let vendors = repository.vendorRecords(for: functionID)
        let summary = FunctionRules.vendorSummary(vendors)
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if !vendors.isEmpty {
                    HStack(alignment: .top) {
                        stat("Agreed", summary.agreed)
                        stat("Advance paid", summary.advance)
                        stat("Balance", summary.balance)
                    }.functionCard().accessibilityIdentifier("vendors.summary")
                }
                if vendors.isEmpty {
                    Text("Keep each booking's contact, the amount agreed and the advance you paid.").font(.subheadline).foregroundStyle(.secondary)
                } else {
                    VStack(spacing: 0) {
                        ForEach(vendors) { vendor in
                            Button { editing = repository.functionVendors.first { $0.id == vendor.id } } label: {
                                HStack(alignment: .top, spacing: 12) {
                                    Image(systemName: vendor.role.symbol).foregroundStyle(AppTheme.accent).frame(width: 28).accessibilityHidden(true)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(vendor.name).font(.headline)
                                        Text(vendor.role.label).font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    VStack(alignment: .trailing, spacing: 3) {
                                        if vendor.agreed > 0 { Text(MoiRules.money(vendor.agreed, currency: vendor.currency)).monospacedDigit() }
                                        Text(vendor.balance > 0 ? "\(MoiRules.money(vendor.balance, currency: vendor.currency)) to pay" : vendor.agreed > 0 ? "Paid" : "")
                                            .font(.caption).foregroundStyle(.secondary)
                                    }
                                }.padding(16).frame(minHeight: 44).contentShape(Rectangle()).accessibilityElement(children: .combine)
                            }.buttonStyle(.plain).accessibilityIdentifier("vendor.\(vendor.name)")
                            if vendor.id != vendors.last?.id { Divider().padding(.leading, 56) }
                        }
                    }.background(AppTheme.surface, in: RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius)).hearthGlow(0.5)
                }
            }.padding(20).frame(maxWidth: 900).frame(maxWidth: .infinity)
        }
        .hearthCanvas(AppTheme.canvas).tint(AppTheme.accent)
        .navigationTitle("Vendors").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { adding = true } label: { Image(systemName: "plus") }
                    .accessibilityLabel("Add vendor").accessibilityIdentifier("vendors.add")
            }
        }
        .sheet(isPresented: $adding) { VendorEditor(functionID: functionID) }
        .sheet(item: $editing) { VendorEditor(functionID: functionID, vendor: $0) }
    }

    private func stat(_ title: String, _ totals: [String: Int]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption.weight(.medium)).foregroundStyle(.secondary)
            Text(totals.isEmpty ? "—" : MoiRules.moneyList(totals)).font(.headline).monospacedDigit()
        }.frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
    }
}

struct VendorEditor: View {
    let functionID: UUID
    var vendor: FunctionVendor?
    @Environment(LocalHouseholdRepository.self) private var repository
    @Environment(\.dismiss) private var dismiss
    @State private var draft: VendorDraft
    @State private var error: String?
    @State private var confirmingDelete = false

    init(functionID: UUID, vendor: FunctionVendor? = nil) {
        self.functionID = functionID; self.vendor = vendor
        _draft = State(initialValue: vendor.map(VendorDraft.init) ?? VendorDraft())
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Vendor") {
                    Picker("Role", selection: $draft.role) { ForEach(VendorRole.allCases) { Text($0.label).tag($0) } }
                        .accessibilityIdentifier("vendor.editor.role")
                    TextField("Name", text: $draft.name).textInputAutocapitalization(.words).accessibilityIdentifier("vendor.editor.name")
                    TextField("Phone (optional)", text: $draft.phone).keyboardType(.phonePad).accessibilityIdentifier("vendor.editor.phone")
                }
                Section {
                    TextField("Amount agreed", text: $draft.agreed).keyboardType(.decimalPad).accessibilityIdentifier("vendor.editor.agreed")
                    TextField("Advance paid", text: $draft.advance).keyboardType(.decimalPad).accessibilityIdentifier("vendor.editor.advance")
                    if let agreed = (try? FunctionRules.optionalAmount(draft.agreed)) ?? nil, let currency = repository.function(functionID)?.currencyCode {
                        let advance = ((try? FunctionRules.optionalAmount(draft.advance)) ?? nil) ?? 0
                        LabeledContent("Balance", value: MoiRules.money(max(0, agreed - advance), currency: currency))
                    }
                } header: { Text("Money") } footer: { Text("Add payments you make to Budget & spending as well, if you want them in the function total.") }
                Section("Notes") { TextField("Notes (optional)", text: $draft.notes, axis: .vertical).lineLimit(2...5) }
                if vendor != nil { Section { Button("Delete vendor", role: .destructive) { confirmingDelete = true } } }
            }
            .scrollContentBackground(.hidden).hearthGlowOff().hearthCanvas(AppTheme.canvas).tint(AppTheme.accent)
            .navigationTitle(vendor == nil ? "Add vendor" : "Edit vendor").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        do { try repository.saveVendor(draft, functionID: functionID, editing: vendor?.id); dismiss() }
                        catch { self.error = userFacingError(error) }
                    }.accessibilityIdentifier("vendor.editor.save")
                }
            }
            .confirmationDialog("Delete this vendor?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button("Delete vendor", role: .destructive) {
                    guard let vendor else { return }
                    do { try repository.deleteVendor(vendor.id); dismiss() } catch { self.error = userFacingError(error) }
                }
            }
            .saveError($error)
            #if DEBUG
            .modifier(UITestAppearance())
            #endif
        }
    }
}

/// The function day as a timeline: arrivals, muhurtham, lunch, return gifts.
struct FunctionDayPlanView: View {
    let functionID: UUID
    @Environment(LocalHouseholdRepository.self) private var repository
    @State private var adding = false
    @State private var editing: FunctionPlanItem?
    @State private var error: String?

    var body: some View {
        let function = repository.function(functionID)
        let steps = repository.functionPlanItems.filter { $0.functionID == functionID }
        List {
            if let minutes = function?.startMinutes {
                Section { } footer: { Text("Muhurtham at \(FunctionRules.timeLabel(minutes)).") }
            }
            if steps.isEmpty {
                Text("For example 5:30 priest arrives, 7:00 muhurtham, 12:00 lunch, 2:00 return gifts.")
                    .font(.subheadline).foregroundStyle(.secondary).listRowBackground(AppTheme.surface)
            }
            ForEach(steps) { step in
                HStack(alignment: .top, spacing: 12) {
                    Text(FunctionRules.timeLabel(step.minutes)).font(.subheadline.weight(.semibold)).monospacedDigit()
                        .frame(minWidth: 72, alignment: .leading)
                    Button { editing = step } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(step.title).strikethrough(step.isDone)
                            if let notes = step.notes { Text(notes).font(.caption).foregroundStyle(.secondary) }
                        }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    Button { run { try repository.togglePlanItem(step.id) } } label: {
                        Image(systemName: step.isDone ? "checkmark.circle.fill" : "circle").font(.title3)
                    }.buttonStyle(.plain).foregroundStyle(AppTheme.accent)
                        .accessibilityLabel(step.isDone ? "Mark not done" : "Mark done")
                }.frame(minHeight: 44).listRowBackground(AppTheme.surface)
                    .swipeActions { Button("Delete", role: .destructive) { run { try repository.deletePlanItem(step.id) } } }
                    .accessibilityIdentifier("dayPlan.\(step.title)")
            }
        }
        .scrollContentBackground(.hidden).hearthGlowOff().hearthCanvas(AppTheme.canvas).tint(AppTheme.accent)
        .navigationTitle("Day plan").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { adding = true } label: { Image(systemName: "plus") }
                    .accessibilityLabel("Add a step").accessibilityIdentifier("dayPlan.add")
            }
        }
        .sheet(isPresented: $adding) { PlanItemEditor(functionID: functionID) }
        .sheet(item: $editing) { PlanItemEditor(functionID: functionID, item: $0) }
        .saveError($error)
    }

    private func run(_ change: () throws -> Void) {
        do { try change() } catch { self.error = userFacingError(error) }
    }
}

struct PlanItemEditor: View {
    let functionID: UUID
    var item: FunctionPlanItem?
    @Environment(LocalHouseholdRepository.self) private var repository
    @Environment(\.dismiss) private var dismiss
    @State private var draft = PlanItemDraft()
    @State private var loaded = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                DatePicker("Time", selection: $draft.time, displayedComponents: .hourAndMinute).accessibilityIdentifier("dayPlan.editor.time")
                TextField("What happens, for example muhurtham", text: $draft.title).accessibilityIdentifier("dayPlan.editor.title")
                TextField("Note (optional)", text: $draft.notes, axis: .vertical).lineLimit(1...3)
            }
            .scrollContentBackground(.hidden).hearthGlowOff().hearthCanvas(AppTheme.canvas).tint(AppTheme.accent)
            .navigationTitle(item == nil ? "Add step" : "Edit step").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        do { try repository.savePlanItem(draft, functionID: functionID, editing: item?.id); dismiss() }
                        catch { self.error = userFacingError(error) }
                    }.accessibilityIdentifier("dayPlan.editor.save")
                }
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                if let item, let day = repository.function(functionID)?.day { draft = PlanItemDraft(item, day: day) }
            }
            .saveError($error)
            #if DEBUG
            .modifier(UITestAppearance())
            #endif
        }
    }
}
