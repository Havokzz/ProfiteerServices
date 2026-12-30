-- A pretend character for the matcher tests: Enchanting, Tailoring and Cooking read, Blacksmithing
-- trained but its window never opened. Enchant names are real ones from Forever.
local ns = ...

local recipes = {
  enchanting = {
    { id = 20034, name = "Enchant Weapon - Crusader" },
    { id = 1230001, name = "Enchant Weapon - Grand Crusader" },
    { id = 13898, name = "Enchant Weapon - Fiery Weapon" },
    { id = 20015, name = "Enchant Cloak - Agility" },
    { id = 1230002, name = "Enchant Bracer - Agility" },
    { id = 23800, name = "Enchant Weapon - Agility" },
    { id = 27837, name = "Enchant 2H Weapon - Agility" },
    { id = 20023, name = "Enchant Boots - Greater Agility" },
    { id = 1230003, name = "Enchant Bracer - Greater Agility" },
    { id = 20012, name = "Enchant Gloves - Greater Agility" },
    { id = 13890, name = "Enchant Boots - Speed" },
    { id = 13882, name = "Enchant Cloak - Lesser Agility" },
    { id = 20011, name = "Enchant Bracer - Superior Stamina" },
    { id = 13947, name = "Enchant Gloves - Riding Skill" },
    { id = 20032, name = "Enchant Weapon - Lifestealing" },
    { id = 21931, name = "Enchant Weapon - Winter's Might" },
    { id = 25127, name = "Lesser Mana Oil", item = 20747 },
  },
  tailoring = {
    { id = 18405, name = "Runecloth Bag", item = 14046 },
    { id = 18445, name = "Mooncloth Bag", item = 14155 },
    { id = 18401, name = "Bolt of Runecloth", item = 14048 },
    { id = 18457, name = "Robe of the Archmage", item = 14152 },
  },
  cooking = {
    { id = 18247, name = "Grilled Squid", item = 13928 },
    { id = 25659, name = "Dirge's Kickin' Chimaerok Chops", item = 21023 },
  },
}
local has = { enchanting = true, tailoring = true, cooking = true, blacksmithing = true }

local byItem, bySpell, byName, lists = {}, {}, {}, {}
for key, list in pairs(recipes) do
  lists[key] = {}
  for _, e in ipairs(list) do
    e.prof = key
    e.slot, e.effect = ns.Match.ParseEnchant(e.name)
    e.enchant = e.effect and true or nil
    if e.item then byItem[e.item] = e end
    bySpell[e.id] = e
    byName[e.name:lower()] = e
    table.insert(lists[key], e)
  end
end

-- The mages the "= mage ..." sections of lines.txt switch to.
local mages = {
  ["horde 60"] = { level = 60, faction = "Horde", water = true,
                   known = { Orgrimmar = true, Undercity = true, ["Thunder Bluff"] = true } },
  ["horde 52 without TB"] = { level = 52, faction = "Horde", known = { Orgrimmar = true, Undercity = true } },
  ["horde 45"] = { level = 45, faction = "Horde", known = { Orgrimmar = true, Undercity = true } },
  ["horde 41 without UC"] = { level = 41, faction = "Horde", known = { Orgrimmar = true } },
  ["horde 39"] = { level = 39, faction = "Horde", known = {} },
  ["alliance 60"] = { level = 60, faction = "Alliance", water = true,
                      known = { Stormwind = true, Ironforge = true, Darnassus = true } },
}
local mage
local rank = 300 -- "= skill 210" changes it, for every profession

return {
  setRank = function(value) rank = value end,
  rank = function(key) return has[key] and rank or nil end,
  setMage = function(name)
    mage = name and (mages[name] or error("no such mage: " .. name)) or nil
  end,
  mage = function() return mage end,
  has = function(key) return has[key] or false end,
  scanned = function(key) return lists[key] ~= nil end,
  byItem = function(id) return byItem[id] end,
  bySpell = function(id) return bySpell[id] end,
  byName = function(name) return byName[name] end,
  list = function(key) return lists[key] end,
}
