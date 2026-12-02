import SwiftUI

/// One function: its details, then each part of the plan. A function we attend shows only
/// what matters there (moi given and spending).
struct FunctionDetailView: View {
    let functionID: UUID
    @Environment(LocalHouseholdRepository.self) private var repository
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.dismiss) private var dismiss
    @AppStorage(MoiSettings.lockKey) private var moiLocked = false
    @State private var editing = false
    @State private var writingMoi = false
    @State private var addingGuest = false
    @State private var addingTask: EntryDraft?
    @State private var addingSpending = false
    @State private var inviting = false
    @State private var received: InvitationPayload?
    @State private var showingReceived: ReceivedInvitation?
    @State private var width: CGFloat = 0

    private var wide: Bool { FunctionLayout.isWide(width: width, accessibilityText: typeSize.isAccessibilitySize) }
    private var moiHidden: Bool { moiLocked && !MoiUnlock.shared.unlocked }

    var body: some View {
        if let model = repository.function(functionID) {
            content(FunctionRecord(model), model: model)
        } else {
            ContentUnavailableView("This function was removed", systemImage: "gift")
                .background(AppTheme.canvas)
                .onAppear { dismiss() }
        }
    }

    private func content(_ function: FunctionRecord, model: FamilyFunction) -> some View {
        ScrollView {
            Group {
                if wide {
                    HStack(alignment: .top, spacing: 20) {
                        VStack(alignment: .leading, spacing: 16) {
                            header(function, model: model)
                            quickActions(function)
                            readiness(function)
                            notes(function)
                        }.frame(maxWidth: .infinity)
                        VStack(alignment: .leading, spacing: 16) { parts(function) }.frame(maxWidth: .infinity)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 16) {
                        header(function, model: model)
                        quickActions(function)
                        readiness(function)
                        parts(function)
                        notes(function)
                    }
                }
            }.padding(20).frame(maxWidth: wide ? 1100 : 900).frame(maxWidth: .infinity)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .background(AppTheme.canvas).tint(AppTheme.accent)
        .navigationTitle(function.name).navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Edit function", systemImage: "pencil") { editing = true }.accessibilityIdentifier("function.edit")
            }
        }
        .sheet(isPresented: $editing) { FunctionEditor(function: model) }
        .sheet(isPresented: $writingMoi) { MoiQuickEntryView(functionID: function.id).presentationSizing(.page) }
        .sheet(isPresented: $addingGuest) { GuestEditor(functionID: function.id) }
        .sheet(item: $addingTask) { QuickAddView(draft: $0) }
        .sheet(isPresented: $addingSpending) { ExpenseEditor(currency: function.currency, functionID: function.id) }
        .sheet(isPresented: $inviting) { InvitationDesignerView(functionID: function.id).presentationSizing(.page) }
        .sheet(item: $showingReceived) { ReceivedInvitationView(payload: $0.payload).presentationSizing(.page) }
        .task(id: model.receivedInvitationID) {
            guard model.receivedInvitationID != nil, let home = repository.household?.id else { received = nil; return }
            received = try? await FunctionInvitationFiles().received(home: home, function: function.id)
        }
    }

    @ViewBuilder private func notes(_ function: FunctionRecord) -> some View {
        if !function.notes.isEmpty { Text(function.notes).font(.subheadline).foregroundStyle(.secondary) }
    }

    /// The jobs people reach for most on the day, one tap away.
    private func quickActions(_ function: FunctionRecord) -> some View {
        let columns = [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 240 : 140), spacing: 10)]
        return LazyVGrid(columns: columns, spacing: 10) {
            if function.moiEnabled && !moiHidden {
                quickAction(function.hostedByUs ? "Write moi" : "Moi given", symbol: "square.and.pencil", id: "function.quick.moi", prominent: true) { writingMoi = true }
            }
            if function.hostedByUs {
                quickAction("Invite", symbol: "envelope.open", id: "function.quick.invite") { inviting = true }
                quickAction("Add guest", symbol: "person.badge.plus", id: "function.quick.guest") { addingGuest = true }
                quickAction("Add job", symbol: "checklist", id: "function.quick.task") {
                    var draft = EntryDraft(kind: .task, date: FunctionRules.date(day: function.day, minutes: nil) ?? .now)
                    draft.functionID = function.id
                    addingTask = draft
                }
            }
            quickAction("Add spending", symbol: "banknote", id: "function.quick.spending") { addingSpending = true }
        }
    }

    private func quickAction(_ title: String, symbol: String, id: String, prominent: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol).font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 44)
        }.hearthGlassButton(prominent: prominent).accessibilityIdentifier(id)
    }

    @ViewBuilder private func readiness(_ function: FunctionRecord) -> some View {
        if function.hostedByUs {
            let tasks = repository.functionTasks.filter { $0.functionID == function.id }
            let lines = FunctionRules.progress(tasksDone: tasks.filter(\.isCompleted).count, tasksTotal: tasks.count,
                                               guests: FunctionRules.guestSummary(repository.guestRecords(for: function.id)),
                                               returnGiftsPlanned: function.returnGiftsPlanned,
                                               spent: FunctionRules.spent(repository.functionSpending(function.id)),
                                               budget: function.budget, currency: function.currency)
            if !lines.isEmpty {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Getting ready").font(.headline).accessibilityAddTraits(.isHeader)
                    ForEach(lines) { line in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(line.title).font(.subheadline.weight(.semibold))
                                    .foregroundStyle(line.over ? AppTheme.clay : .primary)
                                Spacer(minLength: 8)
                                Text(line.detail).font(.subheadline).monospacedDigit().foregroundStyle(.secondary)
                                    .multilineTextAlignment(.trailing)
                            }
                            ProgressView(value: line.fraction).tint(line.over ? AppTheme.clay : AppTheme.accent)
                                .accessibilityHidden(true)
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("function.progress.\(line.id)")
                    }
                }.functionCard(padding: 18)
            }
        }
    }

    @ViewBuilder private func parts(_ function: FunctionRecord) -> some View {
                if function.hostedByUs { plan(function) }
                if let received {
                    Button { showingReceived = ReceivedInvitation(payload: received) } label: {
                        FunctionLinkRow(title: "Invitation", detail: received.hosts.map { "From \($0)" } ?? "The card the hosts sent",
                                        symbol: "envelope.open")
                    }.buttonStyle(.plain)
                        .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius))
                        .accessibilityIdentifier("function.receivedInvitation")
                }
                if function.moiEnabled { moiLink(function) }
                VStack(spacing: 0) {
                    let spent = FunctionRules.spent(repository.functionSpending(function.id))
                    NavigationLink { FunctionSpendingView(functionID: function.id) } label: {
                        FunctionLinkRow(title: "Budget & spending", detail: spendingDetail(function, spent: spent), symbol: "banknote")
                    }.buttonStyle(.plain).accessibilityIdentifier("function.spending")
                    if function.hostedByUs {
                        Divider().padding(.leading, 60)
                        let vendors = repository.vendorRecords(for: function.id)
                        let balance = FunctionRules.vendorSummary(vendors).balance
                        NavigationLink { FunctionVendorsView(functionID: function.id) } label: {
                            FunctionLinkRow(title: "Vendors", detail: vendors.isEmpty ? "Hall, caterer, priest, photographer…"
                                            : "\(vendors.count) booked" + (balance.isEmpty ? " · all paid" : " · \(MoiRules.moneyList(balance)) to pay"),
                                            symbol: "person.crop.rectangle.stack")
                        }.buttonStyle(.plain).accessibilityIdentifier("function.vendors")
                    }
                }.background(AppTheme.surface, in: RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius))
    }

    private func header(_ function: FunctionRecord, model: FamilyFunction) -> some View {
        HStack(alignment: .top, spacing: 14) {
            if !typeSize.isAccessibilitySize { FeatureIllustration(symbol: function.kind.symbol, size: 52) }
            VStack(alignment: .leading, spacing: 5) {
                Text([function.kindLabel, function.kind == .other ? nil : function.kind.localName].compactMap { $0 }.joined(separator: " · "))
                    .font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                Label(FunctionRules.whenLabel(function), systemImage: "clock").font(.subheadline)
                    .accessibilityIdentifier("function.when")
                if let countdown = FunctionRules.countdown(day: function.day, today: HouseholdDay(.now).key) {
                    Text(countdown).font(.subheadline.weight(.semibold)).foregroundStyle(AppTheme.accent)
                        .padding(.horizontal, 10).padding(.vertical, 4)
                        .background(AppTheme.accent.opacity(0.15), in: Capsule())
                        .accessibilityIdentifier("function.countdown")
                }
                if !function.venue.isEmpty { Label(function.venue, systemImage: "mappin.and.ellipse").font(.subheadline) }
                if !function.hosts.isEmpty { Label("Hosted by \(function.hosts)", systemImage: "person.2").font(.subheadline) }
                HStack(spacing: 10) {
                    Text(function.hostedByUs ? "We host" : "We attend")
                    if model.calendarEventID != nil { Label("In Calendar", systemImage: "calendar") }
                    Label(function.sharedWithFamily ? (function.shareMoi ? "Shared with moi" : "Shared, moi private") : "Only on this phone",
                          systemImage: function.sharedWithFamily ? "person.2" : "lock")
                }.font(.caption.weight(.semibold)).foregroundStyle(AppTheme.accent)
            }
        }.functionCard(padding: 20)
    }

    private func plan(_ function: FunctionRecord) -> some View {
        let guests = FunctionRules.guestSummary(repository.guestRecords(for: function.id))
        let tasks = repository.functionTasks.filter { $0.functionID == function.id }
        let shopping = repository.functionGroceries.filter { $0.functionID == function.id }
        let menu = repository.functionMeals.filter { $0.functionID == function.id }
        let steps = repository.functionPlanItems.filter { $0.functionID == function.id }
        let wishes = repository.wishes(for: function.id)
        return VStack(spacing: 0) {
            Button { inviting = true } label: {
                FunctionLinkRow(title: "Invitation", detail: "Design a card and send it on WhatsApp or email", symbol: "envelope.open")
            }.buttonStyle(.plain).accessibilityIdentifier("function.invitation")
            Divider().padding(.leading, 60)
            NavigationLink { FunctionGuestsView(functionID: function.id) } label: {
                FunctionLinkRow(title: "Guests & return gifts",
                                detail: guests.families == 0 ? "Families and people you invite" : "\(guests.families) invited · \(guests.expectedPeople) people expected",
                                symbol: "person.3")
            }.buttonStyle(.plain).accessibilityIdentifier("function.guests")
            Divider().padding(.leading, 60)
            NavigationLink { FunctionItemsView(functionID: function.id, kind: .task) } label: {
                FunctionLinkRow(title: "Checklist", detail: tasks.isEmpty ? "Jobs and who does them" : "\(tasks.filter { !$0.isCompleted }.count) to do · \(tasks.filter(\.isCompleted).count) done", symbol: "checklist")
            }.buttonStyle(.plain).accessibilityIdentifier("function.tasks")
            Divider().padding(.leading, 60)
            NavigationLink { FunctionItemsView(functionID: function.id, kind: .grocery) } label: {
                FunctionLinkRow(title: "Shopping", detail: shopping.isEmpty ? "Kept apart from home shopping" : "\(shopping.filter { !$0.isCompleted }.count) to buy", symbol: "basket")
            }.buttonStyle(.plain).accessibilityIdentifier("function.shopping")
            Divider().padding(.leading, 60)
            NavigationLink { FunctionItemsView(functionID: function.id, kind: .meal) } label: {
                FunctionLinkRow(title: "Menu", detail: menu.isEmpty ? "Dishes for the function" : "\(menu.count) \(menu.count == 1 ? "dish" : "dishes")", symbol: "fork.knife")
            }.buttonStyle(.plain).accessibilityIdentifier("function.menu")
            Divider().padding(.leading, 60)
            NavigationLink { FunctionDayPlanView(functionID: function.id) } label: {
                FunctionLinkRow(title: "Day plan", detail: steps.isEmpty ? "Timeline of the function day" : "\(steps.count) \(steps.count == 1 ? "step" : "steps")", symbol: "list.bullet.clipboard")
            }.buttonStyle(.plain).accessibilityIdentifier("function.dayPlan")
            Divider().padding(.leading, 60)
            NavigationLink { FunctionWishListView(functionID: function.id) } label: {
                FunctionLinkRow(title: "Gift wish list", detail: wishes.isEmpty ? "Gifts you would like, shared only if you choose" : "\(wishes.count) \(wishes.count == 1 ? "gift" : "gifts")", symbol: "gift")
            }.buttonStyle(.plain).accessibilityIdentifier("function.wishes")
        }.background(AppTheme.surface, in: RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius))
    }

    private func moiLink(_ function: FunctionRecord) -> some View {
        NavigationLink { MoiRegisterView(functionID: function.id) } label: {
            FunctionLinkRow(title: function.hostedByUs ? "Moi received" : "Moi given", detail: moiDetail(function), symbol: "square.and.pencil")
        }.buttonStyle(.plain)
            .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius))
            .accessibilityIdentifier("function.moi")
    }

    private func moiDetail(_ function: FunctionRecord) -> String {
        let summary = MoiRules.summary(repository.moiEntryRecords.filter { $0.functionID == function.id })
        guard summary.count > 0 else { return function.hostedByUs ? "Write each moi as it comes in" : "Write what you gave" }
        let count = "\(summary.count) \(summary.count == 1 ? "entry" : "entries")"
        // Amounts stay off this screen while the lock is on.
        if moiHidden { return count }
        return summary.totals.isEmpty ? count : "\(count) · \(MoiRules.moneyList(summary.totals))"
    }

    private func spendingDetail(_ function: FunctionRecord, spent: [String: Int]) -> String {
        let spentText = spent.isEmpty ? "Nothing spent yet" : "\(MoiRules.moneyList(spent)) spent"
        guard let budget = function.budget else { return spentText }
        return "\(spentText) of \(MoiRules.money(budget, currency: function.currency))"
    }
}

