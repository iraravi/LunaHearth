# Nam Illam 3.0 submission

## 3.0.1 — 3 December 2026

3.0 was approved and is live. 3.0.1 (build 106) adds the Midnight look and was submitted for App Review; it is **Waiting for Review** and releases automatically after approval.
- What's New: the Midnight look, in More > Preferences > Look.
- Description and promotional text now mention Midnight. Screenshots carried over from 3.0.
- Build 106 is on TestFlight in all three groups; Ravi Home was sent for beta review.
- Known: on the wide iPhone Duo screen the crescent moon shows behind the Functions search box. Move it in a later build.

## Status — 2 December 2026

Version 3.0 with build 105 was submitted for App Review and is **Waiting for Review**. It releases automatically after approval.

Build 105 (Release configuration, no receipt debug) is also on TestFlight:
- Developer Receipt Debug (internal)
- LunaHearth Beta (internal)
- Ravi Home (external): "What to Test" notes added and sent for beta review.

## Done

- [x] Version 3.0 created in App Store Connect; description, What's New, promotional text, keywords, support and marketing URLs saved from `en-US-3.0.json`.
- [x] Review notes: the Watch app needs the iPhone app; no sign-in.
- [x] Screenshots, Desert look:
  - iPhone 6.9": 9, including Functions, a wedding and Plan with AI.
  - iPad 13": 9.
  - iPhone Duo: 5 (Today, Home, Functions, Wedding, Plan with AI), 2853 × 2007.
  - Apple Watch: 2.
- [x] Age rating questions answered (no dating, no shared location). Rating stays 4+.
- [x] Accessibility published for iPhone and iPad: Larger Text, Dark Interface, Reduced Motion, Sufficient Contrast. VoiceOver is not declared until it is tested on a device.
- [x] App Privacy unchanged: Data Not Collected.
- [x] In-app help has a new "Plan a family function" guide.
- [x] 581 unit tests passed; phone, iPad and Duo UI screenshot runs passed.

## Still open

- [ ] Test build 105 on a real iPhone and Apple Watch.
- [ ] Real-phone receipt testing (the Costco receipt still reads wrong).
- [ ] China: security assessment and AI content declaration (due 2027-01-31), only if China availability is turned on. Current availability is India, US and Canada.
- [ ] Test VoiceOver, then add it to the accessibility declaration.
