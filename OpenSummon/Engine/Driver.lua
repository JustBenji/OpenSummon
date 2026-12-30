-- OpenSummon: Engine/Driver.lua
-- Warlock shift management, auto-pause, dynamic party/raid seats, crew roster,
-- silent-drop blocklist, unified cross-network queue, and ToS-safe click helpers.

local _, OS = ...
local Driver = {}
OS.Driver = Driver

local INVITE_TTL = 60
local SUMMON_SPELL_ID = 698

Driver.state = "closed" -- "closed", "open", "paused", "busy"
Driver.pauseReason = nil
Driver.manualPause = false
Driver.manualPauseReason = nil
Driver.autoPausedReason = nil
Driver.queue = {}
Driver.crewOnline = {}
Driver.crewStatus = {} -- [key] = "group" | "online" | "offline"
Driver.rosterKeys = {}
Driver.pendingInvites = {} -- [riderKey] = expiresAt
Driver.cancelledKeys = {}  -- [riderKey] = ts
Driver.pendingSummonReqId = nil
Driver.pendingSummonAt = 0
Driver.castingReqId = nil
Driver.lastSummonCastAt = 0
Driver.lastRiderAskAt = 0
Driver.tradeState = { open = false, reqId = nil, rider = nil, riderKey = "", expected = 0, offered = 0 }

-- Secret-safe group/roster wrappers.
local function SafeBoolCall(fn, ...)
  if type(fn) ~= "function" then
    return false
  end
  local ok, res = pcall(fn, ...)
  if ok and not OS.IsSecret(res) and res then
    return true
  end
  return false
end

local function IsInRaidSafe()
  return SafeBoolCall(IsInRaid)
end

local function IsInGroupSafe()
  return SafeBoolCall(IsInGroup)
end

local function GetGroupMembersSafe()
  if type(GetNumGroupMembers) == "function" then
    local ok, n = pcall(GetNumGroupMembers)
    if ok and not OS.IsSecret(n) and type(n) == "number" and n >= 0 then
      return math.floor(n)
    end
  end
  return 0
end

local function SafeUnitName(unit)
  if type(UnitName) ~= "function" then
    return nil, nil
  end
  local ok, nm, realm = pcall(UnitName, unit)
  if not ok or OS.IsSecret(nm) or type(nm) ~= "string" or nm == "" then
    return nil, nil
  end
  local r = (not OS.IsSecret(realm) and type(realm) == "string" and realm ~= "") and realm or nil
  return nm, r
end

local function SafeUnitConnected(unit)
  if type(UnitIsConnected) ~= "function" then
    return true
  end
  local ok, res = pcall(UnitIsConnected, unit)
  if not ok or OS.IsSecret(res) then
    return false
  end
  return res and true or false
end

local function CanInviteOrManage(requireInGroup)
  local inGroup = IsInGroupSafe() or IsInRaidSafe()
  if not inGroup then
    return not requireInGroup
  end
  if SafeBoolCall(UnitIsGroupLeader, "player") then
    return true
  end
  if SafeBoolCall(UnitIsGroupAssistant, "player") then
    return true
  end
  return false
end

local function InviteUnitSafe(target)
  local t = OS.FullName(target)
  if t == "" then
    return false
  end
  if OS.IsTestMode() then
    OS.Print("[Test Mode] Simulated invite to " .. OS.CleanName(t) .. ".")
    return true
  end
  if type(C_PartyInfo) == "table" and type(C_PartyInfo.InviteUnit) == "function" then
    local ok = pcall(C_PartyInfo.InviteUnit, t)
    return ok and true or false
  elseif type(InviteUnit) == "function" then
    local ok = pcall(InviteUnit, t)
    return ok and true or false
  end
  return false
end

-- Shared helper: find party1..4 or raid1..40 unit token for a player name/key.
function Driver.FindUnitToken(nameOrKey)
  local targetKey = OS.Key(nameOrKey)
  if targetKey == "" then
    return nil
  end
  local targetShort = OS.CleanName(nameOrKey):lower()

  if IsInRaidSafe() then
    local count = GetGroupMembersSafe()
    if count <= 0 or count > 40 then
      count = 40
    end
    for i = 1, count do
      local token = "raid" .. i
      local nm, realm = SafeUnitName(token)
      if nm then
        local full = realm and (nm .. "-" .. realm) or nm
        if OS.Key(full) == targetKey or OS.Key(nm) == targetKey or nm:lower() == targetShort then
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
      if OS.Key(full) == targetKey or OS.Key(nm) == targetKey or nm:lower() == targetShort then
        return token
      end
    end
  end
  return nil
end

local function PrunePendingInvites()
  local now = OS.Now()
  local n = 0
  for key, exp in pairs(Driver.pendingInvites) do
    if now >= exp or Driver.rosterKeys[key] then
      Driver.pendingInvites[key] = nil
    else
      n = n + 1
    end
  end
  return n
end

function Driver.ScanRoster()
  local roster = {}
  local inRaid = IsInRaidSafe()
  local inGroup = IsInGroupSafe()

  if inRaid then
    local count = GetGroupMembersSafe()
    if count > 40 then
      count = 40
    end
    for i = 1, count do
      local token = "raid" .. i
      local nm, online = nil, true
      if type(GetRaidRosterInfo) == "function" then
        local ok, rName, _, _, _, _, _, _, rOnline = pcall(GetRaidRosterInfo, i)
        if ok and not OS.IsSecret(rName) and type(rName) == "string" and rName ~= "" then
          nm = rName
          if not OS.IsSecret(rOnline) and rOnline ~= nil then
            online = rOnline and true or false
          else
            online = SafeUnitConnected(token)
          end
        end
      end
      if not nm then
        local uName, uRealm = SafeUnitName(token)
        if uName then
          nm = uRealm and (uName .. "-" .. uRealm) or uName
          online = SafeUnitConnected(token)
        end
      end
      if nm then
        local k = OS.Key(nm)
        if k ~= "" then
          roster[k] = { unit = token, name = OS.CleanName(nm), online = online }
        end
      end
    end
  elseif inGroup then
    local selfName = OS.PlayerName()
    local selfKey = OS.Key(selfName)
    if selfKey ~= "" then
      roster[selfKey] = { unit = "player", name = selfName, online = true }
    end
    for i = 1, 4 do
      local token = "party" .. i
      local uName, uRealm = SafeUnitName(token)
      if uName then
        local full = uRealm and (uName .. "-" .. uRealm) or uName
        local k = OS.Key(full)
        if k ~= "" then
          roster[k] = { unit = token, name = OS.CleanName(full), online = SafeUnitConnected(token) }
        end
      end
    end
  end

  Driver.rosterKeys = roster
  PrunePendingInvites()

  -- Advance invited/accepted riders to "joined" once present in our group roster,
  -- and demote "joined" back to "accepted" if they leave group.
  for i = 1, #Driver.queue do
    local e = Driver.queue[i]
    if roster[e.key] and (e.stage == "invited" or e.stage == "accepted" or e.stage == "queued") then
      e.stage = "joined"
      if e.status == "pending" then e.status = "accepted" end
    elseif not e._testMode and not roster[e.key] and e.stage == "joined" then
      e.stage = "accepted"
    end
  end

  if OS.db and OS.db.driver and type(OS.db.driver.crew) == "table" then
    Driver.SyncCrewStatuses(false)
  end

  OS.Emit("DRIVER_CHANGED")
  return roster
