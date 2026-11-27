import Foundation

/// Apple Foundation Model on Private Cloud Compute (PCC) for receipts that on-device reading
/// can't make add up. See docs/ADR/051-private-cloud-compute-receipts.md.
///
/// Off unless BOTH are true: the app build has Apple's PCC entitlement (`entitlementGranted`,
/// flipped by hand once Apple assigns it) and the person turned it on in AI Status (opt-in).
enum CloudReceiptReading {
    /// Flip to true only after Apple assigns the PCC entitlement AND it is added to the app's
    /// entitlements; using PCC without it can crash.
    static let entitlementGranted = false
    static let settingKey = "receipts.privateCloudCompute.enabled"

    /// Whether the switch is offered in AI Status. Debug builds can show it for UI checks.
    static var isOffered: Bool {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--ui-testing-pcc-setting") { return true }
        #endif
        return entitlementGranted
    }

    static func isOn(_ defaults: UserDefaults = .standard) -> Bool {
        entitlementGranted && defaults.bool(forKey: settingKey)
    }

    /// The least receipt text the model needs: header and item rows up to the printed total.
    /// Everything after the total (payment, card, approval, member and loyalty rows) is dropped,
    /// rows naming a card or account are removed, and long digit runs are masked.
    static func minimized(_ text: String) -> String {
        let rows = String(text.prefix(40_000)).components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        var kept: [String] = []
        let sensitive = #"(?i)\b(visa|master\s?card|amex|american express|discover|debit|credit|card|acct|account|auth|approv|member|loyalty|rewards|phone|tel|cashier|op#|tran(saction)?\s?id|ref(erence)?\s?#?|aid|tvr|tsi|chip|contactless|tap)\b"#
        for row in rows {
            if row.range(of: sensitive, options: .regularExpression) != nil { continue }
            kept.append(row.replacingOccurrences(of: #"\d{12,}"#, with: "••••", options: .regularExpression))
            if row.range(of: #"(?i)^\W*(grand\s+)?total\b(?!\s*(number|tax|savings|items))"#, options: .regularExpression) != nil { break }
        }
        return String(kept.joined(separator: "\n").prefix(8_000))
    }
}
