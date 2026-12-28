-- Profiteer Services: saved variables, chat listening and /pserv.
--
-- Orders found in General, Trade and Yell go in the list window (Orders.lua, List.lua). Lines that looked
-- like they were for you but were dropped go in a near-miss log (/pserv log), so the word lists can be tuned
-- on real Forever chat.

local ADDON_NAME, ns = ...

local PREFIX = "|cffffb347Profiteer Services|r: "
function ns.Print(msg)
  DEFAULT_CHAT_FRAME:AddMessage(PREFIX .. tostring(msg))
end
function ns.Debug(msg)
  if ns.db and ns.db.debug then ns.Print("|cff888888" .. tostring(msg) .. "|r") end
end

local function IsSecret(v)
  return issecretvalue and issecretvalue(v) or false
end

local defaults = {
  general = true,  -- watch General
  trade = true,    -- watch Trade
  yell = true,     -- watch Yell
  whisper = true,  -- watch whispers
  awayCrafts = true,   -- show profession requests from other or unknown places
  awayPortals = false, -- the same for portals and water, which only help someone where you are
  generic = true,  -- show "Enchanter wanted" requests that name no item
  sound = true,
  soundKey = "whisper", -- which of ns.SOUNDS
  city = true,     -- close the window when you leave a major city
  minimized = false, -- the window is only its title bar
  log = {},        -- near misses, newest last
  tutorial = false, -- whether it has been shown
  blacklist = {},  -- [name key] = name, players whose requests are never shown
}
local LOG_SIZE = 100

ns.CHANNELS = { "general", "trade", "yell", "whisper" }
ns.CHANNEL_LABEL = { general = "General", trade = "Trade", yell = "Yell", whisper = "Whispers" }
local CHANNEL_LABEL = ns.CHANNEL_LABEL

BINDING_NAME_PROFITEERSERVICES_TOGGLE = "Show or hide the orders window"

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------
-- chat links shown as their [Name], for the log and for printing a line back
local function PlainText(msg)
  msg = msg:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:|]*:", ""):gsub("|r", "")
  msg = msg:gsub("|H[^|]+|h(%[[^%]]*%])|h", "%1")
  return msg
end
ns.PlainText = PlainText

-- "ffc79c6e" for a warrior, from the GUID chat events carry; nil if the game won't say.
local function ClassColor(guid)
  if type(guid) ~= "string" or IsSecret(guid) or guid == "" or not GetPlayerInfoByGUID then return nil end
  local ok, _, class = pcall(GetPlayerInfoByGUID, guid)
  if not ok or type(class) ~= "string" or IsSecret(class) then return nil end
  local c = (C_ClassColor and C_ClassColor.GetClassColor and C_ClassColor.GetClassColor(class))
    or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[class])
  if not c then return nil end
  if c.colorStr then return c.colorStr end
  if c.GenerateHexColor then return c:GenerateHexColor() end
end
ns.ClassColor = ClassColor

-- Which of our channels a CHAT_MSG_CHANNEL is: "general", "trade", or nil.
local function ChannelKind(baseName, zoneChannelID)
  if type(baseName) == "string" and not IsSecret(baseName) then
    local b = baseName:lower()
    if b:find("^general") then return "general" end
    if b:find("^trade") then return "trade" end
  end
  if zoneChannelID == 1 then return "general" end
  if zoneChannelID == 2 then return "trade" end
end
ns.ChannelKind = ChannelKind

