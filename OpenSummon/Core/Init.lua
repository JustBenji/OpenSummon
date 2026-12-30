local addonName, OS = ...
if type(OS) ~= "table" then OS = {} end
_G.OpenSummon = OS

local type, pcall, pairs, tostring, tonumber, next, select = type, pcall, pairs, tostring, tonumber, next, select
local floor, max, min, huge = math.floor, math.max, math.min, math.huge
local tconcat, tremove, sbyte = table.concat, table.remove, string.byte

OS.NAME = addonName or "OpenSummon"
OS.DISPLAY_NAME = "OpenSummons"
OS.VERSION = "0.3.1"
OS.PROTO = 1
OS.SOUL_SHARD_ID = 6265

local function IsSecret(v)
  if v == nil then return false end
  if type(issecretvalue) == "function" then
    local ok, res = pcall(issecretvalue, v)
    if ok and res then return true end
  end
  return false
end
OS.IsSecret = IsSecret

function OS.Plain(v, fallback)
  if IsSecret(v) then return fallback end
  return v
end

local function Str(v, fallback)
  if IsSecret(v) then return fallback or "" end
  local t = type(v)
  if t == "string" then return v end
  if t == "number" or t == "boolean" then return tostring(v) end
  return fallback or ""
end
OS.Str = Str

local function OptNum(v)
  if v == nil or IsSecret(v) then return nil end
  local n = tonumber(v)
  if n == nil or n ~= n or n == huge or n == -huge then return nil end
  return n
end
OS.OptNum = OptNum

local function Num(v, fallback)
  local n = OptNum(v)
  if n == nil then return fallback or 0 end
  return n
end
OS.Num = Num

function OS.TruncUtf8(s, maxBytes)
  local str, limit = Str(s, ""), floor(Num(maxBytes, 0))
  if limit <= 0 then return "" end
  if #str <= limit then return str end
  local cut = limit
  local nb = sbyte(str, cut + 1)
  if nb and nb >= 128 and nb <= 191 then
    while cut > 0 do
      local b = sbyte(str, cut)
      cut = cut - 1
      if not b or b < 128 or b > 191 then break end
    end
  end
  return cut <= 0 and "" or str:sub(1, cut)
end

function OS.Sanitize(v, maxLen)
  local s = Str(v, ""):gsub("[%c~|]", " "):gsub("%s+", " "):match("^%s*(.-)%s*$") or ""
  if maxLen and #s > maxLen then s = OS.TruncUtf8(s, maxLen):match("^%s*(.-)%s*$") or "" end
  return s
end

local function CleanFull(s)
  if s == "" or not s:find("[%c~|%s]") then return s end
  return s:gsub("[%c~|]", " "):gsub("%s+", " "):match("^%s*(.-)%s*$") or ""
end

function OS.FullName(name) return CleanFull(Str(name, "")) end

