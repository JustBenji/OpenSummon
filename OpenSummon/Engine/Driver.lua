-- OpenSummon: Engine/Driver.lua
-- Warlock shift management, shard/combat/dead auto-pause, 3-window clicker crew,
-- unified cross-network queue, and ToS-safe click-driven invite/summon helpers.

local _, OS = ...
local Driver = {}
OS.Driver = Driver

Driver.state = "closed" -- "closed", "open", "paused", "busy"
Driver.pauseReason = nil
Driver.manualPause = false
Driver.queue = {}
Driver.crewOnline = {}

function Driver.GetShift()
  local d = (OS.db and OS.db.driver) or {}
  local activeCount = 0
  for i = 1, #Driver.queue do
    local st = Driver.queue[i].status
    if st == "pending" or st == "accepted" then
      activeCount = activeCount + 1
    end
  end
  return {
    name = OS.PlayerName(),
    dest = OS.Sanitize(d.dest or "Orgrimmar", 40),
    price = math.max(0, math.floor(OS.Num(d.price, 0))),
    seats = math.max(0, math.floor(OS.Num(d.seats, 3))),
    queue = activeCount,
    state = Driver.state == "closed" and "offline" or Driver.state,
    faction = OS.PlayerFaction(),
    note = OS.Sanitize(d.note or "", 48),
    realm = OS.PlayerRealm(),
    version = OS.VERSION,
    avgSummon = 0,
  }
end

function Driver.IsBroadcasting()
  return Driver.state ~= "closed"
end

function Driver.Open(dest, price, seats, note)
  OS.EnsureDB()
  local d = OS.db.driver
  if dest and OS.Sanitize(dest, 40) ~= "" then
    d.dest = OS.Places.Normalize(dest)
  end
  if price ~= nil then
    d.price = math.max(0, math.floor(OS.Num(price, d.price)))
  end
  if seats ~= nil then
    d.seats = math.max(1, math.min(4, math.floor(OS.Num(seats, d.seats))))
  end
  if note ~= nil then
    d.note = OS.Sanitize(note, 48)
  end
  Driver.manualPause = false
  Driver.pauseReason = nil
  Driver.state = "open"
  Driver.EvaluateAutoPause()
  OS.AdapterHost.BroadcastShift(Driver.GetShift())
  OS.Emit("DRIVER_CHANGED")
  return Driver.state
end

function Driver.Pause(reason, isManual)
  if Driver.state == "closed" then
    return Driver.state
  end
  Driver.state = "paused"
  Driver.pauseReason = reason or "manual"
  if isManual then
    Driver.manualPause = true
  end
  OS.AdapterHost.BroadcastShift(Driver.GetShift())
  OS.Emit("DRIVER_CHANGED")
  return Driver.state
end

function Driver.Resume()
  if Driver.state == "closed" then
    return Driver.state
  end
  Driver.manualPause = false
  Driver.pauseReason = nil
  Driver.state = "open"
  Driver.EvaluateAutoPause()
  OS.AdapterHost.BroadcastShift(Driver.GetShift())
  OS.Emit("DRIVER_CHANGED")
  return Driver.state
end

function Driver.Close()
  if Driver.state == "closed" then
    return Driver.state
  end
  local shift = Driver.GetShift()
  Driver.state = "closed"
  Driver.pauseReason = nil
  Driver.manualPause = false
  OS.AdapterHost.CloseShift(shift)
  OS.Emit("DRIVER_CHANGED")
  return Driver.state
end

function Driver.SetDest(dest)
  OS.EnsureDB()
  OS.db.driver.dest = OS.Places.Normalize(dest)
  if Driver.IsBroadcasting() then
    OS.AdapterHost.BroadcastShift(Driver.GetShift())
  end
  OS.Emit("DRIVER_CHANGED")
end

function Driver.SetPrice(price)
  OS.EnsureDB()
  OS.db.driver.price = math.max(0, math.floor(OS.Num(price, 0)))
  if Driver.IsBroadcasting() then
    OS.AdapterHost.BroadcastShift(Driver.GetShift())
  end
  OS.Emit("DRIVER_CHANGED")
end

