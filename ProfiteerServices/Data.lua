-- Profiteer Services: professions and the word lists the matcher uses.
-- Everything is matched as whole words, lower case, with punctuation removed. A word is either on a list or it
-- isn't, except for the long ones in ns.TYPO_WORDS, which may have one letter wrong.

local _, ns = ...

---------------------------------------------------------------------------
-- Professions
--   key      used in saved variables
--   skill    the game's skill line ID (GetProfessionInfo, GetBaseProfessionInfo().professionID)
--   noun     what a row says for a request that names no item ("Enchanter wanted")
--   words    count anywhere in the line
--   askWords count only straight after an asking word ("LF BS", "need a cook", "any enchants?"),
--            because on their own they turn up in normal chat
---------------------------------------------------------------------------
ns.PROFS = {
  { key = "enchanting", name = "Enchanting", skill = 333, noun = "Enchanter",
    icon = "Interface\\Icons\\Trade_Engraving",
    words = { "enchanter", "enchanters", "enchanting", "ench", "chanter", "chanters", "enchant", "enchants" },
    askWords = {} },
  { key = "blacksmithing", name = "Blacksmithing", skill = 164, noun = "Blacksmith",
    icon = "Interface\\Icons\\Trade_BlackSmithing",
    words = { "blacksmith", "blacksmiths", "blacksmithing", "armorsmith", "weaponsmith" },
    askWords = { "bs", "smith" } },
  { key = "leatherworking", name = "Leatherworking", skill = 165, noun = "Leatherworker",
    icon = "Interface\\Icons\\Trade_LeatherWorking",
    words = { "leatherworker", "leatherworkers", "leatherworking", "lw" },
    askWords = {} },
  { key = "tailoring", name = "Tailoring", skill = 197, noun = "Tailor",
    icon = "Interface\\Icons\\Trade_Tailoring",
    words = { "tailor", "tailors", "tailoring" },
    askWords = {} },
  { key = "alchemy", name = "Alchemy", skill = 171, noun = "Alchemist",
    icon = "Interface\\Icons\\Trade_Alchemy",
    words = { "alchemist", "alchemists", "alchemy", "alch" },
    askWords = { "transmute", "transmutes", "xmute" } },
  { key = "engineering", name = "Engineering", skill = 202, noun = "Engineer",
    icon = "Interface\\Icons\\Trade_Engineering",
    words = { "engineer", "engineers", "engineering", "engi" },
    askWords = {} },
  { key = "jewelcrafting", name = "Jewelcrafting", skill = 755, noun = "Jewelcrafter",
    icon = "Interface\\Icons\\INV_Misc_Gem_01",
    words = { "jewelcrafter", "jewelcrafters", "jewelcrafting", "jc" },
    askWords = {} },
  { key = "inscription", name = "Inscription", skill = 773, noun = "Scribe",
    icon = "Interface\\Icons\\INV_Inscription_Tradeskill01",
    words = { "scribe", "inscription" },
    askWords = {} },
  { key = "cooking", name = "Cooking", skill = 185, noun = "Cook",
    icon = "Interface\\Icons\\INV_Misc_Food_15",
    words = {},
    askWords = { "cook", "cooking" } },
}

ns.PROF_BY_KEY, ns.PROF_BY_SKILL, ns.PROF_BY_NAME = {}, {}, {}
for _, p in ipairs(ns.PROFS) do
  ns.PROF_BY_KEY[p.key] = p
  ns.PROF_BY_SKILL[p.skill] = p
  ns.PROF_BY_NAME[p.name:lower()] = p
end

-- Secondary professions: Forever's GetProfessions leaves their places empty, so they're found in the
-- skills list instead, and never forgotten just because GetProfessions doesn't list them.
ns.SECONDARY = { cooking = true }

---------------------------------------------------------------------------
-- Asking
---------------------------------------------------------------------------
-- One of these makes a line a request. "any", "can", "who" and a lone "?" don't: they're in half of
-- all chat. ("any" still counts straight before a profession word: "any LW?")
ns.ASK_WORDS = { "lf", "wtb", "need", "needs", "needed", "needing", "anyone", "anybody", "someone",
                 "somebody", "buying" }
-- words that can sit between "any" and the profession: "any 300 tailors on?", "any good lvl 300 enchanters?"
ns.ANY_FILLER = { good = true, max = true, maxed = true, lvl = true, level = true, skilled = true, skill = true,
                  online = true, friendly = true, kind = true }
ns.ASK_PHRASES = { "looking for", "lookin for", "who can" }

