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
        draft.language = function.inviteLanguageRawValue.flatMap(InviteLanguage.init) ?? .both
        draft.headline = function.inviteHeadline ?? ""
        draft.message = function.inviteMessage ?? ""
        draft.sections = InvitationRules.sections(function.inviteSectionsRawValue) ?? []
        draft.replyPhone = function.inviteReplyPhone ?? ""
        draft.usesOwnFlyer = function.inviteUsesOwnFlyer
        draft.showsAppNote = function.inviteShowsAppNote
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
            function.modifiedAt = .now
        }
    }

    /// What goes to guests: the card's words plus only the parts the family switched on.
    func invitationPayload(for functionID: UUID, draft: InvitationDraft, flyer: Data?) -> InvitationPayload? {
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
        return InvitationPayload(id: function.id, name: record.name, kind: record.kind,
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
