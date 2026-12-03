import Foundation

/// How the invitation card is drawn. Designs are drawn in code, so every function gets its own
/// card without bundling artwork.
enum InviteStyle: String, CaseIterable, Identifiable, Codable, Sendable {
    case kolam, thoranam, simple, photo, clean, bold
    case paisley, lotus, diya, mandala, templeArch, marigold
    case minimal, split, arch, confetti
    var id: String { rawValue }
    var label: String {
        switch self {
        case .kolam: "Rangoli"
        case .thoranam: "Toran"
        case .simple: "Classic"
        case .photo: "Photo"
        case .paisley: "Paisley"
        case .lotus: "Lotus"
        case .diya: "Diya"
        case .mandala: "Mandala"
        case .templeArch: "Temple arch"
        case .marigold: "Marigold"
        case .clean: "Clean"
        case .bold: "Bold"
        case .minimal: "Minimal"
        case .split: "Split"
        case .arch: "Arch"
        case .confetti: "Confetti"
        }
    }
    /// Modern designs: sans-serif type, a large date and no border.
    var isModern: Bool { Self.modern.contains(self) }
    /// Modern designs whose details card sits on a light background with the palette as accent.
    var usesLightCard: Bool { isModern && self != .bold }
    static let traditional: [InviteStyle] = [.kolam, .thoranam, .simple, .paisley, .lotus, .diya, .mandala, .templeArch, .marigold]
    static let modern: [InviteStyle] = [.clean, .bold, .minimal, .split, .arch, .confetti]
}

enum InvitePalette: String, CaseIterable, Identifiable, Codable, Sendable {
    case maroonGold, turmericGreen, peacock, ivory, rose, royalPurple, emerald, midnight, saffron
    var id: String { rawValue }
    var label: String {
        switch self {
        case .maroonGold: "Maroon & gold"
        case .turmericGreen: "Turmeric & green"
        case .peacock: "Peacock blue"
        case .ivory: "Ivory"
        case .rose: "Rose pink"
        case .royalPurple: "Royal purple"
        case .emerald: "Emerald & gold"
        case .midnight: "Midnight & silver"
        case .saffron: "Saffron"
        }
    }
}

/// Cards are drawn in English; families type their own heading or message in any language.
/// The other values only let early test builds' invitation files still open (ADR-055).
enum InviteLanguage: String, Codable, Sendable {
    case english, tamil, both
}

/// Parts of the plan the family may choose to print on the card. Each is left out unless chosen.
enum InviteSection: String, CaseIterable, Identifiable, Codable, Sendable {
    case guests, menu, gifts, dayPlan
    var id: String { rawValue }
    var label: String {
        switch self {
        case .guests: "Who is coming"
        case .menu: "Menu"
        case .gifts: "Gift wish list"
        case .dayPlan: "Day plan"
        }
    }
}

/// The family's choices for one function's invitation.
struct InvitationDraft: Equatable, Sendable {
    var style = InviteStyle.kolam
    var palette = InvitePalette.maroonGold
    var language = InviteLanguage.english
    var headline = ""
    var message = ""
    var sections: Set<InviteSection> = []
    var replyPhone = ""
    var usesOwnFlyer = false
    var showsAppNote = true
    var repliesInApp = true
}

enum InvitationError: LocalizedError, Equatable {
    case tooLong, invalidPhone, unreadable, tooLarge, newerVersion
    var errorDescription: String? {
        switch self {
        case .tooLong: "Keep the headline under 80 characters and the message under 500."
        case .invalidPhone: "Use a phone number with 8 to 15 digits, with the country code, for example +91 98400 12345."
        case .unreadable: "This invitation could not be read. Ask the host to send it again."
        case .tooLarge: "This invitation is too large to open."
        case .newerVersion: "This invitation was made with a newer Nam Illam. Update the app to open it."
        }
    }
}

struct InvitationPlanLine: Codable, Equatable, Sendable {
    let minutes: Int
    let title: String
}

/// Everything a guest's phone receives. It travels only inside the message the family sends and
/// is never published anywhere. Guests' Nam Illam reads it as untrusted data.
struct InvitationPayload: Codable, Equatable, Sendable {
    static let currentVersion = 1
    var version = InvitationPayload.currentVersion
    /// Stays the same when the host sends an updated card, so the guest's copy is replaced.
    let id: UUID
    let name: String
    let kind: FunctionKind
    let customKind: String?
    let day: String
    let startMinutes: Int?
    let venue: String?
    let hosts: String?
    let headline: String?
    let message: String?
    let style: InviteStyle
    let palette: InvitePalette
    let language: InviteLanguage
    let replyPhone: String?
    let guests: [String]?
    let menu: [String]?
    let gifts: [String]?
    let dayPlan: [InvitationPlanLine]?
    let showsAppNote: Bool
    /// True when `flyer` is the family's own finished card rather than the photo for the Photo design.
    let ownFlyer: Bool
    /// A JPEG the family chose or the photo for the Photo design, re-encoded without metadata.
    let flyer: Data?
    /// Where a guest's Nam Illam drops a sealed reply, and the host's public key that seals it (ADR-054).
    var replyBox: String? = nil
    var replyKey: Data? = nil
    /// Set only in an invitation sent to one guest, so their reply matches them exactly.
    var guestCode: String? = nil
    var guestName: String? = nil