---------------------------------------------------------------------------
-- Lines that are never orders
---------------------------------------------------------------------------
-- crafters advertising
ns.SELL_WORDS = { "wts", "wtt", "lfw", "selling", "sell", "sells", "offering" }
ns.SELL_PHRASES = { "i can make", "i can craft", "i can do", "i make", "i craft", "can do any", "my services",
                    "taking orders", "tips appreciated", "tips welcome", "tip appreciated", "for tips", "for free",
                    "free enchants", "free enchant", "free crafts", "free crafting", "looking for work",
                    "lf work" }
-- someone offering, looked for in the raw text so "anyone? need a tailor" isn't one: "anyone need ports?"
ns.SELL_PATTERNS = { "any%a+%s+needs?%f[%A]", "any%a+%s+wants?%f[%A]", "some%a+%s+needs%f[%A]", "who%s+needs%f[%A]",
                     "if%s+yo?u%s+need", "do%s+yo?u%s+need",
                     -- "if anyone (or anyone's alt) wants a pair", "if anybody is interested"
                     "if%s+any%a+[^%.%?!]-%s+wants%f[%A]", "if%s+any%a+[^%.%?!]-%s+needs%f[%A]",
                     "if%s+any%a+[^%.%?!]-%s+interested%f[%A]",
                     -- links are taken out first, so this is "[Red Whelp Gloves] on AH ..."
                     "^%s*on%s+ah%f[%A]", "^%s*on%s+the%s+ah%f[%A]" }
-- a profession word followed by one of these is a crafter saying they're about: "Enchanter here"
ns.SELL_AFTER_PROF = { here = true, available = true, avail = true }

-- a profession word followed by one of these is about the profession, not an order:
-- "WTB enchanting mats", "need tailoring recipes", "LF blacksmith trainer"
ns.NOT_AFTER_PROF = { mats = true, mat = true, materials = true, trainer = true, trainers = true, recipe = true,
                      recipes = true, formula = true, formulas = true, pattern = true, patterns = true, plans = true,
                      schematic = true, schematics = true, guide = true, leveling = true, levelling = true,
                      skill = true, rod = true }
-- anywhere in the line: asking how to learn, not asking for a crafter
ns.NOT_ORDER_WORDS = { "trainer", "trainers", "learn", "learning", "lvl", "leveling", "levelling" }

-- finding a group
ns.GROUP_WORDS = { "lfm", "lfg", "lf1m", "lf2m", "lf3m", "lf4m", "lf1", "lf2", "lf3", "lf4" }
ns.ROLE_WORDS = { tank = true, tanks = true, healer = true, healers = true, heals = true, heal = true,
                  healz = true, dps = true, dd = true, rdps = true, mdps = true }
-- words that can sit between "need"/"LF" and a role: "need 1 more tank", "LF a healer"
ns.ROLE_FILLER = { a = true, an = true, more = true, another = true, ["1"] = true, ["2"] = true, ["3"] = true,
                   ["4"] = true, one = true, two = true, last = true }

-- guild recruiting
ns.RECRUIT_WORDS = { "recruiting", "recruit", "recruits", "recruitment" }
ns.RECRUIT_PHRASES = { "our guild", "join us", "join our", "guild is" }

-- a mage's business (unless they linked something you can make)
ns.MAGE_WORDS = { "mage", "mages", "port", "ports", "portal", "portals", "teleport", "tp" }

---------------------------------------------------------------------------
-- Crafting stations a crafter puts down at a campfire, and the skill it takes ("Requires Tailoring (300)" on the
-- item). The sewing machine is a leatherworker's and the loom a tailor's, but people mix them up, so the skill is
-- checked for whichever profession they asked for.
---------------------------------------------------------------------------
ns.STATIONS = {
  ["loom"] = 300, ["sewing machine"] = 300, ["master forge"] = 300, ["arcane forge"] = 300,
  ["alchemy lab"] = 300, ["alchemy laboratory"] = 300, ["iron oven"] = 300, ["anarchists workbench"] = 300,
  ["spinning wheel"] = 140, ["tanning rack"] = 125,
}

