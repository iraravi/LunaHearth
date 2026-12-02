import SwiftUI

/// Moi notebook: gifts received at functions we host and given at functions we attend.
/// Fully offline; records stay on this device and in backups, never in family sync.
struct MoiNotebookView: View {
    @Environment(LocalHouseholdRepository.self) private var repository
    @State private var search = ""
    @State private var addingFunction = false
    @State private var createdFunction: UUID?
    @State private var startEntry: MoiEntryStart?

    var body: some View {
        let functions = repository.moiFunctionRecords
        let entries = repository.moiEntryRecords
        let ledger = repository.moiLedger
        let shownFunctions = functions.filter { MoiRules.matches(search, function: $0) }
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if functions.isEmpty && search.isEmpty {
                    emptyState
                } else {
                    if search.isEmpty {
                        MoiOverviewCard(entries: entries, ledger: ledger)
                        upcoming(MoiRules.upcoming(ledger, today: HouseholdDay(.now).key))
                    } else {
                        peopleMatches(ledger.filter { MoiRules.matches(search, person: $0.person) })
                    }
                    functionList(shownFunctions, entries: entries)
                    NavigationLink { MoiPeopleView() } label: {
                        MoiLinkRow(title: "People & give-back",
                                   detail: "\(ledger.count) \(ledger.count == 1 ? "person" : "people") · \(ledger.filter(\.owesReturn).count) to give back",
                                   symbol: "person.2")
                    }.buttonStyle(.plain).accessibilityIdentifier("moi.people")
                }
                Label("Your moi notebook stays on this device and in your backups. It is not shared through family iCloud sync.",
                      systemImage: "lock")
                    .font(.footnote).foregroundStyle(.secondary)
            }.padding(20).frame(maxWidth: 900).frame(maxWidth: .infinity)
        }
        .background(AppTheme.canvas).tint(AppTheme.accent)
        .navigationTitle("Moi notebook").navigationBarTitleDisplayMode(.inline)
        .searchable(text: $search, prompt: "Name, village or function")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Add function", systemImage: "plus") { addingFunction = true }
                    .accessibilityIdentifier("moi.addFunction")
            }
        }
        // A new function goes straight into writing its first moi.
        .sheet(isPresented: $addingFunction, onDismiss: {
            if let id = createdFunction { startEntry = MoiEntryStart(id: id) }
            createdFunction = nil
        }) { MoiFunctionEditor { createdFunction = $0 } }
        .sheet(item: $startEntry) { MoiQuickEntryView(functionID: $0.id) }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 14) {
            FeatureIllustration(symbol: "gift", size: 56)
            Text("Start your moi notebook").font(AppTheme.sectionTitle)
            Text("Add a function you are hosting to write down moi as it comes in, or one you attended to remember what you gave.")
                .font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Button("Add function", systemImage: "plus") { addingFunction = true }
                .hearthGlassButton(prominent: true).accessibilityIdentifier("moi.empty.addFunction")
        }.padding(22).frame(maxWidth: .infinity, alignment: .leading)
            .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius))
    }

    @ViewBuilder private func upcoming(_ rows: [MoiLedgerRow]) -> some View {
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("Coming up").font(.headline).accessibilityAddTraits(.isHeader)
                VStack(spacing: 0) {
                    ForEach(rows.prefix(5)) { row in
                        NavigationLink { MoiPersonView(personID: row.id) } label: { MoiPersonRow(row: row, showsNextFunction: true) }
                            .buttonStyle(.plain).accessibilityIdentifier("moi.upcoming.\(row.person.name)")
                        if row.id != rows.prefix(5).last?.id { Divider().padding(.leading, 16) }
                    }
                }.background(AppTheme.surface, in: RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius))
            }
        }
    }

    @ViewBuilder private func peopleMatches(_ rows: [MoiLedgerRow]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("People").font(.headline).accessibilityAddTraits(.isHeader)
            if rows.isEmpty {
                Text("No one by that name or village.").font(.subheadline).foregroundStyle(.secondary)
            } else {
                VStack(spacing: 0) {
                    ForEach(rows) { row in
                        NavigationLink { MoiPersonView(personID: row.id) } label: { MoiPersonRow(row: row, showsNextFunction: false) }
                            .buttonStyle(.plain).accessibilityIdentifier("moi.person.\(row.person.name)")
                        if row.id != rows.last?.id { Divider().padding(.leading, 16) }
                    }
                }.background(AppTheme.surface, in: RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius))
            }
        }
    }

    private func functionList(_ functions: [MoiFunctionRecord], entries: [MoiEntryRecord]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Functions").font(.headline).accessibilityAddTraits(.isHeader)
            if functions.isEmpty {
                Text("No matching functions.").font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(functions) { function in
                NavigationLink { MoiFunctionView(functionID: function.id) } label: {
                    MoiFunctionRow(function: function, summary: MoiRules.summary(entries.filter { $0.functionID == function.id }))
                }.buttonStyle(.plain).accessibilityIdentifier("moi.function.\(function.name)")
            }
        }
    }
}

