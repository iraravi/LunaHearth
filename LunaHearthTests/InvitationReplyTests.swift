import Foundation
import Testing
@testable import LunaHearth

/// Sealed replies through the iCloud relay update the host's guest list on their own (ADR-054).
@MainActor struct InvitationReplyTests {
    private func repo() throws -> LocalHouseholdRepository {
        let repo = LocalHouseholdRepository(container: try LocalStoreConfiguration.makeContainer(inMemory: true))
        try repo.createHousehold(name: "Home", owner: "Ravi", members: [])
        return repo
    }

    private func wedding(_ repo: LocalHouseholdRepository, day: String = "2027-01-20") throws -> UUID {
        var draft = FunctionDraft()
        draft.name = "Priya's wedding"; draft.hostedByUs = true; draft.showInCalendar = false
        draft.date = try #require(ShoppingEntryRules.date(for: day))
        return try repo.saveFunction(draft)
    }

    private func reply(_ name: String, village: String? = nil, phone: String? = nil, coming: Bool = true, people: Int = 3,
                       code: String? = nil, at seconds: TimeInterval = 1_000) -> InvitationReply {
        InvitationReply(name: name, village: village, phone: phone, coming: coming, people: people, code: code,
                        sentAt: Date(timeIntervalSince1970: seconds))
    }

    @Test func onlyTheHostCanOpenAReply() throws {
        let box = InvitationReplyRules.newBox(), key = InvitationReplyRules.newPrivateKey()
        let host = try #require(InvitationReplyRules.publicKey(for: key))
        #expect(InvitationReplyRules.isBox(box) && InvitationReplyRules.isPublicKey(host) && InvitationReplyRules.isCode(InvitationReplyRules.newCode()))
        #expect(InvitationReplyRules.newBox() != box, "Every function gets its own random mailbox")

        let answer = reply("Selvi", village: "Madurai", phone: "+91 98400 12345")
        let sealed = try InvitationReplyRules.seal(answer, box: box, hostKey: host)
        #expect(!String(decoding: sealed, as: UTF8.self).contains("Selvi"), "Nothing readable travels")
        #expect(try InvitationReplyRules.seal(answer, box: box, hostKey: host) != sealed, "A fresh one-time key every time")
        #expect(try InvitationReplyRules.open(sealed, box: box, privateKey: key) == answer)

        #expect(throws: InvitationReplyError.unreadable) { try InvitationReplyRules.open(sealed, box: box, privateKey: InvitationReplyRules.newPrivateKey()) }
        #expect(throws: InvitationReplyError.unreadable) { try InvitationReplyRules.open(sealed, box: InvitationReplyRules.newBox(), privateKey: key) }
        var tampered = sealed; tampered[tampered.count - 1] ^= 1
        #expect(throws: InvitationReplyError.unreadable) { try InvitationReplyRules.open(tampered, box: box, privateKey: key) }
        #expect(throws: InvitationReplyError.unreadable) { try InvitationReplyRules.open(Data(count: 5_000), box: box, privateKey: key) }
        #expect(throws: InvitationReplyError.nameNeeded) { try InvitationReplyRules.seal(reply("  "), box: box, hostKey: host) }
        #expect(throws: InvitationReplyError.unreadable) { try InvitationReplyRules.seal(reply("Selvi", people: 31), box: box, hostKey: host) }
    }

