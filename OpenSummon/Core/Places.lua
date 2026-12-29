-- OpenSummon: Core/Places.lua
-- Canonical catalog of 65+ WoW Forever capitals, towns, dungeons, Phase 1 raids, and zones.

local _, OS = ...
local Places = {}
OS.Places = Places

-- { key, name, kind, faction ("H"/"A"/"N"), aliases }
local CATALOG = {
  -- Horde Capitals
  { key = "orgrimmar", name = "Orgrimmar", kind = "capital", faction = "H", aliases = { "org", "og" } },
  { key = "undercity", name = "Undercity", kind = "capital", faction = "H", aliases = { "uc" } },
  { key = "thunder bluff", name = "Thunder Bluff", kind = "capital", faction = "H", aliases = { "tb" } },

  -- Alliance Capitals
  { key = "stormwind", name = "Stormwind", kind = "capital", faction = "A", aliases = { "sw", "stormwind city" } },
  { key = "ironforge", name = "Ironforge", kind = "capital", faction = "A", aliases = { "if" } },
  { key = "darnassus", name = "Darnassus", kind = "capital", faction = "A", aliases = { "darn" } },

  -- Neutral Hubs & Towns
  { key = "booty bay", name = "Booty Bay", kind = "town", faction = "N", aliases = { "bb" } },
  { key = "gadgetzan", name = "Gadgetzan", kind = "town", faction = "N", aliases = { "gad", "gadget", "tanaris" } },
  { key = "ratchet", name = "Ratchet", kind = "town", faction = "N", aliases = { "ratch" } },
  { key = "everlook", name = "Everlook", kind = "town", faction = "N", aliases = { "winterspring", "ws" } },
  { key = "cenarion hold", name = "Cenarion Hold", kind = "town", faction = "N", aliases = { "ch", "silithus" } },
  { key = "light's hope chapel", name = "Light's Hope Chapel", kind = "town", faction = "N", aliases = { "lhc", "lights hope", "epl" } },
  { key = "thorium point", name = "Thorium Point", kind = "town", faction = "N", aliases = { "tp", "searing gorge" } },
  { key = "morgan's vigil", name = "Morgan's Vigil", kind = "town", faction = "A", aliases = { "morgans vigil" } },
  { key = "flame crest", name = "Flame Crest", kind = "town", faction = "H", aliases = { "fc" } },
  { key = "kargath", name = "Kargath", kind = "town", faction = "H", aliases = { "karg", "badlands" } },
  { key = "grom'gol", name = "Grom'gol", kind = "town", faction = "H", aliases = { "gg", "gromgol" } },
  { key = "crossroads", name = "Crossroads", kind = "town", faction = "H", aliases = { "xr", "xroads" } },
  { key = "camp taurajo", name = "Camp Taurajo", kind = "town", faction = "H", aliases = { "taurajo" } },
  { key = "tarren mill", name = "Tarren Mill", kind = "town", faction = "H", aliases = { "tm" } },
  { key = "hammerfall", name = "Hammerfall", kind = "town", faction = "H", aliases = { "hf" } },
  { key = "stonard", name = "Stonard", kind = "town", faction = "H", aliases = { "swamp of sorrows" } },
  { key = "revantusk village", name = "Revantusk Village", kind = "town", faction = "H", aliases = { "revantusk", "hinterlands" } },
  { key = "camp mojache", name = "Camp Mojache", kind = "town", faction = "H", aliases = { "mojache" } },
  { key = "shadowprey village", name = "Shadowprey Village", kind = "town", faction = "H", aliases = { "shadowprey" } },
  { key = "sun rock retreat", name = "Sun Rock Retreat", kind = "town", faction = "H", aliases = { "sun rock" } },
  { key = "freewind post", name = "Freewind Post", kind = "town", faction = "H", aliases = { "freewind" } },
  { key = "brackenwall village", name = "Brackenwall Village", kind = "town", faction = "H", aliases = { "brackenwall" } },
  { key = "splintertree post", name = "Splintertree Post", kind = "town", faction = "H", aliases = { "splintertree" } },
  { key = "valormok", name = "Valormok", kind = "town", faction = "H", aliases = { "azshara" } },
  { key = "southshore", name = "Southshore", kind = "town", faction = "A", aliases = { "ss" } },
  { key = "menethil harbor", name = "Menethil Harbor", kind = "town", faction = "A", aliases = { "menethil", "wetlands" } },
  { key = "theramore", name = "Theramore", kind = "town", faction = "A", aliases = { "theramore isle" } },
  { key = "feathermoon stronghold", name = "Feathermoon Stronghold", kind = "town", faction = "A", aliases = { "feathermoon" } },
  { key = "refuge pointe", name = "Refuge Pointe", kind = "town", faction = "A", aliases = { "refuge" } },
  { key = "aerie peak", name = "Aerie Peak", kind = "town", faction = "A", aliases = { "aerie" } },
  { key = "chillwind camp", name = "Chillwind Camp", kind = "town", faction = "A", aliases = { "chillwind" } },
  { key = "nijel's point", name = "Nijel's Point", kind = "town", faction = "A", aliases = { "nijels point" } },
  { key = "astranaar", name = "Astranaar", kind = "town", faction = "A", aliases = { "ashenvale" } },
  { key = "darkshire", name = "Darkshire", kind = "town", faction = "A", aliases = { "duskwood" } },
  { key = "lakeshire", name = "Lakeshire", kind = "town", faction = "A", aliases = { "redridge" } },
  { key = "sentinel hill", name = "Sentinel Hill", kind = "town", faction = "A", aliases = { "westfall" } },
  { key = "thelsamar", name = "Thelsamar", kind = "town", faction = "A", aliases = { "loch modan" } },
  { key = "nethergarde keep", name = "Nethergarde Keep", kind = "town", faction = "A", aliases = { "nethergarde" } },
  { key = "riverglades", name = "Riverglades", kind = "zone", faction = "N", aliases = { "river", "rg" } },

  -- Dungeons
  { key = "ragefire chasm", name = "Ragefire Chasm", kind = "dungeon", faction = "H", aliases = { "rfc" } },
  { key = "wailing caverns", name = "Wailing Caverns", kind = "dungeon", faction = "N", aliases = { "wc" } },
  { key = "deadmines", name = "Deadmines", kind = "dungeon", faction = "N", aliases = { "dm", "vc" } },
  { key = "shadowfang keep", name = "Shadowfang Keep", kind = "dungeon", faction = "N", aliases = { "sfk" } },
  { key = "blackfathom deeps", name = "Blackfathom Deeps", kind = "dungeon", faction = "N", aliases = { "bfd" } },
  { key = "stockade", name = "The Stockade", kind = "dungeon", faction = "A", aliases = { "stocks", "stockades" } },
  { key = "gnomeregan", name = "Gnomeregan", kind = "dungeon", faction = "N", aliases = { "gnomer", "gnom" } },
  { key = "razorfen kraul", name = "Razorfen Kraul", kind = "dungeon", faction = "N", aliases = { "rfk" } },
  { key = "razorfen downs", name = "Razorfen Downs", kind = "dungeon", faction = "N", aliases = { "rfd" } },
  { key = "scarlet monastery", name = "Scarlet Monastery", kind = "dungeon", faction = "N", aliases = { "sm", "sm cath", "sm arm", "sm lib", "sm gy" } },
  { key = "uldaman", name = "Uldaman", kind = "dungeon", faction = "N", aliases = { "ulda" } },
  { key = "zulfarrak", name = "Zul'Farrak", kind = "dungeon", faction = "N", aliases = { "zf", "zul farrak" } },
  { key = "maraudon", name = "Maraudon", kind = "dungeon", faction = "N", aliases = { "mara" } },
  { key = "sunken temple", name = "Sunken Temple", kind = "dungeon", faction = "N", aliases = { "st", "temple of atal'hakkar" } },
  { key = "blackrock depths", name = "Blackrock Depths", kind = "dungeon", faction = "N", aliases = { "brd" } },
  { key = "blackrock spire", name = "Blackrock Spire", kind = "dungeon", faction = "N", aliases = { "lbrs", "ubrs", "brm", "blackrock mountain" } },
  { key = "dire maul", name = "Dire Maul", kind = "dungeon", faction = "N", aliases = { "dme", "dmw", "dmn", "dm north", "dm east", "dm west", "dm tribute", "dmt" } },
  { key = "scholomance", name = "Scholomance", kind = "dungeon", faction = "N", aliases = { "scholo" } },
  { key = "stratholme", name = "Stratholme", kind = "dungeon", faction = "N", aliases = { "strat", "strat ud", "strat live" } },

  -- Phase 1 Raids & World Buff / High-Traffic Zones
  { key = "molten core", name = "Molten Core", kind = "raid", faction = "N", aliases = { "mc" } },
  { key = "onyxia's lair", name = "Onyxia's Lair", kind = "raid", faction = "N", aliases = { "ony", "onyxia", "ony lair" } },
  { key = "blackwing lair", name = "Blackwing Lair", kind = "raid", faction = "N", aliases = { "bwl" } },
  { key = "zul'gurub", name = "Zul'Gurub", kind = "raid", faction = "N", aliases = { "zg", "zulgurub", "yojamba" } },
  { key = "aq20", name = "Ruins of Ahn'Qiraj", kind = "raid", faction = "N", aliases = { "aq", "aq40", "ahnqiraj" } },
  { key = "naxxramas", name = "Naxxramas", kind = "raid", faction = "N", aliases = { "naxx" } },
  { key = "felwood", name = "Felwood", kind = "zone", faction = "N", aliases = { "songflower", "sf", "bloodvenom" } },
  { key = "un'goro crater", name = "Un'Goro Crater", kind = "zone", faction = "N", aliases = { "ungoro", "un'goro", "marshal's refuge" } },
  { key = "feralas", name = "Feralas", kind = "zone", faction = "N", aliases = { "feral" } },
  { key = "stranglethorn vale", name = "Stranglethorn Vale", kind = "zone", faction = "N", aliases = { "stv" } },
  { key = "burning steppes", name = "Burning Steppes", kind = "zone", faction = "N", aliases = { "bs" } },
  { key = "eastern plaguelands", name = "Eastern Plaguelands", kind = "zone", faction = "N", aliases = { "epl" } },
  { key = "western plaguelands", name = "Western Plaguelands", kind = "zone", faction = "N", aliases = { "wpl" } },
}

