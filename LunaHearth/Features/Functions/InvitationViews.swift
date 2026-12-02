import PhotosUI
import SwiftUI
import UIKit

/// Design the invitation and send it. Nothing is uploaded: the card, a calendar file and a private
/// Nam Illam file go only inside the message the family sends (ADR-053).
struct InvitationDesignerView: View {
    let functionID: UUID
    @Environment(LocalHouseholdRepository.self) private var repository
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var draft = InvitationDraft()
    @State private var loaded = false
    @State private var flyer: Data?
    @State private var photoItem: PhotosPickerItem?
    @State private var working = false
    @State private var error: String?
    @State private var sending: InvitationShare?
    @State private var width: CGFloat = 0
    @State private var recipients: [GuestDraft] = []
    @State private var pickedGuests: Set<UUID> = []
    @State private var pickingContacts = false
    @State private var pickingGuests = false
    @State private var lastSent: String?
    private let files = FunctionInvitationFiles()

    private var wide: Bool { FunctionLayout.isWide(width: width, accessibilityText: typeSize.isAccessibilitySize) }
    private var payload: InvitationPayload? { repository.invitationPayload(for: functionID, draft: draft, flyer: flyer) }

    var body: some View {
        NavigationStack {
            Group {
                if wide {
                    HStack(alignment: .top, spacing: 0) {
                        ScrollView { preview.padding(24) }.frame(maxWidth: .infinity)
                        form.frame(width: min(460, width * 0.5))
                    }
                } else {
                    form
                }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .background(AppTheme.canvas)
            .navigationTitle("Invitation").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { saveChoices(); dismiss() } }
            }
            .task { await load() }
            .onChange(of: photoItem) { _, item in if let item { choose(item) } }
            .background(ContactsPickerPresenter(isPresented: $pickingContacts) { add($0) })
            .sheet(isPresented: $pickingGuests) { GuestPickerSheet(functionID: functionID, selection: $pickedGuests) }
            .sheet(item: $sending) { share in
                ActivityView(items: share.items) { completed in finish(share, completed: completed) }.presentationDetents([.medium, .large])
            }
            .alert("Couldn’t make the invitation", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK", role: .cancel) {}
            } message: { Text(error ?? "") }
        }
    }

    private var form: some View {
        Form {
            if !wide { Section { preview.frame(maxWidth: .infinity) }.listRowBackground(Color.clear) }
            Section {
                Picker("Card", selection: $draft.usesOwnFlyer) {
                    Text("Our design").tag(false)
                    Text("Your own flyer").tag(true)
                }.pickerStyle(.segmented).accessibilityIdentifier("invite.source")
                if draft.usesOwnFlyer || draft.style == .photo {
                    let title = flyer == nil ? (draft.usesOwnFlyer ? "Choose your flyer" : "Choose a photo")
                        : (draft.usesOwnFlyer ? "Change flyer" : "Change photo")
                    PhotosPicker(selection: $photoItem, matching: .images) {
                        Label(title, systemImage: "photo.on.rectangle").frame(minHeight: 44)
                    }.accessibilityIdentifier("invite.photo")
                }
            } footer: {
                Text(draft.usesOwnFlyer ? "Use a card you already have, from a printer or a designer. It is sent as it is."
                     : "Designs are drawn on this iPhone. Pick a style and colours.")
            }
            if !draft.usesOwnFlyer { designSection }
            sectionsSection
            recipientsSection
            Section {
                Toggle("Guests reply in Nam Illam", isOn: $draft.repliesInApp).accessibilityIdentifier("invite.repliesInApp")
            } footer: {
                Text(draft.repliesInApp
                     ? "A guest with Nam Illam taps Coming or Can't come, and your guest list updates on its own. The reply is sealed on their iPhone and passes through iCloud as a locked box only this household can open. It's deleted once collected."
                     : "Guests reply on WhatsApp or by message, and you mark them in Guests.")
            }
            Section {
                TextField("Reply number, for example +91 98400 12345", text: $draft.replyPhone)
                    .keyboardType(.phonePad).textContentType(.telephoneNumber).accessibilityIdentifier("invite.phone")
                Toggle("Add a line about Nam Illam", isOn: $draft.showsAppNote).accessibilityIdentifier("invite.appNote")
            } header: { Text("WhatsApp replies") } footer: {
                Text("For guests without Nam Illam. They reply to this number on WhatsApp or by message. Leave it empty to keep your number off the card.")
            }
            Section {
                Button { send(pictureOnly: false) } label: {
                    Label("Send invitation", systemImage: "paperplane").font(.headline).frame(maxWidth: .infinity, minHeight: 44)
                }.hearthGlassButton(prominent: true).listRowBackground(Color.clear).listRowInsets(EdgeInsets())
                    .disabled(working).accessibilityIdentifier("invite.send")
                Button { send(pictureOnly: true) } label: {
                    Label("Send the card picture only", systemImage: "photo").frame(maxWidth: .infinity, minHeight: 44)
                }.listRowBackground(Color.clear).disabled(working).accessibilityIdentifier("invite.sendPicture")
            } footer: {
                Text("Choose WhatsApp, Mail or Messages. The message carries the card, a calendar entry and a Nam Illam file that saves the date in one tap. The invitation itself is never uploaded or posted anywhere.")
                    .accessibilityIdentifier("invite.privacy")
            }
        }
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .disabled(!loaded)
    }

    private var designSection: some View {
        Section("Design") {
            Picker("Style", selection: $draft.style) {
                ForEach(InviteStyle.allCases) { Text($0.label).tag($0) }
            }.accessibilityIdentifier("invite.style")
            HStack(spacing: 14) {
                ForEach(InvitePalette.allCases) { palette in
                    let colors = InvitationColors(palette)
                    Button { draft.palette = palette } label: {
                        Circle().fill(colors.background).overlay(Circle().inset(by: 9).fill(colors.ink))
                            .overlay(Circle().stroke(draft.palette == palette ? AppTheme.accent : .clear, lineWidth: 3).padding(-4))
                            .frame(width: 34, height: 34).frame(minWidth: 44, minHeight: 44)
                    }.buttonStyle(.plain)
                        .accessibilityLabel(palette.label)
                        .accessibilityAddTraits(draft.palette == palette ? .isSelected : [])
                        .accessibilityIdentifier("invite.palette.\(palette.rawValue)")
                }
            }
            Picker("Language", selection: $draft.language) {
                ForEach(InviteLanguage.allCases) { Text($0.label).tag($0) }
            }.pickerStyle(.segmented).accessibilityIdentifier("invite.language")
            TextField("Heading (optional)", text: $draft.headline).accessibilityIdentifier("invite.headline")
            TextField("Message (optional)", text: $draft.message, axis: .vertical).lineLimit(2...5)
                .accessibilityIdentifier("invite.message")
        }
    }

    private var sectionsSection: some View {
        let guests = repository.functionGuests.filter { $0.functionID == functionID && $0.statusRawValue != GuestStatus.declined.rawValue }.count
        let menu = repository.functionMeals.filter { $0.functionID == functionID }.count
        let gifts = repository.wishes(for: functionID).count
        let steps = repository.functionPlanItems.filter { $0.functionID == functionID }.count
        return Section {
            toggle(.menu, count: menu, empty: "Add dishes in Menu first")
            toggle(.gifts, count: gifts, empty: "Add gifts to the wish list first")
            NavigationLink { FunctionWishListView(functionID: functionID) } label: {
                Label("Gift wish list", systemImage: "gift")
            }.accessibilityIdentifier("invite.editWishes")
            toggle(.dayPlan, count: steps, empty: "Add steps in Day plan first")
            toggle(.guests, count: guests, empty: "Add guests first")
            if draft.sections.contains(.guests) {
                Label("Everyone you send this to will see these names.", systemImage: "eye")
                    .font(.footnote).foregroundStyle(AppTheme.clay)
            }
        } header: { Text("Show on the invitation") } footer: {
            Text("Everything here is off unless you turn it on. Moi, spending and phone numbers are never included.")
        }
    }

    private var recipientsSection: some View {
        let guestNames = repository.functionGuests.filter { pickedGuests.contains($0.id) }.compactMap { repository.contact($0.contactID)?.name }
        let count = recipients.count + pickedGuests.count
        return Section {
            ForEach(Array(recipients.enumerated()), id: \.offset) { index, person in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(person.name)
                        if !person.phone.isEmpty { Text(person.phone).font(.caption).foregroundStyle(.secondary) }
                    }
                    Spacer()
                    Button("Remove", systemImage: "minus.circle") { recipients.remove(at: index) }.labelStyle(.iconOnly)
                        .foregroundStyle(.secondary)
                }.accessibilityIdentifier("invite.recipient.\(person.name)")
            }
            if !guestNames.isEmpty {
                Label(guestNames.sorted().joined(separator: ", "), systemImage: "person.3").font(.subheadline)
                    .accessibilityIdentifier("invite.recipient.guests")
            }
            Button { pickingContacts = true } label: { Label("Choose from Contacts", systemImage: "person.crop.circle.badge.plus") }
                .frame(minHeight: 44).accessibilityIdentifier("invite.fromContacts")
            Button { pickingGuests = true } label: { Label("Choose from guest list", systemImage: "person.3") }
                .frame(minHeight: 44).accessibilityIdentifier("invite.fromGuests")
            if let lastSent { Label(lastSent, systemImage: "checkmark.circle.fill").font(.footnote).foregroundStyle(AppTheme.accent).accessibilityIdentifier("invite.lastSent") }
        } header: { Text(count == 0 ? "Sending to" : "Sending to \(count)") } footer: {
            Text("When you send, they're added to Guests as Invited, so you never type them twice. Skip this when sending to a WhatsApp group. Only the contacts you tap are read.")
        }
    }

    private func add(_ people: [GuestDraft]) {
        let known = Set(recipients.map { MoiRules.fold($0.name) + "|" + FunctionRules.digits($0.phone) })
        recipients += people.filter { !known.contains(MoiRules.fold($0.name) + "|" + FunctionRules.digits($0.phone)) }
    }

    private func toggle(_ section: InviteSection, count: Int, empty: String) -> some View {
        Toggle(isOn: Binding(get: { draft.sections.contains(section) },
                             set: { on in if on { draft.sections.insert(section) } else { draft.sections.remove(section) } })) {
            VStack(alignment: .leading, spacing: 2) {
                Text(section.label)
                Text(count == 0 ? empty : "\(count) on the list").font(.caption).foregroundStyle(.secondary)
            }
        }.disabled(count == 0 && !draft.sections.contains(section))
            .accessibilityIdentifier("invite.section.\(section.rawValue)")
    }

    @ViewBuilder private var preview: some View {
        if let payload {
            VStack(spacing: 16) {
                InvitationPreview(payload: payload)
                if InvitationDetailsCardView.hasDetails(payload) {
                    InvitationDetailsCardView(payload: payload).scaledToFitWidth(InvitationCardView.size.width)
                        .accessibilityIdentifier("invite.detailsPreview")
                }
            }.accessibilityElement(children: .contain).accessibilityIdentifier("invite.preview")
        }
    }

    // MARK: Actions

    private func load() async {
        guard !loaded else { return }
        draft = repository.invitationDraft(for: functionID)
        if let home = repository.household?.id { flyer = try? await files.flyer(home: home, function: functionID) }
        loaded = true
    }

    private func saveChoices() {
        guard loaded else { return }
        do { try repository.saveInvitation(draft, functionID: functionID) } catch { self.error = userFacingError(error) }
    }

    private func choose(_ item: PhotosPickerItem) {
        working = true
        Task {
            defer { working = false; photoItem = nil }
            do {
                guard let home = repository.household?.id, let data = try await item.loadTransferable(type: Data.self) else {
                    throw InvitationError.unreadable
                }
                let jpeg = try await files.compress(data)
                try await files.saveFlyer(jpeg, home: home, function: functionID)
                flyer = jpeg
            } catch { self.error = userFacingError(error) }
        }
    }

    private func send(pictureOnly: Bool) {
        do {
            try InvitationRules.validate(draft)
            if draft.usesOwnFlyer && flyer == nil { throw InvitationError.unreadable }
            try repository.saveInvitation(draft, functionID: functionID)
            guard let payload else { throw HouseholdValidation.invalidReference }
            sending = try InvitationShare.make(payload, pictureOnly: pictureOnly)
        } catch InvitationError.unreadable where draft.usesOwnFlyer && flyer == nil {
            error = "Choose your flyer first, or switch to Our design."
        } catch { self.error = userFacingError(error) }
    }

    private func finish(_ share: InvitationShare, completed: Bool) {
        try? FileManager.default.removeItem(at: share.folder)
        sending = nil
        guard completed, !recipients.isEmpty || !pickedGuests.isEmpty else { return }
        do {
            let marked = try repository.markInvited(recipients, guests: pickedGuests, functionID: functionID)
            lastSent = "\(marked.count) marked Invited in Guests"
            recipients = []; pickedGuests = []
        } catch { self.error = userFacingError(error) }
    }
}

