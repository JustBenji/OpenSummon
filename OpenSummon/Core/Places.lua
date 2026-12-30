-- OpenSummon: Core/Places.lua
-- Canonical catalog of WoW Forever capitals, towns, dungeons, raids, and zones,
-- with UTF-8 safe matching, zone containment, and secret-safe C_Map coordinates.

local _, OS = ...
local Places = {}
OS.Places = Places

local function P(k, n, kd, f, z, a)
  return { key = k, name = n, kind = kd, faction = f, zone = z, aliases = a or {} }
end

local CATALOG = {
  -- Horde Capitals
  P("orgrimmar", "Orgrimmar", "capital", "H", "Durotar", { "org", "og" }),
  P("undercity", "Undercity", "capital", "H", "Tirisfal Glades", { "uc" }),
  P("thunder bluff", "Thunder Bluff", "capital", "H", "Mulgore", { "tb" }),
  -- Alliance Capitals
  P("stormwind", "Stormwind", "capital", "A", "Elwynn Forest", { "sw", "stormwind city" }),
  P("ironforge", "Ironforge", "capital", "A", "Dun Morogh", { "iron forge" }),
  P("darnassus", "Darnassus", "capital", "A", "Teldrassil", { "darn" }),
  -- Neutral & Faction Towns
  P("booty bay", "Booty Bay", "town", "N", "Stranglethorn Vale", { "bb" }),
  P("gadgetzan", "Gadgetzan", "town", "N", "Tanaris", { "gad", "gadget", "tanaris" }),
  P("ratchet", "Ratchet", "town", "N", "The Barrens", { "ratch" }),
  P("everlook", "Everlook", "town", "N", "Winterspring", { "winterspring" }),
  P("cenarion hold", "Cenarion Hold", "town", "N", "Silithus", { "silithus" }),
  P("light's hope chapel", "Light's Hope Chapel", "town", "N", "Eastern Plaguelands", { "lhc", "lights hope" }),
  P("thorium point", "Thorium Point", "town", "N", "Searing Gorge", { "tp", "searing gorge" }),
  P("nighthaven", "Nighthaven", "town", "N", "Moonglade", { "moonglade" }),
  P("morgan's vigil", "Morgan's Vigil", "town", "A", "Burning Steppes", { "morgans vigil" }),
  P("flame crest", "Flame Crest", "town", "H", "Burning Steppes", { "fc" }),
  P("kargath", "Kargath", "town", "H", "Badlands", { "karg", "badlands" }),
  P("grom'gol", "Grom'gol", "town", "H", "Stranglethorn Vale", { "gg", "gromgol" }),
  P("crossroads", "Crossroads", "town", "H", "The Barrens", { "xr", "xroads" }),
  P("camp taurajo", "Camp Taurajo", "town", "H", "The Barrens", { "taurajo" }),
  P("tarren mill", "Tarren Mill", "town", "H", "Hillsbrad Foothills", { "tm" }),
  P("the sepulcher", "The Sepulcher", "town", "H", "Silverpine Forest", { "sepulcher" }),
  P("hammerfall", "Hammerfall", "town", "H", "Arathi Highlands", { "hf" }),
  P("stonard", "Stonard", "town", "H", "Swamp of Sorrows", { "swamp of sorrows" }),
  P("revantusk village", "Revantusk Village", "town", "H", "The Hinterlands", { "revantusk", "hinterlands" }),
  P("camp mojache", "Camp Mojache", "town", "H", "Feralas", { "mojache" }),
  P("shadowprey village", "Shadowprey Village", "town", "H", "Desolace", { "shadowprey" }),
  P("sun rock retreat", "Sun Rock Retreat", "town", "H", "Stonetalon Mountains", { "sun rock" }),
  P("freewind post", "Freewind Post", "town", "H", "Thousand Needles", { "freewind" }),
  P("brackenwall village", "Brackenwall Village", "town", "H", "Dustwallow Marsh", { "brackenwall" }),
  P("splintertree post", "Splintertree Post", "town", "H", "Ashenvale", { "splintertree" }),
  P("valormok", "Valormok", "town", "H", "Azshara", { "azshara" }),
  P("southshore", "Southshore", "town", "A", "Hillsbrad Foothills", { "ss" }),
  P("menethil harbor", "Menethil Harbor", "town", "A", "Wetlands", { "menethil", "wetlands" }),
  P("theramore", "Theramore", "town", "A", "Dustwallow Marsh", { "theramore isle" }),
  P("feathermoon stronghold", "Feathermoon Stronghold", "town", "A", "Feralas", { "feathermoon" }),
  P("refuge pointe", "Refuge Pointe", "town", "A", "Arathi Highlands", { "refuge" }),
  P("aerie peak", "Aerie Peak", "town", "A", "The Hinterlands", { "aerie" }),
  P("chillwind camp", "Chillwind Camp", "town", "A", "Western Plaguelands", { "chillwind" }),
  P("nijel's point", "Nijel's Point", "town", "A", "Desolace", { "nijels point" }),
  P("astranaar", "Astranaar", "town", "A", "Ashenvale", { "ashenvale" }),
  P("auberdine", "Auberdine", "town", "A", "Darkshore", { "darkshore" }),
  P("rut'theran village", "Rut'theran Village", "town", "A", "Teldrassil", { "ruttheran" }),
  P("darkshire", "Darkshire", "town", "A", "Duskwood", { "duskwood" }),
  P("lakeshire", "Lakeshire", "town", "A", "Redridge Mountains", { "redridge" }),
  P("sentinel hill", "Sentinel Hill", "town", "A", "Westfall", { "westfall" }),
  P("thelsamar", "Thelsamar", "town", "A", "Loch Modan", { "loch modan" }),
  P("nethergarde keep", "Nethergarde Keep", "town", "A", "Blasted Lands", { "nethergarde" }),
  -- WoW Forever Hubs & Custom Zones/Dungeons
  P("rog'mar", "Rog'mar", "town", "H", "Riverglades", { "rogmar", "rog mar" }),
  P("powderfuse port", "Powderfuse Port", "town", "N", "Riverglades", { "powderfuse" }),
  P("farholde keep", "Farholde Keep", "town", "A", "Riverglades", { "farholde" }),
  P("tidegear coast", "Tidegear Coast", "town", "A", "Tidegear Coast", { "tidegear" }),
  P("krol'dok stronghold", "Krol'dok Stronghold", "dungeon", "H", "Riverglades", { "kroldok", "krol dok" }),
  P("riverglades", "Riverglades", "zone", "N", "Riverglades"),
  P("mount hyjal", "Mount Hyjal", "zone", "N", "Mount Hyjal", { "hyjal" }),
  P("shen'dralas", "Shen'dralas", "zone", "N", "Feralas", { "shendralas" }),
  P("zephras isle", "Zephras Isle", "zone", "N", "Zephras Isle", { "zephras" }),
  P("city of dalaran", "City of Dalaran", "town", "N", "Alterac Mountains", { "dalaran" }),
  P("alcaz prison", "Alcaz Prison", "dungeon", "N", "Dustwallow Marsh", { "alcaz" }),
  P("blackmaw hold", "Blackmaw Hold", "dungeon", "N", "Azshara", { "blackmaw" }),
  P("excavation site wetlands", "Excavation Site: Wetlands", "dungeon", "N", "Wetlands", { "wetlands excavation" }),
  P("ruins of lordaeron", "Ruins of Lordaeron", "dungeon", "N", "Tirisfal Glades", { "lordaeron" }),
  P("the drowned city", "The Drowned City", "dungeon", "N", "Stranglethorn Vale", { "drowned city" }),
  P("the hall of thanes", "The Hall of Thanes", "dungeon", "N", "Ironforge", { "hall of thanes" }),
  P("the shaper's terrace", "The Shaper's Terrace", "dungeon", "N", "Un'Goro Crater", { "shapers terrace" }),
  -- Dungeons
  P("ragefire chasm", "Ragefire Chasm", "dungeon", "H", "Orgrimmar", { "rfc" }),
  P("wailing caverns", "Wailing Caverns", "dungeon", "N", "The Barrens", { "wc" }),
  P("deadmines", "Deadmines", "dungeon", "N", "Westfall", { "vc" }),
  P("shadowfang keep", "Shadowfang Keep", "dungeon", "N", "Silverpine Forest", { "sfk" }),
  P("blackfathom deeps", "Blackfathom Deeps", "dungeon", "N", "Ashenvale", { "bfd" }),
  P("stockade", "The Stockade", "dungeon", "A", "Stormwind", { "stocks", "stockades", "stockade", "stormwind stockade" }),
  P("gnomeregan", "Gnomeregan", "dungeon", "N", "Dun Morogh", { "gnomer", "gnom" }),
  P("razorfen kraul", "Razorfen Kraul", "dungeon", "N", "The Barrens", { "rfk" }),
  P("razorfen downs", "Razorfen Downs", "dungeon", "N", "The Barrens", { "rfd" }),
  P("scarlet monastery", "Scarlet Monastery", "dungeon", "N", "Tirisfal Glades", { "sm", "sm cath", "sm arm", "sm lib", "sm gy" }),
  P("uldaman", "Uldaman", "dungeon", "N", "Badlands", { "ulda" }),
  P("zulfarrak", "Zul'Farrak", "dungeon", "N", "Tanaris", { "zf", "zul farrak" }),
  P("maraudon", "Maraudon", "dungeon", "N", "Desolace", { "mara" }),
  P("sunken temple", "Sunken Temple", "dungeon", "N", "Swamp of Sorrows", { "st", "temple of atal'hakkar" }),
  P("blackrock depths", "Blackrock Depths", "dungeon", "N", "Burning Steppes", { "brd" }),
  P("blackrock spire", "Blackrock Spire", "dungeon", "N", "Burning Steppes", { "lbrs", "ubrs", "brm", "blackrock mountain" }),
  P("dire maul", "Dire Maul", "dungeon", "N", "Feralas", { "dme", "dmw", "dmn", "dmt", "dm e", "dm w", "dm n", "dm t", "dm north", "dm east", "dm west", "dm tribute" }),
  P("scholomance", "Scholomance", "dungeon", "N", "Western Plaguelands", { "scholo" }),
  P("stratholme", "Stratholme", "dungeon", "N", "Eastern Plaguelands", { "strat", "strat ud", "strat live" }),
  -- Raids & Zones
  P("molten core", "Molten Core", "raid", "N", "Burning Steppes", { "mc" }),
  P("onyxia's lair", "Onyxia's Lair", "raid", "N", "Dustwallow Marsh", { "ony", "onyxia", "ony lair" }),
  P("blackwing lair", "Blackwing Lair", "raid", "N", "Burning Steppes", { "bwl" }),
  P("zul'gurub", "Zul'Gurub", "raid", "N", "Stranglethorn Vale", { "zg", "zulgurub", "yojamba" }),
  P("aq20", "Ruins of Ahn'Qiraj", "raid", "N", "Silithus", { "aq 20", "ruins of ahnqiraj" }),
  P("aq40", "Temple of Ahn'Qiraj", "raid", "N", "Silithus", { "aq", "aq 40", "ahnqiraj", "temple of ahnqiraj" }),
  P("naxxramas", "Naxxramas", "raid", "N", "Eastern Plaguelands", { "naxx" }),
  P("felwood", "Felwood", "zone", "N", "Felwood", { "songflower", "bloodvenom" }),
  P("un'goro crater", "Un'Goro Crater", "zone", "N", "Un'Goro Crater", { "ungoro", "un'goro", "marshal's refuge" }),
  P("feralas", "Feralas", "zone", "N", "Feralas"),
  P("stranglethorn vale", "Stranglethorn Vale", "zone", "N", "Stranglethorn Vale", { "stv" }),
  P("burning steppes", "Burning Steppes", "zone", "N", "Burning Steppes"),
  P("eastern plaguelands", "Eastern Plaguelands", "zone", "N", "Eastern Plaguelands", { "epl" }),
  P("western plaguelands", "Western Plaguelands", "zone", "N", "Western Plaguelands", { "wpl" }),
  P("the barrens", "The Barrens", "zone", "N", "The Barrens", { "barrens" }),
  P("hillsbrad foothills", "Hillsbrad Foothills", "zone", "N", "Hillsbrad Foothills", { "hillsbrad" }),
  P("desolace", "Desolace", "zone", "N", "Desolace"),
  P("dustwallow marsh", "Dustwallow Marsh", "zone", "N", "Dustwallow Marsh", { "dustwallow" }),
  P("arathi highlands", "Arathi Highlands", "zone", "N", "Arathi Highlands", { "arathi" }),
  P("blasted lands", "Blasted Lands", "zone", "N", "Blasted Lands", { "blasted" }),
  P("elwynn forest", "Elwynn Forest", "zone", "A", "Elwynn Forest", { "elwynn" }),
  P("mulgore", "Mulgore", "zone", "H", "Mulgore"),
}

