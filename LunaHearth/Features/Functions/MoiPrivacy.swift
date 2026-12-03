import LocalAuthentication
import SwiftUI
import UserNotifications

enum MoiSettings {
    static let ruleKey = "functions.giveBackRule"
    static let extraKey = "functions.giveBackExtra"
    static let lockKey = "functions.moiLock"
    static let remindersKey = "functions.moiReminders"
    static let recorderKey = "functions.recorder"
}

/// Unlocked moi stays visible until the app goes to the background. One shared, main-actor
/// value on purpose: a single unlock covers every moi screen, and backgrounding locks them all.
@MainActor @Observable final class MoiUnlock {
    static let shared = MoiUnlock()
    var unlocked = false

    func unlock() async -> Bool {
        let context = LAContext()
        var problem: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &problem) else { return false }
        do {
            unlocked = try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Show gift amounts")
        } catch { unlocked = false }
        return unlocked
    }
}

/// Hides moi amounts behind Face ID, Touch ID or the passcode when the family turned the lock on.
struct MoiLockGate<Content: View>: View {
    @AppStorage(MoiSettings.lockKey) private var lockOn = false
    @Environment(\.scenePhase) private var scenePhase
    /// True when the gate fills a whole screen rather than sitting inside a padded scroll view.
    var standalone = false
    @ViewBuilder var content: Content

    var body: some View {
        Group {
            if !lockOn || MoiUnlock.shared.unlocked {
                content
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "lock").font(.largeTitle).foregroundStyle(AppTheme.accent).accessibilityHidden(true)
                    Text("Gifts are locked").font(.headline)
                    Text("Unlock to see names and amounts.").font(.subheadline).foregroundStyle(.secondary)
                    Button("Unlock", systemImage: "faceid") { Task { _ = await MoiUnlock.shared.unlock() } }
                        .hearthGlassButton(prominent: true).accessibilityIdentifier("moi.unlock")
                }.frame(maxWidth: .infinity).functionCard(padding: 24)
                    .padding(standalone ? 20 : 0).frame(maxWidth: 640)
                    .frame(maxWidth: .infinity, maxHeight: standalone ? .infinity : nil, alignment: .top)
                    .background(standalone ? AppTheme.canvas : .clear)
            }
        }
        .onChange(of: scenePhase) { _, phase in if phase == .background { MoiUnlock.shared.unlocked = false } }
    }
}

/// Opt-in local reminders before the function of someone we owe moi. Never shows amounts.
enum MoiReminders {
    static let prefix = "moi.function."
    static let daysBefore = 3

    static func reschedule(_ rows: [MoiLedgerRow]) async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
        center.removePendingNotificationRequests(withIdentifiers: pending)
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return }
        for row in rows.prefix(20) {
            guard let day = row.person.nextFunctionDay, let date = ShoppingEntryRules.date(for: day),
                  let fire = Calendar.current.date(byAdding: .day, value: -daysBefore, to: Calendar.current.startOfDay(for: date))
                    .flatMap({ Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: $0) }), fire > .now else { continue }
            let content = UNMutableNotificationContent()
            content.title = row.person.nextFunctionName.isEmpty ? "\(row.person.name)'s function" : "\(row.person.name) · \(row.person.nextFunctionName)"
            content.body = "On \(MoiRules.dayLabel(day)). Open Functions to see your gift notes."
            let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
            let request = UNNotificationRequest(identifier: prefix + row.id.uuidString, content: content,
                                                trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false))
            try? await center.add(request)
        }
    }

    static func turnOff() async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
        center.removePendingNotificationRequests(withIdentifiers: pending)
    }
}

struct FunctionSettingsView: View {
    @Environment(LocalHouseholdRepository.self) private var repository
    @AppStorage(MoiSettings.ruleKey) private var rule = GiveBackRule.same.rawValue
    @AppStorage(MoiSettings.extraKey) private var extra = 100
    @AppStorage(MoiSettings.lockKey) private var lockOn = false
    @AppStorage(MoiSettings.remindersKey) private var remindersOn = false
    @AppStorage(MoiSettings.recorderKey) private var recorder = ""
    @State private var status: String?

    var body: some View {
        Form {
            Section {
                Picker("Suggest", selection: $rule) {
                    ForEach(GiveBackRule.allCases) { Text($0.label).tag($0.rawValue) }
                }.pickerStyle(.inline).labelsHidden().accessibilityIdentifier("functions.settings.rule")
                if rule == GiveBackRule.plusFixed.rawValue {
                    Stepper("Add \(extra)", value: $extra, in: 0...100_000, step: 50).accessibilityIdentifier("functions.settings.extra")
                }
            } header: { Text("Giving back") } footer: {
                Text("Used for the suggestion on each person. You always decide what to give.")
            }
            Section {
                Toggle("Lock gifts with Face ID", isOn: Binding(get: { lockOn }, set: setLock))
                    .accessibilityIdentifier("functions.settings.lock")
            } footer: { Text("Gift names and amounts need Face ID, Touch ID or your passcode each time you open the app.") }
            Section {
                Toggle("Remind me before their functions", isOn: Binding(get: { remindersOn }, set: setReminders))
                    .accessibilityIdentifier("functions.settings.reminders")
            } footer: { Text("Three days before the function of someone you still owe a gift. Reminders show the name and function only, never amounts.") }
            if !repository.members.isEmpty {
                Section {
                    Picker("Written on this phone by", selection: $recorder) {
                        Text("Not shown").tag("")
                        ForEach(repository.members) { Text($0.displayName).tag($0.displayName) }
                    }.accessibilityIdentifier("functions.settings.recorder")
                } footer: { Text("Shown on each gift entry, so two people writing at the same function can tell whose is whose.") }
            }
            if let status { Section { Text(status).font(.footnote) } }
        }
        .scrollContentBackground(.hidden).hearthCanvas(AppTheme.canvas).tint(AppTheme.accent)
        .navigationTitle("Gift settings").navigationBarTitleDisplayMode(.inline)
    }

    private func setLock(_ on: Bool) {
        guard on else { lockOn = false; return }
        Task {
            // Confirm the person can unlock before hiding anything.
            if await MoiUnlock.shared.unlock() { lockOn = true; status = nil }
            else { status = "Face ID or a passcode is needed to lock gifts. Set one up in Settings." }
        }
    }

    private func setReminders(_ on: Bool) {
        remindersOn = on
        Task {
            guard on else { await MoiReminders.turnOff(); return }
            let allowed = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
            if !allowed { remindersOn = false; status = "Notifications are off. Allow Nam Illam notifications in Settings, then turn this on."; return }
            await MoiReminders.reschedule(MoiRules.upcoming(repository.moiLedger.filter(\.owesReturn), today: HouseholdDay(.now).key))
        }
    }
}
