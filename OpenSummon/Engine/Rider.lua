-- OpenSummon: Engine/Rider.lua
-- Rider booking, fair QuickBook, cancellation, pending invite/summon prompts,
-- arrival detection, local preferences, and demand-gap analysis.

local _, OS = ...
local Rider = {}
OS.Rider = Rider

Rider.active = nil -- { id, driver, driverKey, adapterId, dest, price, status, stage, queuePos, eta, ts }
Rider.pendingInviteFrom = nil
Rider.pendingSummon = false

function Rider.BookDriver(driver)
  if type(driver) ~= "table" or not driver.name then
    return false, "invalid"
  end
  if driver.readOnly then
    OS.Print(driver.name .. " is a [Chat] listing. Use Whisper to contact manually.")
    return false, "readonly"
  end
  if driver.state == "paused" then
    return false, "paused"
  end
  local req = {
    id = OS.NewId(),
    dest = driver.dest or "",
    price = math.max(0, math.floor(OS.Num(driver.price, 0))),
    note = "",
    ver = OS.VERSION,
  }
  local ok, usedAdapter = OS.AdapterHost.SendRequest(driver, req)
  if not ok then
    return false, "send_failed"
  end
  Rider.active = {
    id = req.id,
    driver = OS.CleanName(driver.name),
    driverKey = OS.Key(driver.name),
    adapterId = usedAdapter or driver.adapterId or "native",
    dest = req.dest,
    price = req.price,
    status = "requested",
    stage = "waiting_reply",
    queuePos = 0,
    eta = 0,
    ts = OS.Now(),
  }
  OS.EnsureDB()
  OS.db.rider.lastDest = req.dest
  OS.Emit("RIDER_CHANGED")
  return true, Rider.active
end

function Rider.QuickBook(dest)
  OS.EnsureDB()
  local list = OS.AdapterHost.GetDrivers(dest)
  local maxPrice = math.max(0, math.floor(OS.Num(OS.db.rider.maxPrice, 0)))
  for i = 1, #list do
    local d = list[i]
    local affordable = (maxPrice == 0) or (d.price > 0 and d.price <= maxPrice)
    if not d.readOnly and d.state == "open" and affordable then
      return Rider.BookDriver(d)
    end
  end
  return false, "none"
end

function Rider.Cancel()
  if not Rider.active then
    return false
  end
  local a = Rider.active
  OS.AdapterHost.SendCancel(a.adapterId, a.driver, a.id)
  Rider.active = nil
  Rider.pendingInviteFrom = nil
  Rider.pendingSummon = false
  OS.Emit("RIDER_CHANGED")
  return true
end

-- Must only be called from a real user click.
function Rider.AcceptPendingInvite()
  if not Rider.pendingInviteFrom then
    return false
  end
  if type(AcceptGroup) == "function" then
    pcall(AcceptGroup)
  end
  Rider.pendingInviteFrom = nil
  OS.Emit("RIDER_CHANGED")
  return true
end

-- Must only be called from a real user click.
function Rider.AcceptPendingSummon()
  if not Rider.pendingSummon then
    return false
  end
  if type(C_SummonInfo) == "table" and type(C_SummonInfo.ConfirmSummon) == "function" then
    pcall(C_SummonInfo.ConfirmSummon)
  elseif type(ConfirmSummon) == "function" then
    pcall(ConfirmSummon)
  end
  if Rider.active then
    OS.AdapterHost.SendSummonAccepted(Rider.active.adapterId, Rider.active.driver, Rider.active.id)
    Rider.active.stage = "summon_accepted"
  end
  Rider.pendingSummon = false
  OS.Emit("RIDER_CHANGED")
  return true
end

local function ToggleMapFlag(mapName, key)
  OS.EnsureDB()
  local tbl = OS.db.rider[mapName]
  if not tbl then
    tbl = {}
    OS.db.rider[mapName] = tbl
  end
  if tbl[key] then
    tbl[key] = nil
    return false
  end
  tbl[key] = true
  return true
end

function Rider.ToggleFav(name)
  local k = OS.Key(name)
  if k == "" then
    return false
  end
  local res = ToggleMapFlag("favs", k)
  OS.Emit("DRIVERS_CHANGED")
  return res
end

function Rider.ToggleHide(name)
  local k = OS.Key(name)
  if k == "" then
    return false
  end
  local res = ToggleMapFlag("hidden", k)
  OS.Emit("DRIVERS_CHANGED")
  return res
end

