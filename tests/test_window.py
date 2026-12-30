"""Loads the whole add-on against tests/game.lua and clicks through the orders window.

Usage:  E:\\Python311\\python tests\\test_window.py
"""
import os
import re
import sys

from lupa import lua51

HERE = os.path.dirname(os.path.abspath(__file__))
ADDON = os.path.join(HERE, "..", "ProfiteerServices")

BAG = "|cff1eff00|Hitem:14046::::::::60:::::::|h[Runecloth Bag]|h|r"
SPIKE = "|cff1eff00|Hitem:12645::::::::60:::::::|h[Thorium Shield Spike]|h|r"
OTHER = "|cff1eff00|Hitem:12784::::::::60:::::::|h[Arcanite Reaper]|h|r"

FLOW = r'''
local ns, BAG, SPIKE, OTHER = ...
local checks, bad = 0, {}
local function is(what, got, want)
  checks = checks + 1
  if got ~= want then bad[#bad + 1] = ("%s: expected %s, got %s"):format(what, tostring(want), tostring(got)) end
end
local function say(channel, who, msg, guid)
  if channel == "Yell" then
    Game.Event("CHAT_MSG_YELL", msg, who, "", "", "", "", 0, 0, "", 0, 0, guid)
  else
    Game.Event("CHAT_MSG_CHANNEL", msg, who, "", "2. " .. channel .. " - City", "", "", 0, 2, channel, 0, 0, guid)
  end
end
local function row(i) return Game.rows and Game.rows[i] end
local L = ns.Orders.list

Game.Event("ADDON_LOADED", "ProfiteerServices")
Game.Event("PLAYER_LOGIN")
Game.guids["guid-bram"] = "WARRIOR"
is("other cities: professions on", ns.db.awayCrafts, true); is("portals off", ns.db.awayPortals, false)
ns.db.awayPortals = true -- on for the rest; "only from where you are" has its own part below

-- not orders: your own line (full name in chat, first name in UnitName), other channels
say("Trade", "Test Er", "LF tailor", "guid-me")
say("Trade", "Test Er", "LF tailor")
say("LookingForGroup", "Ann Bee", "LF tailor")
is("own lines and other channels ignored", #L, 0)

-- a trade order opens the window with an unknown location
say("Trade", "Bram Oak", "LF tailor " .. BAG .. " will tip", "guid-bram")
is("one order", #L, 1)
is("window opened", ProfiteerServicesFrame:IsShown(), true)
is("sound", Game.sounds, 1)
is("name in class colour", row(1).name.label.text, "|cffc69b6dBram Oak|r")
is("label", row(1).want.text, "Tailoring: Runecloth Bag")
is("message without link codes", row(1).msg.text, "LF tailor [Runecloth Bag] will tip")
is("trade location", row(1).zone.label.text, "?")
is("recipe icon", row(1).icon.texture.texturePath, 5)
row(1).icon:Fire("OnEnter"); is("item tooltip", Game.tip, "item:14046")
row(1):Fire("OnEnter"); is("row tooltip has channel", Game.tip:find("Heard in Trade") ~= nil, true)

-- /who: quiet, matched on the full name, then coloured
row(1).zone:Click()
is("who query: the exact full name", Game.whoQuery, "x-Bram-Oak")
is("checking", row(1).zone.label.text, "...")
is("friends window not listening", FriendsFrame:IsEventRegistered("WHO_LIST_UPDATE"), false)
Game.who = { { fullName = "Bram Oakson", area = "Durotar" }, { fullName = "Bram-Oak", area = "Ironforge" } }
Game.Event("WHO_LIST_UPDATE")
is("who zone", row(1).zone.label.text, "Ironforge")
is("away", (ns.Where.State(L[1])), "away")
is("friends window never opened", Game.friendsOpened, nil)
Game.Wait(1)
is("friends window listening again", FriendsFrame:IsEventRegistered("WHO_LIST_UPDATE"), true)
is("who results back to chat", Game.whoToUi, false)
row(1):Click()
is("found location stays while checking again", row(1).zone.label.text, "Ironforge")
Game.who = {}; Game.Wait(6)
is("and if that check fails", row(1).zone.label.text, "Ironforge")
row(1):Click(); Game.who = { { fullName = "Bram Oak", area = "Durotar" } }; Game.Event("WHO_LIST_UPDATE")
is("a new answer replaces it", row(1).zone.label.text, "Durotar")
row(1):Click(); Game.who = { { fullName = "Bram Oak", area = "Ironforge" } }; Game.Event("WHO_LIST_UPDATE"); Game.Wait(1)
Game.zone = "Ironforge"; is("here once you're there", (ns.Where.State(L[1])), "here"); Game.zone = "Orgrimmar"

-- General is your zone; the newest is on top; a vaguer repeat keeps the item and makes no sound
say("General", "Ann Bee", "need a tailor", "guid-ann")
is("newest on top", row(1).want.text, "Tailor wanted")
is("general is here", (ns.Where.State(L[1])), "here")
local sounds = Game.sounds
say("Trade", "Bram Oak", "any tailors?", "guid-bram")
is("still two", #L, 2)
is("repeat moved up, kept item", row(1).want.text, "Tailoring: Runecloth Bag")
is("no sound for repeat", Game.sounds, sounds)
is("who answer kept", row(1).zone.label.text, "Ironforge")

-- invite, join, leave
row(1).invite:Click()
is("invited by full name", Game.invited[1], "Bram Oak")
is("button", row(1).invite.scripts.OnClick ~= nil and L[1].status, "invited")
Game.group = { { "Bram", "Oak", "guid-bram" } }
Game.Event("GROUP_ROSTER_UPDATE"); Game.Wait(2)
is("grouped", L[1].status, "grouped")
is("a customer once they join", L[1].job and L[1].job.label, "Tailoring: Runecloth Bag")
local asked = #Game.invited
row(1).invite:Click(); is("their button doesn't invite", #Game.invited, asked)
is("it opens the history on them", ns.History.search:GetText(), "Bram Oak"); ns.History.Hide()
row(1):Fire("OnEnter"); is("not paid yet", Game.tip:find("Hasn't paid you", 1, true) ~= nil, true)
ns.Tips.Remove(L[1].job)
say("Trade", "Bram Oak", "LF tailor", "guid-bram")
is("group members' lines ignored", L[1].time < Game.now, true)
Game.notLeader = true
row(2).invite:Click()
is("can't invite when not leader", #Game.invited, 1)
Game.notLeader = nil
Game.group = {}
Game.Event("GROUP_ROSTER_UPDATE"); Game.Wait(2)
is("gone after leaving", #L, 1)

-- nothing moves under the mouse
Game.mouseOver = true
local under = row(1).order
say("Yell", "Zed Zee", "LF tailor", "guid-zed")
is("order recorded", #L, 2)
is("row under the mouse unchanged", row(1).order, under)
Game.Wait(2); is("still unchanged", row(1).order, under)
is("new one listed below meanwhile", row(2).order.name, "Zed Zee"); is("once", #Game.rows, 2)
under.zone = "Durotar"; ns.List.Refresh(); is("a location found meanwhile shows at once", row(1).zone.label.text, "Durotar")
under.zone = nil
Game.mouseOver = false
Game.Frame(); is("caught up straight away", row(1).order.name, "Zed Zee"); is("still two", #Game.rows, 2)

-- the right-click menu, from the row and from its buttons
row(1):Click("RightButton"); is("menu from the row", Game.menu.title, "Zed Zee")
Game.menu["Whisper"].pick(); is("menu whisper", table.remove(Game.told), "Zed Zee")
is("menu invite allowed", Game.menu["Invite to group"].enabled, true)
Game.whoQuery = nil
local before = #Game.invited
for _, part in ipairs({ "name", "zone", "icon", "invite" }) do
  Game.menu = nil
  row(1)[part]:Click("RightButton")
  is("menu from " .. part, Game.menu and Game.menu.title, "Zed Zee")
end
is("right-clicks don't invite", #Game.invited, before)
is("right-clicks don't whisper or look up", #Game.told == 0 and Game.whoQuery == nil, true)
say("Trade", "Ig Nor", "LF tailor", "guid-ig")
row(1):Click("RightButton")
say("Trade", "New Er", "LF tailor", "guid-new") -- the list moves on while the menu is open
Game.menu["Blacklist player"].pick()
is("blacklisted the one clicked", ProfiteerServicesDB.blacklist.ignor, "Ig Nor")
is("row removed", ns.Orders.Find("ignor"), nil)
say("Trade", "Ig Nor", "WTB " .. BAG, "guid-ig")
is("a different request stays hidden too", ns.Orders.Find("ignor"), nil)
SlashCmdList.PROFITEERSERVICES("blacklist")
is("listed", Game.chat[#Game.chat]:find("Ig Nor", 1, true) ~= nil, true)
SlashCmdList.PROFITEERSERVICES("blacklist remove ig nor")
is("removed", next(ProfiteerServicesDB.blacklist), nil)
say("Trade", "Ig Nor", "WTB " .. BAG, "guid-ig")
is("shown again", ns.Orders.Find("ignor") ~= nil, true)
ns.Orders.Dismiss(ns.Orders.Find("ignor"))
row(1):Click("RightButton"); Game.menu["Dismiss request"].pick()
is("menu dismiss", ns.Orders.Find("newer"), nil)

-- whisper and dismiss
row(1).name:Click(); is("whisper", Game.told[1], "Zed Zee")
ns.Orders.Dismiss(L[1])
say("Yell", "Zed Zee", "LF tailor", "guid-zed")
is("same post stays dismissed", #L, 1)

-- requests go three minutes after they last asked, people you've invited stay
for i = #L, 1, -1 do ns.Orders.Remove(L[i]) end
say("Trade", "Kit Kat", "LF tailor", "guid-kit")
Game.Wait(170); say("Trade", "Kit Kat", "LF tailor", "guid-kit")
Game.Wait(170); is("asking again starts over", #L, 1)
Game.Wait(15); is("then it goes", #L, 0)
say("Trade", "Kit Kat", "LF tailor", "guid-kit"); ns.Orders.Dismiss(L[1])
Game.Wait(170); say("Trade", "Kit Kat", "LF tailor", "guid-kit"); is("dismissed for three minutes", #L, 0)
Game.Wait(15); say("Trade", "Kit Kat", "LF tailor", "guid-kit"); is("then back if they ask", #L, 1)
ns.Orders.Invite(L[1]); say("Trade", "Zed Zee", "LF tailor " .. BAG, "guid-zed"); is("one more", #L, 2)
Game.Wait(601); is("only the invited one left", #L == 1 and L[1].name, "Kit Kat")
ns.Orders.Dismiss(L[1])
is("empty text", ProfiteerServicesFrame:IsShown() and #Game.rows, 0)

-- a failed lookup
say("Trade", "Lo Gan", "LF tailor", "guid-lo")
Game.who = {}
row(1).zone:Click(); Game.Wait(6)
row(1):Fire("OnEnter"); is("failed check in the row tooltip", Game.tip:find("no answer", 1, true) ~= nil, true)
for _, part in ipairs({ "row", "icon" }) do
  Game.whoQuery = nil
  local target = part == "row" and row(1) or row(1)[part]
  target:Click(); is("click on the " .. part .. " looks them up", Game.whoQuery, "x-Lo-Gan")
  Game.Wait(6)
end
Game.whoQuery = nil
row(1).name:Click(); is("the name whispers instead", Game.whoQuery == nil and table.remove(Game.told), "Lo Gan")
is("no answer noted", L[1].whoFailed, "no answer, try again in a few seconds")
is("back to ?", row(1).zone.label.text, "?")
is("listening again after timeout", FriendsFrame:IsEventRegistered("WHO_LIST_UPDATE"), true)
ns.Orders.Dismiss(L[1])

-- orders from before a profession was read are checked again once it is
say("Trade", "May Bee", "lf BS to attach " .. SPIKE .. " will tip", "guid-may")
say("Trade", "Noh Pe", "lf BS to make " .. OTHER, "guid-noh")
is("both shown before reading", #L, 2)
Game.Event("TRADE_SKILL_SHOW"); Game.Wait(2)
is("only the one you can make", #L, 1)
is("now names the item", row(1).want.text, "Blacksmithing: Thorium Shield Spike")
ns.Orders.Dismiss(L[1])

-- demo mode: yours put aside, chat not read, nothing real happens, and everything comes back
say("Trade", "Real One", "LF tailor", "guid-real"); is("a real request", #L, 1)
local mine = #ns.Tips.List()
local invites, told = #Game.invited, #Game.told
ProfiteerServicesDB.blacklist.realname = "Real Name"
SlashCmdList.PROFITEERSERVICES("demo")
is("demo footer", ProfiteerServicesFrame.tips.text, "Today: |cffffffff24g25s0c|r   |cffff99332 not paid|r")
is("demo rows", #Game.rows, 5); is("yours aren't shown", ns.Orders.Find("realone"), nil)
is("one not paid", row(4).payment, "unpaid"); is("one paid", row(5).payment, "paid")
is("one to learn", row(3).invite:IsEnabled(), false)
say("Trade", "Chat Ter", "LF tailor", "guid-chat"); is("chat isn't read", #L, 5)
Game.Wait(400); is("demo rows stay", #L, 5)
Game.whoQuery = nil
for i = 1, 5 do row(i).name:Click(); row(i).zone:Click(); row(i):Click() end
row(1).invite:Click(); row(2).invite:Click()
is("demo invites nobody", #Game.invited, invites); is("whispers nobody", #Game.told, told)
is("looks nobody up", Game.whoQuery, nil)
row(1):Click("RightButton"); Game.menu["Blacklist player"].pick()
is("demo blacklists nobody", ProfiteerServicesDB.blacklist["demo:Nell Harrow"], nil)
ns.History.Show(); ns.History.periods.all:Click(); is("demo customers", #ns.History.box.rows, 14)
is("with tips", ns.History.total.text, "63g55s0c")
ns.History.box.rows[1]:Click("RightButton"); Game.menu["Whisper"].pick(); is("nobody whispered from there", #Game.told, told)
Game.menu["Remove from history"].pick(); is("removed from the demo only", #ns.History.box.rows, 13)
ns.Options.Show()
for _, r in ipairs(Game.names) do is("real blacklist hidden", r.item.name ~= "Real Name", true) end
ns.Options.Hide()
SlashCmdList.PROFITEERSERVICES("demo"); for _, o in ipairs(L) do is("demo over: no made-up rows left", o.demo, nil) end
is("your history is back", #ns.Tips.List(), mine); is("nothing made up saved", #ProfiteerServicesCharDB.tips.list, mine)
say("Trade", "Chat Ter", "LF tailor", "guid-chat"); is("chat is read again", ns.Orders.Find("chatter") ~= nil, true)
SlashCmdList.PROFITEERSERVICES("demo"); SlashCmdList.PROFITEERSERVICES("demo")
is("a recent request comes back", ns.Orders.Find("chatter") ~= nil, true)
ProfiteerServicesDB.blacklist.realname = nil
for i = #L, 1, -1 do ns.Orders.Remove(L[i]) end
SlashCmdList.PROFITEERSERVICES(""); is("toggle hides", ProfiteerServicesFrame:IsShown(), false)
SlashCmdList.PROFITEERSERVICES(""); is("toggle shows", ProfiteerServicesFrame:IsShown(), true)

-- minimized: the logo with the number of requests, which new ones don't open, and quiet
do
  local W = ProfiteerServicesFrame
  local had = #ns.Orders.Shown()
  ns.Options.Show(); W.minimize:Click()
  is("small", W.width, 40); is("square", W.height, 40); is("contents gone", W.body:IsShown(), false)
  is("title gone", W.title:IsShown(), false); is("close button gone", W.close:IsShown(), false)
  is("still there", W:IsShown(), true); is("settings closed too", ns.Options.blacklistAdd:IsVisible(), false)
  is("kept by its corner", ns.db.point[1], "TOPRIGHT")
  local heard = Game.sounds
  say("General", "Mini Mal", "LF tailor", "guid-mini")
  is("stays small", W.width, 40); is("quiet", Game.sounds, heard); is("counts them", W.badge.count.text, had + 1); is("in the circle", W.badge:IsShown(), true)
  W.icon:Fire("OnEnter"); is("lists them on hover", Game.tip:find("Mini Mal  Tailor wanted", 1, true) ~= nil, true)
  W.icon:Click("RightButton"); is("right click closes", W:IsShown(), false)
  ns.db.quietSmall = false; say("General", "Mini Two", "LF tailor", "guid-mini2")
  is("comes back small", W:IsShown() and W.width, 40); is("heard if you want", Game.sounds, heard + 1)
  ns.db.quietSmall = true
  W.icon:Click("LeftButton"); is("full again", W.width, 440); is("contents back", W.body:IsShown(), true)
  is("title back", W.title:IsShown(), true); is("icon gone", W.icon:IsShown(), false); is("circle too", W.badge:IsShown(), false)
  is("with the new ones", row(1).order.name, "Mini Two")
  say("General", "Mini Mal", "LF tailor [x] " .. BAG, "guid-mini"); is("heard at full size", Game.sounds, heard + 2)
  W.minimize:Click(); SlashCmdList.PROFITEERSERVICES(""); is("/pserv opens it fully", W:IsShown() and W.width, 440)
  W.minimize:Click(); ns.History.Toggle(); is("so does the history", W.width, 440); ns.History.Hide()
  ns.Orders.Remove(ns.Orders.Find("minimal")); ns.Orders.Remove(ns.Orders.Find("minitwo")); ns.List.Refresh(true)
  local kept = ns.Orders.Shown
  ns.Orders.Shown = function() return {}, 0 end
  W.minimize:Click(); is("no circle with nothing to count", W.badge:IsShown(), false); is("dimmed", W.icon:IsShown(), true)
  ns.Orders.Shown = kept; W.icon:Click("LeftButton")
end
for _, c in ipairs({ "status", "log", "help", "reset", "test LF tailor", "yell" }) do SlashCmdList.PROFITEERSERVICES(c) end

-- the advert: starter text, posting, the wait, the channel
local W, A = ProfiteerServicesFrame, ns.Advert
ns.List.Show()
is("starter advert", A.Text(), "LFW Blacksmith & Tailor, PST!")
W.post:Fire("OnEnter"); is("tooltip shows the advert", Game.tip:find("LFW Blacksmith", 1, true) ~= nil, true)
W.post:Click()
is("one post", #Game.posts, 1)
is("text", Game.posts[1][1], "LFW Blacksmith & Tailor, PST!")
is("to a channel", Game.posts[1][2], "CHANNEL")
is("Trade's number", Game.posts[1][3], 2)
is("greyed out after", W.post:IsEnabled(), false)
A.Post(); is("no second post while waiting", #Game.posts, 1)
Game.Wait(59); is("still waiting", W.post:IsEnabled(), false)
Game.Wait(2); is("ready again", W.post:IsEnabled(), true)
Game.channels = { 1, "General - Durotar", false, 2, "Trade - City", true }
W.post:Click(); is("not in Trade: nothing posted", #Game.posts, 1)
is("and says so", Game.chat[#Game.chat]:find("not in Trade", 1, true) ~= nil, true)
W.post:Click("RightButton"); is("trade is picked", Game.menu["Trade"].isOn(), true)
Game.menu["General"].pick(); W.post:Click()
is("General's number", Game.posts[2] and Game.posts[2][3], 1)
Game.Wait(61); A.SetChannel("yell"); W.post:Click()
is("yell", Game.posts[3][2], "YELL"); is("yell has no number", Game.posts[3][3], nil)
Game.Wait(61); Game.lockdown = true; W.post:Click(); is("lockdown", #Game.posts, 3); Game.lockdown = nil
A.SetChannel("trade")

-- the same settings in the game's Options, opened first or second
is("listed under AddOns", Game.category and Game.category.name, "Profiteer Services")
local options = Game.category.frame
W:Hide()
options:Show()
local typing = ns.Options.advert
is("settings there", typing and typing:IsVisible(), true)
is("with the advert", typing:GetText(), "LFW Blacksmith & Tailor, PST!")
is("without opening the window", W:IsShown(), false)
W:Show(); W.settings:Click()
options:Hide(); is("back beside the window when Options closes", typing:IsVisible(), true)
W.settings:Click(); is("closed", typing:IsVisible(), false)
options:Show(); is("and in Options again", typing:IsVisible(), true)
options:Hide(); is("gone with it", typing:IsVisible(), false)

-- the settings: advert box, ticks, blacklist
W.settings:Click()
local box = ns.Options.advert
is("one set of controls", box, typing); is("open beside the window", box:IsVisible(), true)
is("box has the starter", box:GetText(), "LFW Blacksmith & Tailor, PST!")
is("starter isn't saved", ProfiteerServicesCharDB.advert.text, nil)
ChatFrameUtil.InsertLink(BAG); is("links ignored without focus", box:GetText():find("Runecloth", 1, true), nil)
box:SetFocus(); box:SetText("Bags!\n  Cheap "); ChatFrameUtil.InsertLink("|cnIQ1:|Hitem:14046::::|h[Runecloth Bag]|h|r")
is("saved on one line", ProfiteerServicesCharDB.advert.text, "Bags! Cheap |cnIQ1:|Hitem:14046::::|h[Runecloth Bag]|h|r")
is("a link counts as its name", A.Length(A.Text()), #"Bags! Cheap [Runecloth Bag]")
box:SetText(("x"):rep(256)); W.post:Click(); is("too long isn't posted", #Game.posts, 3)
box:SetText(""); box:ClearFocus(); is("emptied goes back to the starter", box:GetText(), "LFW Blacksmith & Tailor, PST!")
-- profession links: saved when the window was opened earlier, put in the advert with a button
local links = {}
for _, f in ipairs(Game.frames) do
  if f.key and f.scripts.OnClick and f.shown then links[f.key] = f end
end
is("Blacksmithing has a link", links.blacksmithing and links.blacksmithing:IsEnabled(), true)
is("Tailoring's window wasn't opened since", links.tailoring and links.tailoring:IsEnabled(), false)
links.tailoring:Fire("OnEnter"); is("so it says to", Game.tip:find("Open your Tailoring window once", 1, true) ~= nil, true)
box:SetText("LFW"); links.blacksmithing:Click()
is("link added after a space", ProfiteerServicesCharDB.advert.text, "LFW " .. Game.link)
is("counts as its name", A.Length(A.Text()), #"LFW [Blacksmithing]")
Game.channels = { 1, "General - Orgrimmar", false, 2, "Trade - City", false }
Game.Wait(61); W.post:Click(); is("posted with the link", Game.posts[#Game.posts][1], "LFW " .. Game.link)
Game.posts[#Game.posts] = nil; Game.Wait(61)
box:SetText(" and more"); box.cursor = 0; links.blacksmithing:Click(); box.cursor = nil
is("goes where the cursor is", box:GetText(), Game.link .. " and more")
Game.link = "|cffffd000|Htrade:Player-1-0A:9785:164|h[Blacksmithing]|h|r"
Game.Event("TRADE_SKILL_SHOW"); Game.Wait(2)
is("a changed link is updated in the advert", ProfiteerServicesCharDB.advert.text, Game.link .. " and more")
Game.link = nil; Game.Event("TRADE_SKILL_SHOW"); Game.Wait(2)
is("no button for a profession without a link", links.tailoring.key == "tailoring" or links.blacksmithing.key == "tailoring", true)
is("only one left", (links.tailoring.shown and 1 or 0) + (links.blacksmithing.shown and 1 or 0), 1)
box:SetText(""); box:ClearFocus()
local general = ns.db.general
for _, f in ipairs(Game.frames) do
  if f.template == "UICheckButtonTemplate" then f:Tick() end
end
is("ticks change settings", ns.db.general, not general)
for _, f in ipairs(Game.frames) do
  if f.template == "UICheckButtonTemplate" then f:Tick() end
end
is("and back", ns.db.general, general)
for i = #L, 1, -1 do ns.Orders.Remove(L[i]) end
say("Trade", "Ig Nor", "LF tailor", "guid-ig")
ns.Orders.Blacklist(ns.Orders.Find("ignor"))
is("blacklist shown in settings", Game.names[1] and Game.names[1].name.text, "Ig Nor")
Game.names[1].remove:Click()
is("removed there", next(ns.db.blacklist), nil); is("list emptied", #Game.names, 0)
-- and by name, with no request from them
local name, add = ns.Options.blacklistName, ns.Options.blacklistAdd
name:SetText("  bram   oak "); add:Click()
is("added by name", ns.db.blacklist.bramoak, "Bram Oak"); is("in the list", Game.names[1] and Game.names[1].name.text, "Bram Oak")
is("box emptied", name:GetText(), "")
say("Trade", "Bram Oak", "LF tailor", "guid-bram"); is("never shown", ns.Orders.Find("bramoak"), nil)
name:SetText("Bram-Oak"); add:Click(); is("not twice", #Game.names, 1)
name:SetText("Bram"); add:Click(); is("a first name alone isn't added", #Game.names, 1); is("and stays to finish", name:GetText(), "Bram")
is("says why", Game.chat[#Game.chat]:find("full name", 1, true) ~= nil, true)
name:SetText("élan oak"); add:Click(); is("accents left alone", ns.db.blacklist["élanoak"], "élan Oak")
ns.db.blacklist["élanoak"] = nil; ns.Options.Refresh()
name:SetText("   "); add:Click(); is("nothing typed", #Game.names, 1); name:SetText("")
Game.names[1].remove:Click(); is("taken off again", next(ns.db.blacklist), nil)
say("Trade", "Bram Oak", "LF tailor", "guid-bram"); is("shown again after", ns.Orders.Find("bramoak") ~= nil, true)
SlashCmdList.PROFITEERSERVICES("blacklist add bram oak"); is("command", ns.db.blacklist.bramoak, "Bram Oak")
is("their request goes", ns.Orders.Find("bramoak"), nil); is("settings follow", #Game.names, 1)
SlashCmdList.PROFITEERSERVICES("blacklist remove BRAM OAK"); is("command removes", next(ns.db.blacklist), nil)
is("no count while empty", ns.Options.blacklistHead.text, "Blacklist")
for i = 1, 40 do ns.db.blacklist["long" .. i] = ("Long %02d"):format(i) end
ns.Options.Refresh(); is("a long list", #Game.names, 40); is("in order", Game.names[40].name.text, "Long 40")
is("with a count", ns.Options.blacklistHead.text, "Blacklist (40)")
Game.names[40].remove:Click(); is("the last one can go", #Game.names, 39); is("only them", ns.db.blacklist.long39, "Long 39")
name:SetText("ng 2"); is("search", #Game.names, 10); is("counted", ns.Options.blacklistHead.text, "Blacklist (10 of 39)")
Game.names[1].remove:Click(); is("removed while searching", ns.db.blacklist.long20, nil); is("still searching", #Game.names, 9)
name:SetText("No Body"); is("no match", #Game.names, 0); name:Fire("OnEnterPressed"); is("Enter doesn't add", ns.db.blacklist.nobody, nil)
add:Click(); is("Add does", ns.db.blacklist.nobody, "No Body"); is("then everyone again", #Game.names, 39)
name:SetText("Long"); ns.Options.Hide(); ns.Options.Show(); is("a new visit starts with everyone", #Game.names, 39)
wipe(ns.db.blacklist); ns.Options.Refresh()
W.settings:Click()

-- a station needs the skill: Tailoring is 300 at first, then 210
say("Trade", "Blue Ham", "LF TAILOR WITH SEWING MACHINE.", "guid-blue")
is("shown at 300", ns.Orders.Find("blueham") ~= nil, true); ns.Orders.Dismiss(L[1])
Game.tailoring = 210; Game.Event("SKILL_LINES_CHANGED")
say("Trade", "Gan Kit", "LF TAILOR WITH SEWING MACHINE.", "guid-gank")
is("hidden at 210", ns.Orders.Find("gankit"), nil)
is("the log says why", ns.db.log[#ns.db.log].why, "needs Tailoring 300, yours is 210")
Game.tailoring = nil; Game.Event("SKILL_LINES_CHANGED")

-- Forever's own link colours
say("Trade", "New Link", "LF |cnIQ1:|Hitem:14046::::|h[Runecloth Bag]|h|r", "guid-n")
is("new link colour", row(1).msg.text, "LF [Runecloth Bag]")
is("and its item", row(1).want.text, "Tailoring: Runecloth Bag")
ns.Orders.Dismiss(L[1])

-- guild members and friends: their zone without a lookup
Game.zone = "Undercity"
Game.guild = { { name = "Off Line-Realm", zone = "Durotar", online = false, guid = "guid-off" },
               { name = "Gil Die-Realm", zone = "Orgrimmar", online = true, guid = "guid-gil" } }
say("Trade", "Gil Die", "LF tailor", "guid-gil")
is("no zone before the game sent the list", row(1).zone.label.text, "?")
Game.Event("GUILD_ROSTER_UPDATE"); Game.Wait(2)
is("filled in when it does", row(1).zone.label.text, "Orgrimmar"); is("away", (ns.Where.State(L[1])), "away")
row(1).zone:Fire("OnEnter"); is("tooltip says guild", Game.tip:find("guild list", 1, true) ~= nil, true)
Game.guild[2].zone = "Undercity"; Game.Event("GUILD_ROSTER_UPDATE"); Game.Wait(2)
is("follows them", (ns.Where.State(L[1])), "here")
Game.who = { { fullName = "Gil Die", area = "Durotar" } }
row(1):Click(); Game.Event("WHO_LIST_UPDATE")
Game.Event("GUILD_ROSTER_UPDATE"); Game.Wait(2)
is("a lookup beats the list", row(1).zone.label.text, "Durotar")
ns.Orders.Dismiss(L[1])
say("Trade", "Off Line", "LF tailor", "guid-off"); is("offline in the list: unknown", row(1).zone.label.text, "?")
ns.Orders.Dismiss(L[1])
Game.friends = { { name = "Fri End", guid = "guid-fri", area = "Silithus", connected = true } }
Game.Event("FRIENDLIST_UPDATE")
say("Trade", "Fri End", "LF tailor", "guid-fri"); is("friend", row(1).zone.label.text, "Silithus")
ns.Orders.Dismiss(L[1])
Game.Wait(601)
say("Trade", "Fri End", "LF tailor", "guid-fri"); is("old list isn't trusted", row(1).zone.label.text, "?")
ns.Orders.Dismiss(L[1])
Game.bnet["guid-bn"] = { areaName = "Undercity" }
say("Trade", "Bat Net", "LF tailor", "guid-bn"); is("Battle.net friend", (ns.Where.State(L[1])), "here")
say("Trade", "Bat Net", "LF tailor", "guid-bn"); is("still one row", #L, 1)
ns.Orders.Dismiss(L[1])
Game.zone = "Orgrimmar"; Game.guild, Game.friends = {}, {}

-- the log keeps a repeated line once
wipe(ns.db.log)
say("Trade", "Spam Mer", "WTS tailoring stuff ", "guid-s"); say("Trade", "Oth Er", "WTS tailoring stuff", "guid-o")
say("Trade", "Spam Mer", "WTS tailoring stuff", "guid-s")
is("two lines", #ns.db.log, 2); is("counted", ns.db.log[2].n, 2); is("newest last", ns.db.log[2].who, "Spam Mer")
ns.db.log = { { t = 1, ch = "trade", who = "A B", msg = "x ", why = "w" }, { t = 2, ch = "trade", who = "A B", msg = "x", why = "w" },
              { t = 3, ch = "trade", who = "C D", msg = "|cnIQ1:[Bag] y", why = "w" } }
Game.Event("ADDON_LOADED", "ProfiteerServices")
is("old log tidied", #ns.db.log, 2); is("old repeats counted", ns.db.log[1].n, 2)
is("old colour codes gone", ns.db.log[2].msg, "[Bag] y")
SlashCmdList.PROFITEERSERVICES("log"); is("log prints the count", table.concat(Game.chat, "\n"):find("(w)|r x2", 1, true) ~= nil, true)

-- mages: 11417 Orgrimmar, 11418 Undercity, 11420 Thunder Bluff, 10140 water
say("Trade", "Port Me", "LF portal org", "guid-p")
is("not for a warrior", #L, 0)
Game.class, Game.level, Game.spells = "MAGE", 52, { [11417] = true, [11418] = true }
Game.Event("SPELLS_CHANGED"); Game.Wait(2)
W:Hide()
local quiet = Game.sounds
say("Trade", "Tee Bee", "LF portal TB", "guid-t")
is("shown", #L, 1); is("without a sound", Game.sounds, quiet); is("or opening the window", W:IsShown(), false)
W:Show()
is("greyed out", row(1).icon.texture.gray, true); is("faded", row(1).name.alpha, 0.45)
is("says what to learn", row(1).msg.text, "Learn Portal: Thunder Bluff")
is("no invite", row(1).invite:IsEnabled(), false)
row(1):Click("RightButton"); is("nor from the menu", Game.menu["Invite to group"].enabled, false)
row(1):Fire("OnEnter"); is("message on hover", Game.tip:find("LF portal TB", 1, true) ~= nil, true)
Game.spells[11420] = true
Game.Event("SPELLS_CHANGED"); Game.Wait(2)
is("normal once learned", row(1).icon.texture.gray, false); is("invite works", row(1).invite:IsEnabled(), true)
is("spell icon", row(1).icon.texture.texturePath, "spell11420")
is("message back", row(1).msg.text, "LF portal TB")
-- its icon casts it, with a protected button that's only there under the mouse and out of combat
is("not made until it's needed", ProfiteerServicesCast, nil)
Game.spellNames = { [11420] = "Portal: Thunder Bluff" }
local function hover() Game.mouseOver = true; row(1).icon:Fire("OnEnter"); Game.Frame() end
hover(); local cast = ProfiteerServicesCast
is("there on hover", cast:IsShown(), true); is("outside the window", cast.parent, UIParent)
is("casts on a left click", cast.attributes["*type1"], "spell"); is("the portal", cast.attributes.spell, "Portal: Thunder Bluff")
cast:Fire("OnEnter"); is("says so", Game.tip:find("Click to cast", 1, true) ~= nil, true)
cast:Fire("PostClick", "RightButton"); is("right click: the menu", Game.menu.title, "Tee Bee")
row(1).icon.left = 140; Game.Frame(); is("goes when the row moves", cast:IsShown(), false); row(1).icon.left = nil
hover(); Game.mouseOver = false; Game.Frame(); is("goes with the mouse", cast:IsShown(), false)
hover(); W:Hide(); Game.Frame(); is("goes with the window", cast:IsShown(), false); W:Show()
hover(); Game.Event("PLAYER_REGEN_DISABLED"); is("goes when combat starts", cast:IsShown(), false)
Game.combat = true; hover(); is("not in combat", cast:IsShown(), false); Game.combat = false
Game.spellNames = nil; hover(); is("the spell's number without a name", cast.attributes.spell, 11420)
local before = row(1).order; row(1).order = { result = before.result }; Game.Frame()
is("never someone else's", cast:IsShown(), false); row(1).order = before; Game.mouseOver = false; Game.Frame()
say("Trade", "Tee Bee", "any mage port?", "guid-t")
is("vaguer repeat keeps the city", row(1).want.text, "Portal: Thunder Bluff")
say("Trade", "Wat Er", "WTB water", "guid-w"); is("no water yet", #L, 1)
Game.spells[10140] = true; Game.Event("SPELLS_CHANGED"); Game.Wait(2)
say("Trade", "Wat Er", "WTB water", "guid-w"); is("water", row(1).want.text, "Mage water")
is("mage starter", A.Starter(), "LFW Blacksmith & Tailor, mage portals & water, PST!")
Game.level, Game.spells = 45, { [11417] = true, [11418] = true }
Game.Event("PLAYER_LEVEL_UP"); Game.Wait(2)
local count = #L
say("Trade", "Low Lee", "LF portal TB", "guid-l"); is("under 50: not shown", #L, count)
-- tips. trade(who, guid, money, extra) is a whole trade; extra: enchant, item, mine (money you gave), result = false
Game.level, Game.class, Game.spells = 60, "WARRIOR", {}
for i = #L, 1, -1 do ns.Orders.Remove(L[i]) end
wipe(ns.Tips.List())
local function trade(who, guid, money, extra)
  extra = extra or {}
  local first, last = who:match("^(%S+) (%S+)$")
  Game.trade = { first, last, guid, money = 0, mine = extra.mine, enchant = extra.enchant, item = extra.item }
  Game.Event("TRADE_SHOW")
  Game.Event("TRADE_ACCEPT_UPDATE", 0, 1) -- they accept, then change their offer, which takes it back
  Game.trade.money = money
  Game.Event("TRADE_ACCEPT_UPDATE", 0, 0)
  Game.Event("TRADE_ACCEPT_UPDATE", 1, 0)
  if extra.result ~= false then Game.Event("TRADE_ACCEPT_UPDATE", 1, 1) end
  local function done() if extra.result ~= false then Game.Event("UI_INFO_MESSAGE", 1, ERR_TRADE_COMPLETE) end end
  if not extra.closeFirst then done() end
  Game.trade.money = 0 -- the window empties as it closes
  Game.Event("TRADE_CLOSED")
  if extra.closeFirst then done() end
  Game.trade = nil
end
local function last() return ns.Tips.List()[#ns.Tips.List()] end
local function join(...) Game.group = { ... }; Game.Event("GROUP_ROSTER_UPDATE"); Game.Wait(2) end
ns.List.Show()
is("footer with nobody", W.tips.text, "No customers today")

say("Trade", "Tip Per", "LF tailor " .. BAG, "guid-tip"); ns.Orders.Invite(L[1])
is("invited isn't a customer yet", #ns.Tips.List(), 0)
join({ "Tip", "Per", "guid-tip" })
is("joined: a customer", #ns.Tips.List(), 1)
is("footer says not paid", W.tips.text:find("1 not paid", 1, true) ~= nil, true)
trade("Tip Per", "guid-tip", 0); is("handing over mats isn't paying", ns.Tips.HasPaid(last()), false)
trade("Tip Per", "guid-tip", 50000, { result = false }); is("a cancelled trade isn't paying", last().paid, 0)
trade("Tip Per", "guid-tip", 25000, { item = 14046 }); is("the tip", last().paid, 25000)
trade("Tip Per", "guid-tip", 5000, { closeFirst = true }); is("a second one is added, message after closing", last().paid, 30000)
is("still one customer", #ns.Tips.List(), 1)
is("row says paid", row(1).payment, "paid")
is("footer adds it up", W.tips.text, "Today: |cffffffff3g0s0c|r")
join(); Game.Wait(60)
say("Trade", "Tip Per", "LF tailor " .. BAG, "guid-tip"); join({ "Tip", "Per", "guid-tip" })
is("came back for the same thing: same customer", #ns.Tips.List(), 1)
join(); Game.Wait(31 * 60)
say("Trade", "Tip Per", "LF tailor " .. BAG, "guid-tip"); join({ "Tip", "Per", "guid-tip" })
Game.Wait(60 * 60); trade("Tip Per", "guid-tip", 0); is("still the same job an hour into the group", #ns.Tips.List(), 2)
is("half an hour later: a new job", #ns.Tips.List(), 2); is("not paid for this one", last().paid, 0)

-- the tooltip of a player you point at
local shown = {}
GameTooltip.AddLine = function(_, t) shown[#shown + 1] = t end
Game.unitTooltip(GameTooltip, { guid = "guid-tip" }); is("tooltip: not paid", shown[1], "Hasn't paid you")
Game.unitTooltip(GameTooltip, { guid = "guid-nobody" }); is("tooltip: others untouched", #shown, 1)
GameTooltip.AddLine = function(_, t) Game.tip = Game.tip .. "\n" .. t end
join()

-- people who weren't in the list
trade("Way Ward", "guid-way", 10000, { item = 14046 })
is("something you make: counted", last().label, "Tailoring: Runecloth Bag"); is("as tailoring", last().service, "tailoring")
trade("Pal Buddy", "guid-pal", 70000); is("money for nothing: kept, not counted", last().other, true)
is("not in the total", (ns.Tips.Totals("today")), 40000)
local n = #ns.Tips.List()
trade("Gift Ed", "guid-gift", 0, { item = 14046 }); trade("Ree Fund", "guid-ree", 0, { mine = 5000 })
is("no money and no enchant: nobody added", #ns.Tips.List(), n)
Game.class, Game.spells = "MAGE", { [11417] = true }; Game.Event("SPELLS_CHANGED"); Game.Wait(2)
Game.group = { { "Por", "Tal", "guid-por" } }
Game.Event("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 11417)
trade("Por Tal", "guid-por", 20000); is("a tip for your portal", last().label, "Portal: Orgrimmar")
trade("Not Here", "guid-not", 20000); is("but only from your group", last().other, true)
Game.group = {}; Game.class, Game.spells = "WARRIOR", {}; Game.Event("SPELLS_CHANGED"); Game.Wait(2)

-- the history panel
local H = ns.History
W.history:Click()
is("totals", H.total.text, "6g0s0c"); is("counts", H.count.text, "4 customers, 1 not paid")
is("by service", H.split.text, "Tailoring |cffffffff4g0s0c|r   Portals |cffffffff2g0s0c|r")
is("everyone listed, newest first", H.box.rows[1].job.name, "Not Here"); is("six rows", #H.box.rows, 6)
is("coins in columns", H.box.rows[2].money.texts[3].text:match("^%d+"), "2")
H.onlyUnpaid:Tick(); is("only not paid", #H.box.rows == 1 and H.box.rows[1].state.text, "Not paid"); H.onlyUnpaid:Tick()
H.search:SetText("TIP p"); is("found by name", #H.box.rows, 2)
H.search:SetText("portal"); is("found by service", #H.box.rows, 1)
H.search:SetText("nobody"); is("no match", #H.box.rows, 0); H.search:SetText("")
H.box.rows[1]:Click("RightButton"); Game.menu["Count as a tip"].pick()
is("counted by hand", H.total.text, "8g0s0c"); is("as other", H.split.text:find("Other", 1, true) ~= nil, true)
H.search:SetText("tip per"); H.box.rows[1]:Click("RightButton"); Game.menu["Mark as paid"].pick()
is("marked as paid", H.count.text, "5 customers, 0 not paid"); is("row", H.box.rows[1].state.text, "Paid")
H.box.rows[1]:Click("RightButton"); Game.menu["Mark as not paid"].pick(); is("and back", H.box.rows[1].state.text, "Not paid")
H.box.rows[1]:Click("RightButton"); Game.menu["Whisper"].pick(); is("whisper", table.remove(Game.told), "Tip Per")
H.box.rows[1]:Click("RightButton"); Game.menu["Remove from history"].pick(); is("removed", #H.box.rows, 1)
ns.Options.Show(); is("settings take its place", H.box:IsVisible(), false)
SlashCmdList.PROFITEERSERVICES("history way"); is("opened on a name", H.box.rows[1].job.name, "Way Ward")
is("and the settings close", ns.Options.soundButton == nil or ns.Options.soundButton:IsVisible(), false)
Game.days = 1; H.periods.today:Click(); H.search:SetText("")
is("tomorrow starts at nothing", H.total.text, "0g0s0c"); is("and lists nobody", #H.box.rows, 0)
H.periods.week:Click(); is("this week has it", H.total.text, "8g0s0c")
Game.days = 9; H.periods.week:Click(); is("not after a week", H.total.text, "0g0s0c")
H.periods.all:Click(); is("all time does", H.total.text, "8g0s0c")
H.Hide(); W:Hide() -- the stand-in makes new rows on every refresh, the game reuses them
for i = 1, 1000 do trade("Fill Er" .. i, "guid-fill" .. i, 100, { item = 14046 }) end
is("the list is limited", #ns.Tips.List(), 1000); is("the totals aren't", (ns.Tips.Totals("all")), 80000 + 100000)
wipe(ns.Tips.List()); ProfiteerServicesCharDB.tips = nil; Game.days = 0; H.Hide()
for i = #L, 1, -1 do ns.Orders.Remove(L[i]) end

-- whispers: full requests at any time, short ones only just after your advert
local function whisper(who, msg, guid) Game.Event("CHAT_MSG_WHISPER", msg, who, "", "", "", "", 0, 0, "", 0, 0, guid) end
Game.class, Game.spells = "MAGE", { [11417] = true, [11418] = true, [11420] = true }
Game.Event("SPELLS_CHANGED"); Game.Wait(16 * 60)
ns.List.Show()
local logged = #ns.db.log
whisper("Fri End", "inv", "guid-fri"); whisper("Fri End", "org", "guid-fri"); whisper("Fri End", "nice port", "guid-fri")
is("no advert lately: nothing", #L, 0); is("and private whispers aren't logged", #ns.db.log, logged)
whisper("Ask Er", "can someone port me to org", "guid-ask"); is("a full request counts", #L, 1); ns.Orders.Remove(L[1])
say("Trade", "Test Er", "hello all", "guid-me"); whisper("Fri End", "inv", "guid-fri")
is("other lines of yours aren't an advert", #L, 0)
say("Trade", "Test Er", "WTS mage portals, 1g each", "guid-me") -- typed by hand
local heard = Game.sounds
whisper("Whi Sper", "inv pls", "guid-whi")
is("a reply to it", L[1] and L[1].result.label, "Wants an invite"); is("alerts", Game.sounds, heard + 1)
row(1):Fire("OnEnter"); is("tooltip says whispered", Game.tip:find("Whispered you", 1, true) ~= nil, true)
is("location unknown", row(1).zone.label.text, "?")
whisper("Whi Sper", "org", "guid-whi"); is("then says where to", L[1].result.label, "Portal: Orgrimmar")
whisper("Whi Sper", "inv?", "guid-whi"); is("another inv keeps it", L[1].result.label, "Portal: Orgrimmar"); is("one row", #L, 1)
row(1).invite:Click(); is("invited", Game.invited[#Game.invited], "Whi Sper")
join({ "Whi", "Sper", "guid-whi" }); is("a customer", last().label, "Portal: Orgrimmar"); is("not paid", ns.Tips.HasPaid(last()), nil or false)
join()
whisper("Bare Inv", "+", "guid-bare"); join({ "Bare", "Inv", "guid-bare" })
is("customer without a service", last().service, "other")
Game.Event("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 11418)
trade("Bare Inv", "guid-bare", 10000); is("the portal says what it was", last().label, "Portal: Undercity")
is("as a portal", last().service, "portal"); is("one entry", #ns.Tips.List(), 2)
join()
SlashCmdList.PROFITEERSERVICES("whisper"); whisper("Off Now", "org", "guid-off"); is("turned off", #L, 0)
SlashCmdList.PROFITEERSERVICES("whisper")
Game.Wait(16 * 60); whisper("Late One", "org", "guid-late"); is("the advert is old", #L, 0)
W.post:Click(); whisper("Late One", "org", "guid-late"); is("posting makes it fresh", #L, 1)
wipe(ns.Tips.List()); ns.Orders.Remove(L[1])
Game.class, Game.spells = "WARRIOR", {}; Game.Event("SPELLS_CHANGED"); Game.Wait(2)

-- a city in the message
Game.zone = "Orgrimmar"
say("Trade", "Say Place", "LF tailor in org", "guid-place")
is("the city they say", row(1).zone.label.text, "Orgrimmar"); is("in your zone", ns.Where.State(L[1]), "here")
row(1).zone:Fire("OnEnter"); is("tooltip says how it's known", Game.tip:find("From their message", 1, true) ~= nil, true)
say("Trade", "Say Place", "LF tailor uc", "guid-place"); is("they moved", row(1).zone.label.text, "Undercity")
is("away", ns.Where.State(L[1]), "away")
say("Trade", "Say Place", "LF tailor", "guid-place"); is("kept when they don't say", row(1).zone.label.text, "Undercity")
Game.who = { { fullName = "Say Place", area = "Durotar" } }
row(1):Click(); Game.Event("WHO_LIST_UPDATE"); Game.Wait(1); is("looked up", row(1).zone.label.text, "Durotar")
say("Trade", "Say Place", "LF tailor in org", "guid-place"); is("which is surer", row(1).zone.label.text, "Durotar")
say("General", "Gen Say", "LF tailor in uc", "guid-gensay"); is("General is surer", row(1).zone.label.text, "Orgrimmar")
Game.who = {}
for i = #L, 1, -1 do ns.Orders.Remove(L[i]) end

-- only from where you are: people known to be elsewhere are left out, with an option each for crafts and portals
ns.db.awayCrafts, ns.db.awayPortals = false, false
ns.List.Show(); ns.List.Refresh(true)
local function names()
  local t = {}
  for i, r in ipairs(Game.rows) do t[i] = r.order.name:match("^%S+") end
  return table.concat(t, " ")
end
local rings = Game.sounds
W:Hide(); say("Trade", "Far Away", "LF tailor uc", "guid-far")
is("elsewhere: not shown", #ns.Orders.Shown(), 0); is("no sound", Game.sounds, rings)
is("doesn't open the window", W:IsShown(), false)
ns.List.Show(); is("no row", names(), "")
local text
for _, f in ipairs(Game.frames) do
  if type(f.text) == "string" and f.text:find("^No orders yet") then text = f.text end
end
is("says one is hidden", text and text:find("1 hidden: in another city", 1, true) ~= nil, true)
say("Trade", "Un Known", "LF tailor", "guid-unk"); is("unknown: not shown", names(), ""); is("nor heard", Game.sounds, rings)
SlashCmdList.PROFITEERSERVICES("awaycrafts"); is("shown when turned on", names(), "Un Far")
Game.who = { { fullName = "Un Known", area = "Undercity" } }
row(1):Click(); Game.Event("WHO_LIST_UPDATE"); Game.Wait(1)
SlashCmdList.PROFITEERSERVICES("awaycrafts"); is("one you looked up stays", names(), "Un")
is("in orange", ns.Where.State(row(1).order), "away"); Game.who = {}
say("General", "Gen Eral", "LF tailor", "guid-geral"); is("General is where you are", names(), "Gen Un")
is("with a sound", Game.sounds, rings + 1); ns.Orders.Dismiss(row(1).order)
whisper("Whi Unk", "LF tailor", "guid-wunk"); is("a whisper from anywhere", names(), "Whi Un")
say("Trade", "Whi Unk", "LF tailor", "guid-wunk"); is("still there once they post in Trade", names(), "Whi Un")
whisper("Whi Unk", "LF tailor, im in uc", "guid-wunk"); is("not when they say they're elsewhere", names(), "Un")
ns.Orders.Remove(ns.Orders.Find("whiunk"))
rings = Game.sounds - 1
say("Trade", "Near By", "LF tailor org", "guid-near"); is("here: shown", names(), "Near Un")
say("Trade", "Far Away", "LF tailor org", "guid-far"); is("shown once they're here", names(), "Far Near Un")
is("which is news", Game.sounds, rings + 3)
say("Trade", "Far Away", "LF tailor uc", "guid-far"); is("and gone when they leave", names(), "Near Un")
Game.zone = nil; Game.Wait(2); is("nothing goes on a loading screen", names():find("Near", 1, true) ~= nil, true)
Game.zone = "Undercity"; Game.Wait(2); is("in Undercity: theirs instead", names(), "Far Un")
Game.zone = "Orgrimmar"; Game.Wait(2); is("and back", names(), "Near Un")
ns.Orders.Invite(row(1).order); Game.zone = "Undercity"; Game.Wait(2); is("one you invited stays", names(), "Far Near Un")
Game.zone = "Orgrimmar"; Game.Wait(2)
Game.mouseOver = true; Game.zone = "Undercity"; Game.Wait(3); is("nothing moves under the mouse", names(), "Near Un Far")
Game.mouseOver = false; Game.zone = "Orgrimmar"; Game.Wait(2)
Game.class, Game.spells = "MAGE", { [11417] = true, [11418] = true, [10140] = true }
Game.Event("SPELLS_CHANGED"); Game.Wait(2)
say("Trade", "Por Ter", "LF port from uc to org", "guid-porter"); is("a portal from elsewhere", names(), "Near Un")
say("Trade", "Wat Er", "WTB water uc", "guid-water"); is("water too", names(), "Near Un")
SlashCmdList.PROFITEERSERVICES("awayportals"); is("portals and water on", names(), "Wat Por Near Un")
SlashCmdList.PROFITEERSERVICES("awaycrafts"); is("professions on too", names(), "Wat Por Far Near Un")
SlashCmdList.PROFITEERSERVICES("awayportals"); is("only professions", names(), "Far Near Un")
local ticks = {}
ns.Options.Show()
for _, f in ipairs(Game.frames) do
  if f.template == "UICheckButtonTemplate" and f:IsVisible() then ticks[#ticks + 1] = f end
end
SlashCmdList.PROFITEERSERVICES("awaycrafts"); is("off again", names(), "Near Un"); is("ticks found", #ticks > 5, true)
ns.Options.Hide()
Game.class, Game.spells = "WARRIOR", {}; Game.Event("SPELLS_CHANGED"); Game.Wait(2)
Game.guild = { { name = "Gil Die-Realm", zone = "Orgrimmar", online = true, guid = "guid-gil" } }
Game.Event("GUILD_ROSTER_UPDATE"); Game.Wait(2)
say("Trade", "Gil Die", "LF tailor", "guid-gil"); is("guild member here", names(), "Gil Near Un")
Game.guild[1].zone = "Durotar"; Game.Event("GUILD_ROSTER_UPDATE"); Game.Wait(2); is("until they leave", names(), "Near Un")
Game.guild = {}
ns.db.awayCrafts, ns.db.awayPortals = true, true
for i = #L, 1, -1 do ns.Orders.Remove(L[i]) end

-- choosing the sound
ns.Options.Show()
local soundButton = ns.Options.soundButton
is("whisper to start with", ns.Sound().name, "Whisper")
do
  soundButton:Click()
  is("all in the menu", Game.menu["Coins"] and Game.menu["Raid warning"] and Game.menu["Whisper"].isOn(), true)
  is("menu stays open", Game.menu["Coins"].pick(), MenuResponse.Refresh)
  is("plays it", Game.lastSound, 120); is("ticked", Game.menu["Coins"].isOn(), true)
  local before = Game.sounds
  Game.menu["Ready check"].pick(); is("cuts off the one before", Game.stopped, before)
  say("Trade", "Sou Nder", "LF tailor", "guid-sou"); is("used for a request", Game.lastSound, 8960)
  is("saved", ns.db.soundKey, "ready")
  SlashCmdList.PROFITEERSERVICES("sound"); is("off: can't be picked", soundButton:IsEnabled(), false)
  local heard = Game.sounds
  say("Trade", "Mut Ed", "LF tailor", "guid-mut"); is("off: silent", Game.sounds, heard)
  SlashCmdList.PROFITEERSERVICES("sound"); is("on again", soundButton:IsEnabled(), true)
  ns.db.soundKey = "gone"; is("an unknown one falls back", ns.Sound().name, "Whisper"); ns.db.soundKey = "whisper"
end
ns.Options.Toggle()

Game.level, Game.class, Game.spells = 60, "WARRIOR", {}
for i = #L, 1, -1 do ns.Orders.Remove(L[i]) end
ns.List.Show()

-- leaving a major city closes the window
is("on by default", ns.db.city, true)
ns.List.Show(); Game.Wait(1)
Game.map = 9001; Game.Wait(5); is("open in a part of the city", W:IsShown(), true)
Game.map = nil; Game.Wait(5); is("open on a loading screen", W:IsShown(), true)
Game.map = 1411; Game.Wait(1); Game.map = 1454; Game.Wait(5); is("open after a step outside", W:IsShown(), true)
Game.map = 1411; Game.Wait(4); is("closed after leaving", W:IsShown(), false)
local heard = Game.sounds
say("General", "Out Side", "LF tailor", "guid-out")
is("collected quietly", #L, 1); is("not opened", W:IsShown(), false); is("no sound", Game.sounds, heard)
Game.map = 1454; Game.Wait(1); say("Trade", "In Side", "LF tailor", "guid-in"); is("opens in a city again", W:IsShown(), true)
Game.instance = true; Game.Wait(4); is("closed in a dungeon", W:IsShown(), false)
SlashCmdList.PROFITEERSERVICES(""); Game.Wait(5); is("opened by hand it stays open", W:IsShown(), true)
W:Hide(); say("General", "Two Side", "LF tailor", "guid-two"); is("and works as usual", W:IsShown(), true)
Game.instance = false; Game.Wait(1); SlashCmdList.PROFITEERSERVICES("city")
Game.map = 1411; Game.Wait(5); is("turned off: stays open", W:IsShown(), true)
SlashCmdList.PROFITEERSERVICES("city"); Game.map = 1454; Game.Wait(1)

Game.class, Game.level, Game.spells = "MAGE", 45, { [11417] = true, [11418] = true }
Game.Event("SPELLS_CHANGED"); Game.Wait(2)
SlashCmdList.PROFITEERSERVICES("status")
is("status lists portals", table.concat(Game.chat, "\n"):find("Portals: Orgrimmar, Undercity", 1, true) ~= nil, true)
return checks, table.concat(bad, "\n")
'''


