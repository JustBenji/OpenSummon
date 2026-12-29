-- OpenSummon: Core/TestMode.lua
-- Offline UI sandbox for testing Ride, Quick Ride, Map Pins, and Drive Mini HUD
-- with synthetic drivers/riders and zero live chat, addon, invite, or trade traffic.

local _, OS = ...
local TestMode = {}
OS.TestMode = TestMode

local SYNTHETIC_SPECS = {
  {
    adapterId = "native",
    name = "Testlock Alpha",
    dest = "Orgrimmar",
    mapID = 1454,
    x = 0.452,
    y = 0.638,
    price = 15000,
    seats = 3,
    queue = 0,
    quickRide = true,
    driverClass = "WARLOCK",
    driverLevel = 60,
    note = "[Test Mode] Valley of Strength",
  },
  {
    adapterId = "native",
    name = "Testlock Beta",
    dest = "Orgrimmar",
    mapID = 1454,
    x = 0.458,
    y = 0.642,
    price = 15000,
    seats = 2,
    queue = 0,
    quickRide = true,
    driverClass = "WARLOCK",
    driverLevel = 60,
    note = "[Test Mode] The Drag",
  },
  {
    adapterId = "native",
    name = "Testlock Gamma",
    dest = "Orgrimmar",
    mapID = 1454,
    x = 0.446,
    y = 0.632,
    price = 15000,
    seats = 4,
    queue = 0,
    quickRide = true,
    driverClass = "WARLOCK",
    driverLevel = 60,
    note = "[Test Mode] Orgrimmar Gates",
  },
  {
    adapterId = "wuber",
    name = "Testwub Frost",
    dest = "Everlook",
    mapID = 1452,
    x = 0.610,
    y = 0.380,
    price = 20000,
    seats = 3,
    queue = 0,
    quickRide = false,
    note = "[Test Mode] Wuber Everlook",
  },
  {
    adapterId = "native",
    name = "Testlock Spire",
    dest = "Blackrock Spire",
    mapID = 1428,
    x = 0.290,
    y = 0.380,
    price = 10000,
    seats = 2,
    queue = 0,
    quickRide = false,
    note = "[Test Mode] BRM Balcony",
  },
  {
    adapterId = "native",
    name = "Testlock Sands",
    dest = "Gadgetzan",
    mapID = 1446,
    x = 0.515,
    y = 0.280,
    price = 15000,
    seats = 3,
    queue = 0,
    quickRide = false,
    note = "[Test Mode] Tanaris Inn",
  },
  {
    adapterId = "native",
    name = "Testlock River",
    dest = "Riverglades",
    mapID = 947,
    x = 0.565,
    y = 0.335,
    price = 20000,
    seats = 3,
    queue = 0,
    quickRide = false,
    note = "[Test Mode] Riverglades Hub",
  },
}

local SYNTHETIC_KEYS = {}
for i = 1, #SYNTHETIC_SPECS do
  SYNTHETIC_KEYS[SYNTHETIC_SPECS[i].name:lower()] = true
end

local flowTimers = {}
local activeRiderSimId = nil
local trackedDriverInvited = {}
local trackedDriverSummon = {}

local function CancelFlowTimers()
  for i = 1, #flowTimers do
    local t = flowTimers[i]
    if t and type(t.Cancel) == "function" then
      pcall(t.Cancel)
    end
  end
  flowTimers = {}
end

