-- OpenSummon: Core/Init.lua
-- Namespace, WoW Forever 1.60.1 compatibility shims, secret-value guards,
-- event bus, formatting helpers, and SavedVariables defaults.

local addonName, OS = ...
if type(OS) ~= "table" then
  OS = {}
end
_G.OpenSummon = OS

OS.NAME = addonName or "OpenSummon"
OS.VERSION = "0.1.0"
OS.PROTO = 1
OS.SOUL_SHARD_ID = 6265

local unpack = unpack or table.unpack
OS.unpack = unpack

-- Secret-value guard (WoW 1.60.1 taint / secret-value safety).
function OS.IsSecret(v)
  if type(v) == "nil" then
    return false
  end
  if type(issecretvalue) == "function" then
    local ok, res = pcall(issecretvalue, v)
    if ok and res then
      return true
    end
  end
  return false
end

function OS.Plain(v, fallback)
  if OS.IsSecret(v) then
    return fallback
  end
  return v
end

function OS.Str(v, fallback)
  if OS.IsSecret(v) then
    return fallback or ""
  end
  if type(v) == "string" then
    return v
  end
  if type(v) == "number" or type(v) == "boolean" then
    return tostring(v)
  end
  return fallback or ""
end

function OS.Num(v, fallback)
  if OS.IsSecret(v) then
    return fallback or 0
  end
  local n = tonumber(v)
  if n == nil or n ~= n then
    return fallback or 0
  end
  return n
end

-- Sanitize strings for tilde-delimited wire payloads and UI display.
function OS.Sanitize(v, maxLen)
  local s = OS.Str(v, "")
  s = s:gsub("[~\r\n|]", " ")
  s = s:gsub("%s+", " ")
  s = s:match("^%s*(.-)%s*$") or ""
  if maxLen and #s > maxLen then
    s = s:sub(1, maxLen)
  end
  return s
end

-- Preserve two-word WoW Forever character names ("First Last"), strip "-Realm".
function OS.CleanName(name)
  local s = OS.Str(name, "")
  s = s:match("^%s*(.-)%s*$") or ""
  if s == "" then
    return ""
  end
  local base = s:match("^([^%-]+)")
  if base then
    s = base
  end
  s = s:gsub("%s+", " ")
  s = s:match("^%s*(.-)%s*$") or ""
  return s
end

function OS.Key(name)
  return OS.CleanName(name):lower()
end

-- Split string by literal single-character delimiter, preserving empty fields.
function OS.Split(str, delim)
  local out = {}
  local s = OS.Str(str, "")
  if s == "" then
    return out
  end
  local sep = delim or "~"
  local start = 1
  local idx = 1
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

-- Random 6-letter ASCII request ID (no Lua 5.3+ features).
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

-- Time helpers.
function OS.Now()
  if type(GetTime) == "function" then
    local ok, t = pcall(GetTime)
    if ok and not OS.IsSecret(t) and type(t) == "number" then
      return t
    end
  end
  if type(time) == "function" then
    return time()
  end
  return 0
end

function OS.Epoch()
  if type(time) == "function" then
    local ok, t = pcall(time)
    if ok and type(t) == "number" then
      return t
    end
  end
  return math.floor(OS.Now())
end

function OS.CurrentHour()
  return math.floor(OS.Epoch() / 3600)
end