/// Add or edit a function. Deleting removes everything planned for it.
struct FunctionEditor: View {
    var function: FamilyFunction?
    @Environment(LocalHouseholdRepository.self) private var repository
    @Environment(\.dismiss) private var dismiss
    @State private var draft: FunctionDraft
    @State private var error: String?
    @State private var confirmingDelete = false
    @State private var confirmingUnshare = false

    init(function: FamilyFunction? = nil) {
        self.function = function
        _draft = State(initialValue: function.map(FunctionDraft.init) ?? FunctionDraft())
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Function") {
                    TextField("Name, for example Priya's wedding", text: $draft.name)
                        .textInputAutocapitalization(.words).accessibilityIdentifier("function.editor.name")
                    Picker("Type", selection: $draft.kind) {
                        ForEach(FunctionKind.allCases) { kind in
                            Text([kind.rawValue, kind.localName].compactMap { $0 }.joined(separator: " · ")).tag(kind)
                        }
                    }.accessibilityIdentifier("function.editor.kind")
                    if draft.kind == .other {
                        TextField("What kind of function", text: $draft.customKind).textInputAutocapitalization(.sentences)
                            .accessibilityIdentifier("function.editor.customKind")
                    }
                    Picker("Whose function", selection: $draft.hostedByUs) {
                        Text("We host").tag(true)
                        Text("We attend").tag(false)
                    }.pickerStyle(.segmented).accessibilityIdentifier("function.editor.hosted")
                }
                Section {
                    DatePicker("Date", selection: $draft.date, displayedComponents: .date).accessibilityIdentifier("function.editor.date")
                    Toggle("Muhurtham time", isOn: $draft.hasTime).accessibilityIdentifier("function.editor.hasTime")
                    if draft.hasTime { DatePicker("Time", selection: $draft.time, displayedComponents: .hourAndMinute) }
                    TextField("Venue (optional)", text: $draft.venue).textInputAutocapitalization(.words)
                        .accessibilityIdentifier("function.editor.venue")
                    TextField("Hosts (optional)", text: $draft.hosts).textInputAutocapitalization(.words)
                        .accessibilityIdentifier("function.editor.hosts")
                    Toggle("Show in Calendar", isOn: $draft.showInCalendar).accessibilityIdentifier("function.editor.calendar")
                } header: { Text("When and where") } footer: {
                    Text("The Calendar entry follows your Calendar sharing, like any other appointment.")
                }
                Section {
                    Toggle("Moi register", isOn: $draft.moiEnabled).accessibilityIdentifier("function.editor.moi")
                    Picker("Currency", selection: $draft.currency) {
                        ForEach(ExpenseRules.currencies, id: \.self) { Text($0).tag($0) }
                    }.accessibilityIdentifier("function.editor.currency")
                    if draft.hostedByUs {
                        TextField("Budget (optional)", text: $draft.budget).keyboardType(.decimalPad)
                            .accessibilityIdentifier("function.editor.budget")
                        TextField("Return gifts planned (optional)", text: $draft.returnGiftsPlanned).keyboardType(.numberPad)
                            .accessibilityIdentifier("function.editor.returnGifts")
                    }
                } header: { Text("Moi and money") }
                Section {
                    Toggle("Share with family", isOn: $draft.sharedWithFamily).accessibilityIdentifier("function.editor.share")
                    if draft.sharedWithFamily {
                        Toggle("Include moi amounts", isOn: $draft.shareMoi).accessibilityIdentifier("function.editor.shareMoi")
                    }
                } header: { Text("Sharing") } footer: {
                    Text(draft.sharedWithFamily
                         ? "Family phones in your shared home get this function's plan\(draft.shareMoi ? " and its moi register" : ""). Everyone needs the latest app version."
                         : "Only on this phone and in your backups.")
                }
                Section("Notes") {
                    TextField("Notes (optional)", text: $draft.notes, axis: .vertical).lineLimit(2...5)
                }
                if let function {
                    Section {
                        Button("Delete function", role: .destructive) { confirmingDelete = true }
                            .accessibilityIdentifier("function.editor.delete")
                    } footer: {
                        Text("Deleting also removes its guests, moi, checklist, shopping, spending, menu, vendors and day plan.")
                    }
                    .confirmationDialog("Delete \(function.name)?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                        Button("Delete function", role: .destructive) {
                            do {
                                try repository.deleteFunction(function.id)
                                if let home = repository.household?.id {
                                    let id = function.id
                                    Task { try? await FunctionInvitationFiles().remove(home: home, function: id) }
                                }
                                dismiss()
                            } catch { self.error = userFacingError(error) }
                        }
                    } message: { Text("This cannot be undone. Backups you already saved keep their copy.") }
                }
            }
            .scrollContentBackground(.hidden).background(AppTheme.canvas).tint(AppTheme.accent)
            .navigationTitle(function == nil ? "New function" : "Edit function").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let stopping = (function?.sharedWithFamily == true && !draft.sharedWithFamily)
                            || (function?.shareMoi == true && !draft.shareMoi)
                        if stopping { confirmingUnshare = true } else { save() }
                    }.accessibilityIdentifier("function.editor.save")
                }
            }
            .confirmationDialog("Stop sharing?", isPresented: $confirmingUnshare, titleVisibility: .visible) {
                Button("Stop sharing", role: .destructive) { save() }
            } message: {
                Text("It is removed from other family phones at their next sync and stays on this phone.")
            }
            .saveError($error)
            #if DEBUG
            .modifier(UITestAppearance())
            #endif
        }
    }

    private func save() {
        do { try repository.saveFunction(draft, editing: function?.id); dismiss() }
        catch { self.error = userFacingError(error) }
    }
}
