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
Driver.rosterKeys = {}
Driver.pendingInvites = {} -- [riderKey] = expiresAt
Driver.cancelledKeys = {}  -- [riderKey] = ts
Driver.pendingSummonReqId = nil
Driver.pendingSummonAt = 0
Driver.castingReqId = nil
Driver.lastSummonCastAt = 0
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

  -- Advance invited/accepted riders to "joined" once present in our group roster.
  for i = 1, #Driver.queue do
    local e = Driver.queue[i]
    if roster[e.key] and (e.stage == "invited" or e.stage == "accepted" or e.stage == "queued") then
      e.stage = "joined"
    end
  end

  if OS.db and OS.db.driver and type(OS.db.driver.crew) == "table" then
    local crew = OS.db.driver.crew
    for i = 1, #crew do
      local k = OS.Key(crew[i])
      if k ~= "" then
        local member = roster[k]
        if member then
          Driver.crewOnline[k] = member.online and true or false
        elseif inRaid or inGroup then
          Driver.crewOnline[k] = false
        end
      end
    end
  end

  OS.Emit("DRIVER_CHANGED")
  return roster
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
  for i = 1, #Driver.queue do
    local entry = Driver.queue[i]
    if entry then
      OS.AdapterHost.SendDecline(entry.adapterId, entry.rawRider or entry.rider, entry.id, "closed")
    end
  end
  Driver.queue = {}
  Driver.pendingInvites = {}
  Driver.cancelledKeys = {}
  Driver.pendingSummonReqId = nil
  Driver.pendingSummonAt = 0
  Driver.castingReqId = nil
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
  if not OS.db or not OS.db.driver or not OS.db.driver.autoPause then
    Driver.autoPausedReason = nil
    if Driver.manualPause then
      Driver.state = "paused"
      Driver.pauseReason = Driver.manualPauseReason or "manual"
      return true
    end
    return false
  end

  local minShards = math.max(0, math.floor(OS.Num(OS.db.driver.minShards, 1)))
  local reason = nil
  local restricted, restrictReason = OS.IsRestricted()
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
    elseif OS.ShardCount() < minShards then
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
  if IsInGroupSafe() or IsInRaidSafe() then
    local member = Driver.rosterKeys[key]
    Driver.crewOnline[key] = member and member.online and true or false
  else
    Driver.crewOnline[key] = true
  end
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

function Driver.AcceptById(reqId)
  local entry = FindEntry(reqId)
  if not entry then
    return false
  end
  entry.status = "accepted"
  entry.stage = "accepted"
  local price = OS.db and OS.db.driver and OS.db.driver.price or entry.price
  entry.price = math.max(0, math.floor(OS.Num(price, entry.price)))
  OS.AdapterHost.SendAccept(entry.adapterId, entry.rawRider or entry.rider, entry.id, entry.price, 45)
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
  if entry.status == "pending" then Driver.AcceptById(entry.id) end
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
  if not CanInviteOrManage(true) then
    OS.Print("Only the party/raid leader or assistant can remove riders.")
    return false, "not_leader"
  end
  local target = entry.rawRider or entry.rider
  local kicked = false
  if type(UninviteUnit) == "function" then
    kicked = pcall(UninviteUnit, target) and true or false
  elseif type(C_PartyInfo) == "table" and type(C_PartyInfo.UninviteUnit) == "function" then
    kicked = pcall(C_PartyInfo.UninviteUnit, target) and true or false
  end
  if not kicked then return false, "kick_failed" end
  OS.Emit("DRIVER_CHANGED")
  return true
end

function Driver.OpenTradeWith(reqId)
  local entry = ResolveEntry(reqId)
  if not entry then return false, "no_entry" end
  if OS.InCombat() or OS.IsRestricted() then
    OS.Print("Cannot open trade during combat.")
    return false, "combat"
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
  local sent, err = OS.AdapterHost.SendStage(entry.adapterId, target, entry.id, stage, OS.PlayerName(), CrewNamesForStage())
  if not sent then return false, err or "send_failed" end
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

