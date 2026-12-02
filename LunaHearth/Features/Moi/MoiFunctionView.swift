import SwiftUI

/// One function's moi list: totals, fast entry and an export the person triggers.
struct MoiFunctionView: View {
    let functionID: UUID
    @Environment(LocalHouseholdRepository.self) private var repository
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.dismiss) private var dismiss
    @State private var entering = false
    @State private var editingEntry: MoiEntry?
    @State private var editingFunction = false
    @State private var search = ""

    var body: some View {
        if let function = repository.moiFunctions.first(where: { $0.id == functionID }) {
            content(MoiFunctionRecord(function), model: function)
        } else {
            ContentUnavailableView("This function was removed", systemImage: "gift")
                .background(AppTheme.canvas)
                .onAppear { dismiss() }
        }
    }

    private func content(_ function: MoiFunctionRecord, model: MoiFunction) -> some View {
        let entries = repository.moiEntryRecords.filter { $0.functionID == function.id }
        let people = Dictionary(uniqueKeysWithValues: repository.moiPersonRecords.map { ($0.id, $0) })
        let summary = MoiRules.summary(entries)
        let numbered = Array(entries.enumerated())
        let shown = numbered.filter { _, entry in
            search.isEmpty || people[entry.personID].map { MoiRules.matches(search, person: $0) } == true
        }
        return ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header(function, summary: summary)
                Button { entering = true } label: {
                    Label(function.hostedByUs ? "Write moi received" : "Write moi given", systemImage: "square.and.pencil")
                        .font(.headline).frame(maxWidth: .infinity, minHeight: 44)
                }.hearthGlassButton(prominent: true).accessibilityIdentifier("moi.addEntry")
                VStack(alignment: .leading, spacing: 10) {
                    Text("Notebook").font(.headline).accessibilityAddTraits(.isHeader)
                    if entries.isEmpty {
                        Text(function.hostedByUs ? "Write each moi as it comes in. Entries are numbered in the order you write them."
                                                 : "Write what you gave so you remember it when they host.")
                            .font(.subheadline).foregroundStyle(.secondary)
                    } else if shown.isEmpty {
                        Text("No one by that name or village.").font(.subheadline).foregroundStyle(.secondary)
                    } else {
                        VStack(spacing: 0) {
                            ForEach(shown, id: \.element.id) { index, entry in
                                Button { editingEntry = repository.moiEntries.first { $0.id == entry.id } } label: {
                                    MoiEntryRow(number: index + 1, entry: entry, person: people[entry.personID])
                                }.buttonStyle(.plain).accessibilityIdentifier("moi.entry.\(people[entry.personID]?.name ?? "")")
                                if entry.id != shown.last?.element.id { Divider().padding(.leading, 16) }
                            }
                        }.background(AppTheme.surface, in: RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius))
                    }
                }
                if !function.notes.isEmpty {
                    Text(function.notes).font(.subheadline).foregroundStyle(.secondary)
                }
            }.padding(20).frame(maxWidth: 900).frame(maxWidth: .infinity)
        }
        .background(AppTheme.canvas).tint(AppTheme.accent)
        .navigationTitle(function.name).navigationBarTitleDisplayMode(.inline)
        .searchable(text: $search, prompt: "Find a name or village")
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                if let sheet = repository.moiExportSheet(for: function.id), !sheet.rows.isEmpty {
                    Menu {
                        ShareLink(item: MoiPDFExport(sheet: sheet), preview: SharePreview(sheet.title)) {
                            Label("Share as PDF", systemImage: "doc.richtext")
                        }.accessibilityIdentifier("moi.export.pdf")
                        ShareLink(item: MoiCSVExport(sheet: sheet), preview: SharePreview(sheet.title)) {
                            Label("Share as spreadsheet (CSV)", systemImage: "tablecells")
                        }.accessibilityIdentifier("moi.export.csv")
                    } label: {
                        Label("Export", systemImage: "square.and.arrow.up")
                    }.accessibilityIdentifier("moi.export")
                }
                Button("Edit function", systemImage: "pencil") { editingFunction = true }
                    .accessibilityIdentifier("moi.editFunction")
            }
        }
        .sheet(isPresented: $entering) { MoiQuickEntryView(functionID: function.id) }
        .sheet(item: $editingEntry) { MoiQuickEntryView(functionID: function.id, entry: $0) }
        .sheet(isPresented: $editingFunction) { MoiFunctionEditor(function: model) }
    }

    private func header(_ function: MoiFunctionRecord, summary: MoiFunctionSummary) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 14) {
                if !typeSize.isAccessibilitySize { FeatureIllustration(symbol: function.kind.symbol, size: 52) }
                VStack(alignment: .leading, spacing: 5) {
                    Text([function.kind.rawValue, function.kind.localName].compactMap { $0 }.joined(separator: " · "))
                        .font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                    Text([MoiRules.dayLabel(function.day), function.place].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.subheadline)
                    Text(function.hostedByUs ? "We hosted · moi received" : "We attended · moi given")
                        .font(.caption.weight(.semibold)).foregroundStyle(AppTheme.accent)
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(summary.totals.isEmpty ? MoiRules.money(0, currency: function.currency) : MoiRules.moneyList(summary.totals))
                    .font(.largeTitle.weight(.semibold)).monospacedDigit().contentTransition(.numericText())
                    .accessibilityIdentifier("moi.function.total")
                Text(summaryLine(summary)).font(.subheadline).foregroundStyle(.secondary)
                    .accessibilityIdentifier("moi.function.count")
            }
        }.padding(20).frame(maxWidth: .infinity, alignment: .leading)
            .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius))
    }

    private func summaryLine(_ summary: MoiFunctionSummary) -> String {
        var parts = ["\(summary.count) \(summary.count == 1 ? "entry" : "entries")"]
        if summary.gifts > 0 { parts.append("\(summary.gifts) \(summary.gifts == 1 ? "gift" : "gifts")") }
        return parts.joined(separator: " · ")
    }
}

