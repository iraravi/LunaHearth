import Charts
import SwiftUI

/// One function's moi register: totals, a quick read of the amounts, fast entry, notebook
/// typing, sorting and filters, and an export the person triggers.
struct MoiRegisterView: View {
    let functionID: UUID
    @Environment(LocalHouseholdRepository.self) private var repository
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @AppStorage("functions.moiSort") private var sortRaw = MoiSort.written.rawValue
    @AppStorage("functions.moiInsights") private var showInsights = false
    @State private var entering = false
    @State private var importing = false
    @State private var editingEntry: MoiEntry?
    @State private var deleting: MoiEntryRecord?
    @State private var search = ""
    @State private var filter = MoiFilter.all
    @State private var width: CGFloat = 0
    @State private var error: String?

    private var sort: MoiSort { MoiSort(rawValue: sortRaw) ?? .written }
    private var wide: Bool { FunctionLayout.isWide(width: width, accessibilityText: typeSize.isAccessibilitySize) }

    var body: some View {
        if let model = repository.function(functionID) {
            content(FunctionRecord(model))
        } else {
            ContentUnavailableView("This function was removed", systemImage: "gift")
                .background(AppTheme.canvas)
                .onAppear { dismiss() }
        }
    }

    private func content(_ function: FunctionRecord) -> some View {
        let all = repository.moiEntryRecords
        let entries = all.filter { $0.functionID == function.id }
        let statuses = MoiRules.returnStatuses(all)
        let people = Dictionary(uniqueKeysWithValues: repository.contactRecords.map { ($0.id, $0) })
        let summary = MoiRules.summary(entries)
        let searched = MoiRules.numbered(entries).filter { row in
            search.isEmpty || row.entry.contactID.flatMap { people[$0] }.map { MoiRules.matches(search, person: $0) } == true
        }
        let groups = MoiRules.arrange(searched, filter: filter, sort: sort, statuses: statuses, people: people)
        return MoiLockGate(standalone: true) {
            List {
                Section {
                    top(function, entries: entries, summary: summary, people: people)
                    if !entries.isEmpty { controls(function, entries: searched.map(\.entry), statuses: statuses) }
                }
                .listRowBackground(Color.clear).listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))

                if entries.isEmpty {
                    Section {
                        Text(function.hostedByUs ? "Write each moi as it comes in. Entries are numbered in the order you write them."
                                                 : "Write what you gave so you remember it when they host.")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }.listRowBackground(Color.clear)
                } else if groups.isEmpty {
                    Section {
                        Text(search.isEmpty ? "Nothing here with this filter." : "No one matches.")
                            .font(.subheadline).foregroundStyle(.secondary)
                            .accessibilityIdentifier("moi.register.noMatch")
                    }.listRowBackground(Color.clear)
                }
                ForEach(groups) { group in
                    Section {
                        ForEach(group.rows) { row in entryRow(row, people: people, statuses: statuses) }
                    } header: {
                        if !group.title.isEmpty {
                            HStack {
                                Text("\(group.title) · \(group.rows.count)")
                                Spacer()
                                Text(MoiRules.moneyList(group.totals)).monospacedDigit()
                            }.accessibilityElement(children: .combine)
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .listSectionSpacing(.compact)
            .scrollContentBackground(.hidden)
            // Default margins on narrow screens keep rows clear of system chrome such as the Duo side rail.
            .contentMargins(.horizontal, wide ? max(20, (width - 1000) / 2) : nil, for: .scrollContent)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .background(AppTheme.canvas).tint(AppTheme.accent)
        .navigationTitle(function.hostedByUs ? "Moi received" : "Moi given").navigationBarTitleDisplayMode(.inline)
        .searchable(text: $search, prompt: "Name, village or phone")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                if let sheet = repository.moiExportSheet(for: function.id), !sheet.rows.isEmpty {
                    Menu {
                        ShareLink(item: MoiPDFExport(sheet: sheet), preview: SharePreview(sheet.title)) {
                            Label("Share as PDF", systemImage: "doc.richtext")
                        }.accessibilityIdentifier("moi.export.pdf")
                        ShareLink(item: MoiCSVExport(sheet: sheet), preview: SharePreview(sheet.title)) {
                            Label("Share as spreadsheet (CSV)", systemImage: "tablecells")
                        }.accessibilityIdentifier("moi.export.csv")
                    } label: {
                        Label("Export", systemImage: "square.and.arrow.up")
                    }.accessibilityIdentifier("moi.export")
                }
            }
        }
        .sheet(isPresented: $entering) { MoiQuickEntryView(functionID: function.id).presentationSizing(.page) }
        .sheet(isPresented: $importing) { MoiNotebookImportView(functionID: function.id).presentationSizing(.page) }
        .sheet(item: $editingEntry) { MoiQuickEntryView(functionID: function.id, entry: $0).presentationSizing(.page) }
        .confirmationDialog("Delete this moi entry?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                            titleVisibility: .visible, presenting: deleting) { entry in
            Button("Delete entry", role: .destructive) {
                do { try repository.deleteMoiEntry(entry.id) } catch { self.error = userFacingError(error) }
            }
        } message: { entry in
            Text(entry.received ? "This cannot be undone." : "If you added it to this function's spending, that line goes too.")
        }
        .saveError($error)
    }

    // MARK: Top of the register

    @ViewBuilder
    private func top(_ function: FunctionRecord, entries: [MoiEntryRecord], summary: MoiFunctionSummary,
                     people: [UUID: ContactRecord]) -> some View {
        let insight = entries.count >= 2 ? MoiRules.insight(entries, people: people, currency: function.currency) : nil
        if wide {
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 12) {
                    header(function, summary: summary)
                    actions(function)
                }.frame(maxWidth: .infinity)
                if let insight { insightCard(insight).frame(maxWidth: .infinity) }
            }
        } else {
            VStack(alignment: .leading, spacing: 12) {
                header(function, summary: summary)
                actions(function)
                if let insight { insightCard(insight) }
            }
        }
    }

    private func header(_ function: FunctionRecord, summary: MoiFunctionSummary) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(function.name).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            Text(summary.totals.isEmpty ? MoiRules.money(0, currency: function.currency) : MoiRules.moneyList(summary.totals))
                .font(.largeTitle.weight(.semibold)).monospacedDigit().contentTransition(.numericText())
                .lineLimit(2).minimumScaleFactor(0.6)
                .accessibilityIdentifier("moi.function.total")
            Text(summaryLine(summary)).font(.subheadline).foregroundStyle(.secondary)
                .accessibilityIdentifier("moi.function.count")
            if !summary.giftValues.isEmpty {
                Text("Gifts worth about \(MoiRules.moneyList(summary.giftValues))").font(.caption).foregroundStyle(.secondary)
            }
        }.functionCard(padding: 20)
    }

    private func actions(_ function: FunctionRecord) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) { writeButton(function); notebookButton(fill: false) }
            VStack(spacing: 10) { writeButton(function); notebookButton(fill: true) }
        }
    }

    private func writeButton(_ function: FunctionRecord) -> some View {
        Button { entering = true } label: {
            Label(function.hostedByUs ? "Write moi received" : "Write moi given", systemImage: "square.and.pencil")
                .font(.headline).frame(maxWidth: .infinity, minHeight: 44)
        }.hearthGlassButton(prominent: true).accessibilityIdentifier("moi.addEntry")
    }

    private func notebookButton(fill: Bool) -> some View {
        Button { importing = true } label: {
            Label(fill ? "From notebook" : "Notebook", systemImage: "book.pages").labelStyle(.titleAndIcon).lineLimit(1)
                .frame(maxWidth: fill ? .infinity : nil, minHeight: 44)
        }.hearthGlassButton().fixedSize(horizontal: !fill, vertical: false)
            .accessibilityLabel("From notebook").accessibilityIdentifier("moi.notebook")
    }

    private func insightCard(_ insight: MoiInsight) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Button { withAnimation { showInsights.toggle() } } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Label("At a glance", systemImage: "chart.bar.xaxis").font(.headline)
                        if !showInsights, let line = glanceLine(insight) {
                            Text(line).font(.subheadline).monospacedDigit().foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    Image(systemName: "chevron.down").rotationEffect(.degrees(showInsights ? 0 : -90))
                        .font(.footnote.weight(.semibold)).foregroundStyle(.secondary).accessibilityHidden(true)
                }.frame(minHeight: 44).contentShape(Rectangle())
            }.buttonStyle(.plain)
                .accessibilityValue(showInsights ? "Shown" : "Hidden")
                .accessibilityIdentifier("moi.insights.toggle")
            if showInsights {
                let columns = [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 220 : 130), spacing: 10, alignment: .topLeading)]
                LazyVGrid(columns: columns, alignment: .leading, spacing: 10) {
                    stat("Givers", "\(insight.people)" + (insight.unknown > 0 ? " + \(insight.unknown) unknown" : ""))
                    if let average = insight.average { stat("Average", MoiRules.money(average, currency: insight.currency)) }
                    if let largest = insight.largest { stat("Largest", MoiRules.money(largest, currency: insight.currency)) }
                    if let common = insight.common { stat("Most often", MoiRules.money(common, currency: insight.currency)) }
                }
                if insight.bands.count > 1 {
                    Chart(insight.bands) { band in
                        BarMark(x: .value("Entries", band.count), y: .value("Amount", band.label), height: .fixed(14))
                            .foregroundStyle(AppTheme.accent)
                            .clipShape(UnevenRoundedRectangle(bottomTrailingRadius: 4, topTrailingRadius: 4))
                            .annotation(position: .trailing, spacing: 6) {
                                Text("\(band.count)").font(.caption.weight(.semibold)).monospacedDigit().foregroundStyle(.primary)
                            }
                            .accessibilityLabel(band.label)
                            .accessibilityValue("\(band.count) \(band.count == 1 ? "entry" : "entries")")
                    }
                    .chartXAxis(.hidden)
                    .chartYAxis { AxisMarks { AxisValueLabel().font(.caption).foregroundStyle(Color.secondary) } }
                    .frame(height: CGFloat(insight.bands.count) * 30)
                    .accessibilityIdentifier("moi.insights.chart")
                }
                if !insight.places.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Most from").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        ForEach(insight.places.prefix(3)) { place in
                            HStack {
                                Text(place.place).font(.subheadline)
                                Text("· \(place.count)").font(.subheadline).foregroundStyle(.secondary)
                                Spacer()
                                Text(MoiRules.moneyList(place.totals)).font(.subheadline).monospacedDigit()
                            }.accessibilityElement(children: .combine)
                        }
                    }
                }
            }
        }.functionCard().accessibilityElement(children: .contain).accessibilityIdentifier("moi.insights")
    }

    /// The folded card still says the two numbers people ask about most.
    private func glanceLine(_ insight: MoiInsight) -> String? {
        let parts = [insight.average.map { "Average \(MoiRules.money($0, currency: insight.currency))" },
                     insight.largest.map { "largest \(MoiRules.money($0, currency: insight.currency))" }].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.headline).monospacedDigit().lineLimit(2).minimumScaleFactor(0.7)
        }.padding(10).frame(maxWidth: .infinity, alignment: .leading)
            .background(AppTheme.secondarySurface, in: RoundedRectangle(cornerRadius: 12))
            .accessibilityElement(children: .combine)
    }

    private func controls(_ function: FunctionRecord, entries: [MoiEntryRecord], statuses: [UUID: MoiReturnStatus]) -> some View {
        HStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(MoiFilter.available(received: function.hostedByUs)) { option in
                        let count = entries.filter { MoiRules.keeps($0, filter: option, statuses: statuses) }.count
                        if option == .all || count > 0 {
                            Button { filter = option } label: {
                                Text(option == .all ? option.label : "\(option.label) \(count)")
                                    .font(.subheadline.weight(filter == option ? .semibold : .regular))
                                    .padding(.horizontal, 12).frame(minHeight: 36)
                                    .background(filter == option ? AppTheme.accent.opacity(0.25) : AppTheme.surface, in: Capsule())
                            }.buttonStyle(.plain)
                                .accessibilityAddTraits(filter == option ? .isSelected : [])
                                .accessibilityIdentifier("moi.filter.\(option.rawValue)")
                        }
                    }
                }
            }
            Menu {
                Picker("Sort", selection: $sortRaw) {
                    ForEach(MoiSort.allCases) { Text($0.label).tag($0.rawValue) }
                }
            } label: {
                Label("Sort", systemImage: "arrow.up.arrow.down").labelStyle(.iconOnly)
                    .frame(width: 44, height: 44)
            }.accessibilityLabel("Sort, \(sort.label)").accessibilityIdentifier("moi.sort")
        }
    }

    private func entryRow(_ row: MoiNumberedEntry, people: [UUID: ContactRecord], statuses: [UUID: MoiReturnStatus]) -> some View {
        let entry = row.entry
        let person = entry.contactID.flatMap { people[$0] }
        return Button { editingEntry = repository.moiEntries.first { $0.id == entry.id } } label: {
            MoiEntryRow(number: row.number, entry: entry, person: person, status: statuses[entry.id])
        }
        .buttonStyle(.plain)
        .listRowInsets(EdgeInsets())
        .listRowBackground(AppTheme.surface)
        .accessibilityIdentifier("moi.entry.\(person?.name ?? "Unknown")")
        .swipeActions(edge: .leading) {
            if entry.received {
                Button(entry.settled ? "Not given back" : "Given back", systemImage: "arrow.uturn.left") { toggleSettled(entry) }
                    .tint(AppTheme.accent)
            }
        }
        .swipeActions(edge: .trailing) {
            Button("Delete", systemImage: "trash", role: .destructive) { deleting = entry }
            Button("Edit", systemImage: "pencil") { editingEntry = repository.moiEntries.first { $0.id == entry.id } }
        }
        .contextMenu {
            Button("Edit", systemImage: "pencil") { editingEntry = repository.moiEntries.first { $0.id == entry.id } }
            if entry.received {
                Button(entry.settled ? "Mark not given back" : "Mark as given back", systemImage: "arrow.uturn.left") { toggleSettled(entry) }
            }
            Button("Delete", systemImage: "trash", role: .destructive) { deleting = entry }
        }
    }

    private func toggleSettled(_ entry: MoiEntryRecord) {
        do { try repository.setMoiSettled(entry.id, settled: !entry.settled) } catch { self.error = userFacingError(error) }
    }

    private func summaryLine(_ summary: MoiFunctionSummary) -> String {
        var parts = ["\(summary.count) \(summary.count == 1 ? "entry" : "entries")"]
        if summary.gifts > 0 { parts.append("\(summary.gifts) \(summary.gifts == 1 ? "gift" : "gifts")") }
        if summary.incomplete > 0 { parts.append("\(summary.incomplete) to check") }
        return parts.joined(separator: " · ")
    }
}