function Rider.ToggleLetDown(name)
  local k = OS.Key(name)
  if k == "" then
    return false
  end
  local res = ToggleMapFlag("letDown", k)
  OS.Emit("DRIVERS_CHANGED")
  return res
end

function Rider.ToggleWatch(dest)
  local _, k = OS.Places.Normalize(dest)
  if k == "" then
    return false
  end
  local res = ToggleMapFlag("watched", k)
  OS.Emit("DEMAND_CHANGED")
  return res
end

function Rider.DemandGaps()
  OS.EnsureDB()
  local demand = OS.AdapterHost.GetDemand()
  local drivers = OS.AdapterHost.GetDrivers("", true)
  local openByPlace = {}
  for i = 1, #drivers do
    local d = drivers[i]
    if d.state == "open" then
      local pk = d.destKey or OS.Places.Match(d.dest) and OS.Places.Match(d.dest).key or d.dest:lower()
      openByPlace[pk] = (openByPlace[pk] or 0) + 1
    end
  end

  local seen = {}
  local gaps = {}
  for i = 1, #demand do
    local item = demand[i]
    seen[item.key] = true
    local openCount = openByPlace[item.key] or 0
    if openCount == 0 then
      gaps[#gaps + 1] = { name = item.name, key = item.key, demand = item.count, open = openCount, watched = OS.db.rider.watched[item.key] and true or false }
    end
  end
  for key, on in pairs(OS.db.rider.watched or {}) do
    if on and not seen[key] and (openByPlace[key] or 0) == 0 then
      local p = OS.Places.ByKey(key)
      gaps[#gaps + 1] = { name = p and p.name or key, key = key, demand = 0, open = 0, watched = true }
    end
  end
  table.sort(gaps, function(a, b)
    if a.demand ~= b.demand then
      return a.demand > b.demand
    end
    return a.key < b.key
  end)
  return gaps
end

-- Ride events from AdapterHost.
OS.On("RIDE_EVENT", function(evt)
  if not Rider.active or type(evt) ~= "table" or evt.id ~= Rider.active.id then
    return
  end
  local a = Rider.active
  if evt.kind == "A" then
    a.status = "accepted"
    a.stage = "accepted"
    if OS.Num(evt.price, 0) > 0 then
      a.price = math.floor(OS.Num(evt.price, 0))
    end
    a.eta = math.floor(OS.Num(evt.eta, 0))
    OS.Print(a.driver .. " accepted your ride (" .. OS.FormatMoney(a.price) .. ").")
  elseif evt.kind == "N" then
    OS.Print(a.driver .. " declined: " .. OS.Str(evt.reason, "busy") .. ".")
    Rider.active = nil
  elseif evt.kind == "P" then
    a.queuePos = math.floor(OS.Num(evt.pos, 0))
    a.eta = math.floor(OS.Num(evt.eta, 0))
  elseif evt.kind == "S" then
    a.stage = OS.Str(evt.stage, a.stage)
    if a.stage == "done" then
      OS.Print("Summon completed with " .. a.driver .. ".")
      Rider.active = nil
    end
  end
  OS.Emit("RIDER_CHANGED")
end)

OS.RegisterEvent("PARTY_INVITE_REQUEST", function(_, sender)
  local clean = OS.CleanName(sender)
  if Rider.active and OS.Key(clean) == Rider.active.driverKey then
    Rider.pendingInviteFrom = clean
    OS.Print("Invite received from " .. clean .. ". Click Accept Invite in OpenSummon.")
    OS.Emit("RIDER_CHANGED")
  end
end)

OS.RegisterEvent("CONFIRM_SUMMON", function()
  if Rider.active then
    Rider.pendingSummon = true
    OS.Print("Summon ready! Click Accept Summon to port to " .. Rider.active.dest .. ".")
    OS.Emit("RIDER_CHANGED")
  end
end)

local function CheckArrival()
  if not Rider.active or Rider.active.status ~= "accepted" then
    return
  end
  local zoneName = OS.Places.Current()
  if zoneName ~= "" and OS.Places.GoesTo(zoneName, Rider.active.dest) then
    OS.AdapterHost.SendLanded(Rider.active.adapterId, Rider.active.driver, Rider.active.id)
    OS.Print("Arrived at " .. Rider.active.dest .. "! Remember to pay " .. OS.FormatMoney(Rider.active.price) .. " manually via trade.")
    Rider.active.stage = "arrived"
    OS.Emit("RIDER_CHANGED")
  end
end

OS.RegisterEvent("ZONE_CHANGED_NEW_AREA", CheckArrival)
OS.RegisterEvent("PLAYER_ENTERING_WORLD", CheckArrival)
