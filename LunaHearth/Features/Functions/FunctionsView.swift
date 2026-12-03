import SwiftUI

/// Home → Functions: weddings and other family functions, each with its own guests, moi,
/// checklist, shopping, spending, menu, vendors and day plan. Everything stays on this device
/// unless the family shares a function.
struct FunctionsView: View {
    @Environment(LocalHouseholdRepository.self) private var repository
    @Environment(\.dynamicTypeSize) private var typeSize
    @AppStorage(MoiSettings.remindersKey) private var remindersOn = false
    @State private var search = ""
    @State private var creating = false
    @State private var role = FunctionRole.all
    @State private var width: CGFloat = 0

    /// Which functions the list shows: all, the ones we host or the ones we attend.
    enum FunctionRole: String, CaseIterable, Identifiable {
        case all, hosted, attended
        var id: String { rawValue }
        var label: String { self == .all ? "All" : (self == .hosted ? "We host" : "We attend") }
    }

    private var wide: Bool { FunctionLayout.isWide(width: width, accessibilityText: typeSize.isAccessibilitySize) }

    var body: some View {
        let records = repository.functionRecords
        let showsRoles = records.contains(where: \.hostedByUs) && records.contains(where: { !$0.hostedByUs })
        let all = records.filter { function in
            FunctionRules.matches(search, function: function)
                && (!showsRoles || role == .all || function.hostedByUs == (role == .hosted))
        }
        let lists = FunctionRules.ordered(all, today: HouseholdDay(.now).key)
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                intro
                if repository.functions.isEmpty {
                    empty
                    settings
                } else if wide {
                    if showsRoles { rolePicker }
                    HStack(alignment: .top, spacing: 24) {
                        VStack(alignment: .leading, spacing: 24) { functionSections(lists, any: !all.isEmpty) }
                            .frame(maxWidth: .infinity)
                        VStack(alignment: .leading, spacing: 24) { moiSummary; settings }
                            .frame(maxWidth: .infinity)
                    }
                } else {
                    if showsRoles { rolePicker }
                    if !lists.upcoming.isEmpty { section("Coming up", lists.upcoming, id: "functions.upcoming") }
                    moiSummary
                    if !lists.past.isEmpty { section("Past", lists.past, id: "functions.past") }
                    if all.isEmpty { Text("No function by that name or place.").font(.subheadline).foregroundStyle(.secondary) }
                    settings
                }
            }.padding(20).frame(maxWidth: wide ? 1200 : 900).frame(maxWidth: .infinity)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .hearthCanvas(AppTheme.canvas).tint(AppTheme.accent)
        .navigationTitle("Functions").navigationBarTitleDisplayMode(.inline)
        .searchable(text: $search, prompt: "Function, place or host")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("New function", systemImage: "plus") { creating = true }.accessibilityIdentifier("functions.add")
            }
        }
        .sheet(isPresented: $creating) { FunctionEditor() }
        .task {
            guard let home = repository.household?.id else { return }
            try? await FunctionInvitationFiles().prune(home: home, keeping: Set(repository.functions.map(\.id)))
        }
        .task(id: repository.writeRevision) {
            guard remindersOn else { return }
            await MoiReminders.reschedule(MoiRules.upcoming(repository.moiLedger.filter(\.owesReturn), today: HouseholdDay(.now).key))
        }
    }

    private var rolePicker: some View {
        Picker("Show", selection: $role) {
            ForEach(FunctionRole.allCases) { Text($0.label).tag($0) }
        }.pickerStyle(.segmented).accessibilityIdentifier("functions.filter")
    }

    @ViewBuilder private func functionSections(_ lists: (upcoming: [FunctionRecord], past: [FunctionRecord]), any: Bool) -> some View {
        if !lists.upcoming.isEmpty { section("Coming up", lists.upcoming, id: "functions.upcoming") }
        if !lists.past.isEmpty { section("Past", lists.past, id: "functions.past") }
        if !any { Text("No function by that name or place.").font(.subheadline).foregroundStyle(.secondary) }
    }

    @ViewBuilder private var settings: some View {
        NavigationLink { FunctionSettingsView() } label: {
            FunctionLinkRow(title: "Gift settings", detail: "Give-back suggestion, Face ID, reminders", symbol: "gearshape")
        }.buttonStyle(.plain).functionCard().accessibilityIdentifier("functions.settings")
        Text("Functions, guests and gifts stay on this phone and in your backups. A function goes to family phones only when you turn on Share with family for it.")
            .font(.caption).foregroundStyle(.secondary)
    }

    private var intro: some View {
        HStack(alignment: .top, spacing: 16) {
            if !typeSize.isAccessibilitySize { FeatureIllustration(symbol: "gift", size: 56) }
            VStack(alignment: .leading, spacing: 6) {
                Text("Family functions").font(AppTheme.sectionTitle)
                Text("Plan the ones you host and keep the gift book for every function, yours or theirs.")
                    .font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("No functions yet").font(.headline)
            Text("Add a wedding or housewarming you are planning, or one you attended so you remember the gifts you gave.")
                .font(.subheadline).foregroundStyle(.secondary)
            Button { creating = true } label: {
                Label("Add a function", systemImage: "plus").frame(maxWidth: .infinity, minHeight: 44)
            }.hearthGlassButton(prominent: true).accessibilityIdentifier("functions.addFirst")
        }.functionCard()
    }

    private func section(_ title: String, _ functions: [FunctionRecord], id: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline).accessibilityAddTraits(.isHeader).accessibilityIdentifier(id)
            VStack(spacing: 0) {
                ForEach(functions) { function in
                    NavigationLink { FunctionDetailView(functionID: function.id) } label: { FunctionRow(function: function) }
                        .buttonStyle(.plain).accessibilityIdentifier("function.\(function.name)")
                    if function.id != functions.last?.id { Divider().padding(.leading, 60) }
                }
            }.background(AppTheme.surface, in: RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius)).hearthGlow(0.5)
        }
    }

    @ViewBuilder private var moiSummary: some View {
        let ledger = repository.moiLedger
        if !ledger.isEmpty {
            let owing = ledger.filter(\.owesReturn)
            let coming = MoiRules.upcoming(owing, today: HouseholdDay(.now).key)
            VStack(alignment: .leading, spacing: 10) {
                Text("Gifts").font(.headline).accessibilityAddTraits(.isHeader)
                VStack(spacing: 0) {
                    NavigationLink { MoiPeopleView() } label: {
                        FunctionLinkRow(title: "People", detail: owing.isEmpty ? "\(ledger.count) in your gift book"
                                        : "\(owing.count) to give back", symbol: "person.2")
                    }.buttonStyle(.plain).accessibilityIdentifier("moi.people")
                    Divider().padding(.leading, 60)
                    NavigationLink { MoiYearsView() } label: {
                        FunctionLinkRow(title: "Gifts by year", detail: "Received and given each year", symbol: "calendar")
                    }.buttonStyle(.plain).accessibilityIdentifier("moi.years")
                    ForEach(coming.prefix(3)) { row in
                        Divider().padding(.leading, 60)
                        NavigationLink { MoiPersonView(personID: row.id) } label: {
                            FunctionLinkRow(title: row.person.nextFunctionName.isEmpty ? "\(row.person.name)'s function" : "\(row.person.name) · \(row.person.nextFunctionName)",
                                            detail: MoiRules.dayLabel(row.person.nextFunctionDay ?? ""), symbol: "bell")
                        }.buttonStyle(.plain).accessibilityIdentifier("moi.upcoming.\(row.person.name)")
                    }
                }.background(AppTheme.surface, in: RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius)).hearthGlow(0.5)
            }
        }
    }
}

