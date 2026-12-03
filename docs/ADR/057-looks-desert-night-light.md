# ADR-057: Looks — Desert, Night, Midnight and Light

## Status

Accepted, 2026-12-02. Midnight added 2026-12-03.

## Context

The user asked for a "real desert theme" like a reference dashboard: a sand-dune scene behind see-through dark glass cards with cream text and amber highlights. They then asked for two more looks: a real night sky with stars, and a white look with a moon. After 3.0 shipped they asked for a deep dark "midnight" look as well.

Before this, the app followed the iPhone's light or dark setting, and dark mode was plain navy.

## Decision

- **More → Preferences → Look** offers **Desert** (the default), **Night**, **Midnight** and **Light**. Desert, Night and Midnight use the dark colour scheme; Light uses the light one. The choice is stored on the device (`appearance.look`).
- Each look has a background scene (`LookBackdrop.swift`):
  - Desert: a real photo of golden dunes ("Sunset over rolling sand dunes" by Philipp, unsplash.com/photos/MKKs8DQpKfE, Unsplash licence: free for apps, no credit required), shaded darker so text stays readable. The user found the drawn dunes looked artificial. It adds about 370 KB to the app.
  - Night (drawn in code): a deep blue sky with a faint Milky Way and fixed-position stars.
  - Midnight (drawn in code): near-black with a faint blue lift at the bottom and a thin crescent moon high on the right; no stars or photo, for people who want the darkest, plainest look.
  - Light (drawn in code): white with a pale moon high on the right.
- Pages call `hearthCanvas(_:)` instead of `background(canvas)`. Each page draws the scene with its own tint on top. iOS cannot make tab containers transparent, and a single scene at the root would let pushed pages show through each other.
- Page canvases are now see-through, and cards are dark glass in Desert, Night and Midnight. The glass takes its hue from the scene, so one dark palette serves all three dark looks.
- Text on amber tiles and on prominent buttons uses a solid `onHighlight` colour, because the page canvas is no longer opaque.
- The page's one standout tile uses `highlight`: near-black in Light, amber in the dark looks.
- Increase Contrast keeps canvases and cards nearly opaque.

## Consequences

- The default look changes from "follow the iPhone" to Desert. People who want a bright app pick Light.
- UI test launches start in Light, or in Desert, Night or Midnight with `--dark`, `--night` or `--midnight`, by writing the look setting at launch. The picker still works afterwards.
- The launch screen is still plain white, so it flashes briefly before a dark look loads.
