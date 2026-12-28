-- A small stand-in for the game, enough to load the whole add-on and click through it. Frame methods are a
-- fixed list, so a misspelled one fails here rather than in game.
Game = { now = 1000, timers = {}, frames = {}, invited = {}, who = {}, chat = {}, sounds = 0, told = {},
         zone = "Orgrimmar", group = {}, mouseOver = false, guids = {}, whoToUi = false }

local NOOP = {}
for w in ([[SetSize SetPoint SetAllPoints ClearAllPoints SetHeight SetFrameStrata SetToplevel SetClampedToScreen
  SetMovable EnableMouse SetBackdrop SetBackdropColor SetBackdropBorderColor RegisterForDrag StartMoving
  StopMovingOrSizing SetTexCoord SetColorTexture SetGradient SetJustifyH SetWordWrap SetTextColor SetAlpha
  SetFromAlpha SetToAlpha SetDuration Play Stop SetHideIfUnscrollable SetElementExtent RegisterForClicks
  SetJustifyV SetMaxLetters SetMultiLine SetAutoFocus SetFontObject SetMotionScriptsWhileDisabled
  SetHitRectInsets SetClampRectInsets SetVertexColor]]):gmatch("%S+") do
  NOOP[w] = function() end
end
NOOP.SetAlpha, NOOP.SetHeight, NOOP.SetSize = nil, function() end, nil

