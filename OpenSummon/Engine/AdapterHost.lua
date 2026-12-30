-- OpenSummon: Engine/AdapterHost.lua
local _, OS = ...
local Host = {}
OS.AdapterHost = Host
local floor, max, min, ceil, type, pcall, pairs, tostring = math.floor, math.max, math.min, math.ceil, type, pcall, pairs, tostring
local Str, Num, OptNum, Key, San, IsSec = OS.Str, OS.Num, OS.OptNum, OS.Key, OS.Sanitize, OS.IsSecret
local function IsFn(f) return type(f) == "function" end
local function IsBlk(k) return OS.Block and OS.Block.IsBlocked(k, "driver") or false end
local function SafeBool(fn, arg)
 if not IsFn(fn) then return false end
 local ok, v
 if arg ~= nil then ok, v = pcall(fn, arg) else ok, v = pcall(fn) end
 return (ok and not IsSec(v) and v) and true or false
end
local function SentNow(ok, res, d) return ok and res and (d == nil or d == "test_mode" or (type(d) == "number" and d > 0)) end
local adapters, order, rawSightings, rCnt = {}, {}, {}, {}
local STRUCTURED_TTL, WUBER_TTL, CHAT_TTL, PING_GAP, BEACON_BASE, BEACON_JITTER, PRUNE_THROTTLE = 180, 660, 120, 20, 60, 10, 2
local MAX_SIGHTINGS, BOUNTY_MAX, WUBER_MIN_PRICE = 250, 500000, 10000
local nextBeaconAt, lastPing, dirtyBroadcast, dirtyCloseShift = 0, -PING_GAP, false, nil
local lastPruneAt, pruning, deferredEmitPending, driversVersion, inSelfEmit = -PRUNE_THROTTLE, false, false, 0, false
local driverCache, filteredCache, mergedCache = nil, nil, nil
function Host.GetDriversVersion() return driversVersion end
local function BumpDriversVersion() driversVersion = driversVersion + 1; driverCache, filteredCache, mergedCache = nil, nil, nil end
local function EmitDriversChanged() local p = inSelfEmit; inSelfEmit = true; OS.Emit("DRIVERS_CHANGED"); inSelfEmit = p end
local function ScheduleDriversEmit()
 if deferredEmitPending then return end
 deferredEmitPending = true
 OS.After(0, function() deferredEmitPending = false; EmitDriversChanged() end)
end
local function ScheduleNextBeacon(now) nextBeaconAt = (now or OS.Now()) + BEACON_BASE + math.random(-BEACON_JITTER, BEACON_JITTER) end
local function NormalizeSeats(v) local n = OptNum(v); return n ~= nil and min(39, max(0, floor(n))) or nil end
local function NextLetDownExpiry(letDown, nowEpoch)
 if type(letDown) ~= "table" then return nil end
 local soonest = nil
 for _, v in pairs(letDown) do
  local ts = OptNum(v)
  if ts and ts > 0 then local exp = ts + 86401; if exp > nowEpoch and (not soonest or exp < soonest) then soonest = exp end end
 end
 return soonest
