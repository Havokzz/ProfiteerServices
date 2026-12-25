-- Profiteer Services: your customers and what they paid. Saved per character.
--
-- Someone becomes a customer when a person from the orders list joins your group or trades with you. A trade with
-- anyone else counts when it shows what you did for them (see Service below). Money from any other trade is kept
-- but not counted: it could be a friend paying you back.
--
-- ProfiteerServicesCharDB.tips = {
--   list = oldest first, each { t = when it started, last = last seen, key, guid, name, color = class colour,
--     service = profession key | "portal" | "water" | "other", label = "Tailoring: Runecloth Bag",
--     vague = true for "Tailor wanted" or "Wants an invite", paid = copper, byHand = you marked it as paid,
--     other = not counted },
--   older = { [service] = { copper, customers } }, the totals of customers dropped from a full list }

local _, ns = ...

local Tips = {}
ns.Tips = Tips

local RECENT = 30 * 60         -- a trade this long after you last saw them is still about the same job
local TOGETHER = 4 * 60 * 60   -- the same while they're still in your group
local PORTAL_TIP = 10 * 60     -- a trade this long after your portal can be the tip for it
local MAX = 1000

local function IsSecret(v)
  return issecretvalue and issecretvalue(v) or false
end

local function Saved()
  local db = ns.charDB
  db.tips = db.tips or { list = {}, older = {} }
  return db.tips
end

-- What the window and the history show: your customers, or made-up ones during /pserv demo. Trades are always
-- recorded in your own.
local demo
local function Shown()
  return demo or Saved()
end

function Tips.SetDemo(list)
  demo = list and { list = list, older = {} } or nil
end

local function Changed()
  ns.List.UpdateTips()
  ns.History.Refresh()
end

function Tips.List() return Shown().list end

function Tips.HasPaid(job)
  return job.byHand or (job.paid or 0) > 0
end

function Tips.ServiceName(service)
  if service == "portal" then return "Portals" elseif service == "water" then return "Water" end
  local prof = ns.PROF_BY_KEY[service]
  return service ~= "mage" and prof and prof.name or "Other"
end

---------------------------------------------------------------------------
-- Customers
---------------------------------------------------------------------------
-- Their latest job from the last few hours.
local function Latest(key, guid)
  local list, now = Saved().list, time()
  for i = #list, 1, -1 do
    local job = list[i]
    if now - job.t > TOGETHER then return end
    if (guid and job.guid == guid) or (key and job.key == key) then return job end
  end
end
Tips.Latest = Latest

local function Current(key, guid)
  local job = Latest(key, guid)
  if job and (time() - job.last <= RECENT or ns.InGroup(key, guid)) then return job end
end

local function Add(job)
  local saved = Saved()
  job.t, job.last, job.paid = time(), time(), 0
  job.color = ns.ClassColor(job.guid)
  table.insert(saved.list, job)
  while #saved.list > MAX do
    local old = table.remove(saved.list, 1)
    if not old.other then
      local sum = saved.older[old.service] or { 0, 0 }
      saved.older[old.service] = { sum[1] + old.paid, sum[2] + 1 }
    end
  end
  return job
end

-- Someone from the orders list is now a customer. The same request again (they left and came back) is the same job.
function Tips.Start(order)
  local result = order.result
  local bare = result.kind == "invite" -- "inv": they didn't say what for
  local service = bare and "other" or result.prof == "mage" and result.kind or result.prof
  local vague = bare or result.kind == "generic" or (result.kind == "portal" and not result.spell) or nil
  local job = Latest(order.key, order.guid)
  if job and time() - job.last <= RECENT and not job.other and (bare
    or job.service == service and (job.label == result.label or vague)
    or job.vague and not Tips.HasPaid(job) and (job.service == service or job.service == "other")) then
    if not bare and (not vague or job.service ~= service) then
      job.service, job.label, job.vague = service, result.label, vague
    end
    job.last = time()
  else
    job = Add({ key = order.key, guid = order.guid, name = order.name, service = service, label = result.label,
      vague = vague })
  end
  order.job = job
  Changed()
  return job
end

function Tips.SetPaid(job, paid)
  job.byHand = paid or nil
  Changed()
end

function Tips.Count(job)
  job.other, job.service, job.label = nil, "other", "Other tip"
  Changed()
end

function Tips.Remove(job)
  local list = Shown().list
  for i = #list, 1, -1 do
    if list[i] == job then table.remove(list, i) end
  end
  for _, order in ipairs(ns.Orders.list) do
    if order.job == job then order.job = nil end
  end
  Changed()
end

-- When a period began: "today", "week" (today and the six days before), or nil for "all".
function Tips.Since(period)
  if period == "all" then return nil end
  local d = date("*t", time())
  return time({ year = d.year, month = d.month, day = d.day - (period == "week" and 6 or 0), hour = 0 })
end

