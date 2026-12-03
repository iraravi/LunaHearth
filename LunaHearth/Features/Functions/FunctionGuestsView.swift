import SwiftUI

/// The guest list is the invitation tracker. Guests are added first ("To invite"), then marked
/// invited however the family did it — in person, by phone, or with a card sent from here — and
/// finally Coming or Not coming. Sealed replies from guests' Nam Illam update that on their own (ADR-054, ADR-055).
struct FunctionGuestsView: View {
    let functionID: UUID
    @Environment(LocalHouseholdRepository.self) private var repository
    @State private var search = ""
    @State private var filter: GuestStage?
    @State private var adding = false
    @State private var editing: FunctionGuest?
    @State private var error: String?
    @State private var personal: InvitationShare?
    @State private var personalGuest: UUID?
    @State private var pickingContacts = false
    @State private var asking: GuestRecord?

    var body: some View {
        let guests = repository.guestRecords(for: functionID)
        let people = Dictionary(uniqueKeysWithValues: repository.contactRecords.map { ($0.id, $0) })
        let summary = FunctionRules.guestSummary(guests)
        let shown = guests.filter { guest in
            (filter == nil || guest.stage == filter) && (people[guest.contactID].map { MoiRules.matches(search, person: $0) } ?? search.isEmpty)
        }.sorted { (people[$0.contactID]?.name ?? "").localizedStandardCompare(people[$1.contactID]?.name ?? "") == .orderedAscending }
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                summaryCard(summary)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) { addButtons }
                    VStack(spacing: 12) { addButtons }
                }
                filterChips(guests)
                if shown.isEmpty {
                    Text(emptyText(guests.isEmpty)).font(.subheadline).foregroundStyle(.secondary)
                        .accessibilityIdentifier("guests.empty")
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
        .background(ContactsPickerPresenter(isPresented: $pickingContacts) { people in
            run { try repository.addGuests(people, functionID: functionID) }
        })
        .confirmationDialog(asking.map { "How did you invite \(people[$0.contactID]?.name ?? "them")?" } ?? "",
                            isPresented: Binding(get: { asking != nil }, set: { if !$0 { asking = nil } }),
                            titleVisibility: .visible, presenting: asking) { guest in
            Button("In person") { run { try repository.markInvited(guest.id, how: .inPerson) } }
                .accessibilityIdentifier("guest.how.inPerson")
            Button("Phone call") { run { try repository.markInvited(guest.id, how: .call) } }
                .accessibilityIdentifier("guest.how.call")
            Button("Send a card…") { sendCard(guest.id) }
                .accessibilityIdentifier("guest.how.card")
        } message: { _ in
            Text("A card goes on WhatsApp, Messages or Mail. Guests with Nam Illam can reply from it, and their answer shows here on its own.")
        }
        .sheet(item: $personal) { share in
            ActivityView(items: share.items) { completed in
                try? FileManager.default.removeItem(at: share.folder)
                if completed, let id = personalGuest { run { try repository.markInvited(id, how: .card) } }
                personal = nil; personalGuest = nil
            }.presentationDetents([.medium, .large])
        }
        .task(id: repository.writeRevision) {
            guard !ProcessInfo.processInfo.arguments.contains("--ui-testing") else { return }
            await InvitationReplyInbox.collect(repository)
        }
        .saveError($error)
    }

    private func emptyText(_ noGuests: Bool) -> String {
        guard noGuests else { return search.isEmpty ? "No one here." : "No one matches." }
        return "Add everyone you plan to invite. Then tick them off as you invite them — in person, by phone, or by sending a card."
    }

    private func summaryCard(_ summary: GuestSummary) -> some View {
        let planned = repository.function(functionID)?.returnGiftsPlanned
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                stat("To invite", "\(summary.toInvite)", detail: summary.toInvite == 1 ? "family" : "families")
                stat("Invited", "\(summary.invited)", detail: "no answer yet")
                stat("Coming", "\(summary.confirmedPeople)", detail: "people")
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

    @ViewBuilder private var addButtons: some View {
        Button { adding = true } label: {
            Label("Add guest", systemImage: "person.badge.plus").font(.headline).frame(maxWidth: .infinity, minHeight: 44)
        }.hearthGlassButton(prominent: true).accessibilityIdentifier("guests.add")
        Button { pickingContacts = true } label: {
            Label("From Contacts", systemImage: "person.crop.circle.badge.plus").font(.headline).frame(maxWidth: .infinity, minHeight: 44)
        }.hearthGlassButton().accessibilityIdentifier("guests.fromContacts")
    }

    private func filterChips(_ guests: [GuestRecord]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip("All", count: guests.count, stage: nil)
                ForEach(GuestStage.allCases) { stage in chip(stage.label, count: guests.filter { $0.stage == stage }.count, stage: stage) }
            }
        }.accessibilityIdentifier("guests.filter")
    }

    private func chip(_ title: String, count: Int, stage: GuestStage?) -> some View {
        let selected = filter == stage
        return Button { filter = stage } label: {
            Text("\(title) \(count)").font(.subheadline.weight(selected ? .semibold : .regular))
                .padding(.horizontal, 14).frame(minHeight: 36)
                .background(selected ? AppTheme.accent.opacity(0.18) : AppTheme.secondarySurface, in: Capsule())
                .frame(minHeight: 44)
        }.buttonStyle(.plain).foregroundStyle(selected ? AppTheme.accent : AppTheme.ink)
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityIdentifier("guests.filter.\(stage?.rawValue ?? "all")")
    }

    private func row(_ guest: GuestRecord, person: ContactRecord?) -> some View {
        let name = person?.name ?? ""
        let model = repository.functionGuests.first { $0.id == guest.id }
        return HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Button { editing = model } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(name).font(.headline)
                        let detail = [person?.detail ?? "", "\(guest.headCount) \(guest.headCount == 1 ? "person" : "people")"].filter { !$0.isEmpty }
                        Text(detail.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
                    }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityIdentifier("guest.\(name)")
                if guest.stage == .toInvite {
                    Button { asking = guest } label: {
                        Label("Invite", systemImage: "envelope.open").font(.subheadline.weight(.semibold)).padding(.horizontal, 4).frame(minHeight: 44)
                    }.hearthGlassButton(prominent: true).disabled(personalGuest != nil)
                        .accessibilityLabel("Invite \(name)").accessibilityIdentifier("guest.inviteButton.\(name)")
                } else if let note = inviteNote(guest, replied: model?.repliedAt) {
                    Label(note.text, systemImage: note.symbol).font(.caption.weight(.medium)).foregroundStyle(AppTheme.accent)
                        .accessibilityIdentifier("guest.invite.\(name)")
                }
            }
            Menu {
                Button("Coming") { run { try repository.setGuestStatus(guest.id, .confirmed) } }
                Button("Not coming") { run { try repository.setGuestStatus(guest.id, .declined) } }
                if guest.stage != .toInvite {
                    Button("No answer yet") { run { try repository.setGuestStatus(guest.id, .invited) } }
                }
                Divider()
                if guest.stage == .toInvite {
                    Button("Invite…", systemImage: "envelope.open") { asking = guest }
                } else {
                    Button("Send a card", systemImage: "paperplane") { sendCard(guest.id) }
                    Button("Not invited yet", systemImage: "arrow.uturn.backward") { run { try repository.clearInvite(guest.id) } }
                }
            } label: {
                Text(guest.stage.label).font(.caption.weight(.semibold)).padding(.horizontal, 10).frame(minHeight: 32)
                    .background(guest.stage == .coming ? AppTheme.accent.opacity(0.18) : AppTheme.secondarySurface, in: Capsule())
                    .frame(minHeight: 44)
            }.accessibilityLabel("\(guest.stage.label). Change").accessibilityIdentifier("guest.status.\(name)")
            Button { run { try repository.setReturnGift(guest.id, given: !guest.returnGiftGiven) } } label: {
                Image(systemName: guest.returnGiftGiven ? "bag.fill" : "bag").frame(width: 32, height: 32)
            }.hearthIconButton()
                .accessibilityLabel(guest.returnGiftGiven ? "Return gift given" : "Return gift not given")
                .accessibilityIdentifier("guest.returnGift.\(name)")
        }.padding(.horizontal, 16).padding(.vertical, 10).frame(minHeight: 44)
    }

    private func run(_ change: () throws -> Void) {
        do { try change() } catch { self.error = userFacingError(error) }
    }

    private func inviteNote(_ guest: GuestRecord, replied: Date?) -> (text: String, symbol: String)? {
        if let replied { return ("Replied in Nam Illam · \(replied.formatted(date: .abbreviated, time: .omitted))", "checkmark.seal") }
        guard let sent = guest.invitedAt else { return nil }
        let how = guest.inviteMethod ?? .card
        return ("\(how.label) · \(sent.formatted(date: .abbreviated, time: .omitted))", how.symbol)
    }

    /// A card for this guest only. Its private code makes their reply match them exactly.
    private func sendCard(_ guestID: UUID) {
        personalGuest = guestID
        Task {
            do {
                try repository.prepareGuestInvitation(guestID)
                let draft = repository.invitationDraft(for: functionID)
                try repository.saveInvitation(draft, functionID: functionID)
                var flyer: Data?
                if let home = repository.household?.id { flyer = try? await FunctionInvitationFiles().flyer(home: home, function: functionID) }
                if draft.usesOwnFlyer && flyer == nil {
                    personalGuest = nil
                    error = "Choose your flyer first: open the function, tap Invitation card, and pick it."
                    return
                }
                guard let payload = repository.invitationPayload(for: functionID, draft: draft, flyer: flyer, guest: guestID) else {
                    throw HouseholdValidation.invalidReference
                }
                personal = try InvitationShare.make(payload, pictureOnly: false)
            } catch { personalGuest = nil; self.error = userFacingError(error) }
        }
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
