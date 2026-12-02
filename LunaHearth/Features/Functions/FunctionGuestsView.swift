import SwiftUI

/// The guest list, typed by hand: who is invited, who is coming, how many, and who got a
/// return gift (thamboolam bag). No messages are sent from here.
struct FunctionGuestsView: View {
    let functionID: UUID
    @Environment(LocalHouseholdRepository.self) private var repository
    @State private var search = ""
    @State private var filter: GuestStatus?
    @State private var adding = false
    @State private var editing: FunctionGuest?
    @State private var error: String?

    var body: some View {
        let guests = repository.guestRecords(for: functionID)
        let people = Dictionary(uniqueKeysWithValues: repository.contactRecords.map { ($0.id, $0) })
        let summary = FunctionRules.guestSummary(guests)
        let shown = guests.filter { guest in
            (filter == nil || guest.status == filter) && (people[guest.contactID].map { MoiRules.matches(search, person: $0) } ?? search.isEmpty)
        }.sorted { (people[$0.contactID]?.name ?? "").localizedStandardCompare(people[$1.contactID]?.name ?? "") == .orderedAscending }
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                summaryCard(summary)
                Button { adding = true } label: {
                    Label("Add guest", systemImage: "person.badge.plus").font(.headline).frame(maxWidth: .infinity, minHeight: 44)
                }.hearthGlassButton(prominent: true).accessibilityIdentifier("guests.add")
                Picker("Show", selection: $filter) {
                    Text("All").tag(GuestStatus?.none)
                    ForEach(GuestStatus.allCases) { Text($0.label).tag(GuestStatus?.some($0)) }
                }.pickerStyle(.segmented).accessibilityIdentifier("guests.filter")
                if shown.isEmpty {
                    Text(guests.isEmpty ? "Add the families and people you invite. Moi givers can be picked from this list." : "No one matches.")
                        .font(.subheadline).foregroundStyle(.secondary)
                } else {
                    VStack(spacing: 0) {
                        ForEach(shown) { guest in
                            row(guest, person: people[guest.contactID])
                            if guest.id != shown.last?.id { Divider().padding(.leading, 16) }
                        }
                    }.background(AppTheme.surface, in: RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius))
                }
            }.padding(20).frame(maxWidth: 900).frame(maxWidth: .infinity)
        }
        .background(AppTheme.canvas).tint(AppTheme.accent)
        .navigationTitle("Guests").navigationBarTitleDisplayMode(.inline)
        .searchable(text: $search, prompt: "Name, village or phone")
        .sheet(isPresented: $adding) { GuestEditor(functionID: functionID) }
        .sheet(item: $editing) { GuestEditor(functionID: functionID, guest: $0) }
        .saveError($error)
    }

    private func summaryCard(_ summary: GuestSummary) -> some View {
        let planned = repository.function(functionID)?.returnGiftsPlanned
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                stat("Expected", "\(summary.expectedPeople)", detail: "people")
                stat("Coming", "\(summary.confirmedPeople)", detail: "\(summary.confirmed) confirmed")
                stat("Not coming", "\(summary.declined)", detail: "families")
            }
            Divider()
            Label(planned.map { "Return gifts: \(summary.returnGiftsGiven) given of \($0) planned" } ?? "Return gifts given: \(summary.returnGiftsGiven)",
                  systemImage: "bag").font(.subheadline).accessibilityIdentifier("guests.returnGifts")
        }.functionCard().accessibilityElement(children: .contain).accessibilityIdentifier("guests.summary")
    }

    private func stat(_ title: String, _ value: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption.weight(.medium)).foregroundStyle(.secondary)
            Text(value).font(.title2.weight(.semibold)).monospacedDigit()
            Text(detail).font(.caption).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
    }

    private func row(_ guest: GuestRecord, person: ContactRecord?) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Button { editing = repository.functionGuests.first { $0.id == guest.id } } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(person?.name ?? "").font(.headline)
                    let detail = [person?.detail ?? "", "\(guest.headCount) \(guest.headCount == 1 ? "person" : "people")"].filter { !$0.isEmpty }
                    Text(detail.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityIdentifier("guest.\(person?.name ?? "")")
            Menu {
                ForEach(GuestStatus.allCases) { status in
                    Button(status.label) { run { try repository.setGuestStatus(guest.id, status) } }
                }
            } label: {
                Text(guest.status.label).font(.caption.weight(.semibold)).padding(.horizontal, 10).frame(minHeight: 32)
                    .background(AppTheme.secondarySurface, in: Capsule())
            }.accessibilityLabel("Status \(guest.status.label)").accessibilityIdentifier("guest.status.\(person?.name ?? "")")
            Button { run { try repository.setReturnGift(guest.id, given: !guest.returnGiftGiven) } } label: {
                Image(systemName: guest.returnGiftGiven ? "bag.fill" : "bag").frame(width: 32, height: 32)
            }.hearthIconButton()
                .accessibilityLabel(guest.returnGiftGiven ? "Return gift given" : "Return gift not given")
                .accessibilityIdentifier("guest.returnGift.\(person?.name ?? "")")
        }.padding(.horizontal, 16).padding(.vertical, 10).frame(minHeight: 44)
    }

    private func run(_ change: () throws -> Void) {
        do { try change() } catch { self.error = userFacingError(error) }
    }
}