FRESH = r'''
local ns = ...
local bad, checks = {}, 0
local function is(what, got, want)
  checks = checks + 1
  if got ~= want then
    bad[#bad + 1] = ("new player: %s: expected %s, got %s"):format(what, tostring(want), tostring(got))
  end
end
local function general(who, msg, guid)
  Game.Event("CHAT_MSG_CHANNEL", msg, who, "", "1. General - Orgrimmar", "", "", 0, 1, "General", 0, 0, guid)
end
local L, Tut = ns.Orders.list, ns.Tutorial
Game.combat = true
Game.Event("ADDON_LOADED", "ProfiteerServices")
Game.Event("PLAYER_LOGIN")
Game.Event("PLAYER_ENTERING_WORLD", true, false)
Game.Wait(6); is("no tutorial in combat", Tut.On(), false)
Game.combat = false
Game.Wait(1); is("then the tutorial", Tut.On(), true)
local W, card = ProfiteerServicesFrame, Tut.card
is("window open", W:IsShown(), true); is("one made-up request", #Game.rows, 1)
is("for something you do", Game.rows[1].want.text, "Blacksmith wanted")
is("no sound", Game.sounds, 0)
general("Bram Oak", "LF tailor", "guid-bram"); is("real ones wait", #L, 1)
is("first step", card.count.text, "1 / 8"); is("no way back", card.back:IsEnabled(), false)
local seen = { card.title.text }
card.next:Click(); seen[2] = card.title.text; is("back works", card.back:IsEnabled(), true)
card.back:Click(); is("back to the first", card.count.text, "1 / 8")
Tut.mark:Click(); is("the outlined part goes on too", card.title.text, "Whisper them")
local dark = {}
local function Dark()
  local n = 0
  for _, b in ipairs(Tut.blocks) do if b:IsShown() then n = n + 1 end end
  dark[#dark + 1] = n
end
for i = 3, 8 do
  is("outline on step " .. i - 1, Tut.mark:IsShown(), true); Dark()
  card.next:Click(); seen[i] = card.title.text
end
is("every step", table.concat(seen, ", "), "Requests show up here, Whisper them, Find out where they are, Invite them, "
  .. "Post your advert, Your tips, Keep it out of the way, One thing to do now")
is("window still full size", W.width, 440)
is("says to open the windows", card.body.text:find("each of your profession windows once", 1, true) ~= nil, true)
is("nothing to point at", Tut.mark:IsShown(), false); Dark()
is("dark parts: name, look up, invite, then none", table.concat(dark, " "), "4 3 4 0 0 0 0")
local label
for _, f in ipairs(Game.frames) do if f.parent == card.next and f.text ~= "" then label = f.text end end
is("ends with Done", label, "Done")
Game.Wait(20)
card.next:Click(); is("over", Tut.On(), false); is("card gone", card:IsShown(), false)
is("made-up request gone", #L, 0)
Game.Wait(1); is("the real one is listed", #L == 1 and L[1].name, "Bram Oak"); is("with a sound", Game.sounds, 1)
is("with the time it was heard", GetTime() - L[1].time >= 20, true)
is("remembered", ProfiteerServicesDB.tutorial, true)
is("nobody invited, whispered or looked up", #Game.invited + #Game.told, 0); is("no /who", Game.whoQuery, nil)

-- again by hand, closed halfway
Game.bottom = 40
SlashCmdList.PROFITEERSERVICES("tutorial"); is("again", Tut.On(), true); is("yours put aside", L[1].name, "Nell Harrow")
general("Old One", "LF tailor", "guid-old"); Game.Wait(400)
general("Ann Bee", "LF tailor", "guid-ann")
W:Hide(); is("closing the window ends it", Tut.On(), false); is("and it stays closed for now", W:IsShown(), false)
Game.Wait(1); is("only recent ones are listed", ns.Orders.Find("oldone"), nil)
is("and Ann", ns.Orders.Find("annbee") ~= nil, true); is("which opens the window", W:IsShown(), true)
W.minimize:Click(); SlashCmdList.PROFITEERSERVICES("tutorial"); is("opens fully if minimized", W.width, 440)
card.skip:Click(); is("skipped", Tut.On(), false)
is("skipping still says what to open", Game.chat[#Game.chat]:find("open your Blacksmithing, Tailoring", 1, true) ~= nil,
  true)
SlashCmdList.PROFITEERSERVICES("tutorial"); SlashCmdList.PROFITEERSERVICES("demo")
is("demo ends it", Tut.On(), false); is("demo rows", #L, 5)
SlashCmdList.PROFITEERSERVICES("tutorial"); is("and the other way round", ns.demo, false); is("one row", #L, 1)
card.close:Click(); is("back to yours", ns.Orders.Find("annbee") ~= nil, true)
Game.Wait(10); is("doesn't come back by itself", Tut.On(), false)

ns.Options.Show(); ns.History.Show()
is("no history yet", #ns.Tips.List(), 0)
W.post:Click(); is("starter advert posted", #Game.posts, 1)
for name in pairs(_G) do
  if not Before[name] and name ~= "Before" and not name:find("^ProfiteerServices")
    and not name:find("PROFITEERSERVICES") then is("stray global " .. tostring(name), 1, 0) end
end
return checks, table.concat(bad, "\n")
'''


