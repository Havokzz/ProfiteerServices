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
  generic = true,  -- show "Enchanter wanted" requests that name no item
  sound = true,
  log = {},        -- near misses, newest last
  blacklist = {},  -- [name key] = name, players whose requests are never shown
}
local LOG_SIZE = 100

ns.CHANNELS = { "general", "trade", "yell" }
ns.CHANNEL_LABEL = { general = "General", trade = "Trade", yell = "Yell" }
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

local function Alert()
  ns.List.Alert()
  if ns.db.sound then PlaySound(SOUNDKIT and SOUNDKIT.TELL_MESSAGE or 3081, "Master") end
end

function ns.HandleChat(channel, msg, sender, guid)
  if IsSecret(msg) or IsSecret(sender) then return end -- Forever hides chat text inside instances
  if type(msg) ~= "string" or type(sender) ~= "string" or sender == "" then return end
  if IsSecret(guid) then guid = nil end
  local key = ns.NameKey(sender)
  if ns.IsPlayer(key, guid) or ns.InGroup(key, guid) or ns.db.blacklist[key] then return end

  local result, reason, forYou = ns.Match.Classify(msg, ns.Book.forMatch)
  if result then
    if result.kind == "generic" and not ns.db.generic then return end
    local zone, zoneTime, zoneFrom = ns.Where.FromChannel(channel, key, guid)
    local _, alert = ns.Orders.Add({ key = key, sender = sender, guid = guid, channel = channel, msg = msg,
      result = result, zone = zone, zoneTime = zoneTime, zoneFrom = zoneFrom })
    if alert then Alert() end
  elseif forYou then
    AddNearMiss(channel, sender, msg, reason)
  end
end

-- /pserv demo: a few made-up orders, to see the window without waiting for real ones. Their buttons
-- don't invite, whisper or look anyone up.
local function Demo()
  local mine = ns.Where.MyZone()
  local samples = {
    { "Demo Tailor", "trade", "LF tailor for a bag, have mats", "tailoring", "Tailor wanted" },
    { "Demo Smith", "trade", "WTB blacksmith for a sword, tip 5g", "blacksmithing", "Blacksmith wanted", "Ironforge" },
    { "Demo Enchanter", "general", "LF enchanter crusader, my mats", "enchanting", "Enchanting: Weapon - Crusader", mine },
  }
  for _, d in ipairs(samples) do
    ns.Orders.Add({ key = "demo:" .. d[1], sender = d[1], channel = d[2], msg = d[3], zone = d[6], demo = true,
      result = { prof = d[4], kind = "generic", label = d[5] } })
  end
  Alert()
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
  local watching = {}
  for _, ch in ipairs(ns.CHANNELS) do
    if ns.db[ch] then watching[#watching + 1] = CHANNEL_LABEL[ch] end
  end
  ns.Print("watching " .. (#watching > 0 and table.concat(watching, ", ") or "nothing") .. " for:")
  for _, l in ipairs(lines) do DEFAULT_CHAT_FRAME:AddMessage(l) end
end

local function UnreadReminder()
  local unread = {}
  for _, p in ipairs(ns.PROFS) do
    if ns.Book.Has(p.key) and not ns.Book.Scanned(p.key) then unread[#unread + 1] = p.name end
  end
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
  ns.Print(("last %d of %d lines that sounded like they were for you but were dropped:"):format(math.min(count, #log), #log))
  for i = math.max(1, #log - count + 1), #log do
    local e = log[i]
    DEFAULT_CHAT_FRAME:AddMessage(("  |cff888888%s %s|r %s: \"%s\" |cffff9933(%s)|r%s"):format(
      date("%H:%M", e.t), CHANNEL_LABEL[e.ch] or e.ch, e.who, e.msg, e.why, (e.n or 1) > 1 and " x" .. e.n or ""))
  end
end

-- /pserv blacklist, /pserv blacklist remove Bram Oak
local function Blacklist(arg)
  local list = ns.db.blacklist
  local action, who = arg:match("^(%S+)%s*(.*)$")
  if action and action:lower() == "remove" and who ~= "" then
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
    ns.Print("nobody is blacklisted. Right-click a request to blacklist the player.")
    return
  end
  table.sort(names)
  ns.Print("blacklisted: " .. table.concat(names, ", ") .. ". To remove one: /pserv blacklist remove <name>")
end

local function Toggle(key)
  ns.db[key] = not ns.db[key]
  local labels = { general = "Watching General", trade = "Watching Trade", yell = "Watching Yell",
                   generic = "Showing requests that name no item", sound = "Sound on a new order" }
  ns.Print(labels[key] .. ": " .. (ns.db[key] and "|cff40c040on|r" or "|cffff4040off|r"))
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
  elseif cmd == "status" then
    Status()
  elseif cmd == "demo" then
    Demo()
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
  elseif cmd == "general" or cmd == "trade" or cmd == "yell" or cmd == "generic" or cmd == "sound" then
    Toggle(cmd)
  elseif cmd == "debug" then
    ns.db.debug = not ns.db.debug
    ns.Print("debug " .. (ns.db.debug and "on" or "off"))
  else
    ns.Print("commands:")
    for _, l in ipairs({
      "  /pserv - show or hide the orders window",
      "  /pserv settings - your advert, what to watch and the blacklist",
      "  /pserv status - your professions and what's being watched",
      "  /pserv demo - show some made-up orders",
      "  /pserv reset - put the window back in the middle",
      "  /pserv test <line> - check what a chat line would count as",
      "  /pserv log [number|clear] - lines for your professions that were dropped, and why",
      "  /pserv blacklist [remove <name>] - players whose requests are never shown",
      "  /pserv general | trade | yell - watch that channel or not",
      "  /pserv generic - show requests that name no item (\"Enchanter wanted\") or not",
      "  /pserv sound - sound on a new order",
    }) do DEFAULT_CHAT_FRAME:AddMessage(l) end
  end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")

ev:SetScript("OnEvent", function(_, event, ...)
  if event == "CHAT_MSG_CHANNEL" then
    local msg, sender, _, _, _, _, zoneChannelID, _, baseName, _, _, guid = ...
    local kind = ChannelKind(baseName, zoneChannelID)
    if kind and ns.db[kind] then
      ns.HandleChat(kind, msg, sender, guid)
    end
  elseif event == "CHAT_MSG_YELL" then
    if ns.db.yell then
      local msg, sender, _, _, _, _, _, _, _, _, _, guid = ...
      ns.HandleChat("yell", msg, sender, guid)
    end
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
  elseif event == "PLAYER_LOGIN" then
    pcall(ev.RegisterEvent, ev, "CHAT_MSG_CHANNEL")
    pcall(ev.RegisterEvent, ev, "CHAT_MSG_YELL")
    C_Timer.NewTicker(1, ns.List.Tick)
    C_Timer.After(8, UnreadReminder)
  end
end)