struct MoiEntryRow: View {
    let number: Int
    let entry: MoiEntryRecord
    let person: MoiPersonRecord?
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(number)").font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(.secondary)
                .frame(minWidth: 28, alignment: .trailing)
            VStack(alignment: .leading, spacing: 4) {
                Text(person?.name ?? "").font(.headline)
                let place = [person?.village ?? "", person?.relation ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
                if !place.isEmpty { Text(place).font(.caption).foregroundStyle(.secondary) }
                if !entry.notes.isEmpty { Text(entry.notes).font(.caption).foregroundStyle(.secondary).lineLimit(2) }
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 4) {
                if entry.amount > 0 {
                    Text(MoiRules.money(entry.amount, currency: entry.currency)).font(.subheadline.weight(.semibold)).monospacedDigit()
                }
                if !entry.gift.isEmpty {
                    Label(entry.gift, systemImage: "gift").font(.caption).foregroundStyle(AppTheme.accent)
                }
            }.multilineTextAlignment(.trailing)
        }.padding(.horizontal, 16).padding(.vertical, 12).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle()).accessibilityElement(children: .combine)
    }
}

/// Add or edit a function. Deleting removes its entries; people with other history stay.
struct MoiFunctionEditor: View {
    var function: MoiFunction?
    var onSave: (UUID) -> Void = { _ in }
    @Environment(LocalHouseholdRepository.self) private var repository
    @Environment(\.dismiss) private var dismiss
    @State private var draft: MoiFunctionDraft
    @State private var error: String?
    @State private var confirmingDelete = false

    init(function: MoiFunction? = nil, onSave: @escaping (UUID) -> Void = { _ in }) {
        self.function = function; self.onSave = onSave
        _draft = State(initialValue: function.map(MoiFunctionDraft.init) ?? MoiFunctionDraft())
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Function") {
                    TextField("Name, for example Priya's wedding", text: $draft.name)
                        .textInputAutocapitalization(.words).accessibilityIdentifier("moi.function.name")
                    Picker("Type", selection: $draft.kind) {
                        ForEach(MoiFunctionKind.allCases) { kind in
                            Text([kind.rawValue, kind.localName].compactMap { $0 }.joined(separator: " · ")).tag(kind)
                        }
                    }.accessibilityIdentifier("moi.function.kind")
                    DatePicker("Date", selection: $draft.date, displayedComponents: .date).accessibilityIdentifier("moi.function.date")
                    TextField("Place (optional)", text: $draft.place).textInputAutocapitalization(.words)
                        .accessibilityIdentifier("moi.function.place")
                }
                Section {
                    Picker("Whose function", selection: $draft.hostedByUs) {
                        Text("We hosted").tag(true)
                        Text("We attended").tag(false)
                    }.pickerStyle(.segmented).accessibilityIdentifier("moi.function.hosted")
                    Picker("Currency", selection: $draft.currency) {
                        ForEach(ExpenseRules.currencies, id: \.self) { Text($0).tag($0) }
                    }.accessibilityIdentifier("moi.function.currency")
                } footer: {
                    Text(draft.hostedByUs ? "Moi written here counts as received." : "Moi written here counts as given.")
                }
                Section("Notes") {
                    TextField("Notes (optional)", text: $draft.notes, axis: .vertical).lineLimit(2...5)
                }
                if let function {
                    Section {
                        Button("Delete function", role: .destructive) { confirmingDelete = true }
                            .accessibilityIdentifier("moi.function.delete")
                    } footer: {
                        let count = repository.moiEntries.filter { $0.functionID == function.id }.count
                        Text("Deleting also removes its \(count) \(count == 1 ? "entry" : "entries").")
                    }
                }
            }
            .scrollContentBackground(.hidden).background(AppTheme.canvas).tint(AppTheme.accent)
            .navigationTitle(function == nil ? "Add function" : "Edit function").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        do { let id = try repository.saveMoiFunction(draft, editing: function?.id); dismiss(); onSave(id) }
                        catch { self.error = userFacingError(error) }
                    }.accessibilityIdentifier("moi.function.save")
                }
            }
            .confirmationDialog("Delete this function and all its moi entries?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button("Delete function", role: .destructive) {
                    guard let function else { return }
                    do { try repository.deleteMoiFunction(function.id); dismiss() }
                    catch { self.error = userFacingError(error) }
                }
            } message: { Text("This cannot be undone. Backups you already saved keep their copy.") }
            .saveError($error)
            #if DEBUG
            .modifier(UITestAppearance())
            #endif
        }
    }
}