    var repliesInApp: Bool { replyBox != nil && replyKey != nil }

    var kindLabel: String { kind == .other && !(customKind ?? "").isEmpty ? customKind ?? "" : kind.rawValue }
}

enum InvitationRules {
    static let maxHeadline = 80
    static let maxMessage = 500
    static let maxWish = 120
    static let maxListItems = 60
    static let maxGuests = 300
    static let maxFlyerBytes = 1_200_000
    static let maxFileBytes = 2_000_000
    static let fileExtension = "namillam"
    static let typeIdentifier = "com.neuralluna.function-invitation"

    static func validate(_ draft: InvitationDraft) throws {
        guard draft.headline.count <= maxHeadline, draft.message.count <= maxMessage else { throw InvitationError.tooLong }
        if !draft.replyPhone.trimmingCharacters(in: .whitespaces).isEmpty, phoneDigits(draft.replyPhone) == nil {
            throw InvitationError.invalidPhone
        }
    }

    /// "+91 98400-12345" → "919840012345"; nil unless it has 8 to 15 digits and nothing else odd.
    static func phoneDigits(_ text: String) -> String? {
        let allowed = CharacterSet(charactersIn: "+0123456789 -().")
        guard text.unicodeScalars.allSatisfy(allowed.contains) else { return nil }
        let digits = text.filter(\.isASCII).filter(\.isNumber)
        return (8...15).contains(digits.count) ? digits : nil
    }

    static func sectionsText(_ sections: Set<InviteSection>) -> String? {
        let text = InviteSection.allCases.filter(sections.contains).map(\.rawValue).joined(separator: ",")
        return text.isEmpty ? nil : text
    }

    /// nil when the stored text names a section this app does not know.
    static func sections(_ text: String?) -> Set<InviteSection>? {
        guard let text, !text.isEmpty else { return [] }
        let parts = text.split(separator: ",").map { InviteSection(rawValue: String($0)) }
        guard parts.allSatisfy({ $0 != nil }) else { return nil }
        return Set(parts.compactMap { $0 })
    }

    // MARK: The private invitation file