end

local lastExternalRefreshAt = 0
local externalScanPending = false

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
          -- Slot 9 is isOnline (skipping slot 8 officerNote).
          local okR, gName, _, _, _, _, _, _, _, gOnline = pcall(GetGuildRosterInfo, i)
          if okR and not OS.IsSecret(gName) and type(gName) == "string" and gName ~= "" then
            local gk = OS.Key(gName)
            if missingKeys[gk] and not foundOnline[gk] and not OS.IsSecret(gOnline) and gOnline == true then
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

function Driver.SyncCrewStatuses(emitIfChanged)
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
  local extOnline = hasMissing and ScanCrewExternalStatus(missingKeys) or {}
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
  if mode == "manual" then
    return math.max(0, math.min(39, math.floor(OS.Num(d.seats, 3))))
  end
  local inRaid = IsInRaidSafe()
  local inGroup = IsInGroupSafe()
  local cap = (mode == "raid" or inRaid) and 40 or 5
  local members = 1
  if inRaid or inGroup then
    local n = GetGroupMembersSafe()
    if n > 0 then
      members = n
    else
      local counted = 0
      for _ in pairs(Driver.rosterKeys) do
        counted = counted + 1
      end
      members = math.max(1, counted)
    end
  end
  local pending = PrunePendingInvites()
  return math.max(0, cap - members - pending)
end

function Driver.GetShift()
  local d = (OS.db and OS.db.driver) or {}
  local activeCount = 0
  for i = 1, #Driver.queue do
    local st = Driver.queue[i].status
    if st == "pending" or st == "accepted" then
      activeCount = activeCount + 1
    end
  end
  local mapID, x, y = OS.Places.Coords()
  return {
    name = OS.PlayerName(),
    dest = OS.Sanitize(d.dest or "Orgrimmar", 40),
    mapID = mapID or 0,
    x = x or 0,
    y = y or 0,
    price = math.max(0, math.floor(OS.Num(d.price, 0))),
    seats = Driver.ComputeSeats(),
    queue = activeCount,
    state = Driver.state == "closed" and "offline" or Driver.state,
    faction = OS.PlayerFaction(),
    note = OS.Sanitize(d.note or "", 48),
    realm = OS.PlayerRealm(),
    version = OS.VERSION,
    avgSummon = 0,
    quickRide = (d.acceptQuickRides == true and OS.IsQuickRideEligible()) and true or false,
  }
end

function Driver.SetAcceptQuickRides(on)
  OS.EnsureDB()
  local want = on and true or false
  if want and not OS.IsQuickRideEligible() then
    OS.db.driver.acceptQuickRides = false
    OS.Print("Quick Rides require a level 20+ Warlock.")
    OS.Emit("DRIVER_CHANGED")
    return false, "not_eligible"
  end
  OS.db.driver.acceptQuickRides = want
  if Driver.IsBroadcasting() then OS.AdapterHost.BroadcastShift(Driver.GetShift()) end
  OS.Emit("DRIVER_CHANGED")
  return true
end

function Driver.IsBroadcasting()
  return Driver.state ~= "closed"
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

local recentCompleted = {} -- [reqId] = { key, rider, rawRider, at }
local ratedReqIds = {}     -- [reqId] = true
local inviteCooldown = {}  -- [riderKey] = now

local function RememberCompleted(entry)
  if not entry or not entry.id then return end
  local now = OS.Now()
  for k, v in pairs(recentCompleted) do
    if (now - v.at) > 1800 then recentCompleted[k] = nil; ratedReqIds[k] = nil end
  end
  recentCompleted[entry.id] = { key = entry.key, rider = entry.rider, rawRider = entry.rawRider or entry.rider, at = now }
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
    -- Do not clamp to 4 so raid shifts can set up to 39 seats.
    d.seats = math.max(0, math.min(39, math.floor(OS.Num(seats, d.seats))))
  end
  if note ~= nil then
    d.note = OS.Sanitize(note, 48)
  end
  Driver.manualPause = false
  Driver.manualPauseReason = nil
  Driver.autoPausedReason = nil
  Driver.pauseReason = nil
  Driver.lastRiderAskAt = 0
  ResetAdapterReachProofs()
  Driver.state = "open"
  local paused = Driver.EvaluateAutoPause()
  if not paused then OS.AdapterHost.BroadcastShift(Driver.GetShift()) end
  if OS.IsTestMode() and OS.TestMode and type(OS.TestMode.OnDriverOpen) == "function" then
    OS.TestMode.OnDriverOpen()
  end
  OS.Emit("DRIVER_CHANGED")
  return Driver.state
end