private struct MoiEntryStart: Identifiable { let id: UUID }

private struct MoiOverviewCard: View {
    let entries: [MoiEntryRecord]
    let ledger: [MoiLedgerRow]
    @Environment(\.dynamicTypeSize) private var typeSize
    var body: some View {
        let received = MoiRules.totals(entries.filter(\.received))
        let given = MoiRules.totals(entries.filter { !$0.received })
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 14)) : AnyLayout(HStackLayout(alignment: .top, spacing: 14))
        VStack(alignment: .leading, spacing: 14) {
            layout {
                total("Received", received)
                total("Given", given)
            }
            let owing = ledger.filter(\.owesReturn).count
            Label(owing == 0 ? "Nothing waiting to be given back." : "\(owing) \(owing == 1 ? "person" : "people") to give back to.",
                  systemImage: "arrow.uturn.backward")
                .font(.subheadline).accessibilityIdentifier("moi.overview.owing")
        }.padding(20).frame(maxWidth: .infinity, alignment: .leading)
            .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius))
    }
    private func total(_ title: String, _ totals: [String: Int]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
            Text(totals.isEmpty ? "—" : MoiRules.moneyList(totals)).font(.title2.weight(.semibold)).monospacedDigit()
                .fixedSize(horizontal: false, vertical: true)
        }.frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine).accessibilityIdentifier("moi.overview.\(title.lowercased())")
    }
}

struct MoiFunctionRow: View {
    let function: MoiFunctionRecord
    let summary: MoiFunctionSummary
    @Environment(\.dynamicTypeSize) private var typeSize
    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            if !typeSize.isAccessibilitySize { FeatureIllustration(symbol: function.kind.symbol, size: 44) }
            VStack(alignment: .leading, spacing: 5) {
                Text(function.name).font(.headline)
                Text([MoiRules.dayLabel(function.day), function.place].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(.secondary)
                Text(function.hostedByUs ? "We hosted · received" : "We attended · given")
                    .font(.caption.weight(.semibold)).foregroundStyle(AppTheme.accent)
                if typeSize.isAccessibilitySize { amounts.frame(maxWidth: .infinity, alignment: .leading) }
            }
            if !typeSize.isAccessibilitySize {
                Spacer(minLength: 8)
                amounts
            }
        }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius))
            .contentShape(Rectangle()).accessibilityElement(children: .combine)
    }
    private var amounts: some View {
        VStack(alignment: typeSize.isAccessibilitySize ? .leading : .trailing, spacing: 4) {
            Text(summary.totals.isEmpty ? "—" : MoiRules.moneyList(summary.totals)).font(.subheadline.weight(.semibold)).monospacedDigit()
            Text("\(summary.count) \(summary.count == 1 ? "entry" : "entries")").font(.caption).foregroundStyle(.secondary)
        }.multilineTextAlignment(typeSize.isAccessibilitySize ? .leading : .trailing)
    }
}

struct MoiPersonRow: View {
    let row: MoiLedgerRow
    let showsNextFunction: Bool
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(row.person.name).font(.headline)
                let place = [row.person.village, row.person.relation].filter { !$0.isEmpty }.joined(separator: " · ")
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

struct MoiLinkRow: View {
    let title: String
    let detail: String
    let symbol: String
    var body: some View {
        HStack(spacing: 14) {
            FeatureIllustration(symbol: symbol, size: 44)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }.fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary).accessibilityHidden(true)
        }.padding(16).frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
            .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius))
            .contentShape(Rectangle()).accessibilityElement(children: .combine)
    }
}
