-- Profiteer Services: the settings, a panel beside the orders window opened with its gear.

local _, ns = ...

local Options = {}
ns.Options = Options
local UI, T = ns.UI, ns.Theme

local WIDTH, HEIGHT = 300, 402
local PAD = 12

local panel, advert, counter, blackBox, blackEmpty
local channelButtons, checks = {}, {}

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

local function CreateAdvert(top)
  local head = UI.Text(panel, "GameFontNormal", "title")
  head:SetPoint("TOPLEFT", PAD, top)
  head:SetText("Advert")
  counter = UI.Text(panel, nil, "muted")
  counter:SetPoint("TOPRIGHT", -PAD, top - 2)

  advert = UI.EditBox(panel, WIDTH - PAD * 2, 74)
  advert.holder:SetPoint("TOPLEFT", PAD, top - 18)
  advert:SetScript("OnTextChanged", function(self)
    ns.Advert.SetText(self:GetText())
    UpdateCounter()
  end)
  advert:HookScript("OnEditFocusLost", function(self)
    -- an emptied box goes back to the starter text
    if self:GetText() == "" then self:SetText(ns.Advert.Text()) end
  end)

  local label = UI.Text(panel)
  label:SetPoint("TOPLEFT", PAD, top - 103)
  label:SetText("Post in")
  for i, ch in ipairs({ "trade", "general", "yell" }) do
    local button = UI.Button(panel, 68, 20)
    button:SetPoint("TOPLEFT", PAD + 52 + (i - 1) * 74, top - 99)
    button:SetText(ns.CHANNEL_LABEL[ch])
    button:SetScript("OnClick", function() ns.Advert.SetChannel(ch) end)
    channelButtons[ch] = button
  end
end

---------------------------------------------------------------------------
-- What to watch
---------------------------------------------------------------------------
local function CreateChecks(top)
  local head = UI.Text(panel, "GameFontNormal", "title")
  head:SetPoint("TOPLEFT", PAD, top)
  head:SetText("Show requests from")
  local function Check(key, text, x, y, tooltip)
    local check = UI.CheckBox(panel, text, tooltip)
    check:SetPoint("TOPLEFT", x, y)
    check:SetScript("OnClick", function(self)
      ns.db[key] = self:GetChecked() and true or false
      ns.List.Refresh(true)
    end)
    checks[key] = check
  end
  Check("general", "General", PAD - 4, top - 16)
  Check("trade", "Trade", PAD + 86, top - 16)
  Check("yell", "Yell", PAD + 166, top - 16)
  Check("generic", "Requests that name no item", PAD - 4, top - 40,
    "Such as \"LF enchanter\". Turn it off to only see items and enchants you can make.")
  Check("sound", "Sound on a new request", PAD - 4, top - 64)
end

---------------------------------------------------------------------------
-- Blacklist
---------------------------------------------------------------------------
local function RefreshBlacklist()
  local items = {}
  for key, name in pairs(ns.db.blacklist) do items[#items + 1] = { key = key, name = name } end
  table.sort(items, function(a, b) return a.name < b.name end)
  blackBox:SetDataProvider(CreateDataProvider(items), ScrollBoxConstants.RetainScrollPosition)
  blackEmpty:SetShown(#items == 0)
end

local function CreateBlacklist(top)
  local head = UI.Text(panel, "GameFontNormal", "title")
  head:SetPoint("TOPLEFT", PAD, top)
  head:SetText("Blacklist")
  -- its size has to be set before the scroll box is, or its rows are never drawn
  blackBox = CreateFrame("Frame", nil, panel, "WowScrollBoxList")
  blackBox:SetPoint("TOPLEFT", PAD, top - 18)
  blackBox:SetPoint("BOTTOMRIGHT", -PAD - 14, PAD)
  UI.ScrollList(panel, blackBox, 22, function(row, item)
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
  blackEmpty = UI.Text(panel, nil, "muted")
  blackEmpty:SetPoint("TOPLEFT", PAD, top - 22)
  blackEmpty:SetWidth(WIDTH - PAD * 2)
  blackEmpty:SetWordWrap(true)
  blackEmpty:SetText("Nobody. Right-click a request to blacklist the player.")
end

---------------------------------------------------------------------------
-- The panel
---------------------------------------------------------------------------
local function Create()
  local window = ProfiteerServicesFrame
  panel = UI.Window(window, nil, WIDTH, HEIGHT, "Settings")
  panel:EnableMouse(true)
  panel:SetClampedToScreen(true)
  CreateAdvert(-36)
  CreateChecks(-168)
  CreateBlacklist(-262)
  panel:SetScript("OnShow", function()
    -- beside the window, on whichever side has room
    panel:ClearAllPoints()
    local right, edge = window:GetRight(), UIParent:GetRight()
    if right and edge and right + WIDTH + 4 > edge then
      panel:SetPoint("TOPRIGHT", window, "TOPLEFT", -4, 0)
    else
      panel:SetPoint("TOPLEFT", window, "TOPRIGHT", 4, 0)
    end
    advert:SetText(ns.Advert.Text())
    Options.Refresh()
  end)
  -- the game puts links in its own chat box only, so ours listens in
  if ChatFrameUtil and ChatFrameUtil.InsertLink then hooksecurefunc(ChatFrameUtil, "InsertLink", InsertLink) end
  if ChatEdit_InsertLink then hooksecurefunc("ChatEdit_InsertLink", InsertLink) end
end

-- Everything but the advert text, which you may be typing.
function Options.Refresh()
  if not panel or not panel:IsShown() then return end
  UpdateCounter()
  for ch, button in pairs(channelButtons) do
    button:SetStyle(ns.Advert.Channel() == ch and "primary" or "default")
  end
  for key, check in pairs(checks) do check:SetChecked(ns.db[key]) end
  RefreshBlacklist()
end

function Options.Show()
  ns.List.Show()
  if not panel then Create() end
  panel:Show()
end

function Options.Toggle()
  if panel and panel:IsShown() then panel:Hide() else Options.Show() end
end
