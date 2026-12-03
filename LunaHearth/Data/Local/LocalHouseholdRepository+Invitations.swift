import Foundation
import SwiftData

extension LocalHouseholdRepository {
    // MARK: Gift wish list

    func wishes(for functionID: UUID) -> [FunctionWish] { functionWishes.filter { $0.functionID == functionID } }

    @discardableResult func saveWish(title: String, notes: String = "", functionID: UUID, editing id: UUID? = nil) throws -> UUID {
        guard let home = household?.id, function(functionID) != nil else { throw HouseholdValidation.invalidReference }
        let name = try HouseholdRules.requiredName(title)
        guard name.count <= InvitationRules.maxWish, notes.count <= FunctionRules.maxText else { throw InvitationError.tooLong }
        let existing = id.flatMap { id in functionWishes.first { $0.id == id } }
        guard id == nil || existing?.functionID == functionID else { throw HouseholdValidation.invalidReference }
        let wish = existing ?? FunctionWish(householdID: home, functionID: functionID, title: name)
        try commit {
            wish.title = name; wish.notes = FunctionRules.clean(notes); wish.modifiedAt = .now
            if existing == nil { context.insert(wish) }
        }
        return wish.id
    }

    func deleteWish(_ id: UUID) throws {
        guard let wish = functionWishes.first(where: { $0.id == id }) else { throw HouseholdValidation.invalidReference }
        try commit { context.delete(wish) }
    }

    // MARK: Invitation choices

    func invitationDraft(for functionID: UUID) -> InvitationDraft {
        guard let function = function(functionID) else { return InvitationDraft() }
        var draft = InvitationDraft()
        draft.style = function.inviteStyleRawValue.flatMap(InviteStyle.init) ?? .kolam
        draft.palette = function.invitePaletteRawValue.flatMap(InvitePalette.init) ?? .maroonGold
        draft.language = .english
        draft.headline = function.inviteHeadline ?? ""
        draft.message = function.inviteMessage ?? ""
        draft.sections = InvitationRules.sections(function.inviteSectionsRawValue) ?? []
        draft.replyPhone = function.inviteReplyPhone ?? ""
        draft.usesOwnFlyer = function.inviteUsesOwnFlyer
        // Earlier builds offered more choices; the simpler card always uses these.
        draft.showsAppNote = false
        draft.repliesInApp = true
        draft.sections.remove(.guests)
        if draft.style == .photo { draft.style = .simple }
        return draft
    }

    func saveInvitation(_ draft: InvitationDraft, functionID: UUID) throws {
        guard let function = function(functionID), function.hostedByUs else { throw HouseholdValidation.invalidReference }
        try InvitationRules.validate(draft)
        try commit {
            function.inviteStyleRawValue = draft.style.rawValue
            function.invitePaletteRawValue = draft.palette.rawValue
            function.inviteLanguageRawValue = draft.language.rawValue
            function.inviteHeadline = FunctionRules.clean(draft.headline)
            function.inviteMessage = FunctionRules.clean(draft.message)
            function.inviteSectionsRawValue = InvitationRules.sectionsText(draft.sections)
            function.inviteReplyPhone = FunctionRules.clean(draft.replyPhone)
            function.inviteUsesOwnFlyer = draft.usesOwnFlyer
            function.inviteShowsAppNote = draft.showsAppNote
            function.inviteRepliesInApp = draft.repliesInApp
            if draft.repliesInApp && (function.inviteReplyBox == nil || function.inviteReplyKey == nil) {
                function.inviteReplyBox = InvitationReplyRules.newBox()
                function.inviteReplyKey = InvitationReplyRules.newPrivateKey()
            }
            function.modifiedAt = .now
        }
    }