---------------------------------------------------------------------------
-- Handling a chat line
---------------------------------------------------------------------------
local function AddNearMiss(channel, sender, msg, reason)
  local log = ns.db.log
  local entry = { ch = channel, who = ns.DisplayName(sender), msg = PlainText(msg):gsub("%s+$", ""), n = 1 }
  -- the same line again moves to the end and is counted
  for i = #log, 1, -1 do
    if log[i].who == entry.who and log[i].msg == entry.msg then
      entry.n = (table.remove(log, i).n or 1) + 1
      break
    end
  end
  entry.t, entry.why = time(), reason
  log[#log + 1] = entry
  while #log > LOG_SIZE do table.remove(log, 1) end
end

-- Logs from before repeats were counted: each line is kept once.
local function TidyLog()
  local seen, kept = {}, {}
  for i = #ns.db.log, 1, -1 do
    local e = ns.db.log[i]
    e.msg = PlainText(e.msg):gsub("%s+$", "")
    local id = e.who .. "|" .. e.msg
    if seen[id] then
      seen[id].n = (seen[id].n or 1) + (e.n or 1)
    else
      seen[id] = e
      table.insert(kept, 1, e)
    end
  end
  ns.db.log = kept
end

-- The game's own sounds, so there are no files to ship.
ns.SOUNDS = {
  { key = "whisper", name = "Whisper", kit = 3081 },
  { key = "coins", name = "Coins", kit = 120 },
  { key = "auction", name = "Auction house", kit = 5274 },
  { key = "quest", name = "Quest done", kit = 878 },
  { key = "ping", name = "Map ping", kit = 3175 },
  { key = "ready", name = "Ready check", kit = 8960 },
  { key = "raid", name = "Raid warning", kit = 8959 },
}

function ns.Sound()
  for _, s in ipairs(ns.SOUNDS) do
    if s.key == ns.db.soundKey then return s end
  end
  return ns.SOUNDS[1]
end

-- Cuts off the one before, so trying several in a row doesn't pile them up.
local lastSound
function ns.PlayAlert()
  if lastSound then StopSound(lastSound) end
  local _, handle = PlaySound(ns.Sound().kit, "Master")
  lastSound = handle
end

local function Alert()
  if ns.List.quiet then return end -- you've left the city
  ns.List.Alert()
  if ns.db.sound then ns.PlayAlert() end
end

-- Paused: nothing is tracked, so the window doesn't open by itself. It lasts through a /reload (it's saved) and
-- ends when this character logs in again, or with /pserv resume.
function ns.Paused()
  return ns.charDB and ns.charDB.paused or false
end

function ns.SetPaused(paused)
  if paused == ns.Paused() then
    ns.Print(paused and "already paused. To start again: /pserv resume" or "already tracking.")
    return
  end
  ns.charDB.paused = paused or nil
  ns.Print(paused and "paused until you log in again. To start sooner: /pserv resume" or "tracking requests again.")
  ns.List.UpdatePause()
  ns.List.Refresh(true)
end

-- time: when it was heard, if that was earlier
function ns.HandleChat(channel, msg, sender, guid, time)
  if ns.Paused() or ns.demo then return end
  if IsSecret(msg) or IsSecret(sender) then return end -- Forever hides chat text inside instances
  if type(msg) ~= "string" or type(sender) ~= "string" or sender == "" then return end
  if IsSecret(guid) then guid = nil end
  local key = ns.NameKey(sender)
  if ns.IsPlayer(key, guid) then
    if channel ~= "whisper" then ns.Advert.Heard(msg) end
    return
  end
  if not ns.db[channel] or ns.InGroup(key, guid) or ns.db.blacklist[key] then return end
  if ns.Tutorial.Hold(channel, msg, sender, guid) then return end

  local reply = channel == "whisper" and ns.Advert.IsFresh()
  local result, reason, forYou = ns.Match.Classify(msg, ns.Book.forMatch, reply)
  if result then
    if result.kind == "generic" and not ns.db.generic then return end
    local zone, zoneTime, zoneFrom = ns.Where.FromChannel(channel, key, guid)
    if not zone then
      zone = ns.Where.FromMessage(msg, result)
      zoneFrom = zone and "said"
    end
    local _, alert = ns.Orders.Add({ key = key, sender = sender, guid = guid, channel = channel, msg = msg,
      time = time, reply = reply, result = result, zone = zone, zoneTime = zoneTime, zoneFrom = zoneFrom })
    if alert then Alert() end
  elseif forYou and (reply or channel ~= "whisper") then -- your other whispers are none of the log's business
    AddNearMiss(channel, sender, msg, reason)
  end
