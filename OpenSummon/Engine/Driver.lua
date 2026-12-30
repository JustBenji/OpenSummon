-- OpenSummon: Engine/Driver.lua
local _, OS = ...
local D = {}
OS.Driver = D
local floor, max, min, ceil = math.floor, math.max, math.min, math.ceil
local tremove, tconcat = table.remove, table.concat
local type, pcall, pairs, ipairs, tostring, tonumber, next = type, pcall, pairs, ipairs, tostring, tonumber, next
local INVITE_TTL, QR_ACCEPT_TIMEOUT, SUMMON_SPELL_ID = 60, 5, 698
D.state, D.pauseReason, D.manualPause, D.manualPauseReason, D.autoPausedReason = "closed", nil, false, nil, nil
D.queue, D.crewOnline, D.crewStatus, D.rosterKeys, D.pendingInvites = {}, {}, {}, {}, {}
D.pendingSummonReqId, D.pendingSummonAt, D.castingReqId, D.lastSummonCastAt, D.lastSummonFailAt, D.lastRiderAskAt = nil, 0, nil, 0, 0, 0
local lastBagShardCount, lastScanSeats, lastScanCanInv, offlineEvictArmed = nil, nil, nil, false
local ClearEntryRefs, BroadcastQueuePositions, BroadcastShiftIfAvailabilityChanged, FindEntry, CrewNamesForStage
local function DrvDb() return (OS.db and OS.db.driver) or {} end
local function Floor0(v, fb) return max(0, floor(OS.Num(v, fb or 0))) end
local function IsAddon(id) return id and id ~= "whisper" end
local function EmitChg() OS.Emit("DRIVER_CHANGED") end
local function ResetTrade() D.tradeState = { open = false, reqId = nil, offered = 0, closedAt = 0, printed = false } end
ResetTrade()
local function SafeBoolCall(fn, ...)
  if type(fn) ~= "function" then return false end
  local ok, res = pcall(fn, ...)
  return (ok and not OS.IsSecret(res) and res) and true or false
end
local function IsInRaidSafe() return SafeBoolCall(IsInRaid) end
local function IsInGroupSafe() return SafeBoolCall(IsInGroup) end
local function GetGroupMembersSafe()
  if type(GetNumGroupMembers) == "function" then
    local ok, n = pcall(GetNumGroupMembers)
    if ok and not OS.IsSecret(n) and type(n) == "number" and n >= 0 then return floor(n) end
  end
  return 0
end
local function SafeUnitName(unit)
  if type(UnitName) ~= "function" then return nil, nil end
  local ok, nm, realm = pcall(UnitName, unit)
  if not ok or OS.IsSecret(nm) or type(nm) ~= "string" or nm == "" then return nil, nil end
  return nm, (not OS.IsSecret(realm) and type(realm) == "string" and realm ~= "") and realm or nil
end
local function SafeUnitConnected(unit)
  if type(UnitIsConnected) ~= "function" then return true end
  return SafeBoolCall(UnitIsConnected, unit)
end
local function CanInviteOrManage(reqGroup)
  if not (IsInGroupSafe() or IsInRaidSafe()) then return not reqGroup end
  return SafeBoolCall(UnitIsGroupLeader, "player") or SafeBoolCall(UnitIsGroupAssistant, "player")
end
local function InviteUnitSafe(target)
  local t = OS.FullName(target)
  if t == "" then return false end
  if OS.IsTestMode() then OS.Print("[Test Mode] Simulated invite to " .. OS.CleanName(t) .. "."); return true end
  if type(C_PartyInfo) == "table" and type(C_PartyInfo.InviteUnit) == "function" then return pcall(C_PartyInfo.InviteUnit, t) and true or false
  elseif type(InviteUnit) == "function" then return pcall(InviteUnit, t) and true or false end
  return false
end
local function MatchUnitTokens(prefix, count, targetKey)
  for i = 1, count do
    local tok = prefix .. i
    local nm, realm = SafeUnitName(tok)
    if nm and OS.Key(realm and (nm .. "-" .. realm) or nm) == targetKey then return tok end
  end
  return nil
end
function D.FindUnitToken(nameOrKey)
  local tk = OS.Key(nameOrKey)
  if tk == "" then return nil end
  if IsInRaidSafe() then
    local n = GetGroupMembersSafe()
    local tok = MatchUnitTokens("raid", (n <= 0 or n > 40) and 40 or n, tk)
    if tok then return tok end
  end
  return MatchUnitTokens("party", 4, tk)
end
local function PrunePendingInvites()
  local now, n, rev = OS.Now(), 0, false
  for key, exp in pairs(D.pendingInvites) do
    if D.rosterKeys[key] then D.pendingInvites[key] = nil
    elseif now >= exp then
      D.pendingInvites[key] = nil
      for i = 1, #D.queue do
        local e = D.queue[i]
        if e.key == key and e.stage == "invited" then e.stage = "accepted"; rev = true end
      end
    else n = n + 1 end
  end
  return n, rev
end
local function NeedCrewExternal()
  if D.state ~= "closed" then return true end
  local mw = OS.MainWindow
  return (mw and mw.activeTab == "drive" and mw.frame and type(mw.frame.IsShown) == "function" and mw.frame:IsShown()) and true or false