local cachedRealmRaw, cachedRealmSuffixes = nil, nil
local function GetRealmSuffixes()
  local own = OS.PlayerRealm()
  if not own or own == "" or own == "Unknown" then return nil end
  if own == cachedRealmRaw and cachedRealmSuffixes then return cachedRealmSuffixes end
  local low = own:lower()
  local suf = { "-" .. low }
  local ns = low:gsub("[%s']+", "")
  if ns ~= "" and ns ~= low then suf[#suf + 1] = "-" .. ns end
  local cp = low:gsub("[%s'%-]+", "")
  if cp ~= "" and cp ~= ns and cp ~= low then suf[#suf + 1] = "-" .. cp end
  cachedRealmRaw, cachedRealmSuffixes = own, suf
  return suf
end

local function StripOwnRealm(full)
  if not full:find("-", 1, true) then return full, false end
  local suf = GetRealmSuffixes()
  if not suf then return full, false end
  local low = full:lower()
  for i = 1, #suf do
    local s = suf[i]
    local sl = #s
    if #low > sl and low:sub(#low - sl + 1) == s then
      local base = full:sub(1, #full - sl):match("^%s*(.-)%s*$") or ""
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
  local s = Str(name, "")
  if s == "" or not s:find("[%c~|%s%-%u]") then return s end
  local full = CleanFull(s)
  if full == "" then return "" end
  local cleaned, stripped = StripOwnRealm(full)
  return (stripped and cleaned or full):lower()
end

function OS.Split(str, delim)
  local out, s = {}, Str(str, "")
  if s == "" then return out end
  local sep, start, idx = delim or "~", 1, 1
  while true do
    local pos = s:find(sep, start, true)
    if not pos then out[idx] = s:sub(start); break end
    out[idx], start, idx = s:sub(start, pos - 1), pos + #sep, idx + 1
  end
  return out
end

local idCounter, ID_ALPHA = 0, "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"
function OS.NewId()
  idCounter = idCounter + 1
  local seed, chars = floor((OS.Now() * 1000) % 2147483647) + idCounter * 7919, {}
  for i = 1, 6 do
    seed = (seed * 1103515245 + 12345) % 2147483647
    local pos = (seed % #ID_ALPHA) + 1
    chars[i] = ID_ALPHA:sub(pos, pos)
  end
  return tconcat(chars)
end

function OS.Now()
  if type(GetTime) == "function" then
    local ok, t = pcall(GetTime)
    if ok and not IsSecret(t) and type(t) == "number" then return t end
  end
  if type(time) == "function" then return time() end
  return 0
end

function OS.Epoch()
  if type(time) == "function" then
    local ok, t = pcall(time)
    if ok and not IsSecret(t) and type(t) == "number" then return t end
  end
  return floor(OS.Now())
end

function OS.CurrentHour() return floor(OS.Epoch() / 3600) end

function OS.FormatMoney(copper, zeroLabel)
  local c = floor(Num(copper, 0))
  if c <= 0 then return zeroLabel or "Ask" end
  local g, s, cp = floor(c / 10000), floor((c % 10000) / 100), c % 100
  if g > 0 then return s > 0 and (g .. "g " .. s .. "s") or (g .. "g") end
  if s > 0 then return cp > 0 and (s .. "s " .. cp .. "c") or (s .. "s") end
  return cp .. "c"
end

function OS.ParseMoney(text)
  local s = Str(text, ""):lower():match("^%s*(.-)%s*$") or ""
  if s == "" or s == "ask" or s == "free" or s == "0" or s:sub(1, 1) == "-" then return 0 end
  local prev
  repeat
    prev = s
    s = s:gsub("(%d),(%d%d%d)(%D)", "%1%2%3"):gsub("(%d),(%d%d%d)$", "%1%2")
  until s == prev
  s = s:gsub(",", ".")
  local total, matched = 0, false
  local function Add(pat, mult)
    local m = s:match(pat)
    if not m then return end
    local v = OptNum(m)
    if v and v > 0 then total = total + min(999999999, floor(v * mult + (mult > 1 and 0.5 or 0))) end
    matched = true
  end
  Add("(%d+%.?%d*)%s*g", 10000)
  Add("(%d+%.?%d*)%s*s", 100)
  Add("(%d+)%s*c", 1)
  if not matched then
    local plain = OptNum(s)
    if plain and plain > 0 then total = min(999999999, floor(plain * 10000 + 0.5)) end
  end
  if total ~= total or total == huge or total == -huge then return 0 end
  return max(0, min(999999999, total))
end

local TPL_KEYS = { rider = true, driver = true, dest = true, price = true }
function OS.FormatTemplate(tpl, vars, maxBytes)
  local raw = Str(tpl, ""):gsub("[%c|]", " ")
  local v = type(vars) == "table" and vars or {}
  local out = raw:gsub("{(%a+)}", function(key)
    if not TPL_KEYS[key] then return "{" .. key .. "}" end
    local val = v[key]
    if val == nil then return "" end
    if key == "price" and type(val) == "number" then return OS.FormatMoney(val) end
    return Str(val, ""):gsub("[%c|]", " "):gsub("%s+", " "):match("^%s*(.-)%s*$") or ""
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

local function SafeFlag(fn, arg)
  if type(fn) ~= "function" then return false end
  local ok, v
  if arg ~= nil then ok, v = pcall(fn, arg) else ok, v = pcall(fn) end
  return (ok and not IsSecret(v) and v) and true or false
end

function OS.InCombat() return SafeFlag(InCombatLockdown) or SafeFlag(UnitAffectingCombat, "player") end

function OS.PlayerClassAndLevel()
  local cls, lvl = "", 0
  if type(UnitClass) == "function" then
    local ok, _, cfile = pcall(UnitClass, "player")
    if ok and not IsSecret(cfile) and type(cfile) == "string" then cls = cfile:upper() end
  end
  if type(UnitLevel) == "function" then
    local ok, l = pcall(UnitLevel, "player")
    if ok and not IsSecret(l) and type(l) == "number" and l == l then lvl = max(0, floor(l)) end
  end
  return cls, lvl
end

function OS.IsQuickRideEligible()
  local cls, lvl = OS.PlayerClassAndLevel()
  return cls == "WARLOCK" and lvl >= 20
end

local cachedRestrictEnum, cachedRestrictList = nil, nil
local function GetRestrictionList(enumTbl)
  if cachedRestrictList ~= nil and cachedRestrictEnum == enumTbl then return cachedRestrictList end
  local list, checked = {}, {}
  for i = 1, #RESTRICTION_ORDERED do
    local item = RESTRICTION_ORDERED[i]
    local code = OptNum(enumTbl and enumTbl[item.key] or nil) or item.code
    checked[code] = true
    list[#list + 1] = { code = code, reason = item.reason }
  end
  if enumTbl then
    for name, rawCode in pairs(enumTbl) do
      local code = OptNum(rawCode)
      if code ~= nil and not checked[code] then
        checked[code] = true
        list[#list + 1] = { code = code, reason = RESTRICTION_REASONS[code] or tostring(name):lower() }
      end
    end
  end
  cachedRestrictEnum, cachedRestrictList = enumTbl, list
  return list
end

function OS.IsRestricted()
  if OS.InCombat() then return true, "combat" end
  if type(C_RestrictedActions) == "table" and type(C_RestrictedActions.IsAddOnRestrictionActive) == "function" then
    local enumTbl = (type(Enum) == "table" and not IsSecret(Enum)
      and type(Enum.AddOnRestrictionType) == "table" and not IsSecret(Enum.AddOnRestrictionType))
      and Enum.AddOnRestrictionType or nil
    local list = GetRestrictionList(enumTbl)
    for i = 1, #list do
      local item = list[i]
      local ok, active = pcall(C_RestrictedActions.IsAddOnRestrictionActive, item.code)
      if ok and not IsSecret(active) and active then return true, item.reason end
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
    if ok and not IsSecret(g) then
      if g == "Horde" or g == "H" then return "H"
      elseif g == "Alliance" or g == "A" then return "A" end
    end
  end
  return "H"
end

local lastRawRealm, lastCleanRealm = nil, nil
function OS.PlayerRealm()
  if type(GetRealmName) == "function" then
    local ok, r = pcall(GetRealmName)
    if ok and not IsSecret(r) and type(r) == "string" and r ~= "" then
      if r ~= lastRawRealm then lastRawRealm, lastCleanRealm = r, OS.Sanitize(r, 32) end
      return lastCleanRealm
    end
  end
  return "Unknown"
end

function OS.ServerId()
  if type(UnitGUID) == "function" then
    local ok, raw = pcall(UnitGUID, "player")
    if ok and not IsSecret(raw) then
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

function OS.PlayerIsDead() return SafeFlag(UnitIsDeadOrGhost, "player") end

function OS.PlayerInInstance()
  if type(IsInInstance) == "function" then
    local ok, v, t = pcall(IsInInstance)
    if ok and not IsSecret(v) and v then return true, Str(t, "instance") end
  end
  return false, nil
end

function OS.PlayerOnTaxi() return SafeFlag(UnitOnTaxi, "player") end
function OS.PlayerIsAFK() return SafeFlag(UnitIsAFK, "player") end

local function TryItemCount(fn)
  if type(fn) ~= "function" then return nil end
  local ok, n = pcall(fn, OS.SOUL_SHARD_ID)
  if ok and not IsSecret(n) then return Num(n, 0) end
end

function OS.ShardCount()
  return TryItemCount(GetItemCount) or (type(C_Item) == "table" and TryItemCount(C_Item.GetItemCount)) or 0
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
  local e = ALERT_SOUNDS[Str(kind, ""):lower()] or ALERT_SOUNDS.request
  local id = (type(SOUNDKIT) == "table" and type(SOUNDKIT[e.kit]) == "number") and SOUNDKIT[e.kit] or e.fallback
  if type(PlaySound) == "function" then pcall(PlaySound, id, "Master") end
  if type(FlashClientIcon) == "function" then pcall(FlashClientIcon) end
  return true
end

function OS.RegisterPrefix(prefix)
  local fn = (type(C_ChatInfo) == "table" and type(C_ChatInfo.RegisterAddonMessagePrefix) == "function" and C_ChatInfo.RegisterAddonMessagePrefix)
    or (type(RegisterAddonMessagePrefix) == "function" and RegisterAddonMessagePrefix)
  if fn then pcall(fn, prefix); return true end
  return false
end

local function IsThrottleResult(res)
  if type(res) ~= "number" then return false end
  local e = type(Enum) == "table" and Enum.SendAddonMessageResult or nil
  if type(e) == "table" and ((e.AddonMessageThrottle ~= nil and res == e.AddonMessageThrottle)
    or (e.ChannelThrottle ~= nil and res == e.ChannelThrottle)) then return true end
  return res == 3 or res == 8
end

local function EvalSendResult(ok, res)
  if not ok then return false, "error" end
  if IsSecret(res) then return false, "secret" end
  local e = type(Enum) == "table" and Enum.SendAddonMessageResult or nil
  local okCode = (type(e) == "table" and type(e.Success) == "number") and e.Success or 0
  if res == nil or res == true or res == okCode then return true, nil end
  if IsThrottleResult(res) then return false, "throttle" end
  local lockCode = (type(e) == "table" and type(e.AddOnMessageLockdown) == "number") and e.AddOnMessageLockdown or 11
  if res == lockCode then return false, "restricted" end
  return false, res == false and "failed" or tostring(res)
end

function OS.IsTestMode()
  return (OS.db and OS.db.ui and OS.db.ui.testMode == true) and true or false
end

function OS.SendAddonMsg(prefix, msg, chatType, target)
  local payload = Str(msg, "")
  if #payload == 0 or #payload > 255 then return false, "length" end
  if OS.IsTestMode() then return true, "test_mode" end
  if OS.IsRestricted() then return false, "restricted" end
  local fn = (type(C_ChatInfo) == "table" and type(C_ChatInfo.SendAddonMessage) == "function" and C_ChatInfo.SendAddonMessage)
    or (type(SendAddonMessage) == "function" and SendAddonMessage)
  if fn then return EvalSendResult(pcall(fn, prefix, payload, chatType, target)) end
  return false, "unavailable"
end

local function CheckChanDisabled(id, ok, ...)
  if not ok then return false end
  local n = select("#", ...)
  if n < 3 then return false end
  local third = select(3, ...)
  if IsSecret(third) or type(third) ~= "boolean" then return false end
  for i = 1, n - 2, 3 do
    local cid, _, dis = select(i, ...)
    if not IsSecret(cid) and cid == id then return not IsSecret(dis) and dis == true end
  end
  return false
end

local function IsChannelDisabled(id)
  if type(GetChannelList) ~= "function" then return false end
  return CheckChanDisabled(id, pcall(GetChannelList))
end

function OS.GetChannelIdByName(channelName)
  if type(GetChannelName) == "function" then
    local ok, id, name = pcall(GetChannelName, channelName)
    if ok and not IsSecret(id) and type(id) == "number" and id > 0 then
      if IsChannelDisabled(id) then return 0, nil end
      return id, Str(name, channelName)
    end
  end
  return 0, nil
end

local function ChannelBaseName(rawName)
  local s = Str(rawName, ""):gsub("^%d+%.%s*", "")
  return ((s:match("^(.-)%s*%-%s*") or s):match("^%s*(.-)%s*$") or ""):lower()
end

local SERVICES_BASES = {
  ["trade (services)"] = true, ["handel (dienste)"] = true, ["commerce (services)"] = true,
  ["comercio (servicios)"] = true, ["comércio (serviços)"] = true,
  ["торговля (услуги)"] = true, ["Торговля (Услуги)"] = true,
}

local function BaseMatchesNeedle(base, needle)
  return base == needle or (needle == "services" and SERVICES_BASES[base] == true)
end

function OS.GetChannelIdBySubstr(substr)
  local needle = (Str(substr, ""):match("^%s*(.-)%s*$") or ""):lower()
  if needle == "" then return 0, nil end
  if type(GetChannelName) == "function" then
    for i = 1, 20 do
      local ok, id, name = pcall(GetChannelName, i)
      if ok and not IsSecret(id) and not IsSecret(name)
        and type(id) == "number" and id > 0 and type(name) == "string"
        and BaseMatchesNeedle(ChannelBaseName(name), needle) and not IsChannelDisabled(id) then
        return id, name
      end
    end
    local ok, id, name = pcall(GetChannelName, substr)
    if ok and not IsSecret(id) and not IsSecret(name) and type(id) == "number" and id > 0 then
      local nm = Str(name, substr)
      if BaseMatchesNeedle(ChannelBaseName(nm), needle) and not IsChannelDisabled(id) then return id, nm end
    end
  end
  if type(GetChannelList) == "function" then
    local ok, list = pcall(function() return { GetChannelList() } end)
    if ok and type(list) == "table" then
      local step = (#list >= 3 and not IsSecret(list[3]) and type(list[3]) == "boolean") and 3 or 2
      for i = 1, #list, step do
        local id, name, disabled = list[i], list[i + 1], (step == 3 and list[i + 2])
        if not IsSecret(disabled) and not disabled and not IsSecret(id) and not IsSecret(name)
          and type(id) == "number" and id > 0 and type(name) == "string" and BaseMatchesNeedle(ChannelBaseName(name), needle) then
          return id, name
        end
      end
    end
  end
  return 0, nil
end

local function CanMutateChannel()
  if OS.IsRestricted() then return false end
  local inInst, instType = OS.PlayerInInstance()
  return not (inInst and (instType == "pvp" or instType == "arena"))
end

function OS.JoinChan(channelName)
  if OS.IsTestMode() then return 99 end
  local id = OS.GetChannelIdByName(channelName)
  if id > 0 then return id end
  if not CanMutateChannel() then return 0 end
  local fn = (type(JoinTemporaryChannel) == "function" and JoinTemporaryChannel) or (type(JoinChannelByName) == "function" and JoinChannelByName)
  if fn then pcall(fn, channelName) end
  return OS.GetChannelIdByName(channelName)
end

function OS.LeaveChan(channelName)
  if OS.IsTestMode() then return true end
  if not CanMutateChannel() then return false end
  local name = Str(channelName, "")
  if name == "" or type(LeaveChannelByName) ~= "function" then return false end
  return pcall(LeaveChannelByName, name) and true or false
end

local function SafeCall(fn, ...)
  local ok, err = pcall(fn, ...)
  if not ok then
    local errs = _G.__OS_TEST_ERRORS
    if type(errs) == "table" then errs[#errs + 1] = tostring(err) end
  end
  return ok, err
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
  for i = 1, #list do SafeCall(list[i], ...) end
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
  version = OS.VERSION, schemaVersion = 2, blocklist = {},
  adapters = { native = true, wuber = true, chat = true, demondash = false, oddjobs = false, muber = false },
  driver = {
    dest = "Orgrimmar", price = 100000, seats = 3, seatsMode = "auto",
    ruleset = (type(GetCurrentRegion) == "function" and OptNum(select(2, pcall(GetCurrentRegion))) == 1) and "US-PvE" or "EU-PvE",
    minShards = 1, note = "", autoPause = true, holdInCombat = false,
    adText = "WTS Summon to {dest} - {price} (OpenSummons)", adCooldown = 900,
    partyCallout = true, partyText = "Summoning {rider} to {dest} - click the portal!",
    sounds = true, crew = {}, autoInvite = true, acceptQuickRides = false,
    whisperKeyword = "summon", whisperBack = false,
    thanksText = "Thanks for riding with OpenSummons! Safe travels.", autoKickAfterThanks = true,
  },
  rider = {
    favs = {}, letDown = {}, freeCooldown = {}, activeByChar = {},
    autoLeaveOnCancel = false, autoAcceptInvite = true, autoThank = true,
    thanksText = "Thanks for the summon!", bounty = nil,
  },
  history = { rides = 0, summons = 0 },
  stats = {
    ignoredVigProofs = 0, ignoredVigFlags = 0, chatAdsSeen = 0,
    servicesPosts = 0, lastServicesPostAt = 0, wuberLiveChannel = {},
  },
  ui = { minimapAngle = 220, point = "CENTER", x = 0, y = 0, activeTab = "ride", showMinimap = true, showMapPins = true, testMode = false },
}

local function MigrateDB(db)
  if type(db) ~= "table" then return db end
  db._osDefaultsApplied = nil
  local ver = floor(Num(db.schemaVersion, 1))
  if ver < 2 then
    db.version, db.schemaVersion = OS.VERSION, 2
    if type(db.ui) == "table" and db.ui.activeTab == "fairness" then db.ui.activeTab = "ride" end
    if type(db.blocklist) ~= "table" then db.blocklist = {} end
    if type(db.rider) == "table" then
      if type(db.rider.hidden) == "table" then
        local backup = type(db.rider._hiddenBackupV1) == "table" and db.rider._hiddenBackupV1 or {}
        local nowE = OS.Epoch()
        for k, v in pairs(db.rider.hidden) do
          if v then
            backup[k] = v
            local key = OS.Key(k)
            if key ~= "" and type(db.blocklist[key]) ~= "table" then
              db.blocklist[key] = { name = tostring(k), role = "driver", note = "", ts = nowE }
            end
          end
        end
        db.rider._hiddenBackupV1, db.rider.hidden = backup, {}
      end
      if type(db.rider.letDown) == "table" then
        local nowE = OS.Epoch()
        for k, v in pairs(db.rider.letDown) do
          if v == true then db.rider.letDown[k] = nowE
          elseif type(v) ~= "number" then db.rider.letDown[k] = nil end
        end
      end
    end
  else
    db.version = OS.VERSION
  end
  if type(db.rider) == "table" and type(db.rider.freeCooldown) ~= "table" then db.rider.freeCooldown = {} end
  if type(db.driver) == "table" then
    if db.driver.price ~= nil then db.driver.price = max(0, floor(Num(db.driver.price, 100000))) end
    if db.driver.minShards ~= nil then db.driver.minShards = max(0, floor(Num(db.driver.minShards, 1))) end
    if db.driver.adCooldown ~= nil then db.driver.adCooldown = max(300, min(1800, floor(Num(db.driver.adCooldown, 900)))) end
  end
  if type(db.blocklist) == "table" then
    for k, v in pairs(db.blocklist) do if type(v) ~= "table" then db.blocklist[k] = nil end end
  end
  return db
end

function OS.EnsureDB()
  local db = _G.OpenSummonDB
  if type(db) ~= "table" then db = {}; _G.OpenSummonDB = db end
  if OS.db == db and db._osDefaultsApplied == true and db.schemaVersion == 2
    and type(db.driver) == "table" and type(db.rider) == "table" and type(db.rider.freeCooldown) == "table"
    and type(db.stats) == "table" and type(db.ui) == "table"
    and type(db.blocklist) == "table" and type(db.adapters) == "table" and type(db.history) == "table" then
    return db
  end
  if db.schemaVersion == nil and next(db) ~= nil then MigrateDB(db) end
  DeepCopyDefaults(db, OS.DEFAULTS)
  db._osDefaultsApplied, OS.db = true, db
  return db
end

local function IncHistory(k)
  OS.EnsureDB()
  local h = OS.db.history
  if type(h) ~= "table" then h = { rides = 0, summons = 0 }; OS.db.history = h end
  h[k] = floor(Num(h[k], 0)) + 1
  return h[k]
end
function OS.RecordRide() return IncHistory("rides") end
function OS.RecordSummon() return IncHistory("summons") end

function OS.Print(msg)
  local line = "|cff38bdf8" .. OS.DISPLAY_NAME .. "|r: " .. Str(msg, "")
  if type(DEFAULT_CHAT_FRAME) == "table" and type(DEFAULT_CHAT_FRAME.AddMessage) == "function" then
    DEFAULT_CHAT_FRAME:AddMessage(line)
  elseif type(print) == "function" then
    print(line)
  end
end

local eventHandlers, frame = {}, nil
if type(CreateFrame) == "function" then
  frame = CreateFrame("Frame", "OpenSummonEventFrame")
  frame:SetScript("OnEvent", function(_, event, ...)
    local list = eventHandlers[event]
    if not list then return end
    for i = 1, #list do SafeCall(list[i], event, ...) end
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
  for i = 1, #list do SafeCall(list[i], event, ...) end
end

local tickers, afterQueue = {}, {}
function OS.Every(interval, fn)
  if type(fn) ~= "function" then return nil end
  local entry = { interval = interval or 5, fn = fn, last = OS.Now() }
  tickers[#tickers + 1] = entry
  if type(C_Timer) == "table" and type(C_Timer.NewTicker) == "function" then
    pcall(C_Timer.NewTicker, entry.interval, function() SafeCall(fn) end)
  end
  return entry
end

function OS.After(delay, fn)
  if type(fn) ~= "function" then return nil end
  local d = max(0, Num(delay, 0))
  local entry = { due = OS.Now() + d, fn = fn, fired = false, cancelled = false }
  function entry.Cancel() entry.cancelled = true end
  local function RunOnce()
    if entry.fired or entry.cancelled then return end
    entry.fired = true
    SafeCall(entry.fn)
  end
  entry._run = RunOnce
  if type(C_Timer) == "table" and type(C_Timer.After) == "function" and pcall(C_Timer.After, d, RunOnce) then return entry end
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
    if now - t.last >= t.interval then t.last = now; SafeCall(t.fn) end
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

local Outbox = { BURST = 6, RATE = 1, MAX_QUEUE = 40 }
OS.ChannelOutbox = Outbox

local outboxTokens, outboxLastRefill, outboxBackoffUntil = Outbox.BURST, OS.Now(), 0
local outboxQueue, outboxByKey, outboxDrainPending = {}, {}, false

local function RefillOutbox()
  local now = OS.Now()
  if now > outboxLastRefill then
    outboxTokens = min(Outbox.BURST, outboxTokens + (now - outboxLastRefill) * Outbox.RATE)
  end
  outboxLastRefill = now
end

local function ScheduleOutboxDrain(delay)
  if outboxDrainPending then return end
  outboxDrainPending = true
  OS.After(max(0.25, Num(delay, 1)), function() outboxDrainPending = false; Outbox.Drain() end)
end

local function PopHead(item)
  tremove(outboxQueue, 1)
  outboxByKey[item.key] = nil
end

function Outbox.Drain()
  RefillOutbox()
  local now = OS.Now()
  if #outboxQueue == 0 then return 0 end
  if now < outboxBackoffUntil then ScheduleOutboxDrain(outboxBackoffUntil - now); return 0 end
  local sent = 0
  while #outboxQueue > 0 and outboxTokens >= 1 do
    local item = outboxQueue[1]
    local target, ok, err = item.target, false, nil
    if item.chatType == "CHANNEL" and item.channelName and not OS.IsTestMode() then
      target = OS.GetChannelIdByName(item.channelName)
      if target <= 0 then err = "left" end
    end
    if not err then ok, err = OS.SendAddonMsg(item.prefix, item.msg, item.chatType, target) end
    if ok then
      PopHead(item)
      outboxTokens, sent = max(0, outboxTokens - 1), sent + 1
    elseif err == "throttle" then
      outboxTokens, outboxBackoffUntil = 0, OS.Now() + 2
      ScheduleOutboxDrain(2); break
    elseif err == "restricted" then
      ScheduleOutboxDrain(1); break
    else
      PopHead(item)
    end
  end
  if #outboxQueue > 0 and outboxTokens < 1 then ScheduleOutboxDrain((1 - outboxTokens) / Outbox.RATE) end
  return sent
end

function Outbox.Enqueue(prefix, kind, msg, chatType, target, channelName)
  local payload = Str(msg, "")
  if #payload == 0 or #payload > 255 then return false, "length" end
  local pfx, knd = Str(prefix, ""), Str(kind, "")
  if knd == "D" or knd == "X" then
    local oppKey = pfx .. ":" .. (knd == "D" and "X" or "D")
    local opp = outboxByKey[oppKey]
    if opp then
      outboxByKey[oppKey] = nil
      for i = #outboxQueue, 1, -1 do if outboxQueue[i] == opp then tremove(outboxQueue, i); break end end
    end
  end
  local ckey = knd == "W" and (pfx .. ":W:" .. (payload:match("^W~[^~]*~([^~]*)") or ""):lower()) or (pfx .. ":" .. knd)
  local chName = (type(channelName) == "string" and channelName ~= "") and channelName or nil
  local existing = outboxByKey[ckey]
  if existing then
    existing.msg, existing.chatType, existing.target, existing.channelName = payload, chatType, target, chName
    for i = 1, #outboxQueue do if outboxQueue[i] == existing then tremove(outboxQueue, i); break end end
    outboxQueue[#outboxQueue + 1] = existing
  else
    if #outboxQueue >= Outbox.MAX_QUEUE then
      local dropped = tremove(outboxQueue, 1)
      if dropped then outboxByKey[dropped.key] = nil end
    end
    local entry = { key = ckey, prefix = prefix, kind = kind, msg = payload, chatType = chatType, target = target, channelName = chName }
    outboxQueue[#outboxQueue + 1], outboxByKey[ckey] = entry, entry
  end
  return true, Outbox.Drain()
end

function Outbox.DropShiftBeacons()
  local removed = 0
  for i = #outboxQueue, 1, -1 do
    local item = outboxQueue[i]
    if item and (item.kind == "D" or (type(item.msg) == "string" and item.msg:sub(1, 2) == "D~")) then
      tremove(outboxQueue, i)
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

local function FlushDeferredAndDrain()
  if OS.Driver and type(OS.Driver.OnCombatExit) == "function" then OS.Driver.OnCombatExit() end
  if OS.AdapterHost and type(OS.AdapterHost.FlushCombatDeferred) == "function" then OS.AdapterHost.FlushCombatDeferred() end
  Outbox.Drain()
end

OS.Every(1, function()
  local hasDef = OS.AdapterHost and type(OS.AdapterHost.HasCombatDeferred) == "function" and OS.AdapterHost.HasCombatDeferred()
  if (#outboxQueue > 0 or hasDef) and not OS.IsRestricted() then FlushDeferredAndDrain() end
end)
OS.RegisterEvent("PLAYER_REGEN_ENABLED", FlushDeferredAndDrain)

OS.db = {}
DeepCopyDefaults(OS.db, OS.DEFAULTS)

OS.RegisterEvent("ADDON_LOADED", function(_, name)
  if Str(name, "") == OS.NAME then
    if type(_G.OpenSummonDB) ~= "table" then _G.OpenSummonDB = {} end
    MigrateDB(_G.OpenSummonDB)
    OS.EnsureDB()
    OS.Emit("DB_READY", OS.db)
  end
end)

OS.RegisterEvent("PLAYER_LOGIN", function() OS.EnsureDB() end)