struct GuestEditor: View {
    let functionID: UUID
    var guest: FunctionGuest?
    @Environment(LocalHouseholdRepository.self) private var repository
    @Environment(\.dismiss) private var dismiss
    @State private var draft = GuestDraft()
    @State private var loaded = false
    @State private var error: String?
    @State private var confirmingDelete = false

    private var suggestions: [ContactRecord] {
        guard guest == nil, draft.contactID == nil else { return [] }
        let invited = Set(repository.functionGuests.filter { $0.functionID == functionID }.map(\.contactID))
        return MoiRules.suggestions(for: draft.name, people: repository.contactRecords).filter { !invited.contains($0.id) }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if let id = draft.contactID, let person = repository.contact(id) {
                        LabeledContent("Guest", value: [person.name, person.village ?? ""].filter { !$0.isEmpty }.joined(separator: " · "))
                        if guest == nil { Button("Choose someone else") { draft.contactID = nil } }
                    } else {
                        TextField("Name, for example Ravi & family", text: $draft.name).textInputAutocapitalization(.words)
                            .accessibilityIdentifier("guest.editor.name")
                        ForEach(suggestions) { person in
                            Button { draft.contactID = person.id } label: {
                                VStack(alignment: .leading) {
                                    Text(person.name)
                                    if !person.detail.isEmpty { Text(person.detail).font(.caption).foregroundStyle(.secondary) }
                                }
                            }.accessibilityIdentifier("guest.editor.suggestion.\(person.name)")
                        }
                        TextField("Village or town", text: $draft.village).textInputAutocapitalization(.words)
                            .accessibilityIdentifier("guest.editor.village")
                        TextField("Phone (optional)", text: $draft.phone).keyboardType(.phonePad)
                            .accessibilityIdentifier("guest.editor.phone")
                        Picker("Invited as", selection: $draft.group) {
                            ForEach(ContactGroup.allCases) { Text($0.label).tag($0) }
                        }.pickerStyle(.segmented)
                    }
                } header: { Text("Who") }
                Section {
                    Picker("Status", selection: $draft.status) {
                        ForEach(GuestStatus.allCases) { Text($0.label).tag($0) }
                    }.accessibilityIdentifier("guest.editor.status")
                    Stepper("\(draft.headCount) \(draft.headCount == 1 ? "person" : "people") coming", value: $draft.headCount, in: 1...999)
                        .accessibilityIdentifier("guest.editor.count")
                    Toggle("Return gift given", isOn: $draft.returnGiftGiven).accessibilityIdentifier("guest.editor.returnGift")
                    TextField("Note (optional)", text: $draft.notes, axis: .vertical).lineLimit(1...3)
                }
                if guest != nil {
                    Section { Button("Remove from guest list", role: .destructive) { confirmingDelete = true } }
                }
            }
            .scrollContentBackground(.hidden).background(AppTheme.canvas).tint(AppTheme.accent)
            .navigationTitle(guest == nil ? "Add guest" : "Edit guest").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        do { try repository.saveGuest(draft, functionID: functionID, editing: guest?.id); dismiss() }
                        catch { self.error = userFacingError(error) }
                    }.accessibilityIdentifier("guest.editor.save")
                }
            }
            .confirmationDialog("Remove this guest?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button("Remove", role: .destructive) {
                    guard let guest else { return }
                    do { try repository.deleteGuest(guest.id); dismiss() } catch { self.error = userFacingError(error) }
                }
            } message: { Text("Their moi entries stay.") }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                if let guest { draft = GuestDraft(guest, person: repository.contact(guest.contactID)) }
            }
            .saveError($error)
            #if DEBUG
            .modifier(UITestAppearance())
            #endif
        }
    }
}
