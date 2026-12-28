-- Profiteer Services: where a customer is.
--
-- Chat doesn't say. General is per zone and a yell only carries a short way, so someone heard there was in
-- your zone at that moment; that zone's name is kept, so the row turns orange if you then leave. Trade is shared
-- between cities, so there it's unknown, unless they're in your guild or a friend (the game's lists have their
-- zone) or they say so ("in org"), until you click the row, which runs a /who (the game only allows that from a
-- click).

local _, ns = ...

local Where = {}
ns.Where = Where

local KEEP = 600     -- seconds a /who answer, or what the guild and friends lists say, is good for
local TIMEOUT = 5    -- seconds to wait for the server (it limits how often you can /who)
local cache = {}     -- [name key] = { zone, time }
local pending        -- { order, key, answered }

local function IsSecret(v)
  return issecretvalue and issecretvalue(v) or false
end

function Where.MyZone()
  local z = GetRealZoneText()
  if IsSecret(z) or type(z) ~= "string" or z == "" then return nil end
  return z
end

---------------------------------------------------------------------------
-- Guild members and friends
---------------------------------------------------------------------------
-- The lists are only read, never asked for: C_GuildInfo.GuildRoster() from an add-on makes Forever show its
-- "blocked from an action" dialog. So they're as old as the last update the game sent, and that's the time kept.
local listTime = {} -- guild, friends = when the game last updated that list

-- Calls a game function; nothing comes back if it errors or hides any of its values.
local function Try(fn, ...)
  if type(fn) ~= "function" then return nil end
  local res = { pcall(fn, ...) }
  if not res[1] then return nil end
  for i = 2, 18 do
    if IsSecret(res[i]) then return nil end
  end
  return unpack(res, 2, 18) -- GetGuildRosterInfo's GUID is the 17th value
end

local function Same(name, guid, key, wantedGUID)
  if guid and wantedGUID and not IsSecret(guid) and guid == wantedGUID then return true end
  return key ~= "" and ns.NameKey(name) == key
end

local function Zone(z)
  if not IsSecret(z) and type(z) == "string" and z ~= "" then return z end
end

-- zone, when it was known, and which list said so; nil if they're in none of them.
local function FromLists(key, guid)
  -- Battle.net friends are kept up to date by the game
  local info = guid and C_BattleNet and Try(C_BattleNet.GetGameAccountInfoByGUID, guid)
  if type(info) == "table" and Zone(info.areaName) then return info.areaName, GetTime(), "friends" end
  local now = GetTime()
  if listTime.friends and now - listTime.friends < KEEP then
    for i = 1, tonumber((Try(C_FriendList and C_FriendList.GetNumFriends))) or 0 do
      local f = Try(C_FriendList.GetFriendInfoByIndex, i)
      if type(f) == "table" and not IsSecret(f.connected) and f.connected and Same(f.name, f.guid, key, guid) then
        if Zone(f.area) then return f.area, listTime.friends, "friends" end
        break
      end
    end
  end
  if listTime.guild and now - listTime.guild < KEEP and Try(IsInGuild) then
    for i = 1, tonumber((Try(GetNumGuildMembers))) or 0 do
      local name, _, _, _, _, zone, _, _, online, _, _, _, _, _, _, _, memberGUID = Try(GetGuildRosterInfo, i)
      -- the list has names as "Name-Realm", so the GUID decides
      if online and Same(name, memberGUID, key, guid) then
        if Zone(zone) then return zone, listTime.guild, "guild" end
        break
      end
    end
  end
end

-- The zone a new order's sender is in, when that was known, and the list it came from (if one did): from the
-- channel, or the newer of a recent /who and the guild and friends lists.
function Where.FromChannel(channel, key, guid)
  if channel == "general" or channel == "yell" then return Where.MyZone(), GetTime() end
  local zone, when, from = FromLists(key, guid)
  local c = cache[key]
  if c and GetTime() - c.time < KEEP and not (when and when > c.time) then return c.zone, c.time end
  return zone, when, from
end

-- The city they say they're in, by the game's own name for it, so it's the same as what your zone is called.
function Where.FromMessage(msg, result)
  local cities = ns.CITIES[UnitFactionGroup("player")]
  local city = cities and ns.Match.CityIn(msg, cities, result.kind == "portal")
  local info = city and C_Map.GetMapInfo(city.map)
  return info and Zone(info.name)
end

-- A list changed: rows with no zone yet, or a less certain one, are looked up in it again.
local function UpdateFromLists()
  for _, o in ipairs(ns.Orders.list) do
    if not o.demo and (not o.zone or o.zoneFrom) then
      local zone, when, from = FromLists(o.key, o.guid)
      if zone then o.zone, o.zoneTime, o.zoneFrom = zone, when, from end
    end
  end
  if ns.List then ns.List.Refresh() end
end

local lists = CreateFrame("Frame")
local LIST_EVENTS = { GUILD_ROSTER_UPDATE = "guild", FRIENDLIST_UPDATE = "friends", BN_FRIEND_INFO_CHANGED = "bnet" }
for event in pairs(LIST_EVENTS) do pcall(lists.RegisterEvent, lists, event) end
local listsPending = false
lists:SetScript("OnEvent", function(_, event)
  listTime[LIST_EVENTS[event]] = GetTime()
  if listsPending or #ns.Orders.list == 0 then return end
  listsPending = true
  C_Timer.After(1, function() -- they come in bursts
    listsPending = false
    UpdateFromLists()
  end)
end)