local byKey = {}
local byToken = {}

local function NormToken(s)
  local t = OS.Str(s, ""):lower()
  t = t:gsub("['`]", "")
  t = t:gsub("[^%w%s]", " ")
  t = t:gsub("%s+", " ")
  return t:match("^%s*(.-)%s*$") or ""
end

for i = 1, #CATALOG do
  local p = CATALOG[i]
  byKey[p.key] = p
  byToken[NormToken(p.key)] = p
  byToken[NormToken(p.name)] = p
  if p.aliases then
    for j = 1, #p.aliases do
      byToken[NormToken(p.aliases[j])] = p
    end
  end
end

function Places.All()
  local out = {}
  for i = 1, #CATALOG do
    out[i] = CATALOG[i]
  end
  return out
end

function Places.ByKey(key)
  local k = OS.Str(key, ""):lower()
  return byKey[k] or byToken[NormToken(k)]
end

function Places.Normalize(text)
  local p = Places.Match(text)
  if p then
    return p.name, p.key
  end
  local clean = OS.Sanitize(text, 40)
  return clean, clean:lower()
end

function Places.Match(query)
  local q = NormToken(query)
  if q == "" then
    return nil
  end
  if byToken[q] then
    return byToken[q]
  end
  -- Word-boundary alias match for free-form chat messages.
  local padded = " " .. q .. " "
  local best = nil
  local bestLen = 0
  for i = 1, #CATALOG do
    local p = CATALOG[i]
    local nameTok = NormToken(p.name)
    if #nameTok > bestLen and padded:find(" " .. nameTok .. " ", 1, true) then
      best = p
      bestLen = #nameTok
    end
    if p.aliases then
      for j = 1, #p.aliases do
        local a = NormToken(p.aliases[j])
        if #a >= 2 and #a > bestLen and padded:find(" " .. a .. " ", 1, true) then
          best = p
          bestLen = #a
        end
      end
    end
  end
  return best
end

function Places.GoesTo(driverDest, wantedDest)
  local w = NormToken(wantedDest)
  if w == "" then
    return true
  end
  local dp = Places.Match(driverDest)
  local wp = Places.Match(wantedDest)
  if dp and wp then
    return dp.key == wp.key
  end
  local d = NormToken(driverDest)
  if d == "" then
    return false
  end
  return d:find(w, 1, true) ~= nil
end

function Places.Current()
  local zone = ""
  local sub = ""
  if type(GetRealZoneText) == "function" then
    local ok, z = pcall(GetRealZoneText)
    if ok then
      zone = OS.Str(z, "")
    end
  end
  if type(GetSubZoneText) == "function" then
    local ok, sz = pcall(GetSubZoneText)
    if ok then
      sub = OS.Str(sz, "")
    end
  end
  local matched = Places.Match(sub) or Places.Match(zone)
  if matched then
    return matched.name, matched.key
  end
  if sub ~= "" then
    return sub, NormToken(sub)
  end
  return zone, NormToken(zone)
end
