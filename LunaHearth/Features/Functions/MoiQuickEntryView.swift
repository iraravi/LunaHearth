import SwiftUI

/// Fast moi entry for a busy function: name with suggestions, a big number pad,
/// one-tap customary amounts and "Save & next" that keeps the sheet open.
struct MoiQuickEntryView: View {
    let functionID: UUID
    var entry: MoiEntry?
    @Environment(LocalHouseholdRepository.self) private var repository
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @AppStorage(MoiSettings.recorderKey) private var recorder = ""
    @State private var draft: MoiEntryDraft
    @State private var showExtras: Bool
    @State private var lastSaved: String?
    @State private var savedCount = 0
    @State private var error: String?
    @State private var confirmingDelete = false
    @FocusState private var focus: Field?

    private enum Field: Hashable { case name, village, relation, gift, notes, phone, giftValue, joint }

    init(functionID: UUID, entry: MoiEntry? = nil) {
        self.functionID = functionID; self.entry = entry
        _draft = State(initialValue: MoiEntryDraft())
        _showExtras = State(initialValue: entry.map { $0.giftItem != nil || $0.notes != nil || $0.jointWith != nil || $0.needsCheck } ?? false)
    }

    private var function: FamilyFunction? { repository.function(functionID) }
    private var currency: String { draft.currency }
    /// Guests of this function without moi yet come first, then everyone else who matches.
    private var suggestions: [ContactRecord] {
        guard focus == .name, draft.contactID == nil else { return [] }
        let written = Set(repository.moiEntries.filter { $0.functionID == functionID }.compactMap(\.contactID))
        let guests = Set(repository.functionGuests.filter { $0.functionID == functionID }.map(\.contactID)).subtracting(written)
        let people = repository.contactRecords
        if draft.name.trimmingCharacters(in: .whitespaces).isEmpty {
            return Array(people.filter { guests.contains($0.id) }.sorted(by: MoiRules.byName).prefix(5))
        }
        let matches = MoiRules.suggestions(for: draft.name, people: people, limit: 8)
        return Array((matches.filter { guests.contains($0.id) } + matches.filter { !guests.contains($0.id) }).prefix(5))
    }
    /// Typing a name or village by hand forgets a person picked from the suggestions.
    private func typed(_ keyPath: WritableKeyPath<MoiEntryDraft, String>) -> Binding<String> {
        Binding(get: { draft[keyPath: keyPath] }, set: { draft[keyPath: keyPath] = $0; draft.contactID = nil })
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    runningTotal
                    personFields
                    amountPad
                    extras
                    if entry != nil {
                        Button("Delete entry", role: .destructive) { confirmingDelete = true }
                            .frame(maxWidth: .infinity, minHeight: 44).accessibilityIdentifier("moi.entry.delete")
                    }
                }.padding(20).frame(maxWidth: 640).frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(AppTheme.canvas).tint(AppTheme.accent)
            .safeAreaInset(edge: .bottom) { saveBar }
            .navigationTitle(entry == nil ? (function?.hostedByUs == false ? "Moi given" : "Moi received") : "Edit moi")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(entry == nil && savedCount > 0 ? "Done" : "Cancel") { dismiss() }.accessibilityIdentifier("moi.entry.done")
                }
                ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Done") { focus = nil } }
            }
            .confirmationDialog("Delete this moi entry?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button("Delete entry", role: .destructive) {
                    guard let entry else { return }
                    do { try repository.deleteMoiEntry(entry.id); dismiss() } catch { self.error = userFacingError(error) }
                }
            }
            .onAppear {
                if let entry, draft == MoiEntryDraft() {
                    draft = MoiEntryDraft(entry, person: repository.contact(entry.contactID))
                } else if entry == nil, draft == MoiEntryDraft(), let function {
                    draft.currency = function.currencyCode
                }
                if entry == nil { focus = .name }
            }
            .sensoryFeedback(.success, trigger: savedCount)
            .saveError($error)
            #if DEBUG
            .modifier(UITestAppearance())
            #endif
        }
    }

    private var runningTotal: some View {
        let summary = MoiRules.summary(repository.moiEntryRecords.filter { $0.functionID == functionID })
        return VStack(alignment: .leading, spacing: 4) {
            Text(function?.name ?? "").font(.subheadline.weight(.semibold))
            Text("\(summary.count) \(summary.count == 1 ? "entry" : "entries") · \(summary.totals.isEmpty ? MoiRules.money(0, currency: function?.currencyCode ?? currency) : MoiRules.moneyList(summary.totals))")
                .font(.subheadline).monospacedDigit().foregroundStyle(.secondary)
                .accessibilityIdentifier("moi.entry.runningTotal")
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private var personFields: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("Name (leave empty if not known)", text: typed(\.name))
                .font(.title3.weight(.semibold)).textInputAutocapitalization(.words).autocorrectionDisabled()
                .submitLabel(.next).focused($focus, equals: .name).onSubmit { focus = .village }
                .padding(14).background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 14))
                .accessibilityIdentifier("moi.entry.name")
            if !suggestions.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(suggestions) { person in
                            Button {
                                draft.name = person.name; draft.village = person.village; draft.relation = person.relation
                                draft.phone = person.phone; draft.contactID = person.id
                                focus = nil
                            } label: {
                                Text([person.name, person.village, person.phone].filter { !$0.isEmpty }.joined(separator: " · "))
                            }.hearthGlassButton().accessibilityIdentifier("moi.entry.suggestion.\(person.name)")
                        }
                    }
                }
            }
            HStack(spacing: 10) {
                TextField("Village or town", text: typed(\.village))
                    .textInputAutocapitalization(.words).submitLabel(.next)
                    .focused($focus, equals: .village).onSubmit { focus = .relation }
                    .accessibilityIdentifier("moi.entry.village")
                TextField("Relation", text: $draft.relation)
                    .textInputAutocapitalization(.words).submitLabel(.done)
                    .focused($focus, equals: .relation).onSubmit { focus = nil }
                    .accessibilityIdentifier("moi.entry.relation")
            }.padding(14).frame(minHeight: 44).background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 14))
        }
    }

    private var amountPad: some View {
        VStack(spacing: 12) {
            Text(draft.amount.isEmpty ? "0" : draft.amount)
                .font(.system(size: typeSize.isAccessibilitySize ? 40 : 52, weight: .semibold, design: .rounded)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.5)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .overlay(alignment: .leading) {
                    Menu {
                        Picker("Currency", selection: $draft.currency) { ForEach(ExpenseRules.currencies, id: \.self) { Text($0).tag($0) } }
                    } label: {
                        Label(currency, systemImage: "chevron.up.chevron.down").font(.headline).foregroundStyle(.secondary)
                    }.accessibilityLabel("Currency \(currency)").accessibilityIdentifier("moi.entry.currency")
                }
                .padding(.horizontal, 16).padding(.vertical, 8)
                .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 14))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Amount")
                .accessibilityValue(draft.amount.isEmpty ? "None" : "\(draft.amount) \(currency)")
                .accessibilityIdentifier("moi.entry.amount")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(MoiRules.quickAmounts(currency: currency), id: \.self) { value in
                        Button(MoiRules.money(value * 100, currency: currency)) { draft.amount = String(value) }
                            .hearthGlassButton().monospacedDigit()
                            .accessibilityIdentifier("moi.entry.quick.\(value)")
                    }
                }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                ForEach(1...9, id: \.self) { key($0) }
                padButton(".", label: "Decimal point", id: "decimal", key: .decimal)
                key(0)
                padButton("⌫", label: "Delete digit", id: "delete", key: .delete, symbol: "delete.left")
            }
        }
    }

    private func key(_ digit: Int) -> some View {
        padButton(String(digit), label: String(digit), id: String(digit), key: .digit(digit))
    }

    private func padButton(_ title: String, label: String, id: String, key: MoiKey, symbol: String? = nil) -> some View {
        Button { focus = nil; draft.amount = MoiRules.apply(key, to: draft.amount) } label: {
            Group {
                if let symbol { Image(systemName: symbol) } else { Text(title) }
            }.font(.title2.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 56)
                .background(AppTheme.secondarySurface, in: RoundedRectangle(cornerRadius: 14))
                .contentShape(RoundedRectangle(cornerRadius: 14))
        }.buttonStyle(.plain).accessibilityLabel(label).accessibilityIdentifier("moi.key.\(id)")
    }

    private var extras: some View {
        DisclosureGroup("Gift, phone or note", isExpanded: $showExtras) {
            VStack(alignment: .leading, spacing: 12) {
                TextField("Gift item, for example gold coin or saree", text: $draft.giftItem)
                    .focused($focus, equals: .gift).accessibilityIdentifier("moi.entry.gift")
                if !draft.giftItem.isEmpty {
                    TextField("Gift worth about (optional)", text: $draft.giftValue).keyboardType(.decimalPad)
                        .focused($focus, equals: .giftValue).accessibilityIdentifier("moi.entry.giftValue")
                }
                TextField("Given together with (optional)", text: $draft.jointWith)
                    .focused($focus, equals: .joint).accessibilityIdentifier("moi.entry.joint")
                TextField("Phone (optional)", text: $draft.phone).keyboardType(.phonePad)
                    .focused($focus, equals: .phone).accessibilityIdentifier("moi.entry.phone")
                TextField("Note (optional)", text: $draft.notes, axis: .vertical).lineLimit(1...3)
                    .focused($focus, equals: .notes).accessibilityIdentifier("moi.entry.note")
                Toggle("Check this later", isOn: $draft.needsCheck).accessibilityIdentifier("moi.entry.needsCheck")
                if function?.hostedByUs == true {
                    Toggle("Already given back", isOn: $draft.settled).accessibilityIdentifier("moi.entry.settled")
                } else {
                    Toggle("Add to this function's spending", isOn: $draft.addToExpenses).accessibilityIdentifier("moi.entry.expense")
                }
            }.padding(.top, 8)
        }.padding(14).background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 14))
            .accessibilityIdentifier("moi.entry.extras")
    }

    private var saveBar: some View {
        VStack(spacing: 8) {
            if let lastSaved {
                Label(lastSaved, systemImage: "checkmark.circle.fill").font(.subheadline)
                    .frame(maxWidth: .infinity, alignment: .leading).accessibilityIdentifier("moi.entry.lastSaved")
            }
            Button(action: save) {
                Text(entry == nil ? "Save & next" : "Save").font(.headline).frame(maxWidth: .infinity, minHeight: 44)
            }.hearthGlassButton(prominent: true).accessibilityIdentifier(entry == nil ? "moi.entry.saveNext" : "moi.entry.save")
        }.padding(.horizontal, 20).padding(.vertical, 12).frame(maxWidth: 640).frame(maxWidth: .infinity)
            .background(AppTheme.canvas)
    }

    private func save() {
        do {
            try repository.saveMoiEntry(draft, functionID: functionID, editing: entry?.id, addedBy: recorder)
            if entry != nil { dismiss(); return }
            let amount = (try? MoiRules.amountMinorUnits(draft.amount)) ?? 0
            let what = [amount > 0 ? MoiRules.money(amount, currency: currency) : nil, MoiRules.clean(draft.giftItem)].compactMap { $0 }
            let name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
            lastSaved = (["Saved \(name.isEmpty ? "unknown giver" : name)"] + (what.isEmpty ? [] : [what.joined(separator: " + ")])).joined(separator: " · ")
            savedCount += 1
            draft = MoiEntryDraft(currency: draft.currency, addToExpenses: draft.addToExpenses)
            showExtras = false
            focus = .name
        } catch {
            self.error = userFacingError(error)
        }
    }
}
