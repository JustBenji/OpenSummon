-- OpenSummon: Engine/Rider.lua
-- Rider booking, fair QuickBook with sequential fallback, persistence,
-- sender-verified lifecycle, click-only invite/summon/party/trade helpers,
-- arrival detection, read-only trade safety, and demand-gap analysis.

local _, OS = ...
local Rider = {}
OS.Rider = Rider

local ACTIVE_TTL = 600
local RESEND_DELAY = 8
local TIMEOUT_DELAY = 40
local QUICKBOOK_MAX_TRIES = 3

local BOUNTY_MIN_COPPER = 5000
local BOUNTY_MAX_COPPER = 500000
local BOUNTY_DEFAULT_COPPER = 10000
local BOUNTY_TTL = 1800
local BOUNTY_RESEND_GAP = 300
local BOUNTY_MIN_GAP = 60
local BOUNTY_MAX_SENDS = 6

local function IsTestMode()
  return type(OS.IsTestMode) == "function" and OS.IsTestMode() == true
end

Rider.STAGE_RANK = {
  queued = 1,
  accepted = 2,
  invited = 3,
  ingroup = 4,
  summoning = 5,
  portal = 6,
  summon_accepted = 7,
  arrived = 8,
  paid = 9,
  done = 10,
}

Rider.active = nil
Rider.pendingInviteFrom = nil
Rider.pendingSummon = false
Rider.pendingSummonFrom = nil
Rider.pendingSummonExpiresAt = 0

local resendTimer = nil
local timeoutTimer = nil
local quickBookState = nil
local tradeState = {
  open = false,
  partner = nil,
  partnerKey = "",
  isPeer = false,
  warnedOverpay = false,
}

local function StageRank(stage)
  return Rider.STAGE_RANK[OS.Str(stage, ""):lower()] or 0
end

local function SafeBoolCall(fn, ...)
  if type(fn) ~= "function" then return false end
  local ok, res = pcall(fn, ...)
  return (ok and not OS.IsSecret(res) and res) and true or false
end

local function IsInGroupSafe() return SafeBoolCall(IsInGroup) end
local function IsInRaidSafe() return SafeBoolCall(IsInRaid) end

local function SafeZoneText()
  if type(GetRealZoneText) == "function" then
    local ok, z = pcall(GetRealZoneText)
    if ok then return OS.Str(z, "") end
  end
  return ""
end

local function SafeSubZoneText()
  if type(GetSubZoneText) == "function" then
    local ok, sz = pcall(GetSubZoneText)
    if ok then return OS.Str(sz, "") end
  end
  return ""
end

local function SafeUnitName(unit)
  if type(UnitName) ~= "function" then return nil, nil end
  local ok, nm, realm = pcall(UnitName, unit)
  if not ok or OS.IsSecret(nm) or type(nm) ~= "string" or nm == "" then return nil, nil end
  local r = (not OS.IsSecret(realm) and type(realm) == "string" and realm ~= "") and realm or nil
  return nm, r
end

local function FindUnitInGroupByKey(targetKey)
  if not targetKey or targetKey == "" then
    return nil
  end
  if IsInRaidSafe() then
    local n = 40
    if type(GetNumGroupMembers) == "function" then
      local ok, cnt = pcall(GetNumGroupMembers)
      if ok and not OS.IsSecret(cnt) and type(cnt) == "number" and cnt > 0 and cnt <= 40 then
        n = math.floor(cnt)
      end
    end
    for i = 1, n do
      local token = "raid" .. i
      local nm, realm = SafeUnitName(token)
      if nm then
        local full = realm and (nm .. "-" .. realm) or nm
        if OS.Key(full) == targetKey or (realm == nil and OS.Key(nm) == targetKey) then
          return token
        end
      end
    end
  end
  for i = 1, 4 do
    local token = "party" .. i
    local nm, realm = SafeUnitName(token)
    if nm then
      local full = realm and (nm .. "-" .. realm) or nm
      if OS.Key(full) == targetKey or (realm == nil and OS.Key(nm) == targetKey) then
        return token
      end
    end
  end
  return nil
end

local function CharKey()
  local pname = OS.Key(OS.PlayerName())
  local realm = OS.PlayerRealm():lower()
  if pname == "" then
    return "default@" .. realm
  end
  return pname .. "@" .. realm
end

local function ClearRequestTimers()
  if resendTimer and type(resendTimer.Cancel) == "function" then
    resendTimer.Cancel()
  end
  if timeoutTimer and type(timeoutTimer.Cancel) == "function" then
    timeoutTimer.Cancel()
  end
  resendTimer = nil
  timeoutTimer = nil
end

local function CopyActiveForDB(a)
  local crewCopy = {}
  if type(a.crewKeys) == "table" then
    for k, v in pairs(a.crewKeys) do
      if v then
        crewCopy[k] = true
      end
    end
  end
  return {
    id = a.id,
    driver = a.driver,
    rawDriver = a.rawDriver or a.driver,
    driverKey = a.driverKey,
    adapterId = a.adapterId,
    dest = a.dest,
    price = a.price,
    requestedPrice = a.requestedPrice or a.price,
    status = a.status,
    stage = a.stage,
    queuePos = a.queuePos or 0,
    eta = a.eta or 0,
    epochTs = a.epochTs or OS.Epoch(),
    expiresAt = OS.Epoch() + ACTIVE_TTL,
    resent = a.resent and true or false,
    arrivalSent = a.arrivalSent and true or false,
    fromZone = a.fromZone or "",
    fromSubZone = a.fromSubZone or "",
    payee = a.payee,
    stars = a.stars,
    rated = a.rated and true or false,
    thanked = a.thanked and true or false,
    isQuickRide = a.isQuickRide and true or false,
    _recorded = a._recorded and true or false,
    crewKeys = crewCopy,
  }
end

local function SaveActive()
  OS.EnsureDB()
  if type(OS.db.rider.activeByChar) ~= "table" then
    OS.db.rider.activeByChar = {}
  end
  local ck = CharKey()
  if Rider.active then
    Rider.active.expiresAt = OS.Epoch() + ACTIVE_TTL
    OS.db.rider.activeByChar[ck] = CopyActiveForDB(Rider.active)
  else
    OS.db.rider.activeByChar[ck] = nil
  end
end

function Rider.RestoreActive()
  OS.EnsureDB()
  if type(OS.db.rider.activeByChar) ~= "table" then
    OS.db.rider.activeByChar = {}
    return nil
  end
  local nowEpoch = OS.Epoch()
  for k, entry in pairs(OS.db.rider.activeByChar) do
    if type(entry) ~= "table" or nowEpoch > OS.Num(entry.expiresAt, 0) or entry.stage == "done" then
      OS.db.rider.activeByChar[k] = nil
    end
  end
  local saved = OS.db.rider.activeByChar[CharKey()]
  if type(saved) == "table" and saved.id and saved.driverKey then
    if saved.status == "requested" and (nowEpoch - OS.Num(saved.epochTs, nowEpoch)) > TIMEOUT_DELAY then
      OS.db.rider.activeByChar[CharKey()] = nil
      return nil
    end
    local restored = CopyActiveForDB(saved)
    restored.ts = OS.Now()
    restored.expiresAt = OS.Num(saved.expiresAt, nowEpoch + ACTIVE_TTL)
    Rider.active = restored
    OS.Emit("RIDER_CHANGED")
    return Rider.active
  end
  return nil
end

local function AddCrewKey(active, raw)
  if not active or not raw then
    return
  end
  local k = OS.Key(raw)
  if k == "" or k == active.driverKey then
    return
  end
  if type(active.crewKeys) ~= "table" then
    active.crewKeys = {}
  end
  if active.crewKeys[k] then
    return
  end
  local count = 0
  for _ in pairs(active.crewKeys) do
    count = count + 1
  end
  if count < 6 then
    active.crewKeys[k] = true
  end
