-- Tabbed Options
--
-- Redesigns the OPTIONS menu with a header tab bar -- GAME / GFX / SND /
-- MODS -- grouping the engine's flat option list into categories.  Rows
-- contributed by other mods through the ui.options.rows hook land in the
-- MODS tab, and every tab's rows are sorted alphabetically by label, so the
-- order never depends on the engine's build order or a mod's load order.  A
-- fixed MOD MANAGER row opens the mod manager from the end of the MODS tab.
-- A row may declare an optional `tab` field
-- ("game" | "gfx" | "snd" | "mods" | "other") to route itself explicitly;
-- an unrecognised value drops the row into the auto-appended OTH tab.
--
-- The screen is a registry override: screens:register("OptionsMenu", ...)
-- wins over the builtin and degrades to it if construction throws.  The
-- vanilla row list is harvested by constructing the builtin screen, whose
-- `new` builds the engine rows and runs the ui.options.rows hook, so the
-- engine rows and every mod's additions stay in step with the engine
-- forever -- no copied row tables to drift.  Value stepping and the
-- platform filters (GBC FX / ORIENTATION / TOUCH PAD / PIKACHU VOL) come
-- along unchanged.
--
-- Input: Up/Down move the cursor (Up on the first row climbs onto the tab
-- bar, whose active tab then blinks), Left/Right on the bar switch tabs,
-- Down or A returns to the list, A steps/activates a row exactly as
-- before, B or START exits.

local Logger = require("src.core.Logger")
local Strings = require("src.core.Strings")
local Font = require("src.render.Font")
local Theme = require("src.ui.Theme")
local PaletteFX = require("src.render.PaletteFX")
local OptionRows = require("src.ui.OptionRows")

local TabbedOptions = {}
TabbedOptions.__index = TabbedOptions
TabbedOptions.isOpaque = true

-- which engine row belongs to which tab; anything not listed is a mod row
local ENGINE_TAB = {
  textSpeed = "game", animations = "game", battleStyle = "game",
  battleLayout = "game", battleFit = "game", battleBg = "game",
  ruleset = "game", speed = "game", controls = "game", touchControls = "game",
  performance = "gfx", colors = "gfx", tilt = "gfx", gbcfx = "gfx",
  zoom = "gfx", voidFill = "gfx", videoMode = "gfx", orientation = "gfx",
  faithfulRes = "gfx", fpsCap = "gfx", uiLayout = "gfx",
  musicVol = "snd", sfxVol = "snd", pikaVol = "snd", musicFilter = "snd",
}
-- mod render pipelines are display modes; their option rows ride the
-- vanilla list under "pipeline:"-prefixed ids (src/render/Pipelines.lua)
local PIPELINE_PREFIX = "pipeline:"

local TAB_IDS = { game = true, gfx = true, snd = true, mods = true, other = true }

-- tab definitions; `short` is used when the bar has five entries so it
-- still fits the 160px canvas
local TAB_DEFS = {
  { id = "game", label = "GAME" },
  { id = "gfx", label = "GFX" },
  { id = "snd", label = "SND" },
  { id = "mods", label = "MODS", short = "MOD" },
  { id = "other", label = "OTH" },
}

-- Layout: the tab bar owns tile row 0; the option boxes are the vanilla
-- OptionRows geometry (four 20x4 boxes, label one tile down, value two)
-- shifted down one tile, with CANCEL fixed on the bottom row.
local BOX_TOP = 1    -- first option box starts at tile row 1
local CANCEL_Y = 17 * 8

local lastTab -- session memory across opens

local function byLabel(a, b)
  local al = tostring((a and a.label) or (a and a.id) or ""):lower()
  local bl = tostring((b and b.label) or (b and b.id) or ""):lower()
  if al == bl then
    return tostring((a and a.id) or "") < tostring((b and b.id) or "")
  end
  return al < bl
end

