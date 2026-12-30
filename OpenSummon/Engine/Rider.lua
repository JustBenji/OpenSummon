-- OpenSummon: Engine/Rider.lua
local _, OS = ...
local Rider = {}
OS.Rider = Rider
local Host, Places, FS = OS.AdapterHost, OS.Places, OS.FairSort
local floor, max, min = math.floor, math.max, math.min

local ACTIVE_TTL, RESEND_DELAY, TIMEOUT_DELAY = 600, 8, 40
local QUICKBOOK_MAX_TRIES, QR_TIMEOUT_DELAY, QR_MAX_TRIES = 3, 6, 5
local FREE_QR_COOLDOWN_TTL, CANCEL_TTL, MAX_CANCELS = 600, 180, 16
local BOUNTY_MIN_COPPER, BOUNTY_MAX_COPPER, BOUNTY_DEFAULT_COPPER = 5000, 500000, 10000
local BOUNTY_TTL, BOUNTY_RESEND_GAP, BOUNTY_MIN_GAP, BOUNTY_MAX_SENDS = 1800, 300, 60, 6

local SR = { queued = 1, accepted = 2, invited = 3, ingroup = 4, summoning = 5, portal = 6, summon_accepted = 7, arrived = 8, paid = 9, done = 10 }
Rider.STAGE_RANK = SR
Rider.active, Rider.pendingInviteFrom, Rider.pendingSummon, Rider.pendingSummonFrom = nil, nil, false, nil

local resendTmr, timeoutTmr, arrTmr, qb = nil, nil, nil, nil
local defLeave, cancels = false, {}
local tr = { open = false, partner = nil, isPeer = false, wOver = false, wStr = false, offered = 0, closedAt = 0 }
local COURTYARDS = { ["aq20"] = "aq", ["aq40"] = "aq", ["molten core"] = "brm", ["blackwing lair"] = "brm", ["blackrock depths"] = "brm", ["blackrock spire"] = "brm" }

local function IsFn(f) return type(f) == "function" end
local function PosInt(v, cap)
  local n = max(0, floor(OS.Num(v, 0)))
  return (cap and n > cap) and cap or n
end
local function Rank(s) return SR[OS.Str(s, ""):lower()] or 0 end
local function BoolCall(fn, ...)
  if not IsFn(fn) then return false end
  local ok, r = pcall(fn, ...)
  return (ok and not OS.IsSecret(r) and r) and true or false
end
local function InGrp() return BoolCall(IsInGroup) end
local function InRaid() return BoolCall(IsInRaid) end
local function ZoneTxt()
  if IsFn(GetRealZoneText) then local ok, z = pcall(GetRealZoneText); if ok then return OS.Str(z, "") end end
  return ""
end
local function SubZoneTxt()
  if IsFn(GetSubZoneText) then local ok, z = pcall(GetSubZoneText); if ok then return OS.Str(z, "") end end
  return ""
end
local function UnitNm(u)
  if not IsFn(UnitName) then return nil, nil end
  local ok, nm, rm = pcall(UnitName, u)
  if not ok or OS.IsSecret(nm) or type(nm) ~= "string" or nm == "" then return nil, nil end
  return nm, (not OS.IsSecret(rm) and type(rm) == "string" and rm ~= "") and rm or nil
end
local function GrpCount()
  local n = 40
  if IsFn(GetNumGroupMembers) then
    local ok, c = pcall(GetNumGroupMembers)
    if ok and not OS.IsSecret(c) and type(c) == "number" and c > 0 and c <= 40 then n = floor(c) end
  end
  return n
end
local function MatchUnit(pfx, cnt, key)
  for i = 1, cnt do
    local tok = pfx .. i
    local nm, rm = UnitNm(tok)
    if nm and OS.Key(rm and (nm .. "-" .. rm) or nm) == key then return tok end
  end
end
local function FindGrpUnit(key)
  if not key or key == "" then return nil end
  if InRaid() then local t = MatchUnit("raid", GrpCount(), key); if t then return t end end
  return MatchUnit("party", 4, key)
end
local function CharKey()
  local p, r = OS.Key(OS.PlayerName()), OS.PlayerRealm():lower()
  return (p == "" and "default" or p) .. "@" .. r
end
local function SummonLeft()
  local fn = (type(C_SummonInfo) == "table" and C_SummonInfo.GetSummonConfirmTimeLeft) or GetSummonConfirmTimeLeft
  if not IsFn(fn) then return nil end
  local ok, t = pcall(fn)
  return (ok and not OS.IsSecret(t) and type(t) == "number") and t or nil
end
local function SummonWho()
  local fn = (type(C_SummonInfo) == "table" and C_SummonInfo.GetSummonConfirmSummoner) or GetSummonConfirmSummoner
  if not IsFn(fn) then return nil end
  local ok, nm = pcall(fn)
  return (ok and not OS.IsSecret(nm) and type(nm) == "string" and nm ~= "") and OS.CleanName(nm) or nil
end
local function ClearSummon() Rider.pendingSummon, Rider.pendingSummonFrom = false, nil end
local function HydrateSummon()
  local a = Rider.active
  if not a or Rank(a.stage) >= SR.summon_accepted then return false end
  local tl = SummonLeft()
  if tl and tl > 0 then Rider.pendingSummon, Rider.pendingSummonFrom = true, SummonWho() or a.driver; return true end
  return false
end
local function ClearPending(clrTr)
  Rider.pendingInviteFrom = nil; ClearSummon()
  if clrTr then tr.isPeer, tr.offered = false, 0 end
end
local function StopResend() if resendTmr and IsFn(resendTmr.Cancel) then resendTmr.Cancel() end; resendTmr = nil end
local function StopArrTmr() if arrTmr and IsFn(arrTmr.Cancel) then arrTmr.Cancel() end; arrTmr = nil end
local function ClearTimers() StopResend(); if timeoutTmr and IsFn(timeoutTmr.Cancel) then timeoutTmr.Cancel() end; timeoutTmr = nil end

local TryNextCand, ArmTimeout, DropQbCache, CheckArrival, SaveAct, TryAutoLeave

local function FreeCdMap(nowE)
  OS.EnsureDB()
  local tbl = OS.db.rider.freeCooldown
  if type(tbl) ~= "table" then tbl = {}; OS.db.rider.freeCooldown = tbl; return tbl, nil end
  local soon = nil
  for k, exp in pairs(tbl) do
    local e = PosInt(exp)
    if e <= nowE then tbl[k] = nil elseif not soon or e < soon then soon = e end
  end
  return tbl, soon
end
local function IsFreeQr(a) return a ~= nil and a.isQuickRide == true and PosInt(a.price) == 0 end
local function SetFreeCd(a)
  if not IsFreeQr(a) or not a.driverKey or a.driverKey == "" then return end
  OS.EnsureDB()
  if type(OS.db.rider.freeCooldown) ~= "table" then OS.db.rider.freeCooldown = {} end
  OS.db.rider.freeCooldown[a.driverKey] = OS.Epoch() + FREE_QR_COOLDOWN_TTL
  DropQbCache()
end
local function ClearFreeCd(a)
  if not a or not a.driverKey or a.driverKey == "" then return end
  local t = OS.db and OS.db.rider and OS.db.rider.freeCooldown
  if type(t) == "table" and t[a.driverKey] ~= nil then t[a.driverKey] = nil; DropQbCache() end
end
local function FreeExhausted(destOrKey)
  DropQbCache()
  local _, dk = Places.Normalize(destOrKey)
  if dk ~= "" then
    local list = Rider.GetQuickBookLocations()
    for i = 1, #list do
      local loc = list[i]
      if loc.key == dk then
        if loc.qrAvailable and not loc.qrIsFree and loc.qrPrice and loc.qrPrice > 0 then
          OS.Print("Free Quick Ride unavailable — paid Quick Ride is " .. OS.FormatMoney(loc.qrPrice) .. " (click again to book)")
        end
        break
      end
    end
  end
  OS.Emit("DRIVERS_CHANGED")
end
local function SendCancelRec(a)
  if not a or not a.id or not a.driverKey then return end
  local tgt = a.rawDriver or a.driver
  local ok = Host.SendCancel(a.adapterId, tgt, a.id) and true or false
  local now, cnt, oldId, oldTs = OS.Now(), 0, nil, nil
  for id, rc in pairs(cancels) do
    if (now - rc.ts) > CANCEL_TTL then cancels[id] = nil
    else cnt = cnt + 1; if not oldTs or rc.ts < oldTs then oldId, oldTs = id, rc.ts end end
  end
  if cnt >= MAX_CANCELS and oldId and not cancels[a.id] then cancels[oldId] = nil end
  cancels[a.id] = { id = a.id, adapterId = a.adapterId, target = tgt, driverKey = a.driverKey, sent = ok, retries = 0, lastRetryAt = ok and now or 0, ts = now }
