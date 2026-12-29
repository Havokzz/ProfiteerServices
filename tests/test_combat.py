"""Profiteer Services in combat: the whole add-on against tests/game.lua and combat.py.

Usage:  E:\\Python311\\python tests\\test_combat.py [path to another copy's ProfiteerServices folder]

Requests keep coming in during a fight, so the window has to keep working then. What the game blocks is the portal
button (a secure one), and what it hides is chat, names and GUIDs (inside instances, and for strangers).
"""
import os
import re
import sys

from lupa import lua51

from combat import COMBAT

HERE = os.path.dirname(os.path.abspath(__file__))
ADDON = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, "..", "ProfiteerServices")

# A mage who can open a portal to Stormwind and Ironforge, in Orgrimmar.
WORLD = r"""
COMBAT.Parent = function(frame) return rawget(frame, "parent") end
Game.class = "MAGE"
for _, id in ipairs({ 10059, 11416, 11417, 11418, 11419, 11420, 3561, 3562, 3563, 3565, 3566, 3567 }) do
  Game.spells[id] = true
end
Game.spellNames = setmetatable({}, { __index = function(_, id) return "Spell" .. id end })
local bare = { UnitFullName = UnitFullName, UnitGUID = UnitGUID }
Cover("GetPlayerInfoByGUID", "GetTargetTradeMoney", "GetPlayerTradeMoney", "GetTradeTargetItemInfo",
  "GetTradePlayerItemInfo", "C_FriendList.GetWhoInfo", "C_FriendList.GetFriendInfoByIndex",
  "C_BattleNet.GetGameAccountInfoByGUID", "GetGuildRosterInfo")
for name, real in pairs(bare) do -- your own name is never hidden
  _G[name] = function(unit)
    if unit == "player" or not COMBAT.hidden then return real(unit) end
    if real(unit) then return Secret("Bram"), Secret("Oak") end
  end
end
errors = {}
function Try(what, fn, ...)
  local ok, err = pcall(fn, ...)
  if not ok then errors[#errors + 1] = what .. ": " .. tostring(err) end
end
function Say(channel, who, msg, guid)
  if COMBAT.hidden then who, msg, guid = Secret(who), Secret(msg), Secret(guid) end
  if channel == "Yell" then
    Try("yell", Game.Event, "CHAT_MSG_YELL", msg, who, "", "", "", "", 0, 0, "", 0, 0, guid)
  elseif channel == "Whisper" then
    Try("whisper", Game.Event, "CHAT_MSG_WHISPER", msg, who, "", "", "", "", 0, 0, "", 0, 0, guid)
  else
    Try("channel", Game.Event, "CHAT_MSG_CHANNEL", msg, who, "", "2. " .. channel .. " - City", "", "", 0, 2, channel,
      0, 0, guid)
  end
end
function Each(fn)
  local list = {}
  for i, f in ipairs(Game.frames) do list[i] = f end
  for _, f in ipairs(list) do fn(f) end
end
function EveryEvent()
  local seen, list = {}, {}
  Each(function(f) for e in pairs(f.events) do if not seen[e] then seen[e] = true; list[#list + 1] = e end end end)
  table.sort(list)
  for _, e in ipairs(list) do
    if e ~= "ADDON_LOADED" and e ~= "PLAYER_LOGIN" and not e:find("^PLAYER_REGEN") and not e:find("^CHAT_MSG") then
      if e == "UNIT_SPELLCAST_SUCCEEDED" then
        local id = COMBAT.hidden and Secret(10059) or 10059
        Try(e, Game.Event, e, "player", id, id)
      else
        Try(e, Game.Event, e)
      end
    end
  end
end
function EnterCombat(hidden, says)
  Game.Event("PLAYER_REGEN_DISABLED") -- still allowed to touch secure frames here
  COMBAT.on, COMBAT.hidden, COMBAT.says = true, hidden, says
end
function LeaveCombat()
  COMBAT.on, COMBAT.hidden, COMBAT.says = false, false, true
  Game.Event("PLAYER_REGEN_ENABLED")
end
PORTAL = "WTB portal to Thunder Bluff"
function Wait(n) Try("wait", Game.Wait, n) end
function HoverIcons() for _, r in ipairs(Game.rows or {}) do Try("icon", r.icon.Fire, r.icon, "OnEnter") end end
function Cast() return ProfiteerServicesCast and ProfiteerServicesCast:IsShown() or false end
function Everything()
  local open = COMBAT.hidden -- a line outside an instance too: the fight alone hides nothing
  Say("Trade", "Ann Bee", PORTAL, "guid-ann"); Say("Yell", "Cid Dee", PORTAL, "guid-cid")
  Say("Whisper", "Eve Fay", PORTAL, "guid-eve")
  COMBAT.hidden = false
  Say("Trade", "Gus Hay", PORTAL, "guid-gus"); Say("General", "Ivy Jay", "LF enchanter", "guid-ivy")
  COMBAT.hidden = open
  HoverIcons(); Wait(2); EveryEvent(); Wait(2)
  for _, r in ipairs(Game.rows or {}) do
    for _, script in ipairs({ "OnEnter", "OnLeave" }) do Try(script, r.Fire, r, script) end
    if r.zone then Try("zone", r.zone.Click, r.zone) end
  end
  if ProfiteerServicesCast then Try("cast", ProfiteerServicesCast.Fire, ProfiteerServicesCast, "OnLeave") end
  EveryEvent(); Wait(12)
  for _, c in ipairs({ "", "", "log", "help" }) do
    for _, fn in pairs(SlashCmdList) do Try("command " .. c, fn, c) end
    Wait(1)
  end
end
"""