def main():
    lua = lua51.LuaRuntime(unpack_returned_tuples=True)
    compile_ = lua.execute("return function(s, n) return assert(loadstring(s, '@' .. n)) end")

    def read(path):
        with open(path, encoding="utf-8") as f:
            return f.read()

    compile_(read(os.path.join(HERE, "game.lua")), "game.lua")()
    ns = lua.table()
    toc = read(os.path.join(ADDON, "ProfiteerServices.toc"))
    for name in re.findall(r"^(\S+\.lua)\s*$", toc, re.M):
        compile_(read(os.path.join(ADDON, name)), name)("ProfiteerServices", ns)
    checks, bad = compile_(FLOW, "flow")(ns, BAG, SPIKE, OTHER)

    # a brand-new player: nothing saved yet, and only our own names added to the game's
    lua = lua51.LuaRuntime(unpack_returned_tuples=True)
    compile_ = lua.execute("return function(s, n) return assert(loadstring(s, '@' .. n)) end")
    compile_(read(os.path.join(HERE, "game.lua")), "game.lua")()
    lua.execute("ProfiteerServicesDB, ProfiteerServicesCharDB = nil, nil; Before = {}; for k in pairs(_G) do Before[k] = true end")
    ns = lua.table()
    for name in re.findall(r"^(\S+\.lua)\s*$", toc, re.M):
        compile_(read(os.path.join(ADDON, name)), name)("ProfiteerServices", ns)
    more, worse = compile_(FRESH, "fresh")(ns)
    checks, bad = checks + more, "\n".join(filter(None, (bad, worse)))
    if bad:
        print(bad)
    failed = len(bad.splitlines()) if bad else 0
    print(f"{checks - failed} passed, {failed} failed")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