end
local function RetryCancel(rc, now)
  if Host.SendCancel(rc.adapterId, rc.target, rc.id) then rc.sent, rc.retries, rc.lastRetryAt = true, rc.retries + 1, now end
end
local function FailActive(a, failover, wp, hs)
  local wasFree, dest = IsFreeQr(a), a.dest
  SetFreeCd(a); ClearTimers(); StopArrTmr()
  Rider.active = nil; ClearPending(true); SaveAct()
  if wp then TryAutoLeave(wp, hs) end
  OS.Emit("RIDER_CHANGED")
  if failover then
    if qb then TryNextCand() elseif wasFree then FreeExhausted(dest) end
  else
    qb = nil; if wasFree then FreeExhausted(dest) end
  end
end

local function CopyActive(a)
  local crew = {}
  if type(a.crewKeys) == "table" then for k, v in pairs(a.crewKeys) do if v then crew[k] = true end end end
  return {
    id = a.id, driver = a.driver, rawDriver = a.rawDriver or a.driver, driverKey = a.driverKey,
    adapterId = a.adapterId, dest = a.dest, destMapID = PosInt(a.destMapID),
    price = a.price, requestedPrice = a.requestedPrice or a.price, maxPrice = a.maxPrice,
    priceVerified = a.priceVerified and true or false, paid = a.paid and true or false,
    status = a.status, stage = a.stage, queuePos = a.queuePos or 0, eta = a.eta or 0,
    epochTs = a.epochTs or OS.Epoch(), expiresAt = OS.Epoch() + ACTIVE_TTL,
    resent = a.resent and true or false, arrivalSent = a.arrivalSent and true or false,
    fromZone = a.fromZone or "", fromSubZone = a.fromSubZone or "",
    payee = a.payee, stars = a.stars, rated = a.rated and true or false,
    thanked = a.thanked and true or false, isQuickRide = a.isQuickRide and true or false,
    startedInGroup = a.startedInGroup and true or false, _recorded = a._recorded and true or false, crewKeys = crew,
  }
end

SaveAct = function()
  OS.EnsureDB()
  if type(OS.db.rider.activeByChar) ~= "table" then OS.db.rider.activeByChar = {} end
  local ck = CharKey()
  if Rider.active then Rider.active.expiresAt = OS.Epoch() + ACTIVE_TTL; OS.db.rider.activeByChar[ck] = CopyActive(Rider.active)
  else OS.db.rider.activeByChar[ck] = nil end
end

function Rider.RestoreActive()
  OS.EnsureDB()
  if type(OS.db.rider.activeByChar) ~= "table" then OS.db.rider.activeByChar = {}; return nil end
  local nowE = OS.Epoch()
  for k, e in pairs(OS.db.rider.activeByChar) do
    if type(e) ~= "table" or nowE > OS.Num(e.expiresAt, 0) or e.stage == "done" then OS.db.rider.activeByChar[k] = nil end
  end
  local sv = OS.db.rider.activeByChar[CharKey()]
  if type(sv) == "table" and sv.id and sv.driverKey then
    local lim, el = sv.isQuickRide and QR_TIMEOUT_DELAY or TIMEOUT_DELAY, max(0, nowE - OS.Num(sv.epochTs, nowE))
    if sv.status == "requested" and Rank(sv.stage) < SR.accepted and el > lim then OS.db.rider.activeByChar[CharKey()] = nil; return nil end
    local r = CopyActive(sv)
    r.ts, r.expiresAt = OS.Now(), OS.Num(sv.expiresAt, nowE + ACTIVE_TTL)
    if r.status == "requested" and Rank(r.stage) >= SR.accepted then r.status = "accepted" end
    ClearTimers(); Rider.active = r
    if r.status == "requested" then ArmTimeout(r.id, max(1, lim - el), r.isQuickRide) end
    HydrateSummon(); OS.Emit("RIDER_CHANGED"); return Rider.active
  end
  return nil
end

local function AddCrewKey(a, raw)
  if not a or not raw then return end
  local k = OS.Key(raw)
  if k == "" or k == a.driverKey then return end
  if type(a.crewKeys) ~= "table" then a.crewKeys = {} end
  if a.crewKeys[k] then return end
  local n = 0; for _ in pairs(a.crewKeys) do n = n + 1 end
  if n < 6 then a.crewKeys[k] = true end
end
local function IsPeer(a, nm)
  if not a then return false end
  local k = OS.Key(nm)
  return k ~= "" and (k == a.driverKey or (type(a.crewKeys) == "table" and a.crewKeys[k] and true or false))
end
local function ScanPeers(a, pfx, cnt)
  for i = 1, cnt do
    local nm, rm = UnitNm(pfx .. i)
    if nm and IsPeer(a, rm and (nm .. "-" .. rm) or nm) then return true end
  end
  return false
end
local function PeerInGroup(a)
  if not a or not (InGrp() or InRaid()) then return false end
  if InRaid() and ScanPeers(a, "raid", GrpCount()) then return true end
  return ScanPeers(a, "party", 4)
end
local function DoLeaveParty()
  if OS.IsTestMode() then
    if OS.TestMode and IsFn(OS.TestMode.SimulateLeave) then return OS.TestMode.SimulateLeave() end
    OS.Print("[Test Mode] Simulated leaving party."); return true
  end
  if OS.IsRestricted() then return false, "restricted" end
  if type(C_PartyInfo) == "table" and IsFn(C_PartyInfo.LeaveParty) then return pcall(C_PartyInfo.LeaveParty) and true or false
  elseif IsFn(LeaveParty) then return pcall(LeaveParty) and true or false end
  return false, "unavailable"
end
TryAutoLeave = function(wasPeer, hadSummon)
  if not wasPeer or not (OS.db and OS.db.rider and OS.db.rider.autoLeaveOnCancel) or not (InGrp() or InRaid()) then return end
  if hadSummon then
    local cfn = (type(C_SummonInfo) == "table" and C_SummonInfo.CancelSummon) or CancelSummon
    if IsFn(cfn) then pcall(cfn) end
    if IsFn(StaticPopup_Hide) then pcall(StaticPopup_Hide, "CONFIRM_SUMMON") end
    OS.After(0.2, function()
      if not Rider.active and (InGrp() or InRaid()) then
        local ok, err = DoLeaveParty(); if not ok and err == "restricted" then defLeave = true end
      end
    end)
    return
  end
  local ok, err = DoLeaveParty(); if not ok and err == "restricted" then defLeave = true end
end
local function CancelActive(autoLeave)
  ClearTimers(); StopArrTmr()
  local a = Rider.active
  if not a then return false end
  local wasPeer, hadSummon = autoLeave and PeerInGroup(a) or false, Rider.pendingSummon
  local wasFree = IsFreeQr(a) and Rank(a.stage) < SR.arrived
  if wasFree then SetFreeCd(a) end
  SendCancelRec(a); Rider.active = nil; ClearPending(true); SaveAct()
  if autoLeave then TryAutoLeave(wasPeer, hadSummon) end
  OS.Emit("RIDER_CHANGED")
  if autoLeave and wasFree then OS.Emit("DRIVERS_CHANGED") end
  return true
end

ArmTimeout = function(reqId, delay, isQr)
  if timeoutTmr and IsFn(timeoutTmr.Cancel) then timeoutTmr.Cancel() end
  timeoutTmr = OS.After(delay, function()
    local a = Rider.active
    if not a or a.id ~= reqId or a.status ~= "requested" then return end
    OS.Print(isQr and (a.driver .. " did not accept Quick Ride in time.") or (a.driver .. " did not reply within " .. TIMEOUT_DELAY .. "s."))
    SendCancelRec(a); FailActive(a, true)
  end)
end
local function ArmTimers(reqId, ref, req)
  ClearTimers()
  local isQr = (req and req.isQuickRide) and true or false
  if not isQr then
    resendTmr = OS.After(RESEND_DELAY, function()
      local a = Rider.active
      if not a or a.id ~= reqId or a.status ~= "requested" or a.resent then return end
      a.resent = true; SaveAct(); Host.SendRequest(ref, req)
    end)
  end
  ArmTimeout(reqId, isQr and QR_TIMEOUT_DELAY or TIMEOUT_DELAY, isQr)
end

