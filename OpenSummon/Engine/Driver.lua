-- OpenSummon: Engine/Driver.lua
-- Warlock shift management, auto-pause, dynamic party/raid seats, crew roster,
-- silent-drop blocklist, unified cross-network queue, and ToS-safe click helpers.

local _, OS = ...
local Driver = {}
OS.Driver = Driver

local INVITE_TTL = 60
local QR_ACCEPT_TIMEOUT = 5
local SUMMON_SPELL_ID = 698

Driver.state = "closed" -- "closed", "open", "paused"
Driver.pauseReason = nil
Driver.manualPause = false
Driver.manualPauseReason = nil
Driver.autoPausedReason = nil
Driver.queue = {}
Driver.crewOnline = {}
Driver.crewStatus = {} -- [key] = "group" | "online" | "offline"
Driver.rosterKeys = {}
Driver.pendingInvites = {} -- [riderKey] = expiresAt
Driver.pendingSummonReqId = nil
Driver.pendingSummonAt = 0
Driver.castingReqId = nil
Driver.lastSummonCastAt = 0
Driver.lastRiderAskAt = 0
Driver.tradeState = { open = false, reqId = nil, offered = 0 }

local lastBagShardCount = nil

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
    if ok and not OS.IsSecret(n) and type(n) == "number" and n >= 0 then return math.floor(n) end
  end
  return 0
end

local function SafeUnitName(unit)
  if type(UnitName) ~= "function" then return nil, nil end
  local ok, nm, realm = pcall(UnitName, unit)
  if not ok or OS.IsSecret(nm) or type(nm) ~= "string" or nm == "" then return nil, nil end
  local r = (not OS.IsSecret(realm) and type(realm) == "string" and realm ~= "") and realm or nil
  return nm, r
end

local function SafeUnitConnected(unit)
  if type(UnitIsConnected) ~= "function" then return true end
  local ok, res = pcall(UnitIsConnected, unit)
  return (ok and not OS.IsSecret(res) and res) and true or false
end

local function CanInviteOrManage(requireInGroup)
  if not (IsInGroupSafe() or IsInRaidSafe()) then return not requireInGroup end
  return SafeBoolCall(UnitIsGroupLeader, "player") or SafeBoolCall(UnitIsGroupAssistant, "player")
end

local function InviteUnitSafe(target)
  local t = OS.FullName(target)
  if t == "" then return false end
  if OS.IsTestMode() then
    OS.Print("[Test Mode] Simulated invite to " .. OS.CleanName(t) .. ".")
    return true
  end
  if type(C_PartyInfo) == "table" and type(C_PartyInfo.InviteUnit) == "function" then
    return pcall(C_PartyInfo.InviteUnit, t) and true or false
  elseif type(InviteUnit) == "function" then
    return pcall(InviteUnit, t) and true or false
  end
  return false
end

local function MatchUnitTokens(prefix, count, targetKey, targetShort)
  for i = 1, count do
    local token = prefix .. i
    local nm, realm = SafeUnitName(token)
    if nm then
      local full = realm and (nm .. "-" .. realm) or nm
      if OS.Key(full) == targetKey or OS.Key(nm) == targetKey or nm:lower() == targetShort then return token end
    end
  end
  return nil
end

function Driver.FindUnitToken(nameOrKey)
  local targetKey = OS.Key(nameOrKey)
  if targetKey == "" then return nil end
  local targetShort = OS.CleanName(nameOrKey):lower()
  if IsInRaidSafe() then
    local count = GetGroupMembersSafe()
    if count <= 0 or count > 40 then count = 40 end
    local tok = MatchUnitTokens("raid", count, targetKey, targetShort)
    if tok then return tok end
  end
  return MatchUnitTokens("party", 4, targetKey, targetShort)
end

local function PrunePendingInvites()
  local now, n = OS.Now(), 0
  for key, exp in pairs(Driver.pendingInvites) do
    if now >= exp or Driver.rosterKeys[key] then Driver.pendingInvites[key] = nil else n = n + 1 end
  end
  return n
end

function Driver.ScanRoster()
  local roster, inRaid, inGroup = {}, IsInRaidSafe(), IsInGroupSafe()
  if inRaid then
    local count = math.min(GetGroupMembersSafe(), 40)
    for i = 1, count do
      local token, nm, online = "raid" .. i, nil, true
      if type(GetRaidRosterInfo) == "function" then
        local ok, rName, _, _, _, _, _, _, rOnline = pcall(GetRaidRosterInfo, i)
        if ok and not OS.IsSecret(rName) and type(rName) == "string" and rName ~= "" then
          nm = rName
          if not OS.IsSecret(rOnline) and rOnline ~= nil then online = rOnline and true or false else online = SafeUnitConnected(token) end
        end
      end
      if not nm then
        local uName, uRealm = SafeUnitName(token)
        if uName then nm = uRealm and (uName .. "-" .. uRealm) or uName; online = SafeUnitConnected(token) end
      end
      if nm then
        local k = OS.Key(nm)
        if k ~= "" then roster[k] = { unit = token, name = OS.CleanName(nm), online = online } end
      end
    end
  elseif inGroup then
    local selfName = OS.PlayerName()
    local selfKey = OS.Key(selfName)
    if selfKey ~= "" then roster[selfKey] = { unit = "player", name = selfName, online = true } end
    for i = 1, 4 do
      local token = "party" .. i
      local uName, uRealm = SafeUnitName(token)
      if uName then
        local full = uRealm and (uName .. "-" .. uRealm) or uName
        local k = OS.Key(full)
        if k ~= "" then roster[k] = { unit = token, name = OS.CleanName(full), online = SafeUnitConnected(token) } end
      end
    end
  end

  Driver.rosterKeys = roster
  PrunePendingInvites()
  for i = 1, #Driver.queue do
    local e = Driver.queue[i]
    if roster[e.key] and e.status == "accepted" and (e.stage == "invited" or e.stage == "accepted") then
      e.stage = "joined"; e.qrExpiresAt = nil
    elseif not e._testMode and not roster[e.key] and e.stage == "joined" then
      e.stage = "accepted"
    end
  end
  local crewChanged = false
  if OS.db and OS.db.driver and type(OS.db.driver.crew) == "table" then
    crewChanged = Driver.SyncCrewStatuses(false, true) and true or false
  end
  if Driver.state ~= "closed" or #Driver.queue > 0 or crewChanged then
    OS.Emit("DRIVER_CHANGED")
  end
  return roster
end

local CREW_EXT_CACHE_TTL = 5
local lastExternalRefreshAt = 0
local externalScanPending = false
local crewExtCacheAt = -1
local crewExtOnline = {}
local crewExtChecked = {}

local function InvalidateCrewExternalCache()
  crewExtCacheAt = -1
  crewExtOnline = {}
  crewExtChecked = {}
end

function Driver.RequestCrewExternalRefresh()
  OS.EnsureDB()
  local crew = OS.db and OS.db.driver and OS.db.driver.crew
  if type(crew) ~= "table" or #crew == 0 then return false end
  local needExternal = false
  for i = 1, #crew do
    local k = OS.Key(crew[i])
    if k ~= "" and not Driver.rosterKeys[k] then needExternal = true; break end
  end
  if not needExternal then return false end
  local now = OS.Now()
  if lastExternalRefreshAt > 0 and (now - lastExternalRefreshAt) < 60 then return false end
  lastExternalRefreshAt = now
  if type(C_FriendList) == "table" and type(C_FriendList.ShowFriends) == "function" then
    pcall(C_FriendList.ShowFriends)
  end
  if type(IsInGuild) == "function" then
    local okG, inG = pcall(IsInGuild)
    if okG and not OS.IsSecret(inG) and inG then
      if type(C_GuildInfo) == "table" and type(C_GuildInfo.GuildRoster) == "function" then
        pcall(C_GuildInfo.GuildRoster)
      elseif type(GuildRoster) == "function" then
        pcall(GuildRoster)
      end
    end
  end
  return true
end

local function ScanCrewExternalStatus(missingKeys)
  local foundOnline = {}
  local remaining = 0
  for _ in pairs(missingKeys) do remaining = remaining + 1 end
  if remaining == 0 then return foundOnline end

  if type(C_FriendList) == "table" and type(C_FriendList.GetFriendInfo) == "function" then
    for k, cleanName in pairs(missingKeys) do
      if not foundOnline[k] then
        local ok, info = pcall(C_FriendList.GetFriendInfo, cleanName)
        if ok and not OS.IsSecret(info) and type(info) == "table" then
          local conn = info.connected
          if not OS.IsSecret(conn) and conn == true then
            foundOnline[k] = true
            remaining = remaining - 1
          end
        end
      end
    end
  end

  if remaining > 0 and type(IsInGuild) == "function" and type(GetNumGuildMembers) == "function" and type(GetGuildRosterInfo) == "function" then
    local okG, inGuild = pcall(IsInGuild)
    if okG and not OS.IsSecret(inGuild) and inGuild then
      local okN, total = pcall(GetNumGuildMembers)
      if okN and not OS.IsSecret(total) and type(total) == "number" and total > 0 then
        local maxScan = math.min(math.floor(total), 1000)
        for i = 1, maxScan do
          -- Slot 9 is isOnline (skipping slot 8 officerNote). Check online before OS.Key().
          local okR, gName, _, _, _, _, _, _, _, gOnline = pcall(GetGuildRosterInfo, i)
          if okR and not OS.IsSecret(gOnline) and gOnline == true
            and not OS.IsSecret(gName) and type(gName) == "string" and gName ~= "" then
            local gk = OS.Key(gName)
            if missingKeys[gk] and not foundOnline[gk] then
              foundOnline[gk] = true
              remaining = remaining - 1
              if remaining <= 0 then break end
            end
          end
        end
      end
    end
  end
  return foundOnline
