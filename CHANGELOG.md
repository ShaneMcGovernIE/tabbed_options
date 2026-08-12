# Changelog

## [0.2.0] - 2026-08-12

### Changed

- Every tab's rows are now sorted alphabetically by label -- GAME, GFX,
  SND, MODS and OTH -- not just the MODS tab.  The order no longer depends
  on the engine's build order or a mod's load order.

## [0.1.0] - 2026-08-12

### Added

- Redesigned OPTIONS menu with a header tab bar: GAME / GFX / SND / MODS,
  replacing the single flat list.
- MODS tab collects rows other mods add through the `ui.options.rows` hook
  and sorts them alphabetically by label, with a fixed MOD MANAGER row that
  opens the mod manager.
- Up on the first row climbs onto the tab bar (active tab blinks);
  Left/Right switch tabs; Down or A returns to the list.
- Rows can declare an optional `tab` field
  (`"game" | "gfx" | "snd" | "mods" | "other"`); unrecognised values land in
  an auto-appended OTH tab.
- The last-visited tab is remembered across opens within a session.
- Value stepping, the exit sound and the platform row filters are preserved
  from the builtin menu.

### Changed

- The options rows render in the builtin menu's boxed layout (four 20x4
  boxes, CANCEL fixed on the bottom row), shifted down one tile so the tab
  bar owns the top row.
- The active tab is highlighted with an outline frame around its label
  (blinking while the bar is focused), not a filled box.

### Fixed

- Closing the menu no longer wipes the screen to white.  A screen that pops
  itself from inside its own `exit()` method recurses through
  `StateStack:pop`'s exit lifecycle hook, popping the state beneath it
  (the overworld) and leaving an empty stack that renders as a white box.
  The close path is now inlined in `update` exactly like the builtin menu,
  and the screen defines no `exit()` method.
