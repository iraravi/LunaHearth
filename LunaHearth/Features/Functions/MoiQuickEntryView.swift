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
    @AppStorage(MoiSettings.ruleKey) private var rule = GiveBackRule.same.rawValue
    @AppStorage(MoiSettings.extraKey) private var extra = 100
    @State private var draft: MoiEntryDraft
    @State private var showExtras: Bool
    @State private var lastSaved: String?
    @State private var savedCount = 0
    @State private var lastSavedID: UUID?
    @State private var size = CGSize.zero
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
    /// Side by side on an iPad, an open Duo or a phone turned sideways; one column otherwise.
    private var wide: Bool { FunctionLayout.isWide(width: size.width, accessibilityText: typeSize.isAccessibilitySize) }
    private var short: Bool { FunctionLayout.isShort(height: size.height) }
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
                Group {
                    if wide {
                        HStack(alignment: .top, spacing: 24) {
                            VStack(alignment: .leading, spacing: 16) {
                                runningTotal
                                personFields
                                personPanel
                                extras
                                deleteButton
                            }.frame(maxWidth: .infinity)
                            amountPad.frame(maxWidth: 440)
                        }
                    } else {
                        VStack(alignment: .leading, spacing: short ? 12 : 16) {
                            runningTotal
                            personFields
                            personPanel
                            amountPad
                            extras
                            deleteButton
                        }
                    }
                }.padding(short ? 16 : 20).frame(maxWidth: wide ? 1040 : 640).frame(maxWidth: .infinity)
            }
            .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
            .scrollDismissesKeyboard(.interactively)
            .hearthCanvas(AppTheme.canvas).tint(AppTheme.accent)
            .safeAreaInset(edge: .bottom) { saveBar }
            .navigationTitle(entry == nil ? (function?.hostedByUs == false ? "Gifts given" : "Gifts received") : "Edit gift")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(entry == nil && savedCount > 0 ? "Done" : "Cancel") { dismiss() }.accessibilityIdentifier("moi.entry.done")
                }
                ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Done") { focus = nil } }
            }
            .confirmationDialog("Delete this gift entry?", isPresented: $confirmingDelete, titleVisibility: .visible) {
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

    @ViewBuilder private var deleteButton: some View {
        if entry != nil {
            Button("Delete entry", role: .destructive) { confirmingDelete = true }
                .frame(maxWidth: .infinity, minHeight: 44).accessibilityIdentifier("moi.entry.delete")
        }
    }

    /// The person being written: earlier moi with them, a suggested amount when we are giving
    /// back, and a warning when they are already in this register.
    @ViewBuilder private var personPanel: some View {
        let people = repository.contactRecords
        let person = draft.contactID.flatMap { id in people.first { $0.id == id } }
            ?? MoiRules.exactPerson(name: draft.name, village: draft.village, people: people)
        if let person {
            let all = repository.moiEntryRecords
            let lookup = Dictionary(uniqueKeysWithValues: people.map { ($0.id, $0) })
            let repeats = MoiRules.duplicates(contactID: person.id, name: person.name, village: person.village,
                                              functionID: functionID, editing: entry?.id, entries: all, people: lookup)
            let names = Dictionary(uniqueKeysWithValues: repository.functions.map { ($0.id, $0.name) })
            let history = MoiRules.history(contactID: person.id, entries: all, excluding: functionID, functionNames: names)
            let owed = repository.moiLedger.first { $0.id == person.id }?.toGiveBack[draft.currency] ?? 0
            let suggested = MoiRules.suggestedReturn(owed, rule: GiveBackRule(rawValue: rule) ?? .same, extra: extra)
            if !repeats.isEmpty || !history.isEmpty || (function?.hostedByUs == false && suggested > 0) {
                VStack(alignment: .leading, spacing: 10) {
                    if !repeats.isEmpty {
                        Label("Already written here: " + repeats.map { $0.amount > 0 ? MoiRules.money($0.amount, currency: $0.currency) : ($0.gift.isEmpty ? "no amount" : $0.gift) }
                                .joined(separator: ", ") + ". Save again only if they gave twice.",
                              systemImage: "exclamationmark.triangle")
                            .font(.subheadline).foregroundStyle(AppTheme.clay)
                            .accessibilityIdentifier("moi.entry.duplicate")
                    }
                    if function?.hostedByUs == false, suggested > 0, entry == nil {
                        HStack(alignment: .firstTextBaseline) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("They gave you \(MoiRules.money(owed, currency: draft.currency)) not yet given back")
                                    .font(.subheadline)
                                Text("Suggested \(MoiRules.money(suggested, currency: draft.currency))").font(.headline).monospacedDigit()
                            }
                            Spacer(minLength: 8)
                            Button("Use") { draft.amount = MoiRules.plainAmount(suggested) }
                                .hearthGlassButton(prominent: true).accessibilityIdentifier("moi.entry.useSuggested")
                        }.accessibilityElement(children: .contain).accessibilityIdentifier("moi.entry.suggested")
                    }
                    if !history.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Earlier with \(person.name)").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                            ForEach(history.prefix(3)) { item in
                                HStack(spacing: 8) {
                                    Image(systemName: item.received ? "arrow.down.left" : "arrow.up.right")
                                        .foregroundStyle(AppTheme.accent).accessibilityHidden(true)
                                    Text("\(item.received ? "They gave" : "You gave") · \(item.functionName)").font(.subheadline).lineLimit(1)
                                    Spacer(minLength: 6)
                                    Text(item.amount > 0 ? MoiRules.money(item.amount, currency: item.currency) : item.gift)
                                        .font(.subheadline.weight(.semibold)).monospacedDigit()
                                }.accessibilityElement(children: .combine)
                            }
                            if history.count > 3 { Text("and \(history.count - 3) more").font(.caption).foregroundStyle(.secondary) }
                        }.accessibilityElement(children: .contain).accessibilityIdentifier("moi.entry.history")
                    }
                }.padding(14).frame(maxWidth: .infinity, alignment: .leading)
                    .background(AppTheme.secondarySurface, in: RoundedRectangle(cornerRadius: 14))
                    .accessibilityElement(children: .contain).accessibilityIdentifier("moi.entry.personPanel")
            }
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
                .font(.system(size: typeSize.isAccessibilitySize || short ? 40 : 52, weight: .semibold, design: .rounded)).monospacedDigit()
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
            }.font(.title2.weight(.semibold)).frame(maxWidth: .infinity, minHeight: short ? 46 : 56)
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
                HStack {
                    Label(lastSaved, systemImage: lastSavedID == nil ? "arrow.uturn.backward.circle" : "checkmark.circle.fill").font(.subheadline)
                        .frame(maxWidth: .infinity, alignment: .leading).accessibilityIdentifier("moi.entry.lastSaved")
                    if lastSavedID != nil {
                        Button("Undo", action: undo).font(.subheadline.weight(.semibold)).frame(minWidth: 44, minHeight: 44)
                            .accessibilityLabel("Undo last entry").accessibilityIdentifier("moi.entry.undo")
                    }
                }
            }
            Button(action: save) {
                Text(entry == nil ? "Save & next" : "Save").font(.headline).frame(maxWidth: .infinity, minHeight: 44)
            }.hearthGlassButton(prominent: true).accessibilityIdentifier(entry == nil ? "moi.entry.saveNext" : "moi.entry.save")
        }.padding(.horizontal, 20).padding(.vertical, short ? 8 : 12).frame(maxWidth: wide ? 1040 : 640).frame(maxWidth: .infinity)
            .background(AppTheme.canvas)
    }

    /// Takes back the entry just saved, for a wrong tap at a busy table.
    private func undo() {
        guard let id = lastSavedID else { return }
        do {
            try repository.deleteMoiEntry(id)
            lastSavedID = nil
            lastSaved = "Last entry removed"
        } catch { self.error = userFacingError(error) }
    }

    private func save() {
        do {
            let id = try repository.saveMoiEntry(draft, functionID: functionID, editing: entry?.id, addedBy: recorder)
            if entry != nil { dismiss(); return }
            lastSavedID = id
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