    @Test func repliesFindTheRightGuest() {
        let murugan = UUID(), anitha = UUID(), kumarMelur = UUID(), kumarTrichy = UUID(), coded = UUID()
        let guests: [InvitationReplyRules.Candidate] = [
            .init(guestID: murugan, name: "Murugan", village: "Melur", phone: "98400 12345", code: nil),
            .init(guestID: anitha, name: "Anitha", village: "", phone: "", code: nil),
            .init(guestID: kumarMelur, name: "Kumar", village: "Melur", phone: "", code: nil),
            .init(guestID: kumarTrichy, name: "Kumar", village: "Trichy", phone: "", code: nil),
            .init(guestID: coded, name: "Lakshmi", village: "Madurai", phone: "", code: "0123456789abcdef"),
        ]
        #expect(InvitationReplyRules.match(reply("Murugan uncle", phone: "+91 98400-12345"), among: guests) == murugan, "Phone wins over a different spelling")
        #expect(InvitationReplyRules.match(reply(" anitha "), among: guests) == anitha)
        #expect(InvitationReplyRules.match(reply("Kumar", village: "trichy"), among: guests) == kumarTrichy)
        #expect(InvitationReplyRules.match(reply("Kumar"), among: guests) == nil, "Two Kumars: never guessed")
        #expect(InvitationReplyRules.match(reply("Someone", code: "0123456789abcdef"), among: guests) == coded)
        #expect(InvitationReplyRules.match(reply("Lakshmi", village: "Madurai"), among: guests) == nil,
                "A guest sent their own invitation changes only through its code")
    }

    @Test func sendingMarksGuestsInvitedAndCarriesOnlyThePublicKey() throws {
        let repo = try repo()
        let id = try wedding(repo)
        #expect(repo.function(id)?.inviteReplyBox == nil, "No mailbox until the invitation is made")
        try repo.saveInvitation(InvitationDraft(), functionID: id)
        let model = try #require(repo.function(id))
        let box = try #require(model.inviteReplyBox), key = try #require(model.inviteReplyKey)
        try repo.saveInvitation(InvitationDraft(), functionID: id)
        #expect(repo.function(id)?.inviteReplyBox == box, "The mailbox stays the same for the function")

        let payload = try #require(repo.invitationPayload(for: id, draft: repo.invitationDraft(for: id), flyer: nil))
        #expect(payload.replyBox == box && payload.replyKey == InvitationReplyRules.publicKey(for: key) && payload.replyKey != key)
        #expect(payload.guestCode == nil && payload.repliesInApp)
        #expect(try InvitationRules.decode(InvitationRules.encode(payload)) == payload)
        var off = repo.invitationDraft(for: id); off.repliesInApp = false
        #expect(repo.invitationPayload(for: id, draft: off, flyer: nil)?.replyBox == nil)

        var selvi = GuestDraft(); selvi.name = "Selvi"; selvi.phone = "+91 98400 12345"
        var murugan = GuestDraft(); murugan.name = "Murugan"; murugan.village = "Melur"
        let existing = try repo.saveGuest(murugan, functionID: id)
        let marked = try repo.markInvited([selvi, murugan], functionID: id)
        #expect(Set(marked).contains(existing) && repo.functionGuests.count == 2, "Someone already on the list is not added twice")
        #expect(repo.functionGuests.allSatisfy { $0.invitedAt != nil && $0.statusRawValue == "invited" })

        var kavya = GuestDraft(); kavya.name = "Kavya"
        let added = try repo.addGuests([kavya, selvi], functionID: id)
        #expect(added.count == 2 && repo.functionGuests.count == 3, "Adding from Contacts reuses Selvi")
        #expect(repo.functionGuests.first { $0.id == added[0] }?.invitedAt == nil, "Added is not the same as sent")

        // In person or by phone: the list records how, and a mistaken tap can be undone.
        try repo.markInvited(added[0], how: .inPerson)
        #expect(repo.guestRecords(for: id).first { $0.id == added[0] }?.inviteMethod == .inPerson)
        #expect(repo.guestRecords(for: id).first { $0.id == added[0] }?.stage == .invited)
        try repo.clearInvite(added[0])
        #expect(repo.guestRecords(for: id).first { $0.id == added[0] }?.stage == .toInvite)

        let code = try repo.prepareGuestInvitation(existing)
        #expect(try repo.prepareGuestInvitation(existing) == code)
        let own = try #require(repo.invitationPayload(for: id, draft: repo.invitationDraft(for: id), flyer: nil, guest: existing))
        #expect(own.guestCode == code && own.guestName == "Murugan")
    }

    @Test func repliesUpdateTheGuestListOnTheirOwn() throws {
        let repo = try repo()
        let id = try wedding(repo)
        var selvi = GuestDraft(); selvi.name = "Selvi"; selvi.phone = "98400 12345"
        try repo.markInvited([selvi], functionID: id)
        let guest = try #require(repo.functionGuests.first)

        try repo.applyReply(reply("Selvi akka", phone: "+91 98400 12345", people: 4, at: 2_000), functionID: id)
        #expect(guest.statusRawValue == "confirmed" && guest.headCount == 4 && guest.repliedAt == Date(timeIntervalSince1970: 2_000))
        try repo.applyReply(reply("Selvi", phone: "+91 98400 12345", coming: false, at: 1_500), functionID: id)
        #expect(guest.statusRawValue == "confirmed", "An older reply arriving late never undoes a newer one")
        try repo.applyReply(reply("Selvi", phone: "+91 98400 12345", coming: false, at: 3_000), functionID: id)
        #expect(guest.statusRawValue == "declined" && guest.headCount == 4)

        let newID = try repo.applyReply(reply("Kavya", village: "Trichy", phone: "+91 90000 11111", people: 2), functionID: id)
        let added = try #require(repo.functionGuests.first { $0.id == newID })
        #expect(added.statusRawValue == "confirmed" && added.headCount == 2 && repo.contact(added.contactID)?.village == "Trichy")
        #expect(repo.contact(added.contactID)?.phone == "+91 90000 11111")

        var attended = FunctionDraft(); attended.name = "Their wedding"; attended.hostedByUs = false; attended.showInCalendar = false
        let theirs = try repo.saveFunction(attended)
        #expect(throws: HouseholdValidation.self) { try repo.applyReply(reply("Kavya"), functionID: theirs) }
    }

    @Test func mailboxesAreCheckedUntilAMonthAfterTheDay() throws {
        let repo = try repo()
        let soon = try wedding(repo, day: "2027-01-20"), old = try wedding(repo, day: "2026-10-01")
        for id in [soon, old] { try repo.saveInvitation(InvitationDraft(), functionID: id) }
        #expect(repo.replyBoxes(today: "2026-12-02").map(\.functionID) == [soon])
        var off = repo.invitationDraft(for: soon); off.repliesInApp = false
        try repo.saveInvitation(off, functionID: soon)
        #expect(repo.replyBoxes(today: "2026-12-02").isEmpty)
    }

    @Test func theInboxAppliesThenDeletes() async throws {
        let repo = try repo()
        let id = try wedding(repo)
        try repo.saveInvitation(InvitationDraft(), functionID: id)
        let box = try #require(repo.replyBoxes(today: "2026-12-02").first)
        let host = try #require(InvitationReplyRules.publicKey(for: box.key))
        let relay = MemoryRelay()
        try await relay.send(try InvitationReplyRules.seal(reply("Anitha", people: 2), box: box.box, hostKey: host), box: box.box, recordName: "a")
        try await relay.send(Data(repeating: 7, count: 80), box: box.box, recordName: "junk")
        try await relay.send(try InvitationReplyRules.seal(reply("Other"), box: InvitationReplyRules.newBox(), hostKey: host),
                             box: InvitationReplyRules.newBox(), recordName: "elsewhere")

        let applied = await InvitationReplyInbox.collect(repo, relay: relay)
        #expect(applied == 1 && repo.functionGuests.count == 1 && repo.functionGuests.first?.statusRawValue == "confirmed")
        #expect(await relay.names() == ["elsewhere"], "Collected and unreadable replies are deleted; other mailboxes are untouched")
    }

    @Test func keysAndCodesSurviveBackupAndBadOnesAreRejected() throws {
        let repo = try repo()
        let id = try wedding(repo)
        try repo.saveInvitation(InvitationDraft(), functionID: id)
        var selvi = GuestDraft(); selvi.name = "Selvi"
        let guest = try repo.markInvited([selvi], functionID: id)[0]
        let code = try repo.prepareGuestInvitation(guest)
        let backup = try repo.makeBackup()
        let restored = LocalHouseholdRepository(container: try LocalStoreConfiguration.makeContainer(inMemory: true))
        try restored.restoreBackup(backup)
        #expect(restored.function(id)?.inviteReplyKey == repo.function(id)?.inviteReplyKey)
        #expect(restored.functionGuests.first?.inviteCode == code && restored.functionGuests.first?.invitedAt != nil)
        #expect(restored.functionGuests.first?.inviteMethodRawValue == "card")

        repo.function(id)?.inviteReplyKey = Data(count: 3)
        #expect(throws: (any Error).self) { try repo.makeBackup() }
    }
}

/// Stands in for iCloud in tests.
actor MemoryRelay: InvitationRelay {
    private var store: [String: (box: String, sealed: Data)] = [:]
    func send(_ sealed: Data, box: String, recordName: String) async throws { store[recordName] = (box, sealed) }
    func fetch(box: String) async throws -> [(recordName: String, sealed: Data)] {
        store.filter { $0.value.box == box }.map { ($0.key, $0.value.sealed) }
    }
    func delete(_ recordNames: [String]) async throws { for name in recordNames { store[name] = nil } }
    func names() -> [String] { store.keys.sorted() }
}