local Methods = {}
local function New(parent, template)
  local f = { parent = parent, template = template, shown = true, enabled = true, scripts = {}, events = {}, text = "" }
  setmetatable(f, { __index = function(_, k)
    local m = Methods[k] or NOOP[k]
    if m == nil and type(k) == "string" and k:match("^[A-Z]") and k ~= "GetElementDataIndex" then
      error("frame has no method " .. k, 2)
    end
    return m
  end })
  Game.frames[#Game.frames + 1] = f
  return f
end
function Methods:CreateTexture() return New(self) end
function Methods:CreateFontString() return New(self) end
function Methods:CreateAnimationGroup() return New(self) end
function Methods:CreateAnimation() return New(self) end
function Methods:SetScript(e, fn) self.scripts[e] = fn end
function Methods:HookScript(e, fn)
  local old = self.scripts[e]
  self.scripts[e] = function(...) if old then old(...) end fn(...) end
end
function Methods:Fire(e, ...) if self.scripts[e] then self.scripts[e](self, ...) end end
function Methods:Click(mouse) if self.enabled then self:Fire("OnClick", mouse or "LeftButton") end end
function Methods:RegisterUnitEvent(e, unit) self.events[e] = unit end
function Methods:SetSize(w, h) self.width, self.height = w, h end
function Methods:GetWidth() return self.width or error("no width yet", 2) end
function Methods:RegisterEvent(e) self.events[e] = true end
function Methods:UnregisterEvent(e) self.events[e] = nil end
function Methods:IsEventRegistered(e) return self.events[e] or false end
function Methods:Show() local was = self.shown; self.shown = true; if not was then self:Fire("OnShow") end end
function Methods:Hide() local was = self.shown; self.shown = false; if was then self:Fire("OnHide") end end
function Methods:SetShown(v) if v then self:Show() else self:Hide() end end
function Methods:IsShown() return self.shown end
function Methods:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
function Methods:SetParent(p) self.parent = p end
function Methods:SetEnabled(v) self.enabled = v end
function Methods:IsEnabled() return self.enabled end
function Methods:GetParent() return self.parent end
function Methods:SetAlpha(a) self.alpha = a end
function Methods:SetDesaturated(v) self.gray = v end
function Methods:SetChecked(v) self.checked = v end
function Methods:GetChecked() return self.checked end
function Methods:Tick() self.checked = not self.checked; self:Click() end
function Methods:SetFocus() self.focus = true; self:Fire("OnEditFocusGained") end
function Methods:ClearFocus() self.focus = false; self:Fire("OnEditFocusLost") end
function Methods:HasFocus() return self.focus or false end
function Methods:GetText() return self.text end
function Methods:GetCursorPosition() return self.cursor or #self.text end
function Methods:Insert(t)
  local at = self:GetCursorPosition()
  self:SetText(self.text:sub(1, at) .. t .. self.text:sub(at + 1))
end
function Methods:GetRight() return 500 end
function Methods:GetTop() return 600 end
function Methods:GetLeft() return self.left or 100 end
function Methods:GetSize() return self.width, self.height end
function Methods:SetAttribute(k, v)
  assert(not Game.combat, "protected in combat")
  self.attributes = self.attributes or {}
  self.attributes[k] = v
end
function Methods:GetBottom() return Game.bottom or 400 end
function Methods:SetText(t)
  self.text = t
  self:Fire("OnTextChanged")
end
function Methods:SetTexture(t) self.texturePath = t end
function Methods:SetWidth(w) self.width = w end
function Methods:GetStringWidth() return #self.text * 6 end
function Methods:GetPoint() return "CENTER", nil, "CENTER", 10, 20 end
function Methods:IsMouseOver() return Game.mouseOver end
-- the scroll box: rows are made straight away, one per order
function Methods:SetDataProvider(items)
  self.rows = {}
  function items.added(i, data)
    local row = New(self)
    row.GetElementDataIndex = function() return i end
    self.view.init(row, data)
    self.rows[i] = row
  end
  for i, data in ipairs(items) do items.added(i, data) end
  if self.parent == ProfiteerServicesFrame.body then
    Game.rows = self.rows
  else
    Game.names = self.rows -- the settings' blacklist
  end
end
function Methods:ForEachFrame(fn) for _, r in ipairs(self.rows or {}) do fn(r, r.order) end end
function Methods:SetElementInitializer(_, fn) self.init = fn end

function CreateFrame(_, name, parent, template)
  local f = New(parent, template)
  if name then _G[name] = f end
  return f
end
UIParent = New()
FriendsFrame = New(); FriendsFrame:RegisterEvent("WHO_LIST_UPDATE")
CreateColor = function(...) return { ... } end
CreateDataProvider = function(t)
  local provider = {}
  for i, v in ipairs(t) do provider[i] = v end
  function provider:Insert(v) self[#self + 1] = v; self.added(#self, v) end
  function provider:ForEach(fn) for _, v in ipairs(self) do fn(v) end end
  return provider
end
CreateScrollBoxListLinearView = function() return New() end
ScrollUtil = { InitScrollBoxListWithScrollBar = function(box, _, view) box.view = view end }
ScrollBoxConstants = { RetainScrollPosition = true }
GameTooltip = { SetOwner = function() end, SetText = function(_, t) Game.tip = t end,
  AddLine = function(_, t) Game.tip = Game.tip .. "\n" .. t end, Show = function() end, Hide = function() end,
  SetHyperlink = function(_, l) Game.tip = l end }
GameTooltip_Hide = function() end
DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) Game.chat[#Game.chat + 1] = m end }
SlashCmdList = {}
Game.maps = { [1454] = "Orgrimmar", [1456] = "Thunder Bluff", [1458] = "Undercity", [1453] = "Stormwind City" }
Game.map, Game.instance = 1454, false -- Orgrimmar
InCombatLockdown = function() return Game.combat or false end
IsInInstance = function() return Game.instance end
C_Map = { GetBestMapForUnit = function() return Game.map end,
  GetMapInfo = function(id) return { name = Game.maps[id], parentMapID = id == 9001 and 1454 or id == 1411 and 1414 or 0 } end }
Settings = {
  RegisterCanvasLayoutCategory = function(frame, name) return { frame = frame, name = name } end,
  RegisterAddOnCategory = function(category) Game.category = category end,
}
unpack = unpack
wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
-- the clock starts at noon today and moves with Game.Wait
local noon = os.date("*t"); noon.hour, noon.min, noon.sec = 12, 0, 0
local START = os.time(noon) - 1000
Game.days = 0
time = function(t) if t then return os.time(t) end return START + math.floor(Game.now) + Game.days * 86400 end
date = os.date
GetMoneyString = function(copper)
  assert(type(copper) == "number", "GetMoneyString needs a number")
  return ("%dg%ds%dc"):format(copper / 10000, copper % 10000 / 100, copper % 100)
end
BreakUpLargeNumbers = tostring
-- trades: Game.trade = { "Bram", "Oak", "guid", money, enchant, item, mine }
ERR_TRADE_COMPLETE = "Trade complete."
GetTargetTradeMoney = function() return Game.trade and Game.trade.money or 0 end
GetPlayerTradeMoney = function() return Game.trade and Game.trade.mine or 0 end
GetTradeTargetItemInfo = function(i)
  if i == 7 and Game.trade.enchant then return "Robe", 1, 1, 2, true, Game.trade.enchant, 1 end
end
GetTradePlayerItemInfo = function(i)
  if i == 1 and Game.trade.item then return "Thing", 1, 1, 2, nil, false, false, Game.trade.item end
end
Enum = { TooltipDataType = { Unit = 2 } }
TooltipDataProcessor = { AddTooltipPostCall = function(_, fn) Game.unitTooltip = fn end }
GetTime = function() return Game.now end
C_Timer = {
  After = function(s, fn) Game.timers[#Game.timers + 1] = { at = Game.now + s, fn = fn } end,
  NewTicker = function(s, fn) Game.ticker = fn end,
}
-- one drawn frame
function Game.Frame()
  local list = {}
  for _, f in ipairs(Game.frames) do if f.scripts.OnUpdate and f:IsVisible() then list[#list + 1] = f end end
  for _, f in ipairs(list) do f:Fire("OnUpdate", 0.01) end
end
function Game.Wait(seconds)
  for _ = 1, seconds do
    Game.now = Game.now + 1
    local due = {}
    for i = #Game.timers, 1, -1 do
      if Game.timers[i].at <= Game.now then table.insert(due, 1, table.remove(Game.timers, i)) end
    end
    for _, t in ipairs(due) do t.fn() end
    if Game.ticker then Game.ticker() end
    Game.Frame()
  end
end
function Game.Event(event, ...)
  local list = {}
  for _, f in ipairs(Game.frames) do if f.events[event] then list[#list + 1] = f end end
  for _, f in ipairs(list) do
    if f == FriendsFrame then Game.friendsOpened = true end
    f:Fire("OnEvent", event, ...)
  end
end
PlaySound = function(kit)
  Game.sounds, Game.lastSound = Game.sounds + 1, kit
  return true, Game.sounds
end
StopSound = function(handle) Game.stopped = handle end
MenuResponse = { Open = 1, Refresh = 2, Close = 3, CloseAll = 4 }
GetRealZoneText = function() return Game.zone end
GetPlayerInfoByGUID = function(guid) if Game.guids[guid] then return "x", Game.guids[guid] end end
RAID_CLASS_COLORS = { WARRIOR = { colorStr = "ffc69b6d" } }
local units = { player = { "Test", "Er", "guid-me" } }
local function Unit(u) if u == "NPC" then return Game.trade end return units[u] or Game.group[tonumber(u:match("%d+") or 0)] end
UnitFullName = function(u) local x = Unit(u); if x then return x[1], x[2] end end
UnitGUID = function(u) local x = Unit(u); return x and x[3] end
UnitExists = function(u) return Unit(u) ~= nil end
IsInGroup = function() return #Game.group > 0 end
IsInRaid = function() return false end
C_PartyInfo = { InviteUnit = function(n) Game.invited[#Game.invited + 1] = n end,
  CanInvite = function() return not Game.notLeader end }
hooksecurefunc = function(a, b, c)
  local t, k, fn = a, b, c
  if type(a) == "string" then t, k, fn = _G, a, b end
  local old = t[k]
  t[k] = function(...) local r = old(...); fn(...); return r end
end
Game.class, Game.level, Game.spells = "WARRIOR", 60, {}
UnitClass = function() return "x", Game.class end
UnitLevel = function() return Game.level end
UnitFactionGroup = function() return "Horde", "Horde" end
C_SpellBook = { IsSpellKnown = function(id) return Game.spells[id] or false end }
C_Spell = { GetSpellTexture = function(id) return "spell" .. id end,
  GetSpellName = function(id) return Game.spellNames and Game.spellNames[id] end }
Game.posts, Game.channels = {}, { 1, "General - Orgrimmar", false, 2, "Trade - City", false }
GetChannelList = function() return unpack(Game.channels) end
C_ChatInfo = {
  SendChatMessage = function(text, kind, _, target) Game.posts[#Game.posts + 1] = { text, kind, target } end,
  InChatMessagingLockdown = function() return Game.lockdown or false end,
  GetChannelInfoFromIdentifier = function() end,
}
ChatFrameUtil = { InsertLink = function() return false end, SendTell = function(n) Game.told[#Game.told + 1] = n end }
-- the menu last opened: Game.menu["Whisper"] is that entry
MenuUtil = { CreateContextMenu = function(owner, generator)
  Game.menu = {}
  generator(owner, {
    CreateTitle = function(_, t) Game.menu.title = t end,
    CreateDivider = function() end,
    CreateRadio = function(_, t, isOn, fn) Game.menu[t] = { isOn = isOn, pick = fn } end,
    CreateButton = function(_, t, fn)
      local entry = { pick = fn, enabled = true, SetEnabled = function(e, v) e.enabled = v end }
      Game.menu[t] = entry
      return entry
    end,
  })
end }
Game.guild, Game.friends, Game.bnet = {}, {}, {}
WHO_TAG_EXACT = "x-"
C_NameUtil = { ReplaceSurnameSeparatorWithLinkSeparator = function(n) return (n:gsub(" ", "-")) end }
IsInGuild = function() return #Game.guild > 0 end
GetNumGuildMembers = function() return #Game.guild, #Game.guild end
GetGuildRosterInfo = function(i)
  local m = Game.guild[i]
  return m.name, "Member", 1, 60, "Mage", m.zone, "", "", m.online, 0, "MAGE", 0, 0, false, false, 0, m.guid
end
C_GuildInfo = { GuildRoster = function() error("Forever blocks this for add-ons") end }
C_BattleNet = { GetGameAccountInfoByGUID = function(guid) return Game.bnet[guid] end }
C_FriendList = {
  GetNumFriends = function() return #Game.friends end,
  GetFriendInfoByIndex = function(i) return Game.friends[i] end,
  SendWho = function(q) Game.whoQuery = q end, SetWhoToUi = function(v) Game.whoToUi = v end,
  GetNumWhoResults = function() return #Game.who end, GetWhoInfo = function(i) return Game.who[i] end,
}
-- the character: Tailoring (read) and Blacksmithing (not read yet)
GetProfessions = function() return 1, 2 end
GetProfessionInfo = function(i)
  if i == 1 then return "Tailoring", nil, Game.tailoring or 300, 300, 0, 0, 197 end
  return "Blacksmithing", nil, 300, 300, 0, 0, 164
end
Game.link = "|cffffd000|Htrade:Player-1-0A:2018:164|h[Blacksmithing]|h|r"
C_TradeSkillUI = {
  GetTradeSkillListLink = function() return Game.link end,
  GetBaseProfessionInfo = function() return { professionName = "Blacksmithing", professionID = 164 } end,
  GetAllRecipeIDs = function() return { 16623 } end,
  GetRecipeInfo = function() return { learned = true, name = "Thorium Shield Spike", icon = 7 } end,
  GetRecipeSchematic = function() return { outputItemID = 12645 } end,
}
ProfiteerServicesDB = { tutorial = true }
ProfiteerServicesCharDB = { recipes = { tailoring = { scanned = 1, count = 1,
  recipes = { [18405] = { name = "Runecloth Bag", item = 14046, icon = 5 } } } } }
