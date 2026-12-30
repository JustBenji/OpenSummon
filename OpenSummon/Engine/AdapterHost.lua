-- OpenSummon: Engine/AdapterHost.lua
-- Universal adapter registry, cross-network sighting store, TTL pruning,
-- deduplication, fair sorting, demand tracking, and outbound fan-out.

local _, OS = ...
local Host = {}
OS.AdapterHost = Host

local adapters = {}
local order = {}
local rawSightings = {} -- [adapterId][driverKey] = sighting
local demandCounts = {} -- [placeKey] = { name, key, count, anonTs, senders, bounties, maxCopper, bountyCount, last }

local STRUCTURED_TTL = 180
local WUBER_TTL = 660
local CHAT_TTL = 120
local DEMAND_TTL = 300
local MAX_DEMAND_PLACES = 60
local PING_GAP = 20
local BEACON_BASE = 60
local BEACON_JITTER = 10
local PRUNE_THROTTLE = 2

local nextBeaconAt = 0
local lastPing = -PING_GAP
local dirtyBroadcast = false
local dirtyCloseShift = nil

local lastPruneAt = -PRUNE_THROTTLE
local pruning = false
local driversVersion = 0
local driverCache = nil -- { version, faction, hour, nextLetDownExp, list }
local mergedCache = nil -- { version, faction, list }
local inSelfEmit = false

function Host.GetDriversVersion()
  return driversVersion
end

local function BumpDriversVersion()
  driversVersion = driversVersion + 1
  driverCache = nil
  mergedCache = nil
end

local function EmitDriversChanged()
  local prev = inSelfEmit
  inSelfEmit = true
  OS.Emit("DRIVERS_CHANGED")
  inSelfEmit = prev
end

local function IsTestMode()
  return type(OS.IsTestMode) == "function" and OS.IsTestMode() == true
end

local function OptNum(v)
  if type(OS.OptNum) == "function" then return OS.OptNum(v) end
  if v == nil or OS.IsSecret(v) then return nil end
  local n = tonumber(v)
  if n == nil or n ~= n or n == math.huge or n == -math.huge then return nil end
  return n
end

local function ScheduleNextBeacon(now)
  local base = now or OS.Now()
  local offset = math.random(-BEACON_JITTER, BEACON_JITTER)
  nextBeaconAt = base + BEACON_BASE + offset
  return nextBeaconAt
end

local function NormalizeSeats(v)
  local n = OptNum(v)
  if n == nil then return nil end
  return math.max(0, math.floor(n))
end

local function NextLetDownExpiry(letDown, nowEpoch)
  if type(letDown) ~= "table" then return nil end
  local soonest = nil
  for _, v in pairs(letDown) do
    local ts = type(v) == "table" and OptNum(v.ts) or OptNum(v)
    if ts and ts > 0 then
      local exp = ts + 86400
      if exp > nowEpoch and (soonest == nil or exp < soonest) then soonest = exp end
    end
  end
  return soonest
end