struct FunctionRow: View {
    let function: FunctionRecord
    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: function.kind.symbol).font(.title3).foregroundStyle(AppTheme.accent)
                .frame(width: 30, height: 30).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(function.name).font(.headline).multilineTextAlignment(.leading)
                Text([function.kindLabel, FunctionRules.whenLabel(function)].joined(separator: " · "))
                    .font(.subheadline).foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    if let countdown = FunctionRules.countdown(day: function.day, today: HouseholdDay(.now).key),
                       function.day >= HouseholdDay(.now).key {
                        Text(countdown).fontWeight(.semibold).foregroundStyle(AppTheme.accent)
                    }
                    Text(function.hostedByUs ? "We host" : "We attend")
                    if !function.venue.isEmpty { Text(function.venue).lineLimit(1) }
                    if function.sharedWithFamily { Label("Shared", systemImage: "person.2").labelStyle(.titleAndIcon) }
                }.font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary).accessibilityHidden(true)
        }.padding(16).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle()).accessibilityElement(children: .combine)
    }
}

/// A row that opens one part of a function or the moi register.
struct FunctionLinkRow: View {
    let title: String
    let detail: String
    let symbol: String
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol).font(.title3).foregroundStyle(AppTheme.accent).frame(width: 30).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline).multilineTextAlignment(.leading)
                if !detail.isEmpty { Text(detail).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.leading) }
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary).accessibilityHidden(true)
        }.padding(16).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle()).accessibilityElement(children: .combine)
    }
}

extension View {
    func functionCard(padding: CGFloat = 16) -> some View {
        self.padding(padding).frame(maxWidth: .infinity, alignment: .leading)
            .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius)).hearthGlow(0.5)
    }
}

/// Received and given per year, behind the moi lock.
struct MoiYearsView: View {
    @Environment(LocalHouseholdRepository.self) private var repository
    var body: some View {
        let years = MoiRules.yearTotals(repository.moiEntryRecords)
        ScrollView {
            MoiLockGate {
                VStack(alignment: .leading, spacing: 12) {
                    if years.isEmpty { Text("Gifts you write appear here by year.").font(.subheadline).foregroundStyle(.secondary) }
                    ForEach(years) { year in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(year.year).font(.headline)
                            HStack(alignment: .top) {
                                total("Received", year.received)
                                total("Given", year.given)
                            }
                        }.functionCard().accessibilityElement(children: .combine).accessibilityIdentifier("moi.year.\(year.year)")
                    }
                }
            }.padding(20).frame(maxWidth: 900).frame(maxWidth: .infinity)
        }
        .hearthCanvas(AppTheme.canvas).tint(AppTheme.accent)
        .navigationTitle("Gifts by year").navigationBarTitleDisplayMode(.inline)
    }
    private func total(_ title: String, _ totals: [String: Int]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption.weight(.medium)).foregroundStyle(.secondary)
            Text(totals.isEmpty ? "—" : MoiRules.moneyList(totals)).font(.title3.weight(.semibold)).monospacedDigit()
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