end

-- /pserv demo: made-up requests and customers, for a look around or a screenshot. Your own are put aside and
-- chat isn't read until you type it again (or /reload). Nothing made up is saved, and the rows' buttons don't
-- invite, whisper or look anyone up.
local CLASS = { mage = "ff3fc7eb", warrior = "ffc69b6d", priest = "ffffffff", rogue = "fffff468", druid = "ffff7c0a",
                hunter = "ffaad372", warlock = "ff8788ee" }

local function DemoCustomers(cities)
  local MINUTE, DAY = 60, 24 * 60 * 60
  local list = {}
  -- how long ago, name, class, service, label, gold, silver
  for _, d in ipairs({
    { 24 * DAY, "Orla Finch", "druid", "enchanting", "Enchanting: Weapon - Crusader", 12, 0 },
    { 19 * DAY, "Tobin Marsh", "rogue", "portal", "Portal: " .. cities[2].name, 1, 0 },
    { 12 * DAY, "Greta Hollow", "priest", "tailoring", "Tailoring: Mooncloth Bag", 15, 0 },
    { 5 * DAY, "Pell Ashdown", "hunter", "enchanting", "Enchanting: Boots - Speed", 5, 0 },
    { 4 * DAY, "Wren Copper", "warlock", "water", "Mage water", 0, 80 },
    { 3 * DAY, "Dory Quill", "warrior", "portal", "Portal: " .. cities[1].name, 2, 0 },
    { DAY, "Hamish Reed", "druid", "tailoring", "Tailoring: Runecloth Bag", 3, 50 },
    { 95 * MINUTE, "Lottie Vane", "priest", "enchanting", "Enchanting: Weapon - Crusader", 10, 0 },
    { 70 * MINUTE, "Corwin Pike", "warlock", "portal", "Portal: " .. cities[2].name, 1, 50 },
    { 52 * MINUTE, "Isla Thorne", "rogue", "portal", "Portal: " .. cities[1].name, 0, 0 },
    { 38 * MINUTE, "Rufus Bell", "hunter", "tailoring", "Tailoring: Runecloth Bag", 4, 25 },
    { 21 * MINUTE, "Maeve Stone", "druid", "water", "Mage water", 1, 0 },
    { 6 * MINUTE, "Edda Frost", "priest", "blacksmithing", "Blacksmithing: Thorium Shield Spike", 7, 50 },
    { 3 * MINUTE, "Jonas Wick", "warrior", "tailoring", "Tailoring: Runecloth Bag", 0, 0 },
  }) do
    local t = time() - d[1]
    if d[1] < DAY then t = math.max(t, ns.Tips.Since("today")) end -- just after midnight they're still today's
    list[#list + 1] = { t = t, last = t, key = "demo:" .. d[2], name = d[2], color = CLASS[d[3]], service = d[4],
      label = d[5], paid = d[6] * 10000 + d[7] * 100, demo = true }
  end
  return list
end

