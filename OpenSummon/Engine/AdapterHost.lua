-- OpenSummon: Engine/AdapterHost.lua
-- Universal adapter registry, cross-network sighting store, TTL pruning,
-- deduplication, fair sorting, demand tracking, and outbound fan-out.

local _, OS = ...
local Host = {}
OS.AdapterHost = Host

local adapters = {}
local order = {}
local rawSightings = {} -- [adapterId][driverKey] = sighting
local demandCounts = {} -- [placeKey] = { name, key, count, anonCount, senders, last, sample }

local STRUCTURED_TTL = 180
local WUBER_TTL = 660
local CHAT_TTL = 120
local DEMAND_TTL = 300
local MAX_DEMAND_PLACES = 60
local PING_GAP = 20
local BEACON_BASE = 60
local BEACON_JITTER = 10

local lastBeacon = 0
local nextBeaconAt = 0
local lastPing = -PING_GAP
local dirtyBroadcast = false
local dirtyCloseShift = nil

local function ScheduleNextBeacon(now)
  local base = now or OS.Now()
  local offset = math.random(-BEACON_JITTER, BEACON_JITTER)
  nextBeaconAt = base + BEACON_BASE + offset
  return nextBeaconAt
end

local function NormalizeSeats(v)
  if v == nil or OS.IsSecret(v) then
    return nil
  end
  local n = tonumber(v)
  if n == nil or n ~= n then
    return nil
  end
  return math.max(0, math.floor(n))
end