-- The major cities' maps: Stormwind, Orgrimmar, Ironforge, Thunder Bluff, Darnassus, Undercity.
local CITY_MAPS = { [1453] = true, [1454] = true, [1455] = true, [1456] = true, [1457] = true, [1458] = true }

-- Whether you're in a major city; nil while the game doesn't say (during a loading screen).
function Where.InCity()
  if IsInInstance and IsInInstance() then return false end
  local map = C_Map.GetBestMapForUnit("player")
  if IsSecret(map) or not map then return nil end
  for _ = 1, 5 do -- a part of a city has the city's map above it
    if CITY_MAPS[map] then return true end
    local info = C_Map.GetMapInfo(map)
    map = info and info.parentMapID
    if not map or map == 0 then break end
  end
  return false
end

-- "here", "away", "checking" or "unknown", and the text to show.
function Where.State(order)
  if not order.zone then
    if pending and pending.order == order then return "checking", "..." end
    return "unknown", "?"
  end
  -- a location already found stays up while it's looked up again
  local mine = Where.MyZone()
  if mine and mine:lower() == order.zone:lower() then return "here", order.zone end
  return "away", order.zone
end

-- Whether a request is left out of the list because they're somewhere else, or we don't know where. Not once you've
-- invited them or looked them up yourself (it would vanish under your click). Someone who whispered you is only left
-- out if we know they're elsewhere: they came to you, and a whisper never says from where.
function Where.IsHidden(order)
  if order.demo or order.status or order.lookedUp then return false end
  if ns.db[order.result.prof == "mage" and "awayPortals" or "awayCrafts"] then return false end
  if not order.zone then return not order.whispered end
  return Where.MyZone() ~= nil and Where.State(order) == "away" -- there's no zone during a loading screen
end

---------------------------------------------------------------------------
-- /who
---------------------------------------------------------------------------
-- The game's own who lists open themselves when results arrive, so they don't listen while ours is out.
local LISTENERS = { "FriendsFrame", "LFGWhoListFrame" }
local muted = {}

local function Mute()
  for _, name in ipairs(LISTENERS) do
    local f = _G[name]
    if f and f.IsEventRegistered and f:IsEventRegistered("WHO_LIST_UPDATE") then
      f:UnregisterEvent("WHO_LIST_UPDATE")
      muted[f] = true
    end
  end
  if C_FriendList.SetWhoToUi then pcall(C_FriendList.SetWhoToUi, true) end -- results as an event, not chat lines
end

local function Unmute()
  if pending then return end -- another lookup has started
  for f in pairs(muted) do f:RegisterEvent("WHO_LIST_UPDATE") end
  wipe(muted)
  if C_FriendList.SetWhoToUi and not (WhoFrame and WhoFrame:IsVisible()) then
    pcall(C_FriendList.SetWhoToUi, false)
  end
end

local ev = CreateFrame("Frame")

local function Finish(zone, failed)
  local p = pending
  if not p then return end
  pending = nil
  ev:UnregisterEvent("WHO_LIST_UPDATE")
  if zone then
    p.order.zone, p.order.zoneTime, p.order.whoFailed, p.order.zoneFrom = zone, GetTime(), nil, nil
    p.order.lookedUp = true
    cache[p.key] = { zone = zone, time = GetTime() }
  else
    p.order.whoFailed = failed
  end
  C_Timer.After(0, Unmute) -- not until this event has gone round, or the game's lists still get it
  if ns.List then ns.List.UpdateRows() end
end

-- Looks a customer up. Call it from a click.
function Where.Check(order)
  if pending then return end
  if order.demo then
    order.zone, order.zoneTime = "Ironforge", GetTime()
    if ns.List then ns.List.UpdateRows() end
    return
  end
  if not (C_FriendList and C_FriendList.SendWho) then return end
  local p = { order = order, key = order.key }
  pending = p
  Mute()
  ev:RegisterEvent("WHO_LIST_UPDATE")
  -- the exact full name, the way the game does it when you shift-click a name in chat. (Searching by part of a
  -- name finds too many people for a short one like "Al Bo".)
  local name = order.sender
  if C_NameUtil and C_NameUtil.ReplaceSurnameSeparatorWithLinkSeparator then
    name = C_NameUtil.ReplaceSurnameSeparatorWithLinkSeparator(name) or name
  end
  local origin = Enum and Enum.SocialWhoOrigin and Enum.SocialWhoOrigin.Social or nil
  local ok, err = pcall(C_FriendList.SendWho, (WHO_TAG_EXACT or "x-") .. name, origin)
  if not ok then
    ns.Debug("/who failed: " .. tostring(err))
    Finish(nil, "the game didn't allow the lookup")
    return
  end
  if ns.List then ns.List.UpdateRows() end
  C_Timer.After(TIMEOUT, function()
    if pending == p then
      Finish(nil, p.answered and "not found, they may have logged off" or "no answer, try again in a few seconds")
    end
  end)
end

ev:SetScript("OnEvent", function()
  if not pending then return end
  for i = 1, C_FriendList.GetNumWhoResults() or 0 do
    local info = C_FriendList.GetWhoInfo(i)
    if info and ns.NameKey(info.fullName) == pending.key and not IsSecret(info.area)
      and info.area and info.area ~= "" then
      Finish(info.area)
      return
    end
  end
  pending.answered = true -- could be the answer to another /who, so keep waiting until the timeout
end)
