-- OpenSummon: Core/Init.lua
-- Namespace, WoW 1.60.1 shims, secret guards, identity helpers, event bus,
-- channel outbox, formatting helpers, and SavedVariables v2 migration.

local addonName, OS = ...
if type(OS) ~= "table" then OS = {} end
_G.OpenSummon = OS

OS.NAME = addonName or "OpenSummon"
OS.DISPLAY_NAME = "OpenSummons"
OS.VERSION = "0.2.6"
OS.PROTO = 1
OS.SOUL_SHARD_ID = 6265

function OS.IsSecret(v)
  if type(v) == "nil" then return false end
  if type(issecretvalue) == "function" then
    local ok, res = pcall(issecretvalue, v)
    if ok and res then return true end
  end
  return false
end

function OS.Plain(v, fallback)
  if OS.IsSecret(v) then return fallback end
  return v
end

function OS.Str(v, fallback)
  if OS.IsSecret(v) then return fallback or "" end
  if type(v) == "string" then return v end
  if type(v) == "number" or type(v) == "boolean" then return tostring(v) end
  return fallback or ""
end

function OS.OptNum(v)
  if v == nil or OS.IsSecret(v) then return nil end
  local n = tonumber(v)
  if n == nil or n ~= n or n == math.huge or n == -math.huge then return nil end
  return n
end

function OS.Num(v, fallback)
  local n = OS.OptNum(v)
  if n == nil then return fallback or 0 end
  return n
end

function OS.TruncUtf8(s, maxBytes)
  local str = OS.Str(s, "")
  local limit = math.floor(OS.Num(maxBytes, 0))
  if limit <= 0 then return "" end
  if #str <= limit then return str end
  local cut = limit
  local nb = string.byte(str, cut + 1)
  if nb and nb >= 128 and nb <= 191 then
    while cut > 0 do
      local b = string.byte(str, cut)
      cut = cut - 1
      if not b or b < 128 or b > 191 then break end
    end
  end
  return cut <= 0 and "" or str:sub(1, cut)
end

function OS.Sanitize(v, maxLen)
  local s = OS.Str(v, ""):gsub("[%c~|]", " "):gsub("%s+", " "):match("^%s*(.-)%s*$") or ""
  if maxLen and #s > maxLen then
    s = OS.TruncUtf8(s, maxLen):match("^%s*(.-)%s*$") or ""
  end
  return s
end

function OS.FullName(name)
  return OS.Str(name, ""):gsub("[%c~|]", " "):gsub("%s+", " "):match("^%s*(.-)%s*$") or ""
end