local byKey = {}
local byToken = {}
local MATCH_TOKENS = {}

-- Preserve UTF-8 non-ASCII bytes (0x80..0xFF) while stripping ASCII punctuation/control chars.
local function NormToken(s)
  local t = OS.Str(s, ""):gsub("\226\128\153", "'"):lower()
  t = t:gsub("['`]", "")
  t = t:gsub("[%c%p]", " ")
  t = t:gsub("%s+", " ")
  return t:match("^%s*(.-)%s*$") or ""
end

local function StripThe(t)
  return (t:gsub("^the%s+", ""))
end

local seenMatchTok = {}
local function AddMatchToken(tok, place, catIdx, tokOrder, minLen)
  if #tok >= minLen and not seenMatchTok[tok] then
    seenMatchTok[tok] = true
    MATCH_TOKENS[#MATCH_TOKENS + 1] = {
      padded = " " .. tok .. " ",
      len = #tok,
      place = place,
      catIdx = catIdx,
      tokOrder = tokOrder,
    }
  end
end

for i = 1, #CATALOG do
  local p = CATALOG[i]
  local keyTok = NormToken(p.key)
  local nameTok = NormToken(p.name)
  local zoneTok = p.zone and NormToken(p.zone) or ""
  p._nameTok = nameTok
  p._nameStrip = StripThe(nameTok)
  p._zoneTok = zoneTok
  p._zoneStrip = StripThe(zoneTok)
  byKey[p.key] = p
  byToken[keyTok] = p
  byToken[nameTok] = p
  local strippedKey = StripThe(keyTok)
  if strippedKey ~= "" and not byToken[strippedKey] then
    byToken[strippedKey] = p
  end
  local order = 1
  AddMatchToken(keyTok, p, i, order, 2)
  order = order + 1
  AddMatchToken(nameTok, p, i, order, 1)
  if p.aliases then
    for j = 1, #p.aliases do
      local aTok = NormToken(p.aliases[j])
      byToken[aTok] = p
      order = order + 1
      AddMatchToken(aTok, p, i, order, 2)
    end
  end
