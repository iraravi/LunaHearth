import Foundation
import Testing
@testable import LunaHearth

/// Private invitations: the card's words, the file guests receive, calendar entries, replies and the wish list.
@MainActor struct FunctionInvitationTests {
    private func repo() throws -> LocalHouseholdRepository {
        let repo = LocalHouseholdRepository(container: try LocalStoreConfiguration.makeContainer(inMemory: true))
        try repo.createHousehold(name: "Home", owner: "Ravi", members: [])
        return repo
    }

    private func wedding(_ repo: LocalHouseholdRepository, shared: Bool = false) throws -> UUID {
        var draft = FunctionDraft()
        draft.name = "Priya's wedding"; draft.kind = .wedding; draft.hostedByUs = true; draft.showInCalendar = false
        draft.venue = "Sri Meenakshi Hall, Madurai"; draft.hosts = "Ravi & Meena"; draft.sharedWithFamily = shared
        draft.date = try #require(ShoppingEntryRules.date(for: "2027-01-20"))
        return try repo.saveFunction(draft)
    }

    private func payload(day: String = "2026-12-31", minutes: Int? = 450, phone: String? = "+91 98400 12345",
                         menu: [String]? = nil, flyer: Data? = nil, ownFlyer: Bool = false, version: Int = 1) -> InvitationPayload {
        var value = InvitationPayload(id: UUID(), name: "Kumar's housewarming", kind: .housewarming, customKind: nil, day: day,
                                      startMinutes: minutes, venue: "12 Gandhi Street, Madurai", hosts: "Kumar & Devi", headline: nil,
                                      message: nil, style: .kolam, palette: .ivory, language: .both, replyPhone: phone, guests: nil,
                                      menu: menu, gifts: nil, dayPlan: nil, showsAppNote: true, ownFlyer: ownFlyer, flyer: flyer)
        value.version = version
        return value
    }

    @Test func choicesAreCheckedAndSectionsStayOffUntilChosen() throws {
        #expect(InvitationRules.sections(nil) == [] && InvitationRules.sections("") == [])
        #expect(InvitationRules.sections("menu,gifts") == [.menu, .gifts])
        #expect(InvitationRules.sections("menu,phoneNumbers") == nil, "An unknown section is a damaged record")
        #expect(InvitationRules.sectionsText([.gifts, .guests]) == "guests,gifts" && InvitationRules.sectionsText([]) == nil)
        #expect(InvitationDraft().sections.isEmpty, "Guests, menu, gifts and day plan are all off by default")

        #expect(InvitationRules.phoneDigits("+91 98400-12345") == "919840012345")
        #expect(InvitationRules.phoneDigits("12345") == nil && InvitationRules.phoneDigits("+91 98400 1234x") == nil)
        var draft = InvitationDraft()
        draft.replyPhone = "call me"
        #expect(throws: InvitationError.invalidPhone) { try InvitationRules.validate(draft) }
        draft.replyPhone = ""; draft.headline = String(repeating: "a", count: 81)
        #expect(throws: InvitationError.tooLong) { try InvitationRules.validate(draft) }
    }