function Rider.BookDriver(driver, internalFallback, opts)
  if type(driver) ~= "table" or not driver.name then return false, "invalid" end
  opts = type(opts) == "table" and opts or {}
  if driver.readOnly then OS.Print(driver.name .. " is a [Chat] listing. Use Whisper to contact manually."); return false, "readonly" end
  if driver.state == "paused" then return false, "paused" end
  local raw = OS.FullName(driver.name)
  local dk, sk = OS.Key(raw), OS.Key(OS.PlayerName())
  if dk == "" or (sk ~= "" and dk == sk) then OS.Print("You cannot book yourself."); return false, "self" end
  if OS.Block and OS.Block.IsBlocked(raw, "driver") then OS.Print(OS.CleanName(raw) .. " is on your blocklist."); return false, "blocked" end
  if OS.PlayerIsDead() then OS.Print("Cannot book a summon while dead or ghost."); return false, "dead" end
  if OS.InCombat() or OS.IsRestricted() then OS.Print("Cannot book a summon while in combat or restricted."); return false, "combat" end
  local inGrp = InGrp() or InRaid()
  local startedInGrp = inGrp and (FindGrpUnit(dk) ~= nil)
  if inGrp and not startedInGrp then OS.Print("Leave your current group before booking a summon with another driver."); return false, "in_group" end
  if not internalFallback then qb = nil end
  defLeave = false
  if Rider.active then CancelActive(false) end
  local isQr = opts.isQuickRide and true or false
  local reqP = PosInt((isQr and opts.overridePrice ~= nil) and opts.overridePrice or driver.price)
  local req = { id = OS.NewId(), dest = driver.dest or "", price = reqP, isQuickRide = isQr }
  local ok, adId = Host.SendRequest(driver, req)
  if not ok then return false, "send_failed" end
  local now, nowE = OS.Now(), OS.Epoch()
  Rider.active = {
    id = req.id, driver = OS.CleanName(raw), rawDriver = raw, driverKey = dk,
    adapterId = adId or driver.adapterId or "native", dest = req.dest, destMapID = PosInt(driver.mapID),
    price = req.price, requestedPrice = req.price, maxPrice = opts.maxAcceptedPrice ~= nil and PosInt(opts.maxAcceptedPrice) or nil,
    priceVerified = false, paid = false, isQuickRide = isQr, startedInGroup = startedInGrp,
    status = "requested", stage = "queued", queuePos = 0, eta = 0, ts = now, epochTs = nowE, expiresAt = nowE + ACTIVE_TTL,
    resent = false, arrivalSent = false, fromZone = ZoneTxt(), fromSubZone = SubZoneTxt(), crewKeys = {},
  }
  OS.EnsureDB()
  if Rider.GetRideBounty() then Rider.CancelRideBounty("booked") end
  SaveAct()
  ArmTimers(req.id, { name = raw, rawName = raw, adapterId = Rider.active.adapterId, sources = driver.sources }, req)
  OS.Emit("RIDER_CHANGED")
  if OS.IsTestMode() and OS.TestMode and IsFn(OS.TestMode.OnRiderBook) then pcall(OS.TestMode.OnRiderBook, driver, req.dest, req.price, isQr) end
  return true, Rider.active
end