function Driver.Pause(reason, isManual)
  if Driver.state == "closed" then
    return Driver.state
  end
  Driver.state = "paused"
  if isManual or reason == "manual" then
    Driver.manualPause = true
    Driver.manualPauseReason = reason or "manual"
    Driver.pauseReason = Driver.manualPauseReason
  else
    Driver.autoPausedReason = reason or "paused"
    if not Driver.manualPause then
      Driver.pauseReason = Driver.autoPausedReason
    end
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
  Driver.manualPauseReason = nil
  Driver.pauseReason = nil
  Driver.state = "open"
  local paused = Driver.EvaluateAutoPause()
  if not paused then OS.AdapterHost.BroadcastShift(Driver.GetShift()) end
  if OS.IsTestMode() and OS.TestMode and type(OS.TestMode.OnDriverOpen) == "function" then
    OS.TestMode.OnDriverOpen()
  end
  OS.Emit("DRIVER_CHANGED")
  return Driver.state
end

function Driver.Close()
  if Driver.state == "closed" then
    return Driver.state
  end
  local shift = Driver.GetShift()
  for i = 1, #Driver.queue do
    local entry = Driver.queue[i]
    if entry and entry.adapterId and entry.adapterId ~= "whisper" then
      OS.AdapterHost.SendDecline(entry.adapterId, entry.rawRider or entry.rider, entry.id, "closed")
    end
  end
  Driver.queue = {}
  Driver.pendingInvites = {}
  Driver.cancelledKeys = {}
  Driver.pendingSummonReqId = nil
  Driver.pendingSummonAt = 0
  Driver.castingReqId = nil
  Driver.lastRiderAskAt = 0
  ResetAdapterReachProofs()
  Driver.tradeState = { open = false, reqId = nil, rider = nil, riderKey = "", expected = 0, offered = 0, closedAt = 0 }
  Driver.state = "closed"
  Driver.pauseReason = nil
  Driver.manualPause = false
  Driver.manualPauseReason = nil
  Driver.autoPausedReason = nil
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

function Driver.SetNote(note)
  OS.EnsureDB()
  OS.db.driver.note = OS.Sanitize(note or "", 48)
  if Driver.IsBroadcasting() then
    OS.AdapterHost.BroadcastShift(Driver.GetShift())
  end
  OS.Emit("DRIVER_CHANGED")
end

function Driver.UpdateShiftFields(dest, price, note)
  OS.EnsureDB()
  local d = OS.db.driver
  local changed = false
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
  if changed then
    if Driver.IsBroadcasting() then OS.AdapterHost.BroadcastShift(Driver.GetShift()) end
    OS.Emit("DRIVER_CHANGED")
  end
  return changed
end

function Driver.SetSeats(seats)
  OS.EnsureDB()
  OS.db.driver.seats = math.max(0, math.min(39, math.floor(OS.Num(seats, 3))))
  if Driver.IsBroadcasting() then
    OS.AdapterHost.BroadcastShift(Driver.GetShift())
  end
  OS.Emit("DRIVER_CHANGED")
end

function Driver.SetSeatsMode(mode)
  OS.EnsureDB()
  local m = OS.Str(mode, "auto"):lower()
  if m ~= "auto" and m ~= "raid" and m ~= "manual" then
    m = "auto"
  end
  OS.db.driver.seatsMode = m
  if Driver.IsBroadcasting() then
    OS.AdapterHost.BroadcastShift(Driver.GetShift())
  end
  OS.Emit("DRIVER_CHANGED")
end

function Driver.EvaluateAutoPause()
  if Driver.state == "closed" then
    return false
  end
  local restricted, restrictReason = OS.IsRestricted()
  local autoOn = OS.db and OS.db.driver and OS.db.driver.autoPause
  if not autoOn then
    Driver.autoPausedReason = nil
    if Driver.manualPause then
      Driver.state = "paused"
      Driver.pauseReason = Driver.manualPauseReason or "manual"
      return true
    end
    if Driver.state == "paused" then
      Driver.state = "open"
      Driver.pauseReason = nil
      OS.AdapterHost.BroadcastShift(Driver.GetShift())
      OS.Emit("DRIVER_CHANGED")
    end
    return false
  end

  local minShards = math.max(0, math.floor(OS.Num(OS.db.driver.minShards, 1)))
  local inFlight = 0
  for i = 1, #Driver.queue do
    local st = Driver.queue[i].stage
    if st == "invited" or st == "joined" or st == "summoning" then inFlight = inFlight + 1 end
  end
  local reason = nil
  if OS.PlayerIsDead() then
    reason = "dead"
  elseif restricted then
    if not (restrictReason == "combat" and OS.db.driver.holdInCombat) then
      reason = restrictReason or "combat"
    end
  end
  if not reason then
    if OS.PlayerInInstance() then
      reason = "instance"
    elseif OS.PlayerOnTaxi() then
      reason = "taxi"
    elseif OS.PlayerIsAFK() then
      reason = "afk"
    elseif (OS.ShardCount() - inFlight) < minShards and OS.ShardCount() < math.max(1, minShards) then
      reason = "shards"
    end
  end

  Driver.autoPausedReason = reason

  -- Never overwrite a manual pause reason with a transient auto-pause reason.
  if Driver.manualPause then
    local manualReason = Driver.manualPauseReason or "manual"
    if Driver.state ~= "paused" or Driver.pauseReason ~= manualReason then
      Driver.state = "paused"
      Driver.pauseReason = manualReason
      OS.AdapterHost.BroadcastShift(Driver.GetShift())
      OS.Emit("DRIVER_CHANGED")
    end
    return true
  end

  if reason then
    if Driver.state ~= "paused" or Driver.pauseReason ~= reason then
      Driver.state = "paused"
      Driver.pauseReason = reason
      OS.AdapterHost.BroadcastShift(Driver.GetShift())
      OS.Emit("DRIVER_CHANGED")
    end
    return true
  elseif Driver.state == "paused" then
    Driver.state = "open"
    Driver.pauseReason = nil
    OS.AdapterHost.BroadcastShift(Driver.GetShift())
    OS.Emit("DRIVER_CHANGED")
    return false
  end
  return false
end

-- 3-window clicker crew helpers (auto-synced from group roster, Friends, and Guild).
function Driver.CrewList()
  OS.EnsureDB()
  local crew = OS.db.driver.crew
  local out = {}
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
  local clean = OS.CleanName(name)
  local key = OS.Key(name)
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
  Driver.SyncCrewStatuses(false)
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
      Driver.crewStatus[key] = nil
      OS.Emit("DRIVER_CHANGED")
      return true
    end
  end
  return false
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

