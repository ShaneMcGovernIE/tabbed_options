-- Standalone: luajit mods/tabbed_options/tests/tabbed_options_test.lua
-- Loads the mod through the real headless loader and asserts the tab
-- classification (pure bucket), the screen construction from the harvested
-- vanilla + hooked rows, and the tab-bar navigation.

package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.modkit")
local Data = require("src.core.Data")
Data:load()

local run = T.sdk.loadMod("mods/tabbed_options", { data = Data })
T.eq(#run.errors, 0, "loads clean")
local bucket = run.loader.exports.tabbed_options.bucket

local function sortedByLabel(rows)
  local prev = nil
  for _, r in ipairs(rows) do
    local label = tostring((r and r.label) or (r and r.id) or ""):lower()
    if prev and label < prev then return false end
    prev = label
  end
  return true
end

-- ------- classification (pure)

local rows = {
  { id = "textSpeed", label = "TEXT SPEED" },
  { id = "battleStyle", label = "BATTLE STYLE" },
  { id = "musicVol", label = "MUSIC VOL" },
  { id = "sfxVol", label = "SFX VOL" },
  { id = "colors", label = "COLORS" },
  { id = "tilt", label = "TILT" },
  { id = "zoom", label = "ZOOM" },
  { id = "mods", label = "MODS" }, -- the engine manager row: must be dropped
  { id = "pipeline:bloom", label = "BLOOM" },
  { id = "zeta", label = "ZETA TOGGLE" },
  { id = "alpha", label = "ALPHA TOGGLE" },
  { id = "declared", label = "DECLARED", tab = "snd" },
  { id = "bogus", label = "BOGUS", tab = "nope" },
}
local b = bucket(rows)
T.eq(#b.game, 2, "engine gameplay rows bucket to game")
T.eq(#b.gfx, 4, "engine display rows + a pipeline row bucket to gfx")
T.eq(#b.snd, 3, "engine sound rows + a declared-tab row bucket to snd")
T.eq(#b.other, 1, "a declared-but-unknown tab buckets to other")
T.eq(b.other[1].id, "bogus", "the bogus row lands in other")
T.eq(#b.mods, 2, "unclassified mod rows bucket to mods")
T.eq(b.mods[1].id, "alpha", "mods sort alphabetically by label")
T.eq(b.mods[2].id, "zeta", "mods sort alphabetically by label")
local sawEngineMods
for _, r in ipairs(b.mods) do if r.id == "mods" then sawEngineMods = true end end
T.eq(sawEngineMods == nil, true, "the engine MODS row is dropped from buckets")
T.eq(sortedByLabel(b.game), true, "game bucket sorts alphabetically")
T.eq(sortedByLabel(b.gfx), true, "gfx bucket sorts alphabetically")
T.eq(sortedByLabel(b.snd), true, "snd bucket sorts alphabetically")
T.eq(sortedByLabel(b.mods), true, "mods bucket sorts alphabetically")
T.eq(sortedByLabel(b.other), true, "other bucket sorts alphabetically")

-- ------- the screen

local function newStack()
  local stack = { states = {} }
  function stack:push(state, ...)
    table.insert(self.states, state)
    if state.enter then state:enter(...) end
  end
  function stack:pop()
    local state = table.remove(self.states)
    if state and state.exit then state:exit() end
    return state
  end
  function stack:top() return self.states[#self.states] end
  return stack
end

local function newInput()
  local input = { queue = {} }
  function input:wasPressed(btn) return self.queue[btn] or false end
  return input
end

local function optGame()
  return {
    data = {
      rulesets = {
        gen1_faithful = { name = "GEN 1" },
        modern_clean = { name = "MODERN" },
      },
      constants = {},
    },
    save = { options = {} },
    stack = newStack(),
    input = newInput(),
    modStatus = { available = {} },
  }
end

local function press(state, btn)
  state.game.input.queue = { [btn] = true }
  state:update(1 / 60)
  state.game.input.queue = {}
end

local function indexOf(rows, id)
  for i, r in ipairs(rows) do if r.id == id then return i end end
  return nil
end

local factory = run.loader.content.screens:get("OptionsMenu")
T.neq(factory, nil, "the OptionsMenu factory is registered")
T.neq(factory.new, nil, "the registered factory is the tabbed screen")

local scr = factory.new(optGame())
T.eq(#scr.tabs, 4, "four tabs by default (no OTH rows)")
T.eq(scr.tabs[1].id, "game", "first tab is game")
T.eq(scr.tabs[2].id, "gfx", "second tab is gfx")
T.eq(scr.tabs[3].id, "snd", "third tab is snd")
T.eq(scr.tabs[4].id, "mods", "last tab is mods")
T.eq(scr.tabIndex, 1, "opens on the game tab")
-- every tab's rows are alphabetical by label, not the engine's build order
T.eq(sortedByLabel(scr.tabs[1].rows), true, "game tab rows are alphabetical")
T.eq(sortedByLabel(scr.tabs[2].rows), true, "gfx tab rows are alphabetical")
T.eq(sortedByLabel(scr.tabs[3].rows), true, "snd tab rows are alphabetical")
local lastMods = scr.tabs[4].rows[#scr.tabs[4].rows]
T.eq(lastMods.id, "mods", "the mods tab ends in the MOD MANAGER row")
T.eq(lastMods.label, "MOD MANAGER", "the manager row carries its label")

-- a hook-provided mod row lands in the mods tab; a bogus tab appends OTH
run.loader.hooks:wrap("ui.options.rows", function(nextFn, game, rows)
  rows[#rows + 1] = { id = "extra_mod", label = "EXTRA MOD SETTING" }
  rows[#rows + 1] = { id = "custom_band", label = "CUSTOM BAND", tab = "bogus" }
  return nextFn(game, rows)
end, 0, "tabbed_options_test")
local scr2 = factory.new(optGame())
T.eq(#scr2.tabs, 5, "a declared-unknown tab appends the OTH tab")
T.eq(scr2.tabs[5].id, "other", "the appended tab is other")
local inMods, inOther
for _, r in ipairs(scr2.tabs[4].rows) do if r.id == "extra_mod" then inMods = true end end
for _, r in ipairs(scr2.tabs[5].rows) do if r.id == "custom_band" then inOther = true end end
T.eq(inMods == true, true, "a hook row without a tab lands in the mods tab")
T.eq(inOther == true, true, "a hook row with a bogus tab lands in the other tab")
run.loader.hooks:removeOwner("tabbed_options_test")

-- ------- navigation and stepping

local navGame = optGame()
local nav = factory.new(navGame)
navGame.stack:push(nav)
T.eq(nav.tabs[nav.tabIndex].id, "game", "starts on the game tab")

press(nav, "up")
T.eq(nav.mode, "tabs", "Up on the first row climbs onto the tab bar")
press(nav, "right")
T.eq(nav.tabs[nav.tabIndex].id, "gfx", "Right on the bar switches to the next tab")
press(nav, "left")
T.eq(nav.tabs[nav.tabIndex].id, "game", "Left on the bar switches back")
press(nav, "down")
T.eq(nav.mode, "list", "Down returns to the list")
T.eq(nav.index, 1, "Down lands the cursor on the first row")

-- A on a step row cycles its value and persists through writeOptions
local wrote = false
navGame.writeOptions = function() wrote = true end
nav.index = indexOf(nav.tabs[1].rows, "battleStyle")
press(nav, "a")
T.eq(navGame.save.options.battleStyle, "set",
  "A on a step row cycles the value (shift -> set)")
T.eq(wrote, true, "a changed value persists through writeOptions")

-- Left/Right still step a focused row's value (vanilla behavior kept)
press(nav, "left")
T.eq(navGame.save.options.battleStyle, "shift",
  "Left on a step row steps the value backward")

-- B exits and honours onCancel
local cancelled = false
nav.onCancel = function() cancelled = true end
press(nav, "b")
T.eq(cancelled, true, "B fires onCancel")
T.eq(#navGame.stack.states, 0, "B pops the screen")

-- tab entries carry their labels (the header draw depends on them)
T.eq(scr.tabs[1].label, "GAME", "tab entries carry their label for the header")
T.eq(scr.tabs[4].label, "MODS", "mods tab carries its label")

-- drawing every tab is safe under the headless love stub
for i = 1, #scr.tabs do
  scr.tabIndex = i
  scr:draw()
end
scr:draw()

-- Screens.push threads opts.onCancel through to the tabbed screen
local Screens = require("src.ui.Screens")
Screens.invalidate()
local pushGame = optGame()
pushGame.data.screens = { OptionsMenu = factory }
local pushed = Screens.push(pushGame, "OptionsMenu", { onCancel = function() end })
T.eq(pushed.mode, "list", "pushing OptionsMenu builds the tabbed screen")
T.eq(type(pushed.onCancel), "function", "onCancel threads through the push")

-- Regression: closing must pop EXACTLY the options screen and fire onCancel
-- once.  StateStack:pop calls the popped state's exit() lifecycle hook, so a
-- screen that pops itself from inside exit() recurses and empties the whole
-- stack -- the overworld vanishes and the frame renders a white box.  The
-- screen defines no exit() method; the close path is inlined in update.
Screens.invalidate()
local closeGame = optGame()
closeGame.data.screens = { OptionsMenu = factory }
closeGame.stack:push({ isOpaque = true, label = "overworld" })
local cancelCount = 0
local closeScreen = Screens.push(closeGame, "OptionsMenu",
  { onCancel = function() cancelCount = cancelCount + 1 end })
press(closeScreen, "b")
T.eq(cancelCount, 1, "closing fires onCancel exactly once")
T.eq(#closeGame.stack.states, 1, "closing pops exactly the options screen")
T.eq(closeGame.stack.states[1].label, "overworld", "the state beneath survives")
T.eq(type(closeScreen.exit), "nil", "the screen has no exit() lifecycle method")

-- START and CANCEL close the same way (B/START and A-on-CANCEL)
Screens.invalidate()
local startGame = optGame()
startGame.data.screens = { OptionsMenu = factory }
startGame.stack:push({ isOpaque = true, label = "overworld" })
local startCount = 0
local startScreen = Screens.push(startGame, "OptionsMenu",
  { onCancel = function() startCount = startCount + 1 end })
press(startScreen, "start")
T.eq(startCount, 1, "START closes with a single pop")
T.eq(#startGame.stack.states, 1, "START leaves the overworld on the stack")

Screens.invalidate()
local cancelGame = optGame()
cancelGame.data.screens = { OptionsMenu = factory }
cancelGame.stack:push({ isOpaque = true, label = "overworld" })
local cancelCount2 = 0
local cancelScreen = Screens.push(cancelGame, "OptionsMenu",
  { onCancel = function() cancelCount2 = cancelCount2 + 1 end })
-- move onto the CANCEL row (last row of the active tab + 1)
cancelScreen.index = #cancelScreen.tabs[cancelScreen.tabIndex].rows + 1
press(cancelScreen, "a")
T.eq(cancelCount2, 1, "A on CANCEL closes with a single pop")
T.eq(#cancelGame.stack.states, 1, "A on CANCEL leaves the overworld on the stack")

run.release()
T.finish("tabbed_options")
