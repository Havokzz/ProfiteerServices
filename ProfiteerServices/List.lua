-- Profiteer Services: the window with the orders.
--
--   [icon] Bram Oak  Blacksmithing: Thorium Shield Spike     12s  [Invite] x
--          Orgrimmar  "lf BS to make [Thorium Shield Spike]..."
--
-- While the mouse is over a row nothing moves or goes, so an order arriving as you click can't put someone else
-- under your Invite button. New ones go at the end meanwhile, and the list is put in order when the mouse leaves.

local _, ns = ...

local List = {}
ns.List = List
local UI, T = ns.UI, ns.Theme

local WIDTH, HEIGHT = 440, 274
local SMALL, BADGE = 40, 22 -- its size when minimized, and the circle with the number
local TITLE, ROW = UI.TITLE, 40

local frame, bar, body, box, empty, flash, post, tips
local icon, logo, badge -- the window when minimized
local watch           -- shown while changes are held back, until the mouse leaves the rows
local zone            -- yours, when the rows were last refreshed

local function Age(seconds)
  if seconds < 60 then return ("%ds"):format(math.max(0, seconds)) end
  return ("%dm"):format(seconds / 60)
end

---------------------------------------------------------------------------
-- Tooltips
---------------------------------------------------------------------------
local function RowTooltip(row)
  local o = row.order
  GameTooltip:SetOwner(row, "ANCHOR_BOTTOMLEFT")
  GameTooltip:SetText(o.name, 1, 1, 1)
  GameTooltip:AddLine(o.msg, 1, 0.82, 0, true)
  GameTooltip:AddLine(o.channel == "whisper" and "Whispered you"
    or "Heard in " .. (ns.CHANNEL_LABEL[o.channel] or o.channel), unpack(T.muted))
  if o.job then
    local job, paid = o.job, ns.Tips.HasPaid(o.job)
    GameTooltip:AddLine(job.paid > 0 and "Paid you " .. UI.Coins(job.paid) or paid and "Paid you" or "Hasn't paid you",
      unpack(T[paid and "paid" or "unpaid"]))
  end
  if o.whoFailed then
    GameTooltip:AddLine("Last location check: " .. o.whoFailed, T.away[1], T.away[2], T.away[3], true)
  end
  GameTooltip:AddLine("Click to look up their location, right-click for options", unpack(T.muted))
  if o.result.learn then
    GameTooltip:AddLine("You're high enough level for this, but haven't learned "
      .. table.concat(o.result.learn, " or ")
      .. ". The portal trainer in that city teaches it.", T.away[1], T.away[2], T.away[3], true)
  end
  if o.result.unread then
    GameTooltip:AddLine("Open your " .. ns.PROF_BY_KEY[o.result.prof].name
      .. " window once, so I can check whether you can make it.", T.away[1], T.away[2], T.away[3], true)
  end
  GameTooltip:Show()
end

local function WantTooltip(button)
  local row = button:GetParent()
  local result = row.order.result
  local recipe = result.recipe
  if result.learn or not (recipe or result.spell) then return RowTooltip(row) end
  GameTooltip:SetOwner(button, "ANCHOR_BOTTOMLEFT")
  if not recipe then
    GameTooltip:SetHyperlink("spell:" .. result.spell)
  elseif recipe.item then
    GameTooltip:SetHyperlink("item:" .. recipe.item)
  else
    GameTooltip:SetHyperlink("enchant:" .. recipe.id)
  end
  GameTooltip:Show()
end

local function ZoneTooltip(button)
  local o = button:GetParent().order
  local state, text = ns.Where.State(o)
  GameTooltip:SetOwner(button, "ANCHOR_BOTTOMLEFT")
  if state == "unknown" or state == "checking" then
    GameTooltip:SetText("Location unknown", 1, 1, 1)
  else
    GameTooltip:SetText(text, unpack(T[state]))
    GameTooltip:AddLine((state == "here" and "Same zone as you" or "A different zone from you")
      .. ", as of " .. Age(GetTime() - (o.zoneTime or o.time)) .. " ago", 1, 1, 1)
    if o.zoneFrom then
      GameTooltip:AddLine(o.zoneFrom == "said" and "From their message"
        or "From your " .. (o.zoneFrom == "guild" and "guild" or "friends") .. " list", unpack(T.muted))
    end
  end
  if o.whoFailed then GameTooltip:AddLine("Last check: " .. o.whoFailed, T.away[1], T.away[2], T.away[3], true) end
  GameTooltip:AddLine("Click to look them up with /who", unpack(T.muted))
  GameTooltip:Show()