-- pure classification of the hooked row list into per-tab buckets.  The
-- engine's own MODS row (which opens the manager) is dropped here; the
-- screen renders its own MOD MANAGER row at the end of the MODS tab.  Every
-- tab's rows are sorted alphabetically by label, so the order never depends
-- on the engine's build order or the hooks' append order.
function TabbedOptions.bucket(rows)
  local buckets = { game = {}, gfx = {}, snd = {}, mods = {}, other = {} }
  for _, row in ipairs(rows or {}) do
    if type(row) == "table" and row.id ~= "mods" then
      local tab
      if type(row.tab) == "string" then
        tab = TAB_IDS[row.tab] and row.tab or "other"
      elseif ENGINE_TAB[row.id] then
        tab = ENGINE_TAB[row.id]
      elseif type(row.id) == "string"
          and row.id:sub(1, #PIPELINE_PREFIX) == PIPELINE_PREFIX then
        tab = "gfx"
      end
      buckets[tab or "mods"][#buckets[tab or "mods"] + 1] = row
    end
  end
  for _, list in pairs(buckets) do
    table.sort(list, byLabel)
  end
  return buckets
end

-- the MODS tab's fixed tail: a row that opens the full mod manager
local function managerRow()
  return {
    id = "mods",
    label = Strings("MOD MANAGER"),
    value = function(g)
      local status = g and g.modStatus or {}
      return Strings("%d INSTALLED", #(status.available or {}))
    end,
    activate = function(g)
      require("src.ui.Screens").push(g, "ManagerState")
    end,
  }
end

-- harvest the vanilla + hooked rows by constructing the builtin screen (its
-- new builds the engine rows and runs the ui.options.rows hook)
local vanilla
local function fetchRows(game)
  vanilla = vanilla or require("src.ui.OptionsMenu")
  return vanilla.new(game, {}).rows
end

function TabbedOptions.new(game, opts)
  opts = opts or {}
  local self = setmetatable({
    game = game,
    onCancel = opts.onCancel,
    mode = "list", -- "list" | "tabs"
    index = 1,
    scroll = 0,
    blinkT = 0,
    tabs = {},
    tabIndex = 1,
  }, TabbedOptions)
  self:rebuild()
  return self
end

function TabbedOptions:rebuild()
  local ok, rows = pcall(fetchRows, self.game)
  if not ok then
    Logger.error("tabbed_options: harvesting the vanilla rows failed: %s",
                 tostring(rows))
    rows = {}
  end
  local buckets = TabbedOptions.bucket(rows)
  buckets.mods[#buckets.mods + 1] = managerRow()
  self.tabs = {}
  for _, def in ipairs(TAB_DEFS) do
    if def.id ~= "other" or #buckets[def.id] > 0 then
      self.tabs[#self.tabs + 1] = { id = def.id, label = def.label,
                                    short = def.short, rows = buckets[def.id] }
    end
  end
  self.tabIndex = 1
  self.index = 1
  self.scroll = 0
  if lastTab then
    for i, t in ipairs(self.tabs) do
      if t.id == lastTab then self.tabIndex = i break end
    end
  end
end

function TabbedOptions:switchTab(dir)
  if #self.tabs <= 1 then return end
  self.tabIndex = ((self.tabIndex - 1 + dir) % #self.tabs) + 1
  lastTab = self.tabs[self.tabIndex].id
  self.index = 1
  self.scroll = 0
end

function TabbedOptions:exitSound()
  if self.game.data then
    require("src.core.Sound").play(self.game.data, "Press_AB")
  end
end

-- NOTE: no `exit` method on purpose.  StateStack:pop calls the popped
-- state's `exit()` as a lifecycle hook, so a screen that pops itself from
-- inside `exit()` recurses and empties the stack (white screen).  The
-- close path is inlined in update exactly like the builtin menu.

function TabbedOptions:blinkOn()
  if self.mode ~= "tabs" then return true end
  return (self.blinkT % 0.4) < 0.2
end

local function clampScroll(index, scroll, total, bottomRow)
  return OptionRows.clampScroll(index, scroll, total, bottomRow)
end

function TabbedOptions:update(dt)
  self.blinkT = self.blinkT + (dt or 0)
  local input = self.game.input
  local tab = self.tabs[self.tabIndex]
  local rows = tab.rows
  local cancelRow = #rows + 1

  if self.mode == "tabs" then
    if input:wasPressed("left") then
      self:switchTab(-1)
    elseif input:wasPressed("right") then
      self:switchTab(1)
    elseif input:wasPressed("down") or input:wasPressed("a") then
      self.mode = "list"
      self.index = 1
      self.scroll = 0
    elseif input:wasPressed("up") then
      self.mode = "list"
      self.index = cancelRow
      self.scroll = clampScroll(cancelRow, 0, #rows, cancelRow)
    elseif input:wasPressed("b") or input:wasPressed("start") then
      self:exitSound()
      self.game.stack:pop()
      if self.onCancel then self.onCancel() end
    end
    return
  end

  local changed = false
  if input:wasPressed("up") then
    if self.index <= 1 then
      self.mode = "tabs"
    else
      self.index = self.index - 1
    end
  elseif input:wasPressed("down") then
    self.index = self.index < cancelRow and self.index + 1 or 1
  elseif input:wasPressed("left") or input:wasPressed("right")
      or input:wasPressed("a") then
    local dir = input:wasPressed("left") and -1 or 1
    local row = rows[self.index]
    if row and row.activate then
      if input:wasPressed("a") then row.activate(self.game) end
    elseif row and row.step then
      changed = row.step(self.game, dir) and true or false
    elseif input:wasPressed("a") then -- CANCEL
      self:exitSound()
      self.game.stack:pop()
      if self.onCancel then self.onCancel() end
    end
  elseif input:wasPressed("b") or input:wasPressed("start") then
    self:exitSound()
    self.game.stack:pop()
    if self.onCancel then self.onCancel() end
  end
  if changed and self.game.writeOptions then self.game:writeOptions() end
  self.scroll = clampScroll(self.index, self.scroll or 0, #rows, cancelRow)
end

-- -------- drawing

-- The active tab gets an outline frame (like the option boxes' border) so
-- the selected tab reads as a selection, not a filled bar; it blinks while
-- the tab bar is focused, steady otherwise.  `compact` labels keep five tabs
-- on the 160px line.
function TabbedOptions:drawHeader()
  local compact = #self.tabs > 4
  local labels, widths, total = {}, {}, 0
  for _, t in ipairs(self.tabs) do
    local label = compact and (t.short or t.label) or t.label
    local w = Font.width(label)
    labels[#labels + 1] = label
    widths[#widths + 1] = w
    total = total + w
  end
  local gap = 4
  local x = math.max(1, math.floor((160 - (total + gap * (#self.tabs - 1))) / 2))
  for i, t in ipairs(self.tabs) do
    local label = labels[i]
    if i == self.tabIndex and self:blinkOn() then
      love.graphics.setColor(0, 0, 0, 1)
      love.graphics.rectangle("line", x - 1, 1, widths[i] + 2, 6)
    end
    love.graphics.setColor(0, 0, 0, 1)
    Font.draw(label, x, 0)
    x = x + widths[i] + gap
  end
end

-- The vanilla OptionRows viewport -- four 20x4 boxes, label one tile below
-- the top, value one more -- shifted down one tile so the tab bar owns row
-- 0.  CANCEL sits on the bottom row with the cursor, exactly like the
-- builtin menu.
function TabbedOptions:drawBoxes()
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.rectangle("fill", 0, 0, 160, 144)
  local tab = self.tabs[self.tabIndex]
  local rows = tab.rows
  local scroll = self.scroll or 0
  for slot = 1, OptionRows.VISIBLE do
    local i = scroll + slot
    local row = rows[i]
    if not row then break end
    Font.drawBox(0, BOX_TOP + (slot - 1) * 4, 20, 4)
    love.graphics.setColor(0, 0, 0, 1)
    Font.draw(row.label, 16, (BOX_TOP + (slot - 1) * 4 + 1) * 8)
    Font.draw(row.value and row.value(self.game) or "", 24,
              (BOX_TOP + (slot - 1) * 4 + 2) * 8)
    if i == self.index then
      Font.drawCode(Theme.cursor, 8, (BOX_TOP + (slot - 1) * 4 + 1) * 8)
    end
  end
  if scroll + OptionRows.VISIBLE < #rows then
    Font.drawCode(Theme.moreArrow, 144, 136)
  end
  love.graphics.setColor(0, 0, 0, 1)
  Font.draw(Strings("CANCEL"), 16, CANCEL_Y)
  if self.index == #rows + 1 then
    Font.drawCode(Theme.cursor, 8, CANCEL_Y)
  end
  love.graphics.setColor(1, 1, 1, 1)
end

function TabbedOptions:draw()
  self:drawBoxes()
  self:drawHeader()
end

-- Same as the builtin: own MEWMON so opening OPTION over the overworld or
-- the title screen does not inherit a LOGO zone band.
function TabbedOptions:sgbPalettes(game)
  return PaletteFX.wholeNamed(game.data, "MEWMON")
end

return function(mod)
  mod.content.screens:register("OptionsMenu", { new = function(game, opts)
    return TabbedOptions.new(game, opts)
  end })

  -- pure surfaces for the headless test and other mods
  mod.exports.bucket = TabbedOptions.bucket
  mod.exports.byLabel = byLabel
  mod.exports.ENGINE_TAB = ENGINE_TAB
end
