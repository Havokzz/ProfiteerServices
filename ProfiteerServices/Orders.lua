-- Profiteer Services: the orders being shown, one per customer, newest first.
--
-- An order: { key, sender, guid, name, channel, msg, result (from Match.Classify), time = last heard,
--             zone / zoneTime / zoneFrom = "guild" | "friends" | "said" | nil (Where.lua),
--             status = nil | "invited" | "grouped",
--             lookedUp = true once a /who has found them, whispered = true once they've whispered you,
--             demo = true for /pserv demo,
--             job = their entry in Tips.lua once they're a customer }
-- The same table is kept when a customer posts again, so a row on screen always shows the current order.

local _, ns = ...

local Orders = { list = {} }
ns.Orders = Orders

local EXPIRE = 180      -- seconds an order stays when you haven't invited them
Orders.EXPIRE = EXPIRE
local MAX_ORDERS = 50
local dismissed = {}    -- [key .. label] = when you dismissed it, so the same post doesn't come straight back

---------------------------------------------------------------------------
-- Names. Forever characters have a first name and a surname. Chat gives "Bram Oak"; UnitFullName gives
-- the two parts as name and "realm"; some places join them with a hyphen. All of them give the same key.
---------------------------------------------------------------------------
local function IsSecret(v)
  return issecretvalue and issecretvalue(v) or false
end

function ns.NameKey(name)
  if IsSecret(name) or type(name) ~= "string" then return "" end
  return (name:lower():gsub("[%s%-]", ""))
end

function ns.DisplayName(name)
  return (name:gsub("%-", " "))
end

local function UnitKey(unit)
  local first, last = UnitFullName(unit)
  if IsSecret(first) or IsSecret(last) or type(first) ~= "string" then return "" end
  return ns.NameKey(first .. (last or ""))
end

local function IsUnit(unit, key, guid)
  local unitGUID = UnitGUID(unit)
  if guid and unitGUID and not IsSecret(guid) and not IsSecret(unitGUID) and guid == unitGUID then return true end
  return key ~= "" and UnitKey(unit) == key
end

function ns.IsPlayer(key, guid)
  return IsUnit("player", key, guid)
end

function ns.InGroup(key, guid)
  if not IsInGroup() then return false end
  local prefix, count = "party", 4
  if IsInRaid() then prefix, count = "raid", 40 end
  for i = 1, count do
    if UnitExists(prefix .. i) and IsUnit(prefix .. i, key, guid) then return true end
  end
  return false
end

---------------------------------------------------------------------------
-- The list
---------------------------------------------------------------------------
local function Changed(force)
  if ns.List then ns.List.Refresh(force) end
end

local function IndexOf(order)
  for i, o in ipairs(Orders.list) do
    if o == order then return i end
  end
end

function Orders.Find(key)
  for _, o in ipairs(Orders.list) do
    if o.key == key then return o end
  end
end

-- Adds an order, or updates the customer's existing one and moves it to the top. info has key, sender,
-- guid, channel, msg, reply (it answers your advert), result, zone, zoneTime, and time if it was heard earlier.
-- Returns the order and whether it's worth an alert, or nil if you dismissed the same request a moment ago.
function Orders.Add(info)
  local now = info.time or GetTime()
  local gone = dismissed[info.key .. "|" .. info.result.label]
  if gone and now - gone < EXPIRE then return nil end

  local o = Orders.Find(info.key)
  -- a portal you still have to learn doesn't replace something you can do for them
  if o and info.result.learn and not o.result.learn then return o, false end
  local alert = not info.result.learn -- and it doesn't interrupt you
  local wasHidden = o and ns.Where.IsHidden(o)
  if o then
    table.remove(Orders.list, IndexOf(o))
    local old = o.result
    -- a vaguer repeat ("any enchanters?") keeps the recipe they named before
    if old.recipe and not info.result.recipe and old.prof == info.result.prof then info.result = old end
    -- "any mage?" after "LF port to org" is still the port to org
    if old.spell and not old.learn and info.result.kind == "portal" and not info.result.spell then
      info.result = old
    end
    -- and "inv" after "org pls" is still the portal
    if info.result.kind == "invite" and not old.learn then info.result = old end
    alert = alert and (wasHidden or old.label ~= info.result.label)
  else
    o = { key = info.key, name = ns.DisplayName(info.sender) }
  end
  o.sender, o.guid, o.channel, o.msg, o.result = info.sender, info.guid, info.channel, info.msg, info.result
  o.time, o.demo, o.reply = now, info.demo, info.reply
  o.whispered = o.whispered or info.channel == "whisper"
  local zoneTime = info.zoneTime or now
  -- what they say doesn't replace what's been looked up
  local sure = o.zone and o.zoneFrom ~= "said" and info.zoneFrom == "said"
  if info.zone and not sure and zoneTime >= (o.zoneTime or 0) then
    o.zone, o.zoneTime, o.zoneFrom, o.whoFailed = info.zone, zoneTime, info.zoneFrom, nil
  end
  table.insert(Orders.list, 1, o)
  while #Orders.list > MAX_ORDERS do table.remove(Orders.list) end
  Changed()
  return o, alert and not ns.Where.IsHidden(o)
end

-- The ones to show, and how many are left out for not being where you are.
function Orders.Shown()
  local shown, hidden = {}, 0
  for _, o in ipairs(Orders.list) do
    if ns.Where.IsHidden(o) then hidden = hidden + 1 else shown[#shown + 1] = o end
  end
  return shown, hidden
end

-- Shows these made-up orders instead of yours, which come back with nil.
local aside
function Orders.SetDemo(orders)
  if orders then
    aside = {}
    for i, o in ipairs(Orders.list) do aside[i] = o end
  end
  wipe(Orders.list)
  for i, o in ipairs(orders or aside or {}) do Orders.list[i] = o end
  if not orders then
    aside = nil
    Orders.CheckGroup() -- people may have joined or left meanwhile
  end
end

function Orders.Remove(order)
  local i = IndexOf(order)
  if i then table.remove(Orders.list, i) end
end

function Orders.Dismiss(order)
  if not order.demo then dismissed[order.key .. "|" .. order.result.label] = GetTime() end
  Orders.Remove(order)
  Changed(true)
end

-- The blacklist is this add-on's own (the game's ignore list isn't touched) and shared by all your
-- characters: ProfiteerServicesDB.blacklist[name key] = "Bram Oak". Their requests are never shown.
function Orders.Blacklist(order)
  if not order.demo then
    ns.db.blacklist[order.key] = order.name
    ns.Print(("blacklisted %s. You can undo it in the settings."):format(order.name))
    ns.Options.Refresh()
  end
  Orders.Remove(order)
  Changed(true)
end

-- Adds someone by name, without a request of theirs. It has to be the full name, as every character has a surname:
-- "Bram" alone would never match anyone. Returns whether they're on the list now.
function Orders.BlacklistName(text)
  local name = ns.DisplayName(text):match("^%s*(.-)%s*$"):gsub("%s+", " ")
  if not name:find(" ") then
    ns.Print("type their full name, such as Bram Oak.")
    return false
  end
  name = name:gsub("[^ ]+", function(word) return word:sub(1, 1):upper() .. word:sub(2) end)
  local key = ns.NameKey(name)
  if ns.db.blacklist[key] then
    ns.Print(ns.db.blacklist[key] .. " is already on the blacklist.")
    return true
  end
  ns.db.blacklist[key] = name
  ns.Print("blacklisted " .. name .. ".")
  local order = Orders.Find(key)
  if order then
    Orders.Remove(order)
    Changed(true)
  end
  ns.Options.Refresh()
  return true
end

function Orders.Invite(order)
  if not order.demo then
    if IsInGroup() and C_PartyInfo.CanInvite and not C_PartyInfo.CanInvite() then
      ns.Print("only the group leader or an assistant can invite.")
      return
    end
    C_PartyInfo.InviteUnit(order.sender)
  end
  if order.status ~= "grouped" then order.status = "invited" end
  Changed()
end

-- Drops orders that have run out. Ones you've invited stay until you dismiss them.
function Orders.Prune()
  local now, removed = GetTime(), false
  for i = #Orders.list, 1, -1 do
    local o = Orders.list[i]
    if not o.status and not o.demo and now - o.time > EXPIRE then
      table.remove(Orders.list, i)
      removed = true
    end
  end
  for k, t in pairs(dismissed) do
    if now - t > EXPIRE then dismissed[k] = nil end
  end
  if removed then Changed() end
end

-- Customers who joined your group are marked, and ones who leave it again are done.
function Orders.CheckGroup()
  local changed = false
  for i = #Orders.list, 1, -1 do
    local o = Orders.list[i]
    if not o.demo then
      local inGroup = ns.InGroup(o.key, o.guid)
      if inGroup and o.status ~= "grouped" then
        o.status, changed = "grouped", true
        ns.Tips.Start(o)
      elseif not inGroup and o.status == "grouped" then
        if o.job then o.job.last = time() end
        table.remove(Orders.list, i)
        changed = true
      end
    end
  end
  if changed then Changed() end
end

-- A profession's recipes were just read, or you learned a portal: orders that were waiting for that are checked
-- again, and ones for something you can't make are dropped.
function Orders.Recheck()
  local changed = false
  for i = #Orders.list, 1, -1 do
    local o = Orders.list[i]
    if (o.result.unread or o.result.learn) and not o.demo then
      local result = ns.Match.Classify(o.msg, ns.Book.forMatch, o.reply)
      if result then
        o.result = result
      elseif not o.status then
        table.remove(Orders.list, i)
      end
      changed = true
    end
  end
  if changed then Changed() end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:RegisterEvent("GROUP_ROSTER_UPDATE")
local pending = false
ev:SetScript("OnEvent", function()
  if pending then return end
  pending = true
  C_Timer.After(1, function() -- the roster comes in bursts, and is briefly incomplete
    pending = false
    Orders.CheckGroup()
  end)
end)
