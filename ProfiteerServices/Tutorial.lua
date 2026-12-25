-- Profiteer Services: the tutorial shown at the first login, and with /pserv tutorial.
--
-- It opens the real window with one made-up request in it. A card below the window explains one part at a time, and
-- that part gets a gold outline. Nothing in the window can be clicked meanwhile, except the outlined part, which
-- goes on to the next step. Real requests heard during it are held, and listed when it ends.

local _, ns = ...

local Tutorial = {}
ns.Tutorial = Tutorial
local UI, T = ns.UI, ns.Theme

local WIDTH, HEIGHT = 440, 122
local DELAY = 3    -- seconds after logging in
local FRESH = 300  -- seconds a held request is still worth listing, the same as in the list

local cover, mark, card
local steps, step   -- step is nil when it isn't running
local held = {}
local waited = 0

function Tutorial.On()
  return step ~= nil
end

---------------------------------------------------------------------------
-- What it shows
---------------------------------------------------------------------------
-- A request for something this character does.
local function Sample()
  local result, msg
  for _, p in ipairs(ns.PROFS) do
    if not result and ns.Book.Has(p.key) then
      result = { prof = p.key, kind = "generic", label = p.noun .. " wanted" }
      msg = "LF " .. p.noun:lower() .. ", have mats, will tip"
    end
  end
  return { key = "demo:Nell Harrow", name = "Nell Harrow", sender = "Nell Harrow", color = "ffc69b6d",
           channel = "trade", msg = msg or "LF mage for a portal, will tip", time = GetTime(), demo = true,
           result = result or { prof = "mage", kind = "portal", label = "Portal wanted" } }
end

-- Each step: title, text, and the part of the window it's about (two parts: from the first to the second).
local function Steps()
  local window = ProfiteerServicesFrame
  local list = {
    { "Requests show up here", "When someone in chat wants something you can make or cast, they're listed here by "
      .. "themselves. This one is made up, to show you around.", function(row) return row end },
    { "Whisper them", "Click a player's name to whisper them.", function(row) return row and row.name end },
    { "Find out where they are", "Click anywhere else on the request to look them up. Green is your zone, orange is "
      .. "somewhere else, and ? isn't known yet. Right-click for more, such as blacklisting the player.",
      function(row) return row end },
    { "Invite them", "Click Invite to ask them into your group. Once they've joined, this button says whether "
      .. "they've paid you.", function(row) return row and row.invite end },
    { "Post your advert", "One click posts your advert. In Settings you can change what it says, add links to your "
      .. "professions and choose which chat to watch.", function() return window.post, window.settings end },
    { "Your tips", "Gold a customer trades you is counted as a tip. History shows what you've earned and who "
      .. "hasn't paid yet.", function() return window.history end },
  }
  local unread = ns.Book.Unread()
  if #unread > 0 then
    list[#list + 1] = { "One thing to do now", "Open your " .. table.concat(unread, " and ") .. (#unread > 1
      and " windows" or " window") .. " once, so I can read which recipes you know.", function() end }
  end
  return list
end

---------------------------------------------------------------------------
-- The card and the outline
---------------------------------------------------------------------------
local function PlaceMark()
  if not step then return end
  local from, to = steps[step][3](ns.List.FirstRow())
  mark:SetShown(from ~= nil)
  if not from then return end
  mark:ClearAllPoints()
  mark:SetPoint("TOPLEFT", from, "TOPLEFT", -2, 2)
  mark:SetPoint("BOTTOMRIGHT", to or from, "BOTTOMRIGHT", 2, -2)
end

