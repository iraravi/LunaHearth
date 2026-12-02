# ADR-052: Moi notebook (gift registry for family functions)

Status: Accepted. The user asked for a Moi gift registry and approved the design on 2026-12-01: entry from Home, functions with totals, fast "Save & next" entry with a number pad, a people ledger, and PDF/CSV export they trigger. The suggested give-back is the same amount they gave. This records authorization to extend the household money domain (AGENTS §18) to gifts given and received.

## Scope and experience

Moi is the South Indian (Tamil) custom of giving cash or gifts at family functions and writing every gift down so the family can give back when the giver hosts. Home → Spending → Moi notebook lists functions (name, type, date, place, hosted by us or attended), a received/given overview, "Coming up" functions of people we owe, and search by name, village or function. A function page shows numbered entries in notebook order, totals and counts, and a Share menu (PDF or CSV). Quick entry stays open: the name autocompletes known people and fills village and relation; one tap picks a customary amount (101, 201, 501, 1001, 2001 for South Asian currencies); a large on-screen number pad avoids the keyboard; "Save & next" keeps a running total. People shows received vs given per person, what is still to give back (received minus given, per currency, plus unreturned gifts) and their next known function. The suggestion is advisory; the family decides what to give. No AI is used.

## Model and privacy

Three normalized SwiftData entities, all with local UUID, householdID, createdAt and modifiedAt:
- MoiFunction: name, kindRawValue, civil day `yyyy-MM-dd`, optional place/notes, hostedByUs, ISO currencyCode.
- MoiPerson: name, optional village/relation/nextFunctionDay/nextFunctionName/notes. Identity for matching is the folded name plus village (case, accent, width and spacing insensitive).
- MoiEntry: functionID, personID, amountMinorUnits (integer, zero only for a gift-only entry), currencyCode copied from the function, optional giftItem/notes.

Direction is derived from the function (hosted = received). Changing a function's currency relabels its entries rather than converting. A person created by entries is removed with their last entry unless the family added a next function or notes.

The notebook is included in local/iCloud private backups and portable backups, validated like other kinds (references must resolve to the right kind). It is deliberately excluded from family CloudKit sync (`makeSyncSnapshot` and the shared-zone allowlist): gift amounts between relatives are sensitive, and older household builds would reject the new kinds. Sharing the notebook through family sync needs a separate decision. Data controls can clear the notebook on its own; local reset removes it.

Export is produced only when the person picks Share: CSV (UTF-8 with BOM, spreadsheet formula prefixes neutralised) or an A4 PDF drawn on device with UIKit. Nothing is sent anywhere by the app.

## Validation

Unit tests cover number-pad input and exact amounts, validation, person matching and suggestions, ledger/give-back maths and ordering across currencies and gifts, export order and CSV escaping, PDF pagination, repository create/edit/delete/prune, currency relabeling, duplicate-person protection, backup round trip, damaged references, exclusion from sync snapshots and cleanup isolation. A UI test drives fast entry from the fixture and checks totals and the ledger.