function Driver.MarkDone(reqId)
  local entry, idx = FindEntry(reqId)
  if not entry then
    return false
  end
  OS.AdapterHost.SendStage(entry.adapterId, entry.rawRider or entry.rider, entry.id, "done")
  Driver.pendingInvites[entry.key] = nil
  if Driver.pendingSummonReqId == entry.id then
    Driver.pendingSummonReqId = nil
  end
  if Driver.castingReqId == entry.id then
    Driver.castingReqId = nil
  end
  if OS.RecordSummon then OS.RecordSummon(entry) end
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

-- Unified 1-button state machine for OpenSummonCastButton (docked in Drive & floating Mini-HUD).
function Driver.NextButtonPlan(macroBuilder)
  OS.EnsureDB()
  local dCfg = OS.db.driver or {}
  local kw = OS.Sanitize(dCfg.whisperKeyword or "summon", 20)
  if kw == "" then kw = "summon" end
  local sh = Driver.GetShift()

  if Driver.state == "closed" then
    return { mode = "idle", title = "Unavailable", sub = "Click Available to start taking riders", macro = "", reqId = nil }
  end
  if Driver.state == "paused" then
    local reason = Driver.pauseReason and (" (" .. Driver.pauseReason .. ")") or ""
    return { mode = "wait", title = "Paused" .. reason, sub = "No new invites - click Resume", macro = "", reqId = nil }
  end

  local q = Driver.queue
  local paidE, joinedE, summonE, portalE, arrivedE, invitedE, queuedE
  for i = 1, #q do
    local e = q[i]
    local st = OS.Str(e.stage, e.status)
    if st == "paid" and not paidE then paidE = e
    elseif (st == "joined" or (Driver.rosterKeys[e.key] and (st == "invited" or st == "accepted" or st == "queued"))) and not joinedE then joinedE = e
    elseif st == "summoning" and not summonE then summonE = e
    elseif (st == "portal" or st == "summon_accepted") and not portalE then portalE = e
    elseif st == "arrived" and not arrivedE then arrivedE = e
    elseif st == "invited" and not invitedE then invitedE = e
    elseif (st == "queued" or st == "accepted" or e.status == "pending") and not queuedE then queuedE = e end
  end

  if paidE then
    local thanks = OS.FormatTemplate(OS.Str(dCfg.thanksText, "Thanks for riding with OpenSummons!"), {
      rider = paidE.rider, driver = OS.PlayerName(), dest = sh.dest or "", price = paidE.price or 0,
    }, 180)
    local lines = {}
    if thanks ~= "" then lines[#lines + 1] = "/w " .. (paidE.rawRider or paidE.rider) .. " " .. thanks end
    if dCfg.autoKickAfterThanks ~= false and IsInGroupSafe() and CanInviteOrManage(true) and Driver.FindUnitToken(paidE.rawRider or paidE.rider) then
      lines[#lines + 1] = "/uninvite " .. (paidE.rawRider or paidE.rider)
    end
    local macro = table.concat(lines, "\n")
    if #macro > 255 then macro = OS.TruncUtf8(macro, 255) end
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
    return {
      mode = "wait",
      title = "Summon sent to " .. OS.TruncUtf8(portalE.rider, 20),
      sub = "Waiting for rider to accept summon",
      macro = "",
      reqId = portalE.id,
    }
  end
  if arrivedE then
    return {
      mode = "wait",
      title = "Waiting for " .. OS.TruncUtf8(arrivedE.rider, 18) .. "'s " .. OS.FormatMoney(arrivedE.price),
      sub = "Rider will trade you",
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
  if queuedE then
    return {
      mode = "invite",
      title = "Invite " .. OS.TruncUtf8(queuedE.rider, 22),
      sub = "Click to invite rider into group",
      macro = "",
      reqId = queuedE.id,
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

local function EnqueueAndMaybeAutoInvite(req)
  local rawRider = OS.FullName(req.rawRider or req.rider)
  local riderKey = OS.Key(rawRider)
  if riderKey == "" then return false end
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
  if FindEntry(req.id) then return false end
  -- Dedupe whisper requests from riders already in queue.
  if req.adapterId == "whisper" then
    for i = 1, #Driver.queue do if Driver.queue[i].key == riderKey then return false end end
  end

  Driver.cancelledKeys[riderKey] = nil
  local entry = {
    id = req.id,
    rider = OS.CleanName(rawRider),
    rawRider = rawRider,
    key = riderKey,
    adapterId = req.adapterId,
    dest = OS.Sanitize(req.dest or "", 40),
    price = math.max(0, math.floor(OS.Num(req.price, 0))),
    note = OS.Sanitize(req.note or "", 48),
    status = "pending",
    stage = "queued",
    ts = OS.Now(),
  }
  Driver.queue[#Driver.queue + 1] = entry
  if req.adapterId and req.adapterId ~= "whisper" then BroadcastQueuePositions() end
  OS.Emit("DRIVER_CHANGED")
  OS.PlayAlert("request")
  OS.Print("New request from " .. entry.rider .. " (" .. (req.adapterId or "net") .. ")")

  OS.EnsureDB()
  if OS.db.driver and OS.db.driver.autoInvite ~= false and not OS.InCombat() and not OS.IsRestricted()
    and CanInviteOrManage(false) and Driver.ComputeSeats() > 0 then
    Driver.OnInviteClicked(entry.id)
  end
  return true
end

-- Incoming request & event wiring.
OS.On("RIDE_REQUEST", function(req)
  if type(req) ~= "table" or not req.id or not req.rider then return end
  EnqueueAndMaybeAutoInvite(req)
end)

-- Whisper keyword trigger (e.g., player whispers "summon" while driver is Available).
OS.RegisterEvent("CHAT_MSG_WHISPER", function(_, text, sender)
  if Driver.state ~= "open" or OS.IsSecret(text) or OS.IsSecret(sender) then return end
  OS.EnsureDB()
  local kw = OS.Sanitize((OS.db.driver and OS.db.driver.whisperKeyword) or "summon", 20):lower()
  if kw == "" then return end
  local rawSender = OS.FullName(sender)
  if rawSender == "" or OS.Key(rawSender) == OS.Key(OS.PlayerName()) then return end
  local clean = OS.Str(text, ""):lower():gsub("[%c%p]", " "):gsub("%s+", " "):match("^%s*(.-)%s*$") or ""
  if clean == "" then return end
  local padded = " " .. clean .. " "
  if not padded:find(" " .. kw .. " ", 1, true) then return end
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
    if entry.stage == "invited" or entry.stage == "summoning" or entry.stage == "portal" then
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
    if st >= 1 and st <= 5 and OS.RecordRating then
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
      entry.stage = Driver.FindUnitToken(entry.rawRider or entry.rider) and "invited" or "accepted"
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
    Driver.castingReqId = nil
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
  Driver.EvaluateAutoPause()
end)
OS.RegisterEvent("GROUP_ROSTER_UPDATE", function()
  local prevSeats = Driver.ComputeSeats()
  Driver.ScanRoster()
  if Driver.IsBroadcasting() and Driver.ComputeSeats() ~= prevSeats then
    OS.AdapterHost.BroadcastShift(Driver.GetShift())
  end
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
    OS.Emit("DRIVER_CHANGED")
  end
end)

OS.RegisterEvent("UI_INFO_MESSAGE", function(_, arg1, arg2)
  local completeMsg = OS.Plain(_G.ERR_TRADE_COMPLETE)
  if type(completeMsg) ~= "string" or completeMsg == "" then completeMsg = "Trade complete." end
  local msgText = (type(arg2) == "string" and not OS.IsSecret(arg2)) and arg2 or ((type(arg1) == "string" and not OS.IsSecret(arg1)) and arg1 or nil)
  if msgText == completeMsg and Driver.tradeState.reqId then
    local entry = FindEntry(Driver.tradeState.reqId)
    if entry then
      entry.stage = "paid"
      entry.paidAt = OS.Now()
      entry.paidCopper = Driver.tradeState.offered
      Driver.tradeState.open = false
      Driver.tradeState.reqId = nil
      OS.Print("Payment received from " .. entry.rider .. " — click Thank & Finish!")
      OS.Emit("DRIVER_CHANGED")
    end
  end
end)