local function ShowStep(n)
  step = n
  card.title:SetText(steps[n][1])
  card.count:SetText(n .. " / " .. #steps)
  card.body:SetText(steps[n][2])
  card.back:SetEnabled(n > 1)
  card.next:SetText(n == #steps and "Done" or "Next")
  PlaceMark()
end

local function Next()
  if step == #steps then Tutorial.Stop() else ShowStep(step + 1) end
end

local function Create()
  local window = ProfiteerServicesFrame
  cover = CreateFrame("Frame", nil, window)
  cover:SetFrameStrata("HIGH") -- above the window's own buttons
  cover:SetPoint("TOPLEFT", -2, 2)
  cover:SetPoint("BOTTOMRIGHT", 2, -2)
  cover:EnableMouse(true)

  mark = UI.Outline(cover)
  mark:SetScript("OnClick", Next)

  card = UI.Window(window, nil, WIDTH, HEIGHT, "")
  card:SetFrameStrata("HIGH")
  card:SetBackdropColor(unpack(T.cardBack))
  card:EnableMouse(true)
  card.close:SetScript("OnClick", function() Tutorial.Stop() end)
  card.count = UI.Text(card, nil, "muted")
  card.count:SetPoint("RIGHT", card.close, "LEFT", -6, 0)
  card.body = UI.Text(card, "GameFontHighlight")
  card.body:SetPoint("TOPLEFT", 12, -UI.TITLE - 8)
  card.body:SetWidth(WIDTH - 24)
  card.body:SetWordWrap(true)
  card.skip = UI.Button(card, 100, 20)
  card.skip:SetPoint("BOTTOMLEFT", 8, 8)
  card.skip:SetText("Skip tutorial")
  card.skip:SetScript("OnClick", function() Tutorial.Stop() end)
  card.next = UI.Button(card, 70, 20)
  card.next:SetPoint("BOTTOMRIGHT", -8, 8)
  card.next:SetStyle("primary")
  card.next:SetScript("OnClick", Next)
  card.back = UI.Button(card, 70, 20)
  card.back:SetPoint("RIGHT", card.next, "LEFT", -6, 0)
  card.back:SetText("Back")
  card.back:SetScript("OnClick", function() ShowStep(step - 1) end)
  Tutorial.card, Tutorial.mark = card, mark

  -- closing the window ends it; hiding the whole interface doesn't
  window:HookScript("OnHide", function()
    if not window:IsShown() then Tutorial.Stop() end
  end)
end

---------------------------------------------------------------------------
-- Start and stop
---------------------------------------------------------------------------
function Tutorial.Start()
  if step then return end
  if #ns.Book.Services() == 0 then
    ns.Print("no crafting professions, portals or level 55 water on this character, so there's nothing to show.")
    return
  end
  if ns.demo then ns.ToggleDemo() end
  ns.Orders.SetDemo({ Sample() })
  ns.List.Show()
  ns.Options.Hide()
  ns.History.Hide()
  ns.List.Refresh(true)
  if not card then Create() end
  -- below the window, or above it when there's no room
  local window = ProfiteerServicesFrame
  local bottom = window:GetBottom()
  card:ClearAllPoints()
  if bottom and bottom < HEIGHT + 8 then
    card:SetPoint("BOTTOMLEFT", window, "TOPLEFT", 0, 4)
  else
    card:SetPoint("TOPLEFT", window, "BOTTOMLEFT", 0, -4)
  end
  steps = Steps()
  cover:Show()
  card:Show()
  ShowStep(1)
  C_Timer.After(0, PlaceMark) -- the row may only be drawn on the next frame
end

function Tutorial.Stop()
  if not step then return end
  local finished = step == #steps
  step = nil
  ns.db.tutorial = true
  cover:Hide()
  card:Hide()
  ns.Orders.SetDemo(nil)
  ns.List.Refresh(true)
  if not finished then ns.UnreadReminder() end
  -- a moment later, because a request may open the window that's just being closed
  C_Timer.After(0, function()
    local late, zone = held, ns.Where.MyZone()
    held = {}
    for _, h in ipairs(late) do
      -- General and Yell say where someone is by where you are, so not if you've moved on
      local moved = (h.channel == "general" or h.channel == "yell") and h.zone ~= zone
      if GetTime() - h.time < FRESH and not moved then
        ns.HandleChat(h.channel, h.msg, h.sender, h.guid, h.time)
      end
    end
  end)
end

-- True if the line is kept for after the tutorial.
function Tutorial.Hold(channel, msg, sender, guid)
  if not step then return false end
  held[#held + 1] = { channel = channel, msg = msg, sender = sender, guid = guid, time = GetTime(),
                      zone = ns.Where.MyZone() }
  if #held > 200 then table.remove(held, 1) end
  return true
end

-- Every second. The first time, it waits until you've logged in on a character it's of use to, and aren't busy.
function Tutorial.Tick()
  if step then return PlaceMark() end
  if ns.db.tutorial or ns.demo or ns.Paused() then return end
  waited = waited + 1
  if waited >= DELAY and not InCombatLockdown() and not IsInInstance() and #ns.Book.Services() > 0 then
    Tutorial.Start()
  end
end
