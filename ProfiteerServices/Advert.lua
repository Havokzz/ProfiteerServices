-- Profiteer Services: your advert, one per character, and posting it.
--
-- ProfiteerServicesCharDB.advert = { text = "...", channel = "trade" | "general" | "yell", at = when it was last
-- said }. Until you write your own (or after you empty the box) the text is made from your professions.
--
-- One click is one post: the game only lets an add-on talk in a public channel from a click, and there's no
-- repeating. After a post the button waits a minute.

local _, ns = ...

local Advert = {}
ns.Advert = Advert

Advert.LIMIT = 255   -- characters people see; a link counts as its [Name], like in the game's chat box
local WAIT = 60      -- seconds between posts
local FRESH = 15 * 60 -- seconds after an advert that a short whisper counts as an answer to it
local postedAt

local function Saved()
  ProfiteerServicesCharDB.advert = ProfiteerServicesCharDB.advert or {}
  return ProfiteerServicesCharDB.advert
end

local function Join(list)
  if #list < 2 then return list[1] end
  return table.concat(list, ", ", 1, #list - 1) .. " & " .. list[#list]
end

-- "LFW Enchanter & Tailor, mage portals & water, PST!"
function Advert.Starter()
  local crafts, extras, parts = {}, {}, {}
  for _, p in ipairs(ns.PROFS) do
    if ns.Book.Has(p.key) and not ns.SECONDARY[p.key] then crafts[#crafts + 1] = p.noun end
  end
  local mage = ns.Book.Mage()
  if mage and next(mage.known) then extras[#extras + 1] = "portals" end
  if mage and mage.water then extras[#extras + 1] = "water" end
  if #crafts > 0 then parts[#parts + 1] = "LFW " .. Join(crafts) end
  if #extras > 0 then parts[#parts + 1] = (#crafts > 0 and "mage " or "Mage ") .. Join(extras) end
  if #parts == 0 then return "" end
  return table.concat(parts, ", ") .. ", PST!"
end

local function Clean(text)
  return (text:gsub("%s+", " "):gsub("^ ", ""):gsub(" $", ""))
end

function Advert.Text()
  return Saved().text or Advert.Starter()
end

function Advert.SetText(text)
  text = Clean(text)
  Saved().text = text ~= "" and text ~= Advert.Starter() and text or nil
end

-- A profession's link has changed: a saved advert gets the new one.
function Advert.ReplaceLink(old, new)
  local text = Saved().text
  local from, to = (text or ""):find(old, 1, true)
  while from do
    text = text:sub(1, from - 1) .. new .. text:sub(to + 1)
    from, to = text:find(old, from + #new, true)
  end
  Saved().text = text
end

-- How long people see it as.
function Advert.Length(text)
  return #ns.PlainText(Clean(text))
end

function Advert.Channel()
  local ch = Saved().channel
  return ns.CHANNEL_LABEL[ch or ""] and ch or "trade"
end

function Advert.SetChannel(channel)
  Saved().channel = channel
  if ns.List then ns.List.UpdatePost() end
  if ns.Options then ns.Options.Refresh() end
end

-- You said something in a channel: an advert typed by hand or from a macro counts like one from the button.
function Advert.Heard(msg)
  local _, _, mine = ns.Match.Classify(msg, ns.Book.forMatch)
  if mine or msg:find("|Htrade:", 1, true) then Saved().at = time() end
end

function Advert.IsFresh()
  return time() - (Saved().at or 0) <= FRESH
end

-- Seconds until you can post again, or nil.
function Advert.Wait()
  local left = postedAt and WAIT - (GetTime() - postedAt) or 0
  return left > 0 and math.ceil(left) or nil
end

-- The number of the General or Trade channel you're in right now, or nil.
local function ChannelNumber(kind)
  local list = { GetChannelList() } -- number, name, disabled, number, name, disabled, ...
  for i = 1, #list, 3 do
    local id, name, disabled = list[i], list[i + 1], list[i + 2]
    if not disabled then
      local info = C_ChatInfo.GetChannelInfoFromIdentifier and C_ChatInfo.GetChannelInfoFromIdentifier(tostring(id))
      if ns.ChannelKind(name, info and info.zoneChannelID) == kind then return id end
    end
  end
end

-- Posts the advert. Call it from a click.
function Advert.Post()
  if Advert.Wait() then return end
  local text, channel = Advert.Text(), Advert.Channel()
  local label = ns.CHANNEL_LABEL[channel]
  if text == "" then
    ns.Print("write your advert first.")
    ns.Options.Show()
    return
  end
  if Advert.Length(text) > Advert.LIMIT then
    ns.Print(("your advert is too long: %d of %d characters."):format(Advert.Length(text), Advert.LIMIT))
    ns.Options.Show()
    return
  end
  if C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then
    ns.Print("the game doesn't let add-ons post in chat right now. Try again in a moment.")
    return
  end
  local number
  if channel ~= "yell" then
    number = ChannelNumber(channel)
    if not number then
      ns.Print(("you're not in %s here, so nothing was posted.%s"):format(label,
        channel == "trade" and " You may need to be in a city." or ""))
      return
    end
  end
  local ok, err = pcall(C_ChatInfo.SendChatMessage, text, channel == "yell" and "YELL" or "CHANNEL", nil, number)
  if not ok then
    ns.Debug("posting failed: " .. tostring(err))
    ns.Print("the game didn't allow that post.")
    return
  end
  postedAt = GetTime()
  Saved().at = time()
  if ns.List then ns.List.UpdatePost() end
end

function Advert.OpenMenu()
  GameTooltip:Hide()
  MenuUtil.CreateContextMenu(UIParent, function(_, menu)
    menu:CreateTitle("Post advert in")
    for _, ch in ipairs({ "trade", "general", "yell" }) do
      menu:CreateRadio(ns.CHANNEL_LABEL[ch], function() return Advert.Channel() == ch end,
        function() Advert.SetChannel(ch) end)
    end
    menu:CreateDivider()
    menu:CreateButton("Edit advert", function() ns.Options.Show() end)
  end)
end