/// Files for one send, in a temporary folder removed when the share sheet closes.
struct InvitationShare: Identifiable {
    let id = UUID()
    let folder: URL
    let items: [Any]

    @MainActor static func make(_ payload: InvitationPayload, pictureOnly: Bool) throws -> InvitationShare {
        let root = FileManager.default.temporaryDirectory.appending(path: "Invitations", directoryHint: .isDirectory)
        try? FileManager.default.removeItem(at: root)
        let folder = root.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let base = InvitationRules.fileName(payload)
        guard let front = InvitationRenderer.front(payload) else { throw InvitationError.unreadable }
        var urls: [URL] = []
        func write(_ data: Data, _ name: String) throws {
            let url = folder.appending(path: name)
            try data.write(to: url, options: [.atomic, .completeFileProtection])
            urls.append(url)
        }
        try write(front, base + ".jpg")
        if let details = InvitationRenderer.details(payload) { try write(details, base + " details.jpg") }
        if !pictureOnly {
            try write(Data(InvitationRules.calendar(payload).utf8), base + ".ics")
            try write(InvitationRules.encode(payload), base + "." + InvitationRules.fileExtension)
        }
        return InvitationShare(folder: folder, items: [InvitationRules.shareText(payload)] + urls)
    }
}

/// The front card, scaled down to the space it has.
struct InvitationPreview: View {
    let payload: InvitationPayload

