import CryptoKit
import Foundation

/// A guest's answer, sealed on their iPhone so only the host's phone can read it (ADR-054).
struct InvitationReply: Codable, Equatable, Sendable {
    static let currentVersion = 1
    var version = InvitationReply.currentVersion
    let name: String
    let village: String?
    let phone: String?
    let coming: Bool
    let people: Int
    /// The private code from a guest's own invitation, when the host sent one.
    let code: String?
    let sentAt: Date
}

enum InvitationReplyError: LocalizedError, Equatable {
    case nameNeeded, unreadable, notSent
    var errorDescription: String? {
        switch self {
        case .nameNeeded: "Add your name so the hosts know who is replying."
        case .unreadable: "This reply could not be read."
        case .notSent: "Your reply couldn't be sent through iCloud. Check that you're signed in to iCloud, or reply on WhatsApp instead."
        }
    }
}

enum InvitationReplyRules {
    static let maxSealedBytes = 4_096
    static let maxPeople = 30
    static let keepDays = 30
    private static let info = Data("NamIllam invitation reply v1".utf8)

    // MARK: Mailboxes, keys and codes

    /// 32 random hex characters. Not derived from anything about the function.
    static func newBox() -> String { randomHex(16) }
    /// 16 random hex characters for one guest's own invitation.
    static func newCode() -> String { randomHex(8) }

    private static func randomHex(_ bytes: Int) -> String {
        var generator = SystemRandomNumberGenerator()
        return (0..<bytes).map { _ in String(format: "%02x", UInt8.random(in: 0...255, using: &generator)) }.joined()
    }

    static func isBox(_ text: String) -> Bool { text.count == 32 && text.allSatisfy(\.isHexDigit) && text == text.lowercased() }
    static func isCode(_ text: String) -> Bool { text.count == 16 && text.allSatisfy(\.isHexDigit) && text == text.lowercased() }
    static func isPrivateKey(_ data: Data) -> Bool { (try? Curve25519.KeyAgreement.PrivateKey(rawRepresentation: data)) != nil }
    static func isPublicKey(_ data: Data) -> Bool { (try? Curve25519.KeyAgreement.PublicKey(rawRepresentation: data)) != nil }

    static func newPrivateKey() -> Data { Curve25519.KeyAgreement.PrivateKey().rawRepresentation }

    static func publicKey(for privateKey: Data) -> Data? {
        (try? Curve25519.KeyAgreement.PrivateKey(rawRepresentation: privateKey))?.publicKey.rawRepresentation
    }

    // MARK: Sealing

    static func validate(_ reply: InvitationReply) throws {
        let name = reply.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw InvitationReplyError.nameNeeded }
        guard name.count <= FunctionRules.maxText, (reply.village?.count ?? 0) <= FunctionRules.maxText,
              (reply.phone?.count ?? 0) <= FunctionRules.maxPhone,
              reply.phone.map({ InvitationRules.phoneDigits($0) != nil }) ?? true,
              (1...maxPeople).contains(reply.people), reply.code.map(isCode) ?? true,
              reply.version == InvitationReply.currentVersion else { throw InvitationReplyError.unreadable }
    }

    private static func key(_ secret: SharedSecret, box: String) -> SymmetricKey {
        secret.hkdfDerivedSymmetricKey(using: SHA256.self, salt: Data(box.utf8), sharedInfo: info, outputByteCount: 32)
    }

    /// A fresh one-time key for every reply, then ChaCha20-Poly1305. Output: one-time public key, then the sealed box.
    static func seal(_ reply: InvitationReply, box: String, hostKey: Data) throws -> Data {
        try validate(reply)
        let host = try Curve25519.KeyAgreement.PublicKey(rawRepresentation: hostKey)
        let once = Curve25519.KeyAgreement.PrivateKey()
        let secret = try once.sharedSecretFromKeyAgreement(with: host)
        let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .secondsSince1970
        let sealed = try ChaChaPoly.seal(try encoder.encode(reply), using: key(secret, box: box)).combined
        let data = once.publicKey.rawRepresentation + sealed
        guard data.count <= maxSealedBytes else { throw InvitationReplyError.unreadable }
        return data
    }

    static func open(_ data: Data, box: String, privateKey: Data) throws -> InvitationReply {
        guard data.count > 32, data.count <= maxSealedBytes,
              let mine = try? Curve25519.KeyAgreement.PrivateKey(rawRepresentation: privateKey),
              let once = try? Curve25519.KeyAgreement.PublicKey(rawRepresentation: data.prefix(32)),
              let secret = try? mine.sharedSecretFromKeyAgreement(with: once),
              let sealed = try? ChaChaPoly.SealedBox(combined: data.dropFirst(32)),
              let plain = try? ChaChaPoly.open(sealed, using: key(secret, box: box)) else { throw InvitationReplyError.unreadable }
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .secondsSince1970
        guard let reply = try? decoder.decode(InvitationReply.self, from: plain) else { throw InvitationReplyError.unreadable }
        try validate(reply)
        return reply
    }

    // MARK: Matching a reply to a guest

    struct Candidate: Equatable, Sendable {
        let guestID: UUID
        let name: String
        let village: String
        let phone: String
        let code: String?
    }

    /// The guest this reply is from: their private code first, then phone, then name and village.
    /// A name alone matches only when exactly one guest has it. nil means a new guest.
    /// Guests who were sent their own invitation can only be matched by its code, so a reply from a
    /// forwarded or group invitation never changes them.
    static func match(_ reply: InvitationReply, among all: [Candidate]) -> UUID? {
        if let code = reply.code, let guest = all.first(where: { $0.code == code }) { return guest.guestID }
        let guests = all.filter { $0.code == nil }
        if let phone = reply.phone.flatMap(InvitationRules.phoneDigits) {
            let tail = String(phone.suffix(10))
            let same = guests.first { guest in
                let digits = FunctionRules.digits(guest.phone)
                return digits.count >= 8 && (digits.hasSuffix(tail) || tail.hasSuffix(digits))
            }
            if let same { return same.guestID }
        }
        let name = MoiRules.fold(reply.name)
        let named = guests.filter { MoiRules.fold($0.name) == name }
        if let village = reply.village.map(MoiRules.fold), !village.isEmpty,
           let guest = named.first(where: { MoiRules.fold($0.village) == village }) { return guest.guestID }
        return named.count == 1 ? named[0].guestID : nil
    }
}
