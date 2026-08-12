# Tabbed Options

Redesigns the OPTIONS menu with a header tab bar — **GAME / GFX / SND / MODS** — that groups the engine's flat option list into categories, and collects the rows other mods add into a MODS tab that is sorted alphabetically. Works on Red/Blue/Yellow.

## Try it

```sh
# 1. install: copy the folder into the game's mods/ directory
cp -r mods/tabbed_options <game-dir>/mods/

# 2. run the game, open OPTIONS, and use the tabs at the top
love .
```

## How the tabs work

- **GAME** — text speed, battle animation/style/layout/size/background, the ruleset, game speed, controls, and the touch pad.
- **GFX** — performance, colors, tilt, GBC FX, zoom, void fill, video mode, orientation, faithful ratio, max FPS, UI layout, and any mod render-pipeline rows.
- **SND** — music/SFX/Pikachu volume and the music filter.
- **MODS** — every row other mods add through the `ui.options.rows` hook, sorted alphabetically by label, with a fixed **MOD MANAGER** row that opens the full mod manager.

To reach the tabs, press **Up** on the first option row — the active tab blinks — then **Left/Right** to switch, **Down** or **A** to return to the list. Value stepping works exactly as before: **Left/Right** step a focused row, **A** activates or steps it, **B** or **START** exits.

## The `tab` field (for other mod authors)

A row your mod adds to `ui.options.rows` may declare an optional `tab` field to opt out of the default MODS tab:

```lua
mod.hooks:wrap("ui.options.rows", function(nextFn, game, rows)
  rows[#rows + 1] = {
    id = "my_setting",
    label = "MY SETTING",
    value = function() return "ON" end,
    step = function() return true end,
    tab = "game", -- "game" | "gfx" | "snd" | "mods" | "other"
  }
  return nextFn(game, rows)
end)
```

An unrecognised `tab` value drops the row into the auto-appended OTH tab. Without the field, the row goes to MODS (alphabetical).

## Notes

- The screen is registered as a replacement for `OptionsMenu`; if it ever fails to construct, the game falls back to the built-in options menu.
- The row list is harvested from the engine at open time, so new engine options and other mods' rows appear automatically — nothing is copied or hardcoded beyond the tab assignments.
- Engine rows the mod does not recognise by id yet land in the MODS tab rather than vanishing.