local function DemoOrders(cities, customers)
  local here = ns.Where.MyZone()
  local to = here == cities[1].name and cities[2] or cities[1] -- not a portal to where you are
  local function ItemIcon(item) return C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(item) or nil end
  local function Craft(prof, label, id, item)
    return { prof = prof, kind = "named", label = label,
             recipe = { id = id, item = item, icon = item and ItemIcon(item) } }
  end
  local list = {}
  -- how long ago, name, class, channel, message, zone, result, their entry in the history
  for _, d in ipairs({
    { 9, "Nell Harrow", "warrior", "whisper", to.name:lower() .. " pls", here,
      { prof = "mage", kind = "portal", spell = to.spell, label = "Portal: " .. to.name } },
    { 34, "Silas Moor", "rogue", "trade", "LF enchanter Crusader, have mats, tip 10g", nil,
      Craft("enchanting", "Enchanting: Weapon - Crusader", 20034) },
    { 71, "Ivy Larkin", "druid", "general", "any mage for portal to " .. cities[3].name:lower() .. "?", to.name,
      { prof = "mage", kind = "portal", spell = cities[3].spell, learn = { "Portal: " .. cities[3].name },
        label = "Portal: " .. cities[3].name } },
    { 180, "Jonas Wick", "warrior", "trade", "WTB [Runecloth Bag] x2, my mats", here,
      Craft("tailoring", "Tailoring: Runecloth Bag", 18405, 14046), customers[#customers] },
    { 245, "Edda Frost", "priest", "trade", "need a BS for [Thorium Shield Spike]", here,
      Craft("blacksmithing", "Blacksmithing: Thorium Shield Spike", 16623, 12645), customers[#customers - 1] },
  }) do
    list[#list + 1] = { key = "demo:" .. d[2], name = d[2], sender = d[2], color = CLASS[d[3]], channel = d[4],
      msg = d[5], zone = d[6], zoneTime = GetTime() - d[1], result = d[7], job = d[8], status = d[8] and "grouped",
      time = GetTime() - d[1], demo = true }
  end
  return list
end

function ns.ToggleDemo()
  ns.Tutorial.Stop()
  ns.demo = not ns.demo
  local customers, orders
  if ns.demo then
    local cities = ns.CITIES[UnitFactionGroup("player")] or ns.CITIES.Horde
    customers = DemoCustomers(cities)
    orders = DemoOrders(cities, customers)
  end
  ns.Tips.SetDemo(customers)
  ns.Orders.SetDemo(orders)
  ns.List.Show()
  ns.List.Refresh(true)
  ns.List.UpdateTips()
  ns.History.Refresh()
  ns.Options.Refresh()
  ns.Print(ns.demo
    and "demo on: everything shown is made up, and chat isn't being read. Type /pserv demo again to end it."
    or "demo off: your own requests and history are back.")
end

---------------------------------------------------------------------------
-- Status and commands
---------------------------------------------------------------------------
local function Status()
  local mine = ns.Book.Mine(true)
  local lines = {}
  for _, p in ipairs(ns.PROFS) do
    if mine[p.key] then
      if ns.Book.Scanned(p.key) then
        lines[#lines + 1] = ("  %s: %d recipes read"):format(p.name, ns.Book.Count(p.key))
      else
        lines[#lines + 1] = ("  %s: |cffff9933open its window once so I know your recipes|r"):format(p.name)
      end
    end
  end
  local mage = ns.Book.Mage()
  if mage then
    local learned, missing = {}, {}
    for _, city in ipairs(ns.CITIES[mage.faction] or {}) do
      local list = mage.known[city.name] and learned or (mage.level >= city.level and missing) or nil
      if list then list[#list + 1] = city.name end
    end
    if #learned > 0 then lines[#lines + 1] = "  Portals: " .. table.concat(learned, ", ") end
    if #missing > 0 then
      lines[#lines + 1] = "  Portals: |cffff9933not learned yet: " .. table.concat(missing, ", ") .. "|r"
    end
    if mage.water then lines[#lines + 1] = "  Level 55 water" end
  end
  if #lines == 0 then
    ns.Print("no crafting professions on this character, so there's nothing to watch for.")
    return
  end
  if ns.Paused() then ns.Print("|cffff9933paused|r. To start again: /pserv resume") end
  local watching = {}
  for _, ch in ipairs(ns.CHANNELS) do
    if ns.db[ch] then watching[#watching + 1] = CHANNEL_LABEL[ch] end
  end
  ns.Print("watching " .. (#watching > 0 and table.concat(watching, ", ") or "nothing") .. " for:")
  for _, l in ipairs(lines) do DEFAULT_CHAT_FRAME:AddMessage(l) end
end

function ns.UnreadReminder()
  if ns.Tutorial.On() then return end -- it says so itself
  local unread = ns.Book.Unread()
  if #unread > 0 then
    ns.Print("open your " .. table.concat(unread, ", ") .. " window once so I can read your recipes. "
      .. "Until then I still spot \"LF enchanter\" style requests.")
  end
end

local function ShowLog(arg)
  local log = ns.db.log
  if arg == "clear" then
    wipe(log)
    ns.Print("near-miss log cleared.")
    return
  end
  if #log == 0 then
    ns.Print("no near misses yet: nothing for your services has been dropped.")
    return
  end
  local count = tonumber(arg) or 15
  ns.Print(("last %d of %d lines that sounded like they were for you but were dropped:")
    :format(math.min(count, #log), #log))
  for i = math.max(1, #log - count + 1), #log do
    local e = log[i]
    DEFAULT_CHAT_FRAME:AddMessage(("  |cff888888%s %s|r %s: \"%s\" |cffff9933(%s)|r%s"):format(
      date("%H:%M", e.t), CHANNEL_LABEL[e.ch] or e.ch, e.who, e.msg, e.why, (e.n or 1) > 1 and " x" .. e.n or ""))
  end
end

-- /pserv blacklist, /pserv blacklist add Bram Oak, /pserv blacklist remove Bram Oak
local function Blacklist(arg)
  local list = ns.db.blacklist
  local action, who = arg:match("^(%S+)%s*(.*)$")
  if action and action:lower() == "add" and who ~= "" then
    ns.Orders.BlacklistName(who)
    return
  elseif action and action:lower() == "remove" and who ~= "" then
    local key = ns.NameKey(who)
    if list[key] then
      ns.Print("removed " .. list[key] .. " from the blacklist.")
      list[key] = nil
      ns.Options.Refresh()
    else
      ns.Print(who .. " isn't on the blacklist.")
    end
    return
  end
  local names = {}
  for _, name in pairs(list) do names[#names + 1] = name end
  if #names == 0 then
    ns.Print("nobody is blacklisted. Right-click a request, or type /pserv blacklist add <full name>")
    return
  end
  table.sort(names)
  ns.Print("blacklisted: " .. table.concat(names, ", ") .. ". To change it: /pserv blacklist add | remove <full name>")
end

local function Toggle(key)
  ns.db[key] = not ns.db[key]
  local labels = { general = "Watching General", trade = "Watching Trade", yell = "Watching Yell",
                   whisper = "Watching whispers",
                   awayCrafts = "Showing profession requests from other or unknown cities",
                   awayPortals = "Showing portal and water requests from other or unknown cities",
                   generic = "Showing requests that name no item", sound = "Sound on a new order",
                   city = "Closing the window when you leave a city" }
  ns.Print(labels[key] .. ": " .. (ns.db[key] and "|cff40c040on|r" or "|cffff4040off|r"))
  if key == "city" then ns.List.quiet = false end
  ns.List.Refresh(true)
  ns.Options.Refresh()
end

SLASH_PROFITEERSERVICES1 = "/pserv"
SlashCmdList.PROFITEERSERVICES = function(input)
  input = input or ""
  local cmd, rest = input:match("^%s*(%S*)%s*(.-)%s*$")
  cmd = (cmd or ""):lower()
  if cmd == "" then
    ns.List.Toggle()
  elseif cmd == "settings" or cmd == "options" then
    ns.Options.Toggle()
  elseif cmd == "history" then
    if rest == "" then ns.History.Toggle() else ns.History.Show(rest) end
  elseif cmd == "status" then
    Status()
  elseif cmd == "pause" then
    ns.SetPaused(true)
  elseif cmd == "resume" then
    ns.SetPaused(false)
  elseif cmd == "demo" then
    ns.ToggleDemo()
  elseif cmd == "tutorial" then
    ns.Tutorial.Start()
  elseif cmd == "reset" then
    ns.List.ResetPosition()
  elseif cmd == "test" then
    if rest == "" then
      ns.Print("type a chat line after /pserv test, e.g. /pserv test LF enchanter crusader (shift-click links in too).")
      return
    end
    local result, reason = ns.Match.Classify(rest, ns.Book.forMatch)
    if result then
      ns.Print("|cff40c040order|r: " .. result.label .. (result.unread and " (recipes not read yet)" or "")
        .. (result.learn and " (greyed out: learn " .. table.concat(result.learn, " or ") .. " first)" or ""))
    else
      ns.Print("|cffff9933not an order|r: " .. reason)
    end
  elseif cmd == "blacklist" then
    Blacklist(rest)
  elseif cmd == "log" then
    ShowLog(rest:lower())
  elseif cmd == "general" or cmd == "trade" or cmd == "yell" or cmd == "whisper" or cmd == "generic" or cmd == "sound"
    or cmd == "city" then
    Toggle(cmd)
  elseif cmd == "awaycrafts" or cmd == "awayportals" then
    Toggle(cmd == "awaycrafts" and "awayCrafts" or "awayPortals")
  elseif cmd == "debug" then
    ns.db.debug = not ns.db.debug
    ns.Print("debug " .. (ns.db.debug and "on" or "off"))
  else
    ns.Print("commands:")
    for _, l in ipairs({
      "  /pserv - show or hide the orders window",
      "  /pserv settings - your advert, what to watch and the blacklist",
      "  /pserv history [name] - your tips, and who has paid",
      "  /pserv pause | resume - stop tracking until your next login, or start again now",
      "  /pserv status - your professions and what's being watched",
      "  /pserv tutorial - what everything in the window does",
      "  /pserv demo - made-up requests and customers, for a look around; again to end it",
      "  /pserv reset - put the window back in the middle",
      "  /pserv test <line> - check what a chat line would count as",
      "  /pserv log [number|clear] - lines for your professions that were dropped, and why",
      "  /pserv blacklist [add | remove <full name>] - players whose requests are never shown",
      "  /pserv general | trade | yell | whisper - watch that channel or not",
      "  /pserv awaycrafts | awayportals - show those requests from other cities too, or not",
      "  /pserv generic - show requests that name no item (\"Enchanter wanted\") or not",
      "  /pserv sound - sound on a new order",
      "  /pserv city - close the window when you leave a city or not",
    }) do DEFAULT_CHAT_FRAME:AddMessage(l) end
  end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")

ev:SetScript("OnEvent", function(_, event, ...)
  if event == "CHAT_MSG_CHANNEL" then
    local msg, sender, _, _, _, _, zoneChannelID, _, baseName, _, _, guid = ...
    local kind = ChannelKind(baseName, zoneChannelID)
    if kind then ns.HandleChat(kind, msg, sender, guid) end
  elseif event == "CHAT_MSG_YELL" or event == "CHAT_MSG_WHISPER" then
    local msg, sender, _, _, _, _, _, _, _, _, _, guid = ...
    ns.HandleChat(event == "CHAT_MSG_YELL" and "yell" or "whisper", msg, sender, guid)
  elseif event == "ADDON_LOADED" and ... == ADDON_NAME then
    ProfiteerServicesDB = ProfiteerServicesDB or {}
    for k, v in pairs(defaults) do
      if ProfiteerServicesDB[k] == nil then
        ProfiteerServicesDB[k] = type(v) == "table" and {} or v
      end
    end
    ProfiteerServicesCharDB = ProfiteerServicesCharDB or {}
    ns.db = ProfiteerServicesDB
    ns.charDB = ProfiteerServicesCharDB
    TidyLog()
  elseif event == "PLAYER_ENTERING_WORLD" then
    -- a real login ends a pause; a /reload or a loading screen doesn't
    local initialLogin = ...
    if initialLogin and ns.charDB then
      ns.charDB.paused = nil
      ns.List.UpdatePause()
    end
  elseif event == "PLAYER_LOGIN" then
    pcall(ev.RegisterEvent, ev, "CHAT_MSG_CHANNEL")
    pcall(ev.RegisterEvent, ev, "CHAT_MSG_YELL")
    pcall(ev.RegisterEvent, ev, "CHAT_MSG_WHISPER")
    C_Timer.NewTicker(1, ns.List.Tick)
    C_Timer.After(8, ns.UnreadReminder)
  end
end)
