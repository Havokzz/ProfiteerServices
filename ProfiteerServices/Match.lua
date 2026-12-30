-- Profiteer Services: is this chat line an order you can fill?
--
-- Plain Lua with no game calls, so tests/run_tests.py can run it outside the game. The game side
-- (Recipes.lua) hands it a "book" of what this character can make:
--   book.has(key)      this character has the profession
--   book.rank(key)     its skill, or nil if the game doesn't say
--   book.scanned(key)  its recipes have been read (the window was opened once)
--   book.byItem(id)    the recipe that makes this item, or nil
--   book.bySpell(id)   the recipe with this ID (enchant and spell links), or nil
--   book.byName(name)  the recipe with this exact name (lower case), or nil
--   book.list(key)     the profession's recipes, an array
--   book.mage()        for a mage: { level, faction, known = { ["Orgrimmar"] = true }, water = true when they
--                      can make level 55 water }; nil for everyone else
-- A recipe: { id, name, prof, item, enchant = true/nil, slot = "weapon", effect = "Crusader" }.
--
-- The rules are strict on purpose: a line has to look clearly like an order. Enchants are looser (BareEnchant): those
-- are shown when they're probably one.

local _, ns = ...

local Match = {}
ns.Match = Match

---------------------------------------------------------------------------
-- Word sets, built once from Data.lua
---------------------------------------------------------------------------
local function Set(list)
  local s = {}
  for _, w in ipairs(list) do s[w] = true end
  return s
end

local ASK = Set(ns.ASK_WORDS)
local SELL = Set(ns.SELL_WORDS)
local GROUP = Set(ns.GROUP_WORDS)
local RECRUIT = Set(ns.RECRUIT_WORDS)
local MAGE = Set(ns.MAGE_WORDS)
local NOT_ORDER = Set(ns.NOT_ORDER_WORDS)
local ASKER = Set({ "anyone", "anybody", "someone", "somebody", "any1", "ppl", "people", "u", "you" })
local LEAD_IN = { a = true, an = true, the = true, some = true, ur = true, your = true }

-- word -> { prof, ask = true when it only counts after an asking word }
local PROF_WORD = {}
for _, p in ipairs(ns.PROFS) do
  for _, w in ipairs(p.words) do PROF_WORD[w] = { prof = p } end
  for _, w in ipairs(p.askWords) do PROF_WORD[w] = { prof = p, ask = true } end
end

local SLOT_OF_WORD = {}
for slot, words in pairs(ns.SLOT_WORDS) do
  for _, w in ipairs(words) do SLOT_OF_WORD[w] = slot end
end

-- Tier words: "agility" alone mustn't match a line that says "greater agility".
local TIER = Set({ "minor", "lesser", "greater", "superior", "major", "mighty", "excellent", "grand",
                   "advanced", "living", "inferior" })
local GEAR_STAT, WEAPON = Set(ns.GEAR_STATS), Set(ns.WEAPON_WORDS)

