import SwiftUI

/// Everyone in the moi notebook: what we received, what we gave, what is still to give back.
struct MoiPeopleView: View {
    @Environment(LocalHouseholdRepository.self) private var repository
    @Environment(\.dynamicTypeSize) private var typeSize
    @AppStorage("functions.peopleSort") private var sortRaw = MoiPeopleSort.name.rawValue
    @State private var search = ""
    @State private var filter = MoiPeopleFilter.everyone
    @State private var width: CGFloat = 0

    private var filterPicker: some View {
        Picker("Show", selection: $filter) {
            ForEach(MoiPeopleFilter.allCases) { Text($0.label).tag($0) }
        }.accessibilityIdentifier("moi.people.filter")
    }

    private var sort: MoiPeopleSort { MoiPeopleSort(rawValue: sortRaw) ?? .name }
    private var wide: Bool { FunctionLayout.isWide(width: width, accessibilityText: typeSize.isAccessibilitySize) }

    var body: some View {
        let ledger = MoiRules.arrangePeople(repository.moiLedger.filter { MoiRules.matches(search, person: $0.person) },
                                            filter: filter, sort: sort)
        ScrollView {
            MoiLockGate {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 8) {
                    // Segments on roomy screens, a menu on small phones and with large text.
                    ViewThatFits(in: .horizontal) {
                        filterPicker.pickerStyle(.segmented).fixedSize()
                        HStack { filterPicker.pickerStyle(.menu); Spacer(minLength: 0) }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    Menu {
                        Picker("Sort", selection: $sortRaw) { ForEach(MoiPeopleSort.allCases) { Text($0.label).tag($0.rawValue) } }
                    } label: {
                        Label("Sort", systemImage: "arrow.up.arrow.down").labelStyle(.iconOnly).frame(width: 44, height: 44)
                    }.accessibilityLabel("Sort, \(sort.label)").accessibilityIdentifier("moi.people.sort")
                }
                if ledger.isEmpty {
                    Text(!search.isEmpty ? "No one by that name or village."
                         : filter == .toGiveBack ? "Nothing waiting to be given back."
                         : filter == .gaveMore ? "No one you gave more than they gave you."
                         : "People appear here after you write their gifts.")
                        .font(.subheadline).foregroundStyle(.secondary)
                } else if wide {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                        ForEach(ledger) { row in
                            NavigationLink { MoiPersonView(personID: row.id) } label: {
                                MoiPersonRow(row: row, showsNextFunction: true).frame(maxHeight: .infinity, alignment: .top)
                            }.buttonStyle(.plain)
                                .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius)).hearthGlow(0.5)
                                .accessibilityIdentifier("moi.person.\(row.person.name)")
                        }
                    }
                } else {
                    LazyVStack(spacing: 0) {
                        ForEach(ledger) { row in
                            NavigationLink { MoiPersonView(personID: row.id) } label: { MoiPersonRow(row: row, showsNextFunction: true) }
                                .buttonStyle(.plain).accessibilityIdentifier("moi.person.\(row.person.name)")
                            if row.id != ledger.last?.id { Divider().padding(.leading, 16) }
                        }
                    }.background(AppTheme.surface, in: RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius)).hearthGlow(0.5)
                }
                Text("To give back is what they gave you, less what you have given them and anything marked as given back. You decide what to give.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            }.padding(20).frame(maxWidth: wide ? 1100 : 900).frame(maxWidth: .infinity)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .hearthCanvas(AppTheme.canvas).tint(AppTheme.accent)
        .navigationTitle("People").navigationBarTitleDisplayMode(.inline)
        .searchable(text: $search, prompt: "Name, village or phone")
    }
}

struct MoiPersonView: View {
    let personID: UUID
    @Environment(LocalHouseholdRepository.self) private var repository
    @Environment(\.dismiss) private var dismiss
    @AppStorage(MoiSettings.ruleKey) private var rule = GiveBackRule.same.rawValue
    @AppStorage(MoiSettings.extraKey) private var extra = 100
    @State private var editing = false
    @State private var error: String?

    var body: some View {
        if let row = repository.moiLedger.first(where: { $0.id == personID }),
           let model = repository.contact(personID) {
            content(row, model: model)
        } else {
            ContentUnavailableView("This person was removed", systemImage: "person")
                .hearthCanvas(AppTheme.canvas)
                .onAppear { dismiss() }
        }
    }

