import Foundation
import Testing
@testable import LunaHearth

struct CloudReceiptReadingTests {
    @Test func offUntilEntitlementAndOptIn() throws {
        let defaults = try #require(UserDefaults(suiteName: "pcc-test-\(UUID().uuidString)"))
        #expect(!CloudReceiptReading.isOn(defaults))
        defaults.set(true, forKey: CloudReceiptReading.settingKey)
        // The entitlement constant stays false until Apple approves; the opt-in alone never turns it on.
        #expect(CloudReceiptReading.isOn(defaults) == CloudReceiptReading.entitlementGranted)
        #expect(!CloudReceiptReading.entitlementGranted)
    }

    @Test func minimizedKeepsItemsAndDropsPaymentDetails() {
        let text = """
        COSTCO
        MEMBER 111122223333
        1996645 METHOD BODY 4.97 A
        0000401809 / 2034323 2.00-A
        SUBTOTAL 40.41
        TAX 2.35
        **** TOTAL 42.76
        Visa Resp: APPROVED
        XXXXXXXXXXXX4242 CHIP READ
        AID: A0000000031010
        Thank You!
        """
        let sent = CloudReceiptReading.minimized(text)
        #expect(sent.contains("1996645 METHOD BODY 4.97 A"))
        #expect(sent.contains("0000401809 / 2034323 2.00-A"))
        #expect(sent.contains("SUBTOTAL 40.41"))
        #expect(sent.contains("TOTAL 42.76"))
        #expect(!sent.contains("MEMBER"))
        #expect(!sent.contains("111122223333"))
        #expect(!sent.contains("Visa"))
        #expect(!sent.contains("4242"))
        #expect(!sent.contains("AID"))
        #expect(!sent.contains("Thank"))
    }

    @Test func totalNumberOfItemsRowDoesNotEndTheReceipt() {
        let sent = CloudReceiptReading.minimized("A 1.00\nTOTAL NUMBER OF ITEMS 1\nSUBTOTAL 1.00\nTOTAL 1.00\nCHANGE 0.00")
        #expect(sent.contains("SUBTOTAL 1.00"))
        #expect(!sent.contains("CHANGE"))
    }

    @Test func longDigitRunsAreMasked() {
        #expect(CloudReceiptReading.minimized("GIFT 123456789012345 5.00\nTOTAL 5.00").contains("GIFT •••• 5.00"))
    }

    @Test func outputIsCapped() {
        let long = (0..<2_000).map { "ITEM \($0) 1.00" }.joined(separator: "\n")
        #expect(CloudReceiptReading.minimized(long).count <= 8_000)
    }

    @Test func readerStaysOffWithoutEntitlement() async throws {
        let outcome = try await PrivateCloudReceiptReader().read(text: "A 1.00\nTOTAL 1.00")
        #expect(outcome == .off)
    }
}
