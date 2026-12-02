# ADR-052: Function planner with moi register

Status: Accepted. The user asked for a Moi gift registry, then widened it to a Function Planner with moi inside each function. Decisions agreed on 2026-12-01: entry point More → Functions (no sixth tab); v1 includes details with a Calendar link, guests, moi register, return gifts, checklist, shopping, budget and spending, menu, vendors, day plan and the moi extras; function lists are kept apart from home lists; sharing is chosen per function ("Share with family" off by default, "Include moi amounts" off by default). This records authorization to extend the household money domain (AGENTS §18) to gifts given and received and to function budgets.

## Scope and experience

A function is a wedding, housewarming or other family function we host, or one we attend. Kinds include condolence and a custom "Other". Details: name, kind, civil day, optional muhurtham time, venue, hosts, currency, budget and planned return gifts. "Show in Calendar" keeps one app Calendar event in step with the function.

A hosted function opens to: Guests & return gifts (families or people typed by hand, invited / coming / not coming, head count, return gift given; nothing is sent), Checklist, Shopping, Menu, Day plan (timeline), Budget & spending and Vendors (role, contact, agreed, advance, balance). An attended function shows Moi given and spending. Each function can turn its moi register off.

Moi register (South Indian custom of writing down every gift so it can be returned): numbered entries in notebook order; fast entry with name suggestions (this function's guests first), a big number pad and customary amounts (101…2001), per-entry currency, gift item with an optional value, "given together with", phone, "check this later", unknown givers, and "added by" (the name chosen for this phone). Paper notebooks can be typed or pasted one line per entry, or read from a photo with on-device Vision; every line is shown for checking and nothing is saved until the person confirms. People shows received, given and still to give back per currency; received moi is matched oldest first against what we gave to mark each entry given back, partly or not yet, and the family can mark an entry as given back outside the app. The suggested return follows a rule the family picks: same, same plus a fixed amount, or round up to the next customary amount ending in 1. Totals per function, per person and per year. Moi given at an attended function can optionally be added to that function's spending.

Privacy: moi can be locked behind Face ID / passcode (LocalAuthentication, unlock lasts until the app goes to the background). Opt-in local reminders three days before the function of someone we owe show the name and function only, never amounts. Amounts never appear in widgets, the watch, notifications or Today. PDF/CSV export happens only when the person taps Share.

## Register and planning aids (2026-12-02)

The register sorts by order written, largest first, name or village (grouped with totals), and filters to entries to check, not given back (known givers only) or gifts; the entry number always stays the order written. Swipe or long press marks given back, edits or deletes (with confirmation). "At a glance" (folded by default, with average and largest still shown) gives givers, average, largest, most frequent amount, a single-series bar chart of amounts banded at the customary amounts, and the towns most moi came from, all in the function's main currency. Quick entry shows earlier moi with the chosen person, a suggested amount with one-tap "Use" when we are giving back (from the family's give-back rule), a warning when that person is already in this register, and Undo for the entry just saved. A function page shows a countdown, a "Getting ready" card (checklist, guests replied, return gifts, budget used or over) and quick buttons to write moi, add a guest, add a job or add spending. Functions can be shown as all, we host or we attend; People can be filtered (to give back, we gave more) and sorted (name, most to give back, most recent).

Function dishes may be planned for up to 2,000 servings; home recipes keep the 1–20 limit used for pantry scaling.

## Layout on iPad, iPhone Duo and other phones

Layout follows available space, not device model or hinge posture (`FunctionLayout`): at 650 points or wider and without accessibility text sizes, the function list, function page, People and moi register use two columns, and quick entry places the number pad beside the name fields (iPad, an open iPhone Duo, a phone turned sideways or a wide Split View window). Below 700 points of height the number pad and amount shrink so Save stays in reach. Sheets for moi entry use page sizing on iPad. Changing size or posture re-lays out the screen without losing a draft.

## Model

New normalized SwiftData entities, each with local UUID, householdID, createdAt and modifiedAt:
- FamilyFunction: name, kind, customKind, day, startMinutes, venue, hosts, hostedByUs, currencyCode, moiEnabled, sharedWithFamily, shareMoi, calendarEventID, returnGiftsPlanned, budgetMinorUnits, notes.
- FunctionContact: one people list for guests and moi givers: name, village, relation, phone, group (person/couple/family), next function, notes. Matching is folded name plus village; a person picked from suggestions always wins over typed text.
- FunctionGuest (functionID, contactID, status, headCount, returnGiftGiven), MoiEntry (functionID, optional contactID, amountMinorUnits, currencyCode, gift item/value, jointWith, settledManually, needsCheck, addedBy, optional expenseID, notes), FunctionVendor (role, name, phone, agreed and advance in minor units, currency) and FunctionPlanItem (minutes after midnight, title, notes, isDone).

Existing features are reused, not copied: HouseholdTask, GroceryItem, HouseholdExpense and MealPlanEntry gain an optional `functionID`. The repository keeps tagged records in separate arrays (functionTasks, functionGroceries, functionExpenses, functionMeals), so the everyday arrays that feed Today, Lists, monthly Expenses, widgets, the watch and Apple Reminders delivery never see them. Function tasks never get a Reminders delivery link. Duplicate shopping checks are per list. The same editors (QuickAdd, Expense editor) are used with the tag set.

Additive schema; the earlier unreleased MoiFunction/MoiPerson kinds from this branch are replaced and never shipped.

## Backup and family sync

Private and portable backups contain every function record and tagged item, validated by kind; a tagged item's function may be absent (sync leaves out private functions) but a present target must be a FamilyFunction.

Family sync sends a function, its guests, vendors, day plan and tagged items only when "Share with family" is on, its moi entries only when "Include moi amounts" is also on, and only the people those shared records point to. The new kinds are on the CloudKit allowlist and may be deleted. Turning sharing off (confirmed in the editor) sends tombstones; another phone removes the function and what belongs to it, except that a phone holding its own unshared moi for that function keeps the function as private instead of losing that moi. A removed person stays while anything on that phone still points at them. Older app versions reject the new kinds, so the editor says that everyone needs the latest version before sharing; nothing changes for families who never share a function.

## Validation

Unit tests cover the number pad, validation, people matching (phone and Tamil script), ledger and oldest-first return status, give-back rules, notebook parsing, CSV/PDF export, planner validation and summaries, repository create/edit/delete/prune, picked and unknown givers, moi-to-spending, separation from home lists and Reminders delivery, guests/vendors/day plan, Calendar event sync, backup round trip, private-by-default sync snapshots with per-function and per-moi sharing, damaged references and cleanup isolation. A UI test drives More → Functions, a planned function's guests and checklist, fast moi entry and the people ledger.