    static func encode(_ payload: InvitationPayload) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(payload)
        guard data.count <= maxFileBytes else { throw InvitationError.tooLarge }
        return data
    }

    /// Reads a received invitation. Everything is checked before anything is shown or saved.
    static func decode(_ data: Data) throws -> InvitationPayload {
        guard data.count <= maxFileBytes else { throw InvitationError.tooLarge }
        struct Version: Decodable { let version: Int }
        guard let version = try? JSONDecoder().decode(Version.self, from: data) else { throw InvitationError.unreadable }
        guard version.version <= InvitationPayload.currentVersion else { throw InvitationError.newerVersion }
        guard version.version >= 1, let payload = try? JSONDecoder().decode(InvitationPayload.self, from: data) else {
            throw InvitationError.unreadable
        }
        try check(payload)
        return payload
    }

    static func check(_ payload: InvitationPayload) throws {
        func short(_ value: String?, _ limit: Int) -> Bool { (value?.count ?? 0) <= limit }
        let lists = [payload.menu ?? [], payload.gifts ?? []]
        guard !payload.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              short(payload.name, FunctionRules.maxText), short(payload.customKind, FunctionRules.maxText),
              short(payload.venue, FunctionRules.maxText), short(payload.hosts, FunctionRules.maxText),
              short(payload.headline, maxHeadline), short(payload.message, maxMessage),
              ShoppingEntryRules.date(for: payload.day) != nil,
              (0..<1_440).contains(payload.startMinutes ?? 0),
              payload.replyPhone.map({ phoneDigits($0) != nil }) ?? true,
              lists.allSatisfy({ $0.count <= maxListItems && $0.allSatisfy { !$0.isEmpty && $0.count <= maxWish } }),
              (payload.guests ?? []).count <= maxGuests, (payload.guests ?? []).allSatisfy({ !$0.isEmpty && $0.count <= FunctionRules.maxText }),
              (payload.dayPlan ?? []).count <= maxListItems,
              (payload.dayPlan ?? []).allSatisfy({ (0..<1_440).contains($0.minutes) && !$0.title.isEmpty && $0.title.count <= FunctionRules.maxText }),
              (payload.flyer?.count ?? 0) <= maxFlyerBytes, !payload.ownFlyer || payload.flyer != nil,
              (payload.replyBox == nil) == (payload.replyKey == nil),
              payload.replyBox.map(InvitationReplyRules.isBox) ?? true,
              payload.replyKey.map(InvitationReplyRules.isPublicKey) ?? true,
              payload.guestCode.map(InvitationReplyRules.isCode) ?? true,
              short(payload.guestName, FunctionRules.maxText) else { throw InvitationError.unreadable }
    }

    static func fileName(_ payload: InvitationPayload) -> String {
        let safe = payload.name.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) ? Character($0) : "-" }
        let base = String(safe).split(separator: "-").joined(separator: "-")
        return (base.isEmpty ? "Invitation" : String(base.prefix(40))) + " invitation"
    }

    // MARK: Calendar file

    /// An iCalendar event any phone can add. Times are floating local times, so the day never shifts.
    static func calendar(_ payload: InvitationPayload, stamp: Date = .now) -> String {
        let compact = payload.day.replacingOccurrences(of: "-", with: "")
        var lines = ["BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//NeuralLuna//Nam Illam//EN", "CALSCALE:GREGORIAN", "METHOD:PUBLISH",
                     "BEGIN:VEVENT", "UID:\(payload.id.uuidString)@namillam.invitation",
                     "DTSTAMP:\(stampText(stamp))"]
        if let minutes = payload.startMinutes {
            lines.append(String(format: "DTSTART:%@T%02d%02d00", compact, minutes / 60, minutes % 60))
            let end = min(minutes + 180, 1_439)
            lines.append(String(format: "DTEND:%@T%02d%02d00", compact, end / 60, end % 60))
        } else {
            lines.append("DTSTART;VALUE=DATE:\(compact)")
            if let next = nextDay(payload.day) { lines.append("DTEND;VALUE=DATE:\(next)") }
        }
        lines.append("SUMMARY:\(escape(payload.name))")
        if let venue = payload.venue, !venue.isEmpty { lines.append("LOCATION:\(escape(venue))") }
        let about = [payload.headline, payload.hosts.map { "Hosted by \($0)" }, payload.message].compactMap { $0 }.filter { !$0.isEmpty }
        if !about.isEmpty { lines.append("DESCRIPTION:\(escape(about.joined(separator: "\n")))") }
        lines += ["END:VEVENT", "END:VCALENDAR"]
        return lines.map(fold).joined(separator: "\r\n") + "\r\n"
    }

    private static func stampText(_ date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        return String(format: "%04d%02d%02dT%02d%02d%02dZ", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0,
                      parts.hour ?? 0, parts.minute ?? 0, parts.second ?? 0)
    }

    private static func nextDay(_ day: String) -> String? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, let date = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])),
              let next = calendar.date(byAdding: .day, value: 1, to: date) else { return nil }
        let out = calendar.dateComponents([.year, .month, .day], from: next)
        return String(format: "%04d%02d%02d", out.year ?? 0, out.month ?? 0, out.day ?? 0)
    }

    static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: ";", with: "\\;")
            .replacingOccurrences(of: ",", with: "\\,").replacingOccurrences(of: "\r\n", with: "\\n")
            .replacingOccurrences(of: "\n", with: "\\n")
    }

    /// iCalendar lines stay within 75 bytes; longer ones continue on the next line after a space.
    static func fold(_ line: String) -> String {
        var result = "", current = ""
        for character in line {
            if (current + String(character)).utf8.count > 73 { result += current + "\r\n "; current = "" }
            current.append(character)
        }
        return result + current
    }

    // MARK: Message text and replies

    static func whenText(_ payload: InvitationPayload) -> String {
        let day = MoiRules.dayLabel(payload.day)
        guard let minutes = payload.startMinutes else { return day }
        return "\(day), \(FunctionRules.timeLabel(minutes))"
    }

    /// The words that go with the card in WhatsApp or email.
    static func shareText(_ payload: InvitationPayload) -> String {
        var lines = ["You're invited: \(payload.name)", whenText(payload)]
        if let venue = payload.venue, !venue.isEmpty { lines.append(venue) }
        if let hosts = payload.hosts, !hosts.isEmpty { lines.append("With love, \(hosts)") }
        if payload.replyPhone != nil { lines.append("Reply on WhatsApp to the number on the card.") }
        if payload.showsAppNote { lines.append("On iPhone, open the attached invitation in Nam Illam to save the date and reply in one tap.") }
        return lines.joined(separator: "\n")
    }

    static func replyText(name: String, coming: Bool, people: Int, function: String) -> String {
        let who = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let from = who.isEmpty ? "" : " — \(who)"
        return coming ? "Yes, we're coming to \(function). \(max(1, people)) \(people == 1 ? "person" : "people").\(from)"
                      : "Sorry, we can't come to \(function). Our blessings.\(from)"
    }

    /// Opens the WhatsApp app with the reply ready. Uses the app's own link, not a web address, so the
    /// reply never passes through a web page. Only built when the person taps Reply.
    static func whatsAppURL(phone: String, text: String) -> URL? {
        guard let digits = phoneDigits(phone) else { return nil }
        var parts = URLComponents()
        parts.scheme = "whatsapp"; parts.host = "send"
        parts.queryItems = [URLQueryItem(name: "phone", value: digits), URLQueryItem(name: "text", value: text)]
        return parts.url
    }

    static func messageURL(phone: String, text: String) -> URL? {
        guard let digits = phoneDigits(phone) else { return nil }
        var parts = URLComponents()
        parts.scheme = "sms"; parts.path = "+" + digits
        parts.queryItems = [URLQueryItem(name: "body", value: text)]
        return parts.url
    }
}
