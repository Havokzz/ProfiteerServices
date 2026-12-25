-- Profiteer Services: your professions and what you can make.
--
-- Professions come from the game at any time. Recipes only while a profession window is open (a
-- Forever client limit), so each profession is read when you open it and saved per character:
--   ProfiteerServicesCharDB.recipes[key] = { scanned = time(), recipes = { [recipeID] = { name, item, icon } },
--     link = the clickable [Enchanting] link others can open, for the advert; false if it can't be linked }
-- Enchants are kept (unlike Profiteer's crafting tab): they're the most common order. They make no
-- item, so their links in chat are matched by recipe ID.
-- Adapted from Profiteer's Recipes.lua (Auctionator_VendorSniper).

local _, ns = ...

local Book = {}
ns.Book = Book

local C = C_TradeSkillUI

local function IsSecret(v)
  return issecretvalue and issecretvalue(v) or false
end

local function Pack(...)
  return { n = select("#", ...), ... }
end

-- Calls a game function; nothing comes back if it errors or gives a secret value.
local function Safe(fn, ...)
  if type(fn) ~= "function" then return nil end
  local res = Pack(pcall(fn, ...))
  if not res[1] then return nil end
  for i = 2, res.n do
    if IsSecret(res[i]) then return nil end
  end
  return unpack(res, 2, res.n)
end

local function Saved()
  ProfiteerServicesCharDB = ProfiteerServicesCharDB or {}
  ProfiteerServicesCharDB.recipes = ProfiteerServicesCharDB.recipes or {}
  return ProfiteerServicesCharDB.recipes
end

---------------------------------------------------------------------------
-- Indexes the matcher looks things up in
---------------------------------------------------------------------------
local byItem, bySpell, byName, lists = {}, {}, {}, {}

function Book.Rebuild()
  wipe(byItem); wipe(bySpell); wipe(byName); wipe(lists)
  for key, data in pairs(Saved()) do
    if ns.PROF_BY_KEY[key] then
      local list = {}
      for id, r in pairs(data.recipes or {}) do
        local slot, effect = ns.Match.ParseEnchant(r.name)
        local e = { id = id, name = r.name, item = r.item, icon = r.icon, prof = key,
                    enchant = effect and true or nil, slot = slot, effect = effect }
        list[#list + 1] = e
        bySpell[id] = e
        if e.item then byItem[e.item] = e end
        if e.name then byName[e.name:lower()] = e end
      end
      table.sort(list, function(a, b) return (a.name or "") < (b.name or "") end)
      lists[key] = list
    end
  end
end

---------------------------------------------------------------------------
-- Your professions
---------------------------------------------------------------------------
local mine, mineTime = {}, -1e9

local function ProfOf(name, skillLine)
  return (skillLine and ns.PROF_BY_SKILL[skillLine]) or (type(name) == "string" and ns.PROF_BY_NAME[name:lower()])
end

local function ReadGameProfessions()
  local found, any = {}, false
  -- primary professions (Forever leaves the secondary places empty)
  local list = Pack(Safe(GetProfessions))
  for i = 1, list.n do
    local index = list[i]
    if index then
      local name, _, rank, maxRank, _, _, skillLine = Safe(GetProfessionInfo, index)
      local p = ProfOf(name, skillLine)
      if p then
        found[p.key] = { rank = rank, max = maxRank }
        any = true
      end
    end
  end
  -- the skills list, which has Cooking
  local S = C_SkillInfo
  if type(S) == "table" and type(S.GetNumSkillLines) == "function" and type(S.GetSkillLineInfo) == "function" then
    for i = 1, tonumber(Safe(S.GetNumSkillLines)) or 0 do
      local row = Safe(S.GetSkillLineInfo, i)
      if type(row) == "table" and not row.isHeader and (tonumber(row.rank) or 0) > 0 then
        local p = ProfOf(row.name, row.skillID)
        if p then
          found[p.key] = found[p.key] or { rank = row.rank, max = row.maxRank }
          any = true
        end
      end
    end
  elseif type(GetNumSkillLines) == "function" and type(GetSkillLineInfo) == "function" then
    for i = 1, tonumber(Safe(GetNumSkillLines)) or 0 do
      local name, isHeader, _, rank, _, _, maxRank = Safe(GetSkillLineInfo, i)
      if not isHeader and (tonumber(rank) or 0) > 0 then
        local p = ProfOf(name)
        if p then
          found[p.key] = found[p.key] or { rank = rank, max = maxRank }
          any = true
        end
      end
    end
  end
  return found, any
end

-- [key] = { rank, max } for each profession this character has.
function Book.Mine(force)
  if not force and GetTime() - mineTime < 2 then return mine end
  mineTime = GetTime()
  local found = ReadGameProfessions()
  wipe(mine)
  for key, v in pairs(found) do mine[key] = v end
  -- one whose window you've opened counts, in case the game's lists come back empty
  for key in pairs(Saved()) do
    if ns.PROF_BY_KEY[key] and not mine[key] then mine[key] = {} end
  end
  return mine
end

function Book.Rank(key)
  local p = Book.Mine()[key]
  return p and tonumber(p.rank) or nil
end
function Book.Has(key) return Book.Mine()[key] ~= nil end
-- The profession's chat link; nil until its window has been opened, false if the game has none for it.
function Book.Link(key)
  local d = Saved()[key]
  return d and d.link
end
function Book.Scanned(key) local d = Saved()[key]; return d and d.scanned and true or false end
function Book.Count(key) local l = lists[key]; return l and #l or 0 end

-- A profession saved here that the game no longer lists is forgotten, but only when the game lists
-- at least one profession, and never a secondary one (see Data.lua).
local function ForgetDropped()
  local found, any = ReadGameProfessions()
  if not any then return end
  local saved, gone = Saved(), {}
  for key in pairs(saved) do
    if not found[key] and not ns.SECONDARY[key] then
      saved[key] = nil
      gone[#gone + 1] = ns.PROF_BY_KEY[key] and ns.PROF_BY_KEY[key].name or key
    end
  end
  if #gone > 0 then
    table.sort(gone)
    Book.Rebuild()
    mineTime = -1e9
    ns.Print(("forgot %s: this character no longer has %s."):format(table.concat(gone, ", "),
      #gone == 1 and "it" or "them"))
  end
end

---------------------------------------------------------------------------
-- Reading a profession window
---------------------------------------------------------------------------
-- A window showing someone else's recipes (a linked profession, a guild member's, an NPC's) isn't ours.
local function IsOwnWindow()
  return not (Safe(C.IsTradeSkillLinked) or Safe(C.IsTradeSkillGuild) or Safe(C.IsNPCCrafting))
end

local function Capture()
  if not (C and C.GetAllRecipeIDs and C.GetBaseProfessionInfo and C.GetRecipeInfo) or not IsOwnWindow() then return end
  if C.IsTradeSkillReady and not Safe(C.IsTradeSkillReady) then return end
  local base = Safe(C.GetBaseProfessionInfo)
  local p = type(base) == "table" and ProfOf(base.professionName, base.professionID)
  if not p then return end
  local ids = Safe(C.GetAllRecipeIDs)
  if type(ids) ~= "table" or #ids == 0 then return end

  local recipes, count = {}, 0
  for _, id in ipairs(ids) do
    local info = Safe(C.GetRecipeInfo, id)
    if type(info) == "table" and info.learned and type(info.name) == "string" and not info.isDummyRecipe
      and not info.isGatheringRecipe and not info.isRecraft then
      local schematic = C.GetRecipeSchematic and Safe(C.GetRecipeSchematic, id, false)
      local item = type(schematic) == "table" and schematic.outputItemID or nil
      recipes[id] = { name = info.name, item = item, icon = info.icon }
      count = count + 1
    end
  end
  if count == 0 then return end -- the list isn't loaded yet; keep what was saved

  local saved = Saved()
  local before = saved[p.key] and saved[p.key].count or 0
  local link = Safe(C.GetTradeSkillListLink)
  if type(link) ~= "string" or link == "" then link = false end
  local oldLink = saved[p.key] and saved[p.key].link
  saved[p.key] = { scanned = time(), count = count, recipes = recipes, link = link }
  if link and oldLink and link ~= oldLink then ns.Advert.ReplaceLink(oldLink, link) end
  Book.Rebuild()
  mineTime = -1e9
  if count ~= before then
    ns.Print(("read your %s: %d recipe%s."):format(p.name, count, count == 1 and "" or "s"))
  end
  ns.Orders.Recheck()
  ns.Options.Refresh()
end

-- The list updates several times while the window opens, so read once it settles.
local pending = false
local function CaptureSoon()
  if pending then return end
  pending = true
  C_Timer.After(1, function()
    pending = false
    local ok, err = pcall(Capture)
    if not ok then ns.Debug("reading recipes failed: " .. tostring(err)) end
  end)
end

---------------------------------------------------------------------------
-- Mages: the portals and water you can offer. Known at any time, from the spellbook.
---------------------------------------------------------------------------
local mage, mageTime

local function Knows(spell)
  if C_SpellBook and Safe(C_SpellBook.IsSpellKnown, spell) then return true end
  return Safe(IsPlayerSpell, spell) and true or false
end

-- { level, faction, known = { [city name] = true }, water }, or nil when you aren't a mage.
function Book.Mage()
  if mageTime and GetTime() - mageTime < 2 then return mage end
  mageTime, mage = GetTime(), nil
  local _, class = Safe(UnitClass, "player")
  if class ~= "MAGE" then return nil end
  local faction = Safe(UnitFactionGroup, "player")
  mage = { level = tonumber(Safe(UnitLevel, "player")) or 0, faction = faction, known = {},
           water = Knows(ns.WATER_SPELL) }
  for _, city in ipairs(ns.CITIES[faction] or {}) do
    if Knows(city.spell) then mage.known[city.name] = true end
  end
  return mage
end

-- The professions whose window hasn't been opened yet.
function Book.Unread()
  local list = {}
  for _, p in ipairs(ns.PROFS) do
    if Book.Has(p.key) and not Book.Scanned(p.key) then list[#list + 1] = p.name end
  end
  return list
end

-- "Tailoring", "Cooking", "portals", "water": what's being watched for.
function Book.Services()
  local list = {}
  for _, p in ipairs(ns.PROFS) do
    if Book.Has(p.key) then list[#list + 1] = p.name end
  end
  local m = Book.Mage()
  if m and (next(m.known) or m.level >= 40) then list[#list + 1] = "portals" end
  if m and m.water then list[#list + 1] = "water" end
  return list
end

---------------------------------------------------------------------------
-- What the matcher gets
---------------------------------------------------------------------------
Book.forMatch = {
  has = Book.Has,
  rank = Book.Rank,
  scanned = Book.Scanned,
  byItem = function(id) return byItem[id] end,
  bySpell = function(id) return bySpell[id] end,
  byName = function(name) return byName[name] end,
  list = function(key) return lists[key] end,
  mage = Book.Mage,
}

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "SKILL_LINES_CHANGED", "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE",
                     "TRADE_SKILL_DATA_SOURCE_CHANGED", "NEW_RECIPE_LEARNED", "SPELLS_CHANGED",
                     "PLAYER_LEVEL_UP" }) do
  pcall(ev.RegisterEvent, ev, e)
end

local forgetPending, spellsPending = false, false
ev:SetScript("OnEvent", function(_, event)
  if event == "PLAYER_LOGIN" or event == "SKILL_LINES_CHANGED" then
    if event == "PLAYER_LOGIN" then Book.Rebuild() end
    mineTime = -1e9
    if not forgetPending then
      forgetPending = true
      C_Timer.After(2, function()
        forgetPending = false
        pcall(ForgetDropped)
      end)
    end
  elseif event == "SPELLS_CHANGED" or event == "PLAYER_LEVEL_UP" then
    if spellsPending then return end
    spellsPending = true
    C_Timer.After(1, function() -- comes in bursts, and the new level isn't readable straight away
      spellsPending, mageTime = false, nil
      if Book.Mage() then ns.Orders.Recheck() end
    end)
  else
    CaptureSoon()
  end
end)