---------------------------------------------------------------------------
-- Mages: portals and water. Levels and spells checked for Forever (Warcraft Tavern's portal guide, method.gg).
---------------------------------------------------------------------------
-- "if" is Ironforge only next to a portal word or "to" (see Match.lua)
ns.CITIES = {
  Horde = {
    { name = "Orgrimmar", map = 1454, spell = 11417, level = 40,
      words = { "org", "ogr", "orgri", "orgrim", "orgrimmar", "ogrimmar", "orgrimar", "og" } },
    { name = "Undercity", map = 1458, spell = 11418, level = 40, words = { "uc", "undercity", "under city" } },
    { name = "Thunder Bluff", map = 1456, spell = 11420, level = 50,
      words = { "tb", "thunderbluff", "thunder bluff" } },
  },
  Alliance = {
    { name = "Stormwind", map = 1453, spell = 10059, level = 40, words = { "sw", "stormwind", "storm wind" } },
    { name = "Ironforge", map = 1455, spell = 11416, level = 40, words = { "if", "ironforge", "iron forge" } },
    { name = "Darnassus", map = 1457, spell = 11419, level = 50,
      words = { "darn", "darna", "darnassus", "darnasus", "darnassuss" } },
  },
}
ns.PORTAL_WORDS = { "port", "ports", "portal", "portals", "teleport", "tp" }
-- places no mage has a portal to
ns.NO_PORTAL = { "dalaran", "moonglade", "theramore", "stonard", "gadgetzan", "gadget", "ratchet", "bb", "booty",
                 "everlook", "winterspring", "silithus", "tanaris", "hyjal", "dm", "brd", "strat", "scholo", "ubrs",
                 "lbrs", "mc", "zg", "bwl" }

ns.WATER_SPELL = 10140 -- Conjure Water (Rank 7), from the level 60 quest: Conjured Crystal Water, drunk at 55
ns.WATER_ITEMS = { [5350] = true, [2288] = true, [2136] = true, [3772] = true, [8077] = true, [8078] = true,
                   [8079] = true }
-- "water breathing", "elemental water", "under water" aren't something to drink
ns.NOT_WATER_NEXT = { "breathing", "walking", "elemental", "elementals", "elementalist", "shield", "totem", "temple" }
ns.NOT_WATER_PREV = { "elemental", "holy", "under", "deep", "purest", "blessed", "globe" }
-- words that can sit between the asking word and "portal" or "water": "LF a mage for port", "need 2 stacks of water"
ns.MAGE_FILLER = { "a", "an", "the", "some", "any", "mage", "mages", "for", "of", "to", "me", "us", "can", "who",
                   "with", "able", "in", "at", "from", "quick", "fast", "cheap", "city", "main", "got", "have", "has",
                   "get", "stack", "stacks", "x", "food", "and", "lvl", "level", "conjured", "crystal", "fresh",
                   "my", "way", "one", "two", "free", "please", "pls", "plz" }

---------------------------------------------------------------------------
-- Whispers just after your advert: "inv", "org pls", "uc?". There's no asking word in them, so they count when
-- nothing else is said: every word has to be on this list (or be a portal word, or a city).
---------------------------------------------------------------------------
ns.INVITE_WORDS = { "inv", "invite", "invites", "invit", "invt" }
ns.REPLY_FILLER = { "a", "an", "the", "i", "im", "id", "me", "us", "my", "u", "you", "ya", "can", "could", "may",
                    "would", "like", "get", "have", "take", "go", "send", "want", "need", "lf", "wtb", "to", "for",
                    "and", "plus", "one", "pls", "plz", "please", "ty", "thx", "thanks", "hi", "hey", "hello",
                    "yo", "hiya", "mate", "bro", "man", "sir", "friend", "yes", "yeah", "yep", "ok", "now", "here",
                    "ready", "still", "up" }
-- a whisper that starts with one of these is an answer or a thank you, not a request
ns.REPLY_NOT_FIRST = { "no", "nah", "nvm", "nevermind", "ty", "tyvm", "tysm", "thx", "thanks", "thank", "np",
                       "lol", "gz" }
ns.REPLY_NOT = { "already", "nvm", "nevermind", "anymore" }
-- asking about something, unless it's "how much"
ns.REPLY_ABOUT = { "where", "how", "when", "why", "trainer", "trainers" }

---------------------------------------------------------------------------
-- "need fiery weapon in org", "LF enchanter org": where the customer says they are. Not when they say otherwise ("not
-- in org", "will be in org", "in org soon", "at org gates"), are on their way, or ask where you are.
---------------------------------------------------------------------------
ns.PLACE_NOT_BEFORE = { "not", "isnt", "arent", "dont", "cant", "wont", "never", "was", "were", "left", "be", "will",
                        "ill", "meet", "meeting", "if", "when", "once", "until", "till", "before", "after" }
-- right before the city, or the "in" in front of it
ns.PLACE_GOING = { "arrive", "arriving", "land", "landing", "get", "getting", "go", "going", "heading", "headed",
                   "travel", "come", "coming", "fly", "flying", "run", "running", "visit", "you", "u", "of" }
-- right before a city with no "in" or "at"
ns.PLACE_NOT_THERE = { "to", "from", "near", "outside", "port", "portal", "summon", "summons", "darn" }
ns.PLACE_NOT_AFTER = { "in", "gate", "gates", "entrance", "zep", "zepp", "zeppelin", "tower", "duel", "duels",
                       "breastplate", "chain", "gauntlets", "gauntlet" } -- Ironforge Breastplate and so on
ns.PLACE_NOT = { "soon", "later", "tomorrow", "tonight", "omw", "otw", "shortly", "min", "mins", "minute", "minutes" }

---------------------------------------------------------------------------
-- Typos: these still count with one letter wrong, missing, extra or swapped with the next ("orgrimmer", "protal").
-- Only long words, as a letter off a short one is usually another word. "chanter" isn't here because of "charter"
-- and "chapter". Short ones people really get wrong ("ogr") are on the lists above.
---------------------------------------------------------------------------
ns.TYPO_WORDS = { "portal", "portals", "teleport", "orgrimmar", "undercity", "thunderbluff", "stormwind", "ironforge",
                  "darnassus", "enchanter", "enchanters", "enchanting", "enchant", "enchants", "blacksmith",
                  "blacksmiths", "blacksmithing", "armorsmith", "weaponsmith", "leatherworker", "leatherworkers",
                  "leatherworking", "tailor", "tailors", "tailoring", "alchemist", "alchemists", "alchemy",
                  "engineer", "engineers", "engineering", "jewelcrafter", "jewelcrafters", "jewelcrafting",
                  "inscription" }
-- real words that are one letter off
ns.NOT_TYPOS = { "enchanted", "postal", "steed" }

-- shown on rows like a profession, but not a profession the game lists
ns.PROF_BY_KEY.mage = { key = "mage", name = "Mage", noun = "Mage", icon = "Interface\\Icons\\INV_Staff_13" }

---------------------------------------------------------------------------
-- Enchants asked for without saying "enchant": "LF fiery weap", "LF 9 str to bracers"
---------------------------------------------------------------------------
-- enchants called only by these are gear too when nobody says "enchant": "WTB agility boots"
ns.GEAR_STATS = { "agility", "strength", "stamina", "intellect", "spirit", "stats", "health", "mana", "defense",
                  "armor", "protection", "absorption", "resistance", "fire", "frost", "shadow", "nature", "arcane",
                  "holy", "healing", "spell", "power", "damage", "haste" }
ns.STAT_WORDS = { "agility", "agi", "strength", "str", "stamina", "stam", "sta", "intellect", "int", "intell",
                  "spirit", "spi", "stats", "health", "hp", "mana", "defense", "resistance", "resist", "healing",
                  "spellpower", "sp", "armor" }
-- enchants called by these need their slot said: "LF skinning" isn't one
ns.VAGUE_ENCHANTS = { "speed", "stealth", "skinning", "mining", "herbalism", "fishing", "riding", "skill" }
-- after an enchant without its slot, these show the name is over: "LF fiery pst", but not "WTB fiery core"
ns.AFTER_ENCHANT = { "pst", "psst", "pm", "whisper", "w", "have", "got", "with", "mats", "my", "your", "in", "at",
                     "near", "please", "pls", "plz", "can", "will", "tip", "tips", "tipping", "paying", "on", "for",
                     "to", "and", "or", "if", "now", "asap", "anyone", "someone", "inv", "invite", "me", "i", "ill",
                     "im", "also", "ty", "thx", "thanks", "enchanted", "tb", "thunder", "org", "ogr", "orgrimmar",
                     "uc", "undercity", "sw", "stormwind", "ironforge", "darn", "darnassus" }
-- "on my sword" is a weapon, but "fiery war axe" isn't an enchant
ns.WEAPON_WORDS = { "sword", "axe", "mace", "dagger", "daggers", "fist", "polearm", "spear", "hammer" }

---------------------------------------------------------------------------
-- Enchant slots, to tell enchants with the same effect apart ("LF enchanter agility cloak" vs "Enchant Bracer -
-- Agility"), and as a sign that an enchant is meant
---------------------------------------------------------------------------
ns.SLOT_WORDS = {
  ["weapon"] = { "weapon", "wep", "weap", "wpn", "1h", "mh" },
  ["2h weapon"] = { "2h", "2hand", "2hander", "twohand", "staff" },
  ["chest"] = { "chest", "robe" },
  ["boots"] = { "boots", "boot", "feet" },
  ["bracer"] = { "bracer", "bracers", "wrist", "wrists" },
  ["cloak"] = { "cloak", "back", "cape" },
  ["gloves"] = { "gloves", "glove", "hands" },
  ["shield"] = { "shield" },
  ["necklace"] = { "necklace", "neck" },
  ["off-hand"] = { "offhand", "oh" },
}