end

table.sort(MATCH_TOKENS, function(a, b)
  if a.len ~= b.len then return a.len > b.len end
  if a.catIdx ~= b.catIdx then return a.catIdx < b.catIdx end
  return a.tokOrder < b.tokOrder
end)

function Places.All()
  local out = {}
  for i = 1, #CATALOG do
    out[i] = CATALOG[i]
  end
  return out
end

function Places.ByKey(key)
  local raw = OS.Str(key, ""):lower():match("^%s*(.-)%s*$") or ""
  if raw == "" then
    return nil
  end
  if byKey[raw] then
    return byKey[raw]
  end
  local norm = NormToken(raw)
  if byToken[norm] then
    return byToken[norm]
  end
  local stripped = norm:gsub("^the%s+", "")
  if stripped ~= norm and stripped ~= "" then
    return byKey[stripped] or byToken[stripped]
  end
  return nil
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
  local stripped = q:gsub("^the%s+", "")
  if stripped ~= q and byToken[stripped] then
    return byToken[stripped]
  end
  -- Word-boundary alias match for free-form chat messages (precompiled longest-first).
  local padded = " " .. q .. " "
  for i = 1, #MATCH_TOKENS do
    local t = MATCH_TOKENS[i]
    if padded:find(t.padded, 1, true) then
      return t.place
    end
  end
  return nil