    private func content(_ row: MoiLedgerRow, model: FunctionContact) -> some View {
        let functions = Dictionary(uniqueKeysWithValues: repository.functionRecords.map { ($0.id, $0) })
        let all = repository.moiEntryRecords
        let statuses = MoiRules.returnStatuses(all)
        let history = all.filter { $0.contactID == personID }
            .sorted { $0.day == $1.day ? $0.createdAt > $1.createdAt : $0.day > $1.day }
        return ScrollView {
            MoiLockGate {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(row.person.name).font(AppTheme.sectionTitle)
                    let place = [row.person.group == .person ? "" : row.person.group.label, row.person.detail].filter { !$0.isEmpty }.joined(separator: " · ")
                    if !place.isEmpty { Text(place).font(.subheadline).foregroundStyle(.secondary) }
                }
                giveBackCard(row)
                nextFunction(row)
                VStack(alignment: .leading, spacing: 10) {
                    Text("History").font(.headline).accessibilityAddTraits(.isHeader)
                    VStack(spacing: 0) {
                        ForEach(history) { entry in
                            NavigationLink { MoiRegisterView(functionID: entry.functionID) } label: {
                                HStack(alignment: .top, spacing: 12) {
                                    Image(systemName: entry.received ? "arrow.down.left" : "arrow.up.right")
                                        .foregroundStyle(AppTheme.accent).frame(width: 24).accessibilityHidden(true)
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(functions[entry.functionID]?.name ?? "").font(.subheadline.weight(.semibold))
                                        Text(([MoiRules.dayLabel(entry.day), entry.received ? "They gave" : "We gave"] + (entry.received ? [statuses[entry.id]?.label ?? ""] : []))
                                            .filter { !$0.isEmpty }.joined(separator: " · "))
                                            .font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer(minLength: 8)
                                    VStack(alignment: .trailing, spacing: 4) {
                                        if entry.amount > 0 { Text(MoiRules.money(entry.amount, currency: entry.currency)).font(.subheadline.weight(.semibold)).monospacedDigit() }
                                        if !entry.gift.isEmpty { Label(entry.gift, systemImage: "gift").font(.caption) }
                                    }.multilineTextAlignment(.trailing)
                                }.padding(16).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                    .contentShape(Rectangle()).accessibilityElement(children: .combine)
                            }.buttonStyle(.plain)
                                .contextMenu {
                                    if entry.received {
                                        Button(entry.settled ? "Mark not given back" : "Mark as given back", systemImage: "arrow.uturn.left") {
                                            do { try repository.setMoiSettled(entry.id, settled: !entry.settled) } catch { self.error = userFacingError(error) }
                                        }
                                    }
                                }
                            if entry.id != history.last?.id { Divider().padding(.leading, 52) }
                        }
                    }.background(AppTheme.surface, in: RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius)).hearthGlow(0.5)
                }
                if !row.person.notes.isEmpty { Text(row.person.notes).font(.subheadline).foregroundStyle(.secondary) }
                Text("Touch and hold a gift they gave to mark it as given back outside the app.").font(.caption).foregroundStyle(.secondary)
            }
            }.padding(20).frame(maxWidth: 900).frame(maxWidth: .infinity, alignment: .leading)
        }
        .hearthCanvas(AppTheme.canvas).tint(AppTheme.accent)
        .navigationTitle(row.person.name).navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Edit person", systemImage: "pencil") { editing = true }.accessibilityIdentifier("moi.person.edit")
            }
        }
        .sheet(isPresented: $editing) { MoiPersonEditor(person: model) }
        .saveError($error)
    }

    private func giveBackCard(_ row: MoiLedgerRow) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 14) {
                amount("Received", row.received, gifts: row.receivedGifts.count)
                amount("Given", row.given, gifts: row.givenGifts.count)
            }
            Divider()
            if row.owesReturn {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Still to give back").font(.subheadline.weight(.medium))
                    Text(row.toGiveBack.isEmpty ? "A gift" : MoiRules.moneyList(row.toGiveBack))
                        .font(.title.weight(.semibold)).monospacedDigit().accessibilityIdentifier("moi.person.toGiveBack")
                    if !row.toGiveBack.isEmpty, row.giftsToGiveBack > 0 {
                        Text("and \(row.giftsToGiveBack) \(row.giftsToGiveBack == 1 ? "gift" : "gifts")").font(.subheadline)
                    }
                    let chosen = GiveBackRule(rawValue: rule) ?? .same
                    if !row.toGiveBack.isEmpty {
                        Text("Suggested: \(MoiRules.moneyList(MoiRules.suggestedReturns(row.toGiveBack, rule: chosen, extra: extra)))")
                            .font(.subheadline.weight(.medium)).accessibilityIdentifier("moi.person.suggested")
                    }
                    Text("\(chosen.label). Change the rule in Gift settings; give whatever feels right.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            } else if !row.givenMore.isEmpty {
                Text("You have given \(MoiRules.moneyList(row.givenMore)) more than you received.").font(.subheadline)
            } else {
                Text("Nothing waiting to be given back.").font(.subheadline)
            }
        }.padding(20).frame(maxWidth: .infinity, alignment: .leading)
            .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius)).hearthGlow(0.5)
    }

    private func amount(_ title: String, _ totals: [String: Int], gifts: Int) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption.weight(.medium)).foregroundStyle(.secondary)
            Text(totals.isEmpty ? "—" : MoiRules.moneyList(totals)).font(.headline).monospacedDigit()
            if gifts > 0 { Text("\(gifts) \(gifts == 1 ? "gift" : "gifts")").font(.caption).foregroundStyle(.secondary) }
        }.frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
    }

    @ViewBuilder private func nextFunction(_ row: MoiLedgerRow) -> some View {
        if let day = row.person.nextFunctionDay {
            Label("\(row.person.nextFunctionName.isEmpty ? "Their next function" : row.person.nextFunctionName) · \(MoiRules.dayLabel(day))",
                  systemImage: "calendar")
                .font(.subheadline).padding(16).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius)).hearthGlow(0.5)
                .accessibilityIdentifier("moi.person.nextFunction")
        } else {
            Button("Add their next function", systemImage: "calendar.badge.plus") { editing = true }
                .hearthGlassButton().accessibilityIdentifier("moi.person.addNextFunction")
        }
    }
}