end

local function IsAuthorizedPeer(active, nameOrKey)
  if not active then
    return false
  end
  local k = OS.Key(nameOrKey)
  if k == "" then
    return false
  end
  if k == active.driverKey then
    return true
  end
  if type(active.crewKeys) == "table" and active.crewKeys[k] then
    return true
  end
  return false
end

local function LeavePartySafe()
  if IsTestMode() then
    if OS.TestMode and type(OS.TestMode.SimulateLeave) == "function" then
      return OS.TestMode.SimulateLeave()
    end
    OS.Print("[Test Mode] Simulated leaving party.")
    return true
  end
  if OS.IsRestricted() then
    return false, "restricted"
  end
  if type(C_PartyInfo) == "table" and type(C_PartyInfo.LeaveParty) == "function" then
    local ok = pcall(C_PartyInfo.LeaveParty)
    return ok and true or false
  elseif type(LeaveParty) == "function" then
    local ok = pcall(LeaveParty)
    return ok and true or false
  end
  return false, "unavailable"
end

local function CancelActiveInternal(allowAutoLeave)
  ClearRequestTimers()
  if not Rider.active then
    return false
  end
  local a = Rider.active
  OS.AdapterHost.SendCancel(a.adapterId, a.rawDriver or a.driver, a.id)
  Rider.active = nil
  Rider.pendingInviteFrom = nil
  Rider.pendingSummon = false
  Rider.pendingSummonFrom = nil
  Rider.pendingSummonExpiresAt = 0
  tradeState.isPeer = false
  SaveActive()
  if allowAutoLeave and OS.db and OS.db.rider and OS.db.rider.autoLeaveOnCancel
    and (IsInGroupSafe() or IsInRaidSafe()) then
    LeavePartySafe()
  end
  OS.Emit("RIDER_CHANGED")
  return true
end

local TryNextQuickBookCandidate

local function ArmRequestTimers(reqId, driverRef, req)
  ClearRequestTimers()
  resendTimer = OS.After(RESEND_DELAY, function()
    local a = Rider.active
    if not a or a.id ~= reqId or a.status ~= "requested" or a.resent then
      return
    end
    a.resent = true
    SaveActive()
    OS.AdapterHost.SendRequest(driverRef, req)
  end)

  timeoutTimer = OS.After(TIMEOUT_DELAY, function()
    local a = Rider.active
    if not a or a.id ~= reqId or a.status ~= "requested" then
      return
    end
    OS.Print(a.driver .. " did not reply within " .. TIMEOUT_DELAY .. "s.")
    OS.AdapterHost.SendCancel(a.adapterId, a.rawDriver or a.driver, a.id)
    Rider.active = nil
    Rider.pendingInviteFrom = nil
    Rider.pendingSummon = false
    SaveActive()
    OS.Emit("RIDER_CHANGED")
    TryNextQuickBookCandidate()
  end)
end

function Rider.BookDriver(driver, internalFallback, opts)
  if type(driver) ~= "table" or not driver.name then
    return false, "invalid"
  end
  opts = type(opts) == "table" and opts or {}
  if driver.readOnly then
    OS.Print(driver.name .. " is a [Chat] listing. Use Whisper to contact manually.")
    return false, "readonly"
  end
  if driver.state == "paused" then
    return false, "paused"
  end

  local rawDriver = OS.FullName(driver.name)
  local driverKey = OS.Key(rawDriver)
  local selfKey = OS.Key(OS.PlayerName())
  if driverKey == "" or (selfKey ~= "" and driverKey == selfKey) then
    OS.Print("You cannot book yourself.")
    return false, "self"
  end

  if OS.Block and OS.Block.IsBlocked(rawDriver, "driver") then
    OS.Print(OS.CleanName(rawDriver) .. " is on your blocklist.")
    return false, "blocked"
  end

  if OS.PlayerIsDead() then
    OS.Print("Cannot book a summon while dead or ghost.")
    return false, "dead"
  end

  if OS.InCombat() or OS.IsRestricted() then
    OS.Print("Cannot book a summon while in combat or restricted.")
    return false, "combat"
  end

  if (IsInGroupSafe() or IsInRaidSafe()) and not FindUnitInGroupByKey(driverKey) then
    OS.Print("Leave your current group before booking a summon with another driver.")
    return false, "in_group"
  end

  if not internalFallback then
    quickBookState = nil
  end
  if Rider.active then
    CancelActiveInternal(false)
  end

  local isQr = opts.isQuickRide and true or false
  local reqPrice = (isQr and opts.overridePrice ~= nil) and math.max(0, math.floor(OS.Num(opts.overridePrice, 0))) or math.max(0, math.floor(OS.Num(driver.price, 0)))
  local req = {
    id = OS.NewId(),
    dest = driver.dest or "",
    price = reqPrice,
    isQuickRide = isQr,
    note = "",
    ver = OS.VERSION,
  }
  local ok, usedAdapter = OS.AdapterHost.SendRequest(driver, req)
  if not ok then
    return false, "send_failed"
  end

  local now = OS.Now()
  local nowEpoch = OS.Epoch()
  Rider.active = {
    id = req.id,
    driver = OS.CleanName(rawDriver),
    rawDriver = rawDriver,
    driverKey = driverKey,
    adapterId = usedAdapter or driver.adapterId or "native",
    sources = driver.sources,
    dest = req.dest,
    price = req.price,
    requestedPrice = req.price,
    isQuickRide = isQr,
    status = "requested",
    stage = "queued",
    queuePos = 0,
    eta = 0,
    ts = now,
    epochTs = nowEpoch,
    expiresAt = nowEpoch + ACTIVE_TTL,
    resent = false,
    arrivalSent = false,
    fromZone = SafeZoneText(),
    fromSubZone = SafeSubZoneText(),
    crewKeys = {},
  }
  OS.EnsureDB()
  OS.db.rider.lastDest = req.dest
  if Rider.GetRideBounty and Rider.GetRideBounty() then
    Rider.CancelRideBounty("booked")
  end
  SaveActive()
  ArmRequestTimers(req.id, {
    name = rawDriver,
    rawName = rawDriver,
    adapterId = Rider.active.adapterId,
    sources = driver.sources,
  }, req)
  OS.Emit("RIDER_CHANGED")
  if IsTestMode() and OS.TestMode and type(OS.TestMode.OnRiderBook) == "function" then
    pcall(OS.TestMode.OnRiderBook, driver, req.dest, req.price, isQr)
  end
  return true, Rider.active
end