function Driver.EvaluateAutoPause()
  if Driver.state == "closed" then
    return false
  end
  if not OS.db or not OS.db.driver or not OS.db.driver.autoPause then
    return false
  end
  local minShards = math.max(0, math.floor(OS.Num(OS.db.driver.minShards, 1)))
  local reason = nil
  if OS.PlayerIsDead() then
    reason = "dead"
  elseif OS.IsRestricted() then
    reason = "combat"
  elseif OS.ShardCount() < minShards then
    reason = "shards"
  end

  if reason then
    if Driver.state ~= "paused" or Driver.pauseReason ~= reason then
      Driver.state = "paused"
      Driver.pauseReason = reason
      OS.AdapterHost.BroadcastShift(Driver.GetShift())
      OS.Emit("DRIVER_CHANGED")
    end
    return true
  elseif Driver.state == "paused" and not Driver.manualPause and Driver.pauseReason then
    Driver.state = "open"
    Driver.pauseReason = nil
    OS.AdapterHost.BroadcastShift(Driver.GetShift())
    OS.Emit("DRIVER_CHANGED")
    return false
  end
  return false
end

-- 3-window clicker crew helpers.
function Driver.CrewList()
  OS.EnsureDB()
  local crew = OS.db.driver.crew
  local out = {}
  for i = 1, #crew do
    local name = crew[i]
    local key = OS.Key(name)
    out[i] = { name = name, key = key, online = Driver.crewOnline[key] and true or false }
  end
  return out
end