local function RecomputeDemandEntry(entry, now)
  local unique = 0
  if type(entry.senders) == "table" then
    for sk, ts in pairs(entry.senders) do
      if now - ts > DEMAND_TTL then
        entry.senders[sk] = nil
      else
        unique = unique + 1
      end
    end
  end
  local anonKept = {}
  if type(entry.anonTs) == "table" then
    for i = 1, #entry.anonTs do
      local ts = entry.anonTs[i]
      if now - ts <= DEMAND_TTL then anonKept[#anonKept + 1] = ts end
    end
  end
  entry.anonTs = anonKept
  entry.anonCount = #anonKept
  entry.count = unique + #anonKept
  return entry.count
end

local function PruneDemand(now)
  local changed = false
  for k, entry in pairs(demandCounts) do
    if now - OS.Num(entry.last, 0) > DEMAND_TTL then
      demandCounts[k] = nil
      changed = true
    else
      local prev = entry.count
      local cur = RecomputeDemandEntry(entry, now)
      if cur <= 0 then
        demandCounts[k] = nil
        changed = true
      elseif cur ~= prev then
        changed = true
      end
    end
  end
  return changed
end

function Host.Register(adapter)
  if type(adapter) ~= "table" or type(adapter.id) ~= "string" or adapter.id == "" then
    return false
  end
  local id = adapter.id:lower()
  if not adapters[id] then
    order[#order + 1] = id
  end
  adapters[id] = adapter
  rawSightings[id] = rawSightings[id] or {}
  if OS.db and OS.db.adapters and OS.db.adapters[id] == nil then
    OS.db.adapters[id] = adapter.enabledDefault and true or false
  end
  if type(adapter.Init) == "function" then
    pcall(adapter.Init, adapter, Host)
  end
  return true
end

function Host.Get(id)
  if type(id) ~= "string" then
    return nil
  end
  return adapters[id:lower()]
end

function Host.List()
  local out = {}
  for i = 1, #order do
    out[i] = adapters[order[i]]
  end
  return out
end

function Host.IsEnabled(id)
  local a = Host.Get(id)
  if not a then
    return false
  end
  if OS.db and OS.db.adapters and OS.db.adapters[a.id] ~= nil then
    return OS.db.adapters[a.id] and true or false
  end
  return a.enabledDefault and true or false
end

function Host.SetEnabled(id, on)
  local a = Host.Get(id)
  if not a then
    return false
  end
  local enabled = on and true or false
  if OS.db and OS.db.adapters then
    OS.db.adapters[a.id] = enabled
  end
  if not enabled then
    rawSightings[a.id] = {}
  end
  if type(a.SetEnabled) == "function" then
    pcall(a.SetEnabled, a, enabled)
  end
  OS.Emit("NETWORKS_CHANGED")
  OS.Emit("DRIVERS_CHANGED")
  return true
end

function Host.ReportDriver(adapterId, s)
  local a = Host.Get(adapterId)
  if not a or not Host.IsEnabled(a.id) or type(s) ~= "table" then
    return false
  end
  local rawName = OS.FullName(s.rawName or s.name)
  local name = OS.CleanName(rawName)
  local key = OS.Key(rawName)
  if key == "" then
    return false
  end

  -- Reject self-driver sightings.
  local selfKey = OS.Key(OS.PlayerName())
  if selfKey ~= "" and key == selfKey then
    return false
  end

  -- Strictly reject unknown or mismatched factions (never coerce to myFaction).
  local myFaction = OS.PlayerFaction()
  local faction = OS.Str(s.faction, ""):upper():sub(1, 1)
  if (faction ~= "H" and faction ~= "A") or faction ~= myFaction then
    return false
  end

  local destDisplay, destKey = OS.Places.Normalize(s.dest or "")
  if destDisplay == "" then
    return false
  end

  local state = OS.Str(s.state, "open"):lower()
  if state ~= "open" and state ~= "busy" and state ~= "paused" and state ~= "offline" then
    state = "open"
  end

  local bucket = rawSightings[a.id]
  if not bucket then
    bucket = {}
    rawSightings[a.id] = bucket
  end

  if state == "offline" then
    bucket[key] = nil
    OS.Emit("DRIVERS_CHANGED")
    return true
  end

  local now = OS.Now()
  local ts = math.min(OS.Num(s.ts, now), now)

  -- Allowlist optional neutral metadata (never leak wuberHour or status flags).
  local danger = nil
  if s.danger ~= nil and not OS.IsSecret(s.danger) then
    if type(s.danger) == "boolean" then
      danger = s.danger
    else
      local ds = OS.Sanitize(s.danger, 32)
      if ds ~= "" and ds ~= "0" then
        danger = ds
      end
    end
  end

  local guildHouse = nil
  if s.guildHouse ~= nil and not OS.IsSecret(s.guildHouse) then
    if type(s.guildHouse) == "boolean" then
      guildHouse = s.guildHouse
    else
      local gs = OS.Sanitize(s.guildHouse, 32)
      if gs ~= "" and gs ~= "0" then
        guildHouse = gs
      end
    end
  end

  local team = nil
  if s.team ~= nil and not OS.IsSecret(s.team) then
    local tn = tonumber(s.team)
    if tn ~= nil and tn == tn and tn > 0 then
      team = math.floor(tn)
    end
  end

  -- Only allow clean, neutral, fair fields into the sighting directory.
  bucket[key] = {
    adapterId = a.id,
    key = key,
    name = name,
    rawName = rawName,
    dest = destDisplay,
    destKey = destKey,
    mapID = math.floor(OS.Num(s.mapID, 0)),
    x = OS.Num(s.x, 0),
    y = OS.Num(s.y, 0),
    price = math.max(0, math.floor(OS.Num(s.price, 0))),
    state = state,
    seats = NormalizeSeats(s.seats),
    queue = math.max(0, math.floor(OS.Num(s.queue, 0))),
    faction = faction,
    avgSummon = math.max(0, math.floor(OS.Num(s.avgSummon, 0))),
    note = OS.Sanitize(s.note, 64),
    version = OS.Sanitize(s.version, 16),
    realm = OS.Sanitize(s.realm, 32),
    danger = danger,
    guildHouse = guildHouse,
    team = team,
    quickRide = (a.id == "native" and s.quickRide == true and OS.Str(s.driverClass, "") == "WARLOCK" and OS.Num(s.driverLevel, 0) >= 20) and true or false,
    driverLevel = (a.id == "native" and OS.Str(s.driverClass, "") == "WARLOCK") and math.floor(OS.Num(s.driverLevel, 0)) or 0,
    readOnly = (s.readOnly or a.readOnly) and true or false,
    ts = ts,
  }

  OS.Emit("DRIVERS_CHANGED")
  return true
end

function Host.RemoveDriver(adapterId, name)
  local a = Host.Get(adapterId)
  if not a then
    return
  end
  local bucket = rawSightings[a.id]
  local key = OS.Key(name)
  if bucket and key ~= "" then
    bucket[key] = nil
    OS.Emit("DRIVERS_CHANGED")
  end
end

function Host.ReportDemand(placeName, sample, senderKey)
  local display, key = OS.Places.Normalize(placeName)
  if key == "" then
    return
  end
  local now = OS.Now()
  local entry = demandCounts[key]
  if not entry then
    local total = 0
    for _ in pairs(demandCounts) do
      total = total + 1
    end
    if total >= MAX_DEMAND_PLACES then
      PruneDemand(now)
      total = 0
      local oldestKey = nil
      local oldestTs = nil
      for k, e in pairs(demandCounts) do
        total = total + 1
        local ets = OS.Num(e.last, 0)
        if oldestTs == nil or ets < oldestTs then
          oldestTs = ets
          oldestKey = k
        end
      end
      if total >= MAX_DEMAND_PLACES and oldestKey then
        demandCounts[oldestKey] = nil
      end
    end
    entry = {
      name = display,
      key = key,
      count = 0,
      anonCount = 0,
      anonTs = {},
      senders = {},
      last = now,
      sample = "",
    }
    demandCounts[key] = entry
  end

  local sk = senderKey and OS.Key(senderKey) or ""
  if sk ~= "" then
    entry.senders[sk] = now
  else
    if type(entry.anonTs) ~= "table" then entry.anonTs = {} end
    entry.anonTs[#entry.anonTs + 1] = now
  end
  entry.last = now
  RecomputeDemandEntry(entry, now)
  if sample then
    entry.sample = OS.Sanitize(sample, 80)
  end
  OS.Emit("DEMAND_CHANGED")
end

function Host.GetDemand()
  local now = OS.Now()
  PruneDemand(now)
  local out = {}
  for _, entry in pairs(demandCounts) do
    if entry.count > 0 and now - OS.Num(entry.last, 0) <= DEMAND_TTL then
      out[#out + 1] = entry
    end
  end
  table.sort(out, function(a, b)
    if a.count ~= b.count then
      return a.count > b.count
    end
    return a.key < b.key
  end)
  return out
end

function Host.Prune()
  local now = OS.Now()
  local removed = false
  for id, bucket in pairs(rawSightings) do
    local a = adapters[id]
    local ttl = (a and a.readOnly) and CHAT_TTL or (id == "wuber" and WUBER_TTL or STRUCTURED_TTL)
    for key, s in pairs(bucket) do
      if now - OS.Num(s.ts, 0) > ttl then
        bucket[key] = nil
        removed = true
      end
    end
  end
  local demandChanged = PruneDemand(now)
  if removed then
    OS.Emit("DRIVERS_CHANGED")
  end
  if demandChanged then
    OS.Emit("DEMAND_CHANGED")
  end
end

function Host.ClearSightings()
  for id in pairs(rawSightings) do
    rawSightings[id] = {}
  end
  demandCounts = {}
  OS.Emit("DRIVERS_CHANGED")
  OS.Emit("DEMAND_CHANGED")
end

function Host.GetSightingCount(adapterId)
  local bucket = rawSightings[adapterId]
  if not bucket then
    return 0
  end
  local n = 0
  for _ in pairs(bucket) do
    n = n + 1
  end
  return n
end

function Host.GetDrivers(destFilter, includeHidden, maxPrice)
  Host.Prune()
  local active = {}
  for id, bucket in pairs(rawSightings) do
    if Host.IsEnabled(id) then
      active[id] = bucket
    end
  end

  local merged = OS.FairSort.Merge(active)
  local filtered = {}
  local wanted = OS.Str(destFilter, "")
  local cap = math.max(0, math.floor(OS.Num(maxPrice, 0)))

  for i = 1, #merged do
    local d = merged[i]
    local skip = false
    if not includeHidden and OS.Block and OS.Block.IsBlocked(d.key, "driver") then
      skip = true
    end
    if not skip and wanted ~= "" and not OS.Places.GoesTo(d.dest, wanted) then
      skip = true
    end
    if not skip and cap > 0 and OS.Num(d.price, 0) > cap then
      skip = true
    end
    if not skip then
      filtered[#filtered + 1] = d
    end
  end

  local ctx = {
    favs = (OS.db and OS.db.rider and OS.db.rider.favs) or {},
    letDown = (OS.db and OS.db.rider and OS.db.rider.letDown) or {},
    hour = OS.CurrentHour(),
    dest = wanted,
  }
  return OS.FairSort.Sort(filtered, ctx)
end

-- Outbound fan-out for shift beacons and queries.
function Host.BroadcastShift(shift)
  local now = OS.Now()
  lastBeacon = now
  ScheduleNextBeacon(now)
  local restricted = OS.IsRestricted()
  if restricted then
    dirtyBroadcast = true
    dirtyCloseShift = nil
  end
  local sent = 0
  for i = 1, #order do
    local a = adapters[order[i]]
    if a and Host.IsEnabled(a.id) and not a.readOnly and type(a.BroadcastShift) == "function" then
      local ok, res = pcall(a.BroadcastShift, a, shift)
      if ok and res then
        sent = sent + 1
      end
    end
  end
  if not restricted then
    dirtyBroadcast = false
    dirtyCloseShift = nil
  end
  return sent
end

function Host.CloseShift(shift)
  dirtyBroadcast = false
  local restricted = OS.IsRestricted()
  if restricted then
    dirtyCloseShift = shift or {}
  else
    dirtyCloseShift = nil
  end
  for i = 1, #order do
    local a = adapters[order[i]]
    if a and Host.IsEnabled(a.id) and not a.readOnly and type(a.CloseShift) == "function" then
      pcall(a.CloseShift, a, shift)
    end
  end
end

function Host.PingCooldownRemaining()
  local rem = PING_GAP - (OS.Now() - lastPing)
  if rem <= 0 then
    return 0
  end
  return math.ceil(rem)
end

function Host.PingAll(force)
  local now = OS.Now()
  if not force and (now - lastPing) < PING_GAP then
    return 0, math.ceil(PING_GAP - (now - lastPing))
  end
  local sent = 0
  for i = 1, #order do
    local a = adapters[order[i]]
    if a and Host.IsEnabled(a.id) and not a.readOnly and type(a.Ping) == "function" then
      local ok, res = pcall(a.Ping, a)
      if ok and res then
        sent = sent + 1
      end
    end
  end
  if sent > 0 then
    lastPing = now
  end
  return sent, 0
end

-- Prefer "native" across sources even if driver.adapterId == "wuber".
local function PickSendAdapter(adapterId, sources)
  if adapterId == "whisper" or adapterId == "chat" then return nil end
  if type(sources) == "table" then
    for i = 1, #sources do
      if sources[i] == "native" then
        local na = Host.Get("native")
        if na and Host.IsEnabled("native") and not na.readOnly then
          return na
        end
      end
    end
  end
  if adapterId ~= nil then
    local a = Host.Get(adapterId)
    if a and Host.IsEnabled(a.id) and not a.readOnly then
      return a
    end
    return nil
  end
  if type(sources) == "table" then
    for i = 1, #sources do
      local sa = Host.Get(sources[i])
      if sa and Host.IsEnabled(sa.id) and not sa.readOnly then
        return sa
      end
    end
  end
  local fallback = Host.Get("native")
  if fallback and Host.IsEnabled(fallback.id) and not fallback.readOnly then
    return fallback
  end
  return nil
end

function Host.SendRequest(driver, req)
  if type(driver) ~= "table" then return false, nil, "invalid_driver" end
  local a = PickSendAdapter(driver.adapterId, driver.sources)
  if not a or a.readOnly or type(a.SendRequest) ~= "function" then
    return false, nil, "no_adapter"
  end
  local target = driver.rawName or driver.name
  local ok, res, err = pcall(a.SendRequest, a, target, req)
  if not ok then return false, a.id, res end
  return res and true or false, a.id, err
end

function Host.SendAccept(adapterId, target, reqId, price, eta)
  local a = PickSendAdapter(adapterId)
  if a and type(a.SendAccept) == "function" then
    local ok, res, err = pcall(a.SendAccept, a, target, reqId, price, eta)
    if not ok then return false, res end
    return res and true or false, err
  end
  return false, "no_adapter"
end

function Host.SendDecline(adapterId, target, reqId, reason)
  local a = PickSendAdapter(adapterId)
  if a and type(a.SendDecline) == "function" then
    local ok, res, err = pcall(a.SendDecline, a, target, reqId, reason)
    if not ok then return false, res end
    return res and true or false, err
  end
  return false, "no_adapter"
end

function Host.SendCancel(adapterId, target, reqId)
  local a = PickSendAdapter(adapterId)
  if a and type(a.SendCancel) == "function" then
    local ok, res, err = pcall(a.SendCancel, a, target, reqId)
    if not ok then return false, res end
    return res and true or false, err
  end
  return false, "no_adapter"
end

function Host.SendQueuePos(adapterId, target, reqId, pos, eta)
  local a = PickSendAdapter(adapterId)
  if a and type(a.SendQueuePos) == "function" then
    local ok, res, err = pcall(a.SendQueuePos, a, target, reqId, pos, eta)
    if not ok then return false, res end
    return res and true or false, err
  end
  return false, "no_adapter"
end

function Host.SendStage(adapterId, target, reqId, stage, payee, crew)
  local a = PickSendAdapter(adapterId)
  if a and type(a.SendStage) == "function" then
    local ok, res, err = pcall(a.SendStage, a, target, reqId, stage, payee, crew)
    if not ok then return false, res end
    return res and true or false, err
  end
  return false, "no_adapter"
end

function Host.SendLanded(adapterId, target, reqId)
  local a = PickSendAdapter(adapterId)
  if a and type(a.SendLanded) == "function" then
    local ok, res, err = pcall(a.SendLanded, a, target, reqId)
    if not ok then return false, res end
    return res and true or false, err
  end
  return false, "no_adapter"
end

function Host.SendSummonAccepted(adapterId, target, reqId)
  local a = PickSendAdapter(adapterId)
  if a and type(a.SendSummonAccepted) == "function" then
    local ok, res, err = pcall(a.SendSummonAccepted, a, target, reqId)
    if not ok then return false, res end
    return res and true or false, err
  end
  return false, "no_adapter"
end

function Host.SendRating(adapterId, target, reqId, stars)
  local a = PickSendAdapter(adapterId)
  if a and type(a.SendRating) == "function" then
    local ok, res, err = pcall(a.SendRating, a, target, reqId, stars)
    if not ok then return false, res end
    return res and true or false, err
  end
  return false, "no_adapter"
end

-- Inbound ride event routing.
function Host.OnIncomingRequest(adapterId, req)
  if type(req) ~= "table" then
    return
  end
  req.adapterId = adapterId
  OS.Emit("RIDE_REQUEST", req)
end

function Host.OnRideEvent(adapterId, evt)
  if type(evt) ~= "table" then
    return
  end
  evt.adapterId = adapterId
  OS.Emit("RIDE_EVENT", evt)
end

-- Flush any shift pause/close deferred while in combat.
OS.RegisterEvent("PLAYER_REGEN_ENABLED", function()
  if dirtyCloseShift then
    local shift = dirtyCloseShift
    dirtyCloseShift = nil
    Host.CloseShift(shift)
  elseif dirtyBroadcast then
    dirtyBroadcast = false
    if OS.Driver and OS.Driver.IsBroadcasting and OS.Driver.IsBroadcasting() then
      Host.BroadcastShift(OS.Driver.GetShift())
    end
  end
end)

-- Periodic housekeeping & jittered 60+/-10s shift beacon heartbeat.
OS.Every(5, function()
  Host.Prune()
  if OS.Driver and OS.Driver.IsBroadcasting and OS.Driver.IsBroadcasting() then
    local now = OS.Now()
    if nextBeaconAt <= 0 then
      ScheduleNextBeacon(now)
    elseif now >= nextBeaconAt then
      Host.BroadcastShift(OS.Driver.GetShift())
    end
  end
end)