end

local function SimpleTooltip(button, text)
  GameTooltip:SetOwner(button, "ANCHOR_BOTTOMLEFT")
  GameTooltip:SetText(text, 1, 1, 1)
  GameTooltip:Show()
end

local function PostTooltip(button)
  local text = ns.Advert.Text()
  GameTooltip:SetOwner(button, "ANCHOR_BOTTOMLEFT")
  GameTooltip:SetText("Post your advert in " .. ns.CHANNEL_LABEL[ns.Advert.Channel()], 1, 1, 1)
  GameTooltip:AddLine(text ~= "" and text or "Nothing written yet.", 1, 0.82, 0, true)
  GameTooltip:AddLine("Right-click to change the channel or edit it", unpack(T.muted))
  GameTooltip:Show()
end

---------------------------------------------------------------------------
-- Right-click menu
---------------------------------------------------------------------------
function ns.Whisper(name)
  local tell = ChatFrameUtil and ChatFrameUtil.SendTell or ChatFrame_SendTell
  if tell then tell(name) end
end

local function Whisper(order)
  if not order.demo then ns.Whisper(order.sender) end
end

-- The menu keeps the order, not the row: the list may move on while it's open.
local function OpenMenu(order)
  GameTooltip:Hide()
  MenuUtil.CreateContextMenu(UIParent, function(_, menu)
    menu:CreateTitle(order.name)
    menu:CreateButton("Whisper", function() Whisper(order) end)
    menu:CreateButton(order.status == "invited" and "Invite again" or "Invite to group", function()
      ns.Orders.Invite(order)
    end):SetEnabled(order.status ~= "grouped" and not order.result.learn)
    menu:CreateButton("Look up location", function() ns.Where.Check(order) end)
    local job = order.job
    if job and job.paid == 0 then
      menu:CreateButton(job.byHand and "Mark as not paid" or "Mark as paid", function()
        ns.Tips.SetPaid(job, not job.byHand)
      end)
    end
    menu:CreateDivider()
    menu:CreateButton("Dismiss request", function() ns.Orders.Dismiss(order) end)
    menu:CreateButton("Blacklist player", function() ns.Orders.Blacklist(order) end)
  end)
end

-- Left click does `left` (if given); right click anywhere on the row, its buttons included, opens the menu.
local function SetClicks(button, row, left)
  button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  button:SetScript("OnClick", function(self, mouse)
    if mouse == "RightButton" then
      OpenMenu(row.order)
    elseif left then
      left(self)
    end
  end)
end

---------------------------------------------------------------------------
-- Casting a portal from its icon
--
-- Only a protected button can cast, and one inside the window would stop the window from opening, closing or moving
-- in combat. So there's a single one outside it, put over the icon while the mouse is there, and none in combat.
---------------------------------------------------------------------------
local cast

local function CanCast(order)
  local result = order.result
  return result.kind == "portal" and result.spell and not result.learn and not order.demo and not InCombatLockdown()
end

local function HideCast()
  if not InCombatLockdown() then cast:Hide() end
end

local function CreateCast()
  cast = CreateFrame("Button", "ProfiteerServicesCast", UIParent, "SecureActionButtonTemplate")
  cast:Hide()
  cast:SetFrameStrata("HIGH")
  cast:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  cast:SetAttribute("*type1", "spell")
  cast:SetAttribute("useOnKeyDown", false)
  cast:SetScript("PostClick", function(self, mouse)
    if mouse == "RightButton" then OpenMenu(self.order) end
  end)
  cast:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
    GameTooltip:SetHyperlink("spell:" .. self.spell)
    GameTooltip:AddLine("Click to cast, right-click for options", unpack(T.muted))
    GameTooltip:Show()
  end)
  cast:SetScript("OnLeave", HideCast)
  cast:SetScript("OnHide", function() GameTooltip:Hide() end)
  -- it never stays behind when the row under it scrolls, goes, or becomes someone else's
  cast:SetScript("OnUpdate", function(self)
    local icon, order = self.row.icon, self.row.order
    if order ~= self.order or order.result.spell ~= self.spell or not icon:IsVisible() or not self:IsMouseOver()
      or icon:GetLeft() ~= self.left or icon:GetBottom() ~= self.bottom then
      HideCast()
    end
  end)
  cast:RegisterEvent("PLAYER_REGEN_DISABLED") -- the last moment it can still be hidden
  cast:SetScript("OnEvent", HideCast)
