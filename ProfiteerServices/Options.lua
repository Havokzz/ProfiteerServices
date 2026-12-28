-- Profiteer Services: the settings. They're in the game's Options under AddOns, and in a panel beside the orders
-- window opened with its Settings button. It's one page of controls that goes to whichever of the two is opened.

local _, ns = ...

local Options = {}
ns.Options = Options
local UI, T = ns.UI, ns.Theme

local WIDTH, HEIGHT = 300, 476
local PAD = 12

local page, panel, canvas
local advert, counter, soundButton, blackBox, blackEmpty
local channelButtons, linkButtons, checks = {}, {}, {}

---------------------------------------------------------------------------
-- Advert
---------------------------------------------------------------------------
local function UpdateCounter()
  local length = ns.Advert.Length(advert:GetText())
  counter:SetText(length .. " / " .. ns.Advert.LIMIT)
  counter:SetTextColor(unpack(length > ns.Advert.LIMIT and T.away or T.muted))
end

-- Shift-clicked items and recipes go in the box while you're typing in it.
local function InsertLink(link)
  if type(link) == "string" and advert and advert:IsVisible() and advert:HasFocus() then advert:Insert(link) end
end

-- One button per profession that puts its clickable [Enchanting] link in the advert, where the cursor is.
local function AddLink(key)
  local link = ns.Book.Link(key)
  if not link then return end
  local at = advert:GetCursorPosition()
  if at > 0 and not advert:GetText():sub(at, at):find("%s") then link = " " .. link end
  advert:SetFocus()
  advert:Insert(link)
end

local function LinkTooltip(button)
  local name = ns.PROF_BY_KEY[button.key].name
  GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
  if ns.Book.Link(button.key) then
    GameTooltip:SetText("Add your " .. name .. " link", 1, 1, 1)
    GameTooltip:AddLine("People can click it to see what you can make.", nil, nil, nil, true)
  else
    GameTooltip:SetText("Open your " .. name .. " window once", 1, 1, 1)
    GameTooltip:AddLine("The game only gives out its link while the window is open.", nil, nil, nil, true)
  end
  GameTooltip:Show()
end

