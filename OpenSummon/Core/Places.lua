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
  P("riverglades", "Riverglades", "zone", "N", "Riverglades", { "river" }),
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
  P("feralas", "Feralas", "zone", "N", "Feralas", { "feral" }),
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

-- Preserve UTF-8 non-ASCII bytes (0x80..0xFF) while stripping ASCII punctuation/control chars.
local function NormToken(s)
  local t = OS.Str(s, ""):gsub("\226\128\153", "'"):lower()
  t = t:gsub("['`]", "")
  t = t:gsub("[%c%p]", " ")
  t = t:gsub("%s+", " ")
  return t:match("^%s*(.-)%s*$") or ""
end

for i = 1, #CATALOG do
  local p = CATALOG[i]
  byKey[p.key] = p
  byToken[NormToken(p.key)] = p
  byToken[NormToken(p.name)] = p
  local strippedKey = NormToken(p.key):gsub("^the%s+", "")
  if strippedKey ~= "" and not byToken[strippedKey] then
    byToken[strippedKey] = p
  end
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
  -- Word-boundary alias match for free-form chat messages.
  local padded = " " .. q .. " "
  local best = nil
  local bestLen = 0
  for i = 1, #CATALOG do
    local p = CATALOG[i]
    local keyTok = NormToken(p.key)
    if #keyTok >= 2 and #keyTok > bestLen and padded:find(" " .. keyTok .. " ", 1, true) then
      best = p
      bestLen = #keyTok
    end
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

local function StripThe(t)
  return (t:gsub("^the%s+", ""))
end

function Places.InZone(placeName, zoneName)
  local p = Places.Match(placeName)
  local zNorm = NormToken(zoneName)
  if not p or zNorm == "" then
    return false
  end
  local zp = Places.Match(zoneName)
  local targetZone = (zp and zp.kind == "zone") and NormToken(zp.name) or zNorm
  local pz = p.zone and NormToken(p.zone) or ""
  if pz ~= "" and (pz == targetZone or StripThe(pz) == StripThe(targetZone)) then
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
  local dz = (dp and dp.zone) and NormToken(dp.zone) or ""
  if dp and wp then
    if dp.key == wp.key then
      return true
    end
    if dz ~= "" then
      local wStrip = StripThe(w)
      if dz == w or StripThe(dz) == wStrip then
        return true
      end
      if wp.kind == "zone" and StripThe(dz) == StripThe(NormToken(wp.name)) then
        return true
      end
    end
    return false
  end
  if dz ~= "" and (dz == w or StripThe(dz) == StripThe(w)) then
    return true
  end
  local d = NormToken(driverDest)
  if d == "" or #w < 3 then
    return false
  end
  return d:find(w, 1, true) ~= nil
end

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
  if type(C_Map.GetMapInfo) == "function" then
    local okInfo, info = pcall(C_Map.GetMapInfo, mapID)
    if okInfo and type(info) == "table" and not OS.IsSecret(info.mapType) then
      if type(info.mapType) == "number" and info.mapType <= 2 then
        return 0, 0, 0
      end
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

-- Stylized Mini-Azeroth coordinates (0..1000 top-left origin, zero C_Map calls).
local ZONE_COORDS = {
  ["teldrassil"] = { 145, 115, "K" }, ["darkshore"] = { 195, 235, "K" },
  ["moonglade"] = { 265, 165, "K" }, ["winterspring"] = { 335, 205, "K" },
  ["felwood"] = { 250, 275, "K" }, ["mount hyjal"] = { 295, 285, "K" },
  ["ashenvale"] = { 235, 375, "K" }, ["azshara"] = { 355, 355, "K" },
  ["stonetalon mountains"] = { 170, 445, "K" }, ["orgrimmar"] = { 340, 455, "K" },
  ["durotar"] = { 345, 500, "K" }, ["the barrens"] = { 265, 545, "K" },
  ["mulgore"] = { 195, 585, "K" }, ["desolace"] = { 130, 565, "K" },
  ["dustwallow marsh"] = { 315, 655, "K" }, ["feralas"] = { 155, 705, "K" },
  ["thousand needles"] = { 260, 745, "K" }, ["silithus"] = { 145, 855, "K" },
  ["un'goro crater"] = { 235, 840, "K" }, ["tanaris"] = { 320, 845, "K" },
  ["rog'mar"] = { 415, 440, "WF" }, ["tidegear coast"] = { 445, 555, "WF" },
  ["powderfuse port"] = { 485, 675, "WF" }, ["krol'dok stronghold"] = { 425, 775, "WF" },
  ["zephras isle"] = { 500, 365, "WF" }, ["riverglades"] = { 565, 335, "WF" },
  ["farholde keep"] = { 560, 495, "WF" },
  ["tirisfal glades"] = { 695, 215, "EK" }, ["western plaguelands"] = { 760, 225, "EK" },
  ["eastern plaguelands"] = { 845, 215, "EK" }, ["silverpine forest"] = { 665, 305, "EK" },
  ["alterac mountains"] = { 745, 305, "EK" }, ["hillsbrad foothills"] = { 745, 365, "EK" },
  ["the hinterlands"] = { 835, 335, "EK" }, ["arathi highlands"] = { 815, 415, "EK" },
  ["wetlands"] = { 780, 495, "EK" }, ["dun morogh"] = { 740, 575, "EK" },
  ["ironforge"] = { 745, 560, "EK" }, ["loch modan"] = { 830, 585, "EK" },
  ["searing gorge"] = { 755, 640, "EK" }, ["badlands"] = { 840, 655, "EK" },
  ["burning steppes"] = { 770, 695, "EK" }, ["stormwind"] = { 665, 700, "EK" },
  ["elwynn forest"] = { 685, 720, "EK" }, ["redridge mountains"] = { 785, 755, "EK" },
  ["westfall"] = { 645, 785, "EK" }, ["duskwood"] = { 720, 795, "EK" },
  ["swamp of sorrows"] = { 845, 790, "EK" }, ["blasted lands"] = { 825, 865, "EK" },
  ["stranglethorn vale"] = { 705, 895, "EK" },
}