-- Must only be called from a real user click handler.
function Driver.InviteCrew()
  if OS.IsRestricted() then
    return 0, "restricted"
  end
  if not CanInviteOrManage(false) then
    OS.Print("Only the party/raid leader or assistant can invite crew.")
    return 0, "not_leader"
  end
  OS.EnsureDB()
  local crew = OS.db.driver.crew or {}
  local selfKey = OS.Key(OS.PlayerName())
  local count = 0
  for i = 1, #crew do
    local name = crew[i]
    local key = OS.Key(name)
    if key ~= "" and key ~= selfKey and not Driver.rosterKeys[key] then
      if InviteUnitSafe(name) then
        Driver.pendingInvites[key] = OS.Now() + INVITE_TTL
        count = count + 1
      end
    end
  end
  if count > 0 then
    if Driver.IsBroadcasting() then
      OS.AdapterHost.BroadcastShift(Driver.GetShift())
    end
    OS.Emit("DRIVER_CHANGED")
  end
  return count
end

-- Queue management.
local function FindEntry(reqId)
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
      OS.AdapterHost.SendQueuePos(entry.adapterId, entry.rawRider or entry.rider, entry.id, pos, pos * 45)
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

function Driver.AcceptById(reqId, fromInvite)
  local entry = FindEntry(reqId)
  if not entry then
    return false
  end
  local wasPending = (entry.status == "pending")
  entry.status = "accepted"
  entry.stage = "accepted"
  local price = entry.isQuickRide and entry.price or (OS.db and OS.db.driver and OS.db.driver.price or entry.price)
  entry.price = math.max(0, math.floor(OS.Num(price, entry.price)))
  OS.AdapterHost.SendAccept(entry.adapterId, entry.rawRider or entry.rider, entry.id, entry.price, 45)
  BroadcastQueuePositions()
  OS.Emit("DRIVER_CHANGED")
  if wasPending and not fromInvite and not OS.InCombat() and not OS.IsRestricted()
    and CanInviteOrManage(false) and Driver.ComputeSeats() > 0 then
    Driver.OnInviteClicked(entry.id)
  end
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
  OS.AdapterHost.SendDecline(entry.adapterId, entry.rawRider or entry.rider, entry.id, r)
  Driver.pendingInvites[entry.key] = nil
  if Driver.pendingSummonReqId == entry.id then
    Driver.pendingSummonReqId = nil
  end
  if Driver.castingReqId == entry.id then
    Driver.castingReqId = nil
  end
  table.remove(Driver.queue, idx)
  BroadcastQueuePositions()
  if Driver.IsBroadcasting() then
    OS.AdapterHost.BroadcastShift(Driver.GetShift())
  end
  OS.Emit("DRIVER_CHANGED")
  return true
end

function Driver.OnInviteClicked(reqId)
  local entry = ResolveEntry(reqId)
  if not entry then return false, "no_entry" end
  if OS.IsRestricted() then return false, "restricted" end
  if not CanInviteOrManage(false) then
    OS.Print("Only the party/raid leader or assistant can invite riders.")
    return false, "not_leader"
  end
  if entry.status == "pending" then Driver.AcceptById(entry.id, true) end
  local target = entry.rawRider or entry.rider
  if not InviteUnitSafe(target) then return false, "invite_failed" end
  Driver.pendingInvites[entry.key] = OS.Now() + INVITE_TTL
  entry.stage = "invited"
  OS.AdapterHost.SendStage(entry.adapterId, target, entry.id, "invited", OS.PlayerName(), CrewNamesForStage())
  if Driver.IsBroadcasting() then OS.AdapterHost.BroadcastShift(Driver.GetShift()) end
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
  inviteCooldown[entry.key] = OS.Now()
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
  entry.paidAt = OS.Now()
  entry.paidCopper = entry.price
  if entry.adapterId and entry.adapterId ~= "whisper" then
    OS.AdapterHost.SendStage(entry.adapterId, entry.rawRider or entry.rider, entry.id, "paid", OS.PlayerName(), CrewNamesForStage())
  end
  OS.Emit("DRIVER_CHANGED")
  return true
end

function Driver.MarkDone(reqId)
  local entry, idx = FindEntry(reqId)
  if not entry then
    return false
  end
  if entry.adapterId and entry.adapterId ~= "whisper" then
    OS.AdapterHost.SendStage(entry.adapterId, entry.rawRider or entry.rider, entry.id, "done")
  end
  RememberCompleted(entry)
  Driver.pendingInvites[entry.key] = nil
  if Driver.pendingSummonReqId == entry.id then
    Driver.pendingSummonReqId = nil
  end
  if Driver.castingReqId == entry.id then
    Driver.castingReqId = nil
  end
  if (entry.stage == "arrived" or entry.stage == "paid" or entry.stage == "summon_accepted") and OS.RecordSummon then
    OS.RecordSummon(entry)
  end
  table.remove(Driver.queue, idx)
  BroadcastQueuePositions()
  if Driver.IsBroadcasting() then
    OS.AdapterHost.BroadcastShift(Driver.GetShift())
  end
  OS.Emit("DRIVER_CHANGED")
  return true
end

function Driver.OnThanksClicked(reqId)
  local entry = ResolveEntry(reqId)
  if not entry then return false, "no_entry" end
  return Driver.MarkDone(entry.id)
end