function Driver.AddCrew(name)
  OS.EnsureDB()
  local clean = OS.CleanName(name)
  local key = OS.Key(clean)
  if key == "" then
    return false, "empty"
  end
  local crew = OS.db.driver.crew
  if #crew >= 3 then
    return false, "max"
  end
  for i = 1, #crew do
    if OS.Key(crew[i]) == key then
      return false, "duplicate"
    end
  end
  crew[#crew + 1] = clean
  Driver.crewOnline[key] = true
  OS.Emit("DRIVER_CHANGED")
  return true
end

function Driver.RemoveCrew(name)
  OS.EnsureDB()
  local key = OS.Key(name)
  local crew = OS.db.driver.crew
  for i = #crew, 1, -1 do
    if OS.Key(crew[i]) == key then
      table.remove(crew, i)
      Driver.crewOnline[key] = nil
      OS.Emit("DRIVER_CHANGED")
      return true
    end
  end
  return false
end

function Driver.ToggleMyWindow(name)
  local key = OS.Key(name)
  if key == "" then
    return false
  end
  Driver.crewOnline[key] = not Driver.crewOnline[key]
  OS.Emit("DRIVER_CHANGED")
  return Driver.crewOnline[key]
end

function Driver.CrewOnlineCount()
  local list = Driver.CrewList()
  local n = 0
  for i = 1, #list do
    if list[i].online then
      n = n + 1
    end
  end
  return n
end

-- Queue management.
local function FindEntry(reqId)
  for i = 1, #Driver.queue do
    if Driver.queue[i].id == reqId then
      return Driver.queue[i], i
    end
  end
  return nil, nil
end

local function BroadcastQueuePositions()
  local pos = 0
  for i = 1, #Driver.queue do
    local entry = Driver.queue[i]
    if entry.status == "pending" or entry.status == "accepted" then
      pos = pos + 1
      OS.AdapterHost.SendQueuePos(entry.adapterId, entry.rider, entry.id, pos, pos * 45)
    end
  end
end

function Driver.AcceptById(reqId)
  local entry = FindEntry(reqId)
  if not entry then
    return false
  end
  entry.status = "accepted"
  entry.stage = "accepted"
  local price = OS.db and OS.db.driver and OS.db.driver.price or entry.price
  OS.AdapterHost.SendAccept(entry.adapterId, entry.rider, entry.id, price, 45)
  BroadcastQueuePositions()
  OS.Emit("DRIVER_CHANGED")
  return true
end

function Driver.AcceptNext()
  for i = 1, #Driver.queue do
    if Driver.queue[i].status == "pending" then
      return Driver.AcceptById(Driver.queue[i].id)
    end
  end
  return false
end

function Driver.Decline(reqId, reason)
  local entry, idx = FindEntry(reqId)
  if not entry then
    return false
  end
  local r = reason or "busy"
  OS.AdapterHost.SendDecline(entry.adapterId, entry.rider, entry.id, r)
  table.remove(Driver.queue, idx)
  BroadcastQueuePositions()
  OS.Emit("DRIVER_CHANGED")
  return true
end

-- Must only be called from a real user click handler.
function Driver.OnInviteClicked(reqId)
  local entry = reqId and FindEntry(reqId) or Driver.queue[1]
  if not entry then
    return false
  end
  if entry.status == "pending" then
    Driver.AcceptById(entry.id)
  end
  if type(C_PartyInfo) == "table" and type(C_PartyInfo.InviteUnit) == "function" then
    pcall(C_PartyInfo.InviteUnit, entry.rider)
  elseif type(InviteUnit) == "function" then
    pcall(InviteUnit, entry.rider)
  end
  entry.stage = "invited"
  OS.AdapterHost.SendStage(entry.adapterId, entry.rider, entry.id, "invited")
  OS.Emit("DRIVER_CHANGED")
  return true
end

-- Updates network stage on real click of the SecureActionButtonTemplate summon macro.
function Driver.OnSummonClicked(reqId)
  local entry = reqId and FindEntry(reqId) or Driver.queue[1]
  if not entry then
    return false
  end
  entry.stage = "summoning"
  OS.AdapterHost.SendStage(entry.adapterId, entry.rider, entry.id, "summoning")
  OS.Emit("DRIVER_CHANGED")
  return true
end

function Driver.MarkDone(reqId)
  local entry, idx = FindEntry(reqId)
  if not entry then
    return false
  end
  OS.AdapterHost.SendStage(entry.adapterId, entry.rider, entry.id, "done")
  table.remove(Driver.queue, idx)
  BroadcastQueuePositions()
  OS.AdapterHost.BroadcastShift(Driver.GetShift())
  OS.Emit("DRIVER_CHANGED")
  return true
end

-- Incoming request & event wiring.
OS.On("RIDE_REQUEST", function(req)
  if type(req) ~= "table" or not req.id or not req.rider then
    return
  end
  if Driver.state == "closed" then
    OS.AdapterHost.SendDecline(req.adapterId, req.rider, req.id, "closed")
    return
  end
  Driver.EvaluateAutoPause()
  if Driver.state == "paused" then
    OS.AdapterHost.SendDecline(req.adapterId, req.rider, req.id, Driver.pauseReason or "busy")
    return
  end
  if FindEntry(req.id) then
    return
  end
  local entry = {
    id = req.id,
    rider = OS.CleanName(req.rider),
    key = OS.Key(req.rider),
    adapterId = req.adapterId,
    dest = OS.Sanitize(req.dest or "", 40),
    price = math.max(0, math.floor(OS.Num(req.price, 0))),
    note = OS.Sanitize(req.note or "", 48),
    status = "pending",
    stage = "queued",
    ts = OS.Now(),
  }
  Driver.queue[#Driver.queue + 1] = entry
  BroadcastQueuePositions()
  OS.Emit("DRIVER_CHANGED")
  OS.Print("New request from " .. entry.rider .. " (" .. (req.adapterId or "net") .. ")")
end)

OS.On("RIDE_EVENT", function(evt)
  if type(evt) ~= "table" or not evt.id then
    return
  end
  local entry, idx = FindEntry(evt.id)
  if not entry then
    return
  end
  if evt.kind == "C" then
    table.remove(Driver.queue, idx)
    BroadcastQueuePositions()
    OS.Emit("DRIVER_CHANGED")
  elseif evt.kind == "Y" then
    entry.stage = "summon_accepted"
    OS.Emit("DRIVER_CHANGED")
  elseif evt.kind == "L" then
    entry.stage = "arrived"
    OS.Emit("DRIVER_CHANGED")
  end
end)

-- Monitor shard count, combat lockdown, and death for auto-pause.
OS.RegisterEvent("BAG_UPDATE", function()
  Driver.EvaluateAutoPause()
end)
OS.RegisterEvent("PLAYER_REGEN_DISABLED", function()
  Driver.EvaluateAutoPause()
end)
OS.RegisterEvent("PLAYER_REGEN_ENABLED", function()
  Driver.EvaluateAutoPause()
end)
OS.RegisterEvent("PLAYER_DEAD", function()
  Driver.EvaluateAutoPause()
end)
OS.RegisterEvent("PLAYER_ALIVE", function()
  Driver.EvaluateAutoPause()
end)

-- Trade safety: NEVER call automatic trade or money APIs. Print reminder only.
OS.RegisterEvent("TRADE_SHOW", function()
  if Driver.IsBroadcasting() and #Driver.queue > 0 then
    local price = OS.db and OS.db.driver and OS.db.driver.price or 0
    OS.Print("Trade opened. Verify " .. OS.FormatMoney(price) .. " manually before clicking Trade.")
  end
end)