end

-- Not anchored to the icon: that would protect the window too.
local function ShowCast(row)
  local left, bottom, spell = row.icon:GetLeft(), row.icon:GetBottom(), row.order.result.spell
  if not left then return end
  if not cast then CreateCast() end -- not with the window, which can open in combat
  cast.row, cast.order, cast.spell, cast.left, cast.bottom = row, row.order, spell, left, bottom
  cast:SetAttribute("spell", C_Spell.GetSpellName(spell) or spell)
  cast:SetSize(row.icon:GetSize())
  cast:ClearAllPoints()
  cast:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left, bottom)
  cast:Show()
end

---------------------------------------------------------------------------
-- Rows
---------------------------------------------------------------------------
local function CreateRow(row)
  row.made = true
  -- anywhere but the name, Invite and the x looks them up
  local function LookUp() ns.Where.Check(row.order) end
  SetClicks(row, row, LookUp)
  row.stripe = row:CreateTexture(nil, "BACKGROUND")
  row.stripe:SetAllPoints()
  row.stripe:SetColorTexture(unpack(T.rowAlt))
  local hover = row:CreateTexture(nil, "BORDER")
  hover:SetAllPoints()
  hover:SetColorTexture(unpack(T.rowHover))
  hover:Hide()
  row:SetScript("OnEnter", function(self) hover:Show(); RowTooltip(self) end)
  row:SetScript("OnLeave", function() hover:Hide(); GameTooltip:Hide() end)

  local icon = CreateFrame("Button", nil, row)
  icon:SetSize(28, 28)
  icon:SetPoint("LEFT", 6, 0)
  icon.texture = icon:CreateTexture(nil, "ARTWORK")
  icon.texture:SetAllPoints()
  icon.texture:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  icon:SetScript("OnEnter", function(self)
    if CanCast(row.order) then ShowCast(row) else WantTooltip(self) end
  end)
  icon:SetScript("OnLeave", GameTooltip_Hide)
  SetClicks(icon, row, LookUp)
  row.icon = icon

  local dismiss = CreateFrame("Button", nil, row)
  dismiss:SetSize(16, 16)
  dismiss:SetPoint("RIGHT", -4, 0)
  local cross = UI.Text(dismiss, "GameFontNormal", "muted")
  cross:SetPoint("CENTER")
  cross:SetText("x")
  dismiss:SetScript("OnEnter", function(self)
    cross:SetTextColor(unpack(T.accent))
    SimpleTooltip(self, "Dismiss")
  end)
  dismiss:SetScript("OnLeave", function()
    cross:SetTextColor(unpack(T.muted))
    GameTooltip:Hide()
  end)
  row.dismiss = dismiss
  SetClicks(dismiss, row, function() GameTooltip:Hide(); ns.Orders.Dismiss(row.order) end)

  local invite = UI.Button(row, 62, 22)
  invite:SetPoint("RIGHT", dismiss, "LEFT", -4, 0)
  SetClicks(invite, row, function()
    if row.payment then return ns.History.Show(row.order.name) end
    ns.Orders.Invite(row.order)
    List.UpdateRows()
  end)
  invite:HookScript("OnEnter", function(self)
    if row.payment then
      local job = row.order.job
      SimpleTooltip(self, (job.paid > 0 and "Paid you " .. UI.Coins(job.paid) or row.payment == "paid" and "Paid you"
        or "Hasn't paid you") .. "\nClick to see them in the history")
    elseif row.order.status == "invited" then SimpleTooltip(self, "Click to invite again") end
  end)
  invite:HookScript("OnLeave", GameTooltip_Hide)
  row.invite = invite

  row.age = UI.Text(row, nil, "muted")
  row.age:SetJustifyH("RIGHT")
  row.age:SetWidth(28)
  row.age:SetPoint("RIGHT", invite, "LEFT", -6, 0)

  local name = UI.TextButton(row, "GameFontHighlight")
  name:SetPoint("TOPLEFT", icon, "TOPRIGHT", 8, 0)
  name:HookScript("OnEnter", function(self) SimpleTooltip(self, "Whisper " .. row.order.name) end)
  name:HookScript("OnLeave", GameTooltip_Hide)
  SetClicks(name, row, function() Whisper(row.order) end)
  row.name = name

  row.want = UI.Text(row, "GameFontNormal", "accent")
  row.want:SetPoint("LEFT", name, "RIGHT", 8, 0)
  row.want:SetPoint("RIGHT", row.age, "LEFT", -6, 0)

  local zone = UI.TextButton(row)
  zone:SetPoint("BOTTOMLEFT", icon, "BOTTOMRIGHT", 8, 0)
  zone:HookScript("OnEnter", ZoneTooltip)
  zone:HookScript("OnLeave", GameTooltip_Hide)
  SetClicks(zone, row, function(self)
    ns.Where.Check(row.order)
    ZoneTooltip(self)
  end)
  row.zone = zone

  row.msg = UI.Text(row, nil, "muted")
  row.msg:SetPoint("LEFT", zone, "RIGHT", 8, 0)
  row.msg:SetPoint("RIGHT", row.age, "LEFT", -6, 0)