-- Proof-based 6-check reachability summary ("Can riders see you?").
function Driver.ReachabilityStatus()
  local now = OS.Now()
  local sh = Driver.GetShift()
  local wb = OS.AdapterHost and OS.AdapterHost.Get("wuber")
  local na = OS.AdapterHost and OS.AdapterHost.Get("native")
  local wf = (wb and type(wb.ReachFacts) == "function") and wb.ReachFacts() or { enabled = false }
  local nf = (na and type(na.ReachFacts) == "function") and na.ReachFacts() or { enabled = false }
  local listed = (Driver.state == "open")
  local seats = Driver.ComputeSeats()
  local priceOk = (not wf.enabled) or (math.floor(OS.Num(sh.price, 0)) >= 5000)
  local defaultWuberChan = OS.PlayerFaction() == "A" and "WuberRideA" or "WuberRideH"
  local defaultNativeChan = OS.PlayerFaction() == "A" and "OpenSummonA" or "OpenSummonH"

  local echoAt = wf.enabled and OS.Num(wf.lastOwnEchoAt, 0) or OS.Num(nf.lastOwnEchoAt, 0)
  local otherAt = wf.enabled and OS.Num(wf.lastOtherHeardAt, 0) or OS.Num(nf.lastOtherHeardAt, 0)
  local echoAge = echoAt > 0 and (now - echoAt) or nil
  local otherAge = otherAt > 0 and (now - otherAt) or nil
  local riderAge = Driver.lastRiderAskAt > 0 and (now - Driver.lastRiderAskAt) or nil
  local chLabel = (not wf.enabled and not nf.enabled) and "No adapters"
    or (wf.enabled and ((not priceOk and "Price < 50s") or (wf.joined and OS.Str(wf.channel, "joined") or ("not on " .. OS.Str(wf.channel, defaultWuberChan)))))
    or (nf.joined and OS.Str(nf.channel, "joined") or ("not on " .. OS.Str(nf.channel, defaultNativeChan)))
  local chOk = (wf.enabled and priceOk and wf.joined) or ((not wf.enabled) and nf.enabled and nf.joined)

  local listedFix = (not listed) and { label = "Drive", kind = "open_drive", target = "drive" } or nil
  local seatsFix = (listed and seats <= 0) and { label = "Drive", kind = "open_drive", target = "drive" } or nil
  local channelFix = nil
  if not wf.enabled and not nf.enabled then
    channelFix = { label = "Enable", kind = "enable_nets", target = "all" }
  elseif wf.enabled and not priceOk then
    channelFix = { label = "Set 50s", kind = "price50s", target = "5000" }
  elseif wf.enabled and not wf.joined then
    channelFix = { label = "Join", kind = "join", target = OS.Str(wf.channel, defaultWuberChan) }
  elseif (not wf.enabled) and nf.enabled and not nf.joined then
    channelFix = { label = "Join", kind = "join", target = OS.Str(nf.channel, defaultNativeChan) }
  end

  local rows = {
    { key = "listed", label = "Listed for riders", value = listed and "Available" or (Driver.state == "paused" and "Paused" or "Unavailable"), level = listed and "ok" or (Driver.state == "paused" and "warn" or "bad"), fix = listedFix },
    { key = "seats", label = "Seats riders see", value = seats > 0 and tostring(seats) or "0 (Full)", level = (not listed and "check") or (seats > 0 and "ok" or "bad"), fix = seatsFix },
    { key = "channel", label = wf.enabled and "Wuber channel" or "OpenSummon channel", value = chLabel, level = chOk and "ok" or "bad", fix = channelFix },
    { key = "echo", label = "Your messages come back", value = (echoAge and echoAge <= 600) and (math.floor(echoAge) .. "s ago") or "no answer", level = (echoAge and echoAge <= 600) and "ok" or "check" },
    { key = "others", label = "Other peers heard", value = (otherAge and otherAge <= 300) and (math.floor(otherAge) .. "s ago") or "not yet this shift", level = (otherAge and otherAge <= 300) and "ok" or "check" },
    { key = "rider", label = "A rider asked you", value = (riderAge and riderAge <= 900) and (math.floor(riderAge) .. "s ago") or "not yet this shift", level = (riderAge and riderAge <= 900) and "ok" or "check" },
  }

  local level, summary, fixText, primaryFix = "check", "Checking...", nil, nil
  if not listed then
    level = Driver.state == "paused" and "warn" or "bad"
    summary = Driver.state == "paused" and "Paused" or "Unavailable"
    primaryFix = listedFix
    if Driver.state == "paused" then
      local pr = Driver.pauseReason and (" (" .. Driver.pauseReason .. ")") or ""
      fixText = "Paused" .. pr .. ". Click Resume when ready."
    else
      fixText = "Click Available to list for riders."
    end
  elseif not wf.enabled and not nf.enabled then
    level, summary, fixText, primaryFix = "bad", "No networks", "Enable Wuber Bridge or OPENSUM in Networks.", channelFix
  elseif seats <= 0 then
    level, summary, fixText, primaryFix = "bad", "Group full", "Free a seat or change Seats Mode in Settings.", seatsFix
  elseif wf.enabled and not priceOk then
    level, summary, fixText, primaryFix = "bad", "Price < 50s", "Raise price to 50s+ for Wuber visibility.", channelFix
  elseif wf.enabled and not wf.joined then
    level, summary, primaryFix = "bad", "Not on Wuber", channelFix
    fixText = "Type /join " .. OS.Str(wf.channel, defaultWuberChan)
  elseif (not wf.enabled) and nf.enabled and not nf.joined then
    level, summary, primaryFix = "bad", "Not on channel", channelFix
    fixText = "Type /join " .. OS.Str(nf.channel, defaultNativeChan)
  elseif (echoAge and echoAge <= 600) and ((otherAge and otherAge <= 300) or (riderAge and riderAge <= 900)) then
    level, summary = "ok", "Visible"
  else
    level, summary = "check", "Checking"
    fixText = "Waiting for channel echo & peer proof. Click Check again."
  end
  return { level = level, summary = summary, fixText = fixText, primaryFix = primaryFix, rows = rows }
end

function Driver.CheckReachabilityNow()
  if Driver.IsBroadcasting() then
    OS.AdapterHost.BroadcastShift(Driver.GetShift())
  end
  OS.AdapterHost.PingAll(true)
  OS.Emit("DRIVER_CHANGED")
  return Driver.ReachabilityStatus()
end

-- Unified 1-button state machine for OpenSummonCastButton (docked in Drive & floating Mini-HUD).
local function CompactSlashTarget(raw)
  local full = OS.FullName(raw)
  local nm, rlm = full:match("^(.-)%-(.+)$")
  if nm and rlm then
    return (nm:gsub("%s+", "") .. "-" .. rlm:gsub("[%s']+", ""))
  end
  return (full:gsub("%s+", ""))
end