end

function Driver.SyncCrewStatuses(emitIfChanged, useCache)
  OS.EnsureDB()
  local crew = OS.db and OS.db.driver and OS.db.driver.crew
  if type(crew) ~= "table" or #crew == 0 then return false end
  local missingKeys = {}
  local hasMissing = false
  for i = 1, #crew do
    local name = crew[i]
    local k = OS.Key(name)
    if k ~= "" and not Driver.rosterKeys[k] then
      missingKeys[k] = OS.CleanName(name)
      hasMissing = true
    end
  end
  local extOnline = {}
  if hasMissing then
    local now = OS.Now()
    local cacheValid = useCache and crewExtCacheAt >= 0 and now >= crewExtCacheAt and (now - crewExtCacheAt) < CREW_EXT_CACHE_TTL
    if cacheValid then
      for k in pairs(missingKeys) do
        if not crewExtChecked[k] then cacheValid = false; break end
      end
    end
    if cacheValid then
      extOnline = crewExtOnline
    else
      extOnline = ScanCrewExternalStatus(missingKeys)
      crewExtCacheAt = now
      crewExtOnline = extOnline
      crewExtChecked = {}
      for k in pairs(missingKeys) do crewExtChecked[k] = true end
    end
  end
  local changed = false
  for i = 1, #crew do
    local k = OS.Key(crew[i])
    if k ~= "" then
      local nextStatus
      local member = Driver.rosterKeys[k]
      if member then
        -- Disconnected group members stay strictly "offline" (never fall through to Friends/Guild).
        nextStatus = member.online and "group" or "offline"
      elseif extOnline[k] then
        nextStatus = "online"
      else
        nextStatus = "offline"
      end
      local nextOnline = (nextStatus == "group" or nextStatus == "online")
      if Driver.crewStatus[k] ~= nextStatus or Driver.crewOnline[k] ~= nextOnline then
        Driver.crewStatus[k] = nextStatus
        Driver.crewOnline[k] = nextOnline
        changed = true
      end
    end
  end
  if changed and emitIfChanged then OS.Emit("DRIVER_CHANGED") end
  return changed
end

function Driver.ComputeSeats()
  local d = (OS.db and OS.db.driver) or {}
  local mode = OS.Str(d.seatsMode, "auto"):lower()
  if mode == "manual" then return math.max(0, math.min(39, math.floor(OS.Num(d.seats, 3)))) end
  local inRaid, inGroup = IsInRaidSafe(), IsInGroupSafe()
  local cap, members = (mode == "raid" or inRaid) and 40 or 5, 1
  if inRaid or inGroup then
    local n = GetGroupMembersSafe()
    if n > 0 then
      members = n
    else
      local counted = 0
      for _ in pairs(Driver.rosterKeys) do counted = counted + 1 end
      members = math.max(1, counted)
    end
  end
  return math.max(0, cap - members - PrunePendingInvites())
end

local cachedCoordsAt, cachedMapID, cachedX, cachedY = -1, 0, 0, 0

local function CachedDriverCoords()
  local now = OS.Now()
  if cachedCoordsAt >= 0 and (now - cachedCoordsAt) < 0.5 and now >= cachedCoordsAt then
    return cachedMapID, cachedX, cachedY
  end
  local mapID, x, y = OS.Places.Coords()
  cachedMapID, cachedX, cachedY, cachedCoordsAt = mapID or 0, x or 0, y or 0, now
  return cachedMapID, cachedX, cachedY
end

local function ComputeAvailability(d)
  d = d or (OS.db and OS.db.driver) or {}
  local activeCount = 0
  for i = 1, #Driver.queue do
    local st = Driver.queue[i].status
    if st == "pending" or st == "accepted" then activeCount = activeCount + 1 end
  end
  local seats = Driver.ComputeSeats()
  local state = Driver.state == "closed" and "offline" or Driver.state
  local quickRide = (d.acceptQuickRides == true and d.autoInvite ~= false and OS.IsQuickRideEligible()
    and Driver.state == "open" and activeCount == 0 and seats > 0
    and not OS.InCombat() and not OS.IsRestricted() and not OS.PlayerIsAFK()
    and not OS.PlayerIsDead() and CanInviteOrManage(false)) and true or false
  return state, quickRide, activeCount, seats
end

local function BuildShift(d, state, quickRide, activeCount, seats)
  d = d or (OS.db and OS.db.driver) or {}
  local mapID, x, y = CachedDriverCoords()
  return {
    name = OS.PlayerName(), dest = OS.Sanitize(d.dest or "Orgrimmar", 40),
    mapID = mapID, x = x, y = y, price = math.max(0, math.floor(OS.Num(d.price, 0))),
    seats = seats, queue = activeCount, state = state, faction = OS.PlayerFaction(),
    note = OS.Sanitize(d.note or "", 48), realm = OS.PlayerRealm(),
    version = OS.VERSION, avgSummon = 0, quickRide = quickRide,
  }
end

function Driver.GetShift()
  local d = (OS.db and OS.db.driver) or {}
  local state, quickRide, activeCount, seats = ComputeAvailability(d)
  return BuildShift(d, state, quickRide, activeCount, seats)
end

function Driver.IsBroadcasting() return Driver.state ~= "closed" end

local lastBroadcastSig = nil

local function AvailabilitySig(state, quickRide, activeCount, seats)
  return tostring(state) .. "|" .. tostring(quickRide) .. "|" .. tostring(activeCount) .. "|" .. tostring(seats)
end

local function BroadcastShiftNow(sh)
  local shift = sh or Driver.GetShift()
  lastBroadcastSig = AvailabilitySig(shift.state, shift.quickRide, shift.queue, shift.seats)
  OS.AdapterHost.BroadcastShift(shift)
  return shift
end

local function BroadcastShiftIfAvailabilityChanged()
  if not Driver.IsBroadcasting() then lastBroadcastSig = nil; return false end
  local d = (OS.db and OS.db.driver) or {}
  local state, quickRide, activeCount, seats = ComputeAvailability(d)
  local sig = AvailabilitySig(state, quickRide, activeCount, seats)
  if sig == lastBroadcastSig then return false end
  lastBroadcastSig = sig
  OS.AdapterHost.BroadcastShift(BuildShift(d, state, quickRide, activeCount, seats))
  return true
end

function Driver.IsAutoInviteEnabled()
  OS.EnsureDB()
  return OS.db.driver.autoInvite ~= false
end

function Driver.SetAutoInvite(on)
  OS.EnsureDB()
  local want = on and true or false
  OS.db.driver.autoInvite = want
  if not want and OS.db.driver.acceptQuickRides == true then
    OS.db.driver.acceptQuickRides = false
    OS.Print("Quick Ride turned off (Auto-Invite is off).")
    if Driver.IsBroadcasting() then BroadcastShiftNow() end
  else
    BroadcastShiftIfAvailabilityChanged()
  end
  OS.Emit("DRIVER_CHANGED")
  return true
end

function Driver.SetAcceptQuickRides(on)
  OS.EnsureDB()
  local want = on and true or false
  if want and not OS.IsQuickRideEligible() then
    OS.db.driver.acceptQuickRides = false; OS.Emit("DRIVER_CHANGED"); return false, "not_eligible"
  end
  if want and OS.db.driver.autoInvite == false then
    OS.db.driver.acceptQuickRides = false
    OS.Print("Auto-invite must be enabled to turn on Quick Ride.")
    OS.Emit("DRIVER_CHANGED"); return false, "auto_invite_off"
  end
  OS.db.driver.acceptQuickRides = want
  if Driver.IsBroadcasting() then BroadcastShiftNow() end
  OS.Emit("DRIVER_CHANGED")
  return true
end

local function ResetAdapterReachProofs()
  if OS.AdapterHost then
    local wb = OS.AdapterHost.Get("wuber")
    if wb and type(wb.ResetReachProofs) == "function" then wb.ResetReachProofs() end
    local na = OS.AdapterHost.Get("native")
    if na and type(na.ResetReachProofs) == "function" then na.ResetReachProofs() end
  end
end

function Driver.NoteRiderAsk()
  if Driver.IsBroadcasting() then Driver.lastRiderAskAt = OS.Now() end
end

