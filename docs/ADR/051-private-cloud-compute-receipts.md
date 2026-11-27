# ADR 051: Apple Private Cloud Compute for receipts that don't add up

Status: Built on branch `feature/pcc-receipts`, switched off. Waiting for Apple to assign the Private Cloud Compute entitlement to the developer account (requested 2026-11). Not in any uploaded build.

## Context

AGENTS.md forbids network LLM calls and needs an ADR plus a privacy review for any new network use. Some real receipts (faded paper, warehouse-club coupon rows) still don't add up after the on-device readers: Vision layout reader, plain OCR, spelling-corrected OCR, the math reader and the on-device photo model. Apple offers its larger Foundation Model on Private Cloud Compute (PCC) to Small Business Program developers with no cloud API cost (WWDC26). PCC is Apple's own infrastructure: requests are not retained and are not accessible to Apple. No third-party service or our own server is involved.

## Decision

Allow PCC for exactly one feature: reading the items of a receipt whose on-device reading doesn't add up.

- **Off by default, two locks.** `CloudReceiptReading.entitlementGranted` (code constant, flipped by hand after Apple assigns the entitlement and it is added to the app's entitlements) AND the person's opt-in switch in More → AI Status → Hard receipts. The remote `aiReceiptNames` kill switch also stops it.
- **Last resort only.** Runs after every on-device step failed to add up. UI tests never reach it.
- **Least data.** Only OCR text, never the photo. `CloudReceiptReading.minimized` keeps rows up to the printed total, drops rows naming cards, accounts, approvals, members, loyalty, phone or cashier, masks digit runs of 12+, and caps at 8,000 characters.
- **Proposal, checked by code.** Its list is used only when it adds up to the subtotal/tax/total read by OCR and every amount is printed or made from printed numbers (`ReceiptModelReadingCheck`). The person still reviews and confirms every item.
- **Offline and limits.** No network, no Apple Intelligence, daily limit reached, or service error: the on-device result is shown as before. Daily limit reached is said in the scan message.

## Not decided here

Any other feature using PCC needs its own ADR.

## Before switching on

1. Apple assigns the entitlement. Add the PCC capability to the app target (`project.yml` entitlements) and confirm the provisioning profile includes it.
2. Set `entitlementGranted = true`.
3. Update the privacy policy (receipt text may be processed by Apple's Private Cloud Compute when the person turns it on) and the App Review notes.
4. Re-check the App Privacy answers in App Store Connect. Data goes to Apple's PCC, not to us, and is not retained, so "Data Not Collected" is expected to stay, but confirm against Apple's current guidance.
5. Test on TestFlight with real receipts, including airplane mode and the daily limit.
