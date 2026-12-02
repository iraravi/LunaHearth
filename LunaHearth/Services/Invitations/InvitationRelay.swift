import CloudKit
import Foundation
import OSLog

/// Carries sealed invitation replies between iPhones (ADR-054). A reply record holds only a random
/// mailbox name and a sealed box; no names, function, phone numbers or answers are readable.
protocol InvitationRelay: Sendable {
    func send(_ sealed: Data, box: String, recordName: String) async throws
    func fetch(box: String) async throws -> [(recordName: String, sealed: Data)]
    func delete(_ recordNames: [String]) async throws
}

enum InvitationRelays {
    /// UI tests never reach iCloud.
    static var current: any InvitationRelay {
        ProcessInfo.processInfo.arguments.contains("--ui-testing") ? OfflineInvitationRelay() : CloudKitInvitationRelay()
    }
}

/// Accepts replies and holds nothing; used only by UI tests.
struct OfflineInvitationRelay: InvitationRelay {
    func send(_ sealed: Data, box: String, recordName: String) async throws {}
    func fetch(box: String) async throws -> [(recordName: String, sealed: Data)] { [] }
    func delete(_ recordNames: [String]) async throws {}
}

struct CloudKitInvitationRelay: InvitationRelay {
    static let recordType = "InviteReply"
    private var database: CKDatabase { CKContainer(identifier: "iCloud.com.neuralluna.lunahearth").publicCloudDatabase }

    func send(_ sealed: Data, box: String, recordName: String) async throws {
        guard InvitationReplyRules.isBox(box), sealed.count <= InvitationReplyRules.maxSealedBytes else { throw InvitationReplyError.unreadable }
        let record = CKRecord(recordType: Self.recordType, recordID: CKRecord.ID(recordName: recordName))
        record["box"] = box as CKRecordValue
        record["sealed"] = sealed as CKRecordValue
        let result = try await database.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys, atomically: true)
        if case .failure(let error) = result.saveResults[record.recordID] { throw error }
    }

    func fetch(box: String) async throws -> [(recordName: String, sealed: Data)] {
        guard InvitationReplyRules.isBox(box) else { return [] }
        let query = CKQuery(recordType: Self.recordType, predicate: NSPredicate(format: "box == %@", box))
        var found: [(recordName: String, sealed: Data)] = []
        var page = try await database.records(matching: query, desiredKeys: ["sealed"], resultsLimit: 200)
        while true {
            for (id, result) in page.matchResults {
                if case .success(let record) = result, let sealed = record["sealed"] as? Data { found.append((id.recordName, sealed)) }
            }
            guard let cursor = page.queryCursor, found.count < 2_000 else { break }
            page = try await database.records(continuingMatchFrom: cursor, desiredKeys: ["sealed"], resultsLimit: 200)
        }
        return found
    }

    func delete(_ recordNames: [String]) async throws {
        guard !recordNames.isEmpty else { return }
        for batch in stride(from: 0, to: recordNames.count, by: 200).map({ Array(recordNames[$0..<min($0 + 200, recordNames.count)]) }) {
            _ = try await database.modifyRecords(saving: [], deleting: batch.map { CKRecord.ID(recordName: $0) })
        }
    }
}

/// Collects sealed replies for the functions we host and puts them on the guest list.
@MainActor enum InvitationReplyInbox {
    private static let log = Logger(subsystem: "com.neuralluna.lunahearth", category: "InvitationReplies")
    private static var running = false

    /// Returns how many replies updated the guest list.
    @discardableResult static func collect(_ repository: LocalHouseholdRepository,
                                           relay: any InvitationRelay = CloudKitInvitationRelay()) async -> Int {
        guard !running else { return 0 }
        running = true
        defer { running = false }
        var applied = 0
        for box in repository.replyBoxes() {
            do {
                let found = try await relay.fetch(box: box.box)
                var done: [String] = []
                // Oldest first, so the newest answer from a guest is the one that stays.
                let replies = found.compactMap { item in
                    (try? InvitationReplyRules.open(item.sealed, box: box.box, privateKey: box.key)).map { (item.recordName, $0) }
                }.sorted { $0.1.sentAt < $1.1.sentAt }
                for (name, reply) in replies {
                    do { try repository.applyReply(reply, functionID: box.functionID); applied += 1; done.append(name) }
                    catch { log.error("A reply could not be applied: \(String(describing: error), privacy: .public)") }
                }
                // Boxes nobody can open are removed too, so nothing lingers.
                let unreadable = Set(found.map(\.recordName)).subtracting(replies.map(\.0))
                try await relay.delete(done + unreadable)
            } catch {
                log.info("Reply mailbox not checked: \(String(describing: error), privacy: .public)")
            }
        }
        return applied
    }
}

/// Remembers which reply this iPhone sent for an invitation, so changing the answer replaces it.
enum SentInvitationReplies {
    private static let key = "functions.sentInvitationReplies"

    static func recordName(for invitation: UUID, defaults: UserDefaults = .standard) -> String {
        var names = defaults.dictionary(forKey: key) as? [String: String] ?? [:]
        if let name = names[invitation.uuidString] { return name }
        let name = "reply-" + UUID().uuidString.lowercased()
        names[invitation.uuidString] = name
        defaults.set(names, forKey: key)
        return name
    }

    static func answer(for invitation: UUID, defaults: UserDefaults = .standard) -> Bool? {
        (defaults.dictionary(forKey: key + ".answers") as? [String: Bool])?[invitation.uuidString]
    }

    static func remember(_ coming: Bool, for invitation: UUID, defaults: UserDefaults = .standard) {
        var answers = defaults.dictionary(forKey: key + ".answers") as? [String: Bool] ?? [:]
        answers[invitation.uuidString] = coming
        defaults.set(answers, forKey: key + ".answers")
    }
}