end

function Places.InZone(placeName, zoneName)
  local p = Places.Match(placeName)
  local zNorm = NormToken(zoneName)
  if not p or zNorm == "" then
    return false
  end
  local zp = Places.Match(zoneName)
  local targetZone = (zp and zp.kind == "zone") and zp._nameTok or zNorm
  local pz = p._zoneTok or ""
  if pz ~= "" and (pz == targetZone or p._zoneStrip == StripThe(targetZone)) then
    return true
  end
  if zp and zp.kind == "zone" and p.key == zp.key then
    return true
  end
  return false
end

function Places.GoesTo(driverDest, wantedDest)
  local w = NormToken(wantedDest)
  if w == "" then
    return true
  end
  local dp = Places.Match(driverDest)
  local wp = Places.Match(wantedDest)
  local dz = dp and dp._zoneTok or ""
  if dp and wp then
    if dp.key == wp.key then
      return true
    end
    if dz ~= "" then
      local wStrip = StripThe(w)
      if dz == w or dp._zoneStrip == wStrip then
        return true
      end
      if (wp.kind == "zone" or wp.kind == "capital") and dp._zoneStrip == wp._nameStrip then
        return true
      end
    end
    return false
  end
  if dz ~= "" and (dz == w or dp._zoneStrip == StripThe(w)) then
    return true
  end
  local d = NormToken(driverDest)
  if d == "" or #w < 3 then
    return false
  end
  return d:find(w, 1, true) ~= nil
