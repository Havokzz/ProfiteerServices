-- Profiteer Services: the history panel beside the orders window. Tips for a period, and every customer with
-- whether they paid.

local _, ns = ...

local History = {}
ns.History = History
local UI, T = ns.UI, ns.Theme

local WIDTH, HEIGHT = 330, 424
local PAD, ROW = 12, 36
local PERIODS = { { "today", "Today" }, { "week", "7 days" }, { "all", "All time" } }

local panel, box, total, count, split, search, hint, onlyUnpaid, empty
local periodButtons = {}
local period = "today"

---------------------------------------------------------------------------
-- Rows
---------------------------------------------------------------------------
local function RowTooltip(row)
  local job = row.job
  GameTooltip:SetOwner(row, "ANCHOR_BOTTOMLEFT")
  GameTooltip:SetText(job.name, 1, 1, 1)
  GameTooltip:AddLine(job.label, 1, 0.82, 0, true)
  GameTooltip:AddLine(date("%d %b %Y, %H:%M", job.t), unpack(T.muted))
  if job.other then
    GameTooltip:AddLine("They gave you money, but nothing shows it was for a craft or portal, "
      .. "so it isn't in the totals.",
      T.away[1], T.away[2], T.away[3], true)
  end
  GameTooltip:AddLine("Right-click for options", unpack(T.muted))
  GameTooltip:Show()
end

local function OpenMenu(job)
  GameTooltip:Hide()
  MenuUtil.CreateContextMenu(UIParent, function(_, menu)
    menu:CreateTitle(job.name)
    menu:CreateButton("Whisper", function() if not job.demo then ns.Whisper(job.name) end end)
    if job.other then
      menu:CreateButton("Count as a tip", function() ns.Tips.Count(job) end)
    elseif job.byHand then
      menu:CreateButton("Mark as not paid", function() ns.Tips.SetPaid(job, false) end)
    elseif job.paid == 0 then
      menu:CreateButton("Mark as paid", function() ns.Tips.SetPaid(job, true) end)
    end
    menu:CreateDivider()
    menu:CreateButton("Remove from history", function() ns.Tips.Remove(job) end)
  end)
end

local function CreateRow(row)
  row.made = true
  row:RegisterForClicks("RightButtonUp")
  row:SetScript("OnClick", function(self) OpenMenu(self.job) end)
  row.stripe = row:CreateTexture(nil, "BACKGROUND")
  row.stripe:SetAllPoints()
  row.stripe:SetColorTexture(unpack(T.rowAlt))
  local hover = row:CreateTexture(nil, "BORDER")
  hover:SetAllPoints()
  hover:SetColorTexture(unpack(T.rowHover))
  hover:Hide()
  row:SetScript("OnEnter", function(self) hover:Show(); RowTooltip(self) end)
  row:SetScript("OnLeave", function() hover:Hide(); GameTooltip:Hide() end)

  row.name = UI.Text(row, "GameFontHighlight")
  row.name:SetPoint("TOPLEFT", 6, -4)
  row.name:SetPoint("RIGHT", row, "RIGHT", -130, 0)
  row.money = UI.Money(row, -6, -5)
  row.state = UI.Text(row)
  row.state:SetJustifyH("RIGHT")
  row.state:SetPoint("TOPRIGHT", -6, -5)
  row.when = UI.Text(row, nil, "muted")
  row.when:SetJustifyH("RIGHT")
  row.when:SetPoint("BOTTOMRIGHT", -6, 4)
  row.label = UI.Text(row, nil, "muted")
  row.label:SetPoint("BOTTOMLEFT", 6, 4)
  row.label:SetPoint("RIGHT", row, "RIGHT", -56, 0)
end

local function FillRow(row, job)
  if not row.made then CreateRow(row) end
  row.job = job
  local index = row.GetElementDataIndex and row:GetElementDataIndex()
  row.stripe:SetShown(index ~= nil and index % 2 == 0)
  row.name:SetText(job.color and ("|c" .. job.color .. job.name .. "|r") or job.name)
  row.label:SetText(job.label)
  row.when:SetText(date(job.t >= ns.Tips.Since("today") and "%H:%M" or "%d %b", job.t))
  row.money:Set(job.paid > 0 and job.paid or nil)
  row.money:SetAlpha(job.other and 0.45 or 1)
  row.state:SetText(job.paid > 0 and "" or job.byHand and "Paid" or "Not paid")
  row.state:SetTextColor(unpack(T[job.byHand and "paid" or "unpaid"]))
end