    @Test func theInvitationFileIsReadStrictly() throws {
        let original = payload(menu: ["Sakkarai pongal", "Vadai"])
        let data = try InvitationRules.encode(original)
        #expect(try InvitationRules.decode(data) == original)

        #expect(throws: InvitationError.unreadable) { try InvitationRules.decode(Data("not an invitation".utf8)) }
        #expect(throws: InvitationError.newerVersion) { try InvitationRules.decode(InvitationRules.encode(payload(version: 2))) }
        #expect(throws: InvitationError.tooLarge) { try InvitationRules.decode(Data(count: InvitationRules.maxFileBytes + 1)) }
        #expect(throws: InvitationError.unreadable) { try InvitationRules.decode(InvitationRules.encode(payload(day: "2026-02-30"))) }
        #expect(throws: InvitationError.unreadable) { try InvitationRules.decode(InvitationRules.encode(payload(minutes: 1_440))) }
        #expect(throws: InvitationError.unreadable) { try InvitationRules.decode(InvitationRules.encode(payload(phone: "javascript:alert(1)"))) }
        #expect(throws: InvitationError.unreadable) {
            try InvitationRules.decode(InvitationRules.encode(payload(menu: Array(repeating: "Vadai", count: InvitationRules.maxListItems + 1))))
        }
        #expect(throws: InvitationError.unreadable) { try InvitationRules.decode(InvitationRules.encode(payload(ownFlyer: true))) }
        var json = try #require(String(data: data, encoding: .utf8))
        json = json.replacingOccurrences(of: "\"kind\":\"Housewarming\"", with: "\"kind\":\"Party\"")
        #expect(throws: InvitationError.unreadable) { try InvitationRules.decode(Data(json.utf8)) }
    }

    @Test func calendarFileWorksOnAnyPhone() throws {
        let timed = InvitationRules.calendar(payload(), stamp: Date(timeIntervalSince1970: 0))
        #expect(timed.contains("DTSTART:20261231T073000\r\n") && timed.contains("DTEND:20261231T103000\r\n"))
        #expect(timed.contains("DTSTAMP:19700101T000000Z") && timed.contains("LOCATION:12 Gandhi Street\\, Madurai"))
        #expect(timed.hasPrefix("BEGIN:VCALENDAR\r\n") && timed.hasSuffix("END:VCALENDAR\r\n"))
        #expect(timed.components(separatedBy: "\r\n").allSatisfy { $0.utf8.count <= 75 })

        let allDay = InvitationRules.calendar(payload(day: "2026-12-31", minutes: nil))
        #expect(allDay.contains("DTSTART;VALUE=DATE:20261231") && allDay.contains("DTEND;VALUE=DATE:20270101"), "All day ends the next day")
        let long = InvitationRules.fold("DESCRIPTION:" + String(repeating: "அழைப்பு ", count: 20))
        #expect(long.components(separatedBy: "\r\n").allSatisfy { $0.utf8.count <= 75 } && long.contains("\r\n "))
    }

    @Test func repliesOpenTheGuestsOwnApps() throws {
        let text = InvitationRules.replyText(name: "Selvi", coming: true, people: 3, function: "Kumar's housewarming")
        #expect(text == "Yes, we're coming to Kumar's housewarming. 3 people. — Selvi")
        #expect(InvitationRules.replyText(name: "", coming: false, people: 3, function: "the wedding").hasPrefix("Sorry"))
        let whatsApp = try #require(InvitationRules.whatsAppURL(phone: "+91 98400 12345", text: text))
        #expect(whatsApp.scheme == "whatsapp" && whatsApp.absoluteString.contains("phone=919840012345"), "The app link, not a web page")
        let sms = try #require(InvitationRules.messageURL(phone: "+91 98400 12345", text: "Yes"))
        #expect(sms.absoluteString == "sms:+919840012345?body=Yes")
        #expect(InvitationRules.whatsAppURL(phone: "none", text: text) == nil)

        let share = InvitationRules.shareText(payload())
        #expect(share.contains("Kumar's housewarming") && share.contains("12 Gandhi Street") && share.contains("Nam Illam"))
        #expect(InvitationRules.fileName(payload()) == "Kumar-s-housewarming invitation")
    }

    @Test func onlyChosenPartsGoToGuests() throws {
        let repo = try repo()
        let id = try wedding(repo)
        try repo.saveGuest(GuestDraft(name: "Murugan", village: "Melur", status: .confirmed, headCount: 4), functionID: id)
        try repo.saveGuest(GuestDraft(name: "Anitha", village: "Chennai", status: .declined, headCount: 2), functionID: id)
        try repo.saveWish(title: "Silver kuthuvilakku", functionID: id)
        try repo.saveMoiEntry(MoiEntryDraft(name: "Selvi", amount: "7319025", currency: "INR"), functionID: id)

        var draft = repo.invitationDraft(for: id)
        let closed = try #require(repo.invitationPayload(for: id, draft: draft, flyer: nil))
        #expect(closed.guests == nil && closed.menu == nil && closed.gifts == nil && closed.dayPlan == nil && closed.replyPhone == nil)
        #expect(closed.venue == "Sri Meenakshi Hall, Madurai" && closed.hosts == "Ravi & Meena" && closed.day == "2027-01-20")

        draft.sections = [.guests, .gifts]; draft.replyPhone = "+91 98400 12345"; draft.palette = .peacock
        try repo.saveInvitation(draft, functionID: id)
        let saved = repo.invitationDraft(for: id)
        draft.sections = [.gifts]
        #expect(saved == draft, "Choices are kept with the function, except the guest list the simpler card no longer offers")
        let open = try #require(repo.invitationPayload(for: id, draft: saved, flyer: Data([1, 2])))
        #expect(open.guests == nil, "The guest list never goes on the card")
        #expect(open.gifts == ["Silver kuthuvilakku"] && open.menu == nil && open.flyer == nil, "A flyer goes only with Photo or your own")
        // The random id can contain any digits, so it is left out of the check.
        let json = try #require(String(data: try JSONEncoder().encode(open), encoding: .utf8))
            .replacingOccurrences(of: open.id.uuidString, with: "")
        #expect(!json.contains("7319025") && !json.contains("Selvi"), "Gifts never travel with an invitation")
    }

    @Test func aReceivedInvitationIsSavedOnceAndUpdated() throws {
        let repo = try repo()
        let card = payload()
        #expect(repo.receivedState(card) == .new)
        let id = try repo.importInvitation(card)
        let saved = try #require(repo.function(id))
        #expect(!saved.hostedByUs && saved.receivedInvitationID == card.id && saved.day == "2026-12-31" && saved.startMinutes == 450)
        #expect(saved.calendarEventID != nil, "It lands in the app's Calendar")
        #expect(repo.receivedState(card) == .saved(id))

        let moved = InvitationPayload(id: card.id, name: card.name, kind: card.kind, customKind: nil, day: "2027-01-02", startMinutes: nil,
                                      venue: "New hall", hosts: card.hosts, headline: nil, message: nil, style: .simple, palette: .ivory,
                                      language: .english, replyPhone: nil, guests: nil, menu: nil, gifts: nil, dayPlan: nil,
                                      showsAppNote: false, ownFlyer: false, flyer: nil)
        #expect(try repo.importInvitation(moved) == id && repo.functions.count == 1, "A resent card updates the same function")
        #expect(repo.function(id)?.venue == "New hall" && repo.function(id)?.day == "2027-01-02")

        let ours = try wedding(repo)
        let own = try #require(repo.invitationPayload(for: ours, draft: InvitationDraft(), flyer: nil))
        #expect(repo.receivedState(own) == .ours(ours))
        #expect(try repo.importInvitation(own) == ours && repo.functions.count == 2, "Opening our own card adds nothing")
    }

    @Test func wishesFollowTheFunctionPrivacy() throws {
        let repo = try repo()
        let id = try wedding(repo)
        let wish = try repo.saveWish(title: "Brass pooja set", functionID: id)
        try repo.saveWish(title: "Brass pooja set (large)", notes: "From Poompuhar", functionID: id, editing: wish)
        #expect(repo.wishes(for: id).map(\.title) == ["Brass pooja set (large)"] && repo.wishes(for: id).first?.notes == "From Poompuhar")
        #expect(throws: InvitationError.tooLong) { try repo.saveWish(title: String(repeating: "a", count: 121), functionID: id) }
        #expect(throws: HouseholdValidation.self) { try repo.saveWish(title: "Lamp", functionID: UUID()) }

        let backup = try repo.makeBackup()
        #expect(backup.records.contains { $0.kind == "FunctionWish" })
        #expect(!(try repo.makeSyncSnapshot()).records.contains { $0.kind == "FunctionWish" }, "Private functions keep wishes on this phone")
        var draft = InvitationDraft(); draft.sections = [.gifts]; draft.style = .thoranam
        try repo.saveInvitation(draft, functionID: id)

        let restored = LocalHouseholdRepository(container: try LocalStoreConfiguration.makeContainer(inMemory: true))
        try restored.restoreBackup(try repo.makeBackup())
        #expect(restored.functionWishes.count == 1 && restored.invitationDraft(for: id).style == .thoranam)
        #expect(restored.invitationDraft(for: id).sections == [.gifts])

        try repo.deleteFunction(id)
        #expect(repo.functionWishes.isEmpty)
    }

    @Test func cardsRenderAndFilesStayLocal() async throws {
        let card = payload(menu: ["Vadai"])
        let front = try #require(InvitationRenderer.front(card))
        #expect(FunctionInvitationFiles.isJPEG(front), "Drawn at 3×, 1080 × 1350")
        #expect(InvitationRenderer.details(card) != nil && InvitationRenderer.details(payload()) == nil)
        let share = try InvitationShare.make(card, pictureOnly: false)
        let names = share.items.compactMap { ($0 as? URL)?.lastPathComponent }
        #expect(names.contains { $0.hasSuffix(".ics") } && names.contains { $0.hasSuffix(".namillam") } && names.count == 4)
        #expect(try InvitationShare.make(card, pictureOnly: true).items.count == 3, "Text plus the two card pictures")
        try? FileManager.default.removeItem(at: share.folder)

        let root = FileManager.default.temporaryDirectory.appending(path: "InvitationFilesTest-\(UUID().uuidString)")
        let files = FunctionInvitationFiles(root: root)
        let home = UUID(), kept = UUID(), gone = UUID()
        let jpeg = try await files.compress(front)
        #expect(FunctionInvitationFiles.isJPEG(jpeg) && jpeg.count <= 1_000_000)
        try await files.saveFlyer(jpeg, home: home, function: kept)
        try await files.saveFlyer(jpeg, home: home, function: gone)
        try await files.saveReceived(card, home: home, function: gone)
        #expect(try await files.received(home: home, function: gone) == card)
        try await files.prune(home: home, keeping: [kept])
        #expect(try await files.flyer(home: home, function: kept) != nil)
        let goneFlyer = try await files.flyer(home: home, function: gone)
        let goneCard = try await files.received(home: home, function: gone)
        #expect(goneFlyer == nil && goneCard == nil)
        await #expect(throws: InvitationError.self) { try await files.saveFlyer(Data("png".utf8), home: home, function: kept) }
        try await files.removeAll()
        #expect(!FileManager.default.fileExists(atPath: root.path))
    }
}
