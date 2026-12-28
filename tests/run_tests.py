"""Runs Profiteer Services' matcher over tests/lines.txt outside the game.

Usage:  E:\\Python311\\python tests\\run_tests.py [-v]
Needs lupa (Lua 5.1, the game's version). Exits 1 if any line doesn't match what's expected.
"""
import os
import re
import sys

from lupa import lua51

HERE = os.path.dirname(os.path.abspath(__file__))
ADDON = os.path.join(HERE, "..", "ProfiteerServices")

LINK = re.compile(r"\[(item|enchant|spell):(\d+):([^\]]+)\]")
COLOR = {"item": "ff1eff00", "enchant": "ffffd000", "spell": "ff71d5ff"}


def to_chat(line):
    """[item:14046:Runecloth Bag] -> a real chat link."""
    def link(m):
        kind, ident, name = m.groups()
        data = f"item:{ident}::::::::60:::::::" if kind == "item" else f"{kind}:{ident}"
        return f"|c{COLOR[kind]}|H{data}|h[{name}]|h|r"
    return LINK.sub(link, line)


def load(lua, path, ns):
    with open(path, encoding="utf-8") as f:
        src = f.read()
    chunk = lua.execute(
        "return function(src, name) local f, err = loadstring(src, '@' .. name) "
        "if not f then error(err) end return f end"
    )(src, os.path.basename(path))
    return chunk("ProfiteerServices", ns)


def main():
    verbose = "-v" in sys.argv
    lua = lua51.LuaRuntime(unpack_returned_tuples=True)
    ns = lua.table()
    for name in ("Data.lua", "Match.lua"):
        load(lua, os.path.join(ADDON, name), ns)
    book_src = open(os.path.join(HERE, "book.lua"), encoding="utf-8").read()
    book = lua.execute("return function(src, ns) return loadstring(src, '@book.lua')(ns) end")(book_src, ns)

    classify = ns.Match.Classify
    passed = failed = 0
    where = None
    reply = False  # "= reply": the lines are whispers just after your advert
    with open(os.path.join(HERE, "lines.txt"), encoding="utf-8") as f:
        for number, raw in enumerate(f, 1):
            raw = raw.rstrip("\n")
            if not raw.strip() or raw.startswith("#"):
                continue
            if raw.startswith("= "):  # "= mage horde 60", "= no mage"
                who = raw[2:].strip()
                if who.startswith("skill "):
                    book.setRank(int(who[6:]))
                    continue
                if who in ("reply", "no reply"):
                    reply = who == "reply"
                    continue
                where = who.split()[1:] if who.startswith("where ") else None  # "= where horde portal"
                if where:
                    continue
                book.setMage(who[5:] if who.startswith("mage ") else None)
                continue
            expected, _, line = raw.partition(" | ")
            expected = expected.strip()
            if where:
                side = ns.CITIES[where[0].capitalize()]
                city = ns.Match.CityIn(to_chat(line), side, "portal" in where)
                got = city.name if city else "-"
                passed, failed = passed + (got == expected), failed + (got != expected)
                if got != expected:
                    print(f"  FAIL line {number}: {line!r}\n       expected {expected!r}, got {got!r}")
                continue
            result, reason, for_you = classify(to_chat(line), book, reply)
            got = result.label if result else "-"
            if result and result.learn:
                got += " (learn " + ", ".join(result.learn.values()) + ")"
            why = "" if result else f"  ({reason})"
            if got == expected:
                passed += 1
                if verbose:
                    print(f"  ok   {line!r} -> {got}{why}")
            else:
                failed += 1
                print(f"  FAIL line {number}: {line!r}\n       expected {expected!r}, got {got!r}{why}")
    print(f"{passed} passed, {failed} failed")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
