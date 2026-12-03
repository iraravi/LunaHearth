# ADR-055: The guest list is the invitation tracker

Status: Accepted, 2026-12-02. The user found the invitation screen confusing: it asked for recipients, then WhatsApp asked again. They pointed out that in India most invitations are given in person or by phone call, so inviting is mainly about keeping track of guests. The app is for families across India and abroad, not one region, so the card has no built-in regional language. They chose privacy and a simple design over a web page or linking Apple Invites.

## Decision

**Guests first, then invite.** A guest is added with no invitation yet and shows as **To invite**. Tapping **Invite** asks how:
- **In person** or **Phone call**: the guest is marked invited with the date and how.
- **Send a card…**: opens the share sheet with that guest's own card (ADR-054). The guest is marked invited when the sheet reports it was sent.

A guest's stage is worked out from what is stored, not stored separately: Coming or Not coming from their answer; otherwise Invited when `invitedAt` is set, or To invite. FunctionGuest gains `inviteMethodRawValue` (inPerson, call or card). "Not invited yet" in a guest's menu puts them back, for a mistaken tap. The answer formerly labelled "Invited" is now "No answer yet"; its stored value is unchanged.

The Guests screen shows To invite, Invited and Coming at the top, with filters for each stage, so "To invite" works as the visiting and calling checklist.

**The card is simple.** The Invitation card screen offers Traditional designs (Rangoli, Toran, Classic), Modern designs (Clean, Bold: a large date and plain type) or the family's own flyer, colours, a reply phone, and "More options" for a heading and message in any language, and menu, day plan or gift wish list. It has one button, "Send to a group", which does not change the guest list. Removed from the screen: the language choice, guest names on the card, the photo design, "Made with Nam Illam", the in-app replies switch (always on) and "picture only". Cards are drawn in English. Invitation files from early test builds that say Tamil or both still open, drawn in English.

Old choices (the photo design, "Made with Nam Illam", replies off, guest names) are dropped when a saved card is read, so every preview matches what is sent. The function page shows a small picture of the card; tapping it opens the card.

**Apple Invites.** No app can create or read Apple Invites. The card screen says that a family using Apple Invites can send its link and mark guests invited in Guests.

## Consequences

- Guests added before this change with no `invitedAt` show as To invite until marked.
- Additive model field; no migration. Backups carry the new field and validate its value.
