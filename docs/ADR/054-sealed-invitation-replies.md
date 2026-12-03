# ADR-054: Sealed invitation replies through iCloud

Status: Accepted, 2026-12-02. The user asked that guests' replies update the guest list automatically, with no manual entry. They chose an end-to-end encrypted iCloud relay for iPhone guests over a one-tap reply file. They accepted that this changes the rule in ADR-053 ("nothing in iCloud's shared store") to "nothing *readable* in iCloud's shared store". An Android web reply page was discussed and deferred: it would need a website and a relay server we run.

## Decision

**Invited without typing twice.** People are invited from the Guests screen, one row at a time:
- Guests are added by typing them in, or with "From Contacts", which uses the system contact picker. It gives the app only the people tapped and needs no Contacts permission. Anyone already on the list (same contact, or same name and village) is reused, not added twice.
- Each guest has an Invite button. It opens the share sheet with that guest's own invitation, carrying a private 16-hex code so their reply matches them exactly. When the share sheet reports it was sent, the guest is marked sent with the date, and the button becomes "Send again".

Revised 2026-12-02: the first version had a "Sending to" contact picker on the Invite screen. The user found it confusing, because WhatsApp then asks again who to send to (no app can choose a WhatsApp chat for the user). The Invite screen now only designs the card; its send button is for WhatsApp groups and anyone not on the list, and does not change the guest list. Anyone who replies in Nam Illam is still added to Guests on their own.

**Sealed replies.** When the host makes the invitation, the function gets a random 32-hex mailbox name and a Curve25519 key pair:
- The private key is stored on FamilyFunction. It travels only where the function already does: encrypted backups, and family sync when the function is shared, so co-hosts collect replies too.
- The invitation file carries the mailbox name and the public key.

A guest with Nam Illam taps "Send: we're coming" (or "can't come") with a head count, name and optional village and phone:
- The reply is sealed on their iPhone with a fresh one-time X25519 key, HKDF-SHA256 (with the mailbox as salt) and ChaCha20-Poly1305.
- It is saved as one `InviteReply` record in the CloudKit public database: `box` (mailbox name) and `sealed` (bytes), nothing else.
- Sending again replaces the same record.

**Collection.** The host's iPhone checks each hosted function's mailbox, from when the invitation is made until 30 days after the function. It checks when the app becomes active and when Guests opens.
- It opens each reply, matches the guest, sets Coming or Not coming, the head count and "Replied in Nam Illam", then deletes the record.
- Unreadable records in the mailbox are deleted too.
- An older reply never overrides a newer one.

**Matching** goes in this order:
1. the guest's private code;
2. phone number (last 10 digits);
3. name with village;
4. a name that only one guest has.

Otherwise the reply becomes a new guest. A guest who was sent their own invitation can be changed only through its code, so a reply from a forwarded or group invitation never changes them.

## Privacy and safety

- Readable by nobody but the host household: Apple, the publisher and other users see a random mailbox name and ciphertext. Records cannot be listed (only `box` is queryable). A reply is at most 4 KB and decoded strictly. Every reply field is length-checked and validated.
- Anyone holding a forwarded invitation can send a reply, as with any paper card. Such replies arrive as new guests, or update only guests without a private code.
- The invitation file itself is still never uploaded (ADR-053). Guests without Nam Illam still reply in WhatsApp or Messages, and the host marks them from the status menu.
- The publisher must create the record type, indexes and roles in CloudKit Console before release (CLOUDKIT_SETUP.md). UI tests use an offline relay and never reach iCloud.
- App privacy: replies are end-to-end encrypted, and the developer cannot read them or link them to anyone, so no new "data collected" category applies.

## Consequences

- Hosts see replies without typing. Replies need the guest to be signed in to iCloud; otherwise sending explains this and offers WhatsApp.
- Restoring a backup restores the key, so pending replies still open. If a function is not shared, only this household's phones collect.
