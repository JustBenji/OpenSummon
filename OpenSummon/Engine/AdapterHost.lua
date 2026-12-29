-- OpenSummon: Engine/AdapterHost.lua
-- Universal adapter registry, cross-network sighting store, TTL pruning,
-- deduplication, fair sorting, and outbound fan-out.

local _, OS = ...
local Host = {}
OS.AdapterHost = Host

local adapters = {}
local order = {}
local rawSightings = {} -- [adapterId][driverKey] = sighting
local demandCounts = {} -- [placeKey] = { count = n, last = ts, sample = text }

local STRUCTURED_TTL = 180
local CHAT_TTL = 120
local BEACON_INTERVAL = 45
local lastBeacon = 0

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
  local name = OS.CleanName(s.name)
  local key = OS.Key(name)
  if key == "" then
    return false
  end
  local myFaction = OS.PlayerFaction()
  local faction = OS.Str(s.faction, myFaction):upper():sub(1, 1)
  if faction ~= "" and faction ~= "H" and faction ~= "A" then
    faction = myFaction
  end
  if faction ~= "" and faction ~= myFaction then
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

  -- Only allow clean, neutral, fair fields into the sighting directory.
  bucket[key] = {
    adapterId = a.id,
    key = key,
    name = name,
    dest = destDisplay,
    destKey = destKey,
    mapID = math.floor(OS.Num(s.mapID, 0)),
    x = OS.Num(s.x, 0),
    y = OS.Num(s.y, 0),
    price = math.max(0, math.floor(OS.Num(s.price, 0))),
    state = state,
    seats = math.max(0, math.floor(OS.Num(s.seats, 0))),
    queue = math.max(0, math.floor(OS.Num(s.queue, 0))),
    faction = faction,
    avgSummon = math.max(0, math.floor(OS.Num(s.avgSummon, 0))),
    note = OS.Sanitize(s.note, 64),
    version = OS.Sanitize(s.version, 16),
    realm = OS.Sanitize(s.realm, 32),
    readOnly = (s.readOnly or a.readOnly) and true or false,
    ts = OS.Num(s.ts, OS.Now()),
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

function Host.ReportDemand(placeName, sample)
  local display, key = OS.Places.Normalize(placeName)
  if key == "" then
    return
  end
  local now = OS.Now()
  local entry = demandCounts[key]
  if not entry then
    entry = { name = display, key = key, count = 0, last = now, sample = "" }
    demandCounts[key] = entry
  end
  entry.count = entry.count + 1
  entry.last = now
  if sample then
    entry.sample = OS.Sanitize(sample, 80)
  end
  OS.Emit("DEMAND_CHANGED")
end

function Host.GetDemand()
  local now = OS.Now()
  local out = {}
  for k, entry in pairs(demandCounts) do
    if now - entry.last <= 300 then
      out[#out + 1] = entry
    else
      demandCounts[k] = nil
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
    local ttl = (a and a.readOnly) and CHAT_TTL or STRUCTURED_TTL
    for key, s in pairs(bucket) do
      if now - OS.Num(s.ts, 0) > ttl then
        bucket[key] = nil
        removed = true
      end
    end
  end
  if removed then
    OS.Emit("DRIVERS_CHANGED")
  end
end

function Host.ClearSightings()
  for id in pairs(rawSightings) do
    rawSightings[id] = {}
  end
  demandCounts = {}
  OS.Emit("DRIVERS_CHANGED")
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

function Host.GetDrivers(destFilter, includeHidden)
  Host.Prune()
  local active = {}
  for id, bucket in pairs(rawSightings) do
    if Host.IsEnabled(id) then
      active[id] = bucket
    end
  end

  local merged = OS.FairSort.Merge(active)
  local hidden = (OS.db and OS.db.rider and OS.db.rider.hidden) or {}
  local filtered = {}
  local wanted = OS.Str(destFilter, "")

  for i = 1, #merged do
    local d = merged[i]
    local skip = false
    if not includeHidden and hidden[d.key] then
      skip = true
    end
    if not skip and wanted ~= "" and not OS.Places.GoesTo(d.dest, wanted) then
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
  lastBeacon = OS.Now()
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
  return sent
end

function Host.CloseShift(shift)
  for i = 1, #order do
    local a = adapters[order[i]]
    if a and Host.IsEnabled(a.id) and not a.readOnly and type(a.CloseShift) == "function" then
      pcall(a.CloseShift, a, shift)
    end
  end
end

function Host.PingAll()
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
  return sent
end

local function PickSendAdapter(adapterId, sources)
  if adapterId then
    local a = Host.Get(adapterId)
    if a and Host.IsEnabled(a.id) and not a.readOnly then
      return a
    end
  end
  if type(sources) == "table" then
    -- Prefer native protocol if driver speaks it, else first enabled structured adapter.
    for i = 1, #sources do
      if sources[i] == "native" then
        local na = Host.Get("native")
        if na and Host.IsEnabled("native") and not na.readOnly then
          return na
        end
      end
    end
    for i = 1, #sources do
      local sa = Host.Get(sources[i])
      if sa and Host.IsEnabled(sa.id) and not sa.readOnly then
        return sa
      end
    end
  end
  return Host.Get("native")
end

function Host.SendRequest(driver, req)
  local a = PickSendAdapter(driver and driver.adapterId, driver and driver.sources)
  if not a or a.readOnly or type(a.SendRequest) ~= "function" then
    return false, nil, "no_adapter"
  end
  local ok, res = pcall(a.SendRequest, a, driver.name, req)
  return ok and res and true or false, a.id
end

function Host.SendAccept(adapterId, target, reqId, price, eta)
  local a = PickSendAdapter(adapterId)
  if a and type(a.SendAccept) == "function" then
    local ok, res = pcall(a.SendAccept, a, target, reqId, price, eta)
    return ok and res and true or false
  end
  return false
end

function Host.SendDecline(adapterId, target, reqId, reason)
  local a = PickSendAdapter(adapterId)
  if a and type(a.SendDecline) == "function" then
    local ok, res = pcall(a.SendDecline, a, target, reqId, reason)
    return ok and res and true or false
  end
  return false
end

function Host.SendCancel(adapterId, target, reqId)
  local a = PickSendAdapter(adapterId)
  if a and type(a.SendCancel) == "function" then
    local ok, res = pcall(a.SendCancel, a, target, reqId)
    return ok and res and true or false
  end
  return false
end

function Host.SendQueuePos(adapterId, target, reqId, pos, eta)
  local a = PickSendAdapter(adapterId)
  if a and type(a.SendQueuePos) == "function" then
    local ok, res = pcall(a.SendQueuePos, a, target, reqId, pos, eta)
    return ok and res and true or false
  end
  return false
end

function Host.SendStage(adapterId, target, reqId, stage)
  local a = PickSendAdapter(adapterId)
  if a and type(a.SendStage) == "function" then
    local ok, res = pcall(a.SendStage, a, target, reqId, stage)
    return ok and res and true or false
  end
  return false
end

function Host.SendLanded(adapterId, target, reqId)
  local a = PickSendAdapter(adapterId)
  if a and type(a.SendLanded) == "function" then
    local ok, res = pcall(a.SendLanded, a, target, reqId)
    return ok and res and true or false
  end
  return false
end

function Host.SendSummonAccepted(adapterId, target, reqId)
  local a = PickSendAdapter(adapterId)
  if a and type(a.SendSummonAccepted) == "function" then
    local ok, res = pcall(a.SendSummonAccepted, a, target, reqId)
    return ok and res and true or false
  end
  return false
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

-- Periodic housekeeping & shift beacon heartbeat.
OS.Every(5, function()
  Host.Prune()
  if OS.Driver and OS.Driver.IsBroadcasting and OS.Driver.IsBroadcasting() then
    if OS.Now() - lastBeacon >= BEACON_INTERVAL then
      Host.BroadcastShift(OS.Driver.GetShift())
    end
  end
end)