end
function D.ScanRoster()
  local prevRoster, roster, inRaid, inGroup = D.rosterKeys, {}, IsInRaidSafe(), IsInGroupSafe()
  if inRaid then
    for i = 1, min(GetGroupMembersSafe(), 40) do
      local tok, nm, online = "raid" .. i, nil, true
      if type(GetRaidRosterInfo) == "function" then
        local ok, rName, _, _, _, _, _, _, rOn = pcall(GetRaidRosterInfo, i)
        if ok and not OS.IsSecret(rName) and type(rName) == "string" and rName ~= "" then
          nm = rName
          if not OS.IsSecret(rOn) and rOn ~= nil then online = rOn and true or false else online = SafeUnitConnected(tok) end
        end
      end
      if not nm then
        local uNm, uRlm = SafeUnitName(tok)
        if uNm then nm = uRlm and (uNm .. "-" .. uRlm) or uNm; online = SafeUnitConnected(tok) end
      end
      if nm then
        local k = OS.Key(nm)
        if k ~= "" then roster[k] = { unit = tok, name = OS.CleanName(nm), online = online } end
      end
    end
  elseif inGroup then
    local selfName = OS.PlayerName()
    local selfKey = OS.Key(selfName)
    if selfKey ~= "" then roster[selfKey] = { unit = "player", name = selfName, online = true } end
    for i = 1, 4 do
      local tok = "party" .. i
      local uNm, uRlm = SafeUnitName(tok)
      if uNm then
        local full = uRlm and (uNm .. "-" .. uRlm) or uNm
        local k = OS.Key(full)
        if k ~= "" then roster[k] = { unit = tok, name = OS.CleanName(full), online = SafeUnitConnected(tok) } end
      end
    end
  end
  D.rosterKeys = roster
  local now = OS.Now()
  local _, changed = PrunePendingInvites()
  local evicted, hasOffline = false, false
  for i = #D.queue, 1, -1 do
    local e = D.queue[i]
    local pm, cm, ps = prevRoster[e.key], roster[e.key], e.stage
    if (pm and pm.unit) ~= (cm and cm.unit) or (pm and pm.online) ~= (cm and cm.online) then changed = true end
    if cm and e.status == "accepted" and (ps == "invited" or ps == "accepted") then e.stage = "joined"; e.qrExpiresAt = nil
    elseif not e._testMode and not cm and ps == "joined" then e.stage = "accepted" end
    if e.stage ~= ps then changed = true end
    if not e._testMode and cm and not cm.online and e.stage ~= "arrived" and e.stage ~= "paid" then
      e.offlineSince = e.offlineSince or now
      if now >= e.offlineSince and (now - e.offlineSince) >= 60 then
        ClearEntryRefs(e); tremove(D.queue, i); evicted, changed = true, true
      else hasOffline = true end
    else e.offlineSince = nil end
  end
  if hasOffline and not offlineEvictArmed then
    offlineEvictArmed = true
    OS.After(60, function() offlineEvictArmed = false; if #D.queue > 0 then D.ScanRoster() end end)
  end
  local nextSeats, canInv = D.ComputeSeats(), CanInviteOrManage(false)
  if nextSeats ~= lastScanSeats or canInv ~= lastScanCanInv then lastScanSeats, lastScanCanInv, changed = nextSeats, canInv, true end
  local crewChanged = (type(DrvDb().crew) == "table") and (D.SyncCrewStatuses(false, true, NeedCrewExternal()) and true or false) or false
  if evicted then BroadcastQueuePositions(); D.EvaluateAutoPause(); BroadcastShiftIfAvailabilityChanged() end
  if crewChanged or (changed and (D.state ~= "closed" or #D.queue > 0 or evicted)) then EmitChg() end
  return roster
end
local CREW_EXT_CACHE_TTL, lastExternalRefreshAt, externalScanPending, crewExtCacheAt = 5, 0, false, -1
local crewExtOnline, crewExtChecked = {}, {}
local function InvalidateCrewExternalCache() crewExtCacheAt, crewExtOnline, crewExtChecked = -1, {}, {} end
function D.RequestCrewExternalRefresh()
  OS.EnsureDB()
  local crew = DrvDb().crew
  if type(crew) ~= "table" or #crew == 0 then return false end
  local needExt = false
  for i = 1, #crew do
    local k = OS.Key(crew[i])
    if k ~= "" and not D.rosterKeys[k] then needExt = true; break end
  end
  if not needExt then return false end
  D.SyncCrewStatuses(false, true, true)
  local now = OS.Now()
  if lastExternalRefreshAt > 0 and (now - lastExternalRefreshAt) < 60 then return false end
  lastExternalRefreshAt = now
  if type(C_FriendList) == "table" and type(C_FriendList.ShowFriends) == "function" then pcall(C_FriendList.ShowFriends) end
  if SafeBoolCall(IsInGuild) then
    if type(C_GuildInfo) == "table" and type(C_GuildInfo.GuildRoster) == "function" then pcall(C_GuildInfo.GuildRoster)
    elseif type(GuildRoster) == "function" then pcall(GuildRoster) end
  end
  return true
end
local function ScanCrewExternalStatus(missingKeys)
  local found, rem = {}, 0
  for _ in pairs(missingKeys) do rem = rem + 1 end
  if rem == 0 then return found end
  if type(C_FriendList) == "table" and type(C_FriendList.GetFriendInfo) == "function" then
    for k, cleanName in pairs(missingKeys) do
      if not found[k] then
        local ok, info = pcall(C_FriendList.GetFriendInfo, cleanName)
        if ok and not OS.IsSecret(info) and type(info) == "table" and not OS.IsSecret(info.connected) and info.connected == true then
          found[k] = true; rem = rem - 1
        end
      end
    end
  end
  if rem > 0 and SafeBoolCall(IsInGuild) and type(GetNumGuildMembers) == "function" and type(GetGuildRosterInfo) == "function" then
    local okN, total = pcall(GetNumGuildMembers)
    if okN and not OS.IsSecret(total) and type(total) == "number" and total > 0 then
      for i = 1, min(floor(total), 1000) do
        local okR, gName, _, _, _, _, _, _, _, gOn = pcall(GetGuildRosterInfo, i)
        if okR and not OS.IsSecret(gOn) and gOn == true and not OS.IsSecret(gName) and type(gName) == "string" and gName ~= "" then
          local gk = OS.Key(gName)
          if missingKeys[gk] and not found[gk] then
            found[gk] = true; rem = rem - 1
            if rem <= 0 then break end
          end
        end
      end
    end
  end
  return found
end
function D.SyncCrewStatuses(emitIfChanged, useCache, allowExternal)
  OS.EnsureDB()
  local crew = DrvDb().crew
  if type(crew) ~= "table" or #crew == 0 then return false end
  local scanExt, missingKeys, hasMissing = (allowExternal ~= false), {}, false
  if scanExt then
    for i = 1, #crew do
      local k = OS.Key(crew[i])
      if k ~= "" and not D.rosterKeys[k] then missingKeys[k] = OS.CleanName(crew[i]); hasMissing = true end
    end
  end
  local extOnline = {}
  if hasMissing then
    local now = OS.Now()
    local okCache = useCache and crewExtCacheAt >= 0 and now >= crewExtCacheAt and (now - crewExtCacheAt) < CREW_EXT_CACHE_TTL
    if okCache then
      for k in pairs(missingKeys) do if not crewExtChecked[k] then okCache = false; break end end
    end
    if okCache then extOnline = crewExtOnline
    else
      extOnline = ScanCrewExternalStatus(missingKeys)
      crewExtCacheAt, crewExtOnline, crewExtChecked = now, extOnline, {}
      for k in pairs(missingKeys) do crewExtChecked[k] = true end
    end
  end
  local changed = false
  for i = 1, #crew do
    local k = OS.Key(crew[i])
    if k ~= "" then
      local m, nxt = D.rosterKeys[k], nil
      if m then nxt = m.online and "group" or "offline"
      elseif not scanExt then nxt = (D.crewStatus[k] == "online") and "online" or "offline"
      else nxt = extOnline[k] and "online" or "offline" end
      local nxtOn = (nxt == "group" or nxt == "online")
      if D.crewStatus[k] ~= nxt or D.crewOnline[k] ~= nxtOn then
        D.crewStatus[k], D.crewOnline[k], changed = nxt, nxtOn, true
      end
    end
  end
  if changed and emitIfChanged then EmitChg() end
  return changed
end
function D.ComputeSeats()
  local d = DrvDb()
  local mode, inRaid, inGroup = OS.Str(d.seatsMode, "auto"):lower(), IsInRaidSafe(), IsInGroupSafe()
  if mode == "manual" then return min(inRaid and 39 or 4, Floor0(d.seats, 3)) end
  local cap, members = (inRaid or (mode == "raid" and not inGroup)) and 40 or 5, 1
  if inRaid or inGroup then
    local n = GetGroupMembersSafe()
    if n > 0 then members = n
    else
      local cnt = 0
      for _ in pairs(D.rosterKeys) do cnt = cnt + 1 end
      members = max(1, cnt)
    end
  end
  return max(0, cap - members - PrunePendingInvites())
end
local cachedCoordsAt, cachedMapID, cachedX, cachedY = -1, 0, 0, 0
local function CachedDriverCoords()
  local now = OS.Now()
  if cachedCoordsAt >= 0 and (now - cachedCoordsAt) < 0.5 and now >= cachedCoordsAt then return cachedMapID, cachedX, cachedY end
  local mapID, x, y = OS.Places.Coords()
  cachedMapID, cachedX, cachedY, cachedCoordsAt = mapID or 0, x or 0, y or 0, now
  return cachedMapID, cachedX, cachedY
end
local function ComputeAvailability(d)
  d = d or DrvDb()
  local active = 0
  for i = 1, #D.queue do
    local st = D.queue[i].status
    if st == "pending" or st == "accepted" then active = active + 1 end
  end
  local seats, state = D.ComputeSeats(), D.state == "closed" and "offline" or D.state
  local qr = (d.acceptQuickRides == true and d.autoInvite ~= false and OS.IsQuickRideEligible()
    and D.state == "open" and active == 0 and seats > 0
    and not OS.InCombat() and not OS.IsRestricted() and not OS.PlayerIsAFK()
    and not OS.PlayerIsDead() and CanInviteOrManage(false)) and true or false
  return state, qr, active, seats
end
local function BuildShift(d, state, qr, active, seats)
  d = d or DrvDb()
  local mapID, x, y = CachedDriverCoords()
  return {
    name = OS.PlayerName(), dest = OS.Sanitize(d.dest or "Orgrimmar", 40),
    mapID = mapID, x = x, y = y, price = Floor0(d.price, 0),
    seats = seats, queue = active, state = state, faction = OS.PlayerFaction(),
    note = OS.Sanitize(d.note or "", 48), realm = OS.PlayerRealm(), avgSummon = 0, quickRide = qr,
  }
end
function D.GetShift()
  local d = DrvDb()
  local state, qr, active, seats = ComputeAvailability(d)
  return BuildShift(d, state, qr, active, seats)
end
function D.IsBroadcasting() return D.state ~= "closed" end
local lastBroadcastSig = nil
local function AvailSig(st, qr, ac, se) return tostring(st) .. "|" .. tostring(qr) .. "|" .. tostring(ac) .. "|" .. tostring(se) end
local function BroadcastShiftNow(sh)
  local shift = sh or D.GetShift()
  lastBroadcastSig = AvailSig(shift.state, shift.quickRide, shift.queue, shift.seats)
  OS.AdapterHost.BroadcastShift(shift)
  return shift
end
BroadcastShiftIfAvailabilityChanged = function()
  if not D.IsBroadcasting() then lastBroadcastSig = nil; return false end
  local d = DrvDb()
  local st, qr, ac, se = ComputeAvailability(d)
  local sig = AvailSig(st, qr, ac, se)
  if sig == lastBroadcastSig then return false end
  lastBroadcastSig = sig
  OS.AdapterHost.BroadcastShift(BuildShift(d, st, qr, ac, se))
  return true
end
function D.IsAutoInviteEnabled() OS.EnsureDB(); return OS.db.driver.autoInvite ~= false end
function D.SetAutoInvite(on)
  OS.EnsureDB()
  local want = on and true or false
  OS.db.driver.autoInvite = want
  if not want and OS.db.driver.acceptQuickRides == true then
    OS.db.driver.acceptQuickRides = false
    OS.Print("Quick Ride turned off (Auto-Invite is off).")
    if D.IsBroadcasting() then BroadcastShiftNow() end
  else BroadcastShiftIfAvailabilityChanged() end
  EmitChg(); return true
end
function D.SetAcceptQuickRides(on)
  OS.EnsureDB()
  local want = on and true or false
  if want and not OS.IsQuickRideEligible() then OS.db.driver.acceptQuickRides = false; EmitChg(); return false, "not_eligible" end
  if want and OS.db.driver.autoInvite == false then
    OS.db.driver.acceptQuickRides = false
    OS.Print("Auto-invite must be enabled to turn on Quick Ride.")
    EmitChg(); return false, "auto_invite_off"
  end
  OS.db.driver.acceptQuickRides = want
  if D.IsBroadcasting() then BroadcastShiftNow() end
  EmitChg(); return true
end
local function ResetAdapterReachProofs()
  if not OS.AdapterHost then return end
  for _, id in ipairs({ "wuber", "native" }) do
    local a = OS.AdapterHost.Get(id)
    if a and type(a.ResetReachProofs) == "function" then a.ResetReachProofs() end
  end
end
function D.NoteRiderAsk() if D.IsBroadcasting() then D.lastRiderAskAt = OS.Now() end end
local INVITE_COOLDOWN_TTL, RECENT_COMPLETED_TTL, MAX_TRACKED_KEYS = 60, 1800, 200
local recentCompleted, ratedReqIds, inviteCooldown = {}, {}, {}
local function PruneTimedMap(t, ttl, now, keepFn)
  now = now or OS.Now()
  local n = 0
  for k, ts in pairs(t) do
    if (type(ts) ~= "number" or now < ts or (now - ts) >= ttl) and not (keepFn and keepFn(k)) then t[k] = nil else n = n + 1 end
  end
  if n > MAX_TRACKED_KEYS then
    for k in pairs(t) do
      if not (keepFn and keepFn(k)) then t[k] = nil; n = n - 1; if n <= MAX_TRACKED_KEYS then break end end
    end
  end
end
local function KeepRatedKey(k) return recentCompleted[k] ~= nil or (FindEntry and FindEntry(k) ~= nil) end
local function RememberCompleted(e)
  if not e or not e.id then return end
  local now = OS.Now()
  for k, v in pairs(recentCompleted) do
    if (now - v.at) > RECENT_COMPLETED_TTL then recentCompleted[k], ratedReqIds[k] = nil, nil end
  end
  recentCompleted[e.id] = { key = e.key, rider = e.rider, rawRider = e.rawRider or e.rider, at = now }
  PruneTimedMap(ratedReqIds, RECENT_COMPLETED_TTL, now, KeepRatedKey)
end
local declineAt, declineWin, pendingDeclines = {}, {}, {}
local function FlushPendingDeclines()
  if #pendingDeclines == 0 or OS.IsRestricted() then return end
  local now, q = OS.Now(), pendingDeclines
  pendingDeclines = {}
  for i = 1, #q do
    local d = q[i]
    if now >= d[5] and (now - d[5]) < 30 then OS.AdapterHost.SendDecline(d[1], d[2], d[3], d[4]) end
  end
end
local function SendDeclineIfAddon(adapterId, target, id, reason, throttled)
  if not IsAddon(adapterId) then return false end
  local now = OS.Now()
  if throttled then
    local sk = OS.Key(target)
    if sk ~= "" and declineAt[sk] and now >= declineAt[sk] and (now - declineAt[sk]) < 5 then return false, "throttled" end
    local j = 1
    for i = 1, #declineWin do if now >= declineWin[i] and (now - declineWin[i]) < 10 then declineWin[j] = declineWin[i]; j = j + 1 end end
    for i = j, #declineWin do declineWin[i] = nil end
    if #declineWin >= 10 then return false, "throttled" end
    if sk ~= "" then declineAt[sk] = now; PruneTimedMap(declineAt, 5, now) end
    declineWin[#declineWin + 1] = now
  end
  local sent, err = OS.AdapterHost.SendDecline(adapterId, target, id, reason)
  if not sent and err == "restricted" and reason ~= "timeout" then
    local j = 1
    for i = 1, #pendingDeclines do local d = pendingDeclines[i]; if now >= d[5] and (now - d[5]) < 30 then pendingDeclines[j] = d; j = j + 1 end end
    for i = j, #pendingDeclines do pendingDeclines[i] = nil end
    for i = 1, #pendingDeclines do if pendingDeclines[i][3] == id then return sent, err end end
    if #pendingDeclines >= 8 then tremove(pendingDeclines, 1) end
    pendingDeclines[#pendingDeclines + 1] = { adapterId, target, id, reason, now }
  end
  return sent, err
end
local function EmitShiftFieldChanged() if D.IsBroadcasting() then BroadcastShiftNow() end; EmitChg() end
function D.Open(dest, price, seats, note)
  OS.EnsureDB()
  local d = OS.db.driver
  if dest and OS.Sanitize(dest, 40) ~= "" then d.dest = OS.Places.Normalize(dest) end
  if price ~= nil then d.price = Floor0(price, d.price) end
  if seats ~= nil then d.seats = min(39, Floor0(seats, d.seats)) end
  if note ~= nil then d.note = OS.Sanitize(note, 48) end
  D.manualPause, D.manualPauseReason, D.autoPausedReason, D.pauseReason = false, nil, nil, nil
  D.lastRiderAskAt, D.lastSummonFailAt, cachedCoordsAt, lastBagShardCount, lastScanSeats, lastScanCanInv = 0, 0, -1, nil, nil, nil
  ResetAdapterReachProofs()
  local wb = OS.AdapterHost and OS.AdapterHost.Get("wuber")
  if wb and type(wb.ResetWalk) == "function" then wb.ResetWalk() end
  D.state = "open"
  D.SyncCrewStatuses(false, true, true)
  if not D.EvaluateAutoPause() then BroadcastShiftNow() end
  if OS.IsTestMode() and OS.TestMode and type(OS.TestMode.OnDriverOpen) == "function" then OS.TestMode.OnDriverOpen() end
  EmitChg(); return D.state
end
function D.Pause(reason)
  if D.state == "closed" then return D.state end
  D.state, D.manualPause, D.manualPauseReason = "paused", true, reason or "manual"
  D.pauseReason = D.manualPauseReason
  BroadcastShiftNow(); EmitChg(); return D.state
end
function D.Resume()
  if D.state == "closed" then return D.state end
  D.manualPause, D.manualPauseReason, D.pauseReason, lastBagShardCount, D.state = false, nil, nil, nil, "open"
  if not D.EvaluateAutoPause() then BroadcastShiftNow() end
  if OS.IsTestMode() and OS.TestMode and type(OS.TestMode.OnDriverOpen) == "function" then OS.TestMode.OnDriverOpen() end
  EmitChg(); return D.state
end
function D.Close()
  if D.state == "closed" then return D.state end
  local shift = D.GetShift()
  for i = 1, #D.queue do
    local e = D.queue[i]
    if e then SendDeclineIfAddon(e.adapterId, e.rawRider or e.rider, e.id, "closed") end
  end
  D.queue, D.pendingInvites = {}, {}
  D.pendingSummonReqId, D.pendingSummonAt, D.castingReqId, D.lastRiderAskAt, D.lastSummonFailAt = nil, 0, nil, 0, 0
  ResetAdapterReachProofs(); ResetTrade()
  D.state, D.pauseReason, D.manualPause, D.manualPauseReason, D.autoPausedReason = "closed", nil, false, nil, nil
  lastBroadcastSig, cachedCoordsAt, lastBagShardCount, lastScanSeats, lastScanCanInv = nil, -1, nil, nil, nil
  PruneTimedMap(inviteCooldown, INVITE_COOLDOWN_TTL)
  OS.AdapterHost.CloseShift(shift); EmitChg(); return D.state
end
function D.SetPrice(price) OS.EnsureDB(); OS.db.driver.price = Floor0(price, 0); EmitShiftFieldChanged() end
function D.SetSeats(seats) OS.EnsureDB(); OS.db.driver.seats = min(39, Floor0(seats, 3)); EmitShiftFieldChanged() end
function D.SetSeatsMode(mode)
  OS.EnsureDB()
  local m = OS.Str(mode, "auto"):lower()
  OS.db.driver.seatsMode = (m == "auto" or m == "raid" or m == "manual") and m or "auto"
  EmitShiftFieldChanged()
end
function D.UpdateShiftFields(dest, price, note)
  OS.EnsureDB()
  local d, changed = OS.db.driver, false
  if dest ~= nil then
    local nd = OS.Sanitize(dest, 40)
    if nd ~= "" then local norm = OS.Places.Normalize(nd); if norm ~= "" and d.dest ~= norm then d.dest, changed = norm, true end end
  end
  if price ~= nil then local np = Floor0(price, 0); if d.price ~= np then d.price, changed = np, true end end
  if note ~= nil then local nn = OS.Sanitize(note, 48); if (d.note or "") ~= nn then d.note, changed = nn, true end end
  if changed then EmitShiftFieldChanged() end
  return changed
end
function D.EvaluateAutoPause()
  if D.state == "closed" then return false end
  local restricted, rReason = OS.IsRestricted()
  local d = DrvDb()
  if not d.autoPause then
    D.autoPausedReason = nil
    if D.manualPause then D.state, D.pauseReason = "paused", D.manualPauseReason or "manual"; return true end
    if D.state == "paused" then D.state, D.pauseReason = "open", nil; BroadcastShiftNow(); EmitChg() end
    return false
  end
  local minShards, inFlight = Floor0(d.minShards, 1), 0
  for i = 1, #D.queue do
    local st = D.queue[i].stage
    if st == "invited" or st == "joined" or st == "summoning" then inFlight = inFlight + 1 end
  end
  local shards = OS.ShardCount()
  lastBagShardCount = shards
  local reason = nil
  if OS.PlayerIsDead() then reason = "dead"
  elseif restricted and not (rReason == "combat" and d.holdInCombat) then reason = rReason or "combat"
  elseif OS.PlayerInInstance() then reason = "instance"
  elseif OS.PlayerOnTaxi() then reason = "taxi"
  elseif OS.PlayerIsAFK() then reason = "afk"
  elseif (shards - inFlight) < max(1, minShards) then reason = "shards" end
  D.autoPausedReason = reason
  local pr = D.manualPause and (D.manualPauseReason or "manual") or reason
  if pr then
    if D.state ~= "paused" or D.pauseReason ~= pr then D.state, D.pauseReason = "paused", pr; BroadcastShiftNow(); EmitChg() end
    return true
  elseif D.state == "paused" then
    D.state, D.pauseReason = "open", nil; BroadcastShiftNow(); EmitChg()
  end
  return false
end
function D.CrewList()
  OS.EnsureDB()
  local crew, out = OS.db.driver.crew, {}
  for i = 1, #crew do
    local nm = crew[i]
    local k = OS.Key(nm)
    local st = D.crewStatus[k] or (D.crewOnline[k] and "online" or "offline")
    out[i] = { name = nm, key = k, status = st, online = (st == "group" or st == "online") }
  end
  return out
end
function D.AddCrew(name)
  OS.EnsureDB()
  local clean, key, crew = OS.CleanName(name), OS.Key(name), OS.db.driver.crew
  if key == "" then return false, "empty" end
  for i = 1, #crew do if OS.Key(crew[i]) == key then return false, "duplicate" end end
  if #crew >= 3 then return false, "max" end
  crew[#crew + 1] = clean
  InvalidateCrewExternalCache(); D.SyncCrewStatuses(false, true, true); EmitChg(); return true
end
function D.RemoveCrew(name)
  OS.EnsureDB()
  local key, crew = OS.Key(name), OS.db.driver.crew
  for i = #crew, 1, -1 do
    if OS.Key(crew[i]) == key then
      tremove(crew, i); D.crewOnline[key], D.crewStatus[key] = nil, nil
      InvalidateCrewExternalCache(); EmitChg(); return true
    end
  end
  return false
end
function D.InviteCrew()
  if OS.IsRestricted() then return 0, "restricted" end
  if not CanInviteOrManage(false) then OS.Print("Only the party/raid leader or assistant can invite crew."); return 0, "not_leader" end
  OS.EnsureDB()
  local crew, selfKey, cnt = OS.db.driver.crew or {}, OS.Key(OS.PlayerName()), 0
  for i = 1, #crew do
    local nm, k = crew[i], OS.Key(crew[i])
    if k ~= "" and k ~= selfKey and not D.rosterKeys[k] and InviteUnitSafe(nm) then
      D.pendingInvites[k] = OS.Now() + INVITE_TTL; cnt = cnt + 1
    end
  end
  if cnt > 0 then EmitShiftFieldChanged() end
  return cnt
end
FindEntry = function(reqId)
  for i = 1, #D.queue do if D.queue[i].id == reqId then return D.queue[i], i end end
  return nil, nil
end
local function ResolveEntry(reqId)
  if reqId ~= nil then return FindEntry(reqId) end
  return D.queue[1]
end
BroadcastQueuePositions = function()
  local pos = 0
  for i = 1, #D.queue do
    local e = D.queue[i]
    if e.status == "pending" or e.status == "accepted" then
      pos = pos + 1
      if not (e.isQuickRide and e.stage == "queued") then OS.AdapterHost.SendQueuePos(e.adapterId, e.rawRider or e.rider, e.id, pos, pos * 45) end
    end
  end
end
CrewNamesForStage = function()
  local names, crew = {}, DrvDb().crew or {}
  for i = 1, #crew do names[i] = crew[i] end
  return names
end
local function SendStage(e, st)
  if IsAddon(e.adapterId) then return OS.AdapterHost.SendStage(e.adapterId, e.rawRider or e.rider, e.id, st, OS.PlayerName(), CrewNamesForStage()) end
  return true
end
ClearEntryRefs = function(e)
  if not e then return end
  e.qrExpiresAt = nil
  if e.key then D.pendingInvites[e.key] = nil end
  if D.pendingSummonReqId == e.id then D.pendingSummonReqId, D.pendingSummonAt = nil, 0 end
  if D.castingReqId == e.id then D.castingReqId = nil end
end
local function RemoveQueueEntry(e, idx)
  ClearEntryRefs(e); tremove(D.queue, idx)
  PruneTimedMap(inviteCooldown, INVITE_COOLDOWN_TTL)
  BroadcastQueuePositions(); D.EvaluateAutoPause(); BroadcastShiftIfAvailabilityChanged(); EmitChg()
end
function D.AcceptById(reqId, fromInvite)
  local e = FindEntry(reqId)
  if not e then return false, "no_entry" end
  if not OS.IsTestMode() and (OS.InCombat() or OS.IsRestricted()) then return false, "restricted" end
  local wasPending = (e.status == "pending")
  local fp = Floor0(e.isQuickRide and e.price or (DrvDb().price or e.price), e.price)
  if IsAddon(e.adapterId) then
    local sent, err = OS.AdapterHost.SendAccept(e.adapterId, e.rawRider or e.rider, e.id, fp, 45)
    if not sent and err == "restricted" then return false, "restricted" end
  end
  e.price, e.qrExpiresAt, e.status, e.stage = fp, nil, "accepted", "accepted"
  BroadcastQueuePositions()
  local autoInv = false
  if wasPending and not fromInvite and not OS.InCombat() and not OS.IsRestricted()
    and (D.rosterKeys[e.key] or (CanInviteOrManage(false) and D.ComputeSeats() > 0)) then
    autoInv = D.OnInviteClicked(e.id) and true or false
  end
  if not autoInv and not fromInvite then BroadcastShiftIfAvailabilityChanged(); EmitChg() end
  return true
end
function D.Decline(reqId, reason)
  local e, idx = FindEntry(reqId)
  if not e then return false end
  SendDeclineIfAddon(e.adapterId, e.rawRider or e.rider, e.id, reason or "busy", false)
  RemoveQueueEntry(e, idx); return true
end
local function FinishInvite()
  local ps = lastBroadcastSig
  D.EvaluateAutoPause()
  if D.IsBroadcasting() and lastBroadcastSig == ps then BroadcastShiftNow() end
  EmitChg(); return true
end
function D.OnInviteClicked(reqId)
  local e = ResolveEntry(reqId)
  if not e then return false, "no_entry" end
  if OS.IsRestricted() then return false, "restricted" end
  local inGroup = D.rosterKeys[e.key] and true or false
  if not inGroup then
    if not CanInviteOrManage(false) then OS.Print("Only the party/raid leader or assistant can invite riders."); return false, "not_leader" end
    if (D.ComputeSeats() + (D.pendingInvites[e.key] and 1 or 0)) <= 0 then OS.Print("No open group seats available."); return false, "full" end
  end
  local didAcc = false
  if e.status == "pending" then
    local ok, err = D.AcceptById(e.id, true)
    if not ok then return false, err end
    didAcc = true
  end
  e.qrExpiresAt = nil
  local target = e.rawRider or e.rider
  if inGroup then
    D.pendingInvites[e.key], e.stage = nil, "joined"
    SendStage(e, "ingroup")
    return FinishInvite()
  end
  if not InviteUnitSafe(target) then
    if didAcc then BroadcastShiftIfAvailabilityChanged(); EmitChg() end
    return false, "invite_failed"
  end
  D.pendingInvites[e.key], e.stage = OS.Now() + INVITE_TTL, "invited"
  SendStage(e, "invited")
  return FinishInvite()
end
function D.KickRider(reqId)
  local e = ResolveEntry(reqId)
  if not e then return false, "no_entry" end
  if OS.IsRestricted() then return false, "restricted" end
  if not OS.IsTestMode() and not CanInviteOrManage(true) then OS.Print("Only the party/raid leader or assistant can remove riders."); return false, "not_leader" end
  local target, kicked = e.rawRider or e.rider, false
  if OS.IsTestMode() then OS.Print("[Test Mode] Simulated kick for " .. OS.CleanName(target) .. "."); kicked = true
  elseif type(UninviteUnit) == "function" then kicked = pcall(UninviteUnit, target) and true or false
  elseif type(C_PartyInfo) == "table" and type(C_PartyInfo.UninviteUnit) == "function" then kicked = pcall(C_PartyInfo.UninviteUnit, target) and true or false end
  if not kicked then return false, "kick_failed" end
  local now = OS.Now()
  inviteCooldown[e.key] = now
  PruneTimedMap(inviteCooldown, INVITE_COOLDOWN_TTL, now)
  D.Decline(e.id, "kicked"); return true
end
function D.OpenTradeWith(reqId)
  local e = ResolveEntry(reqId)
  if not e then return false, "no_entry" end
  if OS.InCombat() or OS.IsRestricted() then OS.Print("Cannot open trade during combat."); return false, "combat" end
  if OS.IsTestMode() then
    if OS.TestMode and type(OS.TestMode.SimulateTrade) == "function" then return OS.TestMode.SimulateTrade(e.id) end
    OS.Print("[Test Mode] Simulated trade with " .. OS.CleanName(e.rider) .. "."); return true
  end
  local unit = D.FindUnitToken(e.rawRider or e.rider)
  if not unit then OS.Print(e.rider .. " is not in your party or raid."); return false, "not_in_group" end
  if type(CheckInteractDistance) == "function" and not SafeBoolCall(CheckInteractDistance, unit, 2) then
    OS.Print(e.rider .. " is too far away to trade."); return false, "out_of_range"
  end
  if type(InitiateTrade) ~= "function" then return false, "unavailable" end
  if not pcall(InitiateTrade, unit) then return false, "trade_failed" end
  return true
end
local function ConfirmSummonStage(e, nextStage)
  if not e then return false, "no_entry" end
  local st = nextStage or "summoning"
  local sent, err = SendStage(e, st)
  if not sent then return false, err or "send_failed" end
  e.stage, D.castingReqId, D.pendingSummonReqId, D.pendingSummonAt = st, e.id, nil, 0
  if st == "portal" then D.EvaluateAutoPause() end
  EmitChg(); return true
end
function D.OnSummonClicked(reqId)
  local e = ResolveEntry(reqId)
  if not e then return false, "no_entry" end
  if OS.IsRestricted() then return false, "restricted" end
  local now = OS.Now()
  if D.lastSummonFailAt > 0 and now >= D.lastSummonFailAt and (now - D.lastSummonFailAt) <= 0.25 then
    D.lastSummonFailAt = 0; return false, "cast_failed"
  end
  if D.lastSummonCastAt > 0 and (now - D.lastSummonCastAt) <= 1 then
    D.lastSummonCastAt = 0; return ConfirmSummonStage(e, "summoning")
  end
  D.pendingSummonReqId, D.pendingSummonAt = e.id, now
  EmitChg(); return true, "pending_cast"
end
function D.MarkPaid(reqId)
  local e = ResolveEntry(reqId)
  if not e then return false, "no_entry" end
  e.paid, e.stage = true, "paid"
  SendStage(e, "paid"); EmitChg(); return true
end
function D.MarkDone(reqId)
  local e, idx = FindEntry(reqId)
  if not e then return false end
  if IsAddon(e.adapterId) then OS.AdapterHost.SendStage(e.adapterId, e.rawRider or e.rider, e.id, "done") end
  RememberCompleted(e)
  if (e.stage == "arrived" or e.stage == "paid" or e.stage == "summon_accepted") and OS.RecordSummon then OS.RecordSummon() end
  RemoveQueueEntry(e, idx); return true
end
function D.OnThanksClicked(reqId)
  local e = ResolveEntry(reqId)
  if not e then return false, "no_entry" end
  return D.MarkDone(e.id)
end
function D.ReachabilityStatus()
  local now, d = OS.Now(), DrvDb()
  local wb, na = OS.AdapterHost and OS.AdapterHost.Get("wuber"), OS.AdapterHost and OS.AdapterHost.Get("native")
  local wf = (wb and type(wb.ReachFacts) == "function") and wb.ReachFacts() or { enabled = false }
  local nf = (na and type(na.ReachFacts) == "function") and na.ReachFacts() or { enabled = false }
  local seats, priceOk = D.ComputeSeats(), (not wf.enabled) or (floor(OS.Num(d.price, 0)) >= 5000)
  local isA = OS.PlayerFaction() == "A"
  local echoAt = max(wf.enabled and OS.Num(wf.lastOwnEchoAt, 0) or 0, nf.enabled and OS.Num(nf.lastOwnEchoAt, 0) or 0)
  local otherAt = max(wf.enabled and OS.Num(wf.lastOtherHeardAt, 0) or 0, nf.enabled and OS.Num(nf.lastOtherHeardAt, 0) or 0)
  local echoAge, otherAge, riderAge = echoAt > 0 and (now - echoAt) or nil, otherAt > 0 and (now - otherAt) or nil, D.lastRiderAskAt > 0 and (now - D.lastRiderAskAt) or nil
  local level, summary, fixText = "check", "Checking...", nil
  if D.state ~= "open" then
    local p = D.state == "paused"
    level, summary = p and "warn" or "bad", p and "Paused" or "Unavailable"
    fixText = p and ("Paused" .. (D.pauseReason and (" (" .. D.pauseReason .. ")") or "") .. ". Click Resume when ready.") or "Click Start Summon Service in Drive."
  elseif not wf.enabled and not nf.enabled then level, summary, fixText = "bad", "No networks", "Enable Wuber Bridge or OPENSUM in Networks."
  elseif seats <= 0 then level, summary, fixText = "bad", "Group full", "Free a seat or change Seats Mode in Settings."
  elseif wf.enabled and not priceOk then level, summary, fixText = "bad", "Price < 50s", "Raise price to 50s+ for Wuber visibility."
  elseif wf.enabled and not wf.joined then level, summary, fixText = "bad", "Not on Wuber", "Type /join " .. OS.Str(wf.channel, isA and "WuberRideA" or "WuberRideH")
  elseif not wf.enabled and nf.enabled and not nf.joined then level, summary, fixText = "bad", "Not on channel", "Type /join " .. OS.Str(nf.channel, isA and "OpenSummonA" or "OpenSummonH")
  elseif (echoAge and echoAge <= 600) and ((otherAge and otherAge <= 300) or (riderAge and riderAge <= 900)) then level, summary = "ok", "Visible"
  else level, summary, fixText = "check", "Checking", "Waiting for channel echo & peer proof. Click Check again." end
  return { level = level, summary = summary, fixText = fixText }
end
function D.CheckReachabilityNow()
  if D.IsBroadcasting() then BroadcastShiftNow() end
  OS.AdapterHost.PingAll(true); EmitChg(); return D.ReachabilityStatus()
end
local function CompactSlashTarget(raw)
  local full = OS.FullName(raw)
  local nm, rlm = full:match("^(.-)%-(.+)$")
  return (nm and rlm) and (nm:gsub("%s+", "") .. "-" .. rlm:gsub("[%s']+", "")) or (full:gsub("%s+", ""))
end
local function Plan(m, t, s, mc, id, qr) return { mode = m, title = t, sub = s, macro = mc or "", reqId = id, isQuickRide = qr } end
function D.NextButtonPlan(macroBuilder, selectedReqId)
  if D.state == "closed" then return Plan("idle", "Unavailable", "Start Summon Service in Drive") end
  if OS.InCombat() then return Plan("wait", "Paused during combat", "Actions resume when combat ends") end
  OS.EnsureDB()
  local dCfg = DrvDb()
  local kw = OS.Sanitize(dCfg.whisperKeyword or "summon", 20)
  if kw == "" then kw = "summon" end
  local shiftDest, shiftPrice = OS.Sanitize(dCfg.dest or "Orgrimmar", 40), Floor0(dCfg.price, 0)
  local mkMacro = (not OS.IsTestMode() and type(macroBuilder) == "function") and macroBuilder or function() return "" end
  local q, paidE, joinedE, joinedFbE, summonE, portalE, arrivedE, pendingQrE, invitedE, queuedE = D.queue
  local function Consider(e)
    local st = OS.Str(e.stage, e.status)
    if st == "paid" and not paidE then paidE = e
    elseif st == "joined" or (D.rosterKeys[e.key] and e.status == "accepted" and (st == "invited" or st == "accepted")) then
      local m = D.rosterKeys[e.key]
      if (not m) or (m.online ~= false and not SafeBoolCall(UnitIsDeadOrGhost, m.unit)) then
        if not joinedE then joinedE = e end
      elseif not joinedFbE then joinedFbE = e end
    elseif st == "summoning" and not summonE then summonE = e
    elseif (st == "portal" or st == "summon_accepted") and not portalE then portalE = e
    elseif st == "arrived" and not arrivedE then arrivedE = e
    elseif e.isQuickRide and st == "queued" and e.qrExpiresAt ~= nil and not pendingQrE then pendingQrE = e
    elseif st == "invited" and not invitedE then invitedE = e
    elseif (st == "queued" or st == "accepted" or e.status == "pending") and not queuedE then queuedE = e end
  end
  if selectedReqId then local sel = FindEntry(selectedReqId); if sel then Consider(sel) end end
  for i = 1, #q do Consider(q[i]) end
  joinedE = joinedE or joinedFbE
  if paidE then
    local tgt, uninv, stopPfx = CompactSlashTarget(paidE.rawRider or paidE.rider), "", "/stopmacro [combat]\n"
    if dCfg.autoKickAfterThanks ~= false and (IsInGroupSafe() or IsInRaidSafe()) and CanInviteOrManage(true) and D.FindUnitToken(paidE.rawRider or paidE.rider) and tgt ~= "" then
      uninv = "/uninvite " .. tgt
    end
    local wPfx = (tgt ~= "") and ("/w " .. tgt .. " ") or ""
    local avail = max(0, 255 - #stopPfx - ((uninv ~= "" and (#uninv + 1) or 0) + #wPfx))
    local thanks = (wPfx ~= "" and avail > 0) and OS.FormatTemplate(OS.Str(dCfg.thanksText, "Thanks for riding with OpenSummons!"), {
      rider = paidE.rider, driver = OS.PlayerName(), dest = shiftDest, price = paidE.price or 0,
    }, avail) or ""
    local lines = {}
    if thanks ~= "" then lines[#lines + 1] = wPfx .. thanks end
    if uninv ~= "" then lines[#lines + 1] = uninv end
    return Plan("thanks", "Thank " .. OS.TruncUtf8(paidE.rider, 20) .. " & Finish", "Click: whispers thanks & finishes ride", (#lines > 0) and (stopPfx .. tconcat(lines, "\n")) or "", paidE.id)
  end
  if D.tradeState and D.tradeState.open and D.tradeState.reqId then
    local te = FindEntry(D.tradeState.reqId)
    if te then return Plan("wait", OS.TruncUtf8(te.rider, 18) .. " is trading", "Offered " .. OS.FormatMoney(D.tradeState.offered, "0c") .. " / " .. OS.FormatMoney(te.price, "0c") .. " - click Trade in game window", "", te.id) end
  end
  if joinedE then return Plan("summon", "Summon: " .. OS.TruncUtf8(joinedE.rider, 22), "Click: dismounts, targets & casts Ritual of Summoning", mkMacro(joinedE), joinedE.id) end
  if summonE then return Plan("wait", "Summoning " .. OS.TruncUtf8(summonE.rider, 22), "Your crew clicks the portal", "", summonE.id) end
  if portalE then
    if portalE.adapterId == "whisper" then return Plan("summon", "Re-summon or wait: " .. OS.TruncUtf8(portalE.rider, 16), "Whisper rider has no addon; click Done after trade", mkMacro(portalE), portalE.id) end
    local isP = (portalE.stage == "portal")
    return Plan(isP and "summon" or "wait", "Summon sent to " .. OS.TruncUtf8(portalE.rider, 20), "Waiting for rider to accept summon", isP and mkMacro(portalE) or "", portalE.id)
  end
  if arrivedE then
    if floor(OS.Num(arrivedE.price, 0)) <= 0 then return Plan("thanks", "Finish free ride: " .. OS.TruncUtf8(arrivedE.rider, 16), "Click to finish ride", "", arrivedE.id) end
    return Plan("wait", "Waiting for " .. OS.TruncUtf8(arrivedE.rider, 18) .. "'s " .. OS.FormatMoney(arrivedE.price), "Rider will trade you (or click Paid in row)", "", arrivedE.id)
  end
  local function QrPlan(e)
    local sfx = e.qrExpiresAt and (" (" .. max(1, ceil(e.qrExpiresAt - OS.Now())) .. "s)") or ""
    return Plan("invite", "Accept Quick Ride: " .. OS.TruncUtf8(e.rider, 16) .. sfx, "Quick Ride · " .. OS.FormatMoney(e.price, "Free") .. " · Click to auto-invite", "", e.id, true)
  end
  if pendingQrE then return QrPlan(pendingQrE) end
  if invitedE then return Plan("summon", "Invited " .. OS.TruncUtf8(invitedE.rider, 22), "Waiting to join group (click once joined to summon)", mkMacro(invitedE), invitedE.id) end
  if D.state == "paused" then return Plan("wait", "Paused" .. (D.pauseReason and (" (" .. D.pauseReason .. ")") or ""), "No new invites - click Resume") end
  if queuedE then
    if queuedE.isQuickRide then return QrPlan(queuedE) end
    return Plan("invite", "Invite " .. OS.TruncUtf8(queuedE.rider, 20), "Click to invite rider into group", "", queuedE.id, false)
  end
  return Plan("idle", "Available - waiting for riders", OS.FormatMoney(shiftPrice) .. " to " .. shiftDest .. " - whisper word: " .. kw)
end
function D.HasPendingQuickRide()
  for i = 1, #D.queue do
    local e = D.queue[i]
    if e and e.isQuickRide and e.stage == "queued" and e.qrExpiresAt ~= nil then return true end
  end
  return false
end
local function EnqueueAndMaybeAutoInvite(req)
  local rawRider = OS.FullName(req.rawRider or req.rider)
  local rk = OS.Key(rawRider)
  if rk == "" or rk == OS.Key(OS.PlayerName()) then return false end
  if OS.Block and OS.Block.IsBlocked(rawRider, "rider") then return false end
  local function Reject(why) SendDeclineIfAddon(req.adapterId, rawRider, req.id, why, true); return false end
  if D.state == "closed" then return Reject("closed") end
  D.EvaluateAutoPause()
  if D.state == "paused" then return Reject(D.pauseReason or "busy") end
  if FindEntry(req.id) then return false end
  for i = 1, #D.queue do
    local ex = D.queue[i]
    if ex.key == rk then
      if ex.stage == "paid" and not D.rosterKeys[rk] then
        RememberCompleted(ex); if OS.RecordSummon then OS.RecordSummon() end
        ClearEntryRefs(ex); tremove(D.queue, i); break
      end
      return Reject("busy")
    end
  end
  local isQr, reqPrice = req.isQuickRide and true or false, min(999999999, Floor0(req.price, 0))
  OS.EnsureDB()
  local d, now = DrvDb(), OS.Now()
  local recentInv = inviteCooldown[rk] and (now - inviteCooldown[rk]) < INVITE_COOLDOWN_TTL
  if isQr then
    if not (d.acceptQuickRides == true and d.autoInvite ~= false and OS.IsQuickRideEligible()) then return Reject("no_quickride") end
    local shiftPrice = Floor0(d.price, 0)
    local priceOk = (shiftPrice == 0) and (reqPrice == 0) or (shiftPrice > 0 and reqPrice >= 1000 and reqPrice <= 20000 and (reqPrice % 1000) == 0)
    if not priceOk then return Reject("price") end
    if #D.queue > 0 or OS.InCombat() or OS.IsRestricted() or OS.PlayerIsAFK() or OS.PlayerIsDead()
      or not CanInviteOrManage(false) or D.ComputeSeats() <= 0 or recentInv then return Reject("busy") end
  elseif #D.queue >= 25 then return Reject("full") end
  local e = {
    id = req.id, rider = OS.CleanName(rawRider), rawRider = rawRider, key = rk,
    adapterId = req.adapterId, dest = OS.Sanitize(req.dest or "", 40), price = reqPrice,
    isQuickRide = isQr, qrExpiresAt = isQr and (now + QR_ACCEPT_TIMEOUT) or nil,
    status = "pending", stage = "queued", ts = now,
  }
  D.queue[#D.queue + 1] = e
  D.lastRiderAskAt = now
  if isQr then
    if D.IsBroadcasting() then BroadcastShiftNow() end
    EmitChg(); OS.PlayAlert("request")
    OS.Print("New Quick Ride from " .. e.rider .. " (" .. OS.FormatMoney(e.price, "Free") .. ") — click Accept within 5s!")
    local reqIdCopy = e.id
    OS.After(QR_ACCEPT_TIMEOUT, function()
      local cur, idx = FindEntry(reqIdCopy)
      if not cur or cur.stage ~= "queued" then return end
      cur.qrExpiresAt = nil; tremove(D.queue, idx)
      SendDeclineIfAddon(cur.adapterId, cur.rawRider or cur.rider, cur.id, "timeout", false)
      OS.EnsureDB(); OS.db.driver.acceptQuickRides = false
      BroadcastQueuePositions()
      if D.IsBroadcasting() then BroadcastShiftNow() end
      OS.Print("Quick Ride turned off (not accepted within 5s). Your normal shift is still open.")
      EmitChg()
    end)
    return true
  end
  OS.PlayAlert("request")
  OS.Print("New |cff38bdf8normal ride|r from " .. e.rider .. " (" .. OS.FormatMoney(e.price) .. ")")
  local autoInv = false
  if not recentInv and d.autoInvite ~= false and not OS.InCombat() and not OS.IsRestricted()
    and not OS.PlayerInInstance() and not D.HasPendingQuickRide()
    and (D.rosterKeys[rk] or (CanInviteOrManage(false) and D.ComputeSeats() > 0)) then
    inviteCooldown[rk] = now
    PruneTimedMap(inviteCooldown, INVITE_COOLDOWN_TTL, now)
    autoInv = D.OnInviteClicked(e.id) and true or false
  end
  if not autoInv and e.status == "pending" then
    if IsAddon(req.adapterId) then BroadcastQueuePositions() end
    BroadcastShiftIfAvailabilityChanged(); EmitChg()
  end
  return true
end
OS.On("RIDE_REQUEST", function(req)
  if type(req) == "table" and req.id and req.rider then EnqueueAndMaybeAutoInvite(req) end
end)
OS.On("BLOCKLIST_CHANGED", function()
  if not OS.Block then return end
  local changed = false
  for i = #D.queue, 1, -1 do
    local e = D.queue[i]
    if e and e.stage ~= "arrived" and e.stage ~= "paid" and OS.Block.IsBlocked(e.rawRider or e.rider, "rider") then
      ClearEntryRefs(e); tremove(D.queue, i); changed = true
    end
  end
  if changed then BroadcastQueuePositions(); BroadcastShiftIfAvailabilityChanged(); EmitChg() end
end)
local WHISPER_EXCLUDE_WORDS = { " thanks ", " thx ", " thank ", " cancel ", " how much ", " wts ", " nvm " }
OS.RegisterEvent("CHAT_MSG_WHISPER", function(_, text, sender)
  if D.state ~= "open" or OS.IsSecret(text) or OS.IsSecret(sender) then return end
  OS.EnsureDB()
  local dCfg = DrvDb()
  local kw = OS.Str(dCfg.whisperKeyword or "summon", "summon"):lower():gsub("[%c%p]", " "):gsub("%s+", " "):match("^%s*(.-)%s*$") or ""
  if kw == "" then return end
  local rawS = OS.FullName(sender)
  if rawS == "" or OS.Key(rawS) == OS.Key(OS.PlayerName()) then return end
  local rl = OS.Str(text, ""):lower()
  if rl:find("?", 1, true) then return end
  local clean = rl:gsub("[%c%p]", " "):gsub("%s+", " "):match("^%s*(.-)%s*$") or ""
  if clean == "" then return end
  local pad = " " .. clean .. " "
  if not pad:find(" " .. kw .. " ", 1, true) then return end
  for i = 1, #WHISPER_EXCLUDE_WORDS do if pad:find(WHISPER_EXCLUDE_WORDS[i], 1, true) then return end end
  EnqueueAndMaybeAutoInvite({
    id = OS.NewId(), rider = OS.CleanName(rawS), rawRider = rawS, adapterId = "whisper",
    dest = OS.Sanitize(dCfg.dest or "Orgrimmar", 40), price = Floor0(dCfg.price, 0),
  })
end)
local function HandleRating(reqId, riderName, stars)
  local st = floor(OS.Num(stars, 0))
  if st < 1 or st > 5 or ratedReqIds[reqId] then return end
  local now = OS.Now()
  ratedReqIds[reqId] = now
  PruneTimedMap(ratedReqIds, RECENT_COMPLETED_TTL, now, KeepRatedKey)
  OS.Print(riderName .. " rated your summon " .. st .. "/5 stars."); EmitChg()
end
OS.On("RIDE_EVENT", function(evt)
  if type(evt) ~= "table" or not evt.id then return end
  local e, idx = FindEntry(evt.id)
  if not e then
    if evt.kind == "T" and recentCompleted[evt.id] then
      local rc, fk = recentCompleted[evt.id], OS.Key(evt.from)
      if fk ~= "" and fk == rc.key then HandleRating(evt.id, rc.rider, evt.stars) end
    end
    return
  end
  local fk = OS.Key(evt.from)
  if fk == "" or fk ~= e.key then return end
  if evt.kind == "C" then
    local st = e.stage
    if st == "invited" or st == "joined" or st == "summoning" or st == "portal" or st == "summon_accepted" then
      OS.Print(e.rider .. " cancelled while " .. st .. "!"); OS.PlayAlert("cancel")
    end
    RemoveQueueEntry(e, idx)
  elseif evt.kind == "Y" then
    if e.status == "accepted" and e.stage ~= "summon_accepted" and e.stage ~= "arrived" and e.stage ~= "paid" then
      e.stage = e.paid and "paid" or "summon_accepted"
      if e.stage == "paid" then SendStage(e, "paid") end
      EmitChg()
    end
  elseif evt.kind == "L" then
    if e.status == "accepted" and e.stage ~= "paid" then
      e.stage = e.paid and "paid" or "arrived"
      if e.stage == "paid" then SendStage(e, "paid") end
      EmitChg()
    end
  elseif evt.kind == "T" then HandleRating(evt.id, e.rider, evt.stars) end
end)
local cachedSummonSpellLower = nil
local function GetSummonSpellLower()
  if cachedSummonSpellLower ~= nil then return cachedSummonSpellLower end
  if type(C_Spell) == "table" and type(C_Spell.GetSpellName) == "function" then
    local ok, nm = pcall(C_Spell.GetSpellName, SUMMON_SPELL_ID)
    if ok and not OS.IsSecret(nm) and type(nm) == "string" and nm ~= "" then cachedSummonSpellLower = nm:lower(); return cachedSummonSpellLower end
  end
  return nil
end
local function MatchesSummonSpellName(v)
  if type(v) ~= "string" or OS.IsSecret(v) or v == "" then return false end
  local lv, loc = v:lower(), GetSummonSpellLower()
  return (loc and lv == loc) or lv:find("ritual of summoning", 1, true) ~= nil
end
local function MatchesSummonSpell(a2, a3)
  if a2 == nil and a3 == nil then return true end
  if not OS.IsSecret(a3) then
    if type(a3) == "number" then return a3 == SUMMON_SPELL_ID end
    if a3 ~= nil and tonumber(a3) == SUMMON_SPELL_ID then return true end
  end
  if not OS.IsSecret(a2) then
    if type(a2) == "number" then return a2 == SUMMON_SPELL_ID end
    if a2 ~= nil and tonumber(a2) == SUMMON_SPELL_ID then return true end
  end
  return MatchesSummonSpellName(a2) or MatchesSummonSpellName(a3)
end
local function OnSpellcastBegin(ev, unit, a2, a3)
  if OS.IsSecret(unit) or unit ~= "player" or not MatchesSummonSpell(a2, a3) then return end
  D.lastSummonFailAt = 0
  local now = OS.Now()
  if D.pendingSummonReqId and (now - D.pendingSummonAt) <= 10 then
    local e = FindEntry(D.pendingSummonReqId)
    if e then ConfirmSummonStage(e, ev == "UNIT_SPELLCAST_CHANNEL_START" and "portal" or "summoning"); return end
  end
  if ev == "UNIT_SPELLCAST_CHANNEL_START" and D.castingReqId then
    local e = FindEntry(D.castingReqId)
    if e and e.stage == "summoning" then ConfirmSummonStage(e, "portal"); return end
  end
  D.lastSummonCastAt = now
end
local function OnSpellcastAbort(ev, unit, a2, a3)
  if OS.IsSecret(unit) or unit ~= "player" or not MatchesSummonSpell(a2, a3) then return end
  local wasActive = (D.pendingSummonReqId ~= nil or D.castingReqId ~= nil)
  if ev == "UNIT_SPELLCAST_FAILED" then D.lastSummonFailAt, D.lastSummonCastAt = wasActive and 0 or OS.Now(), 0 end
  local changed = false
  if D.pendingSummonReqId then D.pendingSummonReqId, D.pendingSummonAt, changed = nil, 0, true end
  if D.castingReqId then
    local e = FindEntry(D.castingReqId)
    D.castingReqId = nil
    if e and (e.stage == "summoning" or e.stage == "portal") then
      e.stage = D.FindUnitToken(e.rawRider or e.rider) and "joined" or "accepted"
      OS.Print("Summon failed or interrupted for " .. e.rider .. "."); changed = true
    end
  end
  if changed then EmitChg() end
end
OS.RegisterEvent("UNIT_SPELLCAST_START", OnSpellcastBegin)
OS.RegisterEvent("UNIT_SPELLCAST_CHANNEL_START", OnSpellcastBegin)
OS.RegisterEvent("UNIT_SPELLCAST_FAILED", OnSpellcastAbort)
OS.RegisterEvent("UNIT_SPELLCAST_INTERRUPTED", OnSpellcastAbort)
OS.RegisterEvent("UNIT_SPELLCAST_CHANNEL_STOP", function(_, unit, a2, a3)
  if not OS.IsSecret(unit) and unit == "player" and D.castingReqId and MatchesSummonSpell(a2, a3) then
    local e = FindEntry(D.castingReqId)
    D.castingReqId = nil
    if e and e.stage == "summoning" then
      e.stage = D.FindUnitToken(e.rawRider or e.rider) and "joined" or "accepted"
      EmitChg()
    end
  end
end)
local function OnAvailEvent() D.EvaluateAutoPause(); BroadcastShiftIfAvailabilityChanged() end
function D.OnCombatExit() FlushPendingDeclines(); D.EvaluateAutoPause(); BroadcastShiftIfAvailabilityChanged() end
local function OnBagUpdate()
  if D.state == "closed" then return end
  local shards = OS.ShardCount()
  if lastBagShardCount ~= nil and shards == lastBagShardCount and D.pauseReason ~= "shards" then return end
  lastBagShardCount = shards; D.EvaluateAutoPause()
end
OS.RegisterEvent("BAG_UPDATE", OnBagUpdate)
OS.RegisterEvent("BAG_UPDATE_DELAYED", OnBagUpdate)
for _, ev in ipairs({ "PLAYER_CONTROL_LOST", "PLAYER_CONTROL_GAINED" }) do OS.RegisterEvent(ev, D.EvaluateAutoPause) end
for _, ev in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST" }) do OS.RegisterEvent(ev, OnAvailEvent) end
OS.RegisterEvent("PLAYER_FLAGS_CHANGED", function(_, u) if u == nil or (not OS.IsSecret(u) and u == "player") then OnAvailEvent() end end)
OS.RegisterEvent("ZONE_CHANGED_NEW_AREA", function() cachedCoordsAt = -1; OnAvailEvent() end)
OS.RegisterEvent("PLAYER_ENTERING_WORLD", function()
  cachedCoordsAt = -1; InvalidateCrewExternalCache(); D.ScanRoster()
  if NeedCrewExternal() then D.RequestCrewExternalRefresh() end
  OnAvailEvent()
end)
local function OnRosterOrLeader() D.ScanRoster(); BroadcastShiftIfAvailabilityChanged() end
OS.RegisterEvent("GROUP_ROSTER_UPDATE", OnRosterOrLeader)
OS.RegisterEvent("PARTY_LEADER_CHANGED", OnRosterOrLeader)
local sysPats
local function SysPat(v, fb)
  local s = OS.Plain(v)
  if type(s) ~= "string" or s == "" then s = fb end
  return "^" .. s:gsub("%%[1-9]?%$?s", "\1"):gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"):gsub("\1", "(.+)") .. "$"
end
OS.RegisterEvent("CHAT_MSG_SYSTEM", function(_, msg)
  if OS.IsSecret(msg) or type(msg) ~= "string" or msg == "" or (#D.queue == 0 and next(D.pendingInvites) == nil) then return end
  if not sysPats then
    local fs = OS.Plain(_G.ERR_GROUP_FULL)
    sysPats = {
      (type(fs) == "string" and fs ~= "") and fs or "Your party is full.",
      SysPat(_G.ERR_ALREADY_IN_GROUP_S, "%s is already in a group."),
      SysPat(_G.ERR_DECLINE_GROUP_S, "%s declines your group invitation."),
    }
  end
  local changed = false
  if msg == sysPats[1] then
    for k in pairs(D.pendingInvites) do D.pendingInvites[k] = nil; changed = true end
    for i = 1, #D.queue do
      local e = D.queue[i]
      if e.stage == "invited" and not D.rosterKeys[e.key] then e.stage = "accepted"; changed = true end
    end
  else
    local who = msg:match(sysPats[2])
    local dec = not who and msg:match(sysPats[3]) or nil
    local k = OS.Key(who or dec or "")
    if k ~= "" then
      if D.pendingInvites[k] ~= nil then D.pendingInvites[k] = nil; changed = true end
      for i = #D.queue, 1, -1 do
        local e = D.queue[i]
        if e.key == k and e.stage == "invited" then
          if dec then RemoveQueueEntry(e, i); return end
          e.stage = "accepted"; changed = true
        end
      end
    end
  end
  if changed then BroadcastShiftIfAvailabilityChanged(); EmitChg() end
end)
local function ScheduleExternalCrewScan()
  InvalidateCrewExternalCache()
  if not NeedCrewExternal() then return end
  OS.EnsureDB()
  local crew = DrvDb().crew
  if type(crew) ~= "table" or #crew == 0 or externalScanPending then return end
  externalScanPending = true
  OS.After(1, function() externalScanPending = false; if NeedCrewExternal() then D.SyncCrewStatuses(true, false, true) end end)
end
OS.RegisterEvent("FRIENDLIST_UPDATE", ScheduleExternalCrewScan)
OS.RegisterEvent("GUILD_ROSTER_UPDATE", ScheduleExternalCrewScan)
OS.RegisterEvent("UNIT_CONNECTION", function(_, u)
  if OS.IsSecret(u) or type(u) ~= "string" then return end
  if (u:match("^party%d+$") or u:match("^raid%d+$")) and (IsInGroupSafe() or IsInRaidSafe()) then D.ScanRoster() end
end)
local function TradeMoney(fn)
  if type(fn) ~= "function" then return 0 end
  local ok, c = pcall(fn)
  return (ok and not OS.IsSecret(c)) and Floor0(c, 0) or 0
end
local function MatchTradeNpc()
  if D.tradeState.reqId then return FindEntry(D.tradeState.reqId) end
  local unk, nm, realm = OS.Plain(_G.UNKNOWNOBJECT), SafeUnitName("NPC")
  local npcRaw
  if nm and nm ~= "Unknown" and nm ~= unk then npcRaw = realm and (nm .. "-" .. realm) or nm
  elseif TradeFrameRecipientNameText and type(TradeFrameRecipientNameText.GetText) == "function" then
    local ok, txt = pcall(TradeFrameRecipientNameText.GetText, TradeFrameRecipientNameText)
    local p = ok and OS.Plain(txt) or nil
    if type(p) == "string" and p ~= "" and p ~= "Unknown" and p ~= unk then npcRaw, realm = p, p:find("-", 1, true) and "" or nil end
  end
  if not npcRaw then return nil end
  local nk, nc, m = OS.Key(npcRaw), OS.CleanName(npcRaw):lower(), nil
  for i = 1, #D.queue do
    local e = D.queue[i]
    if e.key == nk or (realm == nil and e.rider:lower() == nc) then m = e; break end
  end
  if m then
    D.tradeState.reqId = m.id
    if not D.tradeState.printed then
      D.tradeState.printed = true
      OS.Print("Trade opened with " .. m.rider .. ". Verify " .. OS.FormatMoney(m.price, m.isQuickRide and "Free" or nil) .. " manually before clicking Trade.")
    end
    return m
  elseif not D.tradeState.printed and #D.queue > 0 then
    D.tradeState.printed = true
    OS.Print("Trade opened with " .. OS.CleanName(npcRaw) .. ". Verify " .. OS.FormatMoney(DrvDb().price or 0) .. " manually before clicking Trade.")
  end
  return nil
end
local function UpdateDriverTradeMoney()
  if not D.tradeState.open then return end
  if not D.tradeState.reqId then MatchTradeNpc() end
  D.tradeState.offered = max(0, TradeMoney(GetTargetTradeMoney) - TradeMoney(GetPlayerTradeMoney))
  if D.tradeState.reqId then EmitChg() end
end
OS.RegisterEvent("TRADE_SHOW", function()
  ResetTrade()
  if #D.queue == 0 then return end
  if type(UnitName) == "function" then
    local ok, rn, rr = pcall(UnitName, "NPC")
    if ok and (OS.IsSecret(rn) or OS.IsSecret(rr)) then return end
  end
  D.tradeState.open = true
  if MatchTradeNpc() then EmitChg() end
end)
for _, ev in ipairs({ "TRADE_MONEY_CHANGED", "PLAYER_TRADE_MONEY", "TRADE_ACCEPT_UPDATE", "TRADE_TARGET_ITEM_CHANGED" }) do
  OS.RegisterEvent(ev, UpdateDriverTradeMoney)
end
OS.RegisterEvent("TRADE_CLOSED", function()
  if D.tradeState.open then D.tradeState.open, D.tradeState.closedAt = false, OS.Now(); EmitChg() end
end)
OS.RegisterEvent("TRADE_REQUEST_CANCEL", function() ResetTrade(); EmitChg() end)
OS.RegisterEvent("UI_INFO_MESSAGE", function(_, a1, a2)
  local cm = OS.Plain(_G.ERR_TRADE_COMPLETE)
  if type(cm) ~= "string" or cm == "" then cm = "Trade complete." end
  local mt = (type(a2) == "string" and not OS.IsSecret(a2)) and a2 or ((type(a1) == "string" and not OS.IsSecret(a1)) and a1 or nil)
  if mt ~= cm then return end
  local ts = D.tradeState
  if ts.open and not ts.reqId then MatchTradeNpc() end
  if not ts.reqId then return end
  if not ts.open and ts.closedAt and (OS.Now() - ts.closedAt) > 5 then ts.reqId = nil; return end
  if ts.open and type(GetTargetTradeMoney) == "function" then ts.offered = max(0, TradeMoney(GetTargetTradeMoney) - TradeMoney(GetPlayerTradeMoney)) end
  local e = FindEntry(ts.reqId)
  ts.open, ts.reqId = false, nil
  if not e then return end
  local offered, due, st = floor(OS.Num(ts.offered, 0)), floor(OS.Num(e.price, 0)), OS.Str(e.stage, e.status)
  if due > 0 and offered < due then
    OS.Print("Warning: " .. e.rider .. " traded " .. OS.FormatMoney(offered, "0c") .. " (short of " .. OS.FormatMoney(due) .. "). Click Paid manually if accepted.")
  elseif due > 0 and (st == "joined" or st == "summoning" or st == "invited" or st == "accepted") then
    e.paid = true; OS.Print("Pre-payment received from " .. e.rider .. " — summon when ready.")
  elseif (due > 0 and offered >= due and (st == "portal" or st == "summon_accepted" or st == "arrived" or st == "paid")) or (due == 0 and st == "arrived") then
    e.paid, e.stage = true, "paid"; SendStage(e, "paid")
    OS.Print("Payment received from " .. e.rider .. " — click Thank & Finish!")
  end
  EmitChg()
end)