-- Money formatting (copper <-> readable string).
function OS.FormatMoney(copper)
  local c = math.floor(OS.Num(copper, 0))
  if c <= 0 then
    return "Ask"
  end
  local g = math.floor(c / 10000)
  local s = math.floor((c % 10000) / 100)
  local cp = c % 100
  local parts = {}
  if g > 0 then
    parts[#parts + 1] = g .. "g"
  end
  if s > 0 then
    parts[#parts + 1] = s .. "s"
  end
  if cp > 0 and g == 0 then
    parts[#parts + 1] = cp .. "c"
  end
  if #parts == 0 then
    return "0c"
  end
  return table.concat(parts, " ")
end

function OS.ParseMoney(text)
  local s = OS.Str(text, ""):lower()
  s = s:gsub(",", ".")
  s = s:match("^%s*(.-)%s*$") or ""
  if s == "" then
    return 0
  end
  local total = 0
  local matched = false
  local g = s:match("(%d+%.?%d*)%s*g")
  if g then
    total = total + math.floor(OS.Num(g, 0) * 10000 + 0.5)
    matched = true
  end
  local sv = s:match("(%d+%.?%d*)%s*s")
  if sv then
    total = total + math.floor(OS.Num(sv, 0) * 100 + 0.5)
    matched = true
  end
  local cp = s:match("(%d+)%s*c")
  if cp then
    total = total + math.floor(OS.Num(cp, 0))
    matched = true
  end
  if not matched then
    local plain = tonumber(s)
    if plain and plain > 0 then
      -- Plain numbers in chat/input default to gold if <= 100, else copper?
      -- Keep UI unambiguous: treat <= 500 plain numbers as gold.
      if plain <= 500 then
        total = math.floor(plain * 10000 + 0.5)
      else
        total = math.floor(plain + 0.5)
      end
    end
  end
  return total
end

-- WoW 1.60.1 restriction / lockdown checks.
function OS.IsRestricted()
  if type(InCombatLockdown) == "function" then
    local ok, inCombat = pcall(InCombatLockdown)
    if ok and inCombat then
      return true, "combat"
    end
  end
  if type(C_RestrictedActions) == "table" and type(C_RestrictedActions.IsAddOnRestrictionActive) == "function" then
    for code = 0, 4 do
      local ok, active = pcall(C_RestrictedActions.IsAddOnRestrictionActive, code)
      if ok and active then
        local reasons = { [0] = "combat", [1] = "encounter", [2] = "challenge", [3] = "pvp", [4] = "map" }
        return true, reasons[code] or "restricted"
      end
    end
  end
  return false, nil
end

function OS.PlayerName()
  if type(UnitName) == "function" then
    local ok, name = pcall(UnitName, "player")
    if ok then
      return OS.CleanName(name)
    end
  end
  return "Unknown"
end

function OS.PlayerFaction()
  if type(UnitFactionGroup) == "function" then
    local ok, group = pcall(UnitFactionGroup, "player")
    if ok and not OS.IsSecret(group) then
      if group == "Horde" or group == "H" then
        return "H"
      elseif group == "Alliance" or group == "A" then
        return "A"
      end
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

function OS.PlayerClass()
  if type(UnitClass) == "function" then
    local ok, _, cls = pcall(UnitClass, "player")
    if ok and not OS.IsSecret(cls) then
      return OS.Str(cls, "")
    end
  end
  return ""
end

function OS.PlayerIsDead()
  if type(UnitIsDeadOrGhost) == "function" then
    local ok, dead = pcall(UnitIsDeadOrGhost, "player")
    if ok and dead then
      return true
    end
  end
  return false
end

function OS.ShardCount()
  if type(GetItemCount) == "function" then
    local ok, count = pcall(GetItemCount, OS.SOUL_SHARD_ID)
    if ok then
      return OS.Num(count, 0)
    end
  end
  return 0
end

-- Safe addon message wrappers (WoW 1.60.1).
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

function OS.SendAddonMsg(prefix, msg, chatType, target)
  local payload = OS.Str(msg, "")
  if #payload == 0 or #payload > 255 then
    return false, "length"
  end
  local restricted = OS.IsRestricted()
  if restricted then
    return false, "restricted"
  end
  if type(C_ChatInfo) == "table" and type(C_ChatInfo.SendAddonMessage) == "function" then
    local ok, res = pcall(C_ChatInfo.SendAddonMessage, prefix, payload, chatType, target)
    return ok and (res == nil or res == 0 or res == true), ok and res or "error"
  elseif type(SendAddonMessage) == "function" then
    local ok, res = pcall(SendAddonMessage, prefix, payload, chatType, target)
    return ok and res ~= false, ok and res or "error"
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

function OS.JoinChan(channelName)
  local id = OS.GetChannelIdByName(channelName)
  if id > 0 then
    return id
  end
  if type(JoinTemporaryChannel) == "function" then
    pcall(JoinTemporaryChannel, channelName)
  elseif type(JoinChannelByName) == "function" then
    pcall(JoinChannelByName, channelName)
  end
  return OS.GetChannelIdByName(channelName)
end

-- Internal lightweight event bus.
local busListeners = {}

function OS.On(eventName, fn)
  if type(fn) ~= "function" then
    return
  end
  local list = busListeners[eventName]
  if not list then
    list = {}
    busListeners[eventName] = list
  end
  list[#list + 1] = fn
end

function OS.Emit(eventName, ...)
  local list = busListeners[eventName]
  if not list then
    return
  end
  for i = 1, #list do
    pcall(list[i], ...)
  end
end

-- SavedVariables defaults & safe merge.
local function DeepCopyDefaults(dst, src)
  for k, v in pairs(src) do
    if type(v) == "table" then
      if type(dst[k]) ~= "table" then
        dst[k] = {}
      end
      DeepCopyDefaults(dst[k], v)
    elseif dst[k] == nil then
      dst[k] = v
    end
  end
end

OS.DEFAULTS = {
  version = OS.VERSION,
  adapters = {
    native = true,
    wuber = true,
    chat = true,
    demondash = false,
    oddjobs = false,
    muber = false,
  },
  driver = {
    dest = "Orgrimmar",
    price = 100000, -- 10g in copper
    seats = 3,
    minShards = 1,
    note = "",
    autoPause = true,
    crew = {},
  },
  rider = {
    favs = {},
    hidden = {},
    letDown = {},
    watched = {},
    maxPrice = 0,
    lastDest = "",
  },
  stats = {
    ignoredVigProofs = 0,
    ignoredVigFlags = 0,
    chatAdsSeen = 0,
    servicesPosts = 0,
  },
  ui = {
    minimapAngle = 220,
    point = "CENTER",
    x = 0,
    y = 0,
    activeTab = "ride",
  },
}

function OS.EnsureDB()
  if type(_G.OpenSummonDB) ~= "table" then
    _G.OpenSummonDB = {}
  end
  DeepCopyDefaults(_G.OpenSummonDB, OS.DEFAULTS)
  OS.db = _G.OpenSummonDB
  return OS.db
end

function OS.Print(msg)
  local line = "|cff38bdf8OpenSummon|r: " .. OS.Str(msg, "")
  if type(DEFAULT_CHAT_FRAME) == "table" and type(DEFAULT_CHAT_FRAME.AddMessage) == "function" then
    DEFAULT_CHAT_FRAME:AddMessage(line)
  elseif type(print) == "function" then
    print(line)
  end
end

-- WoW frame event dispatcher.
local eventHandlers = {}
local frame = nil
if type(CreateFrame) == "function" then
  frame = CreateFrame("Frame", "OpenSummonEventFrame")
  frame:SetScript("OnEvent", function(_, event, ...)
    local list = eventHandlers[event]
    if not list then
      return
    end
    for i = 1, #list do
      pcall(list[i], event, ...)
    end
  end)
end

function OS.RegisterEvent(event, fn)
  if type(fn) ~= "function" then
    return
  end
  local list = eventHandlers[event]
  if not list then
    list = {}
    eventHandlers[event] = list
    if frame and type(frame.RegisterEvent) == "function" then
      pcall(frame.RegisterEvent, frame, event)
    end
  end
  list[#list + 1] = fn
end

function OS.FireWowEvent(event, ...)
  local list = eventHandlers[event]
  if not list then
    return
  end
  for i = 1, #list do
    pcall(list[i], event, ...)
  end
end

-- Periodic timer (uses C_Timer.NewTicker when present; manual tick helper for tests).
local tickers = {}
function OS.Every(interval, fn)
  if type(fn) ~= "function" then
    return nil
  end
  local entry = { interval = interval or 5, fn = fn, last = OS.Now() }
  tickers[#tickers + 1] = entry
  if type(C_Timer) == "table" and type(C_Timer.NewTicker) == "function" then
    pcall(C_Timer.NewTicker, entry.interval, fn)
  end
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
end

-- Bootstrap on ADDON_LOADED / PLAYER_LOGIN.
OS.EnsureDB()

OS.RegisterEvent("ADDON_LOADED", function(_, name)
  if OS.Str(name, "") == OS.NAME then
    OS.EnsureDB()
    OS.Emit("DB_READY", OS.db)
  end
end)

OS.RegisterEvent("PLAYER_LOGIN", function()
  OS.EnsureDB()
  OS.Emit("LOGIN")
end)