    var body: some View {
        Group {
            if payload.ownFlyer, let data = payload.flyer, let image = UIImage(data: data) {
                Image(uiImage: image).resizable().scaledToFit().frame(maxWidth: InvitationCardView.size.width)
                    .accessibilityLabel("Your flyer")
            } else {
                InvitationCardView(payload: payload, photo: InvitationRenderer.photo(payload))
                    .scaledToFitWidth(InvitationCardView.size.width)
                    .accessibilityElement(children: .combine)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
        .accessibilityIdentifier("invite.card")
    }
}

private struct FitWidth: ViewModifier {
    let designWidth: CGFloat
    @State private var available: CGFloat = 0
    @State private var height: CGFloat = 0

    func body(content: Content) -> some View {
        let scale = available > 0 ? min(1, available / designWidth) : 1
        Color.clear
            .frame(maxWidth: designWidth)
            .frame(height: height * scale)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { available = $0 }
            .overlay(alignment: .top) {
                content.fixedSize()
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
                    .scaleEffect(scale, anchor: .top)
            }
    }
}

extension View {
    /// Shows a fixed-size design at full size, or smaller when the space is narrower.
    func scaledToFitWidth(_ width: CGFloat) -> some View { modifier(FitWidth(designWidth: width)) }
}

struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]
    let finished: (Bool) -> Void

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: items, applicationActivities: nil)
        controller.excludedActivityTypes = [.assignToContact, .addToReadingList, .postToFacebook, .postToTwitter, .postToWeibo,
                                            .postToVimeo, .postToFlickr, .postToTencentWeibo, .openInIBooks]
        controller.completionWithItemsHandler = { _, completed, _, _ in finished(completed) }
        return controller
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

