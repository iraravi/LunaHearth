# ADR-053: Private function invitations

Status: Accepted, 2026-12-02. The user asked for an invitation with a flyer, sent on WhatsApp or by email, which people without Nam Illam can still read. The invitation could optionally show who is coming, the menu and a gift wish list. Publishing through the CloudKit public database, a web page or public iCloud share links was considered for growth and rejected by the user: "we should not show anyone info - 100% private". That is now a product rule: nothing about a function is hosted, posted or readable by anyone except the people the family sends it to.

## Decision

The invitation travels only inside the message the family sends from the iOS share sheet:
- **Card picture**, a JPEG anyone can see on any phone. It is either the family's own flyer (from Photos, re-encoded at no more than 1600 px, which drops GPS and other metadata) or a design drawn in code. The designs are Kolam, Thoranam, Simple and Photo, in four palettes, with English, Tamil or both. Kind-specific Tamil headings are used, for example திருமண அழைப்பிதழ். No artwork is bundled.
- **Details card**, a second picture. It appears only when the family turns on Menu, Gift wish list, Day plan or Who is coming. All four are off by default, and the designer warns that guest names will be seen by everyone the card is sent to. Moi, spending and guests' phone numbers are never included.
- **Calendar file** (`.ics`, floating local time, or all day). Android and iPhone calendars can add it.
- **Nam Illam invitation file** (`.namillam`, UTI `com.neuralluna.function-invitation`, versioned JSON). On iPhone it opens in Nam Illam. The guest then sees the card and can save the function as one they attend, which also adds it to the app's Calendar. If the host sends an updated card, the saved function is replaced; it is matched by the invitation's id. Opening your own card adds nothing.
- **Message text** with the name, date, venue and hosts, plus an optional line about Nam Illam. This line and a small "Made with Nam Illam" footer on the card are the only growth hooks, and the family can turn them off.

Replies are not collected anywhere. Only if the host enters a reply number does the guest's app build a reply ("Yes, we're coming… 3 people — Selvi"). It opens the WhatsApp app with the `whatsapp://` app link, not a web address, and falls back to Messages (`sms:`). The guest sends it themself.

## Safety of received files

A received file is untrusted. It is limited to 2 MB, and the flyer to 1.2 MB. It must match a known version and decode strictly. The kind and enums must be known, the civil day valid, times in range and the reply phone 8–15 digits. Text and list lengths are capped (60 items, 300 guests). A flyer that claims to be the family's own must carry an image. All of this is checked before anything is shown. The copy iOS puts in the Inbox folder is removed after reading. Nothing is saved until the person taps Save.

## Storage

FamilyFunction gains optional invitation fields: style, palette, language, headline, message, sections (a comma list: guests, menu, gifts, dayPlan), reply phone, uses own flyer, shows app note, and `receivedInvitationID`. They travel in backups and, for shared functions, in family sync, like the rest of the function. A new FunctionWish entity (functionID, title, notes) holds the gift wish list. It follows its function: in backups always, in family sync only when the function is shared, and removed with the function and with Clear functions.

Flyer pictures and the received invitation file are local sidecars in Application Support/FunctionInvitations, with file protection. Like receipt photos, they are not in SwiftData, CloudKit or backups. They are removed when the function is deleted, pruned when the Functions screen opens, and erased by Reset. Share files are written to a temporary folder, which is deleted when the share sheet closes.

## Consequences

- People without Nam Illam get a normal picture, calendar entry and text, so the invitation works for everyone.
- The family controls every recipient. Forwarding is the only way an invitation spreads further, the same as a printed card.
- Replies are not counted automatically. The host marks guests as coming in Guests & return gifts.
- No new network calls, servers or entitlements.