end

local function Icon(result)
  if result.recipe and result.recipe.icon then return result.recipe.icon end
  local spell = result.spell and C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(result.spell)
  return spell or ns.PROF_BY_KEY[result.prof].icon
end

local BUTTON = {
  none = { "Invite", "primary" },
  invited = { "Invited", "default" },
  grouped = { "In group", "default" },
  paid = { "Paid", "paid" },
  unpaid = { "Not paid", "unpaid" },
}

local function FillRow(row)
  local o = row.order
  if not o then return end
  local learn = o.result.learn
  row.icon.texture:SetTexture(Icon(o.result))
  row.age:SetText(Age(GetTime() - o.time))

  -- the class can take a moment to be known, so it's asked for until it is
  o.color = o.color or ns.ClassColor(o.guid)
  row.name:Fit(o.color and ("|c" .. o.color .. o.name .. "|r") or o.name, 130)
  row.want:SetText(o.result.label)

  local state, text = ns.Where.State(o)
  row.zone:Fit(text, 120)
  row.zone.label:SetTextColor(unpack(T[state]))
  -- a portal you still have to learn: greyed out, and says so instead of the message
  row.msg:SetText(learn and ("Learn " .. table.concat(learn, " or ")) or ns.PlainText(o.msg))
  row.msg:SetTextColor(unpack(learn and T.away or T.muted))
  row.icon.texture:SetDesaturated(learn and true or false)
  local alpha = learn and 0.45 or 1
  for _, part in ipairs({ row.icon, row.name, row.want, row.zone, row.age }) do part:SetAlpha(alpha) end

  -- a customer's button says whether they've paid
  row.payment = nil
  if o.job and ns.Tips.HasPaid(o.job) then
    row.payment = "paid"
  elseif o.job and o.status == "grouped" then
    row.payment = "unpaid"
  end
  local look = BUTTON[row.payment or o.status or "none"]
  row.invite:SetText(look[1])
  row.invite:SetEnabled(row.payment ~= nil or (o.status ~= "grouped" and not learn))
  row.invite:SetStyle(look[2])
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------
-- Kept by its top right corner, so it opens where the icon is when it's minimized.
local function SavePosition()
  local right, top = frame:GetRight(), frame:GetTop()
  if not right then return end
  frame:ClearAllPoints()
  frame:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", right, top)
  ns.db.point = { "TOPRIGHT", "BOTTOMLEFT", right, top }
end

local function Place()
  local p = ns.db.point
  frame:ClearAllPoints()
  if p then
    frame:SetPoint(p[1], UIParent, p[2], p[3], p[4])
  else
    frame:SetPoint("CENTER", UIParent, "CENTER", 300, 120)
  end
end