end

local mapTypeCacheFn, mapTypeById = nil, {}

-- Secret-safe player map coordinates (returns mapID, x, y; 0, 0, 0 when unknown/continent/instance).
function Places.Coords()
  if type(C_Map) ~= "table"
    or type(C_Map.GetBestMapForUnit) ~= "function"
    or type(C_Map.GetPlayerMapPosition) ~= "function" then
    return 0, 0, 0
  end
  local okMap, mapID = pcall(C_Map.GetBestMapForUnit, "player")
  if not okMap or OS.IsSecret(mapID) or type(mapID) ~= "number" or mapID <= 0 then
    return 0, 0, 0
  end
  local mapKey = math.floor(mapID)
  if type(C_Map.GetMapInfo) == "function" then
    if C_Map.GetMapInfo ~= mapTypeCacheFn then
      mapTypeCacheFn = C_Map.GetMapInfo
      mapTypeById = {}
    end
    local mtype = mapTypeById[mapKey]
    if mtype == nil then
      local okInfo, info = pcall(C_Map.GetMapInfo, mapID)
      if okInfo and type(info) == "table" and not OS.IsSecret(info.mapType) and type(info.mapType) == "number" then
        mtype = info.mapType
        mapTypeById[mapKey] = mtype
      end
    end
    if type(mtype) == "number" and mtype <= 2 then
      return 0, 0, 0
    end
  end
  local okPos, pos = pcall(C_Map.GetPlayerMapPosition, mapID, "player")
  if not okPos or OS.IsSecret(pos) or type(pos) ~= "table" or type(pos.GetXY) ~= "function" then
    return 0, 0, 0
  end
  local okXY, x, y = pcall(pos.GetXY, pos)
  if not okXY or OS.IsSecret(x) or OS.IsSecret(y) or type(x) ~= "number" or type(y) ~= "number" then
    return 0, 0, 0
  end
  if x ~= x or y ~= y or (x == 0 and y == 0) then
    return 0, 0, 0
  end
  if x < 0 then x = 0 elseif x > 1 then x = 1 end
  if y < 0 then y = 0 elseif y > 1 then y = 1 end
  return math.floor(mapID), x, y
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