---------------------------------------------------------------------------
-- The panel
---------------------------------------------------------------------------
local function Create()
  local window = ProfiteerServicesFrame
  panel = UI.Window(window, nil, WIDTH, HEIGHT, "History")
  panel:EnableMouse(true)
  panel:SetClampedToScreen(true)
  local top = -UI.TITLE - 8

  for i, p in ipairs(PERIODS) do
    local button = UI.Button(panel, 72, 20)
    button:SetPoint("TOPLEFT", PAD + (i - 1) * 78, top)
    button:SetText(p[2])
    button:SetScript("OnClick", function() period = p[1]; History.Refresh() end)
    periodButtons[p[1]] = button
  end

  total = UI.Text(panel, "GameFontHighlightLarge")
  total:SetPoint("TOPLEFT", PAD, top - 30)
  count = UI.Text(panel, nil, "muted")
  count:SetJustifyH("RIGHT")
  count:SetPoint("TOPRIGHT", -PAD, top - 33)
  split = UI.Text(panel, nil, "muted")
  split:SetPoint("TOPLEFT", PAD, top - 50)
  split:SetWidth(WIDTH - PAD * 2)
  split:SetHeight(28)
  split:SetJustifyV("TOP")
  split:SetWordWrap(true)

  search = UI.EditBox(panel, 200, 22)
  search.holder:SetPoint("TOPLEFT", PAD, top - 82)
  search:SetMaxLetters(40)
  hint = UI.Text(search.holder, nil, "muted")
  hint:SetPoint("LEFT", 7, 0)
  hint:SetText("Search a name or service")
  search:SetScript("OnTextChanged", function(self)
    hint:SetShown(self:GetText() == "")
    History.Refresh()
  end)
  onlyUnpaid = UI.CheckBox(panel, "Not paid")
  onlyUnpaid:SetPoint("LEFT", search.holder, "RIGHT", 10, 0)
  onlyUnpaid:SetScript("OnClick", function() History.Refresh() end)

  box = CreateFrame("Frame", nil, panel, "WowScrollBoxList")
  box:SetPoint("TOPLEFT", 4, top - 110)
  box:SetPoint("BOTTOMRIGHT", -18, 6)
  UI.ScrollList(panel, box, ROW, FillRow)
  empty = UI.Text(panel, "GameFontHighlight", "muted")
  empty:SetPoint("CENTER", box)
  empty:SetWidth(WIDTH - 60)
  empty:SetJustifyH("CENTER")
  empty:SetWordWrap(true)

  panel:SetScript("OnShow", function() UI.Beside(panel, window); History.Refresh() end)
  History.box, History.search, History.onlyUnpaid, History.periods = box, search, onlyUnpaid, periodButtons
  History.total, History.count, History.split = total, count, split
end

local function Matches(job, since, text)
  if since and job.t < since then return false end
  if onlyUnpaid:GetChecked() and (job.other or ns.Tips.HasPaid(job)) then return false end
  return text == "" or (job.name .. " " .. job.label):lower():find(text, 1, true) ~= nil
end

function History.Refresh()
  if not panel or not panel:IsVisible() then return end
  for key, button in pairs(periodButtons) do button:SetStyle(key == period and "primary" or "default") end

  local sum, by, customers, unpaid = ns.Tips.Totals(period)
  total:SetText(UI.Coins(sum))
  count:SetText(("%d customer%s, %d not paid"):format(customers, customers == 1 and "" or "s", unpaid))
  local parts = {}
  for service, copper in pairs(by) do
    if copper > 0 then parts[#parts + 1] = { ns.Tips.ServiceName(service), copper } end
  end
  table.sort(parts, function(a, b) return a[2] > b[2] or (a[2] == b[2] and a[1] < b[1]) end)
  for i, p in ipairs(parts) do parts[i] = p[1] .. " |cffffffff" .. UI.Coins(p[2]) .. "|r" end
  split:SetText(table.concat(parts, "   "))

  local text = search:GetText():lower():match("^%s*(.-)%s*$")
  local since, list, items = ns.Tips.Since(period), ns.Tips.List(), {}
  for i = #list, 1, -1 do
    if Matches(list[i], since, text) then items[#items + 1] = list[i] end
  end
  box:SetDataProvider(CreateDataProvider(items), ScrollBoxConstants.RetainScrollPosition)
  empty:SetShown(#items == 0)
  empty:SetText((text ~= "" or onlyUnpaid:GetChecked()) and "Nobody matches."
    or "No customers yet.\nPeople from the orders list are added when they join your group or trade with you.")
end

-- With a name: that person, over all time.
function History.Show(name)
  ns.List.Show()
  if not panel then Create() end
  ns.Options.Hide()
  if name then period = "all" end
  onlyUnpaid:SetChecked(false)
  search:SetText(name or "")
  panel:Show()
  History.Refresh()
end

function History.Hide()
  if panel then panel:Hide() end
end

function History.Toggle()
  if panel and panel:IsVisible() then panel:Hide() else History.Show() end
end
