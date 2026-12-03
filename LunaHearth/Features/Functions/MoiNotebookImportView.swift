import PhotosUI
import SwiftUI
import Vision

/// Copy an old paper moi notebook: type or paste one entry per line, or read a photo of a
/// page on this device. Every line is shown for checking and nothing is saved until "Save".
struct MoiNotebookImportView: View {
    let functionID: UUID
    @Environment(LocalHouseholdRepository.self) private var repository
    @Environment(\.dismiss) private var dismiss
    @AppStorage(MoiSettings.recorderKey) private var recorder = ""
    @State private var text = ""
    @State private var lines: [MoiNotebookLine] = []
    @State private var skipped: Set<Int> = []
    @State private var reviewing = false
    @State private var photo: PhotosPickerItem?
    @State private var reading = false
    @State private var error: String?

    private var currency: String { repository.function(functionID)?.currencyCode ?? ExpenseRules.defaultCurrency }

    var body: some View {
        NavigationStack {
            Form {
                if reviewing { review } else { entry }
            }
            .scrollContentBackground(.hidden).hearthCanvas(AppTheme.canvas).tint(AppTheme.accent)
            .navigationTitle(reviewing ? "Check entries" : "From a notebook").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(reviewing ? "Back" : "Cancel") { if reviewing { reviewing = false } else { dismiss() } }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if reviewing {
                        Button("Save \(lines.count - skipped.count)") { save() }
                            .disabled(lines.count == skipped.count).accessibilityIdentifier("moi.notebook.save")
                    } else {
                        Button("Next") {
                            lines = MoiRules.parseNotebook(text, currency: currency); skipped = []; reviewing = true
                        }.disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty).accessibilityIdentifier("moi.notebook.next")
                    }
                }
            }
            .onChange(of: photo) { _, item in if let item { read(item) } }
            .saveError($error)
            #if DEBUG
            .modifier(UITestAppearance())
            #endif
        }
    }

    @ViewBuilder private var entry: some View {
        Section {
            TextEditor(text: $text).frame(minHeight: 220).font(.body.monospacedDigit())
                .accessibilityLabel("Notebook lines").accessibilityIdentifier("moi.notebook.text")
        } header: { Text("One entry per line") } footer: {
            Text("Name, village, amount, gift. For example:\nMurugan, Melur, 1001\nLakshmi, Madurai, 501, silver lamp")
        }
        let photoLabel = reading ? "Reading the page…" : "Read a photo of the page"
        Section {
            PhotosPicker(selection: $photo, matching: .images) {
                Label(photoLabel, systemImage: "text.viewfinder")
            }.disabled(reading).accessibilityIdentifier("moi.notebook.photo")
        } footer: {
            Text("Read on this phone; the photo is not kept or sent anywhere. Handwriting is often misread, so check every line.")
        }
    }

    @ViewBuilder private var review: some View {
        Section {
            ForEach($lines) { $line in
                VStack(alignment: .leading, spacing: 8) {
                    Text(line.source).font(.caption).foregroundStyle(.secondary)
                    TextField("Name", text: $line.draft.name).font(.headline).textInputAutocapitalization(.words)
                    HStack {
                        TextField("Village", text: $line.draft.village).textInputAutocapitalization(.words)
                        TextField("Amount", text: $line.draft.amount).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                            .frame(maxWidth: 110)
                    }
                    TextField("Gift", text: $line.draft.giftItem)
                    Toggle("Skip this line", isOn: Binding(get: { skipped.contains(line.id) },
                                                           set: { if $0 { skipped.insert(line.id) } else { skipped.remove(line.id) } }))
                        .font(.subheadline)
                    if line.draft.needsCheck { Label("Will be marked to check", systemImage: "exclamationmark.circle").font(.caption).foregroundStyle(AppTheme.clay) }
                }.padding(.vertical, 4).accessibilityIdentifier("moi.notebook.line.\(line.id)")
            }
        } footer: { Text("Lines without a name or amount are kept and marked to check.") }
    }

    private func read(_ item: PhotosPickerItem) {
        reading = true
        Task {
            defer { reading = false; photo = nil }
            do {
                guard let data = try await item.loadTransferable(type: Data.self) else { return }
                let found = try await MoiPageReader().text(in: data)
                if found.isEmpty { error = "No writing was found on that photo. Try a closer, brighter photo, or type the lines." }
                else { text = [text, found].filter { !$0.isEmpty }.joined(separator: "\n") }
            } catch { self.error = "That photo could not be read here. You can type the lines instead." }
        }
    }

    private func save() {
        let drafts = lines.filter { !skipped.contains($0.id) }.map { line in
            var draft = line.draft
            if draft.name.trimmingCharacters(in: .whitespaces).isEmpty || (draft.amount.isEmpty && draft.giftItem.isEmpty) { draft.needsCheck = true }
            return draft
        }
        do { try repository.saveMoiNotebook(drafts, functionID: functionID, addedBy: recorder); dismiss() }
        catch { self.error = userFacingError(error) }
    }
}

/// On-device text recognition for a notebook page. Nothing leaves the phone. An actor keeps
/// the blocking Vision work off the main actor.
actor MoiPageReader {
    func text(in data: Data) throws -> String {
        let image = try VisionReceiptScanner.image(data)
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        request.automaticallyDetectsLanguage = true
        try VNImageRequestHandler(cgImage: image).perform([request])
        let fragments = (request.results ?? []).compactMap { observation -> ReceiptTextFragment? in
            guard let text = observation.topCandidates(1).first?.string else { return nil }
            return ReceiptTextFragment(text: text, x: observation.boundingBox.midX, y: observation.boundingBox.midY,
                                       width: observation.boundingBox.width, height: observation.boundingBox.height,
                                       slope: (observation.topRight.y - observation.topLeft.y) / max(0.001, observation.topRight.x - observation.topLeft.x))
        }
        return ReceiptTextRows.assemble(fragments)
    }
}