local function StartSequentialBooking(candidates, opts)
  opts = type(opts) == "table" and opts or {}
  local top = {}
  for i = 1, math.min(QUICKBOOK_MAX_TRIES, #candidates) do top[i] = candidates[i] end
  if #top == 0 then quickBookState = nil; return false, "none" end
  quickBookState = {
    candidates = top,
    index = 0,
    opts = opts,
    exactDestKey = opts.exactDestKey,
    maxAcceptedPrice = opts.maxAcceptedPrice,
  }
  for i = 1, #top do
    quickBookState.index = i
    local ok, res = Rider.BookDriver(top[i], true, opts)
    if ok then return true, res end
    if res == "dead" or res == "combat" or res == "in_group" then
      quickBookState = nil
      return false, res
    end
  end
  quickBookState = nil
  return false, "send_failed"
end

TryNextQuickBookCandidate = function()
  if not quickBookState or type(quickBookState.candidates) ~= "table" then
    return false
  end
  local opts = quickBookState.opts or {}
  local maxP = quickBookState.maxAcceptedPrice
  local exactKey = quickBookState.exactDestKey
  while quickBookState.index < #quickBookState.candidates do
    quickBookState.index = quickBookState.index + 1
    local cand = quickBookState.candidates[quickBookState.index]
    local candPrice = opts.isQuickRide and OS.Num(opts.overridePrice, cand.price) or OS.Num(cand.price, 0)
    local candKey = cand.destKey
    if not candKey or candKey == "" then _, candKey = OS.Places.Normalize(cand.dest) end
    local keyOk = (not exactKey) or (candKey == exactKey)
    local priceOk = (maxP == nil) or (candPrice <= maxP)
    if keyOk and priceOk then
      local ok, res = Rider.BookDriver(cand, true, opts)
      if ok then
        OS.Print("Trying next driver: " .. cand.name .. ".")
        return true, res
      end
      if res == "dead" or res == "combat" or res == "in_group" then
        quickBookState = nil
        return false, res
      end
    end
  end
  quickBookState = nil
  return false, "exhausted"
end

function Rider.QuickBook(dest)
  OS.EnsureDB()
  local maxPrice = math.max(0, math.floor(OS.Num(OS.db.rider.maxPrice, 0)))
  local list = OS.AdapterHost.GetDrivers(dest, false, maxPrice)
  local selfKey = OS.Key(OS.PlayerName())
  local candidates = {}
  for i = 1, #list do
    local d = list[i]
    local seatsOk = (d.seats == nil) or (OS.Num(d.seats, 1) > 0)
    local affordable = (maxPrice == 0) or (d.price > 0 and d.price <= maxPrice)
    if not d.readOnly and d.state == "open" and seatsOk and affordable and d.key ~= selfKey then
      candidates[#candidates + 1] = d
      if #candidates >= QUICKBOOK_MAX_TRIES then break end
    end
  end
  return StartSequentialBooking(candidates, {})
end

-- Grouped location summaries for Quick Book List + Mini-Azeroth Map (4-tier Golden Quick Ride pool).
function Rider.GetQuickBookLocations(opts)
  OS.EnsureDB()
  opts = type(opts) == "table" and opts or {}
  local raw = OS.AdapterHost.GetDrivers("", false, 0)
  local selfKey = OS.Key(OS.PlayerName())
  local cap = math.max(0, math.floor(OS.Num(opts.maxPrice ~= nil and opts.maxPrice or OS.db.rider.maxPrice, 0)))
  local flt = OS.Str(opts.filter, ""):lower():match("^%s*(.-)%s*$") or ""
  local letDown = (OS.db.rider and OS.db.rider.letDown) or {}
  local nowE, hour = OS.Epoch(), OS.CurrentHour()
  local isLd = OS.FairSort.IsLetDownActive
  local buckets, orderKeys = {}, {}
  local filteredByPrice = 0

  for i = 1, #raw do
    local d = raw[i]
    if selfKey == "" or d.key ~= selfKey then
      local dk = d.destKey
      local dname = d.dest
      if not dk or dk == "" then dname, dk = OS.Places.Normalize(d.dest) end
      if dk and dk ~= "" then
        local b = buckets[dk]
        if not b then
          local p = OS.Places.ByKey(dk)
          local ax, ay, cont = OS.Places.MiniMapPos(p or dk)
          b = {
            key = dk, name = (p and p.name) or dname or dk, zone = (p and p.zone) or "",
            ax = ax, ay = ay, continent = cont or "?",
            qrDrivers = {}, normal = { {}, {}, {}, {}, {} }, -- 1=free,2=queued,3=busy,4=chat,5=paused
            totalDrivers = 0, droppedByCap = 0,
          }
          buckets[dk] = b
          orderKeys[#orderKeys + 1] = dk
        end
        b.totalDrivers = b.totalDrivers + 1
        local seatsOk = (d.seats == nil) or (OS.Num(d.seats, 1) > 0)
        if d.quickRide == true and not d.readOnly and d.state == "open" and seatsOk and d.queue == 0 then
          b.qrDrivers[#b.qrDrivers + 1] = d
        end
        local passCap = (cap == 0) or (d.price > 0 and d.price <= cap)
        if not passCap then
          b.droppedByCap = b.droppedByCap + 1
        elseif d.readOnly then
          b.normal[4][#b.normal[4] + 1] = d
        elseif d.state == "open" and seatsOk and d.queue == 0 then
          b.normal[1][#b.normal[1] + 1] = d
        elseif d.state == "open" and seatsOk and d.queue > 0 then
          b.normal[2][#b.normal[2] + 1] = d
        elseif (d.state == "open" and not seatsOk) or d.state == "busy" then
          b.normal[3][#b.normal[3] + 1] = d
        else
          b.normal[5][#b.normal[5] + 1] = d
        end
      end
    end
  end

  local list = {}
  local qrHubs, totalDrivers, unmapped = 0, 0, 0
  for i = 1, #orderKeys do
    local b = buckets[orderKeys[i]]
    -- Zero-VIP hourly rotation for Golden Quick Ride pool (letDown last, no fav bias).
    table.sort(b.qrDrivers, function(x, y)
      local lx, ly = isLd(letDown[x.key], nowE), isLd(letDown[y.key], nowE)
      if lx ~= ly then return not lx end
      local hx = OS.FairSort.TieHash(x.key, b.key, hour)
      local hy = OS.FairSort.TieHash(y.key, b.key, hour)
      if hx ~= hy then return hx < hy end
      return x.key < y.key
    end)
    local qrCount = #b.qrDrivers
    local qrPrice = OS.FairSort.QuickRidePrice(qrCount)
    local qrAvail = (qrCount > 0 and (cap == 0 or qrPrice <= cap))
    local nWinTier, nWin = nil, nil
    for t = 1, 5 do
      if #b.normal[t] > 0 then nWinTier = t; nWin = b.normal[t]; break end
    end
    if not qrAvail and not nWin then
      filteredByPrice = filteredByPrice + 1
    else
      local matchFlt = (flt == "")
        or b.name:lower():find(flt, 1, true) ~= nil
        or b.key:lower():find(flt, 1, true) ~= nil
        or b.zone:lower():find(flt, 1, true) ~= nil
      if matchFlt then
        local availTier = qrAvail and 1 or (nWinTier + 1)
        local nTop = nWin and nWin[1] or nil
        local nBookPrice = nTop and nTop.price or 0
        local nMinPrice = 0
        if nWin then
          for j = 1, #nWin do
            local pr = nWin[j].price
            if pr > 0 and (nMinPrice == 0 or pr < nMinPrice) then nMinPrice = pr end
          end
        end
        local openBook = #b.normal[1] + #b.normal[2]
        local minQ = 0
        if openBook > 0 then
          minQ = 999
          for t = 1, 2 do
            for j = 1, #b.normal[t] do
              local qv = OS.Num(b.normal[t][j].queue, 0)
              if qv < minQ then minQ = qv end
            end
          end
        end
        local winList = qrAvail and b.qrDrivers or nWin
        local allPen = true
        for j = 1, #winList do
          if not isLd(letDown[winList[j].key], nowE) then allPen = false; break end
        end
        if qrAvail then qrHubs = qrHubs + 1 end
        if b.ax == nil then unmapped = unmapped + 1 end
        totalDrivers = totalDrivers + b.totalDrivers
        list[#list + 1] = {
          key = b.key, name = b.name, zone = b.zone, continent = b.continent,
          ax = b.ax, ay = b.ay,
          availTier = availTier,
          qrAvailable = qrAvail, qrCount = qrCount, qrPrice = qrPrice, qrDrivers = b.qrDrivers,
          normalWinTier = nWinTier, normalTopDriver = nTop,
          normalBookPrice = nBookPrice, normalMinPrice = nMinPrice,
          freeCount = qrAvail and qrCount or #b.normal[1],
          queuedCount = #b.normal[2], busyCount = #b.normal[3],
          chatCount = #b.normal[4], pausedCount = #b.normal[5],
          openBookableCount = openBook, minQueue = minQ,
          displayPrice = qrAvail and qrPrice or nBookPrice,
          allPenalized = allPen,
          canQuickRide = qrAvail,
          canBookNormal = (nWinTier == 1 or nWinTier == 2),
          drivers = winList,
        }
      end
    end
  end
  local sorted = OS.FairSort.SortLocations(list)
  return sorted, {
    totalDrivers = totalDrivers, totalLocations = #sorted, qrLocations = qrHubs,
    filteredByPriceCount = filteredByPrice, unmappedCount = unmapped,
  }
end

function Rider.QuickRideLocation(destKey, shownQrPrice)
  local list = Rider.GetQuickBookLocations({ maxPrice = 0 })
  local loc = nil
  for i = 1, #list do if list[i].key == destKey then loc = list[i]; break end end
  if not loc or not loc.qrAvailable then
    OS.Print("No Quick Ride available for " .. OS.Str(destKey, "location") .. ".")
    OS.Emit("DRIVERS_CHANGED")
    return false, "no_quickride"
  end
  if shownQrPrice ~= nil and loc.qrPrice > shownQrPrice then
    OS.Print("Quick Ride price changed to " .. OS.FormatMoney(loc.qrPrice) .. " — click again to confirm.")
    OS.Emit("DRIVERS_CHANGED")
    return false, "price_changed", loc.qrPrice
  end
  local okQr, resQr = StartSequentialBooking(loc.qrDrivers, {
    exactDestKey = destKey,
    overridePrice = loc.qrPrice,
    maxAcceptedPrice = loc.qrPrice,
    isQuickRide = true,
  })
  if okQr and Rider.GetRideBounty and Rider.GetRideBounty() then
    Rider.CancelRideBounty("booked")
  end
  return okQr, resQr
end

function Rider.QuickBookLocation(destKey, shownPrice)
  OS.EnsureDB()
  local maxPrice = math.max(0, math.floor(OS.Num(OS.db.rider.maxPrice, 0)))
  local raw = OS.AdapterHost.GetDrivers("", false, 0)
  local selfKey = OS.Key(OS.PlayerName())
  local cands = {}
  for i = 1, #raw do
    local d = raw[i]
    local dk = d.destKey
    if not dk or dk == "" then _, dk = OS.Places.Normalize(d.dest) end
    local seatsOk = (d.seats == nil) or (OS.Num(d.seats, 1) > 0)
    local affordable = (maxPrice == 0) or (d.price > 0 and d.price <= maxPrice)
    if dk == destKey and not d.readOnly and d.state == "open" and seatsOk and affordable and d.key ~= selfKey then
      cands[#cands + 1] = d
    end
  end
  if #cands == 0 then
    OS.Emit("DRIVERS_CHANGED")
    return false, "none"
  end
  local top = cands[1]
  if shownPrice ~= nil and top.price > shownPrice then
    OS.Print("Price changed to " .. OS.FormatMoney(top.price) .. " — click again to confirm.")
    OS.Emit("DRIVERS_CHANGED")
    return false, "price_changed", top.price
  end
  local okQb, resQb = StartSequentialBooking(cands, {
    exactDestKey = destKey,
    maxAcceptedPrice = top.price,
    isQuickRide = false,
  })
  if okQb and Rider.GetRideBounty and Rider.GetRideBounty() then
    Rider.CancelRideBounty("booked")
  end
  return okQb, resQb
end

function Rider.Cancel()
  quickBookState = nil
  return CancelActiveInternal(true)
end

-- Post-arrival ride dismissal (does not send cancel C once arrived).
function Rider.EndRide()
  if not Rider.active then
    return false
  end
  if StageRank(Rider.active.stage) < Rider.STAGE_RANK.arrived then
    return Rider.Cancel()
  end
  quickBookState = nil
  ClearRequestTimers()
  Rider.active = nil
  Rider.pendingInviteFrom = nil
  Rider.pendingSummon = false
  Rider.pendingSummonFrom = nil
  Rider.pendingSummonExpiresAt = 0
  tradeState.isPeer = false
  SaveActive()
  OS.Emit("RIDER_CHANGED")
  return true
end

-- Must only be called from a real user click.
function Rider.LeavePartyClicked()
  if IsTestMode() then
    return LeavePartySafe()
  end
  if not (IsInGroupSafe() or IsInRaidSafe()) then
    return false, "not_in_group"
  end
  return LeavePartySafe()
end

-- Click-only safe trade opener with active driver or listed crew.
function Rider.OpenTradeWithDriver()
  if not Rider.active then
    return false, "no_active"
  end
  if IsTestMode() then
    if OS.TestMode and type(OS.TestMode.SimulateTrade) == "function" then
      return OS.TestMode.SimulateTrade(Rider.active.rawDriver or Rider.active.driver)
    end
    OS.Print("[Test Mode] Simulated opening trade with " .. OS.Str(Rider.active.driver, "driver") .. " (" .. OS.FormatMoney(Rider.active.price) .. ").")
    return true
  end
  if OS.InCombat() or OS.IsRestricted() then
    OS.Print("Cannot open trade during combat.")
    return false, "combat"
  end
  local unit = nil
  if Rider.active.payee and Rider.active.payee ~= "" then
    unit = FindUnitInGroupByKey(OS.Key(Rider.active.payee))
  end
  if not unit then unit = FindUnitInGroupByKey(Rider.active.driverKey) end
  if not unit and type(Rider.active.crewKeys) == "table" then
    for k, on in pairs(Rider.active.crewKeys) do
      if on then
        unit = FindUnitInGroupByKey(k)
        if unit then
          break
        end
      end
    end
  end
  if not unit then
    OS.Print(Rider.active.driver .. " is not in your party or raid.")
    return false, "not_in_group"
  end
  if type(CheckInteractDistance) == "function" then
    local okDist, inRange = pcall(CheckInteractDistance, unit, 2)
    if not okDist or OS.IsSecret(inRange) or not inRange then
      OS.Print(Rider.active.driver .. " is too far away to trade.")
      return false, "out_of_range"
    end
  end
  if type(InitiateTrade) ~= "function" then
    return false, "unavailable"
  end
  local ok = pcall(InitiateTrade, unit)
  if not ok then
    return false, "trade_failed"
  end
  return true
end

-- Must only be called from a real user click.
function Rider.AcceptPendingInvite()
  if not Rider.pendingInviteFrom then
    return false, "no_invite"
  end
  if IsTestMode() then
    if OS.TestMode and type(OS.TestMode.SimulateAccept) == "function" then
      OS.TestMode.SimulateAccept()
    else
      OS.Print("[Test Mode] Simulated accepting invite from " .. OS.Str(Rider.pendingInviteFrom, "driver") .. ".")
    end
    Rider.pendingInviteFrom = nil
    if Rider.active and StageRank(Rider.active.stage) < Rider.STAGE_RANK.invited then
      Rider.active.stage = "invited"
      SaveActive()
    end
    OS.Emit("RIDER_CHANGED")
    return true
  end
  if OS.IsRestricted() then
    return false, "restricted"
  end
  if type(AcceptGroup) ~= "function" then
    return false, "unavailable"
  end
  local ok = pcall(AcceptGroup)
  if not ok then
    return false, "failed"
  end
  if type(StaticPopup_FindVisible) == "function" then
    local okDlg, dialog = pcall(StaticPopup_FindVisible, "PARTY_INVITE")
    if okDlg and type(dialog) == "table" then
      dialog.inviteAccepted = 1
    end
  end
  if type(StaticPopup_Hide) == "function" then
    pcall(StaticPopup_Hide, "PARTY_INVITE")
  end
  Rider.pendingInviteFrom = nil
  if Rider.active and StageRank(Rider.active.stage) < Rider.STAGE_RANK.invited then
    Rider.active.stage = "invited"
    SaveActive()
  end
  OS.Emit("RIDER_CHANGED")
  return true
end

local function GetSummonTimeLeftSafe()
  if type(C_SummonInfo) == "table" and type(C_SummonInfo.GetSummonConfirmTimeLeft) == "function" then
    local ok, t = pcall(C_SummonInfo.GetSummonConfirmTimeLeft)
    if ok and not OS.IsSecret(t) and type(t) == "number" then
      return t
    end
  elseif type(GetSummonConfirmTimeLeft) == "function" then
    local ok, t = pcall(GetSummonConfirmTimeLeft)
    if ok and not OS.IsSecret(t) and type(t) == "number" then
      return t
    end
  end
  return nil
end

local function GetSummonSummonerSafe()
  if type(C_SummonInfo) == "table" and type(C_SummonInfo.GetSummonConfirmSummoner) == "function" then
    local ok, nm = pcall(C_SummonInfo.GetSummonConfirmSummoner)
    if ok and not OS.IsSecret(nm) and type(nm) == "string" and nm ~= "" then
      return OS.CleanName(nm)
    end
  elseif type(GetSummonConfirmSummoner) == "function" then
    local ok, nm = pcall(GetSummonConfirmSummoner)
    if ok and not OS.IsSecret(nm) and type(nm) == "string" and nm ~= "" then
      return OS.CleanName(nm)
    end
  end
  return nil
end

-- Must only be called from a real user click.
function Rider.AcceptPendingSummon()
  if not Rider.pendingSummon then
    return false, "no_summon"
  end
  if IsTestMode() then
    if OS.TestMode and type(OS.TestMode.SimulateSummon) == "function" then
      OS.TestMode.SimulateSummon()
    else
      OS.Print("[Test Mode] Simulated accepting summon to " .. OS.Str(Rider.active and Rider.active.dest, "destination") .. ".")
    end
    Rider.pendingSummon = false
    Rider.pendingSummonFrom = nil
    Rider.pendingSummonExpiresAt = 0
    if Rider.active then
      if StageRank(Rider.active.stage) < Rider.STAGE_RANK.summon_accepted then
        Rider.active.stage = "summon_accepted"
      end
      SaveActive()
    end
    OS.Emit("RIDER_CHANGED")
    return true
  end
  if OS.IsRestricted() then
    return false, "restricted"
  end
  local timeLeft = GetSummonTimeLeftSafe()
  if timeLeft ~= nil and timeLeft <= 0 then
    Rider.pendingSummon = false
    Rider.pendingSummonFrom = nil
    Rider.pendingSummonExpiresAt = 0
    OS.Emit("RIDER_CHANGED")
    return false, "expired"
  end

  local ok = false
  if type(C_SummonInfo) == "table" and type(C_SummonInfo.ConfirmSummon) == "function" then
    ok = pcall(C_SummonInfo.ConfirmSummon)
  elseif type(ConfirmSummon) == "function" then
    ok = pcall(ConfirmSummon)
  else
    return false, "unavailable"
  end
  if not ok then
    return false, "failed"
  end

  if type(StaticPopup_Hide) == "function" then
    pcall(StaticPopup_Hide, "CONFIRM_SUMMON")
  end
  Rider.pendingSummon = false
  Rider.pendingSummonFrom = nil
  Rider.pendingSummonExpiresAt = 0
  if Rider.active then
    OS.AdapterHost.SendSummonAccepted(Rider.active.adapterId, Rider.active.rawDriver or Rider.active.driver, Rider.active.id)
    if StageRank(Rider.active.stage) < Rider.STAGE_RANK.summon_accepted then
      Rider.active.stage = "summon_accepted"
    end
    SaveActive()
  end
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
  if tbl[key] then tbl[key] = nil; return false end
  tbl[key] = true
  return true
end

function Rider.ToggleFav(name)
  local k = OS.Key(name)
  if k == "" then return false end
  local res = ToggleMapFlag("favs", k)
  OS.Emit("DRIVERS_CHANGED")
  return res
end

function Rider.ToggleHide(name)
  if OS.Block and type(OS.Block.Toggle) == "function" then
    return OS.Block.Toggle(name, "driver", "", "ride_row")
  end
  return false
end

function Rider.ToggleLetDown(name)
  local k = OS.Key(name)
  if k == "" then return false end
  OS.EnsureDB()
  local tbl = OS.db.rider.letDown
  if type(tbl) ~= "table" then tbl = {}; OS.db.rider.letDown = tbl end
  if tbl[k] then tbl[k] = nil; OS.Emit("DRIVERS_CHANGED"); return false end
  tbl[k] = OS.Epoch()
  OS.Emit("DRIVERS_CHANGED")
  return true
end

function Rider.ClearLetDown(name)
  OS.EnsureDB()
  local tbl = OS.db.rider.letDown
  if type(tbl) ~= "table" then return false end
  if name == nil then OS.db.rider.letDown = {}; OS.Emit("DRIVERS_CHANGED"); return true end
  local k = OS.Key(name)
  if k ~= "" and tbl[k] then tbl[k] = nil; OS.Emit("DRIVERS_CHANGED"); return true end
  return false
end

function Rider.ToggleWatch(dest)
  local _, k = OS.Places.Normalize(dest)
  if k == "" then return false end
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
    -- Exclude readOnly [Chat] rows from marking a destination as covered/open.
    if d.state == "open" and not d.readOnly then
      local pk = d.destKey or (OS.Places.Match(d.dest) and OS.Places.Match(d.dest).key) or OS.Str(d.dest, ""):lower()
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
      gaps[#gaps + 1] = {
        name = item.name,
        key = item.key,
        demand = item.count,
        open = openCount,
        watched = OS.db.rider.watched[item.key] and true or false,
      }
    end
  end
  for key, on in pairs(OS.db.rider.watched or {}) do
    local p = OS.Places.ByKey(key)
    -- Skip stale unknown/short watched tokens (e.g. "th") when demand == 0.
    if on and p and not seen[key] and (openByPlace[key] or 0) == 0 then
      gaps[#gaps + 1] = { name = p.name, key = key, demand = 0, open = 0, watched = true }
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

-- Restore persisted active ride once SavedVariables are migrated & ready.
OS.On("DB_READY", function()
  Rider.RestoreActive()
end)

-- Ride events from AdapterHost (strictly sender-verified against active.driverKey).
OS.On("RIDE_EVENT", function(evt)
  if not Rider.active or type(evt) ~= "table" or evt.id ~= Rider.active.id then
    return
  end
  local a = Rider.active
  local fromKey = OS.Key(evt.from)
  if fromKey == "" or fromKey ~= a.driverKey then
    return
  end

  if evt.kind == "A" then
    local acceptedPrice = math.max(0, math.floor(OS.Num(evt.price, 0)))
    local reqPrice = math.max(0, math.floor(OS.Num(a.requestedPrice, a.price)))
    local maxCap = (OS.db and OS.db.rider and math.floor(OS.Num(OS.db.rider.maxPrice, 0))) or 0
    if (reqPrice > 0 and acceptedPrice > reqPrice) or (reqPrice == 0 and maxCap > 0 and acceptedPrice > maxCap) then
      OS.Print("Warning: " .. a.driver .. " quoted " .. OS.FormatMoney(acceptedPrice)
        .. " (higher than allowed). Request cancelled.")
      OS.AdapterHost.SendCancel(a.adapterId, a.rawDriver or a.driver, a.id)
      ClearRequestTimers()
      Rider.active = nil
      SaveActive()
      OS.Emit("RIDER_CHANGED")
      TryNextQuickBookCandidate()
      return
    end
    ClearRequestTimers()
    quickBookState = nil
    a.status = "accepted"
    if StageRank(a.stage) < Rider.STAGE_RANK.accepted then
      a.stage = "accepted"
    end
    if acceptedPrice > 0 then
      a.price = acceptedPrice
    end
    a.eta = math.max(0, math.floor(OS.Num(evt.eta, 0)))
    SaveActive()
    OS.Print(a.driver .. " accepted your ride (" .. OS.FormatMoney(a.price) .. ").")
  elseif evt.kind == "N" then
    if StageRank(a.stage) >= Rider.STAGE_RANK.summoning then return end
    ClearRequestTimers()
    OS.Print(a.driver .. " declined: " .. OS.Str(evt.reason, "busy") .. ".")
    Rider.active = nil
    Rider.pendingInviteFrom = nil
    Rider.pendingSummon = false
    SaveActive()
    OS.Emit("RIDER_CHANGED")
    TryNextQuickBookCandidate()
    return
  elseif evt.kind == "C" then
    local wasRequested = (a.status == "requested")
    ClearRequestTimers()
    OS.Print(a.driver .. " cancelled the ride.")
    OS.PlayAlert("cancel")
    Rider.active = nil
    Rider.pendingInviteFrom = nil
    Rider.pendingSummon = false
    Rider.pendingSummonFrom = nil
    Rider.pendingSummonExpiresAt = 0
    tradeState.isPeer = false
    SaveActive()
    OS.Emit("RIDER_CHANGED")
    if wasRequested then TryNextQuickBookCandidate() end
    return
  elseif evt.kind == "P" then
    a.queuePos = math.max(0, math.floor(OS.Num(evt.pos, 0)))
    a.eta = math.max(0, math.floor(OS.Num(evt.eta, 0)))
    SaveActive()
  elseif evt.kind == "S" then
    if evt.payee and evt.payee ~= "" then
      a.payee = OS.CleanName(evt.payee)
      AddCrewKey(a, evt.payee)
    end
    if type(evt.crew) == "table" then
      for i = 1, #evt.crew do AddCrewKey(a, evt.crew[i]) end
    elseif type(evt.crew) == "string" and evt.crew ~= "" then
      AddCrewKey(a, evt.crew)
    end
    local nextStage = OS.Str(evt.stage, ""):lower()
    if nextStage == "done" then
      ClearRequestTimers()
      quickBookState = nil
      if StageRank(a.stage) >= Rider.STAGE_RANK.arrived and not a._recorded and OS.RecordRide then
        a._recorded = true
        OS.RecordRide(a)
      end
      a.stage = "done"
      a.status = "done"
      Rider.pendingInviteFrom = nil
      Rider.pendingSummon = false
      Rider.pendingSummonFrom = nil
      Rider.pendingSummonExpiresAt = 0
      tradeState.isPeer = false
      OS.Print("Summon completed with " .. a.driver .. " — rate below or click Finish.")
      SaveActive()
    elseif nextStage == "failed" then
      a.stage = "failed"
      Rider.pendingSummon = false
      Rider.pendingSummonFrom = nil
      Rider.pendingSummonExpiresAt = 0
      SaveActive()
      OS.Print("Summon failed with " .. a.driver .. ".")
    elseif nextStage ~= "" then
      if StageRank(nextStage) >= StageRank(a.stage) or StageRank(a.stage) == 0 then
        a.stage = nextStage
      end
      SaveActive()
    end
  end
  OS.Emit("RIDER_CHANGED")
end)

-- Party invite & summon prompt events.
OS.RegisterEvent("PARTY_INVITE_REQUEST", function(_, sender)
  if OS.IsSecret(sender) then
    return
  end
  local clean = OS.CleanName(sender)
  if Rider.active and IsAuthorizedPeer(Rider.active, sender) then
    Rider.pendingInviteFrom = clean
    OS.PlayAlert("invite")
    OS.EnsureDB()
    local autoOk = (OS.db.rider and OS.db.rider.autoAcceptInvite ~= false)
      and not IsInGroupSafe() and not IsInRaidSafe()
      and not OS.InCombat() and not OS.IsRestricted()
    if autoOk then
      local accepted = Rider.AcceptPendingInvite()
      if accepted then
        OS.Print("Auto-accepted invite from " .. clean .. ".")
        return
      end
    end
    OS.Print("Invite received from " .. clean .. ". Click Accept Invite in OpenSummon.")
    OS.Emit("RIDER_CHANGED")
  end
end)

OS.RegisterEvent("PARTY_INVITE_CANCEL", function()
  if Rider.pendingInviteFrom then
    Rider.pendingInviteFrom = nil
    OS.Emit("RIDER_CHANGED")
  end
end)

OS.RegisterEvent("GROUP_ROSTER_UPDATE", function()
  if Rider.active and (IsInGroupSafe() or IsInRaidSafe()) then
    local inGrp = FindUnitInGroupByKey(Rider.active.driverKey) ~= nil
    if not inGrp and type(Rider.active.crewKeys) == "table" then
      for k, on in pairs(Rider.active.crewKeys) do
        if on and FindUnitInGroupByKey(k) then inGrp = true; break end
      end
    end
    if inGrp then
      Rider.pendingInviteFrom = nil
      if StageRank(Rider.active.stage) < Rider.STAGE_RANK.ingroup then
        Rider.active.stage = "ingroup"
        SaveActive()
      end
      OS.Emit("RIDER_CHANGED")
      return
    end
  end
  if Rider.pendingInviteFrom and (IsInGroupSafe() or IsInRaidSafe()) then
    Rider.pendingInviteFrom = nil
    OS.Emit("RIDER_CHANGED")
  end
end)

OS.RegisterEvent("CONFIRM_SUMMON", function()
  if not Rider.active then
    return
  end
  local summoner = GetSummonSummonerSafe()
  local timeLeft = GetSummonTimeLeftSafe()
  Rider.pendingSummon = true
  Rider.pendingSummonFrom = summoner or Rider.active.driver
  Rider.pendingSummonExpiresAt = (timeLeft and timeLeft > 0) and (OS.Now() + timeLeft) or 0
  OS.PlayAlert("summon")
  OS.Print("Summon ready from " .. Rider.pendingSummonFrom .. "! Click Accept Summon to port to " .. Rider.active.dest .. ".")
  OS.Emit("RIDER_CHANGED")
end)

OS.RegisterEvent("CANCEL_SUMMON", function()
  if Rider.pendingSummon then
    Rider.pendingSummon = false
    Rider.pendingSummonFrom = nil
    Rider.pendingSummonExpiresAt = 0
    OS.Emit("RIDER_CHANGED")
  end
end)

-- Arrival detection: requires summon_accepted (or arrived), guarded by arrivalSent.
local function CheckArrival(event)
  local a = Rider.active
  if not a or a.arrivalSent then
    return
  end
  if StageRank(a.stage) < Rider.STAGE_RANK.summon_accepted then
    return
  end
  local curZone = SafeZoneText()
  local curSubZone = SafeSubZoneText()
  local zoneName = OS.Places.Current()
  if zoneName == "" or not OS.Places.GoesTo(zoneName, a.dest) then
    return
  end
  if event ~= "PLAYER_ENTERING_WORLD"
    and a.fromZone and a.fromZone ~= ""
    and curZone == a.fromZone and curSubZone == (a.fromSubZone or "") then
    return
  end

  a.arrivalSent = true
  if StageRank(a.stage) < Rider.STAGE_RANK.arrived then
    a.stage = "arrived"
  end
  if math.floor(OS.Num(a.price, 0)) <= 0 and not a._recorded and OS.RecordRide then
    a._recorded = true
    OS.RecordRide(a)
  end
  SaveActive()
  OS.AdapterHost.SendLanded(a.adapterId, a.rawDriver or a.driver, a.id)
  OS.PlayAlert("arrived")
  OS.Print("Arrived at " .. a.dest .. "! Remember to pay " .. OS.FormatMoney(a.price) .. " manually via trade.")
  OS.Emit("RIDER_CHANGED")
end

OS.RegisterEvent("ZONE_CHANGED_NEW_AREA", CheckArrival)
OS.RegisterEvent("ZONE_CHANGED", CheckArrival)
OS.RegisterEvent("ZONE_CHANGED_INDOORS", CheckArrival)
OS.RegisterEvent("PLAYER_ENTERING_WORLD", CheckArrival)

-- Read-only rider trade safety (zero automatic trade or money calls).
local function CheckRiderOverpay()
  if not tradeState.open or tradeState.warnedOverpay or not Rider.active then
    return
  end
  local price = math.max(0, math.floor(OS.Num(Rider.active.price, 0)))
  if price <= 0 then
    return
  end
  if type(GetPlayerTradeMoney) ~= "function" then
    return
  end
  local ok, offered = pcall(GetPlayerTradeMoney)
  if not ok or OS.IsSecret(offered) then
    return
  end
  local copper = math.max(0, math.floor(OS.Num(offered, 0)))
  if copper >= price * 3 then
    tradeState.warnedOverpay = true
    OS.Print("Warning: You are offering " .. OS.FormatMoney(copper)
      .. " — 3x or more above the agreed " .. OS.FormatMoney(price) .. "!")
  end
end

OS.RegisterEvent("TRADE_SHOW", function()
  tradeState.open = false
  tradeState.partner = nil
  tradeState.partnerKey = ""
  tradeState.isPeer = false
  tradeState.warnedOverpay = false

  local a = Rider.active
  if not a then
    return
  end
  local nm, realm = SafeUnitName("NPC")
  local full = nm and (realm and (nm .. "-" .. realm) or nm) or ""
  local clean = OS.CleanName(full)
  local key = OS.Key(full)
  local isPeer = (key ~= "" and IsAuthorizedPeer(a, full))

  tradeState.open = true
  tradeState.partner = clean ~= "" and clean or "unknown player"
  tradeState.partnerKey = key
  tradeState.isPeer = isPeer

  if not isPeer then
    OS.Print("Warning: Trading " .. tradeState.partner .. ", who is NOT your driver (" .. a.driver .. ") or listed crew!")
  else
    OS.Print("Trade opened with " .. tradeState.partner .. ". Agreed price: " .. OS.FormatMoney(a.price) .. " (pay manually).")
  end
end)

OS.RegisterEvent("TRADE_MONEY_CHANGED", CheckRiderOverpay)
OS.RegisterEvent("PLAYER_TRADE_MONEY", CheckRiderOverpay)
OS.RegisterEvent("TRADE_ACCEPT_UPDATE", CheckRiderOverpay)

OS.RegisterEvent("TRADE_CLOSED", function()
  tradeState.open = false
end)

OS.RegisterEvent("UI_INFO_MESSAGE", function(_, arg1, arg2)
  local completeMsg = OS.Plain(_G.ERR_TRADE_COMPLETE)
  if type(completeMsg) ~= "string" or completeMsg == "" then
    completeMsg = "Trade complete."
  end
  local msgText = nil
  if type(arg2) == "string" and not OS.IsSecret(arg2) then
    msgText = arg2
  elseif type(arg1) == "string" and not OS.IsSecret(arg1) then
    msgText = arg1
  end
  if msgText == completeMsg and Rider.active and tradeState.isPeer then
    if StageRank(Rider.active.stage) < Rider.STAGE_RANK.paid then
      Rider.active.stage = "paid"
      if not Rider.active._recorded and OS.RecordRide then
        Rider.active._recorded = true
        OS.RecordRide(Rider.active)
      end
      SaveActive()
      OS.Print("Payment trade completed with " .. (tradeState.partner or Rider.active.driver) .. ".")
      OS.Emit("RIDER_CHANGED")
    end
  end
end)

function Rider.RateActive(stars)
  local a = Rider.active
  local st = math.floor(OS.Num(stars, 0))
  if not a or a.rated or st < 1 or st > 5 then return false end
  a.stars = st
  a.rated = true
  if OS.RecordRating then OS.RecordRating(a.rawDriver or a.driver, st, "given") end
  if OS.UpdateRideStars then OS.UpdateRideStars(a.id, st) end
  if OS.AdapterHost and OS.AdapterHost.SendRating then
    OS.AdapterHost.SendRating(a.adapterId, a.rawDriver or a.driver, a.id, st)
  end
  SaveActive()
  OS.Print("Rated " .. a.driver .. " " .. st .. "/5 stars (saved locally).")
  OS.Emit("RIDER_CHANGED")
  return true
end

function Rider.ThankAndLeave()
  local a = Rider.active
  if not a then return false end
  OS.EnsureDB()
  if OS.db.rider.autoThank ~= false and not a.thanked then
    local chat = OS.AdapterHost and OS.AdapterHost.Get("chat")
    if chat and chat.SendWhisperSafe then
      local tpl = OS.Str(OS.db.rider.thanksText, "Thanks for the summon!")
      local msg = OS.FormatTemplate(tpl, { driver = a.driver, dest = a.dest, price = a.price }, 180)
      if msg ~= "" then
        local okW = chat.SendWhisperSafe(a.rawDriver or a.driver, msg)
        if okW then a.thanked = true end
      end
    end
  end
  if IsTestMode() then
    LeavePartySafe()
  elseif IsInGroupSafe() or IsInRaidSafe() then
    local okL, errL = Rider.LeavePartyClicked()
    if not okL and errL == "restricted" then
      OS.Print("Finish combat before leaving party.")
      SaveActive()
      OS.Emit("RIDER_CHANGED")
      return false, "restricted"
    end
  end
  if StageRank(a.stage) >= Rider.STAGE_RANK.arrived and not a._recorded and OS.RecordRide then
    a._recorded = true
    OS.RecordRide(a)
  end
  Rider.EndRide()
  OS.Emit("RIDER_CHANGED")
  return true
end

-- Ride Request / Bounty (30m TTL, 5m re-sends up to 6 sends, min 60s gap).
local function HasOpenDriverForPlace(placeOrKey)
  if not OS.AdapterHost or type(OS.AdapterHost.GetDrivers) ~= "function" then
    return false
  end
  local _, targetKey = OS.Places.Normalize(placeOrKey)
  if targetKey == "" then
    return false
  end
  local selfKey = OS.Key(OS.PlayerName())
  local list = OS.AdapterHost.GetDrivers("", false, 0)
  for i = 1, #list do
    local d = list[i]
    local seatsOk = (d.seats == nil) or (OS.Num(d.seats, 1) > 0)
    if not d.readOnly and d.state == "open" and seatsOk and d.key ~= selfKey then
      local dk = d.destKey
      if not dk or dk == "" then _, dk = OS.Places.Normalize(d.dest) end
      if dk == targetKey or OS.Places.GoesTo(d.dest, placeOrKey) then
        return true
      end
    end
  end
  return false
end

function Rider.GetRideBounty()
  OS.EnsureDB()
  local b = OS.db.rider and OS.db.rider.bounty
  if type(b) ~= "table" or OS.Str(b.place, "") == "" then
    return nil
  end
  local nowEpoch = OS.Epoch()
  local at = math.floor(OS.Num(b.at, 0))
  local elapsed = math.max(0, nowEpoch - at)
  if at <= 0 or elapsed >= BOUNTY_TTL then
    OS.db.rider.bounty = nil
    OS.Emit("DEMAND_CHANGED")
    return nil
  end
  b.minsLeft = math.max(1, math.ceil((BOUNTY_TTL - elapsed) / 60))
  return b
end

function Rider.CancelRideBounty(reason)
  OS.EnsureDB()
  local b = OS.db.rider and OS.db.rider.bounty
  if type(b) ~= "table" or OS.Str(b.place, "") == "" then
    if OS.db.rider then OS.db.rider.bounty = nil end
    return false
  end
  local place = OS.Sanitize(b.place, 32)
  local prevSends = math.floor(OS.Num(b.sends, 0))
  OS.db.rider.bounty = nil
  if prevSends > 0 then
    if IsTestMode() then
      OS.Print("[Test Mode] Cancelled ride request for " .. place .. ".")
    elseif OS.AdapterHost and type(OS.AdapterHost.BroadcastBounty) == "function" then
      OS.AdapterHost.BroadcastBounty(place, 0, 1)
    end
  end
  if reason == "driver_available" then
    OS.Print("An open driver is now available for " .. place .. " — ride request cancelled.")
  end
  OS.Emit("DEMAND_CHANGED")
  return true
end

function Rider.RequestRideBounty(place, copper)
  OS.EnsureDB()
  local p = OS.Places and ((type(OS.Places.Match) == "function" and OS.Places.Match(place))
    or (type(OS.Places.ByKey) == "function" and OS.Places.ByKey(place))) or nil
  if not p then
    OS.Print("Choose a known destination to request a ride.")
    return false, "invalid_place"
  end
  local placeName = OS.Sanitize(p.name, 32)
  local placeKey = p.key
  if placeName == "" then
    return false, "invalid_place"
  end

  local rawCopper = (copper ~= nil and not OS.IsSecret(copper)) and tonumber(copper) or nil
  local amount = BOUNTY_DEFAULT_COPPER
  if rawCopper ~= nil and rawCopper == rawCopper and rawCopper > 0 then
    amount = math.max(BOUNTY_MIN_COPPER, math.min(BOUNTY_MAX_COPPER, math.floor(rawCopper)))
  end

  local nowEpoch = OS.Epoch()
  local prev = Rider.GetRideBounty()
  if prev and OS.Num(prev.sends, 0) > 0 then
    local gap = nowEpoch - math.floor(OS.Num(prev.lastAt, 0))
    if gap >= 0 and gap < BOUNTY_MIN_GAP then
      local waitSecs = BOUNTY_MIN_GAP - gap
      OS.Print("Please wait " .. waitSecs .. "s before sending another ride request.")
      return false, "cooldown", waitSecs
    end
    if prev.placeKey ~= placeKey and not IsTestMode()
      and OS.AdapterHost and type(OS.AdapterHost.BroadcastBounty) == "function" then
      OS.AdapterHost.BroadcastBounty(prev.place, 0, 1)
    end
  end

  local minsLeft = math.floor(BOUNTY_TTL / 60)
  local b = {
    place = placeName,
    placeKey = placeKey,
    copper = amount,
    at = nowEpoch,
    sends = 0,
    lastAt = 0,
    minsLeft = minsLeft,
    _testMode = IsTestMode() or nil,
  }
  OS.db.rider.bounty = b

  if IsTestMode() then
    b.sends = 1
    b.lastAt = nowEpoch
    OS.Print("[Test Mode] Ride request saved locally: " .. placeName .. " for " .. OS.FormatMoney(amount) .. ".")
  elseif OS.AdapterHost and type(OS.AdapterHost.BroadcastBounty) == "function" then
    local sent = OS.AdapterHost.BroadcastBounty(placeName, amount, minsLeft)
    if sent and sent > 0 then
      b.sends = 1
      b.lastAt = nowEpoch
    end
    OS.Print("Requested a ride to " .. placeName .. " (" .. OS.FormatMoney(amount) .. ").")
  end

  OS.Emit("DEMAND_CHANGED")
  return true, b
end

OS.On("DRIVERS_CHANGED", function()
  local b = Rider.GetRideBounty()
  if b and HasOpenDriverForPlace(b.placeKey or b.place) then
    Rider.CancelRideBounty("driver_available")
  end
end)

OS.Every(60, function()
  if IsTestMode() then
    return
  end
  local b = Rider.GetRideBounty()
  if not b then
    return
  end
  if HasOpenDriverForPlace(b.placeKey or b.place) then
    Rider.CancelRideBounty("driver_available")
    return
  end
  local sends = math.floor(OS.Num(b.sends, 0))
  if sends >= BOUNTY_MAX_SENDS then
    return
  end
  local nowEpoch = OS.Epoch()
  local gap = nowEpoch - math.floor(OS.Num(b.lastAt, 0))
  local minGap = (sends == 0) and BOUNTY_MIN_GAP or BOUNTY_RESEND_GAP
  if gap >= minGap and OS.AdapterHost and type(OS.AdapterHost.BroadcastBounty) == "function" then
    local elapsed = math.max(0, nowEpoch - math.floor(OS.Num(b.at, nowEpoch)))
    local minsLeft = math.max(1, math.ceil((BOUNTY_TTL - elapsed) / 60))
    local sent = OS.AdapterHost.BroadcastBounty(b.place, b.copper, minsLeft)
    if sent and sent > 0 then
      b.sends = sends + 1
      b.lastAt = nowEpoch
      b.minsLeft = minsLeft
      OS.Emit("DEMAND_CHANGED")
    end
  end
end)

function Rider.NextButtonPlan(selectedDriver)
  local a = Rider.active
  if a then
    local rank = StageRank(a.stage)
    local price = math.floor(OS.Num(a.price, 0))
    if Rider.pendingSummon then
      return { kind = "summon", title = "Accept Summon to " .. OS.TruncUtf8(a.dest, 22), sub = "Click to teleport now", enabled = true }
    end
    if Rider.pendingInviteFrom then
      return { kind = "invite", title = "Accept Invite from " .. OS.TruncUtf8(a.driver, 22), sub = "Click to join summoning group", enabled = true }
    end
    if a.stage == "arrived" and price > 0 then
      local payee = (a.payee and a.payee ~= "") and a.payee or a.driver
      return { kind = "trade", title = "Open Trade with " .. OS.TruncUtf8(payee, 18) .. " (" .. OS.FormatMoney(a.price) .. ")", sub = "Click to open trade & pay manually", enabled = true }
    end
    if rank >= Rider.STAGE_RANK.paid or (a.stage == "arrived" and price <= 0) then
      local lbl = a.thanked and "Finish Ride" or ("Thank " .. OS.TruncUtf8(a.driver, 18) .. " & Leave")
      return { kind = "thanks", title = lbl, sub = "Rate your ride above or click to finish", enabled = true }
    end
    if a.stage == "summon_accepted" then
      return { kind = "wait", title = "Teleporting to " .. OS.TruncUtf8(a.dest, 22), sub = "Arriving shortly", enabled = false }
    end
    if a.stage == "failed" then
      return { kind = "wait", title = "Summon failed - waiting retry", sub = OS.Str(a.driver, "Driver") .. " will retry or click Cancel above", enabled = false }
    end
    if a.stage == "ingroup" or rank >= Rider.STAGE_RANK.summoning then
      return { kind = "wait", title = "In group - waiting for portal...", sub = OS.Str(a.driver, "Driver") .. " is preparing your summon", enabled = false }
    end
    local qTxt = OS.Num(a.queuePos, 0) > 0 and ("Q#" .. math.floor(a.queuePos) .. " - ") or ""
    return { kind = "wait", title = "Waiting for " .. OS.TruncUtf8(a.driver, 20) .. "'s invite...", sub = qTxt .. "click Cancel above to switch", enabled = false }
  end
  return { kind = "quickride_menu", title = "Quick Ride Summons", sub = "Select bookings with fair drivers", enabled = true }
end