local HUB_COORDS = {
  ["blackrock spire"] = { 755, 675, "EK" }, ["blackrock depths"] = { 755, 675, "EK" },
  ["molten core"] = { 755, 675, "EK" }, ["blackwing lair"] = { 755, 675, "EK" },
  ["thorium point"] = { 745, 630, "EK" }, ["flame crest"] = { 775, 695, "EK" },
  ["morgan's vigil"] = { 800, 715, "EK" }, ["orgrimmar"] = { 340, 455, "K" },
  ["ragefire chasm"] = { 340, 455, "K" }, ["crossroads"] = { 265, 515, "K" },
  ["wailing caverns"] = { 250, 525, "K" }, ["ratchet"] = { 305, 540, "K" },
  ["camp taurajo"] = { 255, 585, "K" }, ["razorfen kraul"] = { 245, 630, "K" },
  ["razorfen downs"] = { 270, 640, "K" }, ["darnassus"] = { 130, 110, "K" },
  ["rut'theran village"] = { 155, 145, "K" }, ["blackfathom deeps"] = { 180, 355, "K" },
  ["astranaar"] = { 225, 375, "K" }, ["splintertree post"] = { 285, 385, "K" },
  ["valormok"] = { 330, 365, "K" }, ["blackmaw hold"] = { 375, 345, "K" },
  ["nijel's point"] = { 155, 535, "K" }, ["maraudon"] = { 125, 565, "K" },
  ["shadowprey village"] = { 110, 590, "K" }, ["brackenwall village"] = { 295, 640, "K" },
  ["alcaz prison"] = { 360, 635, "K" }, ["theramore"] = { 345, 670, "K" },
  ["onyxia's lair"] = { 315, 695, "K" }, ["feathermoon stronghold"] = { 115, 700, "K" },
  ["dire maul"] = { 165, 675, "K" }, ["shen'dralas"] = { 165, 675, "K" },
  ["camp mojache"] = { 195, 710, "K" }, ["cenarion hold"] = { 155, 835, "K" },
  ["aq20"] = { 135, 885, "K" }, ["aq40"] = { 135, 885, "K" },
  ["zulfarrak"] = { 305, 815, "K" }, ["gadgetzan"] = { 325, 840, "K" },
  ["the shaper's terrace"] = { 220, 830, "K" }, ["rog'mar"] = { 415, 440, "WF" },
  ["powderfuse port"] = { 485, 675, "WF" }, ["farholde keep"] = { 560, 495, "WF" },
  ["krol'dok stronghold"] = { 425, 775, "WF" }, ["tidegear coast"] = { 445, 555, "WF" },
  ["zephras isle"] = { 500, 365, "WF" }, ["riverglades"] = { 565, 335, "WF" },
  ["undercity"] = { 695, 225, "EK" }, ["ruins of lordaeron"] = { 695, 225, "EK" },
  ["scarlet monastery"] = { 730, 195, "EK" }, ["chillwind camp"] = { 755, 260, "EK" },
  ["scholomance"] = { 785, 255, "EK" }, ["stratholme"] = { 825, 185, "EK" },
  ["naxxramas"] = { 860, 195, "EK" }, ["light's hope chapel"] = { 865, 225, "EK" },
  ["the sepulcher"] = { 665, 290, "EK" }, ["shadowfang keep"] = { 665, 325, "EK" },
  ["city of dalaran"] = { 725, 325, "EK" }, ["tarren mill"] = { 755, 350, "EK" },
  ["southshore"] = { 745, 385, "EK" }, ["aerie peak"] = { 805, 325, "EK" },
  ["revantusk village"] = { 865, 355, "EK" }, ["refuge pointe"] = { 800, 410, "EK" },
  ["hammerfall"] = { 840, 415, "EK" }, ["menethil harbor"] = { 740, 495, "EK" },
  ["excavation site wetlands"] = { 790, 510, "EK" }, ["gnomeregan"] = { 705, 570, "EK" },
  ["ironforge"] = { 745, 560, "EK" }, ["the hall of thanes"] = { 765, 575, "EK" },
  ["kargath"] = { 810, 655, "EK" }, ["uldaman"] = { 855, 640, "EK" },
  ["stormwind"] = { 665, 700, "EK" }, ["stockade"] = { 665, 700, "EK" },
  ["sentinel hill"] = { 650, 775, "EK" }, ["deadmines"] = { 640, 805, "EK" },
  ["stonard"] = { 830, 790, "EK" }, ["sunken temple"] = { 860, 790, "EK" },
  ["zul'gurub"] = { 730, 855, "EK" }, ["grom'gol"] = { 685, 875, "EK" },
  ["booty bay"] = { 695, 930, "EK" }, ["the drowned city"] = { 720, 905, "EK" },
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