end
function Host.Register(adapter)
 if type(adapter) ~= "table" or type(adapter.id) ~= "string" or adapter.id == "" then return false end
 local id = adapter.id:lower()
 if not adapters[id] then order[#order + 1] = id end
 adapters[id], rawSightings[id], rCnt[id] = adapter, rawSightings[id] or {}, rCnt[id] or 0
 if OS.db and OS.db.adapters and OS.db.adapters[id] == nil then OS.db.adapters[id] = adapter.enabledDefault and true or false end
 if IsFn(adapter.Init) then pcall(adapter.Init, adapter, Host) end
 BumpDriversVersion()
 return true
end
function Host.Get(id) return type(id) == "string" and adapters[id:lower()] or nil end
function Host.List() local out = {}; for i = 1, #order do out[i] = adapters[order[i]] end return out end
function Host.IsEnabled(id)
 local a = Host.Get(id)
 if not a then return false end
 if OS.db and OS.db.adapters and OS.db.adapters[a.id] ~= nil then return OS.db.adapters[a.id] and true or false end
 return a.enabledDefault and true or false
end
function Host.SetEnabled(id, on)
 local a = Host.Get(id)
 if not a then return false end
 local en, wasOn = on and true or false, Host.IsEnabled(a.id)
 if not en then
  if OS.ChannelOutbox and IsFn(OS.ChannelOutbox.PurgeAdapter) then OS.ChannelOutbox.PurgeAdapter(a.id) end
  if wasOn and not a.readOnly and not OS.IsRestricted()
   and OS.Driver and IsFn(OS.Driver.IsBroadcasting) and OS.Driver.IsBroadcasting() and IsFn(a.CloseShift) then
   pcall(a.CloseShift, a, OS.Driver.GetShift())
  end
 end
 if OS.db and OS.db.adapters then OS.db.adapters[a.id] = en end
 if not en then rawSightings[a.id], rCnt[a.id] = {}, 0 end
 if IsFn(a.SetEnabled) then pcall(a.SetEnabled, a, en) end
 BumpDriversVersion(); OS.Emit("NETWORKS_CHANGED"); EmitDriversChanged()
 return true
end
function Host.ReportDriver(adapterId, s)
 local a = Host.Get(adapterId)
 if not a or not Host.IsEnabled(a.id) or type(s) ~= "table" then return false end
 local rawName = OS.FullName(s.rawName or s.name)
 local name = rawName:find("-", 1, true) and OS.CleanName(rawName) or rawName
 local key, selfKey = Key(rawName), Key(OS.PlayerName())
 if key == "" or (selfKey ~= "" and key == selfKey) then return false end
 local faction = Str(s.faction, ""):upper():sub(1, 1)
 if (faction ~= "H" and faction ~= "A") or faction ~= OS.PlayerFaction() then return false end
 local destDisplay, destKey = OS.Places.Normalize(s.dest or "")
 if destDisplay == "" then return false end
 local destWire = San(s.destWire ~= nil and s.destWire or s.dest or "", 32)
 local state = Str(s.state, "open"):lower()
 if state ~= "open" and state ~= "busy" and state ~= "paused" and state ~= "offline" then state = "open" end
 local bucket = rawSightings[a.id]
 if not bucket then bucket = {}; rawSightings[a.id], rCnt[a.id] = bucket, 0 end
 if state == "offline" then
  if bucket[key] ~= nil then bucket[key] = nil; rCnt[a.id] = max(0, (rCnt[a.id] or 1) - 1); BumpDriversVersion(); EmitDriversChanged() end
  return true
 end
 local now = OS.Now()
 local ts = min(Num(s.ts, now), now)
 local mID, x, y = floor(Num(s.mapID, 0)), Num(s.x, 0), Num(s.y, 0)
 if not (mID > 0 and mID <= 100000 and x >= 0 and x <= 1 and y >= 0 and y <= 1 and not (x == 0 and y == 0)) then mID, x, y = 0, 0, 0 end
 local price, seats = min(999999999, max(0, floor(Num(s.price, 0)))), NormalizeSeats(s.seats)
 local queue, avgS, note = min(99, max(0, floor(Num(s.queue, 0)))), min(3600, max(0, floor(Num(s.avgSummon, 0)))), San(s.note, 64)
 local isWL = (a.id == "native" and Str(s.driverClass, "") == "WARLOCK")
 local dLvl = isWL and min(80, max(0, floor(Num(s.driverLevel, 0)))) or 0
 local qr = (isWL and s.quickRide == true and dLvl >= 20) and true or false
 local ro = (s.readOnly or a.readOnly) and true or false
 local prev = bucket[key]
 if prev and prev.name == name and prev.rawName == rawName and prev.dest == destDisplay and prev.destKey == destKey
  and prev.destWire == destWire and prev.mapID == mID and prev.x == x and prev.y == y and prev.price == price
  and prev.state == state and prev.seats == seats and prev.queue == queue and prev.faction == faction
  and prev.avgSummon == avgS and prev.note == note and prev.quickRide == qr and prev.driverLevel == dLvl and prev.readOnly == ro then
  local prevTs, skip = Num(prev.ts, 0), true
  if ts < prevTs then skip = false else
   for oid, ob in pairs(rawSightings) do
    local o = (oid ~= a.id and Host.IsEnabled(oid)) and ob[key] or nil
    if o then
     if ro then
      if not o.readOnly then if o.note == "" and note ~= "" then skip = false; break end
      elseif prevTs <= Num(o.ts, 0) then skip = false; break end
     elseif not o.readOnly and prevTs <= Num(o.ts, 0) then
      if not (o.dest == destDisplay and o.destKey == destKey and o.price == price and o.state == state
       and o.seats == seats and o.queue == queue and o.note == note and o.mapID == mID
       and o.x == x and o.y == y and o.name == name and o.rawName == rawName) then skip = false; break end
     end
    end
   end
  end
  prev.ts = ts
  if skip then return true end
  BumpDriversVersion(); if not IsBlk(key) then EmitDriversChanged() end
  return true
 end
 if prev == nil then
  local cnt = rCnt[a.id] or 0
  if cnt >= MAX_SIGHTINGS then
   local oldK, oldTs
   for ek, ev in pairs(bucket) do
    local ets = ev.ts or 0
    if not oldTs or ets < oldTs then oldTs, oldK = ets, ek end
   end
   if oldK then bucket[oldK] = nil; cnt = cnt - 1 end
  end
  rCnt[a.id] = cnt + 1
 end
 bucket[key] = {
  adapterId = a.id, key = key, name = name, rawName = rawName,
  dest = destDisplay, destKey = destKey, destWire = destWire, mapID = mID, x = x, y = y,
  price = price, state = state, seats = seats, queue = queue, faction = faction,
  avgSummon = avgS, note = note, quickRide = qr, driverLevel = dLvl, readOnly = ro, ts = ts,
 }
 BumpDriversVersion(); if not IsBlk(key) then EmitDriversChanged() end
 return true
end
function Host.RemoveDriver(adapterId, name)
 local a = Host.Get(adapterId)
 if not a then return end
 local b, k = rawSightings[a.id], Key(name)
 if b and k ~= "" and b[k] ~= nil then b[k] = nil; rCnt[a.id] = max(0, (rCnt[a.id] or 1) - 1); BumpDriversVersion(); EmitDriversChanged() end
end
function Host.Prune(silent)
 if pruning then return end
 pruning = true
 local now, removed = OS.Now(), false
 lastPruneAt = now
 for id, bucket in pairs(rawSightings) do
  local a = adapters[id]
  local ttl = (a and a.readOnly) and CHAT_TTL or (id == "wuber" and WUBER_TTL or STRUCTURED_TTL)
  for k, s in pairs(bucket) do if now - Num(s.ts, 0) > ttl then bucket[k] = nil; rCnt[id] = max(0, (rCnt[id] or 1) - 1); removed = true end end
 end
 if removed then BumpDriversVersion() end
 pruning = false
 if removed then if silent then ScheduleDriversEmit() else EmitDriversChanged() end end
end
local function PruneIfDue(now) if not pruning and ((now - lastPruneAt) >= PRUNE_THROTTLE or now < lastPruneAt) then Host.Prune(true) end end
function Host.ClearSightings() for id in pairs(rawSightings) do rawSightings[id], rCnt[id] = {}, 0 end BumpDriversVersion(); EmitDriversChanged() end
function Host.GetSightingCount(adapterId)
 local b, n = rawSightings[adapterId], 0
 if not b then return 0 end
 for k in pairs(b) do if not IsBlk(k) then n = n + 1 end end
 return n
end
function Host.HasStructuredDriver(key)
 local k = Key(key)
 if k == "" or IsBlk(k) then return false end
 local now = OS.Now()
 for id, b in pairs(rawSightings) do
  local a = adapters[id]
  if a and not a.readOnly and Host.IsEnabled(id) then
   local s = b[k]
   if s and (now - Num(s.ts, 0)) <= (id == "wuber" and WUBER_TTL or STRUCTURED_TTL) then return true end
  end
 end
 return false
end
function Host.HasOpenDriverFor(placeOrKey)
 local _, targetKey = OS.Places.Normalize(placeOrKey)
 if targetKey == "" then return false end
 local now, selfKey, myFac = OS.Now(), Key(OS.PlayerName()), OS.PlayerFaction()
 for id, bucket in pairs(rawSightings) do
  local a = adapters[id]
  if a and not a.readOnly and Host.IsEnabled(id) then
   local ttl = id == "wuber" and WUBER_TTL or STRUCTURED_TTL
   for k, s in pairs(bucket) do
    local sts = Num(s.ts, 0)
    if now - sts <= ttl and not s.readOnly and s.state == "open" and (s.seats == nil or Num(s.seats, 1) > 0)
     and k ~= selfKey and s.faction == myFac and not IsBlk(k) then
     local dk = s.destKey
     if not dk or dk == "" then _, dk = OS.Places.Normalize(s.dest) end
     if dk == targetKey or OS.Places.GoesTo(s.dest, placeOrKey) then
      local shadowed = false
      for oid, ob in pairs(rawSightings) do
       local oa = oid ~= id and adapters[oid] or nil
       local o = (oa and not oa.readOnly and Host.IsEnabled(oid)) and ob[k] or nil
       if o then
        local ots = Num(o.ts, 0)
        if now - ots <= (oid == "wuber" and WUBER_TTL or STRUCTURED_TTL)
         and (ots > sts or (ots == sts and oid == "native") or (s.seats == nil and o.seats ~= nil and Num(o.seats, 1) <= 0)) then
         shadowed = true; break
        end
       end
      end
      if not shadowed then return true end
     end
    end
   end
  end
 end
 return false
end
local function GetMerged(faction)
 if mergedCache and mergedCache.version == driversVersion and mergedCache.faction == faction then return mergedCache.list end
 local active = {}
 for id, b in pairs(rawSightings) do if Host.IsEnabled(id) then active[id] = b end end
 local merged = OS.FairSort.Merge(active)
 mergedCache = { version = driversVersion, faction = faction, list = merged }
 return merged
end
function Host.CountOpenDrivers()
 PruneIfDue(OS.Now())
 local merged, open = GetMerged(OS.PlayerFaction()), 0
 for i = 1, #merged do local d = merged[i]; if d.state == "open" and not IsBlk(d.key) then open = open + 1 end end
 return open
end
function Host.GetDrivers(destFilter, includeHidden)
 PruneIfDue(OS.Now())
 local wanted, incHidden = Str(destFilter, ""), includeHidden and true or false
 local faction, hour, nowE = OS.PlayerFaction(), OS.CurrentHour(), OS.Epoch()
 local isBase = (wanted == "" and not incHidden)
 local hit = isBase and driverCache or filteredCache
 if hit and hit.version == driversVersion and hit.faction == faction and hit.hour == hour
  and (isBase or (hit.wanted == wanted and hit.incHidden == incHidden))
  and (hit.nextLetDownExp == nil or nowE < hit.nextLetDownExp) then return hit.list end
 local merged, _, wKey = GetMerged(faction), "", ""
 if wanted ~= "" then _, wKey = OS.Places.Normalize(wanted) end
 local filtered = {}
 for i = 1, #merged do
  local d = merged[i]
  if (incHidden or not IsBlk(d.key)) and (wanted == "" or (wKey ~= "" and d.destKey == wKey) or OS.Places.GoesTo(d.dest, wanted)) then
   filtered[#filtered + 1] = d
  end
 end
 local ctx = {
  favs = (OS.db and OS.db.rider and OS.db.rider.favs) or {},
  letDown = (OS.db and OS.db.rider and OS.db.rider.letDown) or {},
  hour = hour, epoch = nowE, dest = wanted,
 }
 local sorted = OS.FairSort.Sort(filtered, ctx)
 local entry = { version = driversVersion, faction = faction, hour = hour, nextLetDownExp = NextLetDownExpiry(ctx.letDown, nowE), list = sorted }
 if isBase then driverCache = entry else entry.wanted, entry.incHidden = wanted, incHidden; filteredCache = entry end
 return sorted
end
function Host.BroadcastShift(shift)
 ScheduleNextBeacon(OS.Now())
 if OS.ChannelOutbox and IsFn(OS.ChannelOutbox.DropShiftBeacons) then OS.ChannelOutbox.DropShiftBeacons() end
 if OS.IsRestricted() then dirtyBroadcast, dirtyCloseShift = true, nil; return 0 end
 dirtyBroadcast, dirtyCloseShift = false, nil
 local sent = 0
 for i = 1, #order do
  local a = adapters[order[i]]
  if a and Host.IsEnabled(a.id) and not a.readOnly and IsFn(a.BroadcastShift) and SentNow(pcall(a.BroadcastShift, a, shift)) then sent = sent + 1 end
 end
 return sent
end
function Host.CloseShift(shift)
 if OS.ChannelOutbox and IsFn(OS.ChannelOutbox.DropShiftBeacons) then OS.ChannelOutbox.DropShiftBeacons() end
 dirtyBroadcast = false
 if OS.IsRestricted() then dirtyCloseShift = shift or {}; return end
 dirtyCloseShift = nil
 for i = 1, #order do
  local a = adapters[order[i]]
  if a and Host.IsEnabled(a.id) and not a.readOnly and IsFn(a.CloseShift) then pcall(a.CloseShift, a, shift) end
 end
end
function Host.HasCombatDeferred()
 return dirtyCloseShift ~= nil or dirtyBroadcast == true or (OS.Driver and IsFn(OS.Driver.HasPendingDeclines) and OS.Driver.HasPendingDeclines() or false)
end
function Host.BroadcastBounty(place, copper, minsLeft)
 local cp = San(place, 32)
 if cp == "" then return 0, "invalid_place" end
 local c, mins, sent = min(BOUNTY_MAX, max(0, floor(Num(copper, 0)))), max(1, min(60, floor(Num(minsLeft, 30)))), 0
 for i = 1, #order do
  local a = adapters[order[i]]
  if a and Host.IsEnabled(a.id) and not a.readOnly and IsFn(a.BroadcastBounty) and SentNow(pcall(a.BroadcastBounty, a, cp, c, mins)) then sent = sent + 1 end
 end
 return sent
end
local function MkFix(l, k, t) return { label = l, kind = k, target = t } end
local function AgeTxt(sec) sec = max(1, floor(Num(sec, 0))); return sec < 60 and (sec .. "s") or (sec < 3600 and (floor(sec / 60) .. "m") or (floor(sec / 3600) .. "h")) end
function Host.ConnectionHealth()
 local now, tm = OS.Now(), OS.IsTestMode()
 PruneIfDue(now)
 local na, wb, naOn, wbOn = Host.Get("native"), Host.Get("wuber"), Host.IsEnabled("native"), Host.IsEnabled("wuber")
 local fac = OS.PlayerFaction()
 local defN, defW = fac == "A" and "OpenSummonA" or "OpenSummonH", fac == "A" and "WuberRideA" or "WuberRideH"
 local nf = (na and IsFn(na.ReachFacts)) and na.ReachFacts() or { enabled = naOn, channel = defN, joined = false, lastOwnEchoAt = 0, lastOtherHeardAt = 0 }
 local wf = (wb and IsFn(wb.ReachFacts)) and wb.ReachFacts() or { enabled = wbOn, channel = defW, joined = false, locked = false, needsManualJoin = false, lastOwnEchoAt = 0, lastOtherHeardAt = 0 }
 local nC, wC = Str(nf.channel, "") ~= "" and nf.channel or defN, Str(wf.channel, "") ~= "" and wf.channel or defW
 local seen, merged = 0, GetMerged(fac)
 for i = 1, #merged do local d = merged[i]; if not d.readOnly and not IsBlk(d.key) then seen = seen + 1 end end
 local drv = OS.Driver and IsFn(OS.Driver.IsBroadcasting) and OS.Driver.IsBroadcasting() or false
 local hasProof = false
 local rows = {}
 local function Row(l, v, lv, fx, aid) rows[#rows + 1] = { label = l, value = v, level = lv, fix = fx, adapterId = aid } end
 if not naOn and not wbOn then Row("Networks", "Both OFF", "error", MkFix("Enable", "enable_nets", "all"))
 else Row("Networks", (naOn and wbOn) and "OPENSUM + Wuber" or (naOn and "OPENSUM only" or "Wuber only"), "ok") end
 local cs = IsFn(OS.GetChannelSlotStats) and OS.GetChannelSlotStats() or nil
 local capHit = (naOn and nf.channelCapHit) or (wbOn and wf.channelCapHit)
  or (cs and cs.count and cs.cap and cs.count >= cs.cap and ((naOn and not nf.joined) or (wbOn and not wf.joined)))
 if not tm and capHit then
  Row("Channels full", (cs and cs.count and cs.cap) and (cs.count .. "/" .. cs.cap .. " (leave a channel)") or "Limit reached (leave a channel)", "error")
 end
 local nL, wL, pL = "OpenSummon ch", "Wuber channel", "Peers & drivers"
 if not naOn then Row(nL, "Disabled", wbOn and "ok" or "error", MkFix("Enable", "enable_nets", "native"), "native")
 elseif tm then Row(nL, nC .. " (test)", "ok", nil, "native")
 elseif nf.joined then Row(nL, nC, "ok", nil, "native")
 else Row(nL, nf.refusedReason and ("Refused (" .. Str(nf.refusedReason, "") .. ")") or ("Not on " .. nC), "error", MkFix("Join", "join", nC), "native") end
 if not wbOn then Row(wL, "Disabled", naOn and "ok" or "error", MkFix("Enable", "enable_nets", "wuber"), "wuber")
 elseif tm then Row(wL, wC .. " (test)", "ok", nil, "wuber")
 elseif wf.joined and wf.locked then Row(wL, wC .. " (live)", "ok", nil, "wuber")
 elseif wf.wuberConflict then Row(wL, "Disable Wuber addon & /reload", "error", nil, "wuber")
 elseif wf.needsManualJoin then Row(wL, "Join " .. wC, "error", MkFix("Join", "join", wC), "wuber")
 elseif wf.joined then Row(wL, wC .. " (checking)", "loading", nil, "wuber")
 else Row(wL, "Joining " .. wC .. "...", "loading", MkFix("Join", "join", wC), "wuber") end
 local eAt = max(naOn and Num(nf.lastOwnEchoAt, 0) or 0, wbOn and Num(wf.lastOwnEchoAt, 0) or 0)
 local oAt = max(naOn and Num(nf.lastOtherHeardAt, 0) or 0, wbOn and Num(wf.lastOtherHeardAt, 0) or 0)
 local eFr, oFr = eAt > 0 and (now - eAt) <= 600, oAt > 0 and (now - oAt) <= 300
 local rFr = drv and OS.Driver and Num(OS.Driver.lastRiderAskAt, 0) > 0 and (now - Num(OS.Driver.lastRiderAskAt, 0)) <= 900
 if tm then Row(pL, seen .. (seen == 1 and " test driver" or " test drivers"), "ok")
 elseif not naOn and not wbOn then Row(pL, "Networks off", "error", MkFix("Enable", "enable_nets", "all"))
 elseif seen > 0 or oFr or rFr then
  Row(pL, seen > 0 and (seen .. (seen == 1 and " driver seen" or " drivers seen")) or (oFr and ("Peers " .. floor(now - oAt) .. "s ago") or "Rider heard"), "ok")
 elseif (wbOn and wf.needsManualJoin) and (not naOn or not nf.joined) then Row(pL, "Manual join needed", "error", MkFix("Join", "join", wC))
 else Row(pL, eFr and "Echo ok, listening..." or "Waiting for peers...", "loading") end
 if drv then
  local dCfg = (OS.db and OS.db.driver) or {}
  local price = max(0, floor(Num(dCfg.price, 0)))
  local seats = (OS.Driver and IsFn(OS.Driver.ComputeSeats)) and OS.Driver.ComputeSeats() or floor(Num(dCfg.seats, 0))
  if OS.Driver.state == "paused" then
   Row("Listed for riders", "Paused" .. (OS.Driver.pauseReason and (" (" .. OS.Driver.pauseReason .. ")") or ""), "loading", MkFix("Resume", "resume_shift", "resume"))
  else Row("Listed for riders", "Open", "ok") end
  if seats <= 0 then Row("Seats riders see", "0 (Group full)", "error", MkFix("Settings", "open_settings", "settings"))
  else Row("Seats riders see", tostring(seats) .. " open", "ok") end
  if wbOn then
   if price == 0 and dCfg.acceptQuickRides == true then Row("Shift price", "Free Quick Ride (OPENSUM)", "ok")
   elseif price < WUBER_MIN_PRICE then Row("Wuber min price", OS.FormatMoney(price) .. " (< 1g)", "error", MkFix("Set 1g", "price1g", "10000"))
   else Row("Shift price", OS.FormatMoney(price) .. " (ok)", "ok") end
  end
  local wE, nE = wbOn and Num(wf.lastOwnEchoAt, 0) or 0, naOn and Num(nf.lastOwnEchoAt, 0) or 0
  if tm then Row("Your messages", "on " .. (wbOn and wC or nC) .. " (test)", "ok")
  elseif wE > 0 and (now - wE) <= 600 then Row("Your messages", "on " .. wC, "ok")
  elseif nE > 0 and (now - nE) <= 600 then Row("Your messages", "on " .. nC, "ok")
  else Row("Your messages", "no answer", "loading") end
  local wO, nO = wbOn and Num(wf.lastOtherHeardAt, 0) or 0, naOn and Num(nf.lastOtherHeardAt, 0) or 0
  if tm then Row("Other peers on ch", "active (test)", "ok")
  elseif wO > 0 and (now - wO) <= 300 then Row("Other peers on ch", AgeTxt(now - wO) .. " ago, " .. wC, "ok")
  elseif nO > 0 and (now - nO) <= 300 then Row("Other peers on ch", AgeTxt(now - nO) .. " ago, " .. nC, "ok")
  elseif wO > 0 or nO > 0 then Row("Other peers on ch", AgeTxt(now - max(wO, nO)) .. " ago", "loading")
  else Row("Other peers on ch", "not yet this shift", "loading") end
  local rAt = OS.Driver and Num(OS.Driver.lastRiderAskAt, 0) or 0
  if tm then Row("A rider asked you", "active (test)", "ok")
  elseif rAt > 0 then Row("A rider asked you", AgeTxt(now - rAt) .. " ago", (now - rAt) <= 900 and "ok" or "loading")
  else Row("A rider asked you", "not yet this shift", "loading") end
  hasProof = tm or (((wE > 0 and (now - wE) <= 600) or (nE > 0 and (now - nE) <= 600)) and ((wO > 0 and (now - wO) <= 300) or (nO > 0 and (now - nO) <= 300) or (rAt > 0 and (now - rAt) <= 900)))
  if not tm and (SafeBool(IsInGroup) or SafeBool(IsInRaid))
   and not (SafeBool(UnitIsGroupLeader, "player") or SafeBool(UnitIsGroupAssistant, "player")) then
   Row("Not party leader", "Cannot invite riders", "loading")
  end
 end
 local level, pFix, summary, firstE, firstL, nonNetE, netE = "ok", nil, tm and "Test Mode (sandbox)" or "Connected", nil, nil, false, 0
 for i = 1, #rows do
  local r = rows[i]
  if r.level == "error" then
   if not firstE then firstE = r end
   if r.adapterId then netE = netE + 1 else nonNetE = true end
   if not pFix and r.fix then pFix = r.fix end
  elseif r.level == "loading" and not firstL and not (hasProof and (r.label == "Other peers on ch" or r.label == "A rider asked you")) then firstL = r end
 end
 if firstE then
  local peerLive = naOn and wbOn and not nonNetE and netE == 1
   and ((firstE.adapterId == "wuber" and nf.joined) or (firstE.adapterId == "native" and wf.joined and wf.locked))
  level, summary = peerLive and "loading" or "error", firstE.label .. ": " .. firstE.value
 elseif firstL then
  level, summary = "loading", firstL.label .. ": " .. firstL.value
  for i = 1, #rows do if rows[i].level == "loading" and rows[i].fix then pFix = rows[i].fix; break end end
 end
 return { level = level, summary = summary, rows = rows, primaryFix = pFix }
end
function Host.RunFix(fix)
 if type(fix) ~= "table" or type(fix.kind) ~= "string" then return false, "invalid_fix" end
 local kind, target, tm = fix.kind:lower(), Str(fix.target, ""), OS.IsTestMode()
 if kind == "join" then
  local ch = San(target, 48)
  if ch == "" then return false, "invalid_target" end
  if OS.InCombat() or OS.IsRestricted() then OS.Print("Cannot join channel during combat. Type /join " .. ch .. " after combat."); return false, "combat" end
  if tm then OS.Print("[Test Mode] Simulated /join " .. ch .. "."); return true, "test_mode" end
  local na, wb = Host.Get("native"), Host.Get("wuber")
  local nf, wf = (na and IsFn(na.ReachFacts)) and na.ReachFacts() or nil, (wb and IsFn(wb.ReachFacts)) and wb.ReachFacts() or nil
  if (nf and nf.loginDeferred) or (wf and wf.loginDeferred) then
   OS.Print("Waiting for default chat channels to load before joining " .. ch .. "."); return false, "login_deferred"
  end
  local chLow = ch:lower()
  if chLow:sub(1, 10) == "opensummon" and na and IsFn(na.ClearRefusal) then pcall(na.ClearRefusal) end
  local cid, jerr = OS.JoinChan(ch)
  if jerr == "channel_cap" then OS.Print("Chat channel slots are full. Leave an unused channel (/leave <name>) first."); OS.Emit("NETWORKS_CHANGED"); return false, "channel_cap" end
  if chLow:sub(1, 5) == "wuber" and wb and IsFn(wb.ResetWalk) and (cid and cid > 0 or chLow == (OS.PlayerFaction() == "A" and "wuberridea" or "wuberrideh")) then pcall(wb.ResetWalk) end
  if cid and cid > 0 then
   if IsFn(OS.HideAddonChannel) then OS.HideAddonChannel(ch) end
   OS.Print("Joined channel " .. ch .. "."); OS.Emit("NETWORKS_CHANGED"); Host.PingAll(true); return true
  end
  OS.After(1.5, function()
   if OS.GetChannelIdByName(ch) <= 0 and not OS.InCombat() and not OS.IsRestricted() then
    OS.Print("Type /join " .. ch .. " in chat to join manually.")
    if IsFn(ChatFrame_OpenChat) then pcall(ChatFrame_OpenChat, "/join " .. ch) end
    OS.Emit("NETWORKS_CHANGED")
   end
  end)
  OS.Emit("NETWORKS_CHANGED")
  return false, "manual_join"
 elseif kind == "enable_nets" then
  if not tm and (OS.InCombat() or OS.IsRestricted()) then OS.Print("Cannot enable networks during combat."); return false, "combat" end
  local tgt = target:lower()
  if tgt == "" or tgt == "all" then
   Host.SetEnabled("native", true); Host.SetEnabled("wuber", true)
   OS.Print(tm and "[Test Mode] Enabled network adapters." or "Enabled OPENSUM and Wuber Bridge networks.")
   return true, tm and "test_mode" or nil
  end
  local a = Host.Get(tgt)
  if not a or a.isStub then return false, "invalid_target" end
  Host.SetEnabled(a.id, true)
  OS.Print((tm and "[Test Mode] Enabled " or "Enabled ") .. Str(a.label, a.id) .. ".")
  return true, tm and "test_mode" or nil
 elseif kind == "price1g" or kind == "price50s" then
  if OS.Driver and IsFn(OS.Driver.SetPrice) then
   OS.Driver.SetPrice(WUBER_MIN_PRICE)
   OS.Print(tm and "[Test Mode] Set shift price to 1g (Wuber minimum)." or "Shift price set to 1g (minimum for Wuber visibility).")
   return true, tm and "test_mode" or nil
  end
  return false, "unavailable"
 elseif kind == "resume_shift" then
  if OS.Driver and IsFn(OS.Driver.Resume) then OS.Driver.Resume(); return true, tm and "test_mode" or nil end
  return false, "unavailable"
 elseif kind == "open_drive" or kind == "open_settings" then
  local tab = (kind == "open_settings") and "settings" or "drive"
  if OS.MainWindow and IsFn(OS.MainWindow.ShowTab) then
   OS.MainWindow.ShowTab(tab)
   if tm then OS.Print("[Test Mode] Opened " .. tab .. " tab."); return true, "test_mode" end
   return true
  end
  if tm then OS.Print("[Test Mode] Simulated opening " .. tab .. " tab."); return true, "test_mode" end
  return false, "unavailable"
 end
 return false, "unknown_fix"
end
function Host.PingCooldownRemaining() local r = PING_GAP - (OS.Now() - lastPing); return r <= 0 and 0 or ceil(r) end
function Host.PingAll(force)
 local now = OS.Now()
 if not force and (now - lastPing) < PING_GAP then return 0, ceil(PING_GAP - (now - lastPing)) end
 local sent = 0
 for i = 1, #order do
  local a = adapters[order[i]]
  if a and Host.IsEnabled(a.id) and not a.readOnly and IsFn(a.Ping) and SentNow(pcall(a.Ping, a)) then sent = sent + 1 end
 end
 if sent > 0 then lastPing = now end
 return sent, 0
end
local function UsableAdapter(id, isQr)
 if type(id) ~= "string" or id == "" then return nil end
 local low = id:lower()
 if low == "whisper" or low == "chat" or (isQr and low == "wuber") then return nil end
 local a = Host.Get(low)
 return (a and Host.IsEnabled(a.id) and not a.readOnly) and a or nil
end
local function PickSendAdapter(adapterId, sources, isQuickRide)
 if adapterId == "whisper" or adapterId == "chat" then return nil end
 local isQr = isQuickRide and true or false
 local winner = UsableAdapter(adapterId, isQr)
 if winner then return winner end
 if type(sources) == "table" and #sources > 0 then
  for i = 1, #sources do local sa = UsableAdapter(sources[i], isQr); if sa then return sa end end
  return nil
 end
 return adapterId == nil and UsableAdapter("native", isQr) or nil
end
local function SendCall(aid, m, ...)
 local a = PickSendAdapter(aid)
 if a and IsFn(a[m]) then
  local ok, res, err = pcall(a[m], a, ...)
  if not ok then return false, res end
  return res and true or false, err
 end
 return false, "no_adapter"
end
function Host.SendRequest(driver, req)
 if type(driver) ~= "table" then return false, nil, "invalid_driver" end
 local a = PickSendAdapter(driver.adapterId, driver.sources, type(req) == "table" and req.isQuickRide == true)
 if not a or a.readOnly or not IsFn(a.SendRequest) then return false, nil, "no_adapter" end
 local sr = req
 if type(req) == "table" and req.destWire == nil and type(driver.destWire) == "string" and driver.destWire ~= "" then
  sr = { id = req.id, dest = req.dest, destWire = driver.destWire, price = req.price, note = req.note, isQuickRide = req.isQuickRide }
 end
 local ok, res, err = pcall(a.SendRequest, a, driver.rawName or driver.name, sr)
 if not ok then return false, a.id, res end
 return res and true or false, a.id, err
end
function Host.SendAccept(a, t, i, p, e) return SendCall(a, "SendAccept", t, i, p, e) end
function Host.SendDecline(a, t, i, r) return SendCall(a, "SendDecline", t, i, r) end
function Host.SendCancel(a, t, i) return SendCall(a, "SendCancel", t, i) end
function Host.SendQueuePos(a, t, i, p, e, f) return SendCall(a, "SendQueuePos", t, i, p, e, f) end
function Host.SendStage(a, t, i, s, py, cr) return SendCall(a, "SendStage", t, i, s, py, cr) end
function Host.SendLanded(a, t, i) return SendCall(a, "SendLanded", t, i) end
function Host.SendSummonAccepted(a, t, i) return SendCall(a, "SendSummonAccepted", t, i) end
function Host.OnIncomingRequest(aid, req) if type(req) == "table" then req.adapterId = aid; OS.Emit("RIDE_REQUEST", req) end end
function Host.OnRideEvent(aid, evt) if type(evt) == "table" then evt.adapterId = aid; OS.Emit("RIDE_EVENT", evt) end end
function Host.FlushCombatDeferred()
 if OS.IsRestricted() then return end
 if dirtyCloseShift then local sh = dirtyCloseShift; dirtyCloseShift = nil; Host.CloseShift(sh)
 elseif dirtyBroadcast then
  dirtyBroadcast = false
  if OS.Driver and OS.Driver.IsBroadcasting and OS.Driver.IsBroadcasting() then Host.BroadcastShift(OS.Driver.GetShift()) end
 end
end
OS.On("BLOCKLIST_CHANGED", BumpDriversVersion)
OS.On("TESTMODE_CHANGED", BumpDriversVersion)
OS.On("DB_READY", BumpDriversVersion)
OS.On("DRIVERS_CHANGED", function() if not inSelfEmit then BumpDriversVersion() end end)
OS.Every(5, function()
 Host.Prune()
 if Host.HasCombatDeferred() and not OS.IsRestricted() then
  if OS.Driver and IsFn(OS.Driver.OnCombatExit) then OS.Driver.OnCombatExit() end
  Host.FlushCombatDeferred()
 end
 if OS.Driver and OS.Driver.IsBroadcasting and OS.Driver.IsBroadcasting() then
  local now = OS.Now()
  if nextBeaconAt <= 0 then ScheduleNextBeacon(now)
  elseif now >= nextBeaconAt then Host.BroadcastShift(OS.Driver.GetShift()) end
 end
end)