local cachedRealmRaw, cachedRealmSuffixes = nil, nil
local function GetRealmSuffixes()
  local own = OS.PlayerRealm()
  if not own or own == "" or own == "Unknown" then return nil end
  if own == cachedRealmRaw and cachedRealmSuffixes then return cachedRealmSuffixes end
  local ownLower = own:lower()
  local suffixes = { "-" .. ownLower }
  local noSpace = ownLower:gsub("[%s']+", "")
  if noSpace ~= "" and noSpace ~= ownLower then suffixes[#suffixes + 1] = "-" .. noSpace end
  local compact = ownLower:gsub("[%s'%-]+", "")
  if compact ~= "" and compact ~= noSpace and compact ~= ownLower then suffixes[#suffixes + 1] = "-" .. compact end
  cachedRealmRaw = own
  cachedRealmSuffixes = suffixes
  return suffixes
end

local function StripOwnRealm(full)
  if not full:find("-", 1, true) then return full, false end
  local suffixes = GetRealmSuffixes()
  if not suffixes then return full, false end
  local lower = full:lower()
  for i = 1, #suffixes do
    local suffix = suffixes[i]
    local slen = #suffix
    if #lower > slen and lower:sub(#lower - slen + 1) == suffix then
      local base = full:sub(1, #full - slen):match("^%s*(.-)%s*$") or ""
      if base ~= "" then return base, true end
    end
  end
  return full, false
end

function OS.CleanName(name)
  local full = OS.FullName(name)
  if full == "" then return "" end
  local cleaned = StripOwnRealm(full)
  return cleaned
end

function OS.Key(name)
  local full = OS.FullName(name)
  if full == "" then return "" end
  local cleaned, stripped = StripOwnRealm(full)
  return (stripped and cleaned or full):lower()
end

function OS.Split(str, delim)
  local out = {}
  local s = OS.Str(str, "")
  if s == "" then return out end
  local sep, start, idx = delim or "~", 1, 1
  while true do
    local pos = s:find(sep, start, true)
    if not pos then
      out[idx] = s:sub(start)
      break
    end
    out[idx] = s:sub(start, pos - 1)
    start = pos + #sep
    idx = idx + 1
  end
  return out
end

local idCounter = 0
local ID_ALPHA = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"
function OS.NewId()
  idCounter = idCounter + 1
  local seed = math.floor((OS.Now() * 1000) % 2147483647) + idCounter * 7919
  local chars = {}
  for i = 1, 6 do
    seed = (seed * 1103515245 + 12345) % 2147483647
    local pos = (seed % #ID_ALPHA) + 1
    chars[i] = ID_ALPHA:sub(pos, pos)
  end
  return table.concat(chars)
end

function OS.Now()
  if type(GetTime) == "function" then
    local ok, t = pcall(GetTime)
    if ok and not OS.IsSecret(t) and type(t) == "number" then return t end
  end
  if type(time) == "function" then return time() end
  return 0
end

function OS.Epoch()
  if type(time) == "function" then
    local ok, t = pcall(time)
    if ok and not OS.IsSecret(t) and type(t) == "number" then return t end
  end
  return math.floor(OS.Now())
end

function OS.CurrentHour()
  return math.floor(OS.Epoch() / 3600)
end

function OS.FormatMoney(copper, zeroLabel)
  local c = math.floor(OS.Num(copper, 0))
  if c <= 0 then return zeroLabel or "Ask" end
  local g = math.floor(c / 10000)
  local s = math.floor((c % 10000) / 100)
  local cp = c % 100
  local parts = {}
  if g > 0 then parts[#parts + 1] = g .. "g" end
  if s > 0 then parts[#parts + 1] = s .. "s" end
  if cp > 0 and g == 0 then parts[#parts + 1] = cp .. "c" end
  return #parts == 0 and "0c" or table.concat(parts, " ")
end

function OS.ParseMoney(text)
  local s = OS.Str(text, ""):lower():match("^%s*(.-)%s*$") or ""
  if s == "" or s == "ask" or s == "free" or s == "0" or s:sub(1, 1) == "-" then return 0 end
  local prev
  repeat
    prev = s
    s = s:gsub("(%d),(%d%d%d)(%D)", "%1%2%3"):gsub("(%d),(%d%d%d)$", "%1%2")
  until s == prev
  s = s:gsub(",", ".")
  local total, matched = 0, false
  local g = s:match("(%d+%.?%d*)%s*g")
  if g then
    local v = OS.OptNum(g)
    if v and v > 0 then total = total + math.min(999999999, math.floor(v * 10000 + 0.5)) end
    matched = true
  end
  local sv = s:match("(%d+%.?%d*)%s*s")
  if sv then
    local v = OS.OptNum(sv)
    if v and v > 0 then total = total + math.min(999999999, math.floor(v * 100 + 0.5)) end
    matched = true
  end
  local cp = s:match("(%d+)%s*c")
  if cp then
    local v = OS.OptNum(cp)
    if v and v > 0 then total = total + math.min(999999999, math.floor(v)) end
    matched = true
  end
  if not matched then
    local plain = OS.OptNum(s)
    if plain and plain > 0 then total = math.min(999999999, math.floor(plain * 10000 + 0.5)) end
  end
  if total ~= total or total == math.huge or total == -math.huge then return 0 end
  if total > 999999999 then total = 999999999 end
  return math.max(0, total)
end

local TPL_KEYS = { rider = true, driver = true, dest = true, price = true }

function OS.FormatTemplate(tpl, vars, maxBytes)
  local raw = OS.Str(tpl, ""):gsub("[%c|]", " ")
  local v = type(vars) == "table" and vars or {}
  local out = raw:gsub("{(%a+)}", function(key)
    if not TPL_KEYS[key] then return "{" .. key .. "}" end
    local val = v[key]
    if val == nil then return "" end
    if key == "price" and type(val) == "number" then return OS.FormatMoney(val) end
    return OS.Str(val, ""):gsub("[%c|]", " "):gsub("%s+", " "):match("^%s*(.-)%s*$") or ""
  end)
  out = out:gsub("[%c|]", " "):gsub("%s+", " "):match("^%s*(.-)%s*$") or ""
  if maxBytes and maxBytes > 0 then out = OS.TruncUtf8(out, maxBytes) end
  return out
end

local RESTRICTION_ORDERED = {
  { key = "Combat", code = 0, reason = "combat" },
  { key = "Encounter", code = 1, reason = "encounter" },
  { key = "ChallengeMode", code = 2, reason = "challenge" },
  { key = "PvPMatch", code = 3, reason = "pvp" },
  { key = "Map", code = 4, reason = "map" },
}
local RESTRICTION_REASONS = { [0] = "combat", [1] = "encounter", [2] = "challenge", [3] = "pvp", [4] = "map" }

function OS.InCombat()
  if type(InCombatLockdown) == "function" then
    local ok, c = pcall(InCombatLockdown)
    if ok and not OS.IsSecret(c) and c then return true end
  end
  return false
end

function OS.PlayerClassAndLevel()
  local cls, lvl = "", 0
  if type(UnitClass) == "function" then
    local ok, _, cfile = pcall(UnitClass, "player")
    if ok and not OS.IsSecret(cfile) and type(cfile) == "string" then cls = cfile:upper() end
  end
  if type(UnitLevel) == "function" then
    local ok, l = pcall(UnitLevel, "player")
    if ok and not OS.IsSecret(l) and type(l) == "number" and l == l then lvl = math.max(0, math.floor(l)) end
  end
  return cls, lvl
end

function OS.IsQuickRideEligible()
  local cls, lvl = OS.PlayerClassAndLevel()
  return cls == "WARLOCK" and lvl >= 20
end

local cachedRestrictEnum = nil
local cachedRestrictList = nil

local function GetRestrictionList(enumTbl)
  if cachedRestrictList ~= nil and cachedRestrictEnum == enumTbl then
    return cachedRestrictList
  end
  local list = {}
  local checked = {}
  for i = 1, #RESTRICTION_ORDERED do
    local item = RESTRICTION_ORDERED[i]
    local rawCode = enumTbl and enumTbl[item.key] or nil
    local code = OS.OptNum(rawCode) or item.code
    checked[code] = true
    list[#list + 1] = { code = code, reason = item.reason }
  end
  if enumTbl then
    for name, rawCode in pairs(enumTbl) do
      local code = OS.OptNum(rawCode)
      if code ~= nil and not checked[code] then
        checked[code] = true
        list[#list + 1] = { code = code, reason = RESTRICTION_REASONS[code] or tostring(name):lower() }
      end
    end
  end
  cachedRestrictEnum = enumTbl
  cachedRestrictList = list
  return list
end

function OS.IsRestricted()
  if OS.InCombat() then return true, "combat" end
  if type(C_RestrictedActions) == "table" and type(C_RestrictedActions.IsAddOnRestrictionActive) == "function" then
    local enumTbl = (type(Enum) == "table" and not OS.IsSecret(Enum)
      and type(Enum.AddOnRestrictionType) == "table" and not OS.IsSecret(Enum.AddOnRestrictionType))
      and Enum.AddOnRestrictionType or nil
    local list = GetRestrictionList(enumTbl)
    for i = 1, #list do
      local item = list[i]
      local ok, active = pcall(C_RestrictedActions.IsAddOnRestrictionActive, item.code)
      if ok and not OS.IsSecret(active) and active then
        return true, item.reason
      end
    end
  end
  return false, nil
end

function OS.PlayerName()
  if type(UnitName) == "function" then
    local ok, name = pcall(UnitName, "player")
    if ok then return OS.CleanName(name) end
  end
  return "Unknown"
end

function OS.PlayerFaction()
  if type(UnitFactionGroup) == "function" then
    local ok, g = pcall(UnitFactionGroup, "player")
    if ok and not OS.IsSecret(g) then
      if g == "Horde" or g == "H" then return "H"
      elseif g == "Alliance" or g == "A" then return "A" end
    end
  end
  return "H"
end

function OS.PlayerRealm()
  if type(GetRealmName) == "function" then
    local ok, r = pcall(GetRealmName)
    if ok and not OS.IsSecret(r) and type(r) == "string" and r ~= "" then
      return OS.Sanitize(r, 32)
    end
  end
  return "Unknown"
end

function OS.ServerId()
  if type(UnitGUID) == "function" then
    local ok, raw = pcall(UnitGUID, "player")
    if ok and not OS.IsSecret(raw) then
      local guid = OS.Plain(raw, nil)
      if type(guid) == "string" then
        local sid = guid:match("^Player%-(%d+)%-")
        local id = sid and tonumber(sid) or nil
        if id and id > 0 and id < 10000000 then return id end
      end
    end
  end
  return nil
end

function OS.PlayerIsDead()
  if type(UnitIsDeadOrGhost) == "function" then
    local ok, v = pcall(UnitIsDeadOrGhost, "player")
    if ok and not OS.IsSecret(v) and v then return true end
  end
  return false
end

function OS.PlayerInInstance()
  if type(IsInInstance) == "function" then
    local ok, v, t = pcall(IsInInstance)
    if ok and not OS.IsSecret(v) and v then return true, OS.Str(t, "instance") end
  end
  return false, nil
end

function OS.PlayerOnTaxi()
  if type(UnitOnTaxi) == "function" then
    local ok, v = pcall(UnitOnTaxi, "player")
    if ok and not OS.IsSecret(v) and v then return true end
  end
  return false
end

function OS.PlayerIsAFK()
  if type(UnitIsAFK) == "function" then
    local ok, v = pcall(UnitIsAFK, "player")
    if ok and not OS.IsSecret(v) and v then return true end
  end
  return false
end

function OS.ShardCount()
  if type(GetItemCount) == "function" then
    local ok, n = pcall(GetItemCount, OS.SOUL_SHARD_ID)
    if ok and not OS.IsSecret(n) then return OS.Num(n, 0) end
  end
  if type(C_Item) == "table" and type(C_Item.GetItemCount) == "function" then
    local ok, n = pcall(C_Item.GetItemCount, OS.SOUL_SHARD_ID)
    if ok and not OS.IsSecret(n) then return OS.Num(n, 0) end
  end
  return 0
end

local ALERT_SOUNDS = {
  request = { kit = "TELL_MESSAGE", fallback = 3081 },
  invite  = { kit = "IG_PLAYER_INVITE", fallback = 880 },
  summon  = { kit = "READY_CHECK", fallback = 8960 },
  arrived = { kit = "IG_QUEST_LIST_COMPLETE", fallback = 878 },
  cancel  = { kit = "IG_QUEST_LIST_CLOSE", fallback = 876 },
}

function OS.PlayAlert(kind)
  if not (OS.db and OS.db.driver and OS.db.driver.sounds) then return false end
  local e = ALERT_SOUNDS[OS.Str(kind, ""):lower()] or ALERT_SOUNDS.request
  local id = (type(SOUNDKIT) == "table" and type(SOUNDKIT[e.kit]) == "number") and SOUNDKIT[e.kit] or e.fallback
  if type(PlaySound) == "function" then pcall(PlaySound, id, "Master") end
  if type(FlashClientIcon) == "function" then pcall(FlashClientIcon) end
  return true
end

function OS.RegisterPrefix(prefix)
  if type(C_ChatInfo) == "table" and type(C_ChatInfo.RegisterAddonMessagePrefix) == "function" then
    pcall(C_ChatInfo.RegisterAddonMessagePrefix, prefix)
    return true
  elseif type(RegisterAddonMessagePrefix) == "function" then
    pcall(RegisterAddonMessagePrefix, prefix)
    return true
  end
  return false
end

local function IsThrottleResult(res)
  if type(res) ~= "number" then return false end
  local e = type(Enum) == "table" and Enum.SendAddonMessageResult or nil
  if type(e) == "table" and ((e.AddonMessageThrottle ~= nil and res == e.AddonMessageThrottle)
    or (e.ChannelThrottle ~= nil and res == e.ChannelThrottle)) then
    return true
  end
  return res == 3 or res == 8
end

local function EvalSendResult(ok, res)
  if not ok then return false, "error" end
  if OS.IsSecret(res) then return false, "secret" end
  local e = type(Enum) == "table" and Enum.SendAddonMessageResult or nil
  local okCode = (type(e) == "table" and type(e.Success) == "number") and e.Success or 0
  if res == nil or res == true or res == okCode then return true, nil end
  if IsThrottleResult(res) then return false, "throttle" end
  return false, res == false and "failed" or tostring(res)
end

function OS.IsTestMode()
  return (OS.db and OS.db.ui and OS.db.ui.testMode == true) and true or false
end

function OS.SendAddonMsg(prefix, msg, chatType, target)
  local payload = OS.Str(msg, "")
  if #payload == 0 or #payload > 255 then return false, "length" end
  if OS.IsTestMode() then return true, "test_mode" end
  if OS.IsRestricted() then return false, "restricted" end
  if type(C_ChatInfo) == "table" and type(C_ChatInfo.SendAddonMessage) == "function" then
    return EvalSendResult(pcall(C_ChatInfo.SendAddonMessage, prefix, payload, chatType, target))
  elseif type(SendAddonMessage) == "function" then
    return EvalSendResult(pcall(SendAddonMessage, prefix, payload, chatType, target))
  end
  return false, "unavailable"
end

function OS.GetChannelIdByName(channelName)
  if type(GetChannelName) == "function" then
    local ok, id, name = pcall(GetChannelName, channelName)
    if ok and not OS.IsSecret(id) and type(id) == "number" and id > 0 then
      return id, OS.Str(name, channelName)
    end
  end
  return 0, nil
end

local function ChannelBaseName(rawName)
  local s = OS.Str(rawName, ""):gsub("^%d+%.%s*", "")
  local base = s:match("^(.-)%s*%-%s*") or s
  return (base:match("^%s*(.-)%s*$") or ""):lower()
end

local function BaseMatchesNeedle(base, needle)
  if base == needle then return true end
  if needle == "services" and base == "trade (services)" then return true end
  return false
end

function OS.GetChannelIdBySubstr(substr)
  local needle = (OS.Str(substr, ""):match("^%s*(.-)%s*$") or ""):lower()
  if needle == "" then return 0, nil end
  if type(GetChannelName) == "function" then
    for i = 1, 20 do
      local ok, id, name = pcall(GetChannelName, i)
      if ok and not OS.IsSecret(id) and not OS.IsSecret(name)
        and type(id) == "number" and id > 0 and type(name) == "string" and BaseMatchesNeedle(ChannelBaseName(name), needle) then
        return id, name
      end
    end
    local ok, id, name = pcall(GetChannelName, substr)
    if ok and not OS.IsSecret(id) and not OS.IsSecret(name) and type(id) == "number" and id > 0 then
      local nm = OS.Str(name, substr)
      if BaseMatchesNeedle(ChannelBaseName(nm), needle) then return id, nm end
    end
  end
  if type(GetChannelList) == "function" then
    local ok, list = pcall(function() return { GetChannelList() } end)
    if ok and type(list) == "table" then
      local step = (#list >= 3 and type(list[3]) == "boolean") and 3 or 2
      for i = 1, #list, step do
        local id, name, disabled = list[i], list[i + 1], (step == 3 and list[i + 2] or false)
        if not disabled and not OS.IsSecret(id) and not OS.IsSecret(name)
          and type(id) == "number" and id > 0 and type(name) == "string" and BaseMatchesNeedle(ChannelBaseName(name), needle) then
          return id, name
        end
      end
    end
  end
  return 0, nil
end

function OS.JoinChan(channelName)
  if OS.IsTestMode() then return 99 end
  local id = OS.GetChannelIdByName(channelName)
  if id > 0 then return id end
  if type(JoinTemporaryChannel) == "function" then
    pcall(JoinTemporaryChannel, channelName)
  elseif type(JoinChannelByName) == "function" then
    pcall(JoinChannelByName, channelName)
  end
  return OS.GetChannelIdByName(channelName)
end

function OS.LeaveChan(channelName)
  if OS.IsTestMode() then return true end
  local name = OS.Str(channelName, "")
  if name == "" or type(LeaveChannelByName) ~= "function" then return false end
  local ok = pcall(LeaveChannelByName, name)
  return ok and true or false
end

local busListeners = {}

function OS.On(eventName, fn)
  if type(fn) ~= "function" then return end
  local list = busListeners[eventName]
  if not list then list = {}; busListeners[eventName] = list end
  list[#list + 1] = fn
end

function OS.Emit(eventName, ...)
  local list = busListeners[eventName]
  if not list then return end
  for i = 1, #list do pcall(list[i], ...) end
end

local function DeepCopyDefaults(dst, src)
  for k, v in pairs(src) do
    if type(v) == "table" then
      if type(dst[k]) ~= "table" then dst[k] = {} end
      DeepCopyDefaults(dst[k], v)
    elseif dst[k] == nil then
      dst[k] = v
    end
  end
end

OS.DEFAULTS = {
  version = OS.VERSION,
  schemaVersion = 2,
  blocklist = {},
  adapters = { native = true, wuber = true, chat = true, demondash = false, oddjobs = false, muber = false },
  driver = {
    dest = "Orgrimmar",
    price = 100000,
    seats = 3,
    seatsMode = "auto",
    ruleset = "EU-PvE",
    minShards = 1,
    note = "",
    autoPause = true,
    holdInCombat = false,
    adText = "WTS Summon to {dest} - {price} (OpenSummons)",
    adCooldown = 900,
    partyCallout = true,
    partyText = "Summoning {rider} to {dest} - click the portal!",
    sounds = true,
    crew = {},
    autoInvite = true,
    acceptQuickRides = false,
    whisperKeyword = "summon",
    whisperBack = false,
    thanksText = "Thanks for riding with OpenSummons! Safe travels.",
    autoKickAfterThanks = true,
  },
  rider = {
    favs = {},
    letDown = {},
    watched = {},
    activeByChar = {},
    autoLeaveOnCancel = false,
    autoAcceptInvite = true,
    autoThank = true,
    thanksText = "Thanks for the summon!",
    bounty = nil,
  },
  history = {
    rides = 0,
    summons = 0,
    ratings = {},
    trips = {},
  },
  stats = {
    ignoredVigProofs = 0,
    ignoredVigFlags = 0,
    chatAdsSeen = 0,
    servicesPosts = 0,
    lastServicesPostAt = 0,
    blockedDrops = 0,
    wuberLiveChannel = {},
  },
  ui = { minimapAngle = 220, point = "CENTER", x = 0, y = 0, activeTab = "ride", showMinimap = true, showMapPins = true, testMode = false },
}

local function MigrateDB(db)
  if type(db) ~= "table" then return db end
  db._osDefaultsApplied = nil
  local ver = math.floor(OS.Num(db.schemaVersion, 1))
  if ver < 2 then
    db.version = OS.VERSION
    db.schemaVersion = 2
    if type(db.ui) == "table" and db.ui.activeTab == "fairness" then db.ui.activeTab = "ride" end
    if type(db.blocklist) ~= "table" then db.blocklist = {} end
    if type(db.rider) == "table" then
      if type(db.rider.hidden) == "table" then
        local backup = type(db.rider._hiddenBackupV1) == "table" and db.rider._hiddenBackupV1 or {}
        local nowEpoch = OS.Epoch()
        for k, v in pairs(db.rider.hidden) do
          if v then
            backup[k] = v
            local key = OS.Key(k)
            if key ~= "" and type(db.blocklist[key]) ~= "table" then
              db.blocklist[key] = { name = tostring(k), role = "driver", note = "", ts = nowEpoch, source = "migrated_hidden" }
            end
          end
        end
        db.rider._hiddenBackupV1 = backup
        db.rider.hidden = {}
      end
      if type(db.rider.letDown) == "table" then
        local nowEpoch = OS.Epoch()
        for k, v in pairs(db.rider.letDown) do
          if v == true then db.rider.letDown[k] = nowEpoch
          elseif type(v) ~= "number" then db.rider.letDown[k] = nil end
        end
      end
    end
  else
    db.version = OS.VERSION
  end
  if type(db.driver) == "table" then
    if db.driver.price ~= nil then db.driver.price = math.max(0, math.floor(OS.Num(db.driver.price, 100000))) end
    if db.driver.minShards ~= nil then db.driver.minShards = math.max(0, math.floor(OS.Num(db.driver.minShards, 1))) end
    if db.driver.adCooldown ~= nil then
      local cd = math.floor(OS.Num(db.driver.adCooldown, 900))
      db.driver.adCooldown = math.max(300, math.min(1800, cd))
    end
  end
  if type(db.blocklist) == "table" then
    for k, v in pairs(db.blocklist) do
      if type(v) ~= "table" then db.blocklist[k] = nil end
    end
  end
  return db
end

function OS.EnsureDB()
  local db = _G.OpenSummonDB
  if type(db) ~= "table" then
    db = {}
    _G.OpenSummonDB = db
  end
  if OS.db == db and db._osDefaultsApplied == true and db.schemaVersion == 2
    and type(db.driver) == "table" and type(db.rider) == "table"
    and type(db.stats) == "table" and type(db.ui) == "table"
    and type(db.blocklist) == "table" and type(db.adapters) == "table"
    and type(db.history) == "table" then
    return db
  end
  if db.schemaVersion == nil and next(db) ~= nil then
    MigrateDB(db)
  end
  DeepCopyDefaults(db, OS.DEFAULTS)
  db._osDefaultsApplied = true
  OS.db = db
  return db
end

function OS.RecordRide(entry)
  if type(entry) ~= "table" then return false end
  OS.EnsureDB()
  local h = OS.db.history
  if type(h) ~= "table" then h = { rides = 0, summons = 0, ratings = {}, trips = {} }; OS.db.history = h end
  if type(h.trips) ~= "table" then h.trips = {} end
  h.rides = math.floor(OS.Num(h.rides, 0)) + 1
  local starVal = nil
  if type(entry.stars) == "number" and not OS.IsSecret(entry.stars) then
    local sf = math.floor(entry.stars)
    if sf >= 1 and sf <= 5 then starVal = sf end
  end
  h.trips[#h.trips + 1] = {
    id = OS.Str(entry.id, ""),
    driver = OS.CleanName(entry.driver or ""),
    dest = OS.Sanitize(entry.dest or "", 40),
    price = math.max(0, math.floor(OS.Num(entry.price, 0))),
    stars = starVal,
    at = OS.Epoch(),
  }
  while #h.trips > 100 do table.remove(h.trips, 1) end
  return true
end

function OS.UpdateRideStars(reqId, stars)
  local id = OS.Str(reqId, "")
  local st = (type(stars) == "number" and not OS.IsSecret(stars)) and math.floor(stars) or 0
  if id == "" or st < 1 or st > 5 then return false end
  OS.EnsureDB()
  local trips = OS.db.history and OS.db.history.trips
  if type(trips) ~= "table" then return false end
  for i = #trips, 1, -1 do
    if trips[i].id == id then trips[i].stars = st; return true end
  end
  return false
end

function OS.RecordSummon()
  OS.EnsureDB()
  local h = OS.db.history
  if type(h) ~= "table" then h = { rides = 0, summons = 0, ratings = {}, trips = {} }; OS.db.history = h end
  h.summons = math.floor(OS.Num(h.summons, 0)) + 1
  return h.summons
end

function OS.RecordRating(driverOrRiderName, stars, role)
  local k = OS.Key(driverOrRiderName)
  local st = math.floor(OS.Num(stars, 0))
  if k == "" or st < 1 or st > 5 then return false end
  OS.EnsureDB()
  local h = OS.db.history
  if type(h) ~= "table" then h = { rides = 0, summons = 0, ratings = {}, trips = {} }; OS.db.history = h end
  if type(h.ratings) ~= "table" then h.ratings = {} end
  local bucketKey = (role == "received" and "rx:" or "") .. k
  local r = h.ratings[bucketKey]
  if type(r) ~= "table" then r = { count = 0, sum = 0, last = 0, at = 0 } end
  r.count = math.floor(OS.Num(r.count, 0)) + 1
  r.sum = math.floor(OS.Num(r.sum, 0)) + st
  r.last = st
  r.at = OS.Epoch()
  h.ratings[bucketKey] = r
  return true
end

function OS.Print(msg)
  local line = "|cff38bdf8" .. OS.DISPLAY_NAME .. "|r: " .. OS.Str(msg, "")
  if type(DEFAULT_CHAT_FRAME) == "table" and type(DEFAULT_CHAT_FRAME.AddMessage) == "function" then
    DEFAULT_CHAT_FRAME:AddMessage(line)
  elseif type(print) == "function" then
    print(line)
  end
end

local eventHandlers = {}
local frame = nil
if type(CreateFrame) == "function" then
  frame = CreateFrame("Frame", "OpenSummonEventFrame")
  frame:SetScript("OnEvent", function(_, event, ...)
    local list = eventHandlers[event]
    if not list then return end
    for i = 1, #list do pcall(list[i], event, ...) end
  end)
end

function OS.RegisterEvent(event, fn)
  if type(fn) ~= "function" then return end
  local list = eventHandlers[event]
  if not list then
    list = {}
    eventHandlers[event] = list
    if frame and type(frame.RegisterEvent) == "function" then pcall(frame.RegisterEvent, frame, event) end
  end
  list[#list + 1] = fn
end

function OS.FireWowEvent(event, ...)
  local list = eventHandlers[event]
  if not list then return end
  for i = 1, #list do pcall(list[i], event, ...) end
end

local tickers, afterQueue = {}, {}

function OS.Every(interval, fn)
  if type(fn) ~= "function" then return nil end
  local entry = { interval = interval or 5, fn = fn, last = OS.Now() }
  tickers[#tickers + 1] = entry
  if type(C_Timer) == "table" and type(C_Timer.NewTicker) == "function" then
    pcall(C_Timer.NewTicker, entry.interval, fn)
  end
  return entry
end

function OS.After(delay, fn)
  if type(fn) ~= "function" then return nil end
  local d = math.max(0, OS.Num(delay, 0))
  local entry = { due = OS.Now() + d, fn = fn, fired = false, cancelled = false }
  function entry.Cancel() entry.cancelled = true end
  local function RunOnce()
    if entry.fired or entry.cancelled then return end
    entry.fired = true
    pcall(entry.fn)
  end
  entry._run = RunOnce
  if type(C_Timer) == "table" and type(C_Timer.After) == "function" then
    local ok = pcall(C_Timer.After, d, RunOnce)
    if ok then return entry end
  end
  if #afterQueue >= 64 then
    local keep = {}
    for i = 1, #afterQueue do
      local a = afterQueue[i]
      if not a.fired and not a.cancelled then keep[#keep + 1] = a end
    end
    afterQueue = keep
  end
  afterQueue[#afterQueue + 1] = entry
  return entry
end

function OS.RunTickers()
  local now = OS.Now()
  for i = 1, #tickers do
    local t = tickers[i]
    if now - t.last >= t.interval then
      t.last = now
      pcall(t.fn)
    end
  end
  if #afterQueue > 0 then
    local dueList, keep = {}, {}
    for i = 1, #afterQueue do
      local a = afterQueue[i]
      if not a.fired and not a.cancelled then
        if now >= a.due then dueList[#dueList + 1] = a else keep[#keep + 1] = a end
      end
    end
    afterQueue = keep
    for i = 1, #dueList do dueList[i]._run() end
  end
end

-- Shared channel-only broadcast coalesce/rate-limit outbox (whispers stay sync).
local Outbox = { BURST = 4, RATE = 1, MAX_QUEUE = 40 }
OS.ChannelOutbox = Outbox
OS.Outbox = Outbox

local outboxTokens, outboxLastRefill, outboxBackoffUntil = Outbox.BURST, OS.Now(), 0
local outboxQueue, outboxByKey, outboxDrainPending = {}, {}, false

local function RefillOutbox()
  local now = OS.Now()
  if now > outboxLastRefill then
    outboxTokens = math.min(Outbox.BURST, outboxTokens + (now - outboxLastRefill) * Outbox.RATE)
    outboxLastRefill = now
  elseif now < outboxLastRefill then
    outboxLastRefill = now
  end
end

local function ScheduleOutboxDrain(delay)
  if outboxDrainPending then return end
  outboxDrainPending = true
  OS.After(math.max(0.25, OS.Num(delay, 1)), function()
    outboxDrainPending = false
    Outbox.Drain()
  end)
end

function Outbox.Drain()
  RefillOutbox()
  local now = OS.Now()
  if #outboxQueue == 0 then return 0 end
  if now < outboxBackoffUntil then
    ScheduleOutboxDrain(outboxBackoffUntil - now)
    return 0
  end
  local sent = 0
  while #outboxQueue > 0 and outboxTokens >= 1 do
    local item = outboxQueue[1]
    local ok, err = OS.SendAddonMsg(item.prefix, item.msg, item.chatType, item.target)
    if ok then
      table.remove(outboxQueue, 1)
      outboxByKey[item.key] = nil
      outboxTokens = math.max(0, outboxTokens - 1)
      sent = sent + 1
    elseif err == "throttle" then
      outboxTokens = 0
      outboxBackoffUntil = OS.Now() + 2
      ScheduleOutboxDrain(2)
      break
    elseif err == "restricted" then
      ScheduleOutboxDrain(1)
      break
    else
      table.remove(outboxQueue, 1)
      outboxByKey[item.key] = nil
    end
  end
  if #outboxQueue > 0 and outboxTokens < 1 then
    ScheduleOutboxDrain((1 - outboxTokens) / Outbox.RATE)
  end
  return sent
end

function Outbox.Enqueue(prefix, kind, msg, chatType, target)
  local payload = OS.Str(msg, "")
  if #payload == 0 or #payload > 255 then return false, "length" end
  local pfx, knd = OS.Str(prefix, ""), OS.Str(kind, "")
  -- Cancel opposite pending D/X beacon for the same prefix so Open->Close->Open ends on D.
  if knd == "D" or knd == "X" then
    local oppKey = pfx .. ":" .. (knd == "D" and "X" or "D")
    local opp = outboxByKey[oppKey]
    if opp then
      outboxByKey[oppKey] = nil
      for i = #outboxQueue, 1, -1 do
        if outboxQueue[i] == opp then table.remove(outboxQueue, i); break end
      end
    end
  end
  local ckey = pfx .. ":" .. knd
  local existing = outboxByKey[ckey]
  if existing then
    existing.msg, existing.chatType, existing.target = payload, chatType, target
    for i = 1, #outboxQueue do
      if outboxQueue[i] == existing then table.remove(outboxQueue, i); break end
    end
    outboxQueue[#outboxQueue + 1] = existing
  else
    if #outboxQueue >= Outbox.MAX_QUEUE then
      local dropped = table.remove(outboxQueue, 1)
      if dropped then outboxByKey[dropped.key] = nil end
    end
    local entry = { key = ckey, prefix = prefix, kind = kind, msg = payload, chatType = chatType, target = target }
    outboxQueue[#outboxQueue + 1] = entry
    outboxByKey[ckey] = entry
  end
  return true, Outbox.Drain()
end

function Outbox.DropShiftBeacons()
  local removed = 0
  for i = #outboxQueue, 1, -1 do
    local item = outboxQueue[i]
    if item and (item.kind == "D" or (type(item.msg) == "string" and item.msg:sub(1, 2) == "D~")) then
      table.remove(outboxQueue, i)
      if item.key then outboxByKey[item.key] = nil end
      removed = removed + 1
    end
  end
  return removed
end

function Outbox.Size() return #outboxQueue end
function Outbox.Clear() outboxQueue, outboxByKey, outboxDrainPending = {}, {}, false end
function Outbox.Reset()
  Outbox.Clear()
  outboxTokens, outboxLastRefill, outboxBackoffUntil = Outbox.BURST, OS.Now(), 0
end

OS.Every(1, function() if #outboxQueue > 0 then Outbox.Drain() end end)
OS.RegisterEvent("PLAYER_REGEN_ENABLED", function()
  if OS.Driver and type(OS.Driver.OnCombatExit) == "function" then OS.Driver.OnCombatExit() end
  if OS.AdapterHost and type(OS.AdapterHost.FlushCombatDeferred) == "function" then OS.AdapterHost.FlushCombatDeferred() end
  Outbox.Drain()
end)

-- Ephemeral defaults prior to ADDON_LOADED (never mutates _G.OpenSummonDB before MigrateDB).
OS.db = {}
DeepCopyDefaults(OS.db, OS.DEFAULTS)

OS.RegisterEvent("ADDON_LOADED", function(_, name)
  if OS.Str(name, "") == OS.NAME then
    if type(_G.OpenSummonDB) ~= "table" then _G.OpenSummonDB = {} end
    MigrateDB(_G.OpenSummonDB)
    OS.EnsureDB()
    OS.Emit("DB_READY", OS.db)
  end
end)

OS.RegisterEvent("PLAYER_LOGIN", function()
  OS.EnsureDB()
end)