struct MoiEntryRow: View {
    let number: Int
    let entry: MoiEntryRecord
    let person: ContactRecord?
    var status: MoiReturnStatus?
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(number)").font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(.secondary)
                .frame(minWidth: 28, alignment: .trailing)
            VStack(alignment: .leading, spacing: 4) {
                Text(person?.name ?? "Unknown giver").font(.headline).foregroundStyle(person == nil ? .secondary : .primary)
                if let detail = person?.detail, !detail.isEmpty { Text(detail).font(.caption).foregroundStyle(.secondary) }
                if !entry.jointWith.isEmpty { Text("With \(entry.jointWith)").font(.caption).foregroundStyle(.secondary) }
                if !entry.notes.isEmpty { Text(entry.notes).font(.caption).foregroundStyle(.secondary).lineLimit(2) }
                HStack(spacing: 8) {
                    if entry.isIncomplete { Label("To check", systemImage: "exclamationmark.circle").foregroundStyle(AppTheme.clay) }
                    if let status, entry.received {
                        Label(status.label, systemImage: status == .givenBack ? "checkmark.circle" : (status == .partly ? "circle.lefthalf.filled" : "circle"))
                    }
                    if !entry.addedBy.isEmpty { Text("by \(entry.addedBy)") }
                }.font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 4) {
                if entry.amount > 0 {
                    Text(MoiRules.money(entry.amount, currency: entry.currency)).font(.subheadline.weight(.semibold)).monospacedDigit()
                }
                if !entry.gift.isEmpty {
                    Label(entry.gift, systemImage: "gift").font(.caption).foregroundStyle(AppTheme.accent)
                }
            }.multilineTextAlignment(.trailing)
        }.padding(.horizontal, 16).padding(.vertical, 12).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle()).accessibilityElement(children: .combine)
    }
}