    /// What goes to guests: the card's words plus only the parts the family switched on.
    func invitationPayload(for functionID: UUID, draft: InvitationDraft, flyer: Data?, guest guestID: UUID? = nil) -> InvitationPayload? {
        guard let function = function(functionID) else { return nil }
        let record = FunctionRecord(function)
        let sections = draft.sections
        let guests: [String]? = sections.contains(.guests) ? Array(functionGuests
            .filter { $0.functionID == functionID && $0.statusRawValue != GuestStatus.declined.rawValue }
            .compactMap { contact($0.contactID)?.name }
            .prefix(InvitationRules.maxGuests)) : nil
        let menu: [String]? = sections.contains(.menu) ? Array(functionMeals
            .filter { $0.functionID == functionID }.map { String($0.title.prefix(InvitationRules.maxWish)) }
            .filter { !$0.isEmpty }.prefix(InvitationRules.maxListItems)) : nil
        let gifts: [String]? = sections.contains(.gifts) ? Array(wishes(for: functionID).map(\.title)
            .prefix(InvitationRules.maxListItems)) : nil
        let plan: [InvitationPlanLine]? = sections.contains(.dayPlan) ? Array(functionPlanItems
            .filter { $0.functionID == functionID }.sorted { $0.minutes < $1.minutes }
            .map { InvitationPlanLine(minutes: $0.minutes, title: $0.title) }.prefix(InvitationRules.maxListItems)) : nil
        let phone = draft.replyPhone.trimmingCharacters(in: .whitespacesAndNewlines)
        let keepsFlyer = draft.usesOwnFlyer || draft.style == .photo
        var payload = InvitationPayload(id: function.id, name: record.name, kind: record.kind,
                                 customKind: record.customKind.isEmpty ? nil : record.customKind, day: record.day,
                                 startMinutes: record.startMinutes, venue: record.venue.isEmpty ? nil : record.venue,
                                 hosts: record.hosts.isEmpty ? nil : record.hosts,
                                 headline: FunctionRules.clean(draft.headline), message: FunctionRules.clean(draft.message),
                                 style: draft.style, palette: draft.palette, language: draft.language,
                                 replyPhone: phone.isEmpty ? nil : phone,
                                 guests: guests.flatMap { $0.isEmpty ? nil : $0 }, menu: menu.flatMap { $0.isEmpty ? nil : $0 },
                                 gifts: gifts.flatMap { $0.isEmpty ? nil : $0 }, dayPlan: plan.flatMap { $0.isEmpty ? nil : $0 },
                                 showsAppNote: draft.showsAppNote, ownFlyer: draft.usesOwnFlyer && flyer != nil,
                                 flyer: keepsFlyer ? flyer : nil)
        if draft.repliesInApp, let box = function.inviteReplyBox, let key = function.inviteReplyKey.flatMap(InvitationReplyRules.publicKey) {
            payload.replyBox = box; payload.replyKey = key
        }
        if let guestID, let guest = functionGuests.first(where: { $0.id == guestID && $0.functionID == functionID }), let code = guest.inviteCode {
            payload.guestCode = code; payload.guestName = contact(guest.contactID)?.name
        }
        return payload
    }

    // MARK: Who we invited

    /// Adds the people we are sending the invitation to as guests marked Invited, or marks the
    /// ones already on the list. Replies they send later update these same guests.
    @discardableResult func markInvited(_ people: [GuestDraft], guests guestIDs: Set<UUID> = [], how: InviteMethod = .card,
                                        functionID: UUID) throws -> [UUID] {
        let all = Set(try addGuests(people, functionID: functionID)).union(guestIDs)
        try commit {
            for guest in functionGuests where guest.functionID == functionID && all.contains(guest.id) {
                guest.invitedAt = .now; guest.inviteMethodRawValue = how.rawValue; guest.modifiedAt = .now
            }
        }
        return Array(all)
    }

    /// Marks one guest invited, in person, by phone or with a card.
    func markInvited(_ guestID: UUID, how: InviteMethod) throws {
        guard let guest = functionGuests.first(where: { $0.id == guestID }) else { throw HouseholdValidation.invalidReference }
        try commit { guest.invitedAt = .now; guest.inviteMethodRawValue = how.rawValue; guest.modifiedAt = .now }
    }

    /// Puts a guest back on the to-invite list, for a mistaken tap.
    func clearInvite(_ guestID: UUID) throws {
        guard let guest = functionGuests.first(where: { $0.id == guestID }) else { throw HouseholdValidation.invalidReference }
        try commit {
            guest.invitedAt = nil; guest.inviteMethodRawValue = nil
            if guest.repliedAt == nil { guest.statusRawValue = GuestStatus.invited.rawValue }
            guest.modifiedAt = .now
        }
    }

    /// Adds people to the guest list, reusing anyone already on it (same contact, or same name and
    /// village). Returns their guest ids in the order given.
    @discardableResult func addGuests(_ people: [GuestDraft], functionID: UUID) throws -> [UUID] {
        guard function(functionID) != nil else { throw HouseholdValidation.invalidReference }
        var ids: [UUID] = []
        for person in people {
            let key = MoiRules.personKey(name: person.name, village: FunctionRules.clean(person.village))
            let existing = functionGuests.first { guest in
                guard guest.functionID == functionID, let contact = contact(guest.contactID) else { return false }
                if let picked = person.contactID { return contact.id == picked }
                return MoiRules.personKey(name: contact.name, village: contact.village) == key
            }
            ids.append(try existing?.id ?? saveGuest(person, functionID: functionID))
        }
        return ids
    }

    /// Gives one guest a private code for their own invitation, so their reply matches them exactly.
    @discardableResult func prepareGuestInvitation(_ guestID: UUID) throws -> String {
        guard let guest = functionGuests.first(where: { $0.id == guestID }) else { throw HouseholdValidation.invalidReference }
        if let code = guest.inviteCode { return code }
        let code = InvitationReplyRules.newCode()
        try commit { guest.inviteCode = code; guest.modifiedAt = .now }
        return code
    }