local LINKS_LEFT = 38
local function RefreshLinks()
  local keys = {}
  for _, p in ipairs(ns.PROFS) do
    if ns.Book.Has(p.key) and ns.Book.Link(p.key) ~= false then keys[#keys + 1] = p.key end
  end
  local room = WIDTH - PAD * 2 - LINKS_LEFT
  local width = math.min(100, (room - 4 * (#keys - 1)) / math.max(1, #keys))
  for i = 1, math.max(#keys, #linkButtons) do
    local button = linkButtons[i]
    if not button then
      button = UI.Button(page, width, 20)
      button:SetMotionScriptsWhileDisabled(true)
      button:SetScript("OnClick", function(self) AddLink(self.key) end)
      button:HookScript("OnEnter", LinkTooltip)
      button:HookScript("OnLeave", GameTooltip_Hide)
      linkButtons[i] = button
    end
    button.key = keys[i]
    button:SetShown(keys[i] ~= nil)
    if keys[i] then
      button:SetSize(width, 20)
      button:ClearAllPoints()
      button:SetPoint("TOPLEFT", linkButtons.label, "TOPLEFT", LINKS_LEFT + (i - 1) * (width + 4), 4)
      button:SetText(ns.PROF_BY_KEY[keys[i]].name)
      button:SetEnabled(ns.Book.Link(keys[i]) and true or false)
    end
  end
  linkButtons.label:SetShown(#keys > 0)
end

local function CreateAdvert(top)
  local head = UI.Text(page, "GameFontNormal", "title")
  head:SetPoint("TOPLEFT", PAD, top)
  head:SetText("Advert")
  counter = UI.Text(page, nil, "muted")
  counter:SetPoint("TOPRIGHT", -PAD, top - 2)

  advert = UI.EditBox(page, WIDTH - PAD * 2, 74)
  Options.advert = advert
  advert.holder:SetPoint("TOPLEFT", PAD, top - 18)
  advert:SetScript("OnTextChanged", function(self)
    ns.Advert.SetText(self:GetText())
    UpdateCounter()
  end)
  advert:HookScript("OnEditFocusLost", function(self)
    -- an emptied box goes back to the starter text
    if self:GetText() == "" then self:SetText(ns.Advert.Text()) end
  end)

  linkButtons.label = UI.Text(page)
  linkButtons.label:SetPoint("TOPLEFT", PAD, top - 103)
  linkButtons.label:SetText("Link")

  local label = UI.Text(page)
  label:SetPoint("TOPLEFT", PAD, top - 129)
  label:SetText("Post in")
  for i, ch in ipairs({ "trade", "general", "yell" }) do
    local button = UI.Button(page, 68, 20)
    button:SetPoint("TOPLEFT", PAD + 52 + (i - 1) * 74, top - 125)
    button:SetText(ns.CHANNEL_LABEL[ch])
    button:SetScript("OnClick", function() ns.Advert.SetChannel(ch) end)
    channelButtons[ch] = button
  end
end

---------------------------------------------------------------------------
-- What to watch
---------------------------------------------------------------------------
-- Picking a sound plays it, and the menu stays open to try the others.
local function SoundMenu(button)
  MenuUtil.CreateContextMenu(button, function(_, menu)
    menu:CreateTitle("Sound on a new request")
    for _, s in ipairs(ns.SOUNDS) do
      menu:CreateRadio(s.name, function() return ns.Sound() == s end, function()
        ns.db.soundKey = s.key
        ns.PlayAlert()
        Options.Refresh()
        return MenuResponse.Refresh
      end)
    end
  end)
end

local function CreateChecks(top)
  local head = UI.Text(page, "GameFontNormal", "title")
  head:SetPoint("TOPLEFT", PAD, top)
  head:SetText("Show requests from")
  local function Check(key, text, x, y, tooltip)
    local check = UI.CheckBox(page, text, tooltip)
    check:SetPoint("TOPLEFT", x, y)
    check:SetScript("OnClick", function(self)
      ns.db[key] = self:GetChecked() and true or false
      if key == "city" then ns.List.quiet = false end
      ns.List.Refresh(true)
      Options.Refresh()
    end)
    checks[key] = check
  end
  Check("general", "General", PAD - 4, top - 16)
  Check("trade", "Trade", PAD + 70, top - 16)
  Check("yell", "Yell", PAD + 132, top - 16)
  Check("whisper", "Whispers", PAD + 186, top - 16,
    "For 15 minutes after your advert, short answers like \"inv\" or \"org pls\" count too.")
  local away = "Also show people who are somewhere else, or whose location isn't known (?), as for most of Trade."
  local other = UI.Text(page)
  other:SetPoint("TOPLEFT", PAD, top - 45)
  other:SetText("Other cities:")
  Check("awayCrafts", "Professions", PAD + 74, top - 40, away)
  Check("awayPortals", "Portals, water", PAD + 168, top - 40, away)
  Check("generic", "Requests that name no item", PAD - 4, top - 64,
    "Such as \"LF enchanter\". Turn it off to only see items and enchants you can make.")
  Check("sound", "Sound on a new request", PAD - 4, top - 88)
  soundButton = UI.Button(page, 96, 20)
  Options.soundButton = soundButton
  soundButton:SetPoint("TOPRIGHT", -PAD, top - 89)
  soundButton:SetScript("OnClick", SoundMenu)
  soundButton:HookScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("Choose the sound", 1, 1, 1)
    GameTooltip:Show()
  end)
  soundButton:HookScript("OnLeave", GameTooltip_Hide)
  Check("city", "Close the window when I leave a city", PAD - 4, top - 112,
    "It stays closed, without sounds, until you're back in a major city or open it yourself.")
end

---------------------------------------------------------------------------
-- Blacklist
---------------------------------------------------------------------------
local function RefreshBlacklist()
  local items = {}
  for key, name in pairs(ns.demo and { ["demo:"] = "Gil Dedd" } or ns.db.blacklist) do
    items[#items + 1] = { key = key, name = name }
  end
  table.sort(items, function(a, b) return a.name < b.name end)
  blackBox:SetDataProvider(CreateDataProvider(items), ScrollBoxConstants.RetainScrollPosition)
  blackEmpty:SetShown(#items == 0)
end

local function CreateBlacklist(top)
  local head = UI.Text(page, "GameFontNormal", "title")
  head:SetPoint("TOPLEFT", PAD, top)
  head:SetText("Blacklist")

  local name = UI.EditBox(page, WIDTH - PAD * 2 - 66, 22)
  name.holder:SetPoint("TOPLEFT", PAD, top - 18)
  name:SetMaxLetters(40)
  local hint = UI.Text(name.holder, nil, "muted")
  hint:SetPoint("LEFT", 7, 0)
  hint:SetText("Full name, such as Bram Oak")
  name:SetScript("OnTextChanged", function(self) hint:SetShown(self:GetText() == "") end)
  local function Add()
    if name:GetText():find("%S") and ns.Orders.BlacklistName(name:GetText()) then name:SetText("") end
  end
  name:SetScript("OnEnterPressed", function(self) Add(); self:ClearFocus() end)
  local add = UI.Button(page, 60, 22)
  add:SetPoint("LEFT", name.holder, "RIGHT", 6, 0)
  add:SetText("Add")
  add:SetScript("OnClick", Add)
  Options.blacklistName, Options.blacklistAdd = name, add

  -- its size has to be set before the scroll box is, or its rows are never drawn
  blackBox = CreateFrame("Frame", nil, page, "WowScrollBoxList")
  blackBox:SetPoint("TOPLEFT", PAD, top - 46)
  blackBox:SetPoint("BOTTOMRIGHT", -PAD - 14, PAD)
  UI.ScrollList(page, blackBox, 22, function(row, item)
    if not row.made then
      row.made = true
      row.name = UI.Text(row, "GameFontHighlight")
      row.name:SetPoint("LEFT", 4, 0)
      row.remove = UI.Button(row, 60, 18)
      row.remove:SetPoint("RIGHT", -2, 0)
      row.remove:SetText("Remove")
      row.name:SetPoint("RIGHT", row.remove, "LEFT", -6, 0)
      row.remove:SetScript("OnClick", function()
        ns.db.blacklist[row.item.key] = nil
        RefreshBlacklist()
      end)
    end
    row.item = item
    row.name:SetText(item.name)
  end)
  blackEmpty = UI.Text(page, nil, "muted")
  blackEmpty:SetPoint("TOPLEFT", PAD, top - 50)
  blackEmpty:SetWidth(WIDTH - PAD * 2)
  blackEmpty:SetWordWrap(true)
  blackEmpty:SetText("Nobody. Type a name above, or right-click a request.")
end

---------------------------------------------------------------------------
-- The page, and the two places it can be
---------------------------------------------------------------------------
local function CreatePage(parent)
  page = CreateFrame("Frame", nil, parent)
  page:SetSize(WIDTH, HEIGHT)
  CreateAdvert(-8)
  CreateChecks(-166)
  CreateBlacklist(-308)
  -- the game puts links in its own chat box only, so ours listens in
  if ChatFrameUtil and ChatFrameUtil.InsertLink then hooksecurefunc(ChatFrameUtil, "InsertLink", InsertLink) end
  if ChatEdit_InsertLink then hooksecurefunc("ChatEdit_InsertLink", InsertLink) end
end

local function PutPage(parent, x, y)
  if not page then CreatePage(parent) end
  page:SetParent(parent)
  page:ClearAllPoints()
  page:SetPoint("TOPLEFT", x, y)
  page:Show()
  advert:SetText(ns.Advert.Text())
  Options.Refresh()
end

local function CreatePanel()
  local window = ProfiteerServicesFrame
  panel = UI.Window(window, nil, WIDTH, HEIGHT + UI.TITLE, "Settings")
  panel:EnableMouse(true)
  panel:SetClampedToScreen(true)
  panel:SetScript("OnShow", function()
    UI.Beside(panel, window)
    PutPage(panel, 0, -UI.TITLE)
  end)
end

-- Options > AddOns > Profiteer Services
if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
  canvas = CreateFrame("Frame")
  canvas:Hide()
  local title = UI.Text(canvas, "GameFontNormalLarge", "title")
  title:SetPoint("TOPLEFT", PAD, -14)
  title:SetText("Profiteer Services")
  local open = UI.Button(canvas, 150, 22)
  open:SetPoint("TOPLEFT", WIDTH + PAD * 2, -58)
  open:SetText("Show orders window")
  open:SetScript("OnClick", function() ns.List.Show() end)
  canvas:SetScript("OnShow", function() PutPage(canvas, 0, -40) end)
  canvas:SetScript("OnHide", function()
    if panel and panel:IsShown() then PutPage(panel, 0, -UI.TITLE) end
  end)
  Settings.RegisterAddOnCategory(Settings.RegisterCanvasLayoutCategory(canvas, "Profiteer Services"))
end

-- Everything but the advert text, which you may be typing.
function Options.Refresh()
  if not page or not page:IsVisible() then return end
  UpdateCounter()
  RefreshLinks()
  for ch, button in pairs(channelButtons) do
    button:SetStyle(ns.Advert.Channel() == ch and "primary" or "default")
  end
  for key, check in pairs(checks) do check:SetChecked(ns.db[key]) end
  soundButton:SetText(ns.Sound().name)
  soundButton:SetEnabled(ns.db.sound)
  RefreshBlacklist()
end

function Options.Show()
  ns.List.Show()
  if not panel then CreatePanel() end
  ns.History.Hide() -- it goes in the same place
  panel:Show()
end

function Options.Hide()
  if panel then panel:Hide() end
end

function Options.Toggle()
  if panel and panel:IsShown() then panel:Hide() else Options.Show() end
end
