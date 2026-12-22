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

-- not orders: your own line (full name in chat, first name in UnitName), other channels
say("Trade", "Cpt Havokzz", "LF tailor", "guid-me")
say("Trade", "Cpt Havokzz", "LF tailor")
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
is("no invite button in group", row(1).invite:IsEnabled(), false)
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
Game.mouseOver = false
Game.Wait(1); is("caught up", row(1).order.name, "Zed Zee")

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

-- invited customers stay, others expire
say("Trade", "Kit Kat", "LF tailor", "guid-kit")
ns.Orders.Invite(L[1])
Game.Wait(301)
is("only the invited one left", #L, 1)
is("which one", L[1].name, "Kit Kat")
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

-- demo rows do nothing real; commands
local invites = #Game.invited
SlashCmdList.PROFITEERSERVICES("demo")
is("demo rows", #Game.rows, 3)
for i = 1, 3 do row(i).invite:Click(); row(i).name:Click(); row(i).zone:Click() end
is("demo invites nobody", #Game.invited, invites)
row(1):Click("RightButton"); Game.menu["Blacklist player"].pick()
is("demo blacklists nobody", next(ProfiteerServicesDB.blacklist), nil)
SlashCmdList.PROFITEERSERVICES(""); is("toggle hides", ProfiteerServicesFrame:IsShown(), false)
SlashCmdList.PROFITEERSERVICES(""); is("toggle shows", ProfiteerServicesFrame:IsShown(), true)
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

-- the settings: advert box, ticks, blacklist
W.gear:Click()
local box
for _, f in ipairs(Game.frames) do
  if f.scripts.OnTextChanged then box = f end
end
is("box has the starter", box:GetText(), "LFW Blacksmith & Tailor, PST!")
is("starter isn't saved", ProfiteerServicesCharDB.advert.text, nil)
ChatFrameUtil.InsertLink(BAG); is("links ignored without focus", box:GetText():find("Runecloth", 1, true), nil)
box:SetFocus(); box:SetText("Bags!\n  Cheap "); ChatFrameUtil.InsertLink("|cnIQ1:|Hitem:14046::::|h[Runecloth Bag]|h|r")
is("saved on one line", ProfiteerServicesCharDB.advert.text, "Bags! Cheap |cnIQ1:|Hitem:14046::::|h[Runecloth Bag]|h|r")
is("a link counts as its name", A.Length(A.Text()), #"Bags! Cheap [Runecloth Bag]")
box:SetText(("x"):rep(256)); W.post:Click(); is("too long isn't posted", #Game.posts, 3)
box:SetText(""); box:ClearFocus(); is("emptied goes back to the starter", box:GetText(), "LFW Blacksmith & Tailor, PST!")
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
W.gear:Click()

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
SlashCmdList.PROFITEERSERVICES("status")
is("status lists portals", table.concat(Game.chat, "\n"):find("Portals: Orgrimmar, Undercity", 1, true) ~= nil, true)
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
    if bad:
        print(bad)
    failed = len(bad.splitlines()) if bad else 0
    print(f"{checks - failed} passed, {failed} failed")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