local function EmptyText(hidden)
  local services, channels = ns.Book.Services(), {}
  for _, ch in ipairs(ns.CHANNELS) do
    if ns.db[ch] then channels[#channels + 1] = ns.CHANNEL_LABEL[ch] end
  end
  if #services == 0 then
    return ns.Book.Mage() and "This character has no crafting professions, portals or level 55 water yet."
      or "This character has no crafting professions."
  end
  if #channels == 0 then return "Every channel is turned off. Turn one on in the settings." end
  return "No orders yet.\nWatching " .. table.concat(channels, ", ") .. " for " .. table.concat(services, ", ") .. "."
    .. (hidden > 0
      and ("\n\n%d hidden: in another city, or location unknown.\nYou can show them in the settings.")
      :format(hidden) or "")
end

local function MouseOverRow()
  local over = false
  if box:IsMouseOver() then -- a row can stick out of it
    box:ForEachFrame(function(row) if row:IsMouseOver() then over = true end end)
  end
  return over
end

-- Minimized, it's only the logo with how many requests there are. New ones don't open it.
local function SetMinimized(small)
  ns.db.minimized = small
  if small and frame:GetPoint(1) ~= "TOPRIGHT" then SavePosition() end
  frame:SetSize(small and SMALL or WIDTH, small and SMALL or HEIGHT)
  frame:SetBackdropBorderColor(unpack(T.edge))
  for _, part in ipairs({ frame.band, frame.title, frame.close, bar, body }) do part:SetShown(not small) end
  for _, part in ipairs({ icon, logo }) do part:SetShown(small) end
  if not small then badge:Hide() end -- otherwise List.Refresh knows whether there's anything to count
  local out = small and BADGE / 2 or 0
  frame:SetClampRectInsets(-out, 0, 0, -out) -- the circle stays on the screen too
  if small then
    ns.Options.Hide()
    ns.History.Hide()
  end
  List.Refresh(true)
end

local function IconTooltip(button)
  GameTooltip:SetOwner(button, "ANCHOR_BOTTOMLEFT")
  GameTooltip:SetText("Profiteer Services", unpack(T.title))
  local items = ns.Orders.Shown()
  for i = 1, math.min(#items, 5) do
    local o = items[i]
    GameTooltip:AddLine((o.color and ("|c" .. o.color .. o.name .. "|r") or o.name) .. "  " .. o.result.label, 1, 1, 1)
  end
  if #items == 0 then GameTooltip:AddLine("No requests", 1, 1, 1) end
  if #items > 5 then GameTooltip:AddLine(("and %d more"):format(#items - 5), unpack(T.muted)) end
  GameTooltip:AddLine("Click to open, drag to move, right-click to close", unpack(T.muted))
  GameTooltip:Show()
end

-- The logo is the window's own, so the flash goes over it; the button only takes the mouse.
local function CreateIcon()
  logo = frame:CreateTexture(nil, "ARTWORK")
  logo:SetPoint("TOPLEFT", 2, -2)
  logo:SetPoint("BOTTOMRIGHT", -2, 2)
  logo:SetTexture("Interface\\AddOns\\ProfiteerServices\\Media\\logo")
  icon = CreateFrame("Button", nil, frame)
  icon:SetAllPoints()
  icon:SetHitRectInsets(-BADGE / 2, 0, 0, -BADGE / 2)
  icon:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  icon:SetScript("OnClick", function(_, mouse)
    GameTooltip:Hide()
    if mouse == "RightButton" then frame:Hide() else SetMinimized(false) end
  end)
  icon:RegisterForDrag("LeftButton")
  icon:SetScript("OnDragStart", function() GameTooltip:Hide(); frame:StartMoving() end)
  icon:SetScript("OnDragStop", function() frame:StopMovingOrSizing(); SavePosition() end)
  icon:SetScript("OnEnter", function(self)
    frame:SetBackdropBorderColor(unpack(T.accent))
    IconTooltip(self)
  end)
  icon:SetScript("OnLeave", function()
    frame:SetBackdropBorderColor(unpack(T.edge))
    GameTooltip:Hide()
  end)

  -- a circle around the bottom left corner
  badge = CreateFrame("Frame", nil, frame)
  badge:SetSize(BADGE, BADGE)
  badge:SetPoint("CENTER", frame, "BOTTOMLEFT")
  local function Circle(layer, inset, color)
    local circle = badge:CreateTexture(nil, layer)
    circle:SetPoint("TOPLEFT", inset, -inset)
    circle:SetPoint("BOTTOMRIGHT", -inset, inset)
    circle:SetTexture("Interface\\CHARACTERFRAME\\TempPortraitAlphaMaskSmall", "CLAMP", "CLAMP", "TRILINEAR")
    circle:SetVertexColor(unpack(color))
  end
  Circle("BORDER", 0, T.accent)
  Circle("ARTWORK", 1.5, T.cardBack)
  badge.count = UI.Text(badge, "NumberFontNormalSmall")
  badge.count:SetPoint("CENTER")
  frame.icon, frame.badge = icon, badge
end

local function Create()
  frame = UI.Window(UIParent, "ProfiteerServicesFrame", WIDTH, HEIGHT, "Profiteer Services")
  frame:SetFrameStrata("MEDIUM")
  frame:SetToplevel(true)
  frame:SetClampedToScreen(true)
  frame:SetMovable(true)
  frame:EnableMouse(true)

  bar = CreateFrame("Frame", nil, frame)
  bar:SetPoint("TOPLEFT", 1, -1)
  bar:SetPoint("TOPRIGHT", -218, -1) -- the buttons are to the right of it
  bar:SetHeight(TITLE - 2)
  bar:EnableMouse(true)
  bar:RegisterForDrag("LeftButton")
  bar:SetScript("OnDragStart", function() frame:StartMoving() end)
  bar:SetScript("OnDragStop", function() frame:StopMovingOrSizing(); SavePosition() end)

  CreateIcon()

  -- everything but the title bar: always full size, as the scroll box needs that
  body = CreateFrame("Frame", nil, frame)
  body:SetSize(WIDTH, HEIGHT)
  body:SetPoint("TOPRIGHT")
  frame.body = body

  local settings = UI.Button(body, 66, 20)
  settings:SetPoint("RIGHT", frame.close, "LEFT", -2, 0)
  settings:SetText("Settings")
  settings:SetScript("OnClick", function() ns.Options.Toggle() end)
  frame.settings = settings

  post = UI.Button(body, 110, 20)
  post:SetPoint("RIGHT", settings, "LEFT", -6, 0)
  post:SetMotionScriptsWhileDisabled(true)
  post:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  post:SetScript("OnClick", function(_, mouse)
    if mouse == "RightButton" then ns.Advert.OpenMenu() else ns.Advert.Post() end
  end)
  post:HookScript("OnEnter", PostTooltip)
  post:HookScript("OnLeave", GameTooltip_Hide)
  frame.post = post

  -- the scroll box needs its size before it's set up, or its rows are never drawn
  box = CreateFrame("Frame", nil, body, "WowScrollBoxList")
  box:SetPoint("TOPLEFT", 4, -TITLE - 2)
  box:SetPoint("BOTTOMRIGHT", -18, 30)
  UI.ScrollList(body, box, ROW, function(row, order)
    if not row.made then CreateRow(row) end
    row.order = order
    local index = row.GetElementDataIndex and row:GetElementDataIndex()
    row.stripe:SetShown(index ~= nil and index % 2 == 0)
    FillRow(row)
  end)

  watch = CreateFrame("Frame", nil, body)
  watch:Hide()
  watch:SetScript("OnUpdate", function() if not MouseOverRow() then List.Refresh() end end)

  tips = UI.Text(body, nil, "muted")
  tips:SetPoint("BOTTOMLEFT", 10, 10)
  frame.tips = tips
  local history = UI.Button(body, 66, 20)
  history:SetPoint("BOTTOMRIGHT", -6, 6)
  history:SetText("History")
  history:SetScript("OnClick", function() ns.History.Toggle() end)
  frame.history = history
  local minimize = UI.Button(body, 66, 20)
  minimize:SetPoint("RIGHT", history, "LEFT", -6, 0)
  minimize:SetText("Minimize")
  minimize:SetScript("OnClick", function() SetMinimized(true) end)
  frame.minimize = minimize

  empty = UI.Text(body, "GameFontHighlight", "muted")
  empty:SetPoint("CENTER", box)
  empty:SetWidth(WIDTH - 60)
  empty:SetJustifyH("CENTER")
  empty:SetWordWrap(true)

  -- a gold flash over the title bar for a new order
  local glow = frame:CreateTexture(nil, "OVERLAY")
  glow:SetAllPoints()
  glow:SetColorTexture(unpack(T.flash))
  glow:SetAlpha(0)
  flash = glow:CreateAnimationGroup()
  local fade = flash:CreateAnimation("Alpha")
  fade:SetFromAlpha(1)
  fade:SetToAlpha(0)
  fade:SetDuration(0.8)

  frame:SetScript("OnShow", function()
    List.UpdatePost()
    List.Refresh(true)
    List.UpdateTips()
  end)
  Place()
  SetMinimized(ns.db.minimized)
end

-- The Post button's text, or its countdown after a post.
function List.UpdatePost()
  if not frame then return end
  local wait = ns.Advert.Wait()
  post:SetText(wait and ("Posted (%ds)"):format(wait) or "Post in " .. ns.CHANNEL_LABEL[ns.Advert.Channel()])
  post:SetEnabled(not wait)
end

-- Redraws the rows in place: ages, locations, buttons.
function List.UpdateRows()
  if frame and frame:IsShown() then box:ForEachFrame(FillRow) end
end

-- The top row, or nil while there's none on screen.
function List.FirstRow()
  local first
  local top = ns.Orders.Shown()[1]
  box:ForEachFrame(function(row) if top and row.order == top then first = row end end)
  return first
end

-- Today's tips at the bottom, and the rows' Paid buttons.
function List.UpdateTips()
  if not frame or not frame:IsShown() then return end
  local sum, _, customers, unpaid = ns.Tips.Totals("today")
  tips:SetText(customers == 0 and "No customers today" or "Today: |cffffffff" .. UI.Coins(sum) .. "|r"
    .. (unpaid > 0 and ("   |cffff9933%d not paid|r"):format(unpaid) or ""))
  List.UpdateRows()
end

-- Shows the current orders. While the mouse is over a row they're only added to, unless forced (your own click).
local provider
function List.Refresh(force)
  if not frame or not frame:IsShown() then return end
  local items, hidden = ns.Orders.Shown()
  if ns.db.minimized then
    badge:SetShown(#items > 0)
    badge.count:SetText(#items)
    logo:SetAlpha(#items > 0 and 1 or 0.5)
    return
  end
  if not force and MouseOverRow() then
    local listed = {}
    provider:ForEach(function(order) listed[order] = true end)
    for i = #items, 1, -1 do
      if not listed[items[i]] then provider:Insert(items[i]) end
    end
    watch:Show()
    List.UpdateRows()
    return
  end
  watch:Hide()
  zone = ns.Where.MyZone()
  provider = CreateDataProvider(items)
  box:SetDataProvider(provider, ScrollBoxConstants.RetainScrollPosition)
  empty:SetShown(#items == 0)
  if #items == 0 then empty:SetText(EmptyText(hidden)) end
end

local function Open()
  List.quiet = false -- opened by hand after leaving a city: it behaves as usual again
  if not frame then Create() end
  frame:Show()
end

-- Opened by you: at full size.
function List.Show()
  Open()
  if ns.db.minimized then SetMinimized(false) end
end

function List.Toggle()
  if frame and frame:IsShown() and not ns.db.minimized then frame:Hide() else List.Show() end
end

-- A new order: opens the window if it's hidden, still minimized if it was, and flashes it.
function List.Alert()
  Open()
  flash:Stop()
  flash:Play()
end

function List.ResetPosition()
  ns.db.point = nil
  List.Show()
  Place()
end

-- Leaving a major city closes the window, and requests don't open it again (List.quiet) until you're back in one
-- or open it yourself. A few seconds' grace, for walking in and out of the gate.
local GRACE = 3
local wasInCity, outside = false, 0

local function CheckCity()
  local inCity = ns.Where.InCity()
  if inCity then
    wasInCity, outside, List.quiet = true, 0, false
  elseif inCity == false and wasInCity then
    outside = outside + 1
    if outside < GRACE then return end
    wasInCity, outside = false, 0
    if ns.db.city and not ns.demo and not ns.Tutorial.On() then
      if frame then frame:Hide() end
      List.quiet = true
    end
  end
end

function List.Tick()
  ns.Orders.Prune()
  CheckCity()
  ns.Tutorial.Tick()
  if not frame or not frame:IsShown() then return end
  List.UpdatePost()
  -- in another zone, other requests are the ones from where you are
  if ns.Where.MyZone() ~= zone then List.Refresh() end
  List.UpdateTips()
end

-- the addon compartment button and the key binding
function ProfiteerServices_Toggle()
  List.Toggle()
end