// MARK: Gift wish list

/// Gifts the hosts would like. Shown on the invitation only when the family turns it on.
struct FunctionWishListView: View {
    let functionID: UUID
    @Environment(LocalHouseholdRepository.self) private var repository
    @State private var newWish = ""
    @State private var editing: FunctionWish?
    @State private var error: String?
    @FocusState private var focused: Bool

    var body: some View {
        let wishes = repository.wishes(for: functionID)
        List {
            Section {
                HStack {
                    TextField("Add a gift, for example Silver lamp", text: $newWish)
                        .focused($focused).submitLabel(.done).onSubmit(add)
                        .accessibilityIdentifier("wishes.new")
                    Button("Add", systemImage: "plus.circle.fill", action: add).labelStyle(.iconOnly).font(.title2)
                        .disabled(newWish.trimmingCharacters(in: .whitespaces).isEmpty)
                        .accessibilityIdentifier("wishes.add")
                }.frame(minHeight: 44).listRowBackground(AppTheme.surface)
            } footer: {
                Text("Kept on this iPhone. Guests see it only if you turn on Gift wish list for the invitation.")
            }
            if !wishes.isEmpty {
                Section {
                    ForEach(wishes) { wish in
                        Button { editing = wish } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(wish.title).foregroundStyle(.primary)
                                if let notes = wish.notes { Text(notes).font(.caption).foregroundStyle(.secondary) }
                            }.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
                        }.buttonStyle(.plain).listRowBackground(AppTheme.surface)
                            .swipeActions { Button("Delete", role: .destructive) { run { try repository.deleteWish(wish.id) } } }
                            .accessibilityIdentifier("wish.\(wish.title)")
                    }
                } header: { Text("\(wishes.count) \(wishes.count == 1 ? "gift" : "gifts")") }
            }
        }
        .scrollContentBackground(.hidden).background(AppTheme.canvas)
        .navigationTitle("Gift wish list")
        .sheet(item: $editing) { WishEditor(wish: $0, functionID: functionID) }
        .alert("Couldn’t save", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(error ?? "") }
    }

    private func add() {
        let title = newWish.trimmingCharacters(in: .whitespaces)
        guard !title.isEmpty else { return }
        run { try repository.saveWish(title: title, functionID: functionID); newWish = ""; focused = true }
    }

    private func run(_ work: () throws -> Void) {
        do { try work() } catch { self.error = userFacingError(error) }
    }
}