-- Copper received, copper by service, customers, and how many haven't paid.
function Tips.Totals(period)
  local saved, since = Shown(), Tips.Since(period)
  local total, by, customers, unpaid = 0, {}, 0, 0
  if not since then
    for service, sum in pairs(saved.older) do
      total, customers, by[service] = total + sum[1], customers + sum[2], sum[1]
    end
  end
  for i = #saved.list, 1, -1 do
    local job = saved.list[i]
    if since and job.t < since then break end
    if not job.other then
      total, customers = total + job.paid, customers + 1
      by[job.service] = (by[job.service] or 0) + job.paid
      if not Tips.HasPaid(job) then unpaid = unpaid + 1 end
    end
  end
  return total, by, customers, unpaid
end

---------------------------------------------------------------------------
-- Trades. What was offered is read each time someone accepts: changing an offer takes the accepts back, so the
-- last reading is what changed hands. The game then says "Trade complete." just before or after the window closes.
---------------------------------------------------------------------------
local trade, portal
local ENCHANT_SLOT = 7

local PORTALS = {}
for _, cities in pairs(ns.CITIES) do
  for _, city in ipairs(cities) do PORTALS[city.spell] = "Portal: " .. city.name end
end

-- What the trade shows you did for them: an enchant in the "will not be traded" slot, or something you make.
local function Service()
  local enchant = select(6, GetTradeTargetItemInfo(ENCHANT_SLOT))
  if not IsSecret(enchant) and type(enchant) == "string" and enchant ~= "" and ns.Book.Has("enchanting") then
    return { service = "enchanting", label = "Enchanting: " .. ns.PlainText(enchant), enchant = true }
  end
  for slot = 1, ENCHANT_SLOT - 1 do
    local item = select(8, GetTradePlayerItemInfo(slot))
    if not IsSecret(item) and item then
      if ns.WATER_ITEMS[item] and ns.Book.Mage() then return { service = "water", label = "Mage water" } end
      local recipe = ns.Book.forMatch.byItem(item)
      if recipe then
        return { service = recipe.prof,
          label = ns.PROF_BY_KEY[recipe.prof].name .. ": " .. ns.Match.RecipeLabel(recipe) }
      end
    end
  end
end

local function Open()
  trade = nil
  local first, last = UnitFullName("NPC")
  local guid = UnitGUID("NPC")
  if IsSecret(first) or IsSecret(last) or type(first) ~= "string" or first == "" then return end
  local name = (last and last ~= "") and first .. " " .. last or first
  trade = { name = name, key = ns.NameKey(name), guid = not IsSecret(guid) and guid or nil }
end

local function ReadOffer()
  local got, gave = GetTargetTradeMoney(), GetPlayerTradeMoney()
  if IsSecret(got) or IsSecret(gave) then
    trade.money = nil
    return
  end
  trade.money = (tonumber(got) or 0) - (tonumber(gave) or 0)
  trade.did = Service()
end

local function Complete()
  local t = trade
  trade = nil
  if not t or not t.money then return end

  local did = t.did
  if not did and portal and time() - portal.t <= PORTAL_TIP and ns.InGroup(t.key, t.guid) then
    did = { service = "portal", label = portal.label }
  end
  local order = ns.Orders.Find(t.key)
  local job
  if order and order.status == "grouped" and order.job then
    job = order.job
  elseif order and not order.result.learn then
    job = Tips.Start(order)
  else
    job = Current(t.key, t.guid)
  end
  if not job then
    if t.money <= 0 and not (did and did.enchant) then return end
    job = Add({ key = t.key, guid = t.guid, name = t.name, service = did and did.service or "other",
      label = did and did.label or "Trade, not counted", other = not did or nil })
  elseif did and (job.other or (job.vague and (job.service == did.service or job.service == "other"))) then
    job.service, job.label, job.vague, job.other = did.service, did.label, nil, nil
  end
  job.paid = math.max(0, job.paid + t.money)
  job.last = time()
  Changed()
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "TRADE_SHOW", "TRADE_ACCEPT_UPDATE", "TRADE_CLOSED", "UI_INFO_MESSAGE" }) do
  ev:RegisterEvent(e)
end
ev:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
ev:SetScript("OnEvent", function(_, event, a, b, c)
  if event == "TRADE_SHOW" then
    Open()
  elseif event == "TRADE_ACCEPT_UPDATE" then
    if trade and (a == 1 or b == 1) then ReadOffer() end
  elseif event == "TRADE_CLOSED" then
    local closed = trade
    C_Timer.After(2, function() if trade == closed then trade = nil end end)
  elseif event == "UI_INFO_MESSAGE" then
    if trade and not IsSecret(b) and b == ERR_TRADE_COMPLETE then Complete() end
  elseif not IsSecret(c) and PORTALS[c] then
    portal = { t = time(), label = PORTALS[c] }
  end
end)

---------------------------------------------------------------------------
-- The tooltip of a player you point at
---------------------------------------------------------------------------
if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
  TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, function(tooltip, data)
    if tooltip ~= GameTooltip or not ns.charDB then return end
    local guid = data and data.guid
    if IsSecret(guid) or not guid then return end
    local job = Latest(nil, guid)
    if not job or job.other then return end
    local color = ns.Theme[Tips.HasPaid(job) and "paid" or "unpaid"]
    local text = job.paid > 0 and "Paid you " .. ns.UI.Coins(job.paid) or job.byHand and "Paid you" or "Hasn't paid you"
    tooltip:AddLine(text, color[1], color[2], color[3])
  end)
end