struct MoiPersonEditor: View {
    let person: FunctionContact
    @Environment(LocalHouseholdRepository.self) private var repository
    @Environment(\.dismiss) private var dismiss
    @State private var draft: ContactDraft
    @State private var error: String?

    init(person: FunctionContact) {
        self.person = person
        _draft = State(initialValue: ContactDraft(person))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Person") {
                    TextField("Name", text: $draft.name).textInputAutocapitalization(.words)
                        .accessibilityIdentifier("moi.personEditor.name")
                    TextField("Village or town", text: $draft.village).textInputAutocapitalization(.words)
                        .accessibilityIdentifier("moi.personEditor.village")
                    TextField("Relation", text: $draft.relation).textInputAutocapitalization(.words)
                        .accessibilityIdentifier("moi.personEditor.relation")
                    TextField("Phone", text: $draft.phone).keyboardType(.phonePad)
                        .accessibilityIdentifier("moi.personEditor.phone")
                    Picker("This is", selection: $draft.group) { ForEach(ContactGroup.allCases) { Text($0.label).tag($0) } }
                        .pickerStyle(.segmented)
                }
                Section {
                    Toggle("Their next function is known", isOn: $draft.hasNextFunction)
                        .accessibilityIdentifier("moi.personEditor.hasNext")
                    if draft.hasNextFunction {
                        TextField("Function, for example son's wedding", text: $draft.nextFunctionName)
                            .accessibilityIdentifier("moi.personEditor.nextName")
                        DatePicker("Date", selection: $draft.nextFunctionDate, displayedComponents: .date)
                    }
                } footer: { Text("Shown in Coming up so you remember what to give back.") }
                Section("Notes") {
                    TextField("Notes (optional)", text: $draft.notes, axis: .vertical).lineLimit(2...5)
                }
            }
            .scrollContentBackground(.hidden).hearthCanvas(AppTheme.canvas).tint(AppTheme.accent)
            .navigationTitle("Edit person").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        do { try repository.saveContact(draft, editing: person.id); dismiss() }
                        catch { self.error = userFacingError(error) }
                    }.accessibilityIdentifier("moi.personEditor.save")
                }
            }
            .saveError($error)
            #if DEBUG
            .modifier(UITestAppearance())
            #endif
        }
    }
}

struct MoiPersonRow: View {
    let row: MoiLedgerRow
    let showsNextFunction: Bool
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(row.person.name).font(.headline)
                let place = row.person.detail
                if !place.isEmpty { Text(place).font(.caption).foregroundStyle(.secondary) }
                if showsNextFunction, let day = row.person.nextFunctionDay {
                    Label([row.person.nextFunctionName.isEmpty ? "Their function" : row.person.nextFunctionName, MoiRules.dayLabel(day)].joined(separator: " · "),
                          systemImage: "calendar")
                        .font(.caption)
                }
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 4) {
                if row.owesReturn {
                    Text(row.toGiveBack.isEmpty ? "Gift" : MoiRules.moneyList(row.toGiveBack)).font(.subheadline.weight(.semibold)).monospacedDigit()
                    Text("to give back").font(.caption).foregroundStyle(AppTheme.accent)
                } else if !row.givenMore.isEmpty {
                    Text("Gave \(MoiRules.moneyList(row.givenMore)) more").font(.caption).foregroundStyle(.secondary)
                } else {
                    Text("Even").font(.caption).foregroundStyle(.secondary)
                }
            }.multilineTextAlignment(.trailing)
        }.padding(16).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle()).accessibilityElement(children: .combine)
    }
}