private struct WishEditor: View {
    let wish: FunctionWish
    let functionID: UUID
    @Environment(LocalHouseholdRepository.self) private var repository
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var notes = ""
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                TextField("Gift", text: $title).accessibilityIdentifier("wish.title")
                TextField("Note, for example where to buy it", text: $notes, axis: .vertical)
                Button("Delete gift", role: .destructive) {
                    do { try repository.deleteWish(wish.id); dismiss() } catch { self.error = userFacingError(error) }
                }
                if let error { Text(error).foregroundStyle(AppTheme.clay) }
            }
            .navigationTitle("Gift").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        do { try repository.saveWish(title: title, notes: notes, functionID: functionID, editing: wish.id); dismiss() }
                        catch { self.error = userFacingError(error) }
                    }
                }
            }
            .onAppear { title = wish.title; notes = wish.notes ?? "" }
        }
    }
}

// MARK: Received invitations

struct ReceivedInvitation: Identifiable {
    let payload: InvitationPayload
    var id: UUID { payload.id }
}

/// An invitation someone sent us. Read from the file in the message; saved only when we tap Save.
struct ReceivedInvitationView: View {
    let payload: InvitationPayload
    @Environment(LocalHouseholdRepository.self) private var repository
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @AppStorage("functions.replyName") private var replyName = ""
    @AppStorage("functions.replyVillage") private var replyVillage = ""
    @AppStorage("functions.replyPhone") private var replyPhone = ""
    @State private var coming = true
    @State private var people = 2
    @State private var error: String?
    @State private var justSaved = false
    @State private var sendingReply = false
    @State private var sentAnswer: Bool?
    var relay: any InvitationRelay = InvitationRelays.current

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    InvitationPreview(payload: payload)
                    if InvitationDetailsCardView.hasDetails(payload) {
                        InvitationDetailsCardView(payload: payload).scaledToFitWidth(InvitationCardView.size.width)
                    }
                    saveCard
                    if payload.repliesInApp || payload.replyPhone != nil { replyCard }
                }
                .padding(20).frame(maxWidth: 640).frame(maxWidth: .infinity)
            }
            .background(AppTheme.canvas)
            .navigationTitle("Invitation").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
            .onAppear {
                sentAnswer = SentInvitationReplies.answer(for: payload.id)
                if replyName.isEmpty, let name = payload.guestName { replyName = name }
            }
            .alert("Couldn’t save", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK", role: .cancel) {}
            } message: { Text(error ?? "") }
        }
    }

    @ViewBuilder private var saveCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(InvitationRules.whenText(payload), systemImage: "clock").font(.subheadline)
            if let venue = payload.venue { Label(venue, systemImage: "mappin.and.ellipse").font(.subheadline) }
            switch repository.receivedState(payload) {
            case .ours:
                Label("This is your own function.", systemImage: "house").font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppTheme.accent).accessibilityIdentifier("received.ours")
            case .saved:
                Label(justSaved ? "Saved in Functions and Calendar" : "Already in your Functions", systemImage: "checkmark.circle.fill")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(AppTheme.accent)
                    .accessibilityIdentifier("received.saved")
                if !justSaved {
                    Button("Update with this card", action: save).frame(minHeight: 44).accessibilityIdentifier("received.update")
                }
            case .new:
                Button(action: save) {
                    Label("Save to my functions", systemImage: "calendar.badge.plus").font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }.hearthGlassButton(prominent: true).accessibilityIdentifier("received.save")
                Text("Adds it to Functions and Calendar on this iPhone, so you can write the moi you give. Nothing is sent back.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }.functionCard(padding: 18)
    }

    private var replyCard: some View {
        let text = InvitationRules.replyText(name: replyName, coming: coming, people: people, function: payload.name)
        return VStack(alignment: .leading, spacing: 12) {
            Text("Reply to the hosts").font(.headline).accessibilityAddTraits(.isHeader)
            Picker("Reply", selection: $coming) {
                Text("We're coming").tag(true)
                Text("Can't come").tag(false)
            }.pickerStyle(.segmented).accessibilityIdentifier("received.coming")
            if coming {
                Stepper("\(people) \(people == 1 ? "person" : "people")", value: $people, in: 1...InvitationReplyRules.maxPeople)
                    .accessibilityIdentifier("received.people")
            }
            TextField("Your name", text: $replyName).textContentType(.name).accessibilityIdentifier("received.name")
            if payload.repliesInApp && payload.guestCode == nil {
                TextField("Village or town (optional)", text: $replyVillage).accessibilityIdentifier("received.village")
                TextField("Your phone (optional)", text: $replyPhone).keyboardType(.phonePad).textContentType(.telephoneNumber)
                    .accessibilityIdentifier("received.phone")
            }
            if payload.repliesInApp {
                Button(action: sendReply) {
                    Label(sendingReply ? "Sending…" : (coming ? "Send: we're coming" : "Send: can't come"), systemImage: "paperplane.fill")
                        .font(.headline).frame(maxWidth: .infinity, minHeight: 44)
                }.hearthGlassButton(prominent: true).disabled(sendingReply).accessibilityIdentifier("received.sendReply")
                if let sentAnswer {
                    Label(sentAnswer ? "Sent: you're coming. Send again to change it." : "Sent: you can't come. Send again to change it.",
                          systemImage: "checkmark.circle.fill").font(.footnote.weight(.semibold)).foregroundStyle(AppTheme.accent)
                        .accessibilityIdentifier("received.replySent")
                }
                Text("Your reply is locked on this iPhone so only the hosts can read it, and their guest list updates on its own.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if let phone = payload.replyPhone {
                if payload.repliesInApp { Text("Or reply in a chat").font(.subheadline.weight(.semibold)).padding(.top, 4) }
                else { Text(text).font(.footnote).foregroundStyle(.secondary) }
                HStack(spacing: 10) {
                    Button {
                        guard let url = InvitationRules.whatsAppURL(phone: phone, text: text) else { return }
                        openURL(url) { accepted in
                            if !accepted, let sms = InvitationRules.messageURL(phone: phone, text: text) { openURL(sms) }
                        }
                    } label: { Label("WhatsApp", systemImage: "bubble.left.and.bubble.right").frame(maxWidth: .infinity, minHeight: 44) }
                        .hearthGlassButton(prominent: !payload.repliesInApp).accessibilityIdentifier("received.whatsapp")
                    Button {
                        if let url = InvitationRules.messageURL(phone: phone, text: text) { openURL(url) }
                    } label: { Label("Message", systemImage: "message").frame(maxWidth: .infinity, minHeight: 44) }
                        .hearthGlassButton().accessibilityIdentifier("received.message")
                }
            }
        }.functionCard(padding: 18)
    }

    private func sendReply() {
        guard let box = payload.replyBox, let key = payload.replyKey else { return }
        let phone = replyPhone.trimmingCharacters(in: .whitespaces)
        let village = replyVillage.trimmingCharacters(in: .whitespaces)
        let reply = InvitationReply(name: replyName.trimmingCharacters(in: .whitespacesAndNewlines),
                                    village: village.isEmpty || payload.guestCode != nil ? nil : village,
                                    phone: phone.isEmpty || payload.guestCode != nil ? nil : phone,
                                    coming: coming, people: coming ? people : 1, code: payload.guestCode, sentAt: .now)
        let sealed: Data
        do {
            if let phone = reply.phone, InvitationRules.phoneDigits(phone) == nil { throw InvitationError.invalidPhone }
            sealed = try InvitationReplyRules.seal(reply, box: box, hostKey: key)
        } catch { self.error = userFacingError(error); return }
        sendingReply = true
        let name = SentInvitationReplies.recordName(for: payload.id)
        let id = payload.id, answer = coming, relay = relay
        Task {
            defer { sendingReply = false }
            do {
                try await relay.send(sealed, box: box, recordName: name)
                SentInvitationReplies.remember(answer, for: id)
                sentAnswer = answer
            } catch {
                self.error = InvitationReplyError.notSent.errorDescription
            }
        }
    }

    private func save() {
        do {
            let id = try repository.importInvitation(payload)
            if let home = repository.household?.id {
                let payload = payload
                Task { try? await FunctionInvitationFiles().saveReceived(payload, home: home, function: id) }
            }
            justSaved = true
        } catch { self.error = userFacingError(error) }
    }
}
