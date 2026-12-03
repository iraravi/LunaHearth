# ADR-056: AI function planner, Functions on Home, home lists, Birthday, more card designs

Status: Accepted, 2026-12-02. The user asked for AI that "asks questions and plans" a function, chose "Gifts" as the visible name for moi (the app is for families across India and abroad), and asked for Functions to move out of More into the Home tab.

## AI function planner

A hosted function has a **Plan** tile that opens "Plan with AI", a short chat:
1. About how many people are coming? (Under 50, 50–150, 150–300, Over 300; picked for you from the guest list's head count when there is one.)
2. Will you serve food? (Vegetarian meal, Veg and non-veg, Snacks and sweets, No food.)
3. Anything else? (Pooja or prayers, Photos and video, Music, Decoration, Guests from out of town, Return gifts) and an optional note in the family's own words, up to 300 characters.

It then suggests lines for the function's Checklist (with how many days before), Day plan (with times), Menu and Shopping. Every line starts ticked; tapping a line leaves it out. **Nothing is saved until the family taps "Add N"** (AGENTS: AI output is a proposal until the user confirms). Lines already on the function's lists are not suggested, and are skipped again when adding. Checklist due dates are that many days before the function but never before today; menu servings come from the crowd size, capped at the function limit; duplicate shopping items are skipped.

**On-device only.** Suggestions come from Apple's Foundation Models on the device through `OnDeviceModel` (feature `aiPlanner`, which the remote config can switch off). Answers and the note never leave the phone. The note is treated as untrusted data in the instructions; the model is told not to give medical, legal, religious-ruling, safety or money advice, or prices.

**Fallback.** When the model is unavailable, switched off, on an older iOS, or answers badly (fewer than three usable checklist lines after cleaning), the planner shows a ready-made plan for the kind of function, built from the same answers, and says why. Model output is trimmed, must contain letters, is at most 80 characters, at most 12 lines per section, and de-duplicated; times outside the day are dropped.

## Functions on Home

Functions moved from More to the Home tab as a card (narrow and wide layouts) that shows the next function and how far away it is. More now has three groups: Family; Settings (Preferences, Apple connections, Privacy & data, AI Status); Help.

## "Gifts" wording

All visible "Moi" text says "Gifts" (Gifts received / given, Write a gift, Gift book, Gifts by year, Gift settings, Lock gifts with Face ID). Code names (`MoiRules`, `moi.*` identifiers, stored fields) are unchanged, so there is no migration.

## Finding the planner

Besides the Plan tile, a hosted function shows a "Plan with AI" banner under the quick actions until its checklist has five jobs.

## Functions with your home

ADR-052 kept function lists apart from home lists. The user asked for function jobs and shopping on the home lists ("sometimes home groceries will be used") and for function spending to count at home. Each function now has two switches under **With your home** in Edit function, both off by default:
- **Show on home lists** (hosted functions): the function's jobs show at the end of Reminders and its shopping at the end of Groceries, each under "For <function>". Checking one off there checks it off on the function too. The planner's review offers the same switch ("Also show on home lists").
- **Count in home expenses**: the function's spending is added to the monthly home expenses, named "<payee> · <function>".

Items stay linked to their function and stay out of the home-only arrays (`tasks`, `groceries`, `expenses`), so clearing the home shopping list, receipt matching, pantry suggestions and Apple Reminders delivery never touch them. Two additive fields on FamilyFunction (`showOnHomeLists`, `countInHomeSpending`), carried in backups as optional values; no migration.

## Birthday

A plain **Birthday** kind joins "60th or 80th birthday", with an evening plan (decorations, guests arrive, cake cutting, dinner), cake and balloons. Its card says "Birthday party".

## More card designs

Traditional designs: Rangoli, Toran, Classic, Paisley, Lotus, Diya, Mandala, Temple arch, Marigold. Modern designs: Clean, Bold, Minimal, Split, Arch, Confetti. Palettes: Maroon & gold, Turmeric & green, Peacock blue, Ivory, Rose pink, Royal purple, Emerald & gold, Midnight & silver, Saffron. All are drawn in code (no bundled artwork) and chosen from small live previews of the family's own card. A card sent with a new design or palette opens in the app only on this version or later; the picture itself works everywhere.

## Consequences

- The planner writes through the existing task, plan item, meal and grocery paths.
- UI tests reach Functions from Home (`home.functions`).