function Driver.NextButtonPlan(macroBuilder, selectedReqId)
  OS.EnsureDB()
  local dCfg = OS.db.driver or {}
  local kw = OS.Sanitize(dCfg.whisperKeyword or "summon", 20)
  if kw == "" then kw = "summon" end
  local sh = Driver.GetShift()

  if Driver.state == "closed" then
    return { mode = "idle", title = "Unavailable", sub = "Click Available to start taking riders", macro = "", reqId = nil }
  end
  if OS.InCombat() then
    return { mode = "wait", title = "Paused during combat", sub = "Actions resume when combat ends", macro = "", reqId = nil }
  end

  if OS.IsTestMode and OS.IsTestMode() then
    macroBuilder = function() return "" end
  end
  local q = Driver.queue
  local paidE, joinedE, summonE, portalE, arrivedE, invitedE, queuedE
  local function Consider(e)
    local st = OS.Str(e.stage, e.status)
    if st == "paid" and not paidE then paidE = e
    elseif (st == "joined" or (Driver.rosterKeys[e.key] and (st == "invited" or st == "accepted" or st == "queued"))) and not joinedE then joinedE = e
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
    local reserved = (uninv ~= "" and (#uninv + 1) or 0) + #wPrefix
    local avail = math.max(0, 255 - reserved)
    local thanks = (wPrefix ~= "" and avail > 0) and OS.FormatTemplate(OS.Str(dCfg.thanksText, "Thanks for riding with OpenSummons!"), {
      rider = paidE.rider, driver = OS.PlayerName(), dest = sh.dest or "", price = paidE.price or 0,
    }, avail) or ""
    local lines = {}
    if thanks ~= "" then lines[#lines + 1] = wPrefix .. thanks end
    if uninv ~= "" then lines[#lines + 1] = uninv end
    local macro = table.concat(lines, "\n")
    return {
      mode = "thanks",
      title = "Thank " .. OS.TruncUtf8(paidE.rider, 20) .. " & Finish",
      sub = "Click: whispers thanks & finishes ride",
      macro = macro,
      reqId = paidE.id,
    }
  end

  if Driver.tradeState and Driver.tradeState.open and Driver.tradeState.reqId then
    local te = FindEntry(Driver.tradeState.reqId)
    if te then
      local offStr = OS.FormatMoney(Driver.tradeState.offered, "0c")
      local expStr = OS.FormatMoney(te.price, "0c")
      return {
        mode = "wait",
        title = OS.TruncUtf8(te.rider, 18) .. " is trading",
        sub = "Offered " .. offStr .. " / " .. expStr .. " - click Trade in game window",
        macro = "",
        reqId = te.id,
      }
    end
  end

  if joinedE then
    local mac = type(macroBuilder) == "function" and macroBuilder(joinedE) or ""
    return {
      mode = "summon",
      title = "Summon: " .. OS.TruncUtf8(joinedE.rider, 22),
      sub = "Click: dismounts, targets & casts Ritual of Summoning",
      macro = mac,
      reqId = joinedE.id,
    }
  end
  if summonE then
    return {
      mode = "wait",
      title = "Summoning " .. OS.TruncUtf8(summonE.rider, 22),
      sub = "Your crew clicks the portal",
      macro = "",
      reqId = summonE.id,
    }
  end
  if portalE then
    if portalE.adapterId == "whisper" then
      local mac = type(macroBuilder) == "function" and macroBuilder(portalE) or ""
      return {
        mode = "summon",
        title = "Re-summon or wait: " .. OS.TruncUtf8(portalE.rider, 16),
        sub = "Whisper rider has no addon; click Done after trade",
        macro = mac,
        reqId = portalE.id,
      }
    end
    return {
      mode = "wait",
      title = "Summon sent to " .. OS.TruncUtf8(portalE.rider, 20),
      sub = "Waiting for rider to accept summon",
      macro = "",
      reqId = portalE.id,
    }
  end
  if arrivedE then
    if math.floor(OS.Num(arrivedE.price, 0)) <= 0 then
      return {
        mode = "thanks",
        title = "Finish free ride: " .. OS.TruncUtf8(arrivedE.rider, 16),
        sub = "Click to finish ride",
        macro = "",
        reqId = arrivedE.id,
      }
    end
    return {
      mode = "wait",
      title = "Waiting for " .. OS.TruncUtf8(arrivedE.rider, 18) .. "'s " .. OS.FormatMoney(arrivedE.price),
      sub = "Rider will trade you (or click Paid in row)",
      macro = "",
      reqId = arrivedE.id,
    }
  end
  if invitedE then
    -- Keep cast macro armed while invited so roster-lagged clicks still summon smoothly.
    local mac = type(macroBuilder) == "function" and macroBuilder(invitedE) or ""
    return {
      mode = "summon",
      title = "Invited " .. OS.TruncUtf8(invitedE.rider, 22),
      sub = "Waiting to join group (click once joined to summon)",
      macro = mac,
      reqId = invitedE.id,
    }
  end
  if Driver.state == "paused" then
    local reason = Driver.pauseReason and (" (" .. Driver.pauseReason .. ")") or ""
    return { mode = "wait", title = "Paused" .. reason, sub = "No new invites - click Resume", macro = "", reqId = nil }
  end
  if queuedE then
    local qTag = queuedE.isQuickRide and "[QUICK] " or ""
    return {
      mode = "invite",
      title = "Invite " .. qTag .. OS.TruncUtf8(queuedE.rider, 20),
      sub = (queuedE.isQuickRide and ("Golden Quick Ride · " .. OS.FormatMoney(queuedE.price)) or "Click to invite rider into group"),
      macro = "",
      reqId = queuedE.id,
      isQuickRide = queuedE.isQuickRide and true or false,
    }
  end

  return {
    mode = "idle",
    title = "Available - waiting for riders",
    sub = OS.FormatMoney(sh.price) .. " to " .. OS.Str(sh.dest, "") .. " - whisper word: " .. kw,
    macro = "",
    reqId = nil,
  }
end

local VALID_QR_PRICES = { [5000] = true, [10000] = true, [15000] = true, [20000] = true }

local function EnqueueAndMaybeAutoInvite(req)
  local rawRider = OS.FullName(req.rawRider or req.rider)
  local riderKey = OS.Key(rawRider)
  if riderKey == "" or riderKey == OS.Key(OS.PlayerName()) then return false end
  if OS.Block and OS.Block.IsBlocked(rawRider, "rider") then
    OS.EnsureDB()
    OS.db.stats.blockedDrops = (OS.db.stats.blockedDrops or 0) + 1
    return false
  end
  if Driver.state == "closed" then
    if req.adapterId and req.adapterId ~= "whisper" then
      OS.AdapterHost.SendDecline(req.adapterId, rawRider, req.id, "closed")
    end
    return false
  end
  Driver.EvaluateAutoPause()
  if Driver.state == "paused" then
    if req.adapterId and req.adapterId ~= "whisper" then
      OS.AdapterHost.SendDecline(req.adapterId, rawRider, req.id, Driver.pauseReason or "busy")
    end
    return false
  end
  if FindEntry(req.id) or #Driver.queue >= 25 then return false end
  -- Dedupe requests from riders already in queue across all adapters.
  for i = 1, #Driver.queue do if Driver.queue[i].key == riderKey then return false end end

  local isQr = req.isQuickRide and true or false
  local reqPrice = math.max(0, math.floor(OS.Num(req.price, 0)))
  if isQr then
    OS.EnsureDB()
    if not (OS.db.driver and OS.db.driver.acceptQuickRides == true and OS.IsQuickRideEligible()) then
      if req.adapterId and req.adapterId ~= "whisper" then
        OS.AdapterHost.SendDecline(req.adapterId, rawRider, req.id, "no_quickride")
      end
      return false
    end
    if not VALID_QR_PRICES[reqPrice] then
      if req.adapterId and req.adapterId ~= "whisper" then
        OS.AdapterHost.SendDecline(req.adapterId, rawRider, req.id, "price")
      end
      return false
    end
  end

  Driver.cancelledKeys[riderKey] = nil
  local entry = {
    id = req.id,
    rider = OS.CleanName(rawRider),
    rawRider = rawRider,
    key = riderKey,
    adapterId = req.adapterId,
    dest = OS.Sanitize(req.dest or "", 40),
    price = reqPrice,
    isQuickRide = isQr,
    note = OS.Sanitize(req.note or "", 48),
    status = "pending",
    stage = "queued",
    ts = OS.Now(),
  }
  Driver.queue[#Driver.queue + 1] = entry
  Driver.lastRiderAskAt = OS.Now()
  if req.adapterId and req.adapterId ~= "whisper" then BroadcastQueuePositions() end
  OS.Emit("DRIVER_CHANGED")
  OS.PlayAlert("request")
  local tag = isQr and "|cfffbbf24QUICK RIDE|r" or "|cff38bdf8normal ride|r"
  OS.Print("New " .. tag .. " from " .. entry.rider .. " (" .. OS.FormatMoney(entry.price) .. ")")

  OS.EnsureDB()
  local recentInv = inviteCooldown[riderKey] and (OS.Now() - inviteCooldown[riderKey]) < 60
  if not recentInv and OS.db.driver and OS.db.driver.autoInvite ~= false and not OS.InCombat() and not OS.IsRestricted()
    and CanInviteOrManage(false) and Driver.ComputeSeats() > 0 then
    inviteCooldown[riderKey] = OS.Now()
    Driver.OnInviteClicked(entry.id)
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
      table.remove(Driver.queue, i)
      changed = true
    end
  end
  if changed then BroadcastQueuePositions(); OS.Emit("DRIVER_CHANGED") end
end)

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
  for _, bad in ipairs({ " thanks ", " thx ", " thank ", " cancel ", " how much ", " wts ", " nvm " }) do
    if padded:find(bad, 1, true) then return end
  end
  local sh = Driver.GetShift()
  EnqueueAndMaybeAutoInvite({
    id = OS.NewId(),
    rider = OS.CleanName(rawSender),
    rawRider = rawSender,
    adapterId = "whisper",
    dest = sh.dest or "",
    price = sh.price or 0,
    note = "whisper",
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
        ratedReqIds[evt.id] = true
        OS.RecordRating(rc.rawRider or rc.rider, st, "received")
        OS.Print(rc.rider .. " rated your summon " .. st .. "/5 stars.")
        OS.Emit("DRIVER_CHANGED")
      end
    end
    return
  end
  -- Sender-verify C/Y/L strictly against queued rider's canonical key.
  local fromKey = OS.Key(evt.from)
  if fromKey == "" or fromKey ~= entry.key then
    return
  end

  if evt.kind == "C" then
    Driver.cancelledKeys[entry.key] = OS.Now()
    Driver.pendingInvites[entry.key] = nil
    if Driver.pendingSummonReqId == entry.id then
      Driver.pendingSummonReqId = nil
    end
    if Driver.castingReqId == entry.id then
      Driver.castingReqId = nil
    end
    if entry.stage == "invited" or entry.stage == "joined" or entry.stage == "summoning" or entry.stage == "portal" or entry.stage == "summon_accepted" then
      OS.Print(entry.rider .. " cancelled while " .. entry.stage .. "!")
      OS.PlayAlert("cancel")
    end
    table.remove(Driver.queue, idx)
    BroadcastQueuePositions()
    if Driver.IsBroadcasting() then
      OS.AdapterHost.BroadcastShift(Driver.GetShift())
    end
    OS.Emit("DRIVER_CHANGED")
  elseif evt.kind == "Y" then
    entry.stage = "summon_accepted"
    OS.Emit("DRIVER_CHANGED")
  elseif evt.kind == "L" then
    entry.stage = "arrived"
    OS.Emit("DRIVER_CHANGED")
  elseif evt.kind == "T" then
    local st = math.floor(OS.Num(evt.stars, 0))
    if st >= 1 and st <= 5 and not ratedReqIds[evt.id] and OS.RecordRating then
      ratedReqIds[evt.id] = true
      OS.RecordRating(entry.rawRider or entry.rider, st, "received")
      OS.Print(entry.rider .. " rated your summon " .. st .. "/5 stars.")
      OS.Emit("DRIVER_CHANGED")
    end
  end
end)

-- Spellcast confirmation for Ritual of Summoning.
local function MatchesSummonSpell(arg2, arg3)
  if arg3 ~= nil and not OS.IsSecret(arg3) and OS.Num(arg3, 0) == SUMMON_SPELL_ID then
    return true
  end
  if arg2 ~= nil and not OS.IsSecret(arg2) and OS.Num(arg2, 0) == SUMMON_SPELL_ID then
    return true
  end
  local localized = nil
  if type(C_Spell) == "table" and type(C_Spell.GetSpellName) == "function" then
    local ok, nm = pcall(C_Spell.GetSpellName, SUMMON_SPELL_ID)
    if ok and not OS.IsSecret(nm) and type(nm) == "string" and nm ~= "" then
      localized = nm:lower()
    end
  end
  for _, v in ipairs({ arg2, arg3 }) do
    if type(v) == "string" and not OS.IsSecret(v) then
      local lv = v:lower()
      if (localized and lv == localized) or lv:find("summon", 1, true) then
        return true
      end
    end
  end
  return arg2 == nil and arg3 == nil
end

local function OnSpellcastBegin(event, unit, arg2, arg3)
  if OS.IsSecret(unit) or unit ~= "player" then
    return
  end
  if not MatchesSummonSpell(arg2, arg3) then
    return
  end
  local now = OS.Now()
  if Driver.pendingSummonReqId and (now - Driver.pendingSummonAt) <= 10 then
    local entry = FindEntry(Driver.pendingSummonReqId)
    if entry then
      ConfirmSummonStage(entry, "summoning")
      return
    end
  end
  if event == "UNIT_SPELLCAST_CHANNEL_START" and Driver.castingReqId then
    local entry = FindEntry(Driver.castingReqId)
    if entry and entry.stage == "summoning" then
      ConfirmSummonStage(entry, "portal")
      return
    end
  end
  Driver.lastSummonCastAt = now
end

local function OnSpellcastAbort(_, unit, arg2, arg3)
  if OS.IsSecret(unit) or unit ~= "player" then
    return
  end
  if not MatchesSummonSpell(arg2, arg3) then
    return
  end
  local changed = false
  if Driver.pendingSummonReqId then
    Driver.pendingSummonReqId = nil
    Driver.pendingSummonAt = 0
    changed = true
  end
  if Driver.castingReqId then
    local entry = FindEntry(Driver.castingReqId)
    Driver.castingReqId = nil
    if entry and entry.stage == "summoning" then
      entry.stage = Driver.FindUnitToken(entry.rawRider or entry.rider) and "joined" or "accepted"
      OS.Print("Summon failed or interrupted for " .. entry.rider .. ".")
      changed = true
    end
  end
  if changed then
    OS.Emit("DRIVER_CHANGED")
  end
end

OS.RegisterEvent("UNIT_SPELLCAST_START", OnSpellcastBegin)
OS.RegisterEvent("UNIT_SPELLCAST_CHANNEL_START", OnSpellcastBegin)
OS.RegisterEvent("UNIT_SPELLCAST_FAILED", OnSpellcastAbort)
OS.RegisterEvent("UNIT_SPELLCAST_INTERRUPTED", OnSpellcastAbort)
OS.RegisterEvent("UNIT_SPELLCAST_CHANNEL_STOP", function(_, unit)
  if not OS.IsSecret(unit) and unit == "player" then
    if Driver.castingReqId then
      local entry = FindEntry(Driver.castingReqId)
      if entry and entry.stage == "summoning" then
        entry.stage = Driver.FindUnitToken(entry.rawRider or entry.rider) and "joined" or "accepted"
        OS.Emit("DRIVER_CHANGED")
      end
      Driver.castingReqId = nil
    end
  end
end)

-- Monitor shard count, combat lockdown, death, AFK, taxi, instances, and group roster.
OS.RegisterEvent("BAG_UPDATE", function()
  Driver.EvaluateAutoPause()
end)
OS.RegisterEvent("BAG_UPDATE_DELAYED", function()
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
OS.RegisterEvent("PLAYER_UNGHOST", function()
  Driver.EvaluateAutoPause()
end)
OS.RegisterEvent("PLAYER_FLAGS_CHANGED", function(_, unit)
  if unit == nil or (not OS.IsSecret(unit) and unit == "player") then
    Driver.EvaluateAutoPause()
  end
end)
OS.RegisterEvent("PLAYER_CONTROL_LOST", function()
  Driver.EvaluateAutoPause()
end)
OS.RegisterEvent("PLAYER_CONTROL_GAINED", function()
  Driver.EvaluateAutoPause()
end)
OS.RegisterEvent("ZONE_CHANGED_NEW_AREA", function()
  Driver.EvaluateAutoPause()
end)
OS.RegisterEvent("PLAYER_ENTERING_WORLD", function()
  Driver.ScanRoster()
  Driver.RequestCrewExternalRefresh()
  Driver.EvaluateAutoPause()
end)
OS.RegisterEvent("GROUP_ROSTER_UPDATE", function()
  local prevSeats = Driver.ComputeSeats()
  Driver.ScanRoster()
  if Driver.IsBroadcasting() and Driver.ComputeSeats() ~= prevSeats then
    OS.AdapterHost.BroadcastShift(Driver.GetShift())
  end
end)
local function ScheduleExternalCrewScan()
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
  Driver.tradeState = { open = false, reqId = nil, rider = nil, riderKey = "", expected = 0, offered = 0 }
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
    Driver.tradeState = { open = true, reqId = matched.id, rider = matched.rider, riderKey = matched.key, expected = matched.price, offered = 0 }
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
  Driver.tradeState = { open = false, reqId = nil, rider = nil, riderKey = "", expected = 0, offered = 0, closedAt = 0 }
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
        entry.paidCopper = offered
        OS.Print("Warning: " .. entry.rider .. " traded " .. OS.FormatMoney(offered, "0c") .. " (short of " .. OS.FormatMoney(due) .. "). Click Paid manually if accepted.")
        Driver.tradeState.open = false
        Driver.tradeState.reqId = nil
        OS.Emit("DRIVER_CHANGED")
        return
      end
      entry.stage = "paid"
      entry.paidAt = OS.Now()
      entry.paidCopper = offered
      Driver.tradeState.open = false
      Driver.tradeState.reqId = nil
      OS.Print("Payment received from " .. entry.rider .. " — click Thank & Finish!")
      OS.Emit("DRIVER_CHANGED")
    end
  end
end)