local function StartSeqBook(cands, opts)
  opts = type(opts) == "table" and opts or {}
  local maxT, maxP, isQr, pool = opts.maxTries or QUICKBOOK_MAX_TRIES, opts.maxAcceptedPrice, opts.isQuickRide and true or false, {}
  for i = 1, #cands do
    local c = cands[i]
    local cp = isQr and OS.Num(opts.overridePrice, c.price) or OS.Num(c.price, 0)
    if maxP == nil or (cp <= maxP and (isQr or maxP == 0 or cp > 0)) then pool[#pool + 1] = c end
  end
  if #pool == 0 then qb = nil; return false, "none" end
  qb = { cands = pool, idx = 0, tries = 0, maxT = maxT, opts = opts, destKey = opts.exactDestKey, maxP = maxP }
  for i = 1, #pool do
    if qb.tries >= maxT then break end
    qb.idx = i
    local ok, res = Rider.BookDriver(pool[i], true, opts)
    if ok then qb.tries = qb.tries + 1; return true, res end
    if res == "dead" or res == "combat" or res == "in_group" then qb = nil; return false, res end
  end
  qb = nil; if opts.isFreeQr then FreeExhausted(opts.exactDestKey) end
  return false, "send_failed"
end

TryNextCand = function()
  if not qb or type(qb.cands) ~= "table" then return false end
  local opts, maxP, dk, maxT = qb.opts or {}, qb.maxP, qb.destKey, qb.maxT or QUICKBOOK_MAX_TRIES
  if (qb.tries or 0) >= maxT then qb = nil; if opts.isFreeQr then FreeExhausted(dk) end; return false, "exhausted" end
  local liveList, liveByKey = Host.GetDrivers("", false), {}
  for i = 1, #liveList do local d = liveList[i]; if d then local k = OS.Key(d.key or d.name); if k ~= "" then liveByKey[k] = d end end end
  local nowE = OS.Epoch()
  local freeCd = opts.isFreeQr and FreeCdMap(nowE) or nil
  while qb.idx < #qb.cands and (qb.tries or 0) < maxT do
    qb.idx = qb.idx + 1
    local c = qb.cands[qb.idx]
    local ck = OS.Key(c.key or c.name)
    local lv = liveByKey[ck]
    if lv and not lv.readOnly and lv.state == "open" and (lv.seats == nil or OS.Num(lv.seats, 1) > 0) then
      local lp = PosInt(lv.price)
      local qrOk = (not opts.isQuickRide) or (lv.quickRide == true and OS.Num(lv.queue, 0) == 0 and ((opts.isFreeQr and lp == 0 and ((freeCd and freeCd[ck]) or 0) <= nowE) or (not opts.isFreeQr and lp > 0)))
      local cp = opts.isQuickRide and OS.Num(opts.overridePrice, lp) or lp
      local lk = lv.destKey; if not lk or lk == "" then _, lk = Places.Normalize(lv.dest) end
      if qrOk and (not dk or lk == dk) and (maxP == nil or (cp <= maxP and (opts.isQuickRide or maxP == 0 or cp > 0))) then
        local ok, res = Rider.BookDriver(lv, true, opts)
        if ok then qb.tries = (qb.tries or 0) + 1; OS.Print("Trying next driver: " .. lv.name .. "."); return true, res end
        if res == "dead" or res == "combat" or res == "in_group" then qb = nil; return false, res end
      end
    end
  end
  qb = nil; if opts.isFreeQr then FreeExhausted(dk) end
  return false, "exhausted"
end

local qbCache = { entries = {}, count = 0 }
local function ResetQbCache(v, h, sk, fac, ldE, cdE)
  qbCache.ver, qbCache.hour, qbCache.selfKey, qbCache.faction, qbCache.nextLdExp, qbCache.nextFreeCdExp = v, h, sk, fac, ldE, cdE
  qbCache.entries, qbCache.count = {}, 0
end
DropQbCache = function() ResetQbCache(nil, nil, nil, nil, nil, nil) end
for _, ev in ipairs({ "DRIVERS_CHANGED", "BLOCKLIST_CHANGED", "TESTMODE_CHANGED", "DB_READY" }) do OS.On(ev, DropQbCache) end
local function Shuffle(arr) for i = #arr, 2, -1 do local j = math.random(1, i); arr[i], arr[j] = arr[j], arr[i] end end

function Rider.GetQuickBookLocations(opts)
  OS.EnsureDB()
  opts = type(opts) == "table" and opts or {}
  local sk, fac = OS.Key(OS.PlayerName()), OS.PlayerFaction()
  local flt = OS.Str(opts.filter, ""):lower():match("^%s*(.-)%s*$") or ""
  local nowE, hour = OS.Epoch(), OS.CurrentHour()
  local ver = IsFn(Host.GetDriversVersion) and Host.GetDriversVersion() or nil
  if ver ~= nil then
    if qbCache.ver ~= ver or qbCache.hour ~= hour or qbCache.selfKey ~= sk or qbCache.faction ~= fac
      or (qbCache.nextLdExp ~= nil and nowE >= qbCache.nextLdExp)
      or (qbCache.nextFreeCdExp ~= nil and nowE >= qbCache.nextFreeCdExp) then
      ResetQbCache(ver, hour, sk, fac, nil, nil)
    end
    local hit = qbCache.entries[flt]; if hit then return hit.list, hit.meta end
  end
  local raw = Host.GetDrivers("", false)
  local ld, isLd, ldTtl, nextLd = (OS.db.rider and OS.db.rider.letDown) or {}, FS.IsLetDownActive, FS.LETDOWN_TTL or 86400, nil
  for _, ts in pairs(ld) do
    if type(ts) == "number" and isLd(ts, nowE) then local e = floor(ts) + ldTtl + 1; if not nextLd or e < nextLd then nextLd = e end end
  end
  local freeCd, nextCd = FreeCdMap(nowE)
  local buckets, keys = {}, {}
  for i = 1, #raw do
    local d = raw[i]
    if sk == "" or d.key ~= sk then
      local dk, dn = d.destKey, d.dest
      if not dk or dk == "" then dn, dk = Places.Normalize(d.dest) end
      if dk and dk ~= "" then
        local b = buckets[dk]
        if not b then
          local p = Places.ByKey(dk)
          local ax, ay = Places.MiniMapPos(p or dk)
          b = { key = dk, name = (p and p.name) or dn or dk, zone = (p and p.zone) or "", ax = ax, ay = ay, freeQr = {}, paidQr = {}, paidP = {}, norm = { {}, {}, {}, {}, {} } }
          buckets[dk], keys[#keys + 1] = b, dk
        end
        local seatsOk = (d.seats == nil) or (OS.Num(d.seats, 1) > 0)
        if d.quickRide == true and not d.readOnly and d.state == "open" and seatsOk and d.queue == 0 then
          local dp = PosInt(d.price)
          if dp == 0 then if (freeCd[d.key] or 0) <= nowE then b.freeQr[#b.freeQr + 1] = d end
          else b.paidQr[#b.paidQr + 1] = d; b.paidP[#b.paidP + 1] = dp end
        end
        local t = d.readOnly and 4 or (d.state == "open" and seatsOk and (d.queue == 0 and 1 or 2)) or (((d.state == "open" and not seatsOk) or d.state == "busy") and 3) or 5
        local nt = b.norm[t]; nt[#nt + 1] = d
      end
    end
  end
  local list, qrHubs = {}, 0
  for i = 1, #keys do
    local b = buckets[keys[i]]
    local qrD, qrN, qrP, qrFree, qrAv, paidP = {}, 0, nil, false, false, nil
    if #b.freeQr > 0 then
      qrD, qrN, qrP, qrFree, qrAv = b.freeQr, #b.freeQr, 0, true, true
      if #b.paidQr > 0 then paidP = FS.QuickRidePrice(#b.paidQr, b.paidP) end
    elseif #b.paidQr > 0 then
      qrD, qrN = b.paidQr, #b.paidQr
      qrP = FS.QuickRidePrice(qrN, b.paidP); qrAv = (qrP ~= nil)
    end
    if qrN > 1 then
      local lm, hm = {}, {}
      for j = 1, qrN do local dk = qrD[j].key; lm[dk] = isLd(ld[dk], nowE); hm[dk] = FS.TieHash(dk, b.key, hour) end
      table.sort(qrD, function(x, y)
        local lx, ly = lm[x.key], lm[y.key]; if lx ~= ly then return not lx end
        local hx, hy = hm[x.key], hm[y.key]; if hx ~= hy then return hx < hy end
        return x.key < y.key
      end)
    end
    local nTier, nWin = nil, nil
    for t = 1, 5 do if #b.norm[t] > 0 then nTier, nWin = t, b.norm[t]; break end end
    if qrAv or nWin then
      if flt == "" or b.name:lower():find(flt, 1, true) or b.key:lower():find(flt, 1, true) or b.zone:lower():find(flt, 1, true) then
        local nTop = nWin and nWin[1] or nil
        local nBP, openB, minQ = nTop and nTop.price or 0, #b.norm[1] + #b.norm[2], 0
        if openB > 0 then
          minQ = 999
          for t = 1, 2 do for j = 1, #b.norm[t] do local qv = OS.Num(b.norm[t][j].queue, 0); if qv < minQ then minQ = qv end end end
        end
        local wl, allP = qrAv and qrD or nWin, true
        for j = 1, #wl do if not isLd(ld[wl[j].key], nowE) then allP = false; break end end
        if qrAv then qrHubs = qrHubs + 1 end
        list[#list + 1] = {
          key = b.key, name = b.name, ax = b.ax, ay = b.ay, availTier = qrAv and 1 or (nTier + 1),
          qrAvailable = qrAv, qrCount = qrN, qrPrice = qrP, qrIsFree = qrFree, paidQrPrice = paidP, qrDrivers = qrD,
          normalWinTier = nTier, normalTopDriver = nTop, normalBookPrice = nBP,
          freeCount = qrAv and qrN or #b.norm[1], queuedCount = #b.norm[2], busyCount = #b.norm[3], chatCount = #b.norm[4], pausedCount = #b.norm[5],
          openBookableCount = openB, minQueue = minQ, displayPrice = qrAv and qrP or nBP,
          allPenalized = allP, canBookNormal = (nTier == 1 or nTier == 2), drivers = wl,
        }
      end
    end
  end
  local sorted, meta = FS.SortLocations(list), { totalLocations = #list, qrLocations = qrHubs }
  if ver ~= nil then
    local pv = Host.GetDriversVersion()
    if pv ~= nil then
      if qbCache.ver ~= pv or qbCache.hour ~= hour or qbCache.selfKey ~= sk or qbCache.faction ~= fac or qbCache.count >= 16 then
        ResetQbCache(pv, hour, sk, fac, nextLd, nextCd)
      else qbCache.nextLdExp, qbCache.nextFreeCdExp = nextLd, nextCd end
      qbCache.entries[flt], qbCache.count = { list = sorted, meta = meta }, qbCache.count + 1
    end
  end
  return sorted, meta
end

function Rider.QuickRideLocation(destKey, shownQrPrice)
  local list, loc = Rider.GetQuickBookLocations(), nil
  for i = 1, #list do if list[i].key == destKey then loc = list[i]; break end end
  if not loc or not loc.qrAvailable then
    OS.Print("No Quick Ride available for " .. OS.Str(destKey, "location") .. "."); OS.Emit("DRIVERS_CHANGED"); return false, "no_quickride"
  end
  if shownQrPrice ~= nil and loc.qrPrice > shownQrPrice then
    OS.Print("Quick Ride price changed to " .. OS.FormatMoney(loc.qrPrice, "Free") .. " — click again to confirm.")
    OS.Emit("DRIVERS_CHANGED"); return false, "price_changed", loc.qrPrice
  end
  OS.EnsureDB()
  local ld, isLd, nowE = (OS.db.rider and OS.db.rider.letDown) or {}, FS.IsLetDownActive, OS.Epoch()
  local cln, pen, src, pool = {}, {}, loc.qrDrivers or {}, {}
  for i = 1, #src do local d = src[i]; if isLd(ld[d.key], nowE) then pen[#pen + 1] = d else cln[#cln + 1] = d end end
  Shuffle(cln); Shuffle(pen)
  for i = 1, #cln do pool[#pool + 1] = cln[i] end
  for i = 1, #pen do pool[#pool + 1] = pen[i] end
  return StartSeqBook(pool, { exactDestKey = destKey, overridePrice = loc.qrPrice, maxAcceptedPrice = loc.qrPrice, isQuickRide = true, isFreeQr = loc.qrIsFree, maxTries = QR_MAX_TRIES })
end

function Rider.QuickBookLocation(destKey, shownPrice)
  OS.EnsureDB()
  local raw, sk, cands, qC = Host.GetDrivers("", false), OS.Key(OS.PlayerName()), {}, {}
  for i = 1, #raw do
    local d = raw[i]
    local dk = d.destKey; if not dk or dk == "" then _, dk = Places.Normalize(d.dest) end
    if dk == destKey and not d.readOnly and d.state == "open" and (d.seats == nil or OS.Num(d.seats, 1) > 0) and d.key ~= sk then
      if OS.Num(d.queue, 0) == 0 then cands[#cands + 1] = d else qC[#qC + 1] = d end
    end
  end
  for i = 1, #qC do cands[#cands + 1] = qC[i] end
  if #cands == 0 then OS.Emit("DRIVERS_CHANGED"); return false, "none" end
  local top = cands[1]
  if shownPrice ~= nil and top.price > shownPrice then
    OS.Print("Price changed to " .. OS.FormatMoney(top.price) .. " — click again to confirm.")
    OS.Emit("DRIVERS_CHANGED"); return false, "price_changed", top.price
  end
  return StartSeqBook(cands, { exactDestKey = destKey, maxAcceptedPrice = top.price, isQuickRide = false })
end

function Rider.Cancel() qb = nil; return CancelActive(true) end
function Rider.EndRide()
  if not Rider.active then return false end
  if Rank(Rider.active.stage) < SR.arrived then return Rider.Cancel() end
  qb = nil; ClearTimers(); StopArrTmr(); Rider.active = nil; ClearPending(true); SaveAct(); OS.Emit("RIDER_CHANGED")
  return true
end

function Rider.OpenTradeWithDriver()
  local a = Rider.active
  if not a then return false, "no_active" end
  if OS.IsTestMode() then
    if OS.TestMode and IsFn(OS.TestMode.SimulateTrade) then return OS.TestMode.SimulateTrade(a.rawDriver or a.driver) end
    OS.Print("[Test Mode] Simulated opening trade with " .. OS.Str(a.driver, "driver") .. " (" .. OS.FormatMoney(a.price, a.isQuickRide and "Free" or nil) .. ")."); return true
  end
  if OS.InCombat() or OS.IsRestricted() then OS.Print("Cannot open trade during combat."); return false, "combat" end
  local u = (a.payee and a.payee ~= "") and FindGrpUnit(OS.Key(a.payee)) or FindGrpUnit(a.driverKey)
  if not u and type(a.crewKeys) == "table" then for k, on in pairs(a.crewKeys) do if on then u = FindGrpUnit(k); if u then break end end end end
  if not u then OS.Print(a.driver .. " is not in your party or raid."); return false, "not_in_group" end
  if IsFn(CheckInteractDistance) then
    local ok, near = pcall(CheckInteractDistance, u, 2)
    if not ok or OS.IsSecret(near) or not near then OS.Print(a.driver .. " is too far away to trade."); return false, "out_of_range" end
  end
  if not IsFn(InitiateTrade) then return false, "unavailable" end
  if not pcall(InitiateTrade, u) then return false, "trade_failed" end
  return true
end

function Rider.AcceptPendingInvite()
  if not Rider.pendingInviteFrom then return false, "no_invite" end
  if OS.IsTestMode() then
    if OS.TestMode and IsFn(OS.TestMode.SimulateAccept) then OS.TestMode.SimulateAccept()
    else OS.Print("[Test Mode] Simulated accepting invite from " .. OS.Str(Rider.pendingInviteFrom, "driver") .. ".") end
    Rider.pendingInviteFrom = nil; OS.Emit("RIDER_CHANGED"); return true
  end
  if OS.IsRestricted() then return false, "restricted" end
  if not IsFn(AcceptGroup) then return false, "unavailable" end
  if not pcall(AcceptGroup) then return false, "failed" end
  if IsFn(StaticPopup_FindVisible) then local ok, dlg = pcall(StaticPopup_FindVisible, "PARTY_INVITE"); if ok and type(dlg) == "table" then dlg.inviteAccepted = 1 end end
  if IsFn(StaticPopup_Hide) then pcall(StaticPopup_Hide, "PARTY_INVITE") end
  Rider.pendingInviteFrom = nil
  if Rider.active and Rank(Rider.active.stage) < SR.invited then Rider.active.stage = "invited"; SaveAct() end
  OS.Emit("RIDER_CHANGED"); return true
end

local function OnSummonOk()
  local a = Rider.active
  if not a or not Rider.pendingSummon then return end
  ClearSummon()
  a.fromMapID, a.fromX, a.fromY = Places.Coords()
  Host.SendSummonAccepted(a.adapterId, a.rawDriver or a.driver, a.id)
  if Rank(a.stage) < SR.summon_accepted then a.stage = a.paid and "paid" or "summon_accepted" end
  SaveAct(); StopArrTmr()
  local rid = a.id
  arrTmr = OS.After(3, function()
    arrTmr = nil
    local c = Rider.active
    if not c or c.id ~= rid or c.arrivalSent or Rank(c.stage) < SR.summon_accepted then return end
    local mv, cm, cx, cy = false, Places.Coords()
    if cm > 0 and c.fromMapID and c.fromMapID > 0 then
      local dx, dy = cx - OS.Num(c.fromX, 0), cy - OS.Num(c.fromY, 0)
      if cm ~= c.fromMapID or (dx * dx + dy * dy) >= 0.0004 then mv = true end
    end
    if not mv and IsFn(CheckInteractDistance) then
      local u = FindGrpUnit(c.driverKey)
      if u then local ok, nr = pcall(CheckInteractDistance, u, 2); if ok and not OS.IsSecret(nr) and nr then mv = true end end
    end
    if mv then CheckArrival("INTRA_SUBZONE") end
  end)
  OS.Emit("RIDER_CHANGED")
end

if IsFn(hooksecurefunc) then
  if type(C_SummonInfo) == "table" and IsFn(C_SummonInfo.ConfirmSummon) then pcall(hooksecurefunc, C_SummonInfo, "ConfirmSummon", OnSummonOk) end
  if IsFn(ConfirmSummon) then pcall(hooksecurefunc, "ConfirmSummon", OnSummonOk) end
end

function Rider.AcceptPendingSummon()
  if not Rider.pendingSummon then return false, "no_summon" end
  if OS.IsTestMode() then
    if OS.TestMode and IsFn(OS.TestMode.SimulateSummon) then OS.TestMode.SimulateSummon()
    else OS.Print("[Test Mode] Simulated accepting summon to " .. OS.Str(Rider.active and Rider.active.dest, "destination") .. ".") end
    ClearSummon(); if Rider.active then SaveAct() end; OS.Emit("RIDER_CHANGED"); return true
  end
  if OS.IsRestricted() then return false, "restricted" end
  local tl = SummonLeft()
  if tl ~= nil and tl <= 0 then ClearSummon(); OS.Emit("RIDER_CHANGED"); return false, "expired" end
  local fn = (type(C_SummonInfo) == "table" and C_SummonInfo.ConfirmSummon) or ConfirmSummon
  if not IsFn(fn) then return false, "unavailable" end
  if not pcall(fn) then return false, "failed" end
  if IsFn(StaticPopup_Hide) then pcall(StaticPopup_Hide, "CONFIRM_SUMMON") end
  OnSummonOk(); return true
end

function Rider.ToggleFav(name)
  local k = OS.Key(name); if k == "" then return false end
  OS.EnsureDB()
  local t = OS.db.rider.favs; if type(t) ~= "table" then t = {}; OS.db.rider.favs = t end
  local r = not t[k]; t[k] = r and true or nil; OS.Emit("DRIVERS_CHANGED"); return r
end
function Rider.ToggleLetDown(name)
  local k = OS.Key(name); if k == "" then return false end
  OS.EnsureDB()
  local t = OS.db.rider.letDown; if type(t) ~= "table" then t = {}; OS.db.rider.letDown = t end
  if t[k] then t[k] = nil; OS.Emit("DRIVERS_CHANGED"); return false end
  t[k] = OS.Epoch(); OS.Emit("DRIVERS_CHANGED"); return true
end
function Rider.ClearLetDown(name)
  OS.EnsureDB()
  local t = OS.db.rider.letDown; if type(t) ~= "table" then return false end
  if name == nil then OS.db.rider.letDown = {}; OS.Emit("DRIVERS_CHANGED"); return true end
  local k = OS.Key(name); if k ~= "" and t[k] then t[k] = nil; OS.Emit("DRIVERS_CHANGED"); return true end
  return false
end

OS.On("DB_READY", function() Rider.RestoreActive() end)

OS.On("DRIVER_UNREACHABLE", function(rawName)
  local a = Rider.active
  if not a or a.status ~= "requested" then return end
  local k = OS.Key(rawName); if k == "" or k ~= a.driverKey then return end
  OS.Print(a.driver .. " is offline or unreachable."); FailActive(a, true)
end)

OS.RegisterEvent("PLAYER_REGEN_ENABLED", function()
  local now = OS.Now()
  for id, rc in pairs(cancels) do
    if (now - rc.ts) > CANCEL_TTL then cancels[id] = nil
    elseif not rc.sent and rc.retries < 3 and not OS.IsRestricted() then RetryCancel(rc, now) end
  end
  if defLeave then
    defLeave = false
    if not Rider.active and (InGrp() or InRaid()) and not OS.IsRestricted() then DoLeaveParty() end
  end
end)

OS.On("RIDE_EVENT", function(evt)
  if type(evt) ~= "table" then return end
  if not Rider.active or evt.id ~= Rider.active.id then
    if (evt.kind == "A" or evt.kind == "P" or evt.kind == "S") and evt.id and cancels[evt.id] then
      local rc, now = cancels[evt.id], OS.Now()
      if (now - rc.ts) > CANCEL_TTL then cancels[evt.id] = nil
      elseif OS.Key(evt.from) == rc.driverKey and rc.retries < 3 and (now - rc.lastRetryAt) >= 5 then RetryCancel(rc, now) end
    end
    return
  end
  local a = Rider.active
  local fk = OS.Key(evt.from)
  if fk == "" or fk ~= a.driverKey then return end
  if evt.kind == "A" then
    if a.priceVerified or a.status == "done" or Rank(a.stage) >= SR.arrived then return end
    local ap, rp = PosInt(evt.price, 999999999), PosInt(a.requestedPrice ~= nil and a.requestedPrice or a.price)
    local cap = (a.maxPrice ~= nil) and PosInt(a.maxPrice) or rp
    if (cap > 0 or a.isQuickRide) and ap > cap then
      OS.Print("Warning: " .. a.driver .. " quoted " .. OS.FormatMoney(ap) .. " (higher than allowed). Request cancelled.")
      local wp, hs = PeerInGroup(a), Rider.pendingSummon
      SendCancelRec(a)
      if IsFn(StaticPopup_Hide) then pcall(StaticPopup_Hide, "PARTY_INVITE") end
      FailActive(a, true, wp, hs); return
    end
    ClearTimers(); qb = nil; a.status = "accepted"; a.priceVerified = true
    if Rank(a.stage) < SR.accepted then a.stage = "accepted" end
    if a.startedInGroup and PeerInGroup(a) and Rank(a.stage) < SR.ingroup then a.stage = "ingroup" end
    if ap > 0 then a.price = ap end
    a.eta = PosInt(evt.eta, 3600); SaveAct()
    OS.Print(a.driver .. " accepted your ride (" .. OS.FormatMoney(a.price, a.isQuickRide and "Free" or nil) .. ").")
  elseif evt.kind == "N" then
    local reason = OS.Sanitize(evt.reason, 32); if reason == "" then reason = "busy" end
    local rk = Rank(a.stage)
    if reason == "kicked" then if rk >= SR.arrived then return end
    else
      if rk >= SR.summoning then return end
      if reason == "closed" and (rk >= SR.invited or Rider.pendingInviteFrom ~= nil or PeerInGroup(a)) then return end
    end
    local wasReq = (a.status == "requested")
    if wasReq and reason == "closed" and IsFn(Host.List) then
      local ads = Host.List()
      for i = 1, #ads do local ad = ads[i]; if ad and Host.IsEnabled(ad.id) and not ad.readOnly then Host.RemoveDriver(ad.id, a.rawDriver or a.driver) end end
    end
    OS.Print(a.driver .. " declined: " .. reason .. ".")
    FailActive(a, wasReq and reason ~= "kicked"); return
  elseif evt.kind == "C" then
    if Rank(a.stage) >= SR.arrived then return end
    OS.Print(a.driver .. " cancelled the ride."); OS.PlayAlert("cancel")
    FailActive(a, a.status == "requested"); return
  elseif evt.kind == "P" then
    if a.status == "requested" then StopResend() end
    a.queuePos, a.eta = PosInt(evt.pos, 99), PosInt(evt.eta, 3600); SaveAct()
  elseif evt.kind == "S" then
    if evt.payee and evt.payee ~= "" then a.payee = OS.CleanName(evt.payee); AddCrewKey(a, evt.payee) end
    if type(evt.crew) == "table" then for i = 1, #evt.crew do AddCrewKey(a, evt.crew[i]) end
    elseif type(evt.crew) == "string" and evt.crew ~= "" then AddCrewKey(a, evt.crew) end
    local ns = OS.Str(evt.stage, ""):lower()
    if ns == "done" then
      ClearTimers(); StopArrTmr(); qb = nil; ClearFreeCd(a)
      if Rank(a.stage) >= SR.arrived and not a._recorded and OS.RecordRide then a._recorded = true; OS.RecordRide() end
      a.stage, a.status = "done", "done"; ClearPending(true)
      OS.Print("Summon completed with " .. a.driver .. " — rate below or click Finish."); SaveAct()
    elseif ns == "failed" then
      if Rank(a.stage) >= SR.arrived then return end
      a.stage = "failed"; StopArrTmr(); ClearSummon(); SaveAct(); OS.Print("Summon failed with " .. a.driver .. ".")
    elseif ns ~= "" then
      local nr = Rank(ns)
      if nr > 0 then
        if nr >= SR.accepted then
          if a.status == "requested" then ClearTimers(); a.status = "accepted" end
          if nr >= SR.ingroup then qb = nil end
        end
        if ns == "arrived" then ClearFreeCd(a) end
        local cr = Rank(a.stage)
        if nr >= cr or cr == 0 or ((ns == "summoning" or ns == "portal") and cr < SR.arrived) then
          a.stage = (a.paid and (ns == "summon_accepted" or ns == "arrived")) and "paid" or ns
        end
        SaveAct()
      end
    end
  end
  OS.Emit("RIDER_CHANGED")
end)

OS.RegisterEvent("PARTY_INVITE_REQUEST", function(_, sender)
  if OS.IsSecret(sender) then return end
  local cln = OS.CleanName(sender)
  if Rider.active and Rider.active.stage ~= "done" and IsPeer(Rider.active, sender) then
    ClearTimers()
    if Rider.active.status == "requested" then Rider.active.status = "accepted"; SaveAct() end
    Rider.pendingInviteFrom = cln; OS.PlayAlert("invite"); OS.EnsureDB()
    if (OS.db.rider and OS.db.rider.autoAcceptInvite ~= false) and not InGrp() and not InRaid() and not OS.InCombat() and not OS.IsRestricted()
      and Rider.AcceptPendingInvite() then OS.Print("Auto-accepted invite from " .. cln .. "."); return end
    OS.Print("Invite received from " .. cln .. ". Click Accept Invite in OpenSummon."); OS.Emit("RIDER_CHANGED")
  end
end)
OS.RegisterEvent("PARTY_INVITE_CANCEL", function() if Rider.pendingInviteFrom then Rider.pendingInviteFrom = nil; OS.Emit("RIDER_CHANGED") end end)

OS.RegisterEvent("GROUP_ROSTER_UPDATE", function()
  local a = Rider.active
  if a then
    local rk = Rank(a.stage)
    if (a.status == "requested" or rk < SR.ingroup or Rider.pendingInviteFrom ~= nil) and PeerInGroup(a) then
      if a.status == "requested" and a.startedInGroup then return end
      local ch = false
      if a.status == "requested" then ClearTimers(); qb = nil; a.status = "accepted"; ch = true end
      if Rider.pendingInviteFrom ~= nil then Rider.pendingInviteFrom = nil; ch = true end
      if a.stage ~= "failed" and rk < SR.ingroup then a.stage = "ingroup"; qb = nil; ch = true end
      if ch then SaveAct(); OS.Emit("RIDER_CHANGED") end
      return
    end
    if rk >= SR.ingroup and rk < SR.summon_accepted and not InGrp() and not InRaid() then FailActive(a, false); return end
  end
  if Rider.pendingInviteFrom and (InGrp() or InRaid()) then Rider.pendingInviteFrom = nil; OS.Emit("RIDER_CHANGED") end
end)

OS.RegisterEvent("CONFIRM_SUMMON", function()
  if not Rider.active or Rank(Rider.active.stage) >= SR.arrived then return end
  Rider.pendingSummon, Rider.pendingSummonFrom = true, SummonWho() or Rider.active.driver
  OS.PlayAlert("summon")
  OS.Print("Summon ready from " .. Rider.pendingSummonFrom .. "! Click Accept Summon to port to " .. Rider.active.dest .. ".")
  OS.Emit("RIDER_CHANGED")
end)
OS.RegisterEvent("CANCEL_SUMMON", function()
  if not Rider.pendingSummon then return end
  ClearSummon()
  if Rider.active and Rider.active.stage == "portal" then Rider.active.stage = "ingroup"; SaveAct() end
  OS.Emit("RIDER_CHANGED")
end)

local function NormZone(s)
  local t = OS.Str(s, ""):gsub("\226\128\153", "'"):lower():gsub("['`]", ""):gsub("[%c%p]", " "):gsub("%s+", " "):match("^%s*(.-)%s*$") or ""
  return (t:gsub("^the%s+", ""))
end

CheckArrival = function(ev)
  local a = Rider.active
  if not a or a.arrivalSent or Rank(a.stage) < SR.summon_accepted then return end
  local cz, csz, zn, dest = ZoneTxt(), SubZoneTxt(), Places.Current(), OS.Str(a.dest, "")
  if dest == "" then return end
  local ok = (zn ~= "" and (Places.GoesTo(zn, dest) or Places.GoesTo(dest, zn)))
    or (csz ~= "" and (Places.GoesTo(csz, dest) or Places.GoesTo(dest, csz)))
  if not ok then
    local dp, sm = Places.Match(dest), csz ~= "" and Places.Match(csz) or nil
    local dc, sc = dp and COURTYARDS[dp.key] or nil, sm and COURTYARDS[sm.key] or nil
    local sameC = (dc ~= nil and dc == sc)
    local clash = (sm ~= nil and dp ~= nil and sm.key ~= dp.key and not sameC)
    if sameC then ok = true
    elseif not clash then
      if cz ~= "" then
        if Places.GoesTo(cz, dest) or Places.GoesTo(dest, cz) then ok = true
        elseif dp and (dp.kind == "dungeon" or dp.kind == "raid") then
          local nz = NormZone(cz)
          if (dp._zoneStrip ~= "" and nz == dp._zoneStrip) or (dc == "brm" and (nz == "blackrock mountain" or nz == "searing gorge")) then ok = true end
        end
      end
      if not ok and a.destMapID and a.destMapID > 0 then local cm = Places.Coords(); if cm > 0 and cm == a.destMapID then ok = true end end
    end
  end
  if not ok then return end
  if ev ~= "PLAYER_ENTERING_WORLD" and ev ~= "INTRA_SUBZONE" and a.fromZone and a.fromZone ~= "" and cz == a.fromZone and csz == (a.fromSubZone or "") then return end
  StopArrTmr(); a.arrivalSent = true; ClearFreeCd(a)
  if a.paid and Rank(a.stage) < SR.paid then a.stage = "paid" elseif Rank(a.stage) < SR.arrived then a.stage = "arrived" end
  if (PosInt(a.price) <= 0 or a.stage == "paid") and not a._recorded and OS.RecordRide then a._recorded = true; OS.RecordRide() end
  SaveAct(); Host.SendLanded(a.adapterId, a.rawDriver or a.driver, a.id); OS.PlayAlert("arrived")
  OS.Print("Arrived at " .. a.dest .. "! Remember to pay " .. OS.FormatMoney(a.price, a.isQuickRide and "Free" or nil) .. " manually via trade.")
  OS.Emit("RIDER_CHANGED")
end
for _, ev in ipairs({ "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS" }) do OS.RegisterEvent(ev, CheckArrival) end
OS.RegisterEvent("PLAYER_ENTERING_WORLD", function()
  local w = Rider.pendingSummon; if HydrateSummon() and not w then OS.Emit("RIDER_CHANGED") end
  CheckArrival("PLAYER_ENTERING_WORLD")
end)

local function ResetTrade() tr.open, tr.partner, tr.isPeer, tr.wOver, tr.wStr, tr.offered, tr.closedAt = false, nil, false, false, false, 0, 0 end
local function IsUnkNpc(nm)
  if not nm or nm == "" then return true end
  local u = OS.Plain(_G.UNKNOWNOBJECT)
  return (type(u) == "string" and u ~= "" and nm == u) or nm == "Unknown"
end
local function ResolveTrade()
  local a = Rider.active
  if not a or not tr.open or tr.partner ~= nil then return end
  local nm, rm = UnitNm("NPC")
  if IsUnkNpc(nm) then
    nm, rm = nil, nil
    local tf = _G.TradeFrameRecipientNameText
    if type(tf) == "table" and IsFn(tf.GetText) then
      local ok, txt = pcall(tf.GetText, tf)
      if ok and not OS.IsSecret(txt) and type(txt) == "string" and not IsUnkNpc(txt) then nm = txt end
    end
  end
  if not nm then return end
  local full = rm and (nm .. "-" .. rm) or nm
  local cln, key = OS.CleanName(full), OS.Key(full)
  if key == "" then return end
  local peer = IsPeer(a, full)
  tr.partner, tr.isPeer = cln, peer
  if not peer then
    if not tr.wStr then tr.wStr = true; OS.Print("Warning: Trading " .. cln .. ", who is NOT your driver (" .. a.driver .. ") or listed crew!") end
  else
    OS.Print("Trade opened with " .. cln .. ". Agreed price: " .. OS.FormatMoney(a.price, a.isQuickRide and "Free" or nil) .. " (pay manually).")
  end
end
local function ReadTradeMoney()
  if not IsFn(GetPlayerTradeMoney) then return nil end
  local ok, c = pcall(GetPlayerTradeMoney)
  return (ok and not OS.IsSecret(c)) and PosInt(c) or nil
end
local function CheckOverpay()
  if not tr.open or not Rider.active then return end
  ResolveTrade()
  if not tr.isPeer then return end
  local c = ReadTradeMoney(); if c ~= nil then tr.offered = c end
  if tr.wOver or c == nil then return end
  local p = PosInt(Rider.active.price, 999999999)
  if p > 0 and c >= p * 3 then
    tr.wOver = true
    OS.Print("Warning: You are offering " .. OS.FormatMoney(c) .. " — 3x or more above the agreed " .. OS.FormatMoney(p) .. "!")
  end
end
OS.RegisterEvent("TRADE_SHOW", function() ResetTrade(); if Rider.active then tr.open = true; ResolveTrade() end end)
for _, ev in ipairs({ "TRADE_MONEY_CHANGED", "PLAYER_TRADE_MONEY", "TRADE_ACCEPT_UPDATE", "TRADE_TARGET_ITEM_CHANGED" }) do OS.RegisterEvent(ev, CheckOverpay) end
OS.RegisterEvent("TRADE_CLOSED", function() if tr.open then local c = ReadTradeMoney(); if c and c > 0 then tr.offered = c end end; tr.open, tr.closedAt = false, OS.Now() end)
OS.RegisterEvent("TRADE_REQUEST_CANCEL", ResetTrade)
OS.RegisterEvent("UI_INFO_MESSAGE", function(_, a1, a2)
  local cm = OS.Plain(_G.ERR_TRADE_COMPLETE); if type(cm) ~= "string" or cm == "" then cm = "Trade complete." end
  local txt = (type(a2) == "string" and not OS.IsSecret(a2)) and a2 or ((type(a1) == "string" and not OS.IsSecret(a1)) and a1 or nil)
  if txt ~= cm or not Rider.active then return end
  if tr.open then ResolveTrade(); local c = ReadTradeMoney(); if c ~= nil then tr.offered = c end end
  if not tr.isPeer or not (tr.open or (tr.closedAt > 0 and (OS.Now() - tr.closedAt) <= 5)) then return end
  local a = Rider.active
  local due, off, prt = PosInt(a.price, 999999999), PosInt(tr.offered), tr.partner or a.driver
  tr.isPeer, tr.offered, tr.closedAt = false, 0, 0
  if due <= 0 or off >= due then
    a.paid = true
    if Rank(a.stage) >= SR.summon_accepted then
      if Rank(a.stage) < SR.paid then
        a.stage = "paid"
        if not a._recorded and OS.RecordRide then a._recorded = true; OS.RecordRide() end
        SaveAct(); OS.Print("Payment trade completed with " .. prt .. "."); OS.Emit("RIDER_CHANGED")
      end
    else SaveAct(); OS.Emit("RIDER_CHANGED") end
  end
end)

function Rider.RateActive(stars)
  local a, st = Rider.active, floor(OS.Num(stars, 0))
  if not a or a.rated or st < 1 or st > 5 then return false end
  a.stars, a.rated = st, true
  if Host.SendRating then Host.SendRating(a.adapterId, a.rawDriver or a.driver, a.id, st) end
  SaveAct(); OS.Print("Rated " .. a.driver .. " " .. st .. "/5 stars (saved locally)."); OS.Emit("RIDER_CHANGED"); return true
end

function Rider.ThankAndLeave()
  local a = Rider.active
  if not a then return false end
  OS.EnsureDB()
  if OS.db.rider.autoThank ~= false and not a.thanked then
    local chat = Host.Get("chat")
    if chat and chat.SendWhisperSafe then
      local msg = OS.FormatTemplate(OS.Str(OS.db.rider.thanksText, "Thanks for the summon!"), { driver = a.driver, dest = a.dest, price = a.price }, 180)
      if msg ~= "" and chat.SendWhisperSafe(a.rawDriver or a.driver, msg) then a.thanked = true end
    end
  end
  if OS.IsTestMode() then DoLeaveParty()
  elseif InGrp() or InRaid() then
    local ok, err = DoLeaveParty()
    if not ok and err == "restricted" then OS.Print("Finish combat before leaving party."); SaveAct(); OS.Emit("RIDER_CHANGED"); return false, "restricted" end
  end
  if Rank(a.stage) >= SR.arrived and not a._recorded and OS.RecordRide then a._recorded = true; OS.RecordRide() end
  Rider.EndRide(); return true
end

local function HasOpenDriver(pk) return IsFn(Host.HasOpenDriverFor) and Host.HasOpenDriverFor(pk) and true or false end

function Rider.GetRideBounty()
  OS.EnsureDB()
  local b = OS.db.rider and OS.db.rider.bounty
  if type(b) ~= "table" or OS.Str(b.place, "") == "" then return nil end
  if (b.charKey and b.charKey ~= CharKey()) or (b.faction and b.faction ~= OS.PlayerFaction()) then return nil end
  local nowE, at = OS.Epoch(), floor(OS.Num(b.at, 0))
  local el = max(0, nowE - at)
  if at <= 0 or el >= BOUNTY_TTL then OS.db.rider.bounty = nil; OS.Emit("DEMAND_CHANGED"); return nil end
  b.minsLeft = max(1, math.ceil((BOUNTY_TTL - el) / 60))
  return b
end

function Rider.CancelRideBounty(reason)
  OS.EnsureDB()
  local b = Rider.GetRideBounty()
  if not b then
    local rb = OS.db.rider and OS.db.rider.bounty
    if rb ~= nil and (type(rb) ~= "table" or OS.Str(rb.place, "") == "") then OS.db.rider.bounty = nil end
    return false
  end
  local place, ps = OS.Sanitize(b.place, 32), PosInt(b.sends)
  if ps > 0 and not OS.IsTestMode() and not b._testMode then
    local pl = PosInt(b.lastAt); if pl > PosInt(OS.db.rider.lastBountySentAt) then OS.db.rider.lastBountySentAt = pl end
  end
  OS.db.rider.bounty = nil
  if ps > 0 then
    if OS.IsTestMode() then OS.Print("[Test Mode] Cancelled ride request for " .. place .. ".")
    elseif IsFn(Host.BroadcastBounty) then Host.BroadcastBounty(place, 0, 1) end
  end
  if reason == "driver_available" then OS.Print("An open driver is now available for " .. place .. " — ride request cancelled.") end
  OS.Emit("DEMAND_CHANGED"); return true
end

function Rider.RequestRideBounty(place, copper)
  OS.EnsureDB()
  local p = (IsFn(Places.Match) and Places.Match(place)) or (IsFn(Places.ByKey) and Places.ByKey(place)) or nil
  if not p then OS.Print("Choose a known destination to request a ride."); return false, "invalid_place" end
  local pname, pkey = OS.Sanitize(p.name, 32), p.key
  if pname == "" then return false, "invalid_place" end
  if not OS.IsTestMode() and HasOpenDriver(pkey) then OS.Print("An open driver is already available for " .. pname .. "."); return false, "driver_available" end
  local rc, amt = OS.OptNum(copper), BOUNTY_DEFAULT_COPPER
  if rc ~= nil and rc > 0 then amt = max(BOUNTY_MIN_COPPER, min(BOUNTY_MAX_COPPER, floor(rc))) end
  local nowE, prev = OS.Epoch(), Rider.GetRideBounty()
  local lastAt = (prev and OS.Num(prev.sends, 0) > 0) and PosInt(prev.lastAt) or 0
  if not OS.IsTestMode() then local pl = PosInt(OS.db.rider.lastBountySentAt); if pl > lastAt then lastAt = pl end end
  if lastAt > 0 then
    local gap = nowE - lastAt
    if gap >= 0 and gap < BOUNTY_MIN_GAP then
      local w = BOUNTY_MIN_GAP - gap; OS.Print("Please wait " .. w .. "s before sending another ride request."); return false, "cooldown", w
    end
  end
  if prev and OS.Num(prev.sends, 0) > 0 and prev.placeKey ~= pkey and not OS.IsTestMode() and IsFn(Host.BroadcastBounty) then Host.BroadcastBounty(prev.place, 0, 1) end
  local ml = floor(BOUNTY_TTL / 60)
  local b = { place = pname, placeKey = pkey, copper = amt, at = nowE, sends = 0, lastAt = 0, minsLeft = ml, charKey = CharKey(), faction = OS.PlayerFaction(), _testMode = OS.IsTestMode() or nil }
  OS.db.rider.bounty = b
  if OS.IsTestMode() then
    b.sends, b.lastAt = 1, nowE
    OS.Print("[Test Mode] Ride request saved locally: " .. pname .. " for " .. OS.FormatMoney(amt) .. ".")
  elseif IsFn(Host.BroadcastBounty) then
    local sent = Host.BroadcastBounty(pname, amt, ml)
    if sent and sent > 0 then b.sends, b.lastAt, OS.db.rider.lastBountySentAt = 1, nowE, nowE end
    OS.Print("Requested a ride to " .. pname .. " (" .. OS.FormatMoney(amt) .. ").")
  end
  OS.Emit("DEMAND_CHANGED"); return true, b
end

OS.On("DRIVERS_CHANGED", function() local b = Rider.GetRideBounty(); if b and HasOpenDriver(b.placeKey or b.place) then Rider.CancelRideBounty("driver_available") end end)

OS.Every(60, function()
  if OS.IsTestMode() then return end
  local b = Rider.GetRideBounty(); if not b then return end
  if HasOpenDriver(b.placeKey or b.place) then Rider.CancelRideBounty("driver_available"); return end
  local s = PosInt(b.sends); if s >= BOUNTY_MAX_SENDS then return end
  local nowE = OS.Epoch()
  if (nowE - PosInt(b.lastAt)) >= ((s == 0) and BOUNTY_MIN_GAP or BOUNTY_RESEND_GAP) and IsFn(Host.BroadcastBounty) then
    local ml = max(1, math.ceil((BOUNTY_TTL - max(0, nowE - floor(OS.Num(b.at, nowE)))) / 60))
    local sent = Host.BroadcastBounty(b.place, b.copper, ml)
    if sent and sent > 0 then b.sends, b.lastAt, b.minsLeft, OS.db.rider.lastBountySentAt = s + 1, nowE, ml, nowE; OS.Emit("DEMAND_CHANGED") end
  end
end)

function Rider.NextButtonPlan()
  local okBtn, a = not (OS.InCombat() or OS.IsRestricted()), Rider.active
  if a then
    local rk, p = Rank(a.stage), floor(OS.Num(a.price, 0))
    if Rider.pendingSummon then return { kind = "summon", title = "Accept Summon to " .. OS.TruncUtf8(a.dest, 22), sub = "Click to teleport now", enabled = okBtn } end
    if Rider.pendingInviteFrom then return { kind = "invite", title = "Accept Invite from " .. OS.TruncUtf8(a.driver, 22), sub = "Click to join summoning group", enabled = okBtn } end
    if a.stage == "arrived" and p > 0 then
      local py = (a.payee and a.payee ~= "") and a.payee or a.driver
      return { kind = "trade", title = "Open Trade with " .. OS.TruncUtf8(py, 18) .. " (" .. OS.FormatMoney(a.price) .. ")", sub = "Click to open trade & pay manually", enabled = okBtn }
    end
    if rk >= SR.paid or (a.stage == "arrived" and p <= 0) then
      return { kind = "thanks", title = a.thanked and "Finish Ride" or ("Thank " .. OS.TruncUtf8(a.driver, 18) .. " & Leave"), sub = "Click to thank & leave group", enabled = okBtn }
    end
    if a.stage == "summon_accepted" then return { kind = "wait", title = "Teleporting to " .. OS.TruncUtf8(a.dest, 22), sub = "Arriving shortly", enabled = false } end
    if a.stage == "failed" then return { kind = "wait", title = "Summon failed - waiting retry", sub = OS.Str(a.driver, "Driver") .. " will retry or cancel", enabled = false } end
    if a.stage == "ingroup" or rk >= SR.summoning then return { kind = "wait", title = "In group - waiting for portal...", sub = OS.Str(a.driver, "Driver") .. " is preparing your summon", enabled = false } end
    local qTxt = OS.Num(a.queuePos, 0) > 0 and ("Q#" .. floor(a.queuePos) .. " - ") or ""
    return { kind = "wait", title = "Waiting for " .. OS.TruncUtf8(a.driver, 20) .. "'s invite...", sub = qTxt .. "waiting for invite", enabled = false }
  end
  return { kind = "quickride_menu", title = "Quick Ride Summons", sub = "Select bookings with fair drivers", enabled = okBtn }
end
