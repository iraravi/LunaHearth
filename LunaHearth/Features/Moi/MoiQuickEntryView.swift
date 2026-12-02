import SwiftUI

/// Fast moi entry for a busy function: name with suggestions, a big number pad,
/// one-tap customary amounts and "Save & next" that keeps the sheet open.
struct MoiQuickEntryView: View {
    let functionID: UUID
    var entry: MoiEntry?
    @Environment(LocalHouseholdRepository.self) private var repository
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var draft: MoiEntryDraft
    @State private var showExtras: Bool
    @State private var lastSaved: String?
    @State private var savedCount = 0
    @State private var error: String?
    @State private var confirmingDelete = false
    @FocusState private var focus: Field?

    private enum Field: Hashable { case name, village, relation, gift, notes }

    init(functionID: UUID, entry: MoiEntry? = nil) {
        self.functionID = functionID; self.entry = entry
        _draft = State(initialValue: MoiEntryDraft())
        _showExtras = State(initialValue: entry.map { $0.giftItem != nil || $0.notes != nil } ?? false)
    }

    private var function: MoiFunction? { repository.moiFunctions.first { $0.id == functionID } }
    private var currency: String { function?.currencyCode ?? ExpenseRules.defaultCurrency }
    private var suggestions: [MoiPersonRecord] {
        guard focus == .name else { return [] }
        return MoiRules.suggestions(for: draft.name, people: repository.moiPersonRecords).filter {
            MoiRules.personKey(name: $0.name, village: $0.village) != MoiRules.personKey(name: draft.name, village: draft.village)
        }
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
                    draft = MoiEntryDraft(entry, person: repository.moiPeople.first { $0.id == entry.personID })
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
            Text("\(summary.count) \(summary.count == 1 ? "entry" : "entries") · \(summary.totals.isEmpty ? MoiRules.money(0, currency: currency) : MoiRules.moneyList(summary.totals))")
                .font(.subheadline).monospacedDigit().foregroundStyle(.secondary)
                .accessibilityIdentifier("moi.entry.runningTotal")
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private var personFields: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("Name", text: $draft.name)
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
                                focus = nil
                            } label: {
                                Text([person.name, person.village].filter { !$0.isEmpty }.joined(separator: " · "))
                            }.hearthGlassButton().accessibilityIdentifier("moi.entry.suggestion.\(person.name)")
                        }
                    }
                }
            }
            HStack(spacing: 10) {
                TextField("Village or town", text: $draft.village)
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
                .overlay(alignment: .leading) { Text(currency).font(.headline).foregroundStyle(.secondary) }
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
        DisclosureGroup("Gift or note", isExpanded: $showExtras) {
            VStack(spacing: 10) {
                TextField("Gift item, for example silver lamp", text: $draft.giftItem)
                    .focused($focus, equals: .gift).accessibilityIdentifier("moi.entry.gift")
                TextField("Note (optional)", text: $draft.notes, axis: .vertical).lineLimit(1...3)
                    .focused($focus, equals: .notes).accessibilityIdentifier("moi.entry.note")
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
            try repository.saveMoiEntry(draft, functionID: functionID, editing: entry?.id)
            if entry != nil { dismiss(); return }
            let amount = (try? MoiRules.amountMinorUnits(draft.amount)) ?? 0
            let what = [amount > 0 ? MoiRules.money(amount, currency: currency) : nil, MoiRules.clean(draft.giftItem)].compactMap { $0 }
            lastSaved = "Saved \(draft.name.trimmingCharacters(in: .whitespacesAndNewlines)) · \(what.joined(separator: " + "))"
            savedCount += 1
            draft = MoiEntryDraft()
            showExtras = false
            focus = .name
        } catch {
            self.error = userFacingError(error)
        }
    }
}
