import SwiftUI

/// One function's moi register: totals, fast entry, notebook typing and an export the person triggers.
struct MoiRegisterView: View {
    let functionID: UUID
    @Environment(LocalHouseholdRepository.self) private var repository
    @Environment(\.dismiss) private var dismiss
    @State private var entering = false
    @State private var importing = false
    @State private var editingEntry: MoiEntry?
    @State private var search = ""
    @State private var onlyToCheck = false
    @State private var error: String?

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
        let shown = Array(entries.enumerated()).filter { _, entry in
            (!onlyToCheck || entry.isIncomplete)
                && (search.isEmpty || entry.contactID.flatMap { people[$0] }.map { MoiRules.matches(search, person: $0) } == true)
        }
        return ScrollView {
            MoiLockGate {
                VStack(alignment: .leading, spacing: 16) {
                    header(function, summary: summary)
                    HStack(spacing: 10) {
                        Button { entering = true } label: {
                            Label(function.hostedByUs ? "Write moi received" : "Write moi given", systemImage: "square.and.pencil")
                                .font(.headline).frame(maxWidth: .infinity, minHeight: 44)
                        }.hearthGlassButton(prominent: true).accessibilityIdentifier("moi.addEntry")
                        Button { importing = true } label: {
                            Label("From notebook", systemImage: "book.pages").frame(minHeight: 44)
                        }.hearthGlassButton().accessibilityIdentifier("moi.notebook")
                    }
                    if summary.incomplete > 0 {
                        Toggle("Only entries to check (\(summary.incomplete))", isOn: $onlyToCheck).accessibilityIdentifier("moi.onlyToCheck")
                    }
                    if entries.isEmpty {
                        Text(function.hostedByUs ? "Write each moi as it comes in. Entries are numbered in the order you write them."
                                                 : "Write what you gave so you remember it when they host.")
                            .font(.subheadline).foregroundStyle(.secondary)
                    } else if shown.isEmpty {
                        Text("No one matches.").font(.subheadline).foregroundStyle(.secondary)
                    } else {
                        VStack(spacing: 0) {
                            ForEach(shown, id: \.element.id) { index, entry in
                                let person = entry.contactID.flatMap { people[$0] }
                                Button { editingEntry = repository.moiEntries.first { $0.id == entry.id } } label: {
                                    MoiEntryRow(number: index + 1, entry: entry, person: person, status: statuses[entry.id])
                                }.buttonStyle(.plain).accessibilityIdentifier("moi.entry.\(person?.name ?? "Unknown")")
                                    .contextMenu {
                                        if entry.received {
                                            Button(entry.settled ? "Mark not given back" : "Mark as given back", systemImage: "arrow.uturn.left") {
                                                do { try repository.setMoiSettled(entry.id, settled: !entry.settled) } catch { self.error = userFacingError(error) }
                                            }
                                        }
                                    }
                                if entry.id != shown.last?.element.id { Divider().padding(.leading, 16) }
                            }
                        }.background(AppTheme.surface, in: RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius))
                    }
                }
            }.padding(20).frame(maxWidth: 900).frame(maxWidth: .infinity)
        }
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
        .sheet(isPresented: $entering) { MoiQuickEntryView(functionID: function.id) }
        .sheet(isPresented: $importing) { MoiNotebookImportView(functionID: function.id) }
        .sheet(item: $editingEntry) { MoiQuickEntryView(functionID: function.id, entry: $0) }
        .saveError($error)
    }

    private func header(_ function: FunctionRecord, summary: MoiFunctionSummary) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(function.name).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            Text(summary.totals.isEmpty ? MoiRules.money(0, currency: function.currency) : MoiRules.moneyList(summary.totals))
                .font(.largeTitle.weight(.semibold)).monospacedDigit().contentTransition(.numericText())
                .accessibilityIdentifier("moi.function.total")
            Text(summaryLine(summary)).font(.subheadline).foregroundStyle(.secondary)
                .accessibilityIdentifier("moi.function.count")
            if !summary.giftValues.isEmpty {
                Text("Gifts worth about \(MoiRules.moneyList(summary.giftValues))").font(.caption).foregroundStyle(.secondary)
            }
        }.functionCard(padding: 20)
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
                    if let status, entry.received { Text(status.label) }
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