local INVITE_COOLDOWN_TTL = 60
local RECENT_COMPLETED_TTL = 1800
local MAX_TRACKED_KEYS = 200

local recentCompleted = {} -- [reqId] = { key, rider, rawRider, at }
local ratedReqIds = {}     -- [reqId] = ts
local inviteCooldown = {}  -- [riderKey] = now
local FindEntry

local function PruneTimedMap(t, ttl, now, keepFn)
  now = now or OS.Now()
  local n = 0
  for k, ts in pairs(t) do
    if (type(ts) ~= "number" or now < ts or (now - ts) >= ttl) and not (keepFn and keepFn(k)) then
      t[k] = nil
    else
      n = n + 1
    end
  end
  if n > MAX_TRACKED_KEYS then
    for k in pairs(t) do
      if not (keepFn and keepFn(k)) then
        t[k] = nil; n = n - 1
        if n <= MAX_TRACKED_KEYS then break end
      end
    end
  end
end

local function KeepRatedKey(k) return recentCompleted[k] ~= nil or (FindEntry and FindEntry(k) ~= nil) end

local function RememberCompleted(entry)
  if not entry or not entry.id then return end
  local now = OS.Now()
  for k, v in pairs(recentCompleted) do
    if (now - v.at) > RECENT_COMPLETED_TTL then recentCompleted[k] = nil; ratedReqIds[k] = nil end
  end
  recentCompleted[entry.id] = { key = entry.key, rider = entry.rider, rawRider = entry.rawRider or entry.rider, at = now }
  PruneTimedMap(ratedReqIds, RECENT_COMPLETED_TTL, now, KeepRatedKey)
end

local function SendDeclineIfAddon(adapterId, target, id, reason)
  if adapterId and adapterId ~= "whisper" then
    OS.AdapterHost.SendDecline(adapterId, target, id, reason)
  end
end

local function EmitShiftFieldChanged()
  if Driver.IsBroadcasting() then BroadcastShiftNow() end
  OS.Emit("DRIVER_CHANGED")
end

function Driver.Open(dest, price, seats, note)
  OS.EnsureDB()
  local d = OS.db.driver
  if dest and OS.Sanitize(dest, 40) ~= "" then d.dest = OS.Places.Normalize(dest) end
  if price ~= nil then d.price = math.max(0, math.floor(OS.Num(price, d.price))) end
  if seats ~= nil then d.seats = math.max(0, math.min(39, math.floor(OS.Num(seats, d.seats)))) end
  if note ~= nil then d.note = OS.Sanitize(note, 48) end
  Driver.manualPause, Driver.manualPauseReason, Driver.autoPausedReason, Driver.pauseReason = false, nil, nil, nil
  Driver.lastRiderAskAt, cachedCoordsAt, lastBagShardCount = 0, -1, nil
  ResetAdapterReachProofs()
  Driver.state = "open"
  if not Driver.EvaluateAutoPause() then BroadcastShiftNow() end
  if OS.IsTestMode() and OS.TestMode and type(OS.TestMode.OnDriverOpen) == "function" then OS.TestMode.OnDriverOpen() end
  OS.Emit("DRIVER_CHANGED")
  return Driver.state
end

function Driver.Pause(reason)
  if Driver.state == "closed" then return Driver.state end
  Driver.state = "paused"
  Driver.manualPause = true
  Driver.manualPauseReason = reason or "manual"
  Driver.pauseReason = Driver.manualPauseReason
  BroadcastShiftNow()
  OS.Emit("DRIVER_CHANGED")
  return Driver.state
end

function Driver.Resume()
  if Driver.state == "closed" then return Driver.state end
  Driver.manualPause, Driver.manualPauseReason, Driver.pauseReason = false, nil, nil
  lastBagShardCount = nil
  Driver.state = "open"
  if not Driver.EvaluateAutoPause() then BroadcastShiftNow() end
  if OS.IsTestMode() and OS.TestMode and type(OS.TestMode.OnDriverOpen) == "function" then OS.TestMode.OnDriverOpen() end
  OS.Emit("DRIVER_CHANGED")
  return Driver.state
end

function Driver.Close()
  if Driver.state == "closed" then return Driver.state end
  local shift = Driver.GetShift()
  for i = 1, #Driver.queue do
    local entry = Driver.queue[i]
    if entry then SendDeclineIfAddon(entry.adapterId, entry.rawRider or entry.rider, entry.id, "closed") end
  end
  Driver.queue, Driver.pendingInvites = {}, {}
  Driver.pendingSummonReqId, Driver.pendingSummonAt, Driver.castingReqId, Driver.lastRiderAskAt = nil, 0, nil, 0
  ResetAdapterReachProofs()
  Driver.tradeState = { open = false, reqId = nil, offered = 0, closedAt = 0 }
  Driver.state, Driver.pauseReason, Driver.manualPause, Driver.manualPauseReason, Driver.autoPausedReason = "closed", nil, false, nil, nil
  lastBroadcastSig, cachedCoordsAt, lastBagShardCount = nil, -1, nil
  PruneTimedMap(inviteCooldown, INVITE_COOLDOWN_TTL)
  OS.AdapterHost.CloseShift(shift)
  OS.Emit("DRIVER_CHANGED")
  return Driver.state
end

function Driver.SetPrice(price) OS.EnsureDB(); OS.db.driver.price = math.max(0, math.floor(OS.Num(price, 0))); EmitShiftFieldChanged() end
function Driver.SetSeats(seats) OS.EnsureDB(); OS.db.driver.seats = math.max(0, math.min(39, math.floor(OS.Num(seats, 3)))); EmitShiftFieldChanged() end

function Driver.SetSeatsMode(mode)
  OS.EnsureDB()
  local m = OS.Str(mode, "auto"):lower()
  OS.db.driver.seatsMode = (m == "auto" or m == "raid" or m == "manual") and m or "auto"
  EmitShiftFieldChanged()
end

function Driver.UpdateShiftFields(dest, price, note)
  OS.EnsureDB()
  local d, changed = OS.db.driver, false
  if dest ~= nil then
    local nd = OS.Sanitize(dest, 40)
    if nd ~= "" then
      local norm = OS.Places.Normalize(nd)
      if norm ~= "" and d.dest ~= norm then d.dest = norm; changed = true end
    end
  end
  if price ~= nil then
    local np = math.max(0, math.floor(OS.Num(price, 0)))
    if d.price ~= np then d.price = np; changed = true end
  end
  if note ~= nil then
    local nn = OS.Sanitize(note, 48)
    if (d.note or "") ~= nn then d.note = nn; changed = true end
  end
  if changed then EmitShiftFieldChanged() end
  return changed
end

function Driver.EvaluateAutoPause()
  if Driver.state == "closed" then return false end
  local restricted, restrictReason = OS.IsRestricted()
  local autoOn = OS.db and OS.db.driver and OS.db.driver.autoPause
  if not autoOn then
    Driver.autoPausedReason = nil
    if Driver.manualPause then
      Driver.state, Driver.pauseReason = "paused", Driver.manualPauseReason or "manual"
      return true
    end
    if Driver.state == "paused" then
      Driver.state, Driver.pauseReason = "open", nil; BroadcastShiftNow(); OS.Emit("DRIVER_CHANGED")
    end
    return false
  end

  local minShards, inFlight = math.max(0, math.floor(OS.Num(OS.db.driver.minShards, 1))), 0
  for i = 1, #Driver.queue do
    local st = Driver.queue[i].stage
    if st == "invited" or st == "joined" or st == "summoning" then inFlight = inFlight + 1 end
  end
  local shards = OS.ShardCount()
  lastBagShardCount = shards
  local reason = nil
  if OS.PlayerIsDead() then reason = "dead"
  elseif restricted and not (restrictReason == "combat" and OS.db.driver.holdInCombat) then reason = restrictReason or "combat"
  elseif OS.PlayerInInstance() then reason = "instance"
  elseif OS.PlayerOnTaxi() then reason = "taxi"
  elseif OS.PlayerIsAFK() then reason = "afk"
  elseif (shards - inFlight) < math.max(1, minShards) then reason = "shards" end
  Driver.autoPausedReason = reason

  if Driver.manualPause then
    local mr = Driver.manualPauseReason or "manual"
    if Driver.state ~= "paused" or Driver.pauseReason ~= mr then
      Driver.state, Driver.pauseReason = "paused", mr; BroadcastShiftNow(); OS.Emit("DRIVER_CHANGED")
    end
    return true
  end
  if reason then
    if Driver.state ~= "paused" or Driver.pauseReason ~= reason then
      Driver.state, Driver.pauseReason = "paused", reason; BroadcastShiftNow(); OS.Emit("DRIVER_CHANGED")
    end
    return true
  elseif Driver.state == "paused" then
    Driver.state, Driver.pauseReason = "open", nil; BroadcastShiftNow(); OS.Emit("DRIVER_CHANGED")
  end
  return false
end

