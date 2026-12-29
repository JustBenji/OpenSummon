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

local function IsTestMode()
  return type(OS.IsTestMode) == "function" and OS.IsTestMode() == true
end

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
  local anonKept = {}
  if type(entry.anonTs) == "table" then
    for i = 1, #entry.anonTs do
      local ts = entry.anonTs[i]
      if now - ts <= DEMAND_TTL then anonKept[#anonKept + 1] = ts end
    end
  end
  entry.anonTs = anonKept
  entry.anonCount = #anonKept
  entry.maxCopper = maxCopper
  entry.bountyCount = bountyCount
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

function Host.ReportDemand(a1, a2, a3, a4, a5, a6)
  local placeName, sample, senderKey, copper, minsLeft, isCancel
  if type(a1) == "string" and adapters[a1:lower()] then
    local aid = a1:lower()
    if not Host.IsEnabled(aid) then
      return false
    end
    if type(a2) == "table" then
      placeName = a2.place or a2.dest or a2.name
      sample = a2.sample
      senderKey = a2.senderKey or a2.sender or a2.who
      copper = a2.copper ~= nil and a2.copper or a2.price
      minsLeft = a2.minsLeft or a2.mins
      isCancel = (a2.cancel == true)
    elseif type(a3) == "number" then
      placeName = a2
      copper = a3
      senderKey = a4
      minsLeft = a5
      sample = a6
    else
      placeName = a2
      sample = a3
      senderKey = a4
      copper = a5
      minsLeft = a6
    end
  else
    placeName = a1
    sample = a2
    senderKey = a3
    copper = a4
    minsLeft = a5
  end

  local display, key = OS.Places.Normalize(placeName)
  if key == "" then
    return false
  end

  local copperNum = nil
  if copper ~= nil and not OS.IsSecret(copper) then
    local cn = tonumber(copper)
    if cn ~= nil and cn == cn and cn >= 0 then
      copperNum = math.floor(cn)
    end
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
      anonCount = 0,
      anonTs = {},
      senders = {},
      bounties = {},
      maxCopper = 0,
      bountyCount = 0,
      last = now,
      sample = "",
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
      if not sample or OS.Str(sample, "") == "" then
        sample = "Ride request (" .. OS.FormatMoney(copperNum) .. ")"
      end
    end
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
  local now = OS.Now()
  local testMode = IsTestMode()
  local na = Host.Get("native")
  local wb = Host.Get("wuber")
  local naOn = Host.IsEnabled("native")
  local wbOn = Host.IsEnabled("wuber")
  local defaultNativeChan = OS.PlayerFaction() == "A" and "OpenSummonA" or "OpenSummonH"
  local defaultWuberChan = OS.PlayerFaction() == "A" and "WuberRideA" or "WuberRideH"
  local nf = (na and type(na.ReachFacts) == "function") and na.ReachFacts() or { enabled = naOn, channel = defaultNativeChan, joined = false, lastOwnEchoAt = 0, lastOtherHeardAt = 0 }
  local wf = (wb and type(wb.ReachFacts) == "function") and wb.ReachFacts() or { enabled = wbOn, channel = defaultWuberChan, joined = false, locked = false, needsManualJoin = false, lastOwnEchoAt = 0, lastOtherHeardAt = 0 }
  local nChan = OS.Str(nf.channel, "") ~= "" and nf.channel or defaultNativeChan
  local wChan = OS.Str(wf.channel, "") ~= "" and wf.channel or defaultWuberChan
  local seenTotal = Host.GetSightingCount("native") + Host.GetSightingCount("wuber")
  local isDriving = OS.Driver and type(OS.Driver.IsBroadcasting) == "function" and OS.Driver.IsBroadcasting() or false

  local rows = {}

  -- (a) Networks enabled
  if not naOn and not wbOn then
    rows[#rows + 1] = {
      label = "Networks",
      value = "Both OFF",
      level = "error",
      fix = { label = "Enable", kind = "enable_nets", target = "all" },
    }
  elseif naOn and wbOn then
    rows[#rows + 1] = { label = "Networks", value = "OPENSUM + Wuber", level = "ok", fix = nil }
  else
    rows[#rows + 1] = {
      label = "Networks",
      value = naOn and "OPENSUM only" or "Wuber only",
      level = "ok",
      fix = nil,
    }
  end

  -- (b) OPENSUM channel
  if not naOn then
    rows[#rows + 1] = {
      label = "OpenSummon ch",
      value = "Disabled",
      level = wbOn and "ok" or "error",
      fix = { label = "Enable", kind = "enable_nets", target = "native" },
    }
  elseif testMode then
    rows[#rows + 1] = { label = "OpenSummon ch", value = nChan .. " (test)", level = "ok", fix = nil }
  elseif nf.joined then
    rows[#rows + 1] = { label = "OpenSummon ch", value = nChan, level = "ok", fix = nil }
  else
    rows[#rows + 1] = {
      label = "OpenSummon ch",
      value = "Not on " .. nChan,
      level = "error",
      fix = { label = "Join", kind = "join", target = nChan },
    }
  end

  -- (c) Wuber channel / walk / manual-join
  if not wbOn then
    rows[#rows + 1] = {
      label = "Wuber channel",
      value = "Disabled",
      level = naOn and "ok" or "error",
      fix = { label = "Enable", kind = "enable_nets", target = "wuber" },
    }
  elseif testMode then
    rows[#rows + 1] = { label = "Wuber channel", value = wChan .. " (test)", level = "ok", fix = nil }
  elseif wf.joined and wf.locked then
    rows[#rows + 1] = { label = "Wuber channel", value = wChan .. " (live)", level = "ok", fix = nil }
  elseif wf.needsManualJoin then
    rows[#rows + 1] = {
      label = "Wuber channel",
      value = "Join " .. wChan,
      level = "error",
      fix = { label = "Join", kind = "join", target = wChan },
    }
  elseif wf.joined then
    rows[#rows + 1] = {
      label = "Wuber channel",
      value = wChan .. " (checking)",
      level = "loading",
      fix = nil,
    }
  else
    rows[#rows + 1] = {
      label = "Wuber channel",
      value = "Joining " .. wChan .. "...",
      level = "loading",
      fix = { label = "Join", kind = "join", target = wChan },
    }
  end

  -- (d) Peer / driver proof
  local echoAt = math.max(naOn and OS.Num(nf.lastOwnEchoAt, 0) or 0, wbOn and OS.Num(wf.lastOwnEchoAt, 0) or 0)
  local otherAt = math.max(naOn and OS.Num(nf.lastOtherHeardAt, 0) or 0, wbOn and OS.Num(wf.lastOtherHeardAt, 0) or 0)
  local echoFresh = echoAt > 0 and (now - echoAt) <= 600
  local otherFresh = otherAt > 0 and (now - otherAt) <= 300
  local riderFresh = isDriving and OS.Driver and OS.Num(OS.Driver.lastRiderAskAt, 0) > 0 and (now - OS.Num(OS.Driver.lastRiderAskAt, 0)) <= 900

  if testMode then
    rows[#rows + 1] = {
      label = "Peers & drivers",
      value = seenTotal .. (seenTotal == 1 and " test driver" or " test drivers"),
      level = "ok",
      fix = nil,
    }
  elseif not naOn and not wbOn then
    rows[#rows + 1] = {
      label = "Peers & drivers",
      value = "Networks off",
      level = "error",
      fix = { label = "Enable", kind = "enable_nets", target = "all" },
    }
  elseif (wbOn and wf.needsManualJoin) and (not naOn or not nf.joined) then
    rows[#rows + 1] = {
      label = "Peers & drivers",
      value = "Manual join needed",
      level = "error",
      fix = { label = "Join", kind = "join", target = wChan },
    }
  elseif seenTotal > 0 or otherFresh or riderFresh then
    local val = seenTotal > 0 and (seenTotal .. (seenTotal == 1 and " driver seen" or " drivers seen"))
      or (otherFresh and ("Peers " .. math.floor(now - otherAt) .. "s ago") or "Rider heard")
    rows[#rows + 1] = { label = "Peers & drivers", value = val, level = "ok", fix = nil }
  elseif echoFresh then
    rows[#rows + 1] = { label = "Peers & drivers", value = "Echo ok, listening...", level = "loading", fix = nil }
  else
    rows[#rows + 1] = { label = "Peers & drivers", value = "Waiting for peers...", level = "loading", fix = nil }
  end

  -- (e) Driver shift checks when broadcasting
  if isDriving then
    local sh = (OS.Driver and type(OS.Driver.GetShift) == "function") and OS.Driver.GetShift() or {}
    local price = math.floor(OS.Num(sh.price, 0))
    local seats = (OS.Driver and type(OS.Driver.ComputeSeats) == "function") and OS.Driver.ComputeSeats() or math.floor(OS.Num(sh.seats, 0))
    if OS.Driver.state == "paused" then
      local pr = OS.Driver.pauseReason and (" (" .. OS.Driver.pauseReason .. ")") or ""
      rows[#rows + 1] = {
        label = "Driver shift",
        value = "Paused" .. pr,
        level = "loading",
        fix = { label = "Drive", kind = "open_drive", target = "drive" },
      }
    end
    if wbOn then
      if price < 5000 then
        rows[#rows + 1] = {
          label = "Wuber min price",
          value = OS.FormatMoney(price) .. " (< 50s)",
          level = "error",
          fix = { label = "Set 50s", kind = "price50s", target = "5000" },
        }
      else
        rows[#rows + 1] = { label = "Shift price", value = OS.FormatMoney(price) .. " (ok)", level = "ok", fix = nil }
      end
    end
    if seats <= 0 then
      rows[#rows + 1] = {
        label = "Driver seats",
        value = "0 (Group full)",
        level = "error",
        fix = { label = "Drive", kind = "open_drive", target = "drive" },
      }
    else
      rows[#rows + 1] = { label = "Driver seats", value = tostring(seats) .. " open", level = "ok", fix = nil }
    end
  end

  -- Summarize overall health level and primary fix
  local level = "ok"
  local primaryFix = nil
  local summary = testMode and "Test Mode (sandbox)" or "Connected"
  local firstErrRow, firstLoadRow = nil, nil
  for i = 1, #rows do
    local r = rows[i]
    if r.level == "error" and not firstErrRow then
      firstErrRow = r
    elseif r.level == "loading" and not firstLoadRow then
      firstLoadRow = r
    end
    if not primaryFix and r.level == "error" and r.fix then
      primaryFix = r.fix
    end
  end
  if firstErrRow then
    level = "error"
    summary = firstErrRow.label .. ": " .. firstErrRow.value
  elseif firstLoadRow then
    level = "loading"
    summary = firstLoadRow.label .. ": " .. firstLoadRow.value
    for i = 1, #rows do
      if rows[i].level == "loading" and rows[i].fix then
        primaryFix = rows[i].fix
        break
      end
    end
  end

  return {
    level = level,
    summary = summary,
    rows = rows,
    primaryFix = primaryFix,
  }
end

function Host.RunFix(fix)
  if type(fix) ~= "table" or type(fix.kind) ~= "string" then
    return false, "invalid_fix"
  end
  local kind = fix.kind:lower()
  local target = OS.Str(fix.target, "")
  local testMode = IsTestMode()

  if kind == "join" then
    local ch = OS.Sanitize(target, 48)
    if ch == "" then return false, "invalid_target" end
    if OS.InCombat() or OS.IsRestricted() then
      OS.Print("Cannot join channel during combat. Type /join " .. ch .. " after combat.")
      return false, "combat"
    end
    if testMode then
      OS.Print("[Test Mode] Simulated /join " .. ch .. ".")
      return true, "test_mode"
    end
    local cid = OS.JoinChan(ch)
    if cid and cid > 0 then
      OS.Print("Joined channel " .. ch .. ".")
      OS.Emit("NETWORKS_CHANGED")
      Host.PingAll(true)
      return true
    end
    OS.Print("Type /join " .. ch .. " in chat to join manually.")
    if type(ChatFrame_OpenChat) == "function" then
      pcall(ChatFrame_OpenChat, "/join " .. ch)
    end
    OS.Emit("NETWORKS_CHANGED")
    return false, "manual_join"
  elseif kind == "enable_nets" then
    if not testMode and (OS.InCombat() or OS.IsRestricted()) then
      OS.Print("Cannot enable networks during combat.")
      return false, "combat"
    end
    if target == "native" then
      Host.SetEnabled("native", true)
    elseif target == "wuber" then
      Host.SetEnabled("wuber", true)
    else
      Host.SetEnabled("native", true)
      Host.SetEnabled("wuber", true)
    end
    if testMode then
      OS.Print("[Test Mode] Enabled network adapters.")
      return true, "test_mode"
    end
    OS.Print("Enabled OPENSUM and Wuber Bridge networks.")
    return true
  elseif kind == "price50s" then
    if OS.Driver and type(OS.Driver.SetPrice) == "function" then
      OS.Driver.SetPrice(5000)
      if testMode then
        OS.Print("[Test Mode] Set shift price to 50s (Wuber minimum).")
        return true, "test_mode"
      end
      OS.Print("Shift price set to 50s (minimum for Wuber visibility).")
      return true
    end
    return false, "unavailable"
  elseif kind == "whisper" then
    local who = OS.CleanName(target)
    if who == "" then return false, "invalid_target" end
    if OS.InCombat() or OS.IsRestricted() then
      OS.Print("Cannot open whisper during combat.")
      return false, "combat"
    end
    if testMode then
      OS.Print("[Test Mode] Simulated opening whisper to " .. who .. ".")
      return true, "test_mode"
    end
    if type(ChatFrame_OpenChat) == "function" then
      local ok = pcall(ChatFrame_OpenChat, "/w " .. who .. " ")
      return ok and true or false
    end
    return false, "unavailable"
  elseif kind == "reload" then
    if OS.InCombat() or OS.IsRestricted() then
      OS.Print("Cannot reload UI during combat.")
      return false, "combat"
    end
    if testMode then
      OS.Print("[Test Mode] Simulated ReloadUI().")
      return true, "test_mode"
    end
    if type(ReloadUI) == "function" then
      local ok = pcall(ReloadUI)
      return ok and true or false
    end
    return false, "unavailable"
  elseif kind == "relog" then
    if OS.InCombat() or OS.IsRestricted() then
      OS.Print("Cannot log out during combat.")
      return false, "combat"
    end
    if testMode then
      OS.Print("[Test Mode] Simulated Logout().")
      return true, "test_mode"
    end
    if type(Logout) == "function" then
      local ok = pcall(Logout)
      return ok and true or false
    end
    return false, "unavailable"
  elseif kind == "open_drive" then
    if OS.MainWindow and type(OS.MainWindow.ShowTab) == "function" then
      OS.MainWindow.ShowTab("drive")
      if testMode then
        OS.Print("[Test Mode] Opened Drive tab.")
        return true, "test_mode"
      end
      return true
    end
    if testMode then
      OS.Print("[Test Mode] Simulated opening Drive tab.")
      return true, "test_mode"
    end
    return false, "unavailable"
  end

  return false, "unknown_fix"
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