-- Cropped official Azeroth (mapID 947, U=[0.06..0.94], V=[0.10..0.88]) fallback coordinates (0..1000 top-left origin).
local ZONE_COORDS = {
  ["teldrassil"] = { 131, 122, "K" }, ["darkshore"] = { 176, 237, "K" },
  ["moonglade"] = { 233, 167, "K" }, ["winterspring"] = { 290, 212, "K" },
  ["felwood"] = { 222, 282, "K" }, ["mount hyjal"] = { 261, 288, "K" },
  ["ashenvale"] = { 205, 385, "K" }, ["azshara"] = { 301, 372, "K" },
  ["stonetalon mountains"] = { 153, 455, "K" }, ["orgrimmar"] = { 295, 455, "K" },
  ["durotar"] = { 301, 506, "K" }, ["the barrens"] = { 233, 551, "K" },
  ["mulgore"] = { 176, 583, "K" }, ["desolace"] = { 119, 571, "K" },
  ["dustwallow marsh"] = { 278, 673, "K" }, ["feralas"] = { 142, 724, "K" },
  ["thousand needles"] = { 233, 763, "K" }, ["silithus"] = { 142, 859, "K" },
  ["un'goro crater"] = { 210, 859, "K" }, ["tanaris"] = { 284, 859, "K" },
  ["rog'mar"] = { 415, 440, "WF" }, ["tidegear coast"] = { 445, 555, "WF" },
  ["powderfuse port"] = { 485, 675, "WF" }, ["krol'dok stronghold"] = { 425, 775, "WF" },
  ["zephras isle"] = { 500, 365, "WF" }, ["riverglades"] = { 565, 335, "WF" },
  ["farholde keep"] = { 560, 495, "WF" },
  ["tirisfal glades"] = { 722, 224, "EK" }, ["western plaguelands"] = { 778, 224, "EK" },
  ["eastern plaguelands"] = { 852, 218, "EK" }, ["silverpine forest"] = { 693, 301, "EK" },
  ["alterac mountains"] = { 750, 327, "EK" }, ["hillsbrad foothills"] = { 767, 359, "EK" },
  ["the hinterlands"] = { 841, 346, "EK" }, ["arathi highlands"] = { 830, 423, "EK" },
  ["wetlands"] = { 795, 506, "EK" }, ["dun morogh"] = { 756, 590, "EK" },
  ["ironforge"] = { 761, 571, "EK" }, ["loch modan"] = { 841, 596, "EK" },
  ["searing gorge"] = { 767, 647, "EK" }, ["badlands"] = { 845, 673, "EK" },
  ["burning steppes"] = { 790, 705, "EK" }, ["stormwind"] = { 699, 712, "EK" },
  ["elwynn forest"] = { 716, 731, "EK" }, ["redridge mountains"] = { 801, 763, "EK" },
  ["westfall"] = { 682, 788, "EK" }, ["duskwood"] = { 744, 808, "EK" },
  ["swamp of sorrows"] = { 855, 801, "EK" }, ["blasted lands"] = { 835, 878, "EK" },
  ["stranglethorn vale"] = { 733, 904, "EK" },
}