function Driver.CrewList()
  OS.EnsureDB()
  local crew, out = OS.db.driver.crew, {}
  for i = 1, #crew do
    local name = crew[i]
    local key = OS.Key(name)
    local st = Driver.crewStatus[key] or (Driver.crewOnline[key] and "online" or "offline")
    out[i] = { name = name, key = key, status = st, online = (st == "group" or st == "online") }
  end
  return out
end

function Driver.AddCrew(name)
  OS.EnsureDB()
  local clean, key = OS.CleanName(name), OS.Key(name)
  if key == "" then return false, "empty" end
  local crew = OS.db.driver.crew
  for i = 1, #crew do if OS.Key(crew[i]) == key then return false, "duplicate" end end
  if #crew >= 3 then return false, "max" end
  crew[#crew + 1] = clean
  InvalidateCrewExternalCache()
  Driver.SyncCrewStatuses(false); OS.Emit("DRIVER_CHANGED")
  return true
end

function Driver.RemoveCrew(name)
  OS.EnsureDB()
  local key, crew = OS.Key(name), OS.db.driver.crew
  for i = #crew, 1, -1 do
    if OS.Key(crew[i]) == key then
      table.remove(crew, i); Driver.crewOnline[key], Driver.crewStatus[key] = nil, nil
      InvalidateCrewExternalCache()
      OS.Emit("DRIVER_CHANGED"); return true
    end
  end
  return false
end

function Driver.CrewOnlineCount()
  local list, n = Driver.CrewList(), 0
  for i = 1, #list do if list[i].online then n = n + 1 end end
  return n
end

function Driver.InviteCrew()
  if OS.IsRestricted() then return 0, "restricted" end
  if not CanInviteOrManage(false) then
    OS.Print("Only the party/raid leader or assistant can invite crew."); return 0, "not_leader"
  end
  OS.EnsureDB()
  local crew, selfKey, count = OS.db.driver.crew or {}, OS.Key(OS.PlayerName()), 0
  for i = 1, #crew do
    local name, key = crew[i], OS.Key(crew[i])
    if key ~= "" and key ~= selfKey and not Driver.rosterKeys[key] and InviteUnitSafe(name) then
      Driver.pendingInvites[key] = OS.Now() + INVITE_TTL; count = count + 1
    end
  end
  if count > 0 then EmitShiftFieldChanged() end
  return count
end

-- Queue management.
FindEntry = function(reqId)
  for i = 1, #Driver.queue do
    if Driver.queue[i].id == reqId then return Driver.queue[i], i end
  end
  return nil, nil
end

local function ResolveEntry(reqId)
  if reqId ~= nil then return FindEntry(reqId) end
  return Driver.queue[1]
end

local function BroadcastQueuePositions()
  local pos = 0
  for i = 1, #Driver.queue do
    local entry = Driver.queue[i]
    if entry.status == "pending" or entry.status == "accepted" then
      pos = pos + 1
      if not (entry.isQuickRide and entry.stage == "queued") then
        OS.AdapterHost.SendQueuePos(entry.adapterId, entry.rawRider or entry.rider, entry.id, pos, pos * 45)
      end
    end
  end
end

local function CrewNamesForStage()
  local names = {}
  local crew = (OS.db and OS.db.driver and OS.db.driver.crew) or {}
  for i = 1, #crew do
    names[i] = crew[i]
  end
  return names
end

local function ClearEntryRefs(entry)
  if not entry then return end
  entry.qrExpiresAt = nil
  if entry.key then Driver.pendingInvites[entry.key] = nil end
  if Driver.pendingSummonReqId == entry.id then
    Driver.pendingSummonReqId = nil
    Driver.pendingSummonAt = 0
  end
  if Driver.castingReqId == entry.id then Driver.castingReqId = nil end
end

local function RemoveQueueEntry(entry, idx)
  ClearEntryRefs(entry)
  table.remove(Driver.queue, idx)
  PruneTimedMap(inviteCooldown, INVITE_COOLDOWN_TTL)
  BroadcastQueuePositions()
  BroadcastShiftIfAvailabilityChanged()
  OS.Emit("DRIVER_CHANGED")
end

function Driver.AcceptById(reqId, fromInvite)
  local entry = FindEntry(reqId)
  if not entry then return false, "no_entry" end
  if not OS.IsTestMode() and (OS.InCombat() or OS.IsRestricted()) then
    return false, "restricted"
  end
  local wasPending = (entry.status == "pending")
  local price = entry.isQuickRide and entry.price or (OS.db and OS.db.driver and OS.db.driver.price or entry.price)
  local finalPrice = math.max(0, math.floor(OS.Num(price, entry.price)))
  if entry.adapterId and entry.adapterId ~= "whisper" then
    local sent, err = OS.AdapterHost.SendAccept(entry.adapterId, entry.rawRider or entry.rider, entry.id, finalPrice, 45)
    if not sent and err == "restricted" then
      return false, "restricted"
    end
  end
  entry.price = finalPrice
  entry.qrExpiresAt, entry.status, entry.stage = nil, "accepted", "accepted"
  BroadcastQueuePositions()
  local autoInvited = false
  if wasPending and not fromInvite and not OS.InCombat() and not OS.IsRestricted()
    and (Driver.rosterKeys[entry.key] or (CanInviteOrManage(false) and Driver.ComputeSeats() > 0)) then
    autoInvited = Driver.OnInviteClicked(entry.id) and true or false
  end
  if not autoInvited and not fromInvite then
    BroadcastShiftIfAvailabilityChanged()
    OS.Emit("DRIVER_CHANGED")
  end
  return true
end

function Driver.Decline(reqId, reason)
  local entry, idx = FindEntry(reqId)
  if not entry then return false end
  OS.AdapterHost.SendDecline(entry.adapterId, entry.rawRider or entry.rider, entry.id, reason or "busy")
  RemoveQueueEntry(entry, idx)
  return true
end

function Driver.OnInviteClicked(reqId)
  local entry = ResolveEntry(reqId)
  if not entry then return false, "no_entry" end
  if OS.IsRestricted() then return false, "restricted" end
  local inGroup = Driver.rosterKeys[entry.key] and true or false
  if not inGroup then
    if not CanInviteOrManage(false) then
      OS.Print("Only the party/raid leader or assistant can invite riders.")
      return false, "not_leader"
    end
    local availSeats = Driver.ComputeSeats() + (Driver.pendingInvites[entry.key] and 1 or 0)
    if availSeats <= 0 then
      OS.Print("No open group seats available.")
      return false, "full"
    end
  end
  local didAccept = false
  if entry.status == "pending" then
    local okAcc, errAcc = Driver.AcceptById(entry.id, true)
    if not okAcc then return false, errAcc end
    didAccept = true
  end
  entry.qrExpiresAt = nil
  local target = entry.rawRider or entry.rider
  if inGroup then
    Driver.pendingInvites[entry.key] = nil
    entry.stage = "joined"
    if entry.adapterId and entry.adapterId ~= "whisper" then
      OS.AdapterHost.SendStage(entry.adapterId, target, entry.id, "ingroup", OS.PlayerName(), CrewNamesForStage())
    end
    if Driver.IsBroadcasting() then BroadcastShiftNow() end
    OS.Emit("DRIVER_CHANGED")
    return true
  end
  if not InviteUnitSafe(target) then
    if didAccept then
      BroadcastShiftIfAvailabilityChanged()
      OS.Emit("DRIVER_CHANGED")
    end
    return false, "invite_failed"
  end
  Driver.pendingInvites[entry.key] = OS.Now() + INVITE_TTL
  entry.stage = "invited"
  if entry.adapterId and entry.adapterId ~= "whisper" then
    OS.AdapterHost.SendStage(entry.adapterId, target, entry.id, "invited", OS.PlayerName(), CrewNamesForStage())
  end
  if Driver.IsBroadcasting() then BroadcastShiftNow() end
  OS.Emit("DRIVER_CHANGED")
  return true
end

function Driver.KickRider(reqId)
  local entry = ResolveEntry(reqId)
  if not entry then return false, "no_entry" end
  if OS.IsRestricted() then return false, "restricted" end
  if not OS.IsTestMode() and not CanInviteOrManage(true) then
    OS.Print("Only the party/raid leader or assistant can remove riders.")
    return false, "not_leader"
  end
  local target = entry.rawRider or entry.rider
  local kicked = false
  if OS.IsTestMode() then
    OS.Print("[Test Mode] Simulated kick for " .. OS.CleanName(target) .. ".")
    kicked = true
  elseif type(UninviteUnit) == "function" then
    kicked = pcall(UninviteUnit, target) and true or false
  elseif type(C_PartyInfo) == "table" and type(C_PartyInfo.UninviteUnit) == "function" then
    kicked = pcall(C_PartyInfo.UninviteUnit, target) and true or false
  end
  if not kicked then return false, "kick_failed" end
  local now = OS.Now()
  inviteCooldown[entry.key] = now
  PruneTimedMap(inviteCooldown, INVITE_COOLDOWN_TTL, now)
  Driver.Decline(entry.id, "kicked")
  return true
end

function Driver.OpenTradeWith(reqId)
  local entry = ResolveEntry(reqId)
  if not entry then return false, "no_entry" end
  if OS.InCombat() or OS.IsRestricted() then
    OS.Print("Cannot open trade during combat.")
    return false, "combat"
  end
  if OS.IsTestMode() then
    if OS.TestMode and type(OS.TestMode.SimulateTrade) == "function" then
      return OS.TestMode.SimulateTrade(entry.id)
    end
    OS.Print("[Test Mode] Simulated trade with " .. OS.CleanName(entry.rider) .. ".")
    return true
  end
  local unit = Driver.FindUnitToken(entry.rawRider or entry.rider)
  if not unit then
    OS.Print(entry.rider .. " is not in your party or raid.")
    return false, "not_in_group"
  end
  if type(CheckInteractDistance) == "function" then
    local okDist, inRange = pcall(CheckInteractDistance, unit, 2)
    if not okDist or OS.IsSecret(inRange) or not inRange then
      OS.Print(entry.rider .. " is too far away to trade.")
      return false, "out_of_range"
    end
  end
  if type(InitiateTrade) ~= "function" then return false, "unavailable" end
  if not pcall(InitiateTrade, unit) then return false, "trade_failed" end
  return true
end

local function ConfirmSummonStage(entry, nextStage)
  if not entry then return false, "no_entry" end
  local stage = nextStage or "summoning"
  local target = entry.rawRider or entry.rider
  if entry.adapterId and entry.adapterId ~= "whisper" then
    local sent, err = OS.AdapterHost.SendStage(entry.adapterId, target, entry.id, stage, OS.PlayerName(), CrewNamesForStage())
    if not sent then return false, err or "send_failed" end
  end
  entry.stage = stage
  Driver.castingReqId = entry.id
  Driver.pendingSummonReqId = nil
  Driver.pendingSummonAt = 0
  OS.Emit("DRIVER_CHANGED")
  return true
end

function Driver.OnSummonClicked(reqId)
  local entry = ResolveEntry(reqId)
  if not entry then return false, "no_entry" end
  if OS.IsRestricted() then return false, "restricted" end
  local now = OS.Now()
  if Driver.lastSummonCastAt > 0 and (now - Driver.lastSummonCastAt) <= 1 then
    Driver.lastSummonCastAt = 0
    return ConfirmSummonStage(entry, "summoning")
  end
  Driver.pendingSummonReqId = entry.id
  Driver.pendingSummonAt = now
  OS.Emit("DRIVER_CHANGED")
  return true, "pending_cast"
end

function Driver.MarkPaid(reqId)
  local entry = ResolveEntry(reqId)
  if not entry then return false, "no_entry" end
  entry.stage = "paid"
  if entry.adapterId and entry.adapterId ~= "whisper" then
    OS.AdapterHost.SendStage(entry.adapterId, entry.rawRider or entry.rider, entry.id, "paid", OS.PlayerName(), CrewNamesForStage())
  end
  OS.Emit("DRIVER_CHANGED")
  return true
end

function Driver.MarkDone(reqId)
  local entry, idx = FindEntry(reqId)
  if not entry then return false end
  if entry.adapterId and entry.adapterId ~= "whisper" then
    OS.AdapterHost.SendStage(entry.adapterId, entry.rawRider or entry.rider, entry.id, "done")
  end
  RememberCompleted(entry)
  if (entry.stage == "arrived" or entry.stage == "paid" or entry.stage == "summon_accepted") and OS.RecordSummon then
    OS.RecordSummon(entry)
  end
  RemoveQueueEntry(entry, idx)
  return true
end

function Driver.OnThanksClicked(reqId)
  local entry = ResolveEntry(reqId)
  if not entry then return false, "no_entry" end
  return Driver.MarkDone(entry.id)
end

-- Proof-based reachability summary ("Can riders see you?").
function Driver.ReachabilityStatus()
  local now = OS.Now()
  local d = (OS.db and OS.db.driver) or {}
  local wb = OS.AdapterHost and OS.AdapterHost.Get("wuber")
  local na = OS.AdapterHost and OS.AdapterHost.Get("native")
  local wf = (wb and type(wb.ReachFacts) == "function") and wb.ReachFacts() or { enabled = false }
  local nf = (na and type(na.ReachFacts) == "function") and na.ReachFacts() or { enabled = false }
  local listed = (Driver.state == "open")
  local seats = Driver.ComputeSeats()
  local priceOk = (not wf.enabled) or (math.floor(OS.Num(d.price, 0)) >= 5000)
  local defaultWuberChan = OS.PlayerFaction() == "A" and "WuberRideA" or "WuberRideH"
  local defaultNativeChan = OS.PlayerFaction() == "A" and "OpenSummonA" or "OpenSummonH"

  local echoAt = math.max(wf.enabled and OS.Num(wf.lastOwnEchoAt, 0) or 0, nf.enabled and OS.Num(nf.lastOwnEchoAt, 0) or 0)
  local otherAt = math.max(wf.enabled and OS.Num(wf.lastOtherHeardAt, 0) or 0, nf.enabled and OS.Num(nf.lastOtherHeardAt, 0) or 0)
  local echoAge = echoAt > 0 and (now - echoAt) or nil
  local otherAge = otherAt > 0 and (now - otherAt) or nil
  local riderAge = Driver.lastRiderAskAt > 0 and (now - Driver.lastRiderAskAt) or nil

  local level, summary, fixText = "check", "Checking...", nil
  if not listed then
    level = Driver.state == "paused" and "warn" or "bad"
    summary = Driver.state == "paused" and "Paused" or "Unavailable"
    if Driver.state == "paused" then
      local pr = Driver.pauseReason and (" (" .. Driver.pauseReason .. ")") or ""
      fixText = "Paused" .. pr .. ". Click Resume when ready."
    else
      fixText = "Click Available to list for riders."
    end
  elseif not wf.enabled and not nf.enabled then
    level, summary, fixText = "bad", "No networks", "Enable Wuber Bridge or OPENSUM in Networks."
  elseif seats <= 0 then
    level, summary, fixText = "bad", "Group full", "Free a seat or change Seats Mode in Settings."
  elseif wf.enabled and not priceOk then
    level, summary, fixText = "bad", "Price < 50s", "Raise price to 50s+ for Wuber visibility."
  elseif wf.enabled and not wf.joined then
    level, summary = "bad", "Not on Wuber"
    fixText = "Type /join " .. OS.Str(wf.channel, defaultWuberChan)
  elseif (not wf.enabled) and nf.enabled and not nf.joined then
    level, summary = "bad", "Not on channel"
    fixText = "Type /join " .. OS.Str(nf.channel, defaultNativeChan)
  elseif (echoAge and echoAge <= 600) and ((otherAge and otherAge <= 300) or (riderAge and riderAge <= 900)) then
    level, summary = "ok", "Visible"
  else
    level, summary = "check", "Checking"
    fixText = "Waiting for channel echo & peer proof. Click Check again."
  end
  return { level = level, summary = summary, fixText = fixText }
end

function Driver.CheckReachabilityNow()
  if Driver.IsBroadcasting() then BroadcastShiftNow() end
  OS.AdapterHost.PingAll(true); OS.Emit("DRIVER_CHANGED")
  return Driver.ReachabilityStatus()
end

local function CompactSlashTarget(raw)
  local full = OS.FullName(raw)
  local nm, rlm = full:match("^(.-)%-(.+)$")
  return (nm and rlm) and (nm:gsub("%s+", "") .. "-" .. rlm:gsub("[%s']+", "")) or (full:gsub("%s+", ""))
end

function Driver.NextButtonPlan(macroBuilder, selectedReqId)
  if Driver.state == "closed" then
    return { mode = "idle", title = "Unavailable", sub = "Click Available to start taking riders", macro = "", reqId = nil }
  end
  if OS.InCombat() then
    return { mode = "wait", title = "Paused during combat", sub = "Actions resume when combat ends", macro = "", reqId = nil }
  end
  OS.EnsureDB()
  local dCfg = OS.db.driver or {}
  local kw = OS.Sanitize(dCfg.whisperKeyword or "summon", 20)
  if kw == "" then kw = "summon" end
  local shiftDest = OS.Sanitize(dCfg.dest or "Orgrimmar", 40)
  local shiftPrice = math.max(0, math.floor(OS.Num(dCfg.price, 0)))
  if OS.IsTestMode and OS.IsTestMode() then macroBuilder = function() return "" end end

  local q, paidE, joinedE, summonE, portalE, arrivedE, invitedE, queuedE = Driver.queue
  local function Consider(e)
    local st = OS.Str(e.stage, e.status)
    if st == "paid" and not paidE then paidE = e
    elseif (st == "joined" or (Driver.rosterKeys[e.key] and e.status == "accepted" and (st == "invited" or st == "accepted"))) and not joinedE then joinedE = e
    elseif st == "summoning" and not summonE then summonE = e
    elseif (st == "portal" or st == "summon_accepted") and not portalE then portalE = e
    elseif st == "arrived" and not arrivedE then arrivedE = e
    elseif st == "invited" and not invitedE then invitedE = e
    elseif (st == "queued" or st == "accepted" or e.status == "pending") and not queuedE then queuedE = e end
  end
  if selectedReqId then
    local sel = FindEntry(selectedReqId)
    if sel then Consider(sel) end
  end
  for i = 1, #q do Consider(q[i]) end

  if paidE then
    local target = CompactSlashTarget(paidE.rawRider or paidE.rider)
    local uninv = ""
    if dCfg.autoKickAfterThanks ~= false and (IsInGroupSafe() or IsInRaidSafe()) and CanInviteOrManage(true) and Driver.FindUnitToken(paidE.rawRider or paidE.rider) and target ~= "" then
      uninv = "/uninvite " .. target
    end
    local wPrefix = (target ~= "") and ("/w " .. target .. " ") or ""
    local avail = math.max(0, 255 - ((uninv ~= "" and (#uninv + 1) or 0) + #wPrefix))
    local thanks = (wPrefix ~= "" and avail > 0) and OS.FormatTemplate(OS.Str(dCfg.thanksText, "Thanks for riding with OpenSummons!"), {
      rider = paidE.rider, driver = OS.PlayerName(), dest = shiftDest, price = paidE.price or 0,
    }, avail) or ""
    local lines = {}
    if thanks ~= "" then lines[#lines + 1] = wPrefix .. thanks end
    if uninv ~= "" then lines[#lines + 1] = uninv end
    return { mode = "thanks", title = "Thank " .. OS.TruncUtf8(paidE.rider, 20) .. " & Finish", sub = "Click: whispers thanks & finishes ride", macro = table.concat(lines, "\n"), reqId = paidE.id }
  end

  if Driver.tradeState and Driver.tradeState.open and Driver.tradeState.reqId then
    local te = FindEntry(Driver.tradeState.reqId)
    if te then
      return { mode = "wait", title = OS.TruncUtf8(te.rider, 18) .. " is trading", sub = "Offered " .. OS.FormatMoney(Driver.tradeState.offered, "0c") .. " / " .. OS.FormatMoney(te.price, "0c") .. " - click Trade in game window", macro = "", reqId = te.id }
    end
  end
  if joinedE then
    return { mode = "summon", title = "Summon: " .. OS.TruncUtf8(joinedE.rider, 22), sub = "Click: dismounts, targets & casts Ritual of Summoning", macro = type(macroBuilder) == "function" and macroBuilder(joinedE) or "", reqId = joinedE.id }
  end
  if summonE then
    return { mode = "wait", title = "Summoning " .. OS.TruncUtf8(summonE.rider, 22), sub = "Your crew clicks the portal", macro = "", reqId = summonE.id }
  end
  if portalE then
    if portalE.adapterId == "whisper" then
      return { mode = "summon", title = "Re-summon or wait: " .. OS.TruncUtf8(portalE.rider, 16), sub = "Whisper rider has no addon; click Done after trade", macro = type(macroBuilder) == "function" and macroBuilder(portalE) or "", reqId = portalE.id }
    end
    return { mode = "wait", title = "Summon sent to " .. OS.TruncUtf8(portalE.rider, 20), sub = "Waiting for rider to accept summon", macro = "", reqId = portalE.id }
  end
  if arrivedE then
    if math.floor(OS.Num(arrivedE.price, 0)) <= 0 then
      return { mode = "thanks", title = "Finish free ride: " .. OS.TruncUtf8(arrivedE.rider, 16), sub = "Click to finish ride", macro = "", reqId = arrivedE.id }
    end
    return { mode = "wait", title = "Waiting for " .. OS.TruncUtf8(arrivedE.rider, 18) .. "'s " .. OS.FormatMoney(arrivedE.price), sub = "Rider will trade you (or click Paid in row)", macro = "", reqId = arrivedE.id }
  end
  if invitedE then
    return { mode = "summon", title = "Invited " .. OS.TruncUtf8(invitedE.rider, 22), sub = "Waiting to join group (click once joined to summon)", macro = type(macroBuilder) == "function" and macroBuilder(invitedE) or "", reqId = invitedE.id }
  end
  if Driver.state == "paused" then
    local reason = Driver.pauseReason and (" (" .. Driver.pauseReason .. ")") or ""
    return { mode = "wait", title = "Paused" .. reason, sub = "No new invites - click Resume", macro = "", reqId = nil }
  end
  if queuedE then
    if queuedE.isQuickRide then
      local timerSuffix = ""
      if queuedE.qrExpiresAt ~= nil then
        local rem = math.max(1, math.ceil(queuedE.qrExpiresAt - OS.Now()))
        timerSuffix = " (" .. rem .. "s)"
      end
      return { mode = "invite", title = "Accept Quick Ride: " .. OS.TruncUtf8(queuedE.rider, 16) .. timerSuffix, sub = "Quick Ride · " .. OS.FormatMoney(queuedE.price) .. " · Click to auto-invite", macro = "", reqId = queuedE.id, isQuickRide = true }
    end
    return { mode = "invite", title = "Invite " .. OS.TruncUtf8(queuedE.rider, 20), sub = "Click to invite rider into group", macro = "", reqId = queuedE.id, isQuickRide = false }
  end
  return { mode = "idle", title = "Available - waiting for riders", sub = OS.FormatMoney(shiftPrice) .. " to " .. shiftDest .. " - whisper word: " .. kw, macro = "", reqId = nil }
end

function Driver.HasPendingQuickRide()
  for i = 1, #Driver.queue do
    local e = Driver.queue[i]
    if e and e.isQuickRide and e.stage == "queued" and e.qrExpiresAt ~= nil then return true end
  end
  return false
end

local VALID_QR_PRICES = { [5000] = true, [10000] = true, [15000] = true, [20000] = true }

local function EnqueueAndMaybeAutoInvite(req)
  local rawRider = OS.FullName(req.rawRider or req.rider)
  local riderKey = OS.Key(rawRider)
  if riderKey == "" or riderKey == OS.Key(OS.PlayerName()) then return false end
  if OS.Block and OS.Block.IsBlocked(rawRider, "rider") then
    OS.EnsureDB(); OS.db.stats.blockedDrops = (OS.db.stats.blockedDrops or 0) + 1; return false
  end
  if Driver.state == "closed" then SendDeclineIfAddon(req.adapterId, rawRider, req.id, "closed"); return false end
  Driver.EvaluateAutoPause()
  if Driver.state == "paused" then SendDeclineIfAddon(req.adapterId, rawRider, req.id, Driver.pauseReason or "busy"); return false end
  if FindEntry(req.id) then return false end
  for i = 1, #Driver.queue do if Driver.queue[i].key == riderKey then return false end end

  local isQr = req.isQuickRide and true or false
  local reqPrice = math.max(0, math.floor(OS.Num(req.price, 0)))
  OS.EnsureDB()
  local now = OS.Now()
  local recentInv = inviteCooldown[riderKey] and (now - inviteCooldown[riderKey]) < INVITE_COOLDOWN_TTL
  if isQr then
    if not (OS.db.driver and OS.db.driver.acceptQuickRides == true and OS.db.driver.autoInvite ~= false and OS.IsQuickRideEligible()) then
      SendDeclineIfAddon(req.adapterId, rawRider, req.id, "no_quickride"); return false
    end
    if not VALID_QR_PRICES[reqPrice] then SendDeclineIfAddon(req.adapterId, rawRider, req.id, "price"); return false end
    if #Driver.queue > 0 or OS.InCombat() or OS.IsRestricted() or OS.PlayerIsAFK() or OS.PlayerIsDead()
      or not CanInviteOrManage(false) or Driver.ComputeSeats() <= 0 or recentInv then
      SendDeclineIfAddon(req.adapterId, rawRider, req.id, "busy"); return false
    end
  elseif #Driver.queue >= 25 then
    SendDeclineIfAddon(req.adapterId, rawRider, req.id, "full")
    return false
  end

  local entry = {
    id = req.id, rider = OS.CleanName(rawRider), rawRider = rawRider, key = riderKey,
    adapterId = req.adapterId, dest = OS.Sanitize(req.dest or "", 40), price = reqPrice,
    isQuickRide = isQr, qrExpiresAt = isQr and (now + QR_ACCEPT_TIMEOUT) or nil,
    status = "pending", stage = "queued", ts = now,
  }
  Driver.queue[#Driver.queue + 1] = entry
  Driver.lastRiderAskAt = now

  if isQr then
    if Driver.IsBroadcasting() then BroadcastShiftNow() end
    OS.Emit("DRIVER_CHANGED"); OS.PlayAlert("request")
    OS.Print("New Quick Ride from " .. entry.rider .. " (" .. OS.FormatMoney(entry.price) .. ") — click Accept within 5s!")
    local reqIdCopy = entry.id
    OS.After(QR_ACCEPT_TIMEOUT, function()
      local cur, idx = FindEntry(reqIdCopy)
      if not cur or cur.stage ~= "queued" then return end
      cur.qrExpiresAt = nil
      table.remove(Driver.queue, idx)
      SendDeclineIfAddon(cur.adapterId, cur.rawRider or cur.rider, cur.id, "timeout")
      OS.EnsureDB(); OS.db.driver.acceptQuickRides = false
      BroadcastQueuePositions()
      if Driver.IsBroadcasting() then BroadcastShiftNow() end
      OS.Print("Quick Ride turned off (not accepted within 5s). Your normal shift is still open.")
      OS.Emit("DRIVER_CHANGED")
    end)
    return true
  end

  OS.PlayAlert("request")
  OS.Print("New |cff38bdf8normal ride|r from " .. entry.rider .. " (" .. OS.FormatMoney(entry.price) .. ")")
  local autoInvoked = false
  if not recentInv and OS.db.driver and OS.db.driver.autoInvite ~= false and not OS.InCombat() and not OS.IsRestricted()
    and (Driver.rosterKeys[riderKey] or (CanInviteOrManage(false) and Driver.ComputeSeats() > 0)) then
    inviteCooldown[riderKey] = now
    PruneTimedMap(inviteCooldown, INVITE_COOLDOWN_TTL, now)
    autoInvoked = Driver.OnInviteClicked(entry.id) and true or false
  end
  if not autoInvoked and entry.status == "pending" then
    if req.adapterId and req.adapterId ~= "whisper" then BroadcastQueuePositions() end
    BroadcastShiftIfAvailabilityChanged()
    OS.Emit("DRIVER_CHANGED")
  end
  return true
end

-- Incoming request & event wiring.
OS.On("RIDE_REQUEST", function(req)
  if type(req) ~= "table" or not req.id or not req.rider then return end
  EnqueueAndMaybeAutoInvite(req)
end)

OS.On("BLOCKLIST_CHANGED", function()
  if not OS.Block then return end
  local changed = false
  for i = #Driver.queue, 1, -1 do
    local e = Driver.queue[i]
    if e and e.stage ~= "arrived" and e.stage ~= "paid" and OS.Block.IsBlocked(e.rawRider or e.rider, "rider") then
      ClearEntryRefs(e)
      table.remove(Driver.queue, i)
      changed = true
    end
  end
  if changed then
    BroadcastQueuePositions()
    BroadcastShiftIfAvailabilityChanged()
    OS.Emit("DRIVER_CHANGED")
  end
end)

local WHISPER_EXCLUDE_WORDS = { " thanks ", " thx ", " thank ", " cancel ", " how much ", " wts ", " nvm " }

-- Whisper keyword trigger (e.g., player whispers "summon" while driver is Available).
OS.RegisterEvent("CHAT_MSG_WHISPER", function(_, text, sender)
  if Driver.state ~= "open" or OS.IsSecret(text) or OS.IsSecret(sender) then return end
  OS.EnsureDB()
  local kw = OS.Str((OS.db.driver and OS.db.driver.whisperKeyword) or "summon", "summon"):lower():gsub("[%c%p]", " "):gsub("%s+", " "):match("^%s*(.-)%s*$") or ""
  if kw == "" then return end
  local rawSender = OS.FullName(sender)
  if rawSender == "" or OS.Key(rawSender) == OS.Key(OS.PlayerName()) then return end
  local rawLower = OS.Str(text, ""):lower()
  if rawLower:find("?", 1, true) then return end
  local clean = rawLower:gsub("[%c%p]", " "):gsub("%s+", " "):match("^%s*(.-)%s*$") or ""
  if clean == "" then return end
  local padded = " " .. clean .. " "
  if not padded:find(" " .. kw .. " ", 1, true) then return end
  for i = 1, #WHISPER_EXCLUDE_WORDS do
    if padded:find(WHISPER_EXCLUDE_WORDS[i], 1, true) then return end
  end
  local dCfg = OS.db.driver or {}
  EnqueueAndMaybeAutoInvite({
    id = OS.NewId(),
    rider = OS.CleanName(rawSender),
    rawRider = rawSender,
    adapterId = "whisper",
    dest = OS.Sanitize(dCfg.dest or "Orgrimmar", 40),
    price = math.max(0, math.floor(OS.Num(dCfg.price, 0))),
  })
end)

OS.On("RIDE_EVENT", function(evt)
  if type(evt) ~= "table" or not evt.id then
    return
  end
  local entry, idx = FindEntry(evt.id)
  if not entry then
    if evt.kind == "T" and recentCompleted[evt.id] and not ratedReqIds[evt.id] then
      local rc = recentCompleted[evt.id]
      local fk = OS.Key(evt.from)
      local st = math.floor(OS.Num(evt.stars, 0))
      if fk ~= "" and fk == rc.key and st >= 1 and st <= 5 and OS.RecordRating then
        local now = OS.Now()
        ratedReqIds[evt.id] = now
        PruneTimedMap(ratedReqIds, RECENT_COMPLETED_TTL, now, KeepRatedKey)
        OS.RecordRating(rc.rawRider or rc.rider, st, "received")
        OS.Print(rc.rider .. " rated your summon " .. st .. "/5 stars.")
        OS.Emit("DRIVER_CHANGED")
      end
    end
    return
  end
  -- Sender-verify C/Y/L/T strictly against queued rider's canonical key.
  local fromKey = OS.Key(evt.from)
  if fromKey == "" or fromKey ~= entry.key then
    return
  end

  if evt.kind == "C" then
    if entry.stage == "invited" or entry.stage == "joined" or entry.stage == "summoning" or entry.stage == "portal" or entry.stage == "summon_accepted" then
      OS.Print(entry.rider .. " cancelled while " .. entry.stage .. "!"); OS.PlayAlert("cancel")
    end
    RemoveQueueEntry(entry, idx)
  elseif evt.kind == "Y" then
    entry.stage = "summon_accepted"; OS.Emit("DRIVER_CHANGED")
  elseif evt.kind == "L" then
    entry.stage = "arrived"; OS.Emit("DRIVER_CHANGED")
  elseif evt.kind == "T" then
    local st = math.floor(OS.Num(evt.stars, 0))
    if st >= 1 and st <= 5 and not ratedReqIds[evt.id] and OS.RecordRating then
      local now = OS.Now()
      ratedReqIds[evt.id] = now
      PruneTimedMap(ratedReqIds, RECENT_COMPLETED_TTL, now, KeepRatedKey)
      OS.RecordRating(entry.rawRider or entry.rider, st, "received")
      OS.Print(entry.rider .. " rated your summon " .. st .. "/5 stars."); OS.Emit("DRIVER_CHANGED")
    end
  end
end)

local cachedSummonSpellLower = nil

local function GetSummonSpellLower()
  if cachedSummonSpellLower ~= nil then return cachedSummonSpellLower end
  if type(C_Spell) == "table" and type(C_Spell.GetSpellName) == "function" then
    local ok, nm = pcall(C_Spell.GetSpellName, SUMMON_SPELL_ID)
    if ok and not OS.IsSecret(nm) and type(nm) == "string" and nm ~= "" then
      cachedSummonSpellLower = nm:lower()
      return cachedSummonSpellLower
    end
  end
  return nil
end

local function MatchesSummonSpellName(v)
  if type(v) ~= "string" or OS.IsSecret(v) or v == "" then return false end
  local lv = v:lower()
  local loc = GetSummonSpellLower()
  if loc and lv == loc then return true end
  return lv:find("ritual of summoning", 1, true) ~= nil
end

local function MatchesSummonSpell(arg2, arg3)
  if arg2 == nil and arg3 == nil then return true end
  if not OS.IsSecret(arg3) then
    if type(arg3) == "number" then return arg3 == SUMMON_SPELL_ID end
    if arg3 ~= nil and tonumber(arg3) == SUMMON_SPELL_ID then return true end
  end
  if not OS.IsSecret(arg2) then
    if type(arg2) == "number" then return arg2 == SUMMON_SPELL_ID end
    if arg2 ~= nil and tonumber(arg2) == SUMMON_SPELL_ID then return true end
  end
  return MatchesSummonSpellName(arg2) or MatchesSummonSpellName(arg3)
end

local function OnSpellcastBegin(event, unit, arg2, arg3)
  if OS.IsSecret(unit) or unit ~= "player" or not MatchesSummonSpell(arg2, arg3) then return end
  local now = OS.Now()
  if Driver.pendingSummonReqId and (now - Driver.pendingSummonAt) <= 10 then
    local entry = FindEntry(Driver.pendingSummonReqId)
    if entry then
      local nextStage = (event == "UNIT_SPELLCAST_CHANNEL_START") and "portal" or "summoning"
      ConfirmSummonStage(entry, nextStage)
      return
    end
  end
  if event == "UNIT_SPELLCAST_CHANNEL_START" and Driver.castingReqId then
    local entry = FindEntry(Driver.castingReqId)
    if entry and entry.stage == "summoning" then ConfirmSummonStage(entry, "portal"); return end
  end
  Driver.lastSummonCastAt = now
end

local function OnSpellcastAbort(_, unit, arg2, arg3)
  if OS.IsSecret(unit) or unit ~= "player" or not MatchesSummonSpell(arg2, arg3) then return end
  local changed = false
  if Driver.pendingSummonReqId then Driver.pendingSummonReqId, Driver.pendingSummonAt, changed = nil, 0, true end
  if Driver.castingReqId then
    local entry = FindEntry(Driver.castingReqId)
    Driver.castingReqId = nil
    if entry and entry.stage == "summoning" then
      entry.stage = Driver.FindUnitToken(entry.rawRider or entry.rider) and "joined" or "accepted"
      OS.Print("Summon failed or interrupted for " .. entry.rider .. "."); changed = true
    end
  end
  if changed then OS.Emit("DRIVER_CHANGED") end
end

OS.RegisterEvent("UNIT_SPELLCAST_START", OnSpellcastBegin)
OS.RegisterEvent("UNIT_SPELLCAST_CHANNEL_START", OnSpellcastBegin)
OS.RegisterEvent("UNIT_SPELLCAST_FAILED", OnSpellcastAbort)
OS.RegisterEvent("UNIT_SPELLCAST_INTERRUPTED", OnSpellcastAbort)
OS.RegisterEvent("UNIT_SPELLCAST_CHANNEL_STOP", function(_, unit, arg2, arg3)
  if not OS.IsSecret(unit) and unit == "player" and Driver.castingReqId and MatchesSummonSpell(arg2, arg3) then
    local entry = FindEntry(Driver.castingReqId)
    if entry and entry.stage == "summoning" then
      entry.stage = Driver.FindUnitToken(entry.rawRider or entry.rider) and "joined" or "accepted"
      OS.Emit("DRIVER_CHANGED")
    end
    Driver.castingReqId = nil
  end
end)

local function OnAvailEvent() Driver.EvaluateAutoPause(); BroadcastShiftIfAvailabilityChanged() end

function Driver.OnCombatExit()
  Driver.EvaluateAutoPause()
  BroadcastShiftIfAvailabilityChanged()
end

local function OnBagUpdate()
  if Driver.state == "closed" then return end
  local shards = OS.ShardCount()
  if lastBagShardCount ~= nil and shards == lastBagShardCount then return end
  lastBagShardCount = shards
  Driver.EvaluateAutoPause()
end

OS.RegisterEvent("BAG_UPDATE", OnBagUpdate)
OS.RegisterEvent("BAG_UPDATE_DELAYED", function()
  lastBagShardCount = nil
  Driver.EvaluateAutoPause()
end)
for _, ev in ipairs({ "PLAYER_CONTROL_LOST", "PLAYER_CONTROL_GAINED" }) do
  OS.RegisterEvent(ev, Driver.EvaluateAutoPause)
end
for _, ev in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST" }) do
  OS.RegisterEvent(ev, OnAvailEvent)
end
OS.RegisterEvent("PLAYER_FLAGS_CHANGED", function(_, unit)
  if unit == nil or (not OS.IsSecret(unit) and unit == "player") then OnAvailEvent() end
end)
OS.RegisterEvent("ZONE_CHANGED_NEW_AREA", function() cachedCoordsAt = -1; OnAvailEvent() end)
OS.RegisterEvent("PLAYER_ENTERING_WORLD", function()
  cachedCoordsAt = -1; InvalidateCrewExternalCache()
  Driver.ScanRoster(); Driver.RequestCrewExternalRefresh(); OnAvailEvent()
end)
OS.RegisterEvent("GROUP_ROSTER_UPDATE", function() Driver.ScanRoster(); BroadcastShiftIfAvailabilityChanged() end)
local function ScheduleExternalCrewScan()
  InvalidateCrewExternalCache()
  OS.EnsureDB()
  local crew = OS.db and OS.db.driver and OS.db.driver.crew
  if type(crew) ~= "table" or #crew == 0 or externalScanPending then return end
  externalScanPending = true
  OS.After(1, function()
    externalScanPending = false
    Driver.SyncCrewStatuses(true)
  end)
end
OS.RegisterEvent("FRIENDLIST_UPDATE", ScheduleExternalCrewScan)
OS.RegisterEvent("GUILD_ROSTER_UPDATE", ScheduleExternalCrewScan)
OS.RegisterEvent("UNIT_CONNECTION", function(_, unit)
  if OS.IsSecret(unit) or type(unit) ~= "string" then return end
  if not (unit:match("^party%d+$") or unit:match("^raid%d+$")) then return end
  if not (IsInGroupSafe() or IsInRaidSafe()) then return end
  Driver.ScanRoster()
end)

-- Trade safety: NEVER call automatic trade or money APIs. Match NPC name to queued rider price.
local function UpdateDriverTradeMoney()
  if not Driver.tradeState.open then return end
  if type(GetTargetTradeMoney) == "function" then
    local ok, copper = pcall(GetTargetTradeMoney)
    if ok and not OS.IsSecret(copper) then
      Driver.tradeState.offered = math.max(0, math.floor(OS.Num(copper, 0)))
      OS.Emit("DRIVER_CHANGED")
    end
  end
end

OS.RegisterEvent("TRADE_SHOW", function()
  Driver.tradeState = { open = false, reqId = nil, offered = 0 }
  if not Driver.IsBroadcasting() and #Driver.queue == 0 then
    return
  end
  local npcRaw = nil
  if type(UnitName) == "function" then
    local ok, nm, realm = pcall(UnitName, "NPC")
    if ok then
      local plainNm = OS.Plain(nm)
      local plainRealm = OS.Plain(realm)
      if type(plainNm) == "string" and plainNm ~= "" then
        npcRaw = (type(plainRealm) == "string" and plainRealm ~= "") and (plainNm .. "-" .. plainRealm) or plainNm
      end
    end
  end
  local matched = nil
  if npcRaw then
    local npcKey = OS.Key(npcRaw)
    local npcClean = OS.CleanName(npcRaw):lower()
    for i = 1, #Driver.queue do
      local e = Driver.queue[i]
      if e.key == npcKey or e.rider:lower() == npcClean then
        matched = e
        break
      end
    end
  end
  if matched then
    Driver.tradeState = { open = true, reqId = matched.id, offered = 0 }
    OS.Print("Trade opened with " .. matched.rider .. ". Verify " .. OS.FormatMoney(matched.price) .. " manually before clicking Trade.")
    OS.Emit("DRIVER_CHANGED")
  elseif #Driver.queue > 0 then
    local price = OS.db and OS.db.driver and OS.db.driver.price or 0
    local who = npcRaw and OS.CleanName(npcRaw) or "player"
    OS.Print("Trade opened with " .. who .. ". Verify " .. OS.FormatMoney(price) .. " manually before clicking Trade.")
  end
end)

OS.RegisterEvent("TRADE_MONEY_CHANGED", UpdateDriverTradeMoney)
OS.RegisterEvent("TRADE_ACCEPT_UPDATE", UpdateDriverTradeMoney)
OS.RegisterEvent("TRADE_TARGET_ITEM_CHANGED", UpdateDriverTradeMoney)
OS.RegisterEvent("TRADE_CLOSED", function()
  if Driver.tradeState.open then
    Driver.tradeState.open = false
    Driver.tradeState.closedAt = OS.Now()
    OS.Emit("DRIVER_CHANGED")
  end
end)

OS.RegisterEvent("TRADE_REQUEST_CANCEL", function()
  Driver.tradeState = { open = false, reqId = nil, offered = 0, closedAt = 0 }
  OS.Emit("DRIVER_CHANGED")
end)

OS.RegisterEvent("UI_INFO_MESSAGE", function(_, arg1, arg2)
  local completeMsg = OS.Plain(_G.ERR_TRADE_COMPLETE)
  if type(completeMsg) ~= "string" or completeMsg == "" then completeMsg = "Trade complete." end
  local msgText = (type(arg2) == "string" and not OS.IsSecret(arg2)) and arg2 or ((type(arg1) == "string" and not OS.IsSecret(arg1)) and arg1 or nil)
  if msgText == completeMsg and Driver.tradeState.reqId then
    local staleClosed = (not Driver.tradeState.open) and Driver.tradeState.closedAt and (OS.Now() - Driver.tradeState.closedAt) > 5
    if staleClosed then Driver.tradeState.reqId = nil; return end
    local entry = FindEntry(Driver.tradeState.reqId)
    if entry then
      local offered = math.floor(OS.Num(Driver.tradeState.offered, 0))
      local due = math.floor(OS.Num(entry.price, 0))
      if due > 0 and offered < due then
        OS.Print("Warning: " .. entry.rider .. " traded " .. OS.FormatMoney(offered, "0c") .. " (short of " .. OS.FormatMoney(due) .. "). Click Paid manually if accepted.")
        Driver.tradeState.open = false
        Driver.tradeState.reqId = nil
        OS.Emit("DRIVER_CHANGED")
        return
      end
      entry.stage = "paid"
      Driver.tradeState.open = false
      Driver.tradeState.reqId = nil
      OS.Print("Payment received from " .. entry.rider .. " — click Thank & Finish!")
      OS.Emit("DRIVER_CHANGED")
    end
  end
end)