    // MARK: Sealed replies

    struct ReplyBox: Equatable, Sendable {
        let functionID: UUID
        let box: String
        let key: Data
    }

    /// Mailboxes to check: functions we host with in-app replies on, until a month after the day.
    func replyBoxes(today: String = HouseholdDay(.now).key) -> [ReplyBox] {
        functions.compactMap { function in
            guard function.hostedByUs, function.inviteRepliesInApp, let box = function.inviteReplyBox, let key = function.inviteReplyKey,
                  (FunctionRules.daysBetween(today, function.day) ?? 0) >= -InvitationReplyRules.keepDays else { return nil }
            return ReplyBox(functionID: function.id, box: box, key: key)
        }
    }

    /// Puts a guest's reply on the guest list: the matching guest's status and head count, or a new guest.
    @discardableResult func applyReply(_ reply: InvitationReply, functionID: UUID) throws -> UUID {
        try InvitationReplyRules.validate(reply)
        guard let function = function(functionID), function.hostedByUs else { throw HouseholdValidation.invalidReference }
        let candidates = functionGuests.filter { $0.functionID == functionID }.compactMap { guest -> InvitationReplyRules.Candidate? in
            guard let person = contact(guest.contactID) else { return nil }
            return .init(guestID: guest.id, name: person.name, village: person.village ?? "", phone: person.phone ?? "", code: guest.inviteCode)
        }
        let status: GuestStatus = reply.coming ? .confirmed : .declined
        let id: UUID
        if let match = InvitationReplyRules.match(reply, among: candidates) {
            id = match
        } else {
            var draft = GuestDraft()
            draft.name = reply.name; draft.village = reply.village ?? ""; draft.phone = reply.phone ?? ""
            draft.status = status; draft.headCount = max(1, reply.people)
            id = try saveGuest(draft, functionID: functionID)
        }
        guard let guest = functionGuests.first(where: { $0.id == id }) else { throw HouseholdValidation.invalidReference }
        // An older reply that arrives late never undoes a newer one.
        if let replied = guest.repliedAt, replied > reply.sentAt { return id }
        try commit {
            guest.statusRawValue = status.rawValue
            if reply.coming { guest.headCount = min(max(1, reply.people), 999) }
            guest.repliedAt = reply.sentAt
            if guest.invitedAt == nil { guest.invitedAt = reply.sentAt; guest.inviteMethodRawValue = InviteMethod.card.rawValue }
            if let phone = FunctionRules.clean(reply.phone ?? ""), let person = contact(guest.contactID), person.phone == nil {
                person.phone = phone; person.modifiedAt = .now
            }
            guest.modifiedAt = .now
        }
        return id
    }

    // MARK: Received invitations

    enum ReceivedState: Equatable { case new, saved(UUID), ours(UUID) }

    func receivedState(_ payload: InvitationPayload) -> ReceivedState {
        if function(payload.id) != nil { return .ours(payload.id) }
        if let saved = functions.first(where: { $0.receivedInvitationID == payload.id }) { return .saved(saved.id) }
        return .new
    }

    /// Saves a received invitation as a function we are attending, or refreshes the one saved earlier.
    @discardableResult func importInvitation(_ payload: InvitationPayload) throws -> UUID {
        guard let home = household?.id else { throw HouseholdValidation.invalidReference }
        try InvitationRules.check(payload)
        if case .ours(let id) = receivedState(payload) { return id }
        let name = try HouseholdRules.requiredName(payload.name)
        let existing = functions.first { $0.receivedInvitationID == payload.id }
        let function = existing ?? FamilyFunction(householdID: home, name: name, kindRawValue: payload.kind.rawValue, day: payload.day,
                                                  hostedByUs: false, currencyCode: ExpenseRules.defaultCurrency)
        try commit {
            function.name = name
            function.kindRawValue = payload.kind.rawValue
            function.customKind = payload.kind == .other ? payload.customKind.flatMap(FunctionRules.clean) : nil
            function.day = payload.day
            function.startMinutes = payload.startMinutes
            function.venue = payload.venue.flatMap(FunctionRules.clean)
            function.hosts = payload.hosts.flatMap(FunctionRules.clean)
            function.hostedByUs = false
            function.receivedInvitationID = payload.id
            function.modifiedAt = .now
            if existing == nil {
                function.moiEnabled = true
                context.insert(function)
                syncCalendarEvent(for: function, show: true)
            } else if function.calendarEventID != nil {
                syncCalendarEvent(for: function, show: true)
            }
        }
        return function.id
    }
}