class Services:
    def __init__(self, saved=True):
        self.lua = lua51.LuaRuntime(unpack_returned_tuples=True)
        self.compile = self.lua.execute("return function(s, n) return assert(loadstring(s, '@' .. n)) end")
        self.run("tests/game.lua", os.path.join(HERE, "game.lua"))
        self.lua.execute(COMBAT)
        self.lua.execute(WORLD)
        if not saved:
            self.lua.execute("ProfiteerServicesDB, ProfiteerServicesCharDB = nil, nil")
        self.lua.globals().NS = self.ns = self.lua.table()

    def run(self, name, path, *args):
        with open(path, encoding="utf-8") as f:
            return self.compile(f.read(), name)(*args)

    def start(self, combat=None):
        """combat: (hidden, says) for a login during a fight. The lockdown comes once the files are in."""
        with open(os.path.join(ADDON, "ProfiteerServices.toc"), encoding="utf-8") as f:
            files = re.findall(r"^(\S+\.lua)\s*$", f.read(), re.M)
        if combat:
            hidden, says = ("true" if v else "false" for v in combat)
            self.lua.execute(f"COMBAT.hidden, COMBAT.says = {hidden}, {says}")
        for name in files:
            self.run(name, os.path.join(ADDON, name), "ProfiteerServices", self.ns)
        if combat:
            self.lua.execute("COMBAT.on = true")
        self.lua.execute('Game.Event("ADDON_LOADED", "ProfiteerServices"); Game.Event("PLAYER_LOGIN")')
        self.lua.execute("NS.db.awayPortals = true")
        return self

    def clean(self, before=()):
        errors = sorted({str(e).splitlines()[0] for e in self.lua.globals().errors.values()} - set(before))
        blocked = sorted(set(self.lua.globals().COMBAT.blocked.values()))
        assert not errors, "errors:\n" + "\n".join(errors)
        assert not blocked, "blocked in combat:\n" + "\n".join(blocked)


CASES = []


def case(name):
    def add(fn):
        CASES.append((name, fn))
        return fn
    return add


@case("out of combat it runs clean, and the portal button is there under the mouse")
def calm():
    game = Services().start()
    game.lua.execute("Game.mouseOver = true; Say('Trade', 'Ann Bee', PORTAL, 'guid-ann')"
                     "assert(#NS.Orders.list == 1, 'orders: ' .. #NS.Orders.list)"
                     "HoverIcons(); assert(Cast(), 'no portal button'); Everything()")
    game.clean()


MODES = {"values hidden": (True, True), "values hidden without the game saying so": (True, False),
         "nothing hidden": (False, True)}
for label, mode in MODES.items():
    lua_mode = ", ".join(str(v).lower() for v in mode)

    @case("everything it does in combat, " + label)
    def fight(lua_mode=lua_mode):
        game = Services().start()
        game.lua.execute(f"Game.mouseOver = true; Everything(); EnterCombat({lua_mode}); Everything();"
                         "LeaveCombat(); Everything()")
        game.clean()

    @case("logging in during a fight, nothing saved yet, " + label)
    def login(mode=mode):
        game = Services(saved=False).start(combat=mode)
        game.lua.execute("Game.mouseOver = true; Everything(); LeaveCombat(); Everything()")
        game.clean()


@case("the portal button goes as the fight starts, stays away during it, and is back after")
def button():
    game = Services().start()
    game.lua.execute("""
      Game.mouseOver = true; Say("Trade", "Ann Bee", PORTAL, "guid-ann"); HoverIcons(); assert(Cast())
      EnterCombat(false, true); assert(not Cast(), "left on screen")
      HoverIcons(); Wait(3); assert(not Cast(), "shown in combat")
      LeaveCombat(); HoverIcons(); assert(Cast(), "not back after the fight")
    """)
    game.clean()


@case("the window isn't protected, so it opens, fills and closes in combat")
def window():
    game = Services().start()
    game.lua.execute("""
      Game.mouseOver = true; Say("Trade", "Ann Bee", PORTAL, "guid-ann"); HoverIcons()
      assert(IsProtectedFrame(ProfiteerServicesCast), "the stand-in should know the button is secure")
      assert(not IsProtectedFrame(ProfiteerServicesFrame), "the window is protected by the button")
      EnterCombat(false, true); ProfiteerServicesFrame:Hide()
      Say("Trade", "Gus Hay", PORTAL, "guid-gus"); assert(#NS.Orders.list == 2, "a request was missed")
      assert(ProfiteerServicesFrame:IsShown(), "didn't open")
    """)
    game.clean()


@case("hidden chat is skipped: no request, and nothing in the log")
def hidden():
    game = Services().start()
    game.lua.execute("""
      EnterCombat(true, false)
      for _, c in ipairs({ "Trade", "General", "Yell", "Whisper" }) do Say(c, "Ann Bee", PORTAL, "guid-ann") end
      assert(#NS.Orders.list == 0 and #NS.db.log == 0)
    """)
    game.clean()


@case("a hidden GUID still gives a request, by name")
def guid():
    game = Services().start()
    game.lua.execute("""
      EnterCombat(false, true)
      Game.Event("CHAT_MSG_YELL", PORTAL, "Ann Bee", "", "", "", "", 0, 0, "", 0, 0, Secret("guid-ann"))
      assert(#NS.Orders.list == 1, "no request"); assert(NS.Orders.list[1].guid == nil, "kept a hidden GUID")
    """)
    game.clean()


def main():
    bad = 0
    for name, fn in CASES:
        try:
            fn()
            print("ok  ", name)
        except (AssertionError, lua51.LuaError) as error:
            bad += 1
            print("FAIL", name)
            print("\n".join("       " + line for line in str(error).splitlines()[:12]))
    print(f"{len(CASES) - bad} of {len(CASES)} passed")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