---------------------------------------------------------------------------
-- Text
---------------------------------------------------------------------------
local function Words(s)
  local out = {}
  s = s:lower():gsub("'", ""):gsub("[^%w]+", " ")
  for w in s:gmatch("%S+") do out[#out + 1] = w end
  return out
end
Match.Words = Words

-- Is a one letter off b: one wrong, missing or extra, or two swapped?
local function OneOff(a, b)
  if math.abs(#a - #b) > 1 then return false end
  local i = 1
  while a:byte(i) == b:byte(i) do i = i + 1 end -- they're never the same word
  if #a > #b then return a:sub(i + 1) == b:sub(i) end
  if #a < #b then return a:sub(i) == b:sub(i + 1) end
  return a:sub(i + 1) == b:sub(i + 1)
    or (a:sub(i, i) == b:sub(i + 1, i + 1) and a:sub(i + 1, i + 1) == b:sub(i, i) and a:sub(i + 2) == b:sub(i + 2))
end

local NOT_TYPO = Set(ns.NOT_TYPOS)
for _, w in ipairs(ns.TYPO_WORDS) do NOT_TYPO[w] = true end

-- The words of a chat line, with small typos in the long ones put right and "leather worker" made one word.
local function LineWords(s)
  local out = {}
  for _, w in ipairs(Words(s)) do
    if #w >= 5 and not NOT_TYPO[w] then
      for _, right in ipairs(ns.TYPO_WORDS) do
        if w:byte() == right:byte() and OneOff(w, right) then w = right break end
      end
    end
    local joined = #out > 0 and out[#out] .. w
    if joined and #joined >= 9 and PROF_WORD[joined] then
      out[#out] = joined
    else
      out[#out + 1] = w
    end
  end
  return out
end
Match.LineWords = LineWords

-- "Enchant Weapon - Crusader" -> "weapon", "Crusader"
function Match.ParseEnchant(name)
  local slot, effect = tostring(name or ""):match("^Enchant (.-) %- (.+)$")
  return slot and slot:lower(), effect
end

-- The links in a line: { { kind = "item", id = 14046, name = "Runecloth Bag" }, ... }, and the line's
-- text with the links (and colours, icons and raid markers) taken out.
function Match.Split(msg)
  local links = {}
  for data, name in msg:gmatch("|H([^|]+)|h%[([^%]]*)%]|h") do
    local kind, id = data:match("^(%a+):(%d+)")
    links[#links + 1] = { kind = kind or data:match("^(%a+)"), id = tonumber(id), name = name }
  end
  local text = msg:gsub("|H[^|]+|h%[[^%]]*%]|h", " ")
  text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:|]*:", ""):gsub("|r", "")
    :gsub("|T.-|t", " "):gsub("|A.-|a", " ")
  text = text:gsub("{[^}]*}", " ")
  return links, text
end

-- Where the words appear in a row, from position "from" on. With plural, the last word may also end
-- in an extra "s" ("runecloth bags").
local function HasPhrase(tokens, words, from, plural)
  local n = #words
  for i = from or 1, #tokens - n + 1 do
    local ok = true
    for j = 1, n do
      local t = tokens[i + j - 1]
      if t ~= words[j] and not (plural and j == n and t == words[j] .. "s") then ok = false break end
    end
    if ok then return i end
  end
end

local phraseCache = {}
local function AnyPhrase(tokens, list)
  for _, phrase in ipairs(list) do
    local words = phraseCache[phrase]
    if not words then words = Words(phrase); phraseCache[phrase] = words end
    if HasPhrase(tokens, words) then return phrase end
  end
end

---------------------------------------------------------------------------
-- Recipes named in the text ("LF enchanter crusader", "need tailor runecloth bag")
---------------------------------------------------------------------------
-- the words a recipe is called by: an enchant's effect, otherwise its name. "Fiery Weapon" is just "fiery", as its
-- slot is looked for by itself ("fiery weap", "fiery on my wep").
local callWords = setmetatable({}, { __mode = "k" })
local function CallWords(e)
  local w = callWords[e]
  if not w then
    w = Words(e.enchant and (e.effect or e.name) or e.name or "")
    if e.enchant and #w > 1 and SLOT_OF_WORD[w[#w]] == e.slot then w[#w] = nil end
    callWords[e] = w
  end
  return w
end

-- The enchant slots a line mentions. The longer words may be a letter off ("wepon").
local function SlotsSaid(tokens)
  local said = {}
  for i, t in ipairs(tokens) do
    local s = SLOT_OF_WORD[t]
    if not s and #t >= 5 then
      for word, slot in pairs(SLOT_OF_WORD) do
        if #word >= 6 and OneOff(t, word) then s = slot break end
      end
    end
    if WEAPON[t] and tokens[i - 1] == "my" then s = "weapon" end
    if s then said[s] = true end
  end
  return said
end

-- Where an enchant's name appears with its words at most a letter off. Stats and "greater" have to be right, as they
-- tell enchants apart.
local function ClosePhrase(tokens, words)
  for i = 1, #tokens - #words + 1 do
    local ok = true
    for j, w in ipairs(words) do
      local t = tokens[i + j - 1]
      if t ~= w and (#w < 5 or #t < 5 or TIER[w] or GEAR_STAT[w] or NOT_TYPO[t]
        or not OneOff(t, w)) then ok = false break end
    end
    if ok and not TIER[tokens[i - 1] or ""] then return i end
  end
end

-- The recipe of this profession the line names, if exactly one fits best, and where its name starts.
-- With loose, a short name needs no slot, and when several fit it's the first of them, with a third result of true.
function Match.RecipeInText(tokens, key, book, loose)
  local slotsSaid = SlotsSaid(tokens)
  local best, bestAt, bestScore, tie = nil, nil, 0, false
  for _, e in ipairs(book.list(key) or {}) do
    local words = CallWords(e)
    local n = #words
    local short = n == 0 or (n == 1 and #words[1] < (e.enchant and 6 or 7))
    local slotHit = e.enchant and e.slot and slotsSaid[e.slot] or false
    -- weapon enchants go on two-handers too, but one made for them fits better
    local slotFits = slotHit or (e.enchant and e.slot == "weapon" and slotsSaid["2h weapon"]) or false
    -- a short single-word name only counts with its slot said ("speed boots")
    if n > 0 and (not short or slotFits or loose) then
      local at = HasPhrase(tokens, words, 1, true)
      -- skip "agility" inside "greater agility": a different enchant
      while at and at > 1 and TIER[tokens[at - 1]] do
        at = HasPhrase(tokens, words, at + 1, true)
      end
      local score = n * 2 + (slotHit and 1 or 0)
      -- with the slot said, it may be a letter off ("firey weap"), but the right spelling wins
      if not at and slotFits then
        at = ClosePhrase(tokens, words)
        score = score - 1.5
      end
      if at then
        if score > bestScore then
          best, bestAt, bestScore, tie = e, at, score, false
        elseif score == bestScore and e ~= best then
          tie = true
        end
      end
    end
  end
  if best and (loose or not tie) then return best, bestAt, tie end
end

-- An enchant asked for without saying "enchant": "LF fiery weap", "who has crusader?", "LF 9 str to bracers". These are
-- shown when they're probably a request, about 80% sure. Not when it's as likely to be gear.
local WANT = Set({ "lf", "wtb", "buying", "looking" })
local WHO = Set({ "anyone", "anybody", "any1", "someone", "somebody", "who" })
-- words between the asking and the enchant: "anyone that can do", "someone to put a"
local BETWEEN = Set({ "do", "does", "put", "have", "has", "got", "can", "could", "that", "to", "get", "me", "my",
                      "with", "give", "for", "a", "an", "the", "some", "here", "on" })
local NOT_NEEDED = Set({ "you", "u", "dont", "they", "we", "he", "she", "didnt", "no" })
local FORMULA = Set({ "formula", "formulas", "recipe", "recipes", "scroll", "scrolls" })
local STAT, VAGUE, AFTER = Set(ns.STAT_WORDS), Set(ns.VAGUE_ENCHANTS), Set(ns.AFTER_ENCHANT)
local ONTO = Set({ "to", "on", "onto", "for" })
local NOT_STAT = Set({ "pot", "pots", "potion", "potions", "elixir", "elixirs", "flask", "flasks", "food", "scroll",
                       "gear", "set", "buff", "buffs", "ring", "rings", "trinket", "gem", "gems", "oil" })

local function Needs(tokens, i)
  return tokens[i] and tokens[i]:find("^need") and not NOT_NEEDED[tokens[i - 1] or ""] or false
end

-- "9 str to bracers", "agi on cloak", "chest 4 stats": a stat with its slot, and a sign it's not gear. Returns
-- whether it is one, and whether it came with a number.
local function StatRequest(tokens)
  local lf, wtb = false, false
  for i, t in ipairs(tokens) do
    local can = WHO[t] and (tokens[i + 1] == "do" or tokens[i + 1] == "can")
    lf = lf or t == "lf" or t == "looking" or can or Needs(tokens, i)
    wtb = wtb or t == "wtb" or t == "buying"
  end
  if not (lf or wtb) then return false end
  for i, t in ipairs(tokens) do
    local digits, stat = t:match("^(%d+)(%a+)$")
    local number = digits ~= nil or (tokens[i - 1] or ""):find("^%d+$") ~= nil
      or (tokens[i - 1] == "all" and (tokens[i - 2] or ""):find("^%d+$") ~= nil)
    if STAT[stat or t] and not NOT_STAT[tokens[i + 1] or ""] then
      local onto = false
      for j = i + 1, math.min(i + 5, #tokens) do
        onto = onto or ONTO[tokens[j]] or false
        if SLOT_OF_WORD[tokens[j]] and (onto or (number and lf)) then return true, number end
      end
      for j = math.max(1, i - 4), i - 1 do
        if number and lf and SLOT_OF_WORD[tokens[j]] then return true, true end
      end
    end
  end
  return false
end

-- Returns whether it's a request, and the enchant if it's clear which one.
local function BareEnchant(tokens, book)
  if not (book.has("enchanting") and book.scanned("enchanting")) then return false end
  for _, t in ipairs(tokens) do
    if FORMULA[t] then return false end
  end
  local e, at, several = Match.RecipeInText(tokens, "enchanting", book, true)
  if e and e.enchant then
    -- special: gear isn't called this. "Greater agility" counts, but needs its slot, as elixirs are called that.
    local special, vague, stat = false, false, true
    for _, w in ipairs(CallWords(e)) do
      special = special or not GEAR_STAT[w]
      vague = vague or VAGUE[w]
      stat = stat and (TIER[w] or GEAR_STAT[w])
    end
    vague = vague or stat
    -- what the asking word right before it is
    local i = at - 1
    while tokens[i] and (BETWEEN[tokens[i]] or tokens[i]:find("^%d+$")) do i = i - 1 end
    local asked = WANT[tokens[i] or ""] or WHO[tokens[i] or ""] or Needs(tokens, i)
    local slots, want = SlotsSaid(tokens), false
    for _, t in ipairs(tokens) do want = want or WANT[t] end
    if special and (slots[e.slot] or (e.slot == "weapon" and slots["2h weapon"])) then
      if asked or want then return true, not several and e or nil end
    elseif special and asked and not vague then
      local after = tokens[at + #CallWords(e)]
      if not after or several or AFTER[after] or after:find("^%d") then return true, not several and e or nil end
    end
    if not special then
      local yes, number = StatRequest(tokens)
      return yes, yes and not number and not several and slots[e.slot] and e or nil
    end
  end
  return (StatRequest(tokens))
end

---------------------------------------------------------------------------
-- Labels
---------------------------------------------------------------------------
function Match.RecipeLabel(e)
  if e.enchant and e.effect then
    local slot = (e.name or ""):match("^Enchant (.-) %- ") or e.slot
    return slot and (slot .. " - " .. e.effect) or e.effect
  end
  return e.name
end

---------------------------------------------------------------------------
-- Mages: "LF portal TB", "any mage port to org?", "WTB water"
---------------------------------------------------------------------------
local PORTAL = Set(ns.PORTAL_WORDS)
local NO_PORTAL = Set(ns.NO_PORTAL)
local FILLER = Set(ns.MAGE_FILLER)
local NOT_WATER_NEXT, NOT_WATER_PREV = Set(ns.NOT_WATER_NEXT), Set(ns.NOT_WATER_PREV)
local POLITE = Set({ "pls", "plz", "please" })
-- asking about portals, not for one: "anyone know where the portal trainer is"
local ABOUT = Set({ "where", "how", "when", "why", "what", "know", "knows", "trainer", "trainers", "learn", "dark",
                    "rune", "runes", "else", "bugged" })
local ORIGIN = Set({ "from", "in", "at", "near", "outside" })
local NOWHERE = Set({ "a", "an", "any", "the", "my", "anywhere", "somewhere", "main", "big", "capital", "city", "town",
                      "me", "us", "someone", "please", "pls", "plz" })

-- Does the line sound like it's about portals or water at all? (for the near-miss log)
local function MageWord(t)
  return PORTAL[t] or t == "water" or t == "waters"
end

-- The cities named, in order: { { city, at, to = position after it }, ... }
local function Cities(tokens, list)
  local found = {}
  for i = 1, #tokens do
    for _, city in ipairs(list) do
      for _, phrase in ipairs(city.words) do
        local words = phraseCache[phrase]
        if not words then words = Words(phrase); phraseCache[phrase] = words end
        local ok = true
        for j = 1, #words do
          if tokens[i + j - 1] ~= words[j] then ok = false break end
        end
        if ok and phrase == "if" then
          local prev, next_ = tokens[i - 1] or "", tokens[i + 1] or ""
          ok = (PORTAL[prev] or prev == "to" or ORIGIN[prev] or PORTAL[next_] or next_ == "to")
            and not (next_ == "i" or next_ == "u" or next_ == "you" or next_ == "anyone" or next_ == "possible"
              or next_ == "someone")
        end
        if ok then found[#found + 1] = { city = city, at = i, to = i + #words } break end
      end
    end
  end
  return found
end

local PLACE_NOT_BEFORE, PLACE_NOT_AFTER = Set(ns.PLACE_NOT_BEFORE), Set(ns.PLACE_NOT_AFTER)
local PLACE_GOING, PLACE_NOT_THERE, PLACE_NOT = Set(ns.PLACE_GOING), Set(ns.PLACE_NOT_THERE), Set(ns.PLACE_NOT)

-- The city someone says they're in: "in org", "at uc", "@tb", or just "LF enchanter org". When they want a portal a
-- city on its own is where to, but "from org" and "org to uc" count. nil if they don't say, or if it could be more
-- than one.
function Match.CityIn(msg, list, isPortal)
  local _, text = Match.Split(msg)
  local tokens = LineWords((text:gsub("@", " at ")))
  for _, t in ipairs(tokens) do
    if PLACE_NOT[t] then return nil end
  end
  local place
  local found = Cities(tokens, list)
  for i, f in ipairs(found) do
    local prev, next_ = tokens[f.at - 1] or "", tokens[f.to] or ""
    local first = f.at -- of the city and the word that goes with it
    local there
    if prev == "in" or prev == "at" then
      there, first = true, f.at - 1
      if PLACE_GOING[tokens[first - 1] or ""] then return nil end
    elseif isPortal then
      -- "port uc to org" is from uc, but "port uc to sell" isn't
      local toCity = found[i + 1] and found[i + 1].at == f.to + 1
      there = prev == "from" or (next_ == "to" and prev ~= "to" and (toCity or not PORTAL[prev]))
      if not there and (prev == "or" or prev == "and") then return nil end
    else
      -- "darn" is a word of its own
      there = not (PLACE_GOING[prev] or PLACE_NOT_THERE[prev] or PLACE_NOT_THERE[tokens[f.at]])
    end
    if there then
      for i = math.max(1, first - 3), first - 1 do
        if PLACE_NOT_BEFORE[tokens[i]] then return nil end
      end
      if PLACE_NOT_AFTER[next_] then return nil end
      if place and place ~= f.city then return nil end -- "org or uc"
      place = f.city
    end
  end
  return place
end

-- Going back from position i over filler words, is there an asking word? "LF a mage for [port]"
local function AskedFor(tokens, i, isCity)
  for j = i - 1, 1, -1 do
    local t = tokens[j]
    if ASK[t] or t == "any" or t == "looking" or t == "lookin" then return true end
    if not (FILLER[t] or isCity[j] or t:find("^%d+$") or t:find("^x?%d+x?$")) then return false end
  end
  return false
end

local function Join(list)
  if #list < 2 then return list[1] or "" end
  return table.concat(list, ", ", 1, #list - 1) .. " or " .. list[#list]
end

local INVITE, REPLY_FILLER = Set(ns.INVITE_WORDS), Set(ns.REPLY_FILLER)
local REPLY_NOT_FIRST, REPLY_NOT, REPLY_ABOUT = Set(ns.REPLY_NOT_FIRST), Set(ns.REPLY_NOT), Set(ns.REPLY_ABOUT)

-- Where the first city is, when the line says nothing else but filler.
local function OnlyCity(tokens, cities)
  local found, isCity = Cities(tokens, cities), {}
  for _, f in ipairs(found) do
    for j = f.at, f.to - 1 do isCity[j] = true end
  end
  for i, t in ipairs(tokens) do
    if not (isCity[i] or REPLY_FILLER[t] or INVITE[t]) then return nil end
  end
  return found[1] and found[1].at
end

-- "inv", "invite pls", "can i get an inv", "+", "123"
local function IsInvite(msg, tokens)
  if msg:find("^%s*%+%s*1?%s*$") or (#tokens == 1 and tokens[1] == "123") then return true end
  local said = false
  for _, t in ipairs(tokens) do
    if INVITE[t] then said = true elseif not (REPLY_FILLER[t] or PORTAL[t]) then return false end
  end
  return said
end

-- A result (with learn = { "Portal: Thunder Bluff" } when the level is right but the portal isn't learned),
-- or nil and why the mage can't do it, or nothing when it isn't a mage's request.
local function ClassifyMage(text, links, ask, mage, reply)
  -- "org -> uc", "org > uc"
  local tokens = LineWords((text:gsub("%-*>+", " to ")))
  local n, portAt, polite, mageSaid = #tokens, nil, false, false
  for i = 1, n do
    local t = tokens[i]
    if PORTAL[t] and not portAt then portAt = i end
    if POLITE[t] then polite = true end
    if t == "mage" or t == "mages" then mageSaid = true end
  end
  for i = 1, n do
    local price = reply and tokens[i] == "how" and tokens[i + 1] == "much"
    if ABOUT[tokens[i]] and not price and (portAt or mageSaid) then
      return nil, "about portals or mages (" .. tokens[i] .. ")"
    end
  end

  -- water
  local water = false
  for _, l in ipairs(links) do
    if l.kind == "item" and ns.WATER_ITEMS[l.id] and (ask or polite) then water = true end
  end
  for i = 1, n do
    local t = tokens[i]
    if (t == "water" or t == "waters") and not NOT_WATER_NEXT[tokens[i + 1] or ""]
      and not NOT_WATER_PREV[tokens[i - 1] or ""]
      and not (tokens[i - 1] == "of" and NOT_WATER_PREV[tokens[i - 2] or ""])
      and (reply or AskedFor(tokens, i, {}) or (mageSaid and (ask or polite))) then
      water = true
    end
  end
  local canWater = water and mage.water
  local waterResult = canWater and { prof = "mage", kind = "water", spell = ns.WATER_SPELL, label = "Mage water" }
  local why = water and "you don't have level 55 water" or nil

  -- portals. In a reply to your advert a city on its own is enough: "org pls"
  local cities = ns.CITIES[mage.faction] or {}
  if reply and not portAt then portAt = OnlyCity(tokens, cities) end
  if portAt then
    local found, isCity = Cities(tokens, cities), {}
    for _, f in ipairs(found) do
      for j = f.at, f.to - 1 do isCity[j] = true end
    end
    local wanted, seen = {}, {}
    for _, f in ipairs(found) do
      -- "in org", "from org", and the first of "org to uc" are where they are, not where they're going
      local origin = ORIGIN[tokens[f.at - 1] or ""]
        or (tokens[f.to] == "to" and isCity[f.to + 1] and tokens[f.at - 1] ~= "to")
      if not origin and not seen[f.city.name] then
        seen[f.city.name] = true
        wanted[#wanted + 1] = f.city
      end
    end

    if reply or AskedFor(tokens, portAt, isCity) or (#wanted > 0 and (ask or polite)) then
      if #wanted == 0 then
        -- somewhere there's no portal to, or the other faction's city
        local other = ns.CITIES[mage.faction == "Horde" and "Alliance" or "Horde"]
        local elsewhere = #Cities(tokens, other) > 0
        for i = 1, n do
          if NO_PORTAL[tokens[i]] and not ORIGIN[tokens[i - 1] or ""] then elsewhere = true end
          if i > portAt and tokens[i] == "to" and tokens[i + 1] and not NOWHERE[tokens[i + 1]] then elsewhere = true end
        end
        if elsewhere then
          if waterResult then return waterResult end
          return nil, "you have no portal there"
        end
      end

      local known, learn, level = {}, {}, nil
      local specific = #wanted > 0
      for _, c in ipairs(specific and wanted or cities) do
        if specific or c.level == 40 then
          if mage.known[c.name] then
            known[#known + 1] = c
          elseif mage.level >= c.level then
            learn[#learn + 1] = c
          else
            level = c
          end
        end
      end
      -- one of the cities they named is enough; with none named it could be any of the level 40 ones
      local ok = #known > 0 and (specific or reply or (#learn == 0 and not level))
      if ok then
        local names = {}
        for i, c in ipairs(known) do names[i] = c.name end
        return { prof = "mage", kind = "portal", spell = specific and known[1].spell or nil,
                 label = (specific and "Portal: " .. Join(names) or "Portal wanted")
                    .. (canWater and " + water" or "") }
      end
      if waterResult then return waterResult end
      if #learn > 0 then
        local names, spells = {}, {}
        for i, c in ipairs(learn) do names[i], spells[i] = c.name, "Portal: " .. c.name end
        return { prof = "mage", kind = "portal", spell = specific and learn[1].spell or nil, learn = spells,
                 label = specific and "Portal: " .. Join(names) or "Portal wanted" }
      end
      return nil, level and ("Portal: " .. level.name .. " needs level " .. level.level) or "no portals learned"
    end
  end
  if waterResult then return waterResult end
  return nil, why
end

-- "lvl 50", "300 lvl": how good the crafter has to be, or who the item is for. A range ("lvl 1-300", "lvl 200 to
-- 300") is still about leveling the profession.
local function LevelGiven(tokens, i)
  if tokens[i] ~= "lvl" then return false end
  local function Number(j) return tokens[j] and tokens[j]:find("^%d+$") ~= nil end
  if Number(i + 1) then
    return not (Number(i + 2) or (tokens[i + 2] == "to" and Number(i + 3)))
  end
  return Number(i - 1) and not (Number(i - 2) or (tokens[i - 2] == "to" and Number(i - 3)))
end

-- The skill a request needs in a profession: a station they want put down ("LF tailor with a loom"), or one they
-- say themselves ("any 300 tailor", "LF tailor lvl 300", "Tailoring 300"). nil when it needs none.
local function SkillWanted(tokens, key)
  local need
  for phrase, skill in pairs(ns.STATIONS) do
    if AnyPhrase(tokens, { phrase }) and skill > (need or 0) then need = skill end
  end
  -- up to 99 it's more likely a level, a price or a count
  local function Number(j)
    local v = tonumber(tokens[j] and tokens[j]:match("^%d+$"))
    return v and v >= 100 and v <= 300 and v or nil
  end
  local function Unit(j) return tokens[j] == "lvl" or tokens[j] == "level" or tokens[j] == "skill" end
  for i = 1, #tokens do
    local hit = PROF_WORD[tokens[i]]
    if hit and hit.prof.key == key then
      local said = Number(i - 1) or (Unit(i - 1) and Number(i - 2)) or (Unit(i + 1) and Number(i + 2))
      -- a bare number after it could be anything ("enchanter 120 healing"), except the maximum
      if not said and Number(i + 1) == 300 then said = 300 end
      if said and said > (need or 0) then need = said end
    end
  end
  return need
end

---------------------------------------------------------------------------
-- Classify
-- Returns a result, or nil plus why it was dropped and whether the line looked like it was for you
-- (named one of your professions, or linked something you make), for the near-miss log.
-- result = { prof = key, kind = "item" | "named" | "generic", recipe = recipe or nil,
--            unread = true when the profession's recipes haven't been read yet, label = "..." }
-- For a mage also: { prof = "mage", kind = "portal" | "water", spell = spell ID or nil, learn = nil or the portals
--                    to learn first, label }
--
-- reply = true for a whisper that came soon after your advert. They're talking to you, so it needs no asking word,
-- and a bare "inv" counts: { prof, kind = "invite", label = "Wants an invite" }.
---------------------------------------------------------------------------
local function Classify(msg, book, reply)
  local links, text = Match.Split(msg)
  -- trade shorthand: "N> tailor" needs, "B> " buys, "S> " sells
  text = (" " .. text):gsub("(%s)[nN]%s*>", "%1need "):gsub("(%s)[bB]%s*>", "%1wtb "):gsub("(%s)[sS]%s*>", "%1wts ")
  local tokens = LineWords(text)
  local n = #tokens

  -- asking words
  local ask = false
  for i = 1, n do
    if ASK[tokens[i]] then ask = true break end
  end
  if not ask and AnyPhrase(tokens, ns.ASK_PHRASES) then ask = true end
  if reply then
    if REPLY_NOT_FIRST[tokens[1] or ""] then return nil, "not a request (" .. tokens[1] .. ")", false end
    local about = false
    for i = 1, n do
      if REPLY_NOT[tokens[i]] then return nil, "not a request (" .. tokens[i] .. ")", false end
      if REPLY_ABOUT[tokens[i]] and tokens[i + 1] ~= "much" then about = true end
    end
    ask = ask or not about or #links > 0
  end

  -- "any tailor", "any 300 tailors", "any good enchanter"
  local function AnyBefore(i)
    local j = i - 1
    while tokens[j] and (ns.ANY_FILLER[tokens[j]] or tokens[j]:find("^%d+$")) do j = j - 1 end
    return tokens[j] == "any"
  end

  -- the word before position i makes it a request: "LF BS", "need a cook", "looking for a tailor",
  -- "any LW", "someone to enchant"
  local function AskBefore(i)
    local prev, prev2 = tokens[i - 1], tokens[i - 2]
    if not prev then return false end
    if ASK[prev] or AnyBefore(i) then return true end
    if LEAD_IN[prev] and prev2 and (ASK[prev2] or prev2 == "any" or prev2 == "for") then return true end
    if prev == "for" and (prev2 == "looking" or prev2 == "lookin") then return true end
    if prev == "to" and ask then return true end
    return false
  end

  -- profession words, in the order they're said
  local named, mineNamed, seller, about = {}, nil, false, false
  for i = 1, n do
    local hit = PROF_WORD[tokens[i]]
    if hit and (not hit.ask or AskBefore(i)) then
      local key = hit.prof.key
      if not named[key] then
        named[key] = true
        named[#named + 1] = key
        if not mineNamed and book.has(key) then mineNamed = key end
      end
      if AnyBefore(i) then ask = true end
      if ns.SELL_AFTER_PROF[tokens[i + 1] or ""] then seller = true end
      if ns.NOT_AFTER_PROF[tokens[i + 1] or ""] then about = true end
    end
  end

  -- links: the first one you can make, and how many you can't
  local made, others = nil, 0
  for _, l in ipairs(links) do
    local e
    if l.kind == "item" and l.id then
      e = book.byItem(l.id)
    elseif (l.kind == "enchant" or l.kind == "spell") and l.id then
      e = book.bySpell(l.id)
    end
    if not e and l.kind ~= "trade" and l.name and l.name ~= "" then
      local name = l.name:lower()
      e = book.byName(name) or book.byName((name:gsub("^[^:]+:%s*", "")))
    end
    if e and book.has(e.prof) then
      made = made or e
    elseif l.kind == "item" or l.kind == "enchant" or l.kind == "spell" then
      others = others + 1
    end
  end

  local forYou = (mineNamed or made) and true or false
  local mage = book.mage and book.mage()
  if mage and not forYou then
    for i = 1, n do
      if MageWord(tokens[i]) then forYou = true break end
    end
  end

  -- never orders
  if seller then return nil, "crafter advertising", forYou end
  for i = 1, n do
    -- "anyone selling ...?" is a buyer asking
    if SELL[tokens[i]] and not ASKER[tokens[i - 1] or ""] then return nil, "seller (" .. tokens[i] .. ")", forYou end
  end
  local phrase = AnyPhrase(tokens, ns.SELL_PHRASES)
  if phrase then return nil, "seller (" .. phrase .. ")", forYou end
  local lower = text:lower()
  for _, pattern in ipairs(ns.SELL_PATTERNS) do
    local said = lower:match(pattern)
    if said then return nil, "offering (" .. said .. ")", forYou end
  end

  for i = 1, n do
    local t = tokens[i]
    if GROUP[t] then return nil, "finding a group (" .. t .. ")", forYou end
    if ns.ROLE_WORDS[t] then
      -- "LF tank", "need a healer", "need 1 more dps"
      local j = i - 1
      while j >= 1 and ns.ROLE_FILLER[tokens[j]] and j > i - 3 do j = j - 1 end
      local before = tokens[j]
      if before == "lf" or before == "need" or before == "needs" or before == "lfm" then
        return nil, "finding a group (" .. before .. " " .. t .. ")", forYou
      end
    end
  end

  for i = 1, n do
    if RECRUIT[tokens[i]] then return nil, "guild recruiting", forYou end
  end
  if AnyPhrase(tokens, ns.RECRUIT_PHRASES) or text:find("<%a[^>]*>") then
    return nil, "guild recruiting", forYou
  end

  if mage and not made then
    local result, why = ClassifyMage(text, links, ask, mage, reply)
    if result then return result, nil, true end
    if why then return nil, why, true end
  end

  if not made then
    for i = 1, n do
      if MAGE[tokens[i]] then return nil, "asking a mage", forYou end
    end
  end

  if about then return nil, "about the profession (mats, recipes, trainer)", forYou end
  for i = 1, n do
    if NOT_ORDER[tokens[i]] and not LevelGiven(tokens, i) then
      return nil, "learning the profession (" .. tokens[i] .. ")", forYou
    end
  end

  if #named == 0 and not made and not reply then
    local asked, recipe = BareEnchant(tokens, book)
    if asked then
      local prof = ns.PROF_BY_KEY.enchanting
      local label = recipe and (prof.name .. ": " .. Match.RecipeLabel(recipe)) or prof.noun .. " wanted"
      return { prof = prof.key, kind = recipe and "named" or "generic", recipe = recipe, label = label }, nil, true
    end
  end

  if not ask then return nil, "not asking", forYou end

  -- a link to something you make: that's the order
  if made then
    return { prof = made.prof, kind = "item", recipe = made, label = ns.PROF_BY_KEY[made.prof].name .. ": "
             .. Match.RecipeLabel(made) }, nil, true
  end

  -- "can you do crusader?" to an enchanter, with no profession said
  if reply and #named == 0 and others == 0 then
    local found, count = nil, 0
    for _, p in ipairs(ns.PROFS) do
      local recipe = book.has(p.key) and book.scanned(p.key) and Match.RecipeInText(tokens, p.key, book)
      if recipe then found, count = recipe, count + 1 end
    end
    if count == 1 then
      return { prof = found.prof, kind = "named", recipe = found, label = ns.PROF_BY_KEY[found.prof].name .. ": "
               .. Match.RecipeLabel(found) }, nil, true
    end
  end

  if not mineNamed then
    if #named > 0 then return nil, "not your profession", false end
    if others > 0 then return nil, "linked something you don't make", false end
    return nil, "no profession or item", false
  end

  local key, prof = mineNamed, ns.PROF_BY_KEY[mineNamed]
  local scanned = book.scanned(key)
  -- "need a BS to make [Arcanite Reaper]" when you can't make it. (Enchanters get linked the gear to
  -- enchant, so a link they can't make is fine there.)
  if others > 0 and key ~= "enchanting" and scanned then
    return nil, "linked something you don't make", true
  end

  local need, rank = SkillWanted(tokens, key), book.rank and book.rank(key)
  if need and rank and rank < need then
    return nil, ("needs %s %d, yours is %d"):format(prof.name, need, rank), true
  end

  local recipe = scanned and Match.RecipeInText(tokens, key, book)
  if recipe then
    return { prof = key, kind = "named", recipe = recipe, label = prof.name .. ": " .. Match.RecipeLabel(recipe) },
           nil, true
  end
  return { prof = key, kind = "generic", unread = not scanned, label = prof.noun .. " wanted" }, nil, true
end

function Match.Classify(msg, book, reply)
  if type(msg) ~= "string" or msg == "" then return nil, "empty", false end
  local result, why, forYou = Classify(msg, book, reply)
  if not result and reply and IsInvite(msg, Words(msg)) then
    local prof = book.mage and book.mage() and "mage"
    for _, p in ipairs(ns.PROFS) do
      if not prof and book.has(p.key) then prof = p.key end
    end
    if prof then return { prof = prof, kind = "invite", label = "Wants an invite" }, nil, true end
  end
  return result, why, forYou
end
