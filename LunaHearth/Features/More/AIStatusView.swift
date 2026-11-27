import SwiftUI

struct AIStatusView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var diagnostics: [AIRequestDiagnostic] = []
    @State private var snapshot: AIStatusSnapshot?
    private let service: any AIStatusProviding = AppleAIStatusService()
    @AppStorage(CloudReceiptReading.settingKey) private var cloudReceipts = false

    var body: some View {
        SettingsDetailPage(title: "AI Status", subtitle: "Know what’s running on your device.", symbol: "sparkles", accent: AppTheme.slate) {
            #if RECEIPT_DEBUG
            NavigationLink("Receipt debug · Developer", destination: ReceiptDebugView())
                .accessibilityIdentifier("aiStatus.receiptDebug")
            #endif
            if let snapshot {
                SettingsDetailCard(title: "Apple Intelligence", symbol: "brain", accent: AppTheme.slate) {
                    Label(snapshot.availability.title, systemImage: snapshot.availability == .ready ? "checkmark.circle.fill" : "info.circle")
                        .font(.headline).accessibilityIdentifier("aiStatus.availability")
                    Text(snapshot.availability.guidance).font(.subheadline).foregroundStyle(.secondary)
                    Button("Refresh status", systemImage: "arrow.clockwise") { refresh() }
                        .frame(minHeight: 44).accessibilityIdentifier("aiStatus.refresh")
                    Text("Checked \(snapshot.checkedAt.formatted(date: .omitted, time: .shortened))").font(.caption).foregroundStyle(.secondary)
                }
                SettingsDetailCard(title: "Your device & model", symbol: "cpu", accent: AppTheme.plum) {
                    detail("Device", snapshot.device)
                    detail("Software", snapshot.system)
                    detail("Model family", "Apple on-device Foundation Model")
                    detail("Exact model revision", "Not exposed by Apple’s public API")
                    Text("Apple updates the model with software releases. A newer iPhone does not by itself identify a different model revision.")
                        .font(.footnote).foregroundStyle(.secondary)
                    DisclosureGroup("Technical details") {
                        detail("Hardware identifier", snapshot.hardware)
                        detail("App model selection", "SystemLanguageModel.default")
                        Text("The hardware identifier is Apple’s internal device code, not the retail iPhone generation.").font(.caption).foregroundStyle(.secondary)
                    }.font(.subheadline)
                }
                SettingsDetailCard(title: "Pantry photos & receipts", symbol: "camera.viewfinder", accent: AppTheme.sage) {
                    Label(snapshot.pantryMode, systemImage: snapshot.imageAIReady ? "sparkles" : "text.viewfinder")
                        .font(.headline).accessibilityIdentifier("aiStatus.pantryMode")
                    Text(snapshot.imageAIReady
                        ? "Kitchen photos can use on-device image AI. If it fails, the scan falls back to readable product labels. Every suggestion needs review."
                        : "Kitchen photos use readable product labels. Full photo AI needs iOS 27, available Apple Intelligence and image-input support. You can always add missed items manually.")
                        .font(.subheadline).foregroundStyle(.secondary)
                    Text("Receipts use Apple Vision followed by on-device AI extraction when available. If AI cannot finish or validate its output, a standard scan is used.")
                        .font(.subheadline).foregroundStyle(.secondary)
                    Text("This shows current capability, not the result of your last scan. Each scan tells you which method it used.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                if CloudReceiptReading.isOffered {
                    SettingsDetailCard(title: "Hard receipts", symbol: "icloud.and.arrow.up", accent: AppTheme.slate) {
                        Toggle("Use Apple Private Cloud Compute", isOn: $cloudReceipts)
                            .frame(minHeight: 44).accessibilityIdentifier("aiStatus.pccReceipts")
                        Text("When a receipt still doesn't add up after reading it on your iPhone, Nam Illam can send the receipt's item and total lines (not the photo, and not card, payment or member lines) to Apple's larger model on Private Cloud Compute. Apple runs it on its own servers, doesn't keep the text and can't see it. Its answer is used only if it adds up to the totals printed on the receipt, and you still review every item.")
                            .font(.subheadline).foregroundStyle(.secondary)
                        Text("Needs an internet connection and Apple Intelligence. Apple sets a daily limit per iCloud account; after that, receipts are read on your iPhone only.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                SettingsDetailCard(title: "Last AI results on this device", symbol: "stethoscope", accent: AppTheme.slate) {
                    Text("Try the action that failed, then refresh this screen. These checks distinguish a model failure from a generated answer that needs correction.").font(.subheadline)
                    if diagnostics.isEmpty {
                        Text("No recorded requests yet.").font(.subheadline).foregroundStyle(.secondary)
                    }
                    ForEach(diagnostics) { result in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(result.feature.title).font(.subheadline.weight(.semibold))
                            Text(result.failure?.message ?? "Generation completed. This does not verify the accuracy of its answer.")
                                .font(.subheadline).foregroundStyle(.secondary)
                            Text(result.checkedAt.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(.secondary)
                        }.accessibilityElement(children: .combine)
                    }
                    Text("Only the feature, time and result category are kept locally. No prompts, photos, ingredient names, responses or raw errors are recorded here or sent to us.")
                        .font(.footnote).foregroundStyle(.secondary)
                    if !diagnostics.isEmpty {
                        Button("Clear diagnostic results") { AIRequestDiagnostics.clear(); refresh() }
                            .frame(minHeight: 44).accessibilityIdentifier("aiStatus.clearDiagnostics")
                    }
                }.accessibilityIdentifier("aiStatus.lastResults")
                SettingsDetailCard(title: "Review AI results", symbol: "exclamationmark.triangle", accent: AppTheme.clay) {
                    Text("On-device processing does not guarantee accuracy. AI can misidentify products, miss details or suggest unsuitable ingredients. Review results before saving or acting on them. Nam Illam does not verify food safety or allergens.").font(.subheadline)
                }
                SettingsDetailCard(title: "Private by design", symbol: "lock.shield", accent: AppTheme.sage) {
                    Text(CloudReceiptReading.isOn() && cloudReceipts
                        ? "Nam Illam uses on-device AI. Only if you turned on Private Cloud Compute above, a receipt that doesn't add up can be read by Apple's model on Private Cloud Compute. No other cloud AI is used."
                        : "Nam Illam uses on-device AI. Cloud AI and Private Cloud Compute are not used.").font(.subheadline)
                    Text("Checking status does not send photos or household data, run a model prompt, or enable Apple Intelligence. Your optional iCloud household sync is separate.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            } else { ProgressView("Checking this device…") }
        }
        .task { refresh() }
        .onChange(of: scenePhase) { _, phase in if phase == .active { refresh() } }
    }
    private func refresh() { snapshot = service.status(); diagnostics = AIRequestDiagnostics.latest() }
    private func detail(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.subheadline.weight(.medium)).textSelection(.enabled)
        }.frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
    }
}