local HUB_COORDS = {
  ["blackrock spire"] = { 773, 686, "EK" }, ["blackrock depths"] = { 773, 686, "EK" },
  ["molten core"] = { 773, 686, "EK" }, ["blackwing lair"] = { 773, 686, "EK" },
  ["thorium point"] = { 760, 640, "EK" }, ["flame crest"] = { 790, 705, "EK" },
  ["morgan's vigil"] = { 813, 724, "EK" }, ["orgrimmar"] = { 295, 455, "K" },
  ["ragefire chasm"] = { 295, 455, "K" }, ["crossroads"] = { 233, 519, "K" },
  ["wailing caverns"] = { 222, 532, "K" }, ["ratchet"] = { 267, 545, "K" },
  ["camp taurajo"] = { 227, 590, "K" }, ["razorfen kraul"] = { 216, 635, "K" },
  ["razorfen downs"] = { 239, 647, "K" }, ["darnassus"] = { 131, 122, "K" },
  ["rut'theran village"] = { 148, 154, "K" }, ["blackfathom deeps"] = { 165, 359, "K" },
  ["astranaar"] = { 205, 385, "K" }, ["splintertree post"] = { 250, 391, "K" },
  ["valormok"] = { 301, 372, "K" }, ["blackmaw hold"] = { 335, 353, "K" },
  ["nijel's point"] = { 142, 538, "K" }, ["maraudon"] = { 119, 571, "K" },
  ["shadowprey village"] = { 102, 596, "K" }, ["brackenwall village"] = { 261, 654, "K" },
  ["alcaz prison"] = { 318, 647, "K" }, ["theramore"] = { 301, 686, "K" },
  ["onyxia's lair"] = { 278, 712, "K" }, ["feathermoon stronghold"] = { 108, 718, "K" },
  ["dire maul"] = { 153, 692, "K" }, ["shen'dralas"] = { 153, 692, "K" },
  ["camp mojache"] = { 176, 731, "K" }, ["cenarion hold"] = { 142, 859, "K" },
  ["aq20"] = { 125, 904, "K" }, ["aq40"] = { 125, 904, "K" },
  ["zulfarrak"] = { 267, 827, "K" }, ["gadgetzan"] = { 284, 859, "K" },
  ["the shaper's terrace"] = { 200, 848, "K" }, ["rog'mar"] = { 415, 440, "WF" },
  ["powderfuse port"] = { 485, 675, "WF" }, ["farholde keep"] = { 560, 495, "WF" },
  ["krol'dok stronghold"] = { 425, 775, "WF" }, ["tidegear coast"] = { 445, 555, "WF" },
  ["zephras isle"] = { 500, 365, "WF" }, ["riverglades"] = { 565, 335, "WF" },
  ["undercity"] = { 722, 224, "EK" }, ["ruins of lordaeron"] = { 722, 224, "EK" },
  ["scarlet monastery"] = { 750, 192, "EK" }, ["chillwind camp"] = { 773, 263, "EK" },
  ["scholomance"] = { 801, 256, "EK" }, ["stratholme"] = { 835, 186, "EK" },
  ["naxxramas"] = { 869, 199, "EK" }, ["light's hope chapel"] = { 875, 224, "EK" },
  ["the sepulcher"] = { 693, 301, "EK" }, ["shadowfang keep"] = { 693, 333, "EK" },
  ["city of dalaran"] = { 750, 327, "EK" }, ["tarren mill"] = { 767, 359, "EK" },
  ["southshore"] = { 761, 391, "EK" }, ["aerie peak"] = { 818, 333, "EK" },
  ["revantusk village"] = { 875, 365, "EK" }, ["refuge pointe"] = { 813, 417, "EK" },
  ["hammerfall"] = { 852, 423, "EK" }, ["menethil harbor"] = { 756, 506, "EK" },
  ["excavation site wetlands"] = { 807, 519, "EK" }, ["gnomeregan"] = { 727, 583, "EK" },
  ["ironforge"] = { 761, 571, "EK" }, ["the hall of thanes"] = { 778, 590, "EK" },
  ["kargath"] = { 824, 673, "EK" }, ["uldaman"] = { 864, 654, "EK" },
  ["stormwind"] = { 699, 712, "EK" }, ["stockade"] = { 699, 712, "EK" },
  ["sentinel hill"] = { 682, 788, "EK" }, ["deadmines"] = { 670, 814, "EK" },
  ["stonard"] = { 847, 801, "EK" }, ["sunken temple"] = { 869, 801, "EK" },
  ["zul'gurub"] = { 756, 865, "EK" }, ["grom'gol"] = { 716, 885, "EK" },
  ["booty bay"] = { 722, 942, "EK" }, ["the drowned city"] = { 744, 917, "EK" },
}

function Places.MiniMapPos(placeOrKey)
  local p = type(placeOrKey) == "table" and placeOrKey or (Places.ByKey(placeOrKey) or Places.Match(placeOrKey))
  if not p then
    local zc = ZONE_COORDS[NormToken(placeOrKey)]
    if zc then return zc[1] / 1000, zc[2] / 1000, zc[3] end
    return nil, nil, nil
  end
  local c = HUB_COORDS[p.key] or ZONE_COORDS[(p.zone or ""):lower()] or ZONE_COORDS[(p.key or ""):lower()]
  if not c then return nil, nil, nil end
  return c[1] / 1000, c[2] / 1000, c[3]
end