local function RecomputeDemandEntry(entry, now)
  local unique = 0
  if type(entry.senders) == "table" then
    for sk, ts in pairs(entry.senders) do
      if now - ts > DEMAND_TTL then entry.senders[sk] = nil else unique = unique + 1 end
    end
  end
  local maxCopper, bountyCount = 0, 0
  if type(entry.bounties) == "table" then
    for sk, b in pairs(entry.bounties) do
      if not (type(entry.senders) == "table" and entry.senders[sk]) or (now - OS.Num(b.ts, 0)) > DEMAND_TTL then
        entry.bounties[sk] = nil
      else
        bountyCount = bountyCount + 1
        local bc = math.floor(OS.Num(b.copper, 0))
        if bc > maxCopper then maxCopper = bc end
      end
    end
  end
  local anonCount = 0
  if type(entry.anonTs) == "table" and #entry.anonTs > 0 then
    local anonKept = {}
    for i = 1, #entry.anonTs do
      local ts = entry.anonTs[i]
      if now - ts <= DEMAND_TTL then anonKept[#anonKept + 1] = ts end
    end
    entry.anonTs = anonKept
    anonCount = #anonKept
  end
  entry.maxCopper, entry.bountyCount = maxCopper, bountyCount
  entry.count = unique + anonCount
  return entry.count
end

local function PruneDemand(now)
  local changed = false
  for k, entry in pairs(demandCounts) do
    if now - OS.Num(entry.last, 0) > DEMAND_TTL then
      demandCounts[k], changed = nil, true
    else
      local prev = entry.count
      local cur = RecomputeDemandEntry(entry, now)
      if cur <= 0 then demandCounts[k], changed = nil, true
      elseif cur ~= prev then changed = true end
    end
  end
  return changed
end

function Host.Register(adapter)
  if type(adapter) ~= "table" or type(adapter.id) ~= "string" or adapter.id == "" then return false end
  local id = adapter.id:lower()
  if not adapters[id] then order[#order + 1] = id end
  adapters[id] = adapter
  rawSightings[id] = rawSightings[id] or {}
  if OS.db and OS.db.adapters and OS.db.adapters[id] == nil then
    OS.db.adapters[id] = adapter.enabledDefault and true or false
  end
  if type(adapter.Init) == "function" then pcall(adapter.Init, adapter, Host) end
  BumpDriversVersion()
  return true
end

function Host.Get(id)
  if type(id) ~= "string" then return nil end
  return adapters[id:lower()]
end

function Host.List()
  local out = {}
  for i = 1, #order do out[i] = adapters[order[i]] end
  return out
end

function Host.IsEnabled(id)
  local a = Host.Get(id)
  if not a then return false end
  if OS.db and OS.db.adapters and OS.db.adapters[a.id] ~= nil then return OS.db.adapters[a.id] and true or false end
  return a.enabledDefault and true or false
end

function Host.SetEnabled(id, on)
  local a = Host.Get(id)
  if not a then return false end
  local enabled = on and true or false
  if OS.db and OS.db.adapters then OS.db.adapters[a.id] = enabled end
  if not enabled then rawSightings[a.id] = {} end
  if type(a.SetEnabled) == "function" then pcall(a.SetEnabled, a, enabled) end
  BumpDriversVersion()
  OS.Emit("NETWORKS_CHANGED")
  EmitDriversChanged()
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
    if bucket[key] ~= nil then
      bucket[key] = nil
      BumpDriversVersion()
      EmitDriversChanged()
    end
    return true
  end

  local now = OS.Now()
  local ts = math.min(OS.Num(s.ts, now), now)

  local team = nil
  local tn = OptNum(s.team)
  if tn ~= nil and tn > 0 then
    team = math.floor(tn)
  end

  local mapID = math.floor(OS.Num(s.mapID, 0))
  local x = OS.Num(s.x, 0)
  local y = OS.Num(s.y, 0)
  local price = math.max(0, math.floor(OS.Num(s.price, 0)))
  local seats = NormalizeSeats(s.seats)
  local queue = math.max(0, math.floor(OS.Num(s.queue, 0)))
  local avgSummon = math.max(0, math.floor(OS.Num(s.avgSummon, 0)))
  local note = OS.Sanitize(s.note, 64)
  local version = OS.Sanitize(s.version, 16)
  local realm = OS.Sanitize(s.realm, 32)
  local quickRide = (a.id == "native" and s.quickRide == true and OS.Str(s.driverClass, "") == "WARLOCK" and OS.Num(s.driverLevel, 0) >= 20) and true or false
  local driverLevel = (a.id == "native" and OS.Str(s.driverClass, "") == "WARLOCK") and math.floor(OS.Num(s.driverLevel, 0)) or 0
  local readOnly = (s.readOnly or a.readOnly) and true or false

  -- Pure heartbeat ts refresh: update in place and skip version bump when no other enabled adapter can change merge winner.
  local prev = bucket[key]
  if prev and prev.name == name and prev.rawName == rawName and prev.dest == destDisplay and prev.destKey == destKey
    and prev.mapID == mapID and prev.x == x and prev.y == y and prev.price == price and prev.state == state
    and prev.seats == seats and prev.queue == queue and prev.faction == faction and prev.avgSummon == avgSummon
    and prev.note == note and prev.version == version and prev.realm == realm and prev.team == team
    and prev.quickRide == quickRide and prev.driverLevel == driverLevel and prev.readOnly == readOnly then
    local prevTs, canSkipBump = OS.Num(prev.ts, 0), true
    for oid, ob in pairs(rawSightings) do
      if oid ~= a.id and ob[key] ~= nil and Host.IsEnabled(oid) then
        if prevTs <= OS.Num(ob[key].ts, 0) or ts < prevTs then canSkipBump = false; break end
      end
    end
    prev.ts = ts
    if canSkipBump then return true end
    BumpDriversVersion()
    EmitDriversChanged()
    return true
  end

  -- Only allow clean, neutral, fair fields into the sighting directory.
  bucket[key] = {
    adapterId = a.id,
    key = key,
    name = name,
    rawName = rawName,
    dest = destDisplay,
    destKey = destKey,
    mapID = mapID,
    x = x,
    y = y,
    price = price,
    state = state,
    seats = seats,
    queue = queue,
    faction = faction,
    avgSummon = avgSummon,
    note = note,
    version = version,
    realm = realm,
    team = team,
    quickRide = quickRide,
    driverLevel = driverLevel,
    readOnly = readOnly,
    ts = ts,
  }

  BumpDriversVersion()
  EmitDriversChanged()
  return true
end

function Host.RemoveDriver(adapterId, name)
  local a = Host.Get(adapterId)
  if not a then
    return
  end
  local bucket = rawSightings[a.id]
  local key = OS.Key(name)
  if bucket and key ~= "" and bucket[key] ~= nil then
    bucket[key] = nil
    BumpDriversVersion()
    EmitDriversChanged()
  end
end

function Host.ReportDemand(a1, a2, a3)
  local placeName, senderKey, copper, minsLeft, isCancel
  if type(a1) == "string" and adapters[a1:lower()] then
    local aid = a1:lower()
    if not Host.IsEnabled(aid) or type(a2) ~= "table" then
      return false
    end
    placeName = a2.place or a2.dest or a2.name
    senderKey = a2.senderKey or a2.sender or a2.who
    copper = a2.copper ~= nil and a2.copper or a2.price
    minsLeft = a2.minsLeft or a2.mins
    isCancel = (a2.cancel == true)
  else
    placeName = a1
    senderKey = a3
  end

  local display, key = OS.Places.Normalize(placeName)
  if key == "" then
    return false
  end

  local copperNum = nil
  local cn = OptNum(copper)
  if cn ~= nil and cn >= 0 then
    copperNum = math.floor(cn)
  end

  local now = OS.Now()
  local sk = senderKey and OS.Key(senderKey) or ""

  -- Handle explicit bounty cancellation (copper == 0 or cancel == true) cleanly.
  if isCancel or copperNum == 0 then
    local entry = demandCounts[key]
    if entry and sk ~= "" then
      if type(entry.senders) == "table" then
        entry.senders[sk] = nil
      end
      if type(entry.bounties) == "table" then
        entry.bounties[sk] = nil
      end
      local cnt = RecomputeDemandEntry(entry, now)
      if cnt <= 0 then
        demandCounts[key] = nil
      end
      OS.Emit("DEMAND_CHANGED")
      return true
    end
    return false
  end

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
      anonTs = {},
      senders = {},
      bounties = {},
      maxCopper = 0,
      bountyCount = 0,
      last = now,
    }
    demandCounts[key] = entry
  end

  if sk ~= "" then
    entry.senders[sk] = now
    if copperNum and copperNum > 0 then
      if type(entry.bounties) ~= "table" then entry.bounties = {} end
      entry.bounties[sk] = {
        copper = copperNum,
        ts = now,
        minsLeft = math.max(1, math.min(60, math.floor(OS.Num(minsLeft, 30)))),
      }
    end
  else
    if type(entry.anonTs) ~= "table" then entry.anonTs = {} end
    if #entry.anonTs < 64 then
      entry.anonTs[#entry.anonTs + 1] = now
    end
  end
  entry.last = now
  RecomputeDemandEntry(entry, now)
  OS.Emit("DEMAND_CHANGED")
  return true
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
  if pruning then
    return
  end
  pruning = true
  local now = OS.Now()
  lastPruneAt = now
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
    BumpDriversVersion()
  end
  pruning = false
  if removed then
    EmitDriversChanged()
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
  BumpDriversVersion()
  EmitDriversChanged()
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

function Host.HasStructuredDriver(key)
  local k = OS.Key(key)
  if k == "" then return false end
  local now = OS.Now()
  for id, bucket in pairs(rawSightings) do
    local a = adapters[id]
    if a and not a.readOnly and Host.IsEnabled(id) then
      local s = bucket[k]
      if s then
        local ttl = id == "wuber" and WUBER_TTL or STRUCTURED_TTL
        if now - OS.Num(s.ts, 0) <= ttl then return true end
      end
    end
  end
  return false
end

function Host.GetDrivers(destFilter, includeHidden)
  local now = OS.Now()
  if not pruning and ((now - lastPruneAt) >= PRUNE_THROTTLE or now < lastPruneAt) then
    Host.Prune()
  end

  local wanted = OS.Str(destFilter, "")
  local incHidden = includeHidden and true or false
  local faction = OS.PlayerFaction()
  local hour = OS.CurrentHour()
  local nowEpoch = OS.Epoch()
  local isBase = (wanted == "" and not incHidden)

  if isBase and driverCache
    and driverCache.version == driversVersion
    and driverCache.faction == faction
    and driverCache.hour == hour
    and (driverCache.nextLetDownExp == nil or nowEpoch < driverCache.nextLetDownExp) then
    return driverCache.list
  end

  local merged
  if mergedCache and mergedCache.version == driversVersion and mergedCache.faction == faction then
    merged = mergedCache.list
  else
    local active = {}
    for id, bucket in pairs(rawSightings) do
      if Host.IsEnabled(id) then
        active[id] = bucket
      end
    end
    merged = OS.FairSort.Merge(active)
    mergedCache = { version = driversVersion, faction = faction, list = merged }
  end

  local _, wantedKey = "", ""
  if wanted ~= "" then
    _, wantedKey = OS.Places.Normalize(wanted)
  end

  local filtered = {}
  for i = 1, #merged do
    local d = merged[i]
    local skip = false
    if not incHidden and OS.Block and OS.Block.IsBlocked(d.key, "driver") then
      skip = true
    end
    if not skip and wanted ~= "" and not (wantedKey ~= "" and d.destKey == wantedKey) and not OS.Places.GoesTo(d.dest, wanted) then
      skip = true
    end
    if not skip then
      filtered[#filtered + 1] = d
    end
  end

  local ctx = {
    favs = (OS.db and OS.db.rider and OS.db.rider.favs) or {},
    letDown = (OS.db and OS.db.rider and OS.db.rider.letDown) or {},
    hour = hour,
    epoch = nowEpoch,
    dest = wanted,
  }
  local sorted = OS.FairSort.Sort(filtered, ctx)
  if isBase then
    driverCache = {
      version = driversVersion,
      faction = faction,
      hour = hour,
      nextLetDownExp = NextLetDownExpiry(ctx.letDown, nowEpoch),
      list = sorted,
    }
  end
  return sorted
end

-- Outbound fan-out for shift beacons and queries.
function Host.BroadcastShift(shift)
  local now = OS.Now()
  ScheduleNextBeacon(now)
  if OS.ChannelOutbox and type(OS.ChannelOutbox.DropShiftBeacons) == "function" then
    OS.ChannelOutbox.DropShiftBeacons()
  elseif OS.Outbox and type(OS.Outbox.DropShiftBeacons) == "function" then
    OS.Outbox.DropShiftBeacons()
  end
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

function Host.BroadcastBounty(place, copper, minsLeft)
  local cleanPlace = OS.Sanitize(place, 32)
  if cleanPlace == "" then
    return 0, "invalid_place"
  end
  local c = math.max(0, math.floor(OS.Num(copper, 0)))
  local mins = math.max(1, math.min(60, math.floor(OS.Num(minsLeft, 30))))
  local sent = 0
  for i = 1, #order do
    local a = adapters[order[i]]
    if a and Host.IsEnabled(a.id) and not a.readOnly and type(a.BroadcastBounty) == "function" then
      local ok, res = pcall(a.BroadcastBounty, a, cleanPlace, c, mins)
      if ok and res then
        sent = sent + 1
      end
    end
  end
  return sent
end

function Host.ConnectionHealth()
  local now, testMode = OS.Now(), IsTestMode()
  local na, wb = Host.Get("native"), Host.Get("wuber")
  local naOn, wbOn = Host.IsEnabled("native"), Host.IsEnabled("wuber")
  local defN = OS.PlayerFaction() == "A" and "OpenSummonA" or "OpenSummonH"
  local defW = OS.PlayerFaction() == "A" and "WuberRideA" or "WuberRideH"
  local nf = (na and type(na.ReachFacts) == "function") and na.ReachFacts() or { enabled = naOn, channel = defN, joined = false, lastOwnEchoAt = 0, lastOtherHeardAt = 0 }
  local wf = (wb and type(wb.ReachFacts) == "function") and wb.ReachFacts() or { enabled = wbOn, channel = defW, joined = false, locked = false, needsManualJoin = false, lastOwnEchoAt = 0, lastOtherHeardAt = 0 }
  local nChan = OS.Str(nf.channel, "") ~= "" and nf.channel or defN
  local wChan = OS.Str(wf.channel, "") ~= "" and wf.channel or defW
  local seenTotal = Host.GetSightingCount("native") + Host.GetSightingCount("wuber")
  local isDriving = OS.Driver and type(OS.Driver.IsBroadcasting) == "function" and OS.Driver.IsBroadcasting() or false

  local rows = {}
  local function AddRow(l, v, lv, fx, aid) rows[#rows + 1] = { label = l, value = v, level = lv, fix = fx, adapterId = aid } end

  -- (a) Networks enabled
  if not naOn and not wbOn then AddRow("Networks", "Both OFF", "error", { label = "Enable", kind = "enable_nets", target = "all" })
  elseif naOn and wbOn then AddRow("Networks", "OPENSUM + Wuber", "ok")
  else AddRow("Networks", naOn and "OPENSUM only" or "Wuber only", "ok") end

  -- (b) OPENSUM channel
  if not naOn then AddRow("OpenSummon ch", "Disabled", wbOn and "ok" or "error", { label = "Enable", kind = "enable_nets", target = "native" }, "native")
  elseif testMode then AddRow("OpenSummon ch", nChan .. " (test)", "ok", nil, "native")
  elseif nf.joined then AddRow("OpenSummon ch", nChan, "ok", nil, "native")
  else AddRow("OpenSummon ch", "Not on " .. nChan, "error", { label = "Join", kind = "join", target = nChan }, "native") end

  -- (c) Wuber channel
  if not wbOn then AddRow("Wuber channel", "Disabled", naOn and "ok" or "error", { label = "Enable", kind = "enable_nets", target = "wuber" }, "wuber")
  elseif testMode then AddRow("Wuber channel", wChan .. " (test)", "ok", nil, "wuber")
  elseif wf.joined and wf.locked then AddRow("Wuber channel", wChan .. " (live)", "ok", nil, "wuber")
  elseif wf.needsManualJoin then AddRow("Wuber channel", "Join " .. wChan, "error", { label = "Join", kind = "join", target = wChan }, "wuber")
  elseif wf.joined then AddRow("Wuber channel", wChan .. " (checking)", "loading", nil, "wuber")
  else AddRow("Wuber channel", "Joining " .. wChan .. "...", "loading", { label = "Join", kind = "join", target = wChan }, "wuber") end

  -- (d) Peer / driver proof
  local echoAt = math.max(naOn and OS.Num(nf.lastOwnEchoAt, 0) or 0, wbOn and OS.Num(wf.lastOwnEchoAt, 0) or 0)
  local otherAt = math.max(naOn and OS.Num(nf.lastOtherHeardAt, 0) or 0, wbOn and OS.Num(wf.lastOtherHeardAt, 0) or 0)
  local echoFresh, otherFresh = echoAt > 0 and (now - echoAt) <= 600, otherAt > 0 and (now - otherAt) <= 300
  local riderFresh = isDriving and OS.Driver and OS.Num(OS.Driver.lastRiderAskAt, 0) > 0 and (now - OS.Num(OS.Driver.lastRiderAskAt, 0)) <= 900

  if testMode then AddRow("Peers & drivers", seenTotal .. (seenTotal == 1 and " test driver" or " test drivers"), "ok")
  elseif not naOn and not wbOn then AddRow("Peers & drivers", "Networks off", "error", { label = "Enable", kind = "enable_nets", target = "all" })
  elseif (wbOn and wf.needsManualJoin) and (not naOn or not nf.joined) then AddRow("Peers & drivers", "Manual join needed", "error", { label = "Join", kind = "join", target = wChan })
  elseif seenTotal > 0 or otherFresh or riderFresh then
    local val = seenTotal > 0 and (seenTotal .. (seenTotal == 1 and " driver seen" or " drivers seen")) or (otherFresh and ("Peers " .. math.floor(now - otherAt) .. "s ago") or "Rider heard")
    AddRow("Peers & drivers", val, "ok")
  elseif echoFresh then AddRow("Peers & drivers", "Echo ok, listening...", "loading")
  else AddRow("Peers & drivers", "Waiting for peers...", "loading") end

  -- (e) Driver shift checks
  if isDriving then
    local dCfg = (OS.db and OS.db.driver) or {}
    local price = math.max(0, math.floor(OS.Num(dCfg.price, 0)))
    local seats = (OS.Driver and type(OS.Driver.ComputeSeats) == "function") and OS.Driver.ComputeSeats() or math.floor(OS.Num(dCfg.seats, 0))
    if OS.Driver.state == "paused" then
      AddRow("Driver shift", "Paused" .. (OS.Driver.pauseReason and (" (" .. OS.Driver.pauseReason .. ")") or ""), "loading", { label = "Drive", kind = "open_drive", target = "drive" })
    end
    if wbOn then
      if price < 5000 then AddRow("Wuber min price", OS.FormatMoney(price) .. " (< 50s)", "error", { label = "Set 50s", kind = "price50s", target = "5000" })
      else AddRow("Shift price", OS.FormatMoney(price) .. " (ok)", "ok") end
    end
    if seats <= 0 then AddRow("Driver seats", "0 (Group full)", "error", { label = "Drive", kind = "open_drive", target = "drive" })
    else AddRow("Driver seats", tostring(seats) .. " open", "ok") end
  end

  local level, primaryFix, summary, firstErrRow, firstLoadRow = "ok", nil, testMode and "Test Mode (sandbox)" or "Connected", nil, nil
  for i = 1, #rows do
    local r = rows[i]
    if r.level == "error" and not firstErrRow then firstErrRow = r
    elseif r.level == "loading" and not firstLoadRow then firstLoadRow = r end
    if not primaryFix and r.level == "error" and r.fix then primaryFix = r.fix end
  end
  if firstErrRow then
    level, summary = "error", firstErrRow.label .. ": " .. firstErrRow.value
  elseif firstLoadRow then
    level, summary = "loading", firstLoadRow.label .. ": " .. firstLoadRow.value
    for i = 1, #rows do if rows[i].level == "loading" and rows[i].fix then primaryFix = rows[i].fix; break end end
  end
  return { level = level, summary = summary, rows = rows, primaryFix = primaryFix }
end

function Host.RunFix(fix)
  if type(fix) ~= "table" or type(fix.kind) ~= "string" then return false, "invalid_fix" end
  local kind, target, testMode = fix.kind:lower(), OS.Str(fix.target, ""), IsTestMode()

  if kind == "join" then
    local ch = OS.Sanitize(target, 48)
    if ch == "" then return false, "invalid_target" end
    if OS.InCombat() or OS.IsRestricted() then OS.Print("Cannot join channel during combat. Type /join " .. ch .. " after combat."); return false, "combat" end
    if testMode then OS.Print("[Test Mode] Simulated /join " .. ch .. "."); return true, "test_mode" end
    local cid = OS.JoinChan(ch)
    if cid and cid > 0 then OS.Print("Joined channel " .. ch .. "."); OS.Emit("NETWORKS_CHANGED"); Host.PingAll(true); return true end
    OS.Print("Type /join " .. ch .. " in chat to join manually.")
    if type(ChatFrame_OpenChat) == "function" then pcall(ChatFrame_OpenChat, "/join " .. ch) end
    OS.Emit("NETWORKS_CHANGED")
    return false, "manual_join"
  elseif kind == "enable_nets" then
    if not testMode and (OS.InCombat() or OS.IsRestricted()) then OS.Print("Cannot enable networks during combat."); return false, "combat" end
    local tgt = target:lower()
    if tgt == "" or tgt == "all" then
      Host.SetEnabled("native", true)
      Host.SetEnabled("wuber", true)
      if testMode then OS.Print("[Test Mode] Enabled network adapters."); return true, "test_mode" end
      OS.Print("Enabled OPENSUM and Wuber Bridge networks.")
      return true
    end
    local a = Host.Get(tgt)
    if not a or a.isStub then return false, "invalid_target" end
    Host.SetEnabled(a.id, true)
    if testMode then OS.Print("[Test Mode] Enabled " .. OS.Str(a.label, a.id) .. "."); return true, "test_mode" end
    OS.Print("Enabled " .. OS.Str(a.label, a.id) .. ".")
    return true
  elseif kind == "price50s" then
    if OS.Driver and type(OS.Driver.SetPrice) == "function" then
      OS.Driver.SetPrice(5000)
      if testMode then OS.Print("[Test Mode] Set shift price to 50s (Wuber minimum)."); return true, "test_mode" end
      OS.Print("Shift price set to 50s (minimum for Wuber visibility).")
      return true
    end
    return false, "unavailable"
  elseif kind == "open_drive" then
    if OS.MainWindow and type(OS.MainWindow.ShowTab) == "function" then
      OS.MainWindow.ShowTab("drive")
      if testMode then OS.Print("[Test Mode] Opened Drive tab."); return true, "test_mode" end
      return true
    end
    if testMode then OS.Print("[Test Mode] Simulated opening Drive tab."); return true, "test_mode" end
    return false, "unavailable"
  end
  return false, "unknown_fix"
end

function Host.PingCooldownRemaining()
  local rem = PING_GAP - (OS.Now() - lastPing)
  return rem <= 0 and 0 or math.ceil(rem)
end

function Host.PingAll(force)
  local now = OS.Now()
  if not force and (now - lastPing) < PING_GAP then return 0, math.ceil(PING_GAP - (now - lastPing)) end
  local sent = 0
  for i = 1, #order do
    local a = adapters[order[i]]
    if a and Host.IsEnabled(a.id) and not a.readOnly and type(a.Ping) == "function" then
      local ok, res = pcall(a.Ping, a)
      if ok and res then sent = sent + 1 end
    end
  end
  if sent > 0 then lastPing = now end
  return sent, 0
end

local function PickSendAdapter(adapterId, sources)
  if adapterId == "whisper" or adapterId == "chat" then return nil end
  if type(sources) == "table" then
    for i = 1, #sources do
      if sources[i] == "native" then
        local na = Host.Get("native")
        if na and Host.IsEnabled("native") and not na.readOnly then return na end
      end
    end
  end
  if adapterId ~= nil then
    local a = Host.Get(adapterId)
    return (a and Host.IsEnabled(a.id) and not a.readOnly) and a or nil
  end
  if type(sources) == "table" then
    for i = 1, #sources do
      local sa = Host.Get(sources[i])
      if sa and Host.IsEnabled(sa.id) and not sa.readOnly then return sa end
    end
  end
  local fb = Host.Get("native")
  return (fb and Host.IsEnabled(fb.id) and not fb.readOnly) and fb or nil
end

local function SendAdapterCall(adapterId, method, ...)
  local a = PickSendAdapter(adapterId)
  if a and type(a[method]) == "function" then
    local ok, res, err = pcall(a[method], a, ...)
    if not ok then return false, res end
    return res and true or false, err
  end
  return false, "no_adapter"
end

function Host.SendRequest(driver, req)
  if type(driver) ~= "table" then return false, nil, "invalid_driver" end
  local a = PickSendAdapter(driver.adapterId, driver.sources)
  if not a or a.readOnly or type(a.SendRequest) ~= "function" then return false, nil, "no_adapter" end
  local ok, res, err = pcall(a.SendRequest, a, driver.rawName or driver.name, req)
  if not ok then return false, a.id, res end
  return res and true or false, a.id, err
end

function Host.SendAccept(adapterId, target, reqId, price, eta) return SendAdapterCall(adapterId, "SendAccept", target, reqId, price, eta) end
function Host.SendDecline(adapterId, target, reqId, reason) return SendAdapterCall(adapterId, "SendDecline", target, reqId, reason) end
function Host.SendCancel(adapterId, target, reqId) return SendAdapterCall(adapterId, "SendCancel", target, reqId) end
function Host.SendQueuePos(adapterId, target, reqId, pos, eta) return SendAdapterCall(adapterId, "SendQueuePos", target, reqId, pos, eta) end
function Host.SendStage(adapterId, target, reqId, stage, payee, crew) return SendAdapterCall(adapterId, "SendStage", target, reqId, stage, payee, crew) end
function Host.SendLanded(adapterId, target, reqId) return SendAdapterCall(adapterId, "SendLanded", target, reqId) end
function Host.SendSummonAccepted(adapterId, target, reqId) return SendAdapterCall(adapterId, "SendSummonAccepted", target, reqId) end
function Host.SendRating(adapterId, target, reqId, stars) return SendAdapterCall(adapterId, "SendRating", target, reqId, stars) end

function Host.OnIncomingRequest(adapterId, req)
  if type(req) ~= "table" then return end
  req.adapterId = adapterId
  OS.Emit("RIDE_REQUEST", req)
end

function Host.OnRideEvent(adapterId, evt)
  if type(evt) ~= "table" then return end
  evt.adapterId = adapterId
  OS.Emit("RIDE_EVENT", evt)
end

function Host.FlushCombatDeferred()
  if OS.IsRestricted() then return end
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
end

OS.On("BLOCKLIST_CHANGED", BumpDriversVersion)
OS.On("TESTMODE_CHANGED", BumpDriversVersion)
OS.On("DB_READY", BumpDriversVersion)
OS.On("DRIVERS_CHANGED", function() if not inSelfEmit then BumpDriversVersion() end end)

OS.Every(5, function()
  Host.Prune()
  if (dirtyCloseShift or dirtyBroadcast) and not OS.IsRestricted() then
    if not dirtyCloseShift then
      if OS.Driver and type(OS.Driver.OnCombatExit) == "function" then
        OS.Driver.OnCombatExit()
      elseif OS.Driver and type(OS.Driver.EvaluateAutoPause) == "function" then
        OS.Driver.EvaluateAutoPause()
      end
    end
    Host.FlushCombatDeferred()
  end
  if OS.Driver and OS.Driver.IsBroadcasting and OS.Driver.IsBroadcasting() then
    local now = OS.Now()
    if nextBeaconAt <= 0 then ScheduleNextBeacon(now)
    elseif now >= nextBeaconAt then Host.BroadcastShift(OS.Driver.GetShift()) end
  end
end)