local function ScheduleStep(delay, fn)
  local t = OS.After(delay, fn)
  if t then
    flowTimers[#flowTimers + 1] = t
  end
  return t
end

local function StageRank(stage)
  if OS.Rider and type(OS.Rider.STAGE_RANK) == "table" then
    return OS.Rider.STAGE_RANK[OS.Str(stage, ""):lower()] or 0
  end
  return 0
end

local function RankOf(stage)
  if OS.Rider and type(OS.Rider.STAGE_RANK) == "table" then
    return OS.Rider.STAGE_RANK[stage] or 0
  end
  return 0
end

local function WipeSyntheticState()
  CancelFlowTimers()
  activeRiderSimId = nil
  trackedDriverInvited = {}
  trackedDriverSummon = {}

  if OS.AdapterHost and type(OS.AdapterHost.RemoveDriver) == "function" then
    for i = 1, #SYNTHETIC_SPECS do
      local spec = SYNTHETIC_SPECS[i]
      OS.AdapterHost.RemoveDriver(spec.adapterId, spec.name)
    end
  end

  if OS.Rider then
    local a = OS.Rider.active
    if a and (a._testMode or SYNTHETIC_KEYS[OS.Key(a.driverKey or a.driver)]) then
      OS.Rider.active = nil
      OS.Rider.pendingInviteFrom = nil
      OS.Rider.pendingSummon = false
      OS.Rider.pendingSummonFrom = nil
      OS.Rider.pendingSummonExpiresAt = 0
    end
    if OS.db and OS.db.rider and type(OS.db.rider.activeByChar) == "table" then
      for ck, saved in pairs(OS.db.rider.activeByChar) do
        if type(saved) == "table" and (saved._testMode or SYNTHETIC_KEYS[OS.Key(saved.driverKey or saved.driver)]) then
          OS.db.rider.activeByChar[ck] = nil
        end
      end
    end
  end
  if OS.db and OS.db.rider and type(OS.db.rider.bounty) == "table" and OS.db.rider.bounty._testMode then
    OS.db.rider.bounty = nil
    OS.Emit("DEMAND_CHANGED")
  end

  if OS.Driver and type(OS.Driver.queue) == "table" then
    for i = #OS.Driver.queue, 1, -1 do
      local e = OS.Driver.queue[i]
      if e and (e._testMode or e.key == OS.Key("Test Rider")) then
        if OS.Driver.pendingSummonReqId == e.id then
          OS.Driver.pendingSummonReqId = nil
        end
        if OS.Driver.castingReqId == e.id then
          OS.Driver.castingReqId = nil
        end
        OS.Driver.pendingInvites[e.key] = nil
        table.remove(OS.Driver.queue, i)
      end
    end
  end

  OS.Emit("DRIVERS_CHANGED")
  OS.Emit("RIDER_CHANGED")
  OS.Emit("DRIVER_CHANGED")
  OS.Emit("NETWORKS_CHANGED")
end

function TestMode.SeedDrivers()
  if not OS.IsTestMode() or not OS.AdapterHost or type(OS.AdapterHost.ReportDriver) ~= "function" then
    return 0
  end
  local faction = OS.PlayerFaction()
  local realm = OS.PlayerRealm()
  local count = 0
  for i = 1, #SYNTHETIC_SPECS do
    local sp = SYNTHETIC_SPECS[i]
    local ok = OS.AdapterHost.ReportDriver(sp.adapterId, {
      name = sp.name,
      rawName = sp.name,
      dest = sp.dest,
      mapID = sp.mapID,
      x = sp.x,
      y = sp.y,
      price = sp.price,
      state = "open",
      seats = sp.seats,
      queue = sp.queue,
      faction = faction,
      realm = realm,
      version = OS.VERSION,
      note = sp.note,
      quickRide = sp.quickRide,
      driverClass = sp.driverClass,
      driverLevel = sp.driverLevel,
      readOnly = false,
      ts = OS.Now(),
    })
    if ok then
      count = count + 1
    end
  end
  return count
end

function TestMode.SetEnabled(on)
  OS.EnsureDB()
  if type(OS.db.ui) ~= "table" then
    OS.db.ui = {}
  end
  local enable = on and true or false
  OS.db.ui.testMode = enable
  if enable then
    CancelFlowTimers()
    local seeded = TestMode.SeedDrivers()
    OS.Print("[Test Mode] Sandbox enabled (" .. seeded .. " synthetic drivers seeded; zero live traffic).")
    OS.Emit("NETWORKS_CHANGED")
    OS.Emit("DRIVERS_CHANGED")
    OS.Emit("RIDER_CHANGED")
    OS.Emit("DRIVER_CHANGED")
  else
    WipeSyntheticState()
    OS.Print("[Test Mode] Sandbox disabled (synthetic drivers and state cleared).")
  end
  OS.Emit("TESTMODE_CHANGED")
  return enable
end

function TestMode.OnRiderBook(driver, dest, price, isQr)
  if not OS.IsTestMode() or not OS.Rider then
    return false
  end
  local rawDriver = type(driver) == "table" and OS.FullName(driver.rawName or driver.name) or OS.FullName(driver)
  if rawDriver == "" then
    rawDriver = "Testlock Alpha"
  end
  local cleanDriver = OS.CleanName(rawDriver)
  local driverKey = OS.Key(rawDriver)
  local adapterId = (type(driver) == "table" and driver.adapterId) or "native"
  local resolvedDest = OS.Sanitize(dest or (type(driver) == "table" and driver.dest) or "Orgrimmar", 40)
  local resolvedPrice = math.max(0, math.floor(OS.Num(price ~= nil and price or (type(driver) == "table" and driver.price or 15000), 15000)))
  local qrFlag = (isQr or (type(driver) == "table" and driver.quickRide)) and true or false

  local a = OS.Rider.active
  if not a or a.driverKey ~= driverKey then
    a = {
      id = OS.NewId(),
      driver = cleanDriver,
      rawDriver = rawDriver,
      driverKey = driverKey,
      adapterId = adapterId,
      dest = resolvedDest,
      price = resolvedPrice,
      requestedPrice = resolvedPrice,
      isQuickRide = qrFlag,
      status = "requested",
      stage = "queued",
      queuePos = 1,
      eta = 30,
      ts = OS.Now(),
      epochTs = OS.Epoch(),
      expiresAt = OS.Epoch() + 600,
      resent = false,
      arrivalSent = false,
      fromZone = "",
      fromSubZone = "",
      crewKeys = {},
      _testMode = true,
    }
    OS.Rider.active = a
  else
    a._testMode = true
  end

  local reqId = a.id
  if activeRiderSimId == reqId then
    return true
  end
  CancelFlowTimers()
  activeRiderSimId = reqId
  OS.Emit("RIDER_CHANGED")

  local function IsCurrent()
    return OS.IsTestMode() and OS.Rider and OS.Rider.active and OS.Rider.active.id == reqId
  end

  ScheduleStep(0.5, function()
    if not IsCurrent() then return end
    OS.AdapterHost.OnRideEvent(adapterId, {
      kind = "A", id = reqId, from = rawDriver, price = resolvedPrice, eta = 30,
    })
  end)

  ScheduleStep(1.5, function()
    if not IsCurrent() then return end
    OS.AdapterHost.OnRideEvent(adapterId, {
      kind = "S", id = reqId, from = rawDriver, stage = "invited", payee = cleanDriver,
    })
    if IsCurrent() and StageRank(OS.Rider.active.stage) < RankOf("ingroup") then
      OS.Rider.pendingInviteFrom = cleanDriver
      OS.Print("[Test Mode] Party invite received from " .. cleanDriver .. " (simulated).")
      OS.Emit("RIDER_CHANGED")
    end
  end)

  ScheduleStep(4.0, function()
    if not IsCurrent() then return end
    if StageRank(OS.Rider.active.stage) < RankOf("ingroup") then
      OS.Rider.pendingInviteFrom = nil
      OS.AdapterHost.OnRideEvent(adapterId, {
        kind = "S", id = reqId, from = rawDriver, stage = "ingroup",
      })
    end
  end)

  ScheduleStep(5.5, function()
    if not IsCurrent() then return end
    if StageRank(OS.Rider.active.stage) < RankOf("summoning") then
      OS.AdapterHost.OnRideEvent(adapterId, {
        kind = "S", id = reqId, from = rawDriver, stage = "summoning",
      })
    end
  end)

  ScheduleStep(7.0, function()
    if not IsCurrent() then return end
    if StageRank(OS.Rider.active.stage) < RankOf("portal") then
      OS.AdapterHost.OnRideEvent(adapterId, {
        kind = "S", id = reqId, from = rawDriver, stage = "portal",
      })
      if IsCurrent() then
        OS.Rider.pendingSummon = true
        OS.Rider.pendingSummonFrom = cleanDriver
        OS.Rider.pendingSummonExpiresAt = OS.Now() + 120
        OS.Print("[Test Mode] Summon portal ready from " .. cleanDriver .. " (simulated).")
        OS.Emit("RIDER_CHANGED")
      end
    end
  end)

  ScheduleStep(10.0, function()
    if not IsCurrent() then return end
    local act = OS.Rider.active
    if StageRank(act.stage) < RankOf("arrived") then
      OS.Rider.pendingSummon = false
      OS.Rider.pendingSummonFrom = nil
      OS.Rider.pendingSummonExpiresAt = 0
      act.stage = "arrived"
      act.arrivalSent = true
      OS.Print("[Test Mode] Arrived at " .. resolvedDest .. " (simulated).")
      OS.Emit("RIDER_CHANGED")
    end
  end)

  return true
end

function TestMode.OnDriverOpen()
  if not OS.IsTestMode() or not OS.Driver or type(OS.Driver.queue) ~= "table" then
    return false
  end
  local riderKey = OS.Key("Test Rider")
  for i = 1, #OS.Driver.queue do
    if OS.Driver.queue[i].key == riderKey then
      return false
    end
  end
  local sh = OS.Driver.GetShift and OS.Driver.GetShift() or {}
  local dest = OS.Sanitize(sh.dest or (OS.db and OS.db.driver and OS.db.driver.dest) or "Orgrimmar", 40)
  OS.Driver.queue[#OS.Driver.queue + 1] = {
    id = OS.NewId(),
    rider = "Test Rider",
    rawRider = "Test Rider",
    key = riderKey,
    adapterId = "native",
    dest = dest,
    price = 15000,
    isQuickRide = true,
    note = "[Test Mode] Golden Quick Ride",
    status = "pending",
    stage = "queued",
    ts = OS.Now(),
    _testMode = true,
  }
  OS.Driver.lastRiderAskAt = OS.Now()
  OS.Print("[Test Mode] Added synthetic rider: Test Rider (Golden Quick Ride · 1g 50s).")
  OS.Emit("DRIVER_CHANGED")
  return true
end

function TestMode.SimulateAccept()
  OS.Print("[Test Mode] Accepted group invite (simulated).")
  if OS.Rider and OS.Rider.active then
    OS.Rider.pendingInviteFrom = nil
    if StageRank(OS.Rider.active.stage) < RankOf("ingroup") then
      OS.Rider.active.stage = "ingroup"
    end
    OS.Emit("RIDER_CHANGED")
  end
  return true
end

function TestMode.SimulateSummon()
  OS.Print("[Test Mode] Accepted summon portal (simulated).")
  if OS.Rider then
    OS.Rider.pendingSummon = false
    OS.Rider.pendingSummonFrom = nil
    OS.Rider.pendingSummonExpiresAt = 0
    if OS.Rider.active then
      local a = OS.Rider.active
      if StageRank(a.stage) < RankOf("summon_accepted") then
        a.stage = "summon_accepted"
      end
      local reqId = a.id
      OS.Emit("RIDER_CHANGED")
      ScheduleStep(1.0, function()
        if OS.IsTestMode() and OS.Rider and OS.Rider.active and OS.Rider.active.id == reqId then
          local act = OS.Rider.active
          if StageRank(act.stage) < RankOf("arrived") then
            act.stage = "arrived"
            act.arrivalSent = true
            OS.Print("[Test Mode] Arrived at " .. OS.Str(act.dest, "destination") .. " (simulated).")
            OS.Emit("RIDER_CHANGED")
          end
        end
      end)
    else
      OS.Emit("RIDER_CHANGED")
    end
  end
  return true
end

function TestMode.SimulateTrade(targetOrReqId)
  OS.Print("[Test Mode] Simulated trade completed.")
  if OS.Rider and OS.Rider.active then
    local a = OS.Rider.active
    local matchRider = (targetOrReqId == nil) or (OS.Key(targetOrReqId) == a.driverKey)
    if matchRider and StageRank(a.stage) < RankOf("paid") then
      a.stage = "paid"
      if not a._recorded and OS.RecordRide then
        a._recorded = true
        OS.RecordRide(a)
      end
      OS.Emit("RIDER_CHANGED")
    end
  end
  if OS.Driver and type(OS.Driver.queue) == "table" and targetOrReqId ~= nil then
    for i = 1, #OS.Driver.queue do
      local e = OS.Driver.queue[i]
      if e.id == targetOrReqId or e.key == OS.Key(targetOrReqId) then
        e.stage = "paid"
        e.paidAt = OS.Now()
        e.paidCopper = e.price
        OS.Emit("DRIVER_CHANGED")
        break
      end
    end
  end
  return true
end

function TestMode.SimulateLeave()
  OS.Print("[Test Mode] Left group (simulated).")
  if OS.Rider then
    OS.Rider.pendingInviteFrom = nil
    OS.Rider.pendingSummon = false
    OS.Rider.pendingSummonFrom = nil
    OS.Rider.pendingSummonExpiresAt = 0
    OS.Emit("RIDER_CHANGED")
  end
  return true
end

OS.On("RIDER_CHANGED", function()
  if not OS.IsTestMode() or not OS.Rider or not OS.Rider.active then return end
  local a = OS.Rider.active
  if a.status == "requested" and a.stage == "queued" and activeRiderSimId ~= a.id then
    TestMode.OnRiderBook(a.rawDriver or a.driver, a.dest, a.price, a.isQuickRide)
  end
end)

OS.On("DRIVER_CHANGED", function()
  if not OS.IsTestMode() or not OS.Driver or type(OS.Driver.queue) ~= "table" then return end
  for i = 1, #OS.Driver.queue do
    local e = OS.Driver.queue[i]
    if e and e._testMode then
      if e.stage == "invited" and not trackedDriverInvited[e.id] then
        trackedDriverInvited[e.id] = true
        local eid = e.id
        OS.After(1.2, function()
          if not OS.IsTestMode() or not OS.Driver then return end
          for j = 1, #OS.Driver.queue do
            local q = OS.Driver.queue[j]
            if q.id == eid and q.stage == "invited" then
              q.stage = "joined"
              OS.Print("[Test Mode] " .. q.rider .. " joined group (simulated).")
              OS.Emit("DRIVER_CHANGED")
              break
            end
          end
        end)
      end
      if OS.Driver.pendingSummonReqId == e.id and not trackedDriverSummon[e.id] then
        trackedDriverSummon[e.id] = true
        local eid = e.id
        OS.After(0.3, function()
          if not OS.IsTestMode() or not OS.Driver then return end
          for j = 1, #OS.Driver.queue do
            local q = OS.Driver.queue[j]
            if q.id == eid and (q.stage == "joined" or q.stage == "invited") then
              q.stage = "summoning"
              OS.Emit("DRIVER_CHANGED")
              break
            end
          end
        end)
        OS.After(0.7, function()
          if not OS.IsTestMode() or not OS.Driver then return end
          for j = 1, #OS.Driver.queue do
            local q = OS.Driver.queue[j]
            if q.id == eid and q.stage == "summoning" then
              q.stage = "portal"
              OS.Emit("DRIVER_CHANGED")
              break
            end
          end
        end)
        OS.After(1.2, function()
          if not OS.IsTestMode() or not OS.Driver then return end
          for j = 1, #OS.Driver.queue do
            local q = OS.Driver.queue[j]
            if q.id == eid and (q.stage == "joined" or q.stage == "invited" or q.stage == "summoning" or q.stage == "portal") then
              q.stage = "arrived"
              if OS.Driver.pendingSummonReqId == eid then OS.Driver.pendingSummonReqId = nil end
              OS.Print("[Test Mode] " .. q.rider .. " arrived via simulated summon.")
              OS.Emit("DRIVER_CHANGED")
              break
            end
          end
        end)
      end
    end
  end
end)

OS.On("DB_READY", function()
  if OS.IsTestMode() then
    TestMode.SeedDrivers()
  end
end)

OS.RegisterEvent("PLAYER_LOGIN", function()
  OS.EnsureDB()
  if OS.IsTestMode() then
    TestMode.SeedDrivers()
  end
end)

OS.Every(60, function()
  if OS.IsTestMode() then
    TestMode.SeedDrivers()
  end
end)
