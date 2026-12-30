-- OpenSummon: Adapters/WuberBridge.lua
-- Clean-room WUBER v1 wire bridge (drops priority flags & signed proofs: f[25], f[34], Q f[3], VG).

local _, OS = ...
local Bridge = {
  id = "wuber",
  label = "Wuber Bridge (WUBER)",
  prefix = "WUBER",
  enabledDefault = true,
  readOnly = false,
  stats = { rx = 0, tx = 0, dropped = 0 },
}

local hostRef = nil
local CHAN_WORDS = { "Ride", "Lift", "Road", "Trip", "Fare", "Route", "Wheel", "Lane", "Mile", "Path", "Hop", "Way" }
local MAX_ROUNDS, JOIN_GAP, ECHO_TIMEOUT, Q_QUIET, WUBER_MIN_PRICE, HINT_MAX_AGE = 4, 4, 10, 15, 5000, 86400
local WALK_SLOTS, SLOT_VOICE_TTL, BOUNTY_MAX_COPPER = MAX_ROUNDS * #CHAN_WORDS, 600, 500000
local KNOWN_CAP, KNOWN_TTL = 40, 14 * 86400
local GOSSIP_CAP, GOSSIP_FIELDS, GOSSIP_AGE = 40, 8, 10
local WD_INT, WD_MAX_MIN, WD_DRV_GAP, WD_FRESH, WD_OFFLINE, WD_ROUND, BOUNTY_W_MAX = 1, 12, 45, 90, 360, 15, 6

local RULESET_CODES = {
  ["EU-PVE"] = "A", ["EU-PVP"] = "B", ["EU-RP"] = "C", ["EU-RP-PVP"] = "D", ["EU-RPPVP"] = "D", ["EU-HC"] = "E",
  ["US-PVE"] = "F", ["US-PVP"] = "G", ["US-RP"] = "H", ["US-RP-PVP"] = "I", ["US-RPPVP"] = "I", ["US-HC"] = "J",
}
local VALID_STATES = { open = true, busy = true, paused = true, offline = true }
local REFUSALS = {
  WRONG_PASSWORD = 1, CHANNEL_PASSWORD_REQUEST = 1, NOT_ALLOWED_IN_CHANNEL = 1,
  BANNED = 1, CHANNEL_FULL = 1, THROTTLED = 1, INVALID_NAME = 1, MUTED = 1, NO_CHAT_PERMISSION = 1,
}
local ORDER_DAY0, SKIP_TTL, SILENCE_SKIP_TTL = 1793491200, 1800, 180
local stats = Bridge.stats

local walkIdx, walkFaction, walkInitialized, walkWrapped = 1, nil, false, false
local activeChannelName, activeSlot, lastAttemptedChannel, pingedSlot, pendingVoiceSlot = nil, nil, nil, nil, nil
local pendingJoinChan, pendingLeaveChan = nil, nil
local channelLocked, needsManualJoin, heardPeers = false, false, false
local resumedSavedSlot, settledSilent, wasWuberBroadcasting, deferredWalk, loginDeferred = false, false, false, false, false
local skippedChannels, hardSkipped, lastQueuePos, slotVoices, driverOrder = {}, {}, {}, {}, {}
local driverOrderCount = 0
local driverLastHeardAt, gossipQueue, offlineBackoff = {}, {}, {}
local wdPerDriver, wdSentTimes, wdQueue = {}, {}, {}
local wdTimer, lastWdAt, lastWdRoundAt, whdSeeded = nil, -WD_INT, -WD_ROUND, false
local nextJoinAt, walkTimer, echoTimer, pendingQReply = 0, nil, nil, nil
local pendingJoinTimer, wrapRetryTimer, loginTimer = nil, nil, nil
local sessionOrder, lastBroadcastAt, slotJoinedAt, lastSelfXAt = 0, -Q_QUIET, 0, -999
local lastOwnEchoAt, lastOtherHeardAt, lastGlobalWhisperQAt = 0, 0, -999
local lastLiveWriteAt, lastVoicePruneAt, lastMapPruneAt = 0, 0, 0
local primaryCache, whisperQAt = {}, {}
local notFoundFmt, notFoundPat = nil, nil

local function IsTestMode() return OS.IsTestMode() end
local function Enabled() return hostRef and hostRef.IsEnabled(Bridge.id) end
local function ClearT(t) if t then t.Cancel() end return nil end
local function ChanId(n) return OS.GetChannelIdByName(n) end
local function IsBlocked(w, r) return OS.Block and OS.Block.IsBlocked(w, r) end
local function IsBcast() return OS.Driver and OS.Driver.IsBroadcasting and OS.Driver.IsBroadcasting() end
local function IsLiveLocked() return channelLocked and activeChannelName and ChanId(activeChannelName) > 0 end
local function Drop() stats.dropped = stats.dropped + 1 end
local function SortTsDesc(a, b) return a.ts > b.ts end
local function LeaveOld(oldChan, newLower)
  if oldChan and oldChan:lower() ~= newLower and type(OS.LeaveChan) == "function" then OS.LeaveChan(oldChan) end
end

local function IsChanBlocked()
  if OS.IsRestricted() then return true end
  local inInst, t = OS.PlayerInInstance()
  return inInst and (t == "pvp" or t == "arena") or false
end

local function ServerSeq()
  local t = OS.Epoch()
  if type(GetServerTime) == "function" then
    local ok, st = pcall(GetServerTime)
    if ok and not OS.IsSecret(st) and type(st) == "number" and st > 0 and st == st then t = st end
  end
  return math.max(1, math.floor(t - ORDER_DAY0))
end

function Bridge.ResetReachProofs() lastOwnEchoAt, lastOtherHeardAt = 0, 0 end

local function NextSessionOrder()
  OS.EnsureDB()
  local seq = ServerSeq()
  local cap = seq + 120
  local stored = math.min(cap, math.floor(OS.Num(OS.db and OS.db.stats and OS.db.stats.wuberOrderLast, 0)))
  sessionOrder = math.min(cap, math.max(math.min(cap, sessionOrder), stored, seq - 1) + 1)
  if OS.db and OS.db.stats then OS.db.stats.wuberOrderLast = sessionOrder end
  return sessionOrder
end

local function AcceptOrder(senderKey, rawOrd)
  local ord = OS.OptNum(rawOrd)
  if ord == nil or ord <= 0 then return true end
  ord = math.floor(ord)
  local prev = driverOrder[senderKey]
  if ord > ServerSeq() + 120 or (prev and ord < prev.ord) then return false end
  local now = OS.Now()
  if not prev then
    if driverOrderCount >= 200 then
      local kept = 0
      for k, v in pairs(driverOrder) do
        if (now - v.ts) > 900 then driverOrder[k] = nil else kept = kept + 1 end
      end
      if kept >= 200 then driverOrder, kept = {}, 0 end
      driverOrderCount = kept
    end
    driverOrderCount = driverOrderCount + 1
  end
  driverOrder[senderKey] = { ord = ord, ts = now }
  return true
end

local function IsSkipped(lower)
  local exp = skippedChannels[lower]
  if not exp then return false end
  if OS.Now() > exp then skippedChannels[lower], hardSkipped[lower] = nil, nil; return false end
  return true
end

local function IsValidReqId(id)
  return type(id) == "string" and #id == 6 and id:match("^[A-Za-z][A-Za-z][A-Za-z][A-Za-z][A-Za-z][A-Za-z]$") ~= nil
end

local function CurrentRuleset()
  local rs = OS.Sanitize((OS.db and OS.db.driver and OS.db.driver.ruleset) or "EU-PvE", 16)
  return rs ~= "" and rs or "EU-PvE"
end

local function RulesetCode(ruleset)
  local raw = OS.Str(ruleset, "")
  if raw == "" then raw = (OS.db and OS.db.driver and OS.db.driver.ruleset) or "" end
  raw = OS.Sanitize(raw, 16)
  if raw == "" then return "" end
  local upper = raw:upper()
  return RULESET_CODES[upper] or (#upper == 1 and upper:match("^[A-J]$") and upper) or ""
end
Bridge.RulesetCode = RulesetCode

local function StripChanPrefix(name)
  if name == nil or OS.IsSecret(name) then return "" end
  return OS.Str(name, ""):gsub("^%d+%.%s*", ""):match("^%s*(.-)%s*$") or ""
end

local function PrimaryChannelSet()
  local f = OS.PlayerFaction() == "A" and "A" or "H"
  local cached = primaryCache[f]
  if cached then return cached.list, cached.byLower end
  local list, byLower = {}, {}
  for round = 1, MAX_ROUNDS do
    local suffix = (round == 1) and "" or tostring(round)
    for i = 1, #CHAN_WORDS do
      local nm = "Wuber" .. CHAN_WORDS[i] .. f .. suffix
      local idx = #list + 1
      list[idx], byLower[nm:lower()] = nm, idx
    end
  end
  primaryCache[f] = { list = list, byLower = byLower }
  return list, byLower
end

local function StopTimers(all)
  walkTimer, echoTimer, pendingJoinTimer, wrapRetryTimer = ClearT(walkTimer), ClearT(echoTimer), ClearT(pendingJoinTimer), ClearT(wrapRetryTimer)
  if all then pendingQReply, wdTimer, loginTimer = ClearT(pendingQReply), ClearT(wdTimer), ClearT(loginTimer) end
end

local function ResetWalkState()
  walkIdx, walkInitialized, walkWrapped = 1, false, false
  activeChannelName, activeSlot, lastAttemptedChannel, pingedSlot, pendingVoiceSlot = nil, nil, nil, nil, nil
  pendingJoinChan, pendingLeaveChan = nil, nil
  channelLocked, needsManualJoin, resumedSavedSlot, settledSilent, deferredWalk = false, false, false, false, false
  skippedChannels, hardSkipped, slotVoices, driverOrder, driverOrderCount, slotJoinedAt = {}, {}, {}, {}, 0, 0
  StopTimers(false)
end

local function ResetWalkIfFactionChanged()
  local f = OS.PlayerFaction()
  if walkFaction ~= f then
    walkFaction = f
    ResetWalkState()
    driverLastHeardAt, gossipQueue, offlineBackoff, wdPerDriver, wdQueue, whdSeeded = {}, {}, {}, {}, {}, false
    lastLiveWriteAt, lastVoicePruneAt, lastMapPruneAt = 0, 0, 0
    wdTimer = ClearT(wdTimer)
  end
end

local function WorldKey() return CurrentRuleset() .. "|" .. (OS.PlayerFaction() == "A" and "A" or "H") end

local function FindSlotByName(name)
  local target = OS.Str(name, ""):lower()
  if target == "" then return nil end
  local _, byLower = PrimaryChannelSet()
  return byLower[target]
end

local function LookupKeyCI(tbl, key)
  if type(tbl) ~= "table" or type(key) ~= "string" or key == "" then return nil end
  if tbl[key] ~= nil then return tbl[key] end
  local upper = key:upper()
  if tbl[upper] ~= nil then return tbl[upper] end
  local lower = key:lower()
  for k, v in pairs(tbl) do
    if type(k) == "string" and k:lower() == lower then return v end
  end
  return nil
end

local function ReadWuberHelperFacet()
  local root = _G.WuberHelperData
  if OS.IsSecret(root) or type(root) ~= "table" then return nil, nil end
  local f = OS.PlayerFaction() == "A" and "A" or "H"
  local chans = not OS.IsSecret(root.channels) and type(root.channels) == "table" and root.channels or nil
  local byRule = chans and LookupKeyCI(chans, CurrentRuleset()) or nil
  local byFac = (type(byRule) == "table") and (byRule[f] or byRule[f == "A" and "Alliance" or "Horde"]) or nil
  return root, (type(byFac) == "table") and byFac or nil
end

local function ReadWuberHelperHint(list)
  local root, byFac = ReadWuberHelperFacet()
  if not byFac then return nil, 0 end
  local live = byFac.live
  if OS.IsSecret(live) then return nil, 0 end
  local hintName = nil
  if type(live) == "table" then hintName = live.channel or live.name
  elseif type(live) == "string" then hintName = live
  elseif type(live) == "number" then
    local n = math.floor(OS.Num(live, 0))
    if n >= 1 and n <= WALK_SLOTS then hintName = list[n] end
  end
  local tsRaw = (type(live) == "table" and (live.made or live.ts or live.updatedAt))
    or byFac.made or byFac.ts or byFac.updatedAt or (root and (root.made or root.ts or root.updatedAt))
  local tsNum = tsRaw ~= nil and OS.Num(tsRaw, 0) or 0
  if tsRaw ~= nil and not (tsNum > 0 and (OS.Epoch() - tsNum) <= HINT_MAX_AGE) then return nil, 0 end
  local idx = FindSlotByName(hintName)
  if idx and not IsSkipped(list[idx]:lower()) then return idx, tsNum end
  return nil, 0
end

local function ResolveStartSlot(list)
  if IsLiveLocked() and not IsSkipped(activeChannelName:lower()) then
    local idx = FindSlotByName(activeChannelName)
    if idx then return idx, false end
  end
  local nowE, savedIdx, savedTs, savedFresh = OS.Epoch(), nil, 0, false
  local savedMap = OS.db and OS.db.stats and OS.db.stats.wuberLiveChannel
  if type(savedMap) == "table" then
    local entry = savedMap[WorldKey()]
    local idx = FindSlotByName(type(entry) == "table" and entry.name or (type(entry) == "string" and entry or nil))
    if idx and not IsSkipped(list[idx]:lower()) then
      savedIdx = idx
      savedTs = type(entry) == "table" and OS.Num(entry.ts, 0) or 0
      savedFresh = (savedTs > 0 and (nowE - savedTs) <= HINT_MAX_AGE)
    end
  end
  local whdIdx, whdTs = ReadWuberHelperHint(list)
  if whdIdx and whdTs > savedTs then return whdIdx, false end
  if savedIdx and savedFresh then return savedIdx, true end
  for i = WALK_SLOTS, 1, -1 do
    if not IsSkipped(list[i]:lower()) and ChanId(list[i]) > 0 then return i, false end
  end
  if savedIdx then return savedIdx, false end
  if whdIdx then return whdIdx, false end
  return 1, false
end

local TryJoinCurrent, ArmEchoWatch

local function JoinAndPing(withDisc)
  if IsChanBlocked() then deferredWalk = true; return end
  local cid = TryJoinCurrent()
  if cid > 0 and not channelLocked and pingedSlot ~= activeSlot then
    pingedSlot = activeSlot
    Bridge:Ping()
  elseif withDisc then
    Bridge:WhisperDiscoveryRound(false)
  end
end

local function ArmPendingJoin(chanName, oldChan)
  if oldChan and oldChan:lower() ~= chanName:lower() then pendingLeaveChan = oldChan end
  pendingJoinChan, needsManualJoin = chanName, false
  ClearT(pendingJoinTimer)
  pendingJoinTimer = OS.After(JOIN_GAP, function()
    pendingJoinTimer = nil
    if IsTestMode() or channelLocked or not Enabled() or pendingJoinChan ~= chanName then return end
    if IsChanBlocked() then deferredWalk = true; return end
    if ChanId(chanName) > 0 then return end
    pendingJoinChan, pendingLeaveChan, pendingVoiceSlot = nil, nil, nil
    if activeChannelName == nil then
      needsManualJoin = true
      OS.Emit("NETWORKS_CHANGED")
    elseif not echoTimer and activeSlot then
      ArmEchoWatch(activeChannelName, activeSlot)
    end
  end)
end

local function FindWalkSlot(list)
  while walkIdx <= #list and IsSkipped(list[walkIdx]:lower()) do walkIdx = walkIdx + 1 end
  if walkIdx > #list and not walkWrapped then
    walkWrapped, walkIdx = true, 1
    while walkIdx <= #list and IsSkipped(list[walkIdx]:lower()) do walkIdx = walkIdx + 1 end
  end
  if walkIdx <= #list then return true end
  local anyHard = false
  for i = 1, #list do
    local lw = list[i]:lower()
    if IsSkipped(lw) and hardSkipped[lw] then anyHard = true; break end
  end
  ClearT(wrapRetryTimer)
  if not anyHard then
    skippedChannels, hardSkipped, walkWrapped, walkIdx, settledSilent, needsManualJoin = {}, {}, false, 1, true, false
    wrapRetryTimer = OS.After(SILENCE_SKIP_TTL, function() wrapRetryTimer = nil; settledSilent, walkWrapped = false, false end)
    return true
  end
  needsManualJoin = (activeChannelName == nil)
  OS.Emit("NETWORKS_CHANGED")
  wrapRetryTimer = OS.After(SILENCE_SKIP_TTL, function()
    wrapRetryTimer = nil
    if not IsTestMode() and not channelLocked and Enabled() then walkWrapped, walkIdx = false, 1; JoinAndPing() end
  end)
  return false
end

local function ScheduleNextWalk(keepArmed)
  if keepArmed and walkTimer then return true end
  walkTimer = ClearT(walkTimer)
  if IsTestMode() or not FindWalkSlot(PrimaryChannelSet()) then return false end
  local now = OS.Now()
  local delay = (nextJoinAt > now) and (nextJoinAt - now) or JOIN_GAP
  if nextJoinAt <= now then nextJoinAt = now + delay end
  walkTimer = OS.After(delay, function()
    walkTimer = nil
    if not IsTestMode() and Enabled() and not channelLocked then JoinAndPing() end
  end)
  return true
end

local function AdvanceFromSlot(chanName, slotIdx, shouldLeave, isHard)
  echoTimer, pendingJoinTimer = ClearT(echoTimer), ClearT(pendingJoinTimer)
  pingedSlot, pendingJoinChan, resumedSavedSlot, settledSilent = nil, nil, false, false
  if IsTestMode() then walkTimer = ClearT(walkTimer); return end
  local now = OS.Now()
  local lower, cleared = OS.Str(chanName, ""):lower(), false
  if lower ~= "" then
    skippedChannels[lower] = now + (isHard and SKIP_TTL or SILENCE_SKIP_TTL)
    hardSkipped[lower] = isHard and true or nil
    if activeChannelName and activeChannelName:lower() == lower then
      activeChannelName, activeSlot, channelLocked, cleared = nil, nil, false, true
    end
    if pendingVoiceSlot and slotIdx == pendingVoiceSlot then pendingVoiceSlot = nil end
    if shouldLeave and type(OS.LeaveChan) == "function" then OS.LeaveChan(chanName) end
  end
  if slotIdx and slotIdx >= walkIdx then walkIdx = slotIdx + 1 elseif not slotIdx then walkIdx = walkIdx + 1 end
  nextJoinAt = math.max(nextJoinAt, now + JOIN_GAP)
  local scheduled = ScheduleNextWalk(false)
  if cleared and scheduled then OS.Emit("NETWORKS_CHANGED") end
end

ArmEchoWatch = function(chanName, slotIdx)
  if channelLocked or IsTestMode() or settledSilent then return end
  ClearT(echoTimer)
  echoTimer = OS.After(ECHO_TIMEOUT, function()
    echoTimer = nil
    if IsTestMode() or channelLocked or not Enabled() then return end
    if IsChanBlocked() then deferredWalk = true; return end
    if activeChannelName and activeChannelName:lower() == chanName:lower() then
      if lastOwnEchoAt > 0 and lastOwnEchoAt >= slotJoinedAt and (IsBcast() or resumedSavedSlot) then return end
      AdvanceFromSlot(chanName, slotIdx, true, false)
    end
  end)
end

local function LockLiveChannel(hintChanName)
  ResetWalkIfFactionChanged()
  local list = PrimaryChannelSet()
  local cleanHint = StripChanPrefix(hintChanName)
  local idx = (cleanHint ~= "") and FindSlotByName(cleanHint) or nil
  if cleanHint ~= "" and not idx then return end
  local name = idx and list[idx] or nil
  if not name and activeChannelName and ChanId(activeChannelName) > 0 then
    local aidx = activeSlot or FindSlotByName(activeChannelName)
    if aidx then name, idx = activeChannelName, aidx end
  end
  if not name then
    for i = WALK_SLOTS, 1, -1 do if ChanId(list[i]) > 0 then name, idx = list[i], i; break end end
  end
  if not name or ChanId(name) <= 0 then return end
  if IsLiveLocked() and activeChannelName:lower() ~= name:lower() then return end
  local nowE = OS.Epoch()
  local stateChanged = (not channelLocked) or (not activeChannelName)
    or (activeChannelName:lower() ~= name:lower()) or (activeSlot ~= idx) or needsManualJoin
  if not stateChanged and (nowE - lastLiveWriteAt) < 60 and nowE >= lastLiveWriteAt then return end
  OS.EnsureDB()
  if type(OS.db.stats.wuberLiveChannel) ~= "table" then OS.db.stats.wuberLiveChannel = {} end
  OS.db.stats.wuberLiveChannel[WorldKey()] = { name = name, slot = idx or 1, ts = nowE }
  lastLiveWriteAt = nowE
  if not stateChanged then return end
  activeChannelName, activeSlot, channelLocked, needsManualJoin, pendingVoiceSlot = name, idx, true, false, nil
  resumedSavedSlot, settledSilent = false, false
  if idx then walkIdx = idx end
  skippedChannels[name:lower()], hardSkipped[name:lower()] = nil, nil
  StopTimers(false)
  OS.Emit("NETWORKS_CHANGED")
end

local function JoinSlot(slotIdx, isVoice)
  local name, oldChan = PrimaryChannelSet()[slotIdx], activeChannelName
  lastAttemptedChannel = name
  local cid = ChanId(name)
  if cid <= 0 then
    local now = OS.Now()
    if (nextJoinAt - now) > 0.05 then
      if isVoice and oldChan and oldChan:lower() ~= name:lower() then pendingLeaveChan = oldChan end
      if isVoice or not walkTimer then ScheduleNextWalk(true) end
      return 0, nil
    end
    walkTimer = ClearT(walkTimer)
    nextJoinAt = now + JOIN_GAP
    cid = OS.JoinChan(name)
  end
  if cid > 0 then
    pendingJoinChan, pendingLeaveChan, pendingJoinTimer = nil, nil, ClearT(pendingJoinTimer)
    if activeSlot ~= slotIdx then slotJoinedAt = OS.Now() end
    activeChannelName, activeSlot, needsManualJoin = name, slotIdx, false
    if isVoice then pendingVoiceSlot, resumedSavedSlot = nil, false end
    LeaveOld(oldChan, name:lower())
    ArmEchoWatch(name, slotIdx)
    if isVoice and pingedSlot ~= slotIdx then pingedSlot = slotIdx; Bridge:Ping() end
    OS.Emit("NETWORKS_CHANGED")
    return cid, name
  end
  ArmPendingJoin(name, isVoice and oldChan or nil)
  return 0, nil
end

local function SwitchToSlot(slotIdx)
  if IsTestMode() or not Enabled() or type(slotIdx) ~= "number" or slotIdx < 1 or slotIdx > WALK_SLOTS then return false end
  if IsChanBlocked() then deferredWalk = true; return false end
  ResetWalkIfFactionChanged()
  local targetName = PrimaryChannelSet()[slotIdx]
  if not targetName or IsSkipped(targetName:lower()) or IsLiveLocked() then return false end
  channelLocked, resumedSavedSlot, settledSilent = false, false, false
  walkIdx, walkInitialized, pingedSlot, pendingVoiceSlot = slotIdx, true, nil, slotIdx
  StopTimers(false)
  JoinSlot(slotIdx, true)
  return true
end

local function RecordSlotVoice(driverKey, rawSlot)
  if not driverKey or driverKey == "" then return false end
  local slotNum = OS.OptNum(rawSlot)
  if slotNum == nil then return false end
  slotNum = math.floor(slotNum)
  if slotNum < 1 or slotNum > WALK_SLOTS then return false end

  local now = OS.Now()
  local cur = slotVoices[driverKey]
  if cur then cur.slot, cur.ts = slotNum, now else slotVoices[driverKey] = { slot = slotNum, ts = now } end

  if IsLiveLocked() then
    if (now - lastVoicePruneAt) >= 60 or now < lastVoicePruneAt then
      lastVoicePruneAt = now
      for k, v in pairs(slotVoices) do if (now - v.ts) > SLOT_VOICE_TTL then slotVoices[k] = nil end end
    end
    return false
  end

  local list, counts, latest = PrimaryChannelSet(), {}, {}
  lastVoicePruneAt = now
  for k, v in pairs(slotVoices) do
    if (now - v.ts) > SLOT_VOICE_TTL then
      slotVoices[k] = nil
    elseif not IsSkipped(list[v.slot]:lower()) then
      counts[v.slot] = (counts[v.slot] or 0) + 1
      if not latest[v.slot] or v.ts > latest[v.slot] then latest[v.slot] = v.ts end
    end
  end

  local bestSlot, bestCount, bestTs = nil, 0, -1
  for s, c in pairs(counts) do
    local t = latest[s] or 0
    if c > bestCount or (c == bestCount and t > bestTs) then bestSlot, bestCount, bestTs = s, c, t end
  end
  if not bestSlot or (bestSlot == activeSlot and activeChannelName and ChanId(activeChannelName) > 0) then return false end
  if bestSlot == pendingVoiceSlot and (walkTimer ~= nil or (pendingJoinChan and pendingJoinChan:lower() == list[bestSlot]:lower())) then return false end
  return SwitchToSlot(bestSlot)
end

TryJoinCurrent = function()
  ResetWalkIfFactionChanged()
  if IsTestMode() then return 0, activeChannelName end
  if IsChanBlocked() then deferredWalk = true; return 0, activeChannelName end
  local list = PrimaryChannelSet()
  if not walkInitialized then walkIdx, resumedSavedSlot = ResolveStartSlot(list); walkInitialized = true end
  if not FindWalkSlot(list) then return 0, nil end
  return JoinSlot(walkIdx, pendingVoiceSlot == walkIdx)
end

local function ActiveChannelId()
  ResetWalkIfFactionChanged()
  if IsTestMode() then return 0, activeChannelName end
  if activeChannelName and not IsSkipped(activeChannelName:lower()) then
    local cid = ChanId(activeChannelName)
    if cid > 0 then return cid, activeChannelName end
  end
  local list = PrimaryChannelSet()
  if not walkInitialized then return TryJoinCurrent() end
  for i = WALK_SLOTS, 1, -1 do
    local name = list[i]
    if not IsSkipped(name:lower()) then
      local cid = ChanId(name)
      if cid > 0 then
        activeChannelName, activeSlot, walkIdx, needsManualJoin = name, i, i, false
        channelLocked, slotJoinedAt, resumedSavedSlot = false, OS.Now(), false
        ArmEchoWatch(name, i)
        return cid, name
      end
    end
  end
  return TryJoinCurrent()
end

function Bridge.ResetWalk()
  if IsTestMode() or channelLocked then return end
  for k in pairs(skippedChannels) do if not hardSkipped[k] then skippedChannels[k] = nil end end
  walkWrapped, settledSilent, wrapRetryTimer = false, false, ClearT(wrapRetryTimer)
  if (not activeChannelName or ChanId(activeChannelName) <= 0) and Enabled() then walkIdx = 1; JoinAndPing() end
end

function Bridge.ActiveChannelName()
  ResetWalkIfFactionChanged()
  if activeChannelName and activeChannelName ~= "" then return activeChannelName end
  local list = PrimaryChannelSet()
  if not walkInitialized then
    for i = WALK_SLOTS, 1, -1 do if not IsSkipped(list[i]:lower()) and ChanId(list[i]) > 0 then return list[i] end end
  end
  return lastAttemptedChannel or list[1] or ""
end

function Bridge.NeedsManualJoin() return needsManualJoin and true or false end

function Bridge.ReachFacts()
  local enabled = Enabled() and true or false
  local ch = enabled and Bridge.ActiveChannelName() or (activeChannelName or "")
  local cid = (enabled and ch ~= "") and ChanId(ch) or 0
  return {
    enabled = enabled, channel = ch, joined = cid > 0,
    locked = enabled and channelLocked and true or false,
    needsManualJoin = enabled and needsManualJoin and true or false,
    lastOwnEchoAt = lastOwnEchoAt, lastOtherHeardAt = lastOtherHeardAt,
  }
end

local function IncStat(key) OS.EnsureDB(); OS.db.stats[key] = (OS.db.stats[key] or 0) + 1 end

local function EnsureKnownDriversDB()
  OS.EnsureDB()
  if type(OS.db.stats.wuberKnownDrivers) ~= "table" then OS.db.stats.wuberKnownDrivers = {} end
  return OS.db.stats.wuberKnownDrivers
end

local function PruneKnownDrivers()
  local known, nowE, now = EnsureKnownDriversDB(), OS.Epoch(), OS.Now()
  if (now - lastMapPruneAt) >= 60 or now < lastMapPruneAt then
    lastMapPruneAt = now
    for k, exp in pairs(offlineBackoff) do if now >= exp then offlineBackoff[k] = nil end end
    for k, ts in pairs(wdPerDriver) do if (now - ts) >= WD_DRV_GAP then wdPerDriver[k] = nil end end
    for k, ts in pairs(driverLastHeardAt) do if (now - ts) > 3600 then driverLastHeardAt[k] = nil end end
    for k, v in pairs(driverOrder) do if (now - v.ts) > 900 then driverOrder[k] = nil; driverOrderCount = math.max(0, driverOrderCount - 1) end end
  end
  local entries = {}
  for k, v in pairs(known) do
    if type(v) ~= "table" or OS.Str(v.name, "") == "" or (nowE - OS.Num(v.ts, 0)) > KNOWN_TTL then
      known[k] = nil
    else
      entries[#entries + 1] = { key = k, ts = OS.Num(v.ts, 0) }
    end
  end
  if #entries > KNOWN_CAP then
    table.sort(entries, SortTsDesc)
    for i = KNOWN_CAP + 1, #entries do known[entries[i].key] = nil end
  end
  return known
end

local function RecordKnownDriver(who, rawSender, isWhisper)
  local clean, key = OS.CleanName(rawSender or who), OS.Key(rawSender or who)
  if clean == "" or key == "" or key == OS.Key(OS.PlayerName()) then return end
  driverLastHeardAt[key], gossipQueue[key] = OS.Now(), nil
  if isWhisper then offlineBackoff[key] = nil end
  local known = EnsureKnownDriversDB()
  local existing, nowE, rs, fac = known[key], OS.Epoch(), CurrentRuleset(), OS.PlayerFaction()
  if type(existing) == "table" then
    existing.name, existing.ts, existing.ruleset, existing.faction = clean, nowE, rs, fac
  else
    known[key] = { name = clean, ts = nowE, ruleset = rs, faction = fac }
    PruneKnownDrivers()
  end
end

local function EnqueueGossipTarget(rawName)
  local clean, key = OS.CleanName(rawName), OS.Key(rawName)
  if clean == "" or key == "" or key == OS.Key(OS.PlayerName()) or IsBlocked(clean, "driver") then return false end
  local now = OS.Now()
  if (driverLastHeardAt[key] and (now - driverLastHeardAt[key]) < WD_FRESH)
    or (offlineBackoff[key] and now < offlineBackoff[key]) then return false end
  if gossipQueue[key] then gossipQueue[key].name, gossipQueue[key].ts = clean, now; return true end
  local count, oldestKey, oldestTs = 0, nil, nil
  for k, v in pairs(gossipQueue) do
    count = count + 1
    if oldestTs == nil or v.ts < oldestTs then oldestTs, oldestKey = v.ts, k end
  end
  if count >= GOSSIP_CAP and oldestKey then gossipQueue[oldestKey] = nil end
  gossipQueue[key] = { name = clean, ts = now }
  return true
end

local function CollectHelperDriverNames(tbl)
  if OS.IsSecret(tbl) or type(tbl) ~= "table" then return end
  local f = OS.PlayerFaction() == "A" and "A" or "H"
  local fFull = (f == "A") and "Alliance" or "Horde"
  local byRule = LookupKeyCI(tbl, CurrentRuleset())
  if type(byRule) == "table" then
    local byFac = byRule[f] or byRule[fFull]
    tbl = (type(byFac) == "table") and byFac or byRule
  elseif type(tbl[f]) == "table" or type(tbl[fFull]) == "table" then
    tbl = tbl[f] or tbl[fFull]
  end
  for k, v in pairs(tbl) do
    if not OS.IsSecret(v) then
      if type(v) == "string" then EnqueueGossipTarget(v)
      elseif type(v) == "table" then
        local nm = v.name or v.driver or (type(k) == "string" and k or nil)
        if nm and not OS.IsSecret(nm) then EnqueueGossipTarget(nm) end
      elseif (type(v) == "number" or type(v) == "boolean") and type(k) == "string" then EnqueueGossipTarget(k) end
    end
  end
end

local function SeedFromWuberHelperData()
  if whdSeeded then return end
  whdSeeded = true
  local root, byFac = ReadWuberHelperFacet()
  if byFac and type(byFac.drivers) == "table" then CollectHelperDriverNames(byFac.drivers) end
  if root and type(root.drivers) == "table" then CollectHelperDriverNames(root.drivers) end
end

local function Encode(kind, fields)
  local parts = { kind, tostring(OS.PROTO) }
  for i = 1, #fields do parts[i + 2] = OS.Sanitize(fields[i], 48) end
  local msg = table.concat(parts, "~")
  if #msg > 250 and kind == "D" and parts[25] and parts[25] ~= "" then
    local excess, noteLen = #msg - 250, #parts[25]
    parts[25] = (excess >= noteLen) and "" or OS.TruncUtf8(parts[25], noteLen - excess)
    msg = table.concat(parts, "~")
  end
  if #msg > 250 then msg = OS.TruncUtf8(msg, 250) end
  return msg
end

local function SendChannel(kind, fields)
  if IsTestMode() then return true, "test_mode" end
  if not Enabled() then return false end
  local cid, cname = ActiveChannelId()
  if cid <= 0 then return false end
  local ok, sent = OS.ChannelOutbox.Enqueue(Bridge.prefix, kind, Encode(kind, fields), "CHANNEL", cid, cname)
  if ok then stats.tx = stats.tx + 1 end
  return ok, sent
end

local function SendWhisper(target, kind, fields)
  if IsTestMode() then return true, "test_mode" end
  if not Enabled() then return false, "disabled" end
  local clean = OS.CleanName(target)
  if clean == "" then return false, "target" end
  local ok, err = OS.SendAddonMsg(Bridge.prefix, Encode(kind, fields), "WHISPER", clean)
  if ok then stats.tx = stats.tx + 1 end
  return ok, err
end

local function PruneWdWindow(now)
  local kept = {}
  for i = 1, #wdSentTimes do if (now - wdSentTimes[i]) < 60 then kept[#kept + 1] = wdSentTimes[i] end end
  wdSentTimes = kept
  return #wdSentTimes
end

local function IsDiscTargetEligible(key, name, now, selfKey)
  return key ~= "" and key ~= selfKey and not IsBlocked(name, "driver")
    and not (offlineBackoff[key] and now < offlineBackoff[key])
    and not (driverLastHeardAt[key] and (now - driverLastHeardAt[key]) < WD_FRESH)
    and not (wdPerDriver[key] and (now - wdPerDriver[key]) < WD_DRV_GAP)
end

local function PumpWhisperDiscovery()
  wdTimer = nil
  if IsTestMode() or not Enabled() then wdQueue = {}; return end
  local now = OS.Now()
  if PruneWdWindow(now) >= WD_MAX_MIN then wdQueue = {}; return end
  if (now - lastWdAt) < WD_INT then
    if #wdQueue > 0 then wdTimer = OS.After(WD_INT - (now - lastWdAt), PumpWhisperDiscovery) end
    return
  end
  local selfKey = OS.Key(OS.PlayerName())
  while #wdQueue > 0 do
    local item = table.remove(wdQueue, 1)
    local key = item and item.key or ""
    if item and IsDiscTargetEligible(key, item.name, now, selfKey) then
      if item.isGossip then gossipQueue[key] = nil end
      if SendWhisper(item.name, "Q", { heardPeers and "1" or "", "", "", "", "", "", OS.VERSION }) then
        lastWdAt, wdPerDriver[key] = now, now
        wdSentTimes[#wdSentTimes + 1] = now
        if #wdQueue > 0 and PruneWdWindow(now) < WD_MAX_MIN then wdTimer = OS.After(WD_INT, PumpWhisperDiscovery) end
      end
      return
    end
  end
end

function Bridge:WhisperDiscoveryRound(force)
  if IsTestMode() then wdTimer, wdQueue = ClearT(wdTimer), {}; return 0, "test_mode" end
  if not Enabled() then return 0, "disabled" end
  local now = OS.Now()
  if not force and (now - lastWdRoundAt) < WD_ROUND then return 0, "cooldown" end
  if PruneWdWindow(now) >= WD_MAX_MIN then return 0, "rate_limit" end

  SeedFromWuberHelperData()
  local selfKey, curRs, curFac, queuedKeys = OS.Key(OS.PlayerName()), CurrentRuleset():upper(), OS.PlayerFaction(), {}
  for i = 1, #wdQueue do if wdQueue[i] and wdQueue[i].key then queuedKeys[wdQueue[i].key] = true end end

  local knownList, gossipList = {}, {}
  for k, entry in pairs(PruneKnownDrivers()) do
    local entryRs = OS.Str(entry.ruleset, ""):upper()
    if (entryRs == "" or entryRs == curRs) and OS.Str(entry.faction, "") == curFac
      and not queuedKeys[k] and IsDiscTargetEligible(k, entry.name, now, selfKey) then
      knownList[#knownList + 1] = { name = entry.name, key = k, ts = OS.Num(entry.ts, 0), isGossip = false }
    end
  end
  table.sort(knownList, SortTsDesc)

  for k, entry in pairs(gossipQueue) do
    if not queuedKeys[k] and IsDiscTargetEligible(k, entry.name, now, selfKey) then
      gossipList[#gossipList + 1] = { name = entry.name, key = k, ts = OS.Num(entry.ts, 0), isGossip = true }
    end
  end
  table.sort(gossipList, SortTsDesc)

  local added = 0
  local function AppendList(src)
    for i = 1, #src do
      if not queuedKeys[src[i].key] then
        queuedKeys[src[i].key] = true
        wdQueue[#wdQueue + 1] = src[i]
        added = added + 1
      end
    end
  end
  AppendList(gossipList)
  AppendList(knownList)

  if #wdQueue == 0 then return 0 end
  lastWdRoundAt = now
  if not wdTimer then PumpWhisperDiscovery() end
  return added
end

function Bridge:Init(host) hostRef = host; OS.RegisterPrefix(Bridge.prefix) end

function Bridge:SetEnabled(on)
  if on then
    OS.RegisterPrefix(Bridge.prefix)
    loginTimer = ClearT(loginTimer)
    ResetWalkState()
    nextJoinAt, wasWuberBroadcasting, loginDeferred = 0, false, false
    if not IsTestMode() then JoinAndPing(true) end
  else
    StopTimers(true)
    wdQueue, pendingJoinChan, pendingLeaveChan = {}, nil, nil
    wasWuberBroadcasting, deferredWalk, loginDeferred = false, false, false
  end
end

function Bridge.BuildBeaconFields(shift)
  shift = type(shift) == "table" and shift or {}
  local f = {}
  for i = 1, 35 do f[i] = "" end
  local mapID = math.floor(OS.Num(shift.mapID, 0))
  local rawState = OS.Str(shift.state, "open"):lower()
  local rulesetCode = RulesetCode(shift.ruleset)
  local serverId = (type(OS.ServerId) == "function") and OS.ServerId() or nil

  f[1] = OS.Sanitize(shift.dest or "", 28)
  if mapID > 0 then
    f[2] = tostring(mapID)
    f[3] = tostring(math.floor(OS.Num(shift.x, 0) * 1000 + 0.5))
    f[4] = tostring(math.floor(OS.Num(shift.y, 0) * 1000 + 0.5))
  end
  f[5] = tostring(math.max(0, math.floor(OS.Num(shift.price, 0))))
  f[6] = "summon"
  f[7] = VALID_STATES[rawState] and rawState or "paused"
  f[8] = "1"
  local sn = OS.OptNum(shift.seats)
  if sn ~= nil then f[9] = tostring(math.max(0, math.floor(sn))) end
  f[10] = OS.Str(shift.faction, OS.PlayerFaction())
  f[11] = OS.VERSION
  f[13] = tostring(math.max(0, math.floor(OS.Num(shift.queue, 0))))
  f[14] = (lastOtherHeardAt > 0 and (OS.Now() - lastOtherHeardAt) <= 180) and "1" or ""
  f[15] = OS.Sanitize(shift.realm or OS.PlayerRealm(), 32)
  f[16] = "1"
  f[23] = OS.Sanitize(shift.note or "", 48)
  f[25] = ""
  f[26] = tostring(NextSessionOrder())
  f[27] = (channelLocked and activeSlot) and tostring(activeSlot) or ""
  f[29] = rulesetCode
  f[32] = (rulesetCode ~= "" and type(serverId) == "number") and (rulesetCode .. tostring(serverId)) or ""
  f[34] = ""
  return f
end

function Bridge:BroadcastShift(shift)
  if type(shift) ~= "table" then return false, "invalid" end
  if math.floor(OS.Num(shift.price, 0)) < WUBER_MIN_PRICE then
    if wasWuberBroadcasting then
      wasWuberBroadcasting = false
      SendChannel("X", { shift.dest or "", tostring(NextSessionOrder()) })
    end
    return false, "price_below_wuber_min"
  end
  local ok, sent = SendChannel("D", Bridge.BuildBeaconFields(shift))
  if ok then
    wasWuberBroadcasting = true
    if sent == "test_mode" or (type(sent) == "number" and sent > 0) then lastBroadcastAt = OS.Now() end
  end
  return ok, sent
end

function Bridge:CloseShift(shift)
  pendingQReply, lastQueuePos, wasWuberBroadcasting = ClearT(pendingQReply), {}, false
  return SendChannel("X", { shift and shift.dest or "", tostring(NextSessionOrder()) })
end

function Bridge:Ping()
  if IsTestMode() then return true, "test_mode" end
  local ok, err = SendChannel("Q", { heardPeers and "1" or "", "", "", "", "", "", OS.VERSION })
  local noDrivers = (not hostRef) or (hostRef.GetSightingCount(Bridge.id) == 0)
  local queued = (not channelLocked or not ok or noDrivers) and self:WhisperDiscoveryRound(false) or 0
  if ok or (type(queued) == "number" and queued > 0) then return true, err end
  return false, err
end

function Bridge:BroadcastBounty(place, copper, minsLeft)
  if IsTestMode() then return true, "test_mode" end
  if not Enabled() then return false, "disabled" end
  local cleanPlace = OS.Sanitize(place, 32)
  if cleanPlace == "" then return false, "place" end
  local cp = math.max(0, math.floor(OS.Num(copper, 0)))
  local fac = OS.PlayerFaction() == "A" and "A" or "H"
  local mins = math.max(1, math.min(60, math.floor(OS.Num(minsLeft, cp == 0 and 1 or 30))))
  local fields = { cleanPlace, tostring(cp), fac, tostring(mins) }
  local okChan, errChan = SendChannel("W", fields)

  local now, selfKey, curRs, cands = OS.Now(), OS.Key(OS.PlayerName()), CurrentRuleset():upper(), {}
  for k, entry in pairs(PruneKnownDrivers()) do
    local entryRs = OS.Str(entry.ruleset, ""):upper()
    if (entryRs == "" or entryRs == curRs) and OS.Str(entry.faction, "") == fac and k ~= selfKey
      and not IsBlocked(entry.name, "driver") and not (offlineBackoff[k] and now < offlineBackoff[k]) then
      cands[#cands + 1] = { name = entry.name, recent = driverLastHeardAt[k] or 0, ts = OS.Num(entry.ts, 0) }
    end
  end
  table.sort(cands, function(a, b)
    if (a.recent > 0) ~= (b.recent > 0) then return a.recent > 0 end
    if a.recent ~= b.recent then return a.recent > b.recent end
    return a.ts > b.ts
  end)

  local whisperSent = 0
  for i = 1, math.min(BOUNTY_W_MAX, #cands) do
    if SendWhisper(cands[i].name, "W", fields) then whisperSent = whisperSent + 1 end
  end
  if okChan or whisperSent > 0 then return true, whisperSent end
  return false, errChan or "no_channel"
end

function Bridge:SendRequest(target, req) return SendWhisper(target, "R", { req.id, req.dest or "", req.price or 0, "0", "0", OS.VERSION }) end
function Bridge:SendAccept(target, reqId, price, eta) return SendWhisper(target, "A", { reqId, price or 0, eta or 0 }) end
function Bridge:SendDecline(target, reqId, reason)
  if reqId then lastQueuePos[OS.Str(reqId, "")] = nil end
  return SendWhisper(target, "N", { reqId, reason or "busy" })
end
function Bridge:SendCancel(target, reqId)
  if reqId then lastQueuePos[OS.Str(reqId, "")] = nil end
  return SendWhisper(target, "C", { reqId })
end
function Bridge:SendQueuePos(target, reqId, pos, eta)
  local id, p = OS.Str(reqId, ""), math.floor(OS.Num(pos, 0))
  if id ~= "" and lastQueuePos[id] == p then return true end
  local ok, err = SendWhisper(target, "P", { reqId, p, math.floor(OS.Num(eta, 0)) })
  if ok and id ~= "" then lastQueuePos[id] = p end
  return ok, err
end
function Bridge:SendStage(target, reqId, stage, payee, crew)
  local st = OS.Str(stage, "invited"):lower()
  if st == "done" and reqId then lastQueuePos[OS.Str(reqId, "")] = nil end
  if st == "portal" then st = "waiting" end
  local fields = { reqId, st }
  if payee or (type(crew) == "table" and #crew > 0) then
    fields[3] = OS.Sanitize(payee or "", 32)
    if type(crew) == "table" then
      for i = 1, math.min(6, #crew) do fields[3 + i] = OS.Sanitize(crew[i], 32) end
    end
  end
  return SendWhisper(target, "S", fields)
end
function Bridge:SendLanded(target, reqId) return SendWhisper(target, "L", { reqId }) end
function Bridge:SendSummonAccepted(target, reqId) return SendWhisper(target, "Y", { reqId }) end

function Bridge:Stats()
  return {
    rx = stats.rx, tx = stats.tx, dropped = stats.dropped,
    seen = hostRef and hostRef.GetSightingCount(Bridge.id) or 0,
    channel = Bridge.ActiveChannelName(),
  }
end

function Bridge.HandleMessage(message, dist, sender, chanName)
  if not Enabled() then return end
  local msg = OS.Str(message, "")
  if msg == "" then return end
  local parts = OS.Split(msg, "~")
  local kind, proto = parts[1], OS.Num(parts[2], 0)
  if not kind or proto ~= OS.PROTO then Drop(); return end
  if kind == "VG" then Drop(); IncStat("ignoredVigProofs"); return end
  local rawSender = OS.FullName(sender)
  local who, ch = OS.CleanName(rawSender), OS.Str(dist, ""):upper()
  if who == "" then Drop(); return end

  local f = {}
  for i = 3, #parts do f[i - 2] = parts[i] end

  local isBroadcast = (kind == "D" or kind == "X" or kind == "Q" or kind == "W")
  if (isBroadcast and ch ~= "CHANNEL" and ch ~= "WHISPER") or (not isBroadcast and ch ~= "WHISPER") then Drop(); return end
  local isSelf = (OS.Key(who) == OS.Key(OS.PlayerName()))
  local cleanChan = StripChanPrefix(chanName)
  local isWuberNet = (cleanChan:lower() == "wubernet")
  if ch == "CHANNEL" and cleanChan ~= "" and not isWuberNet and not FindSlotByName(cleanChan) then Drop(); return end
  local isActiveChan = (cleanChan == "") or (activeChannelName and cleanChan:lower() == activeChannelName:lower())
  if ch == "CHANNEL" and (kind == "D" or kind == "Q") then
    if isSelf then
      if not isWuberNet and isActiveChan then lastOwnEchoAt = OS.Now() end
    else
      if not isWuberNet and isActiveChan then lastOtherHeardAt = OS.Now() end
      heardPeers = true
    end
  elseif not isSelf then
    heardPeers = true
  end
  local senderKey = OS.Key(rawSender)
  if ch == "WHISPER" and not isSelf and senderKey ~= "" then offlineBackoff[senderKey] = nil end

  if kind == "D" then
    if f[25] and f[25] ~= "" and f[25] ~= "0" then IncStat("ignoredVigFlags") end
    if f[34] and f[34] ~= "" and f[34] ~= "0" then IncStat("ignoredVigProofs") end
    local myCode, rxCode = RulesetCode(), OS.Str(f[29], ""):upper()
    if myCode ~= "" and rxCode ~= "" and rxCode:match("^[A-J]$") and rxCode ~= myCode then
      local mySid = (type(OS.ServerId) == "function") and OS.ServerId() or nil
      if not (type(mySid) == "number" and OS.Str(f[32], ""):upper() == (rxCode .. tostring(mySid))) then Drop(); return end
    end
    if not AcceptOrder(senderKey, f[26]) then Drop(); return end
    stats.rx = stats.rx + 1

    local dest = OS.Sanitize(f[1] or "", 28)
    local rawState = OS.Str(f[7], ""):lower()
    local state = VALID_STATES[rawState] and rawState or "paused"
    local seats, sn = nil, (f[9] ~= nil and f[9] ~= "") and OS.OptNum(f[9]) or nil
    if sn ~= nil then seats = math.max(0, math.floor(sn)) end
    local mapID = (f[2] and f[2] ~= "") and math.floor(OS.Num(f[2], 0)) or 0
    local x = (mapID > 0 and f[3] and f[3] ~= "") and (OS.Num(f[3], 0) / 1000) or 0
    local y = (mapID > 0 and f[4] and f[4] ~= "") and (OS.Num(f[4], 0) / 1000) or 0

    local accepted = hostRef.ReportDriver(Bridge.id, {
      name = who, rawName = rawSender, dest = dest, mapID = mapID, x = x, y = y,
      price = OS.Num(f[5], 0), state = state, seats = seats, faction = f[10] or "",
      queue = OS.Num(f[13], 0), note = f[23] or "", readOnly = false,
    })
    if accepted and dest ~= "" and state ~= "offline" and not isSelf
      and OS.Str(f[10], ""):upper():sub(1, 1) == OS.PlayerFaction() and not IsBlocked(rawSender, "driver") then
      RecordKnownDriver(who, rawSender, ch == "WHISPER")
      local switched = (f[27] and f[27] ~= "") and RecordSlotVoice(senderKey, f[27]) or false
      if ch == "CHANNEL" and not isWuberNet and not switched then LockLiveChannel(cleanChan) end
    end
  elseif kind == "X" then
    if not AcceptOrder(senderKey, f[2]) then Drop(); return end
    stats.rx = stats.rx + 1
    if isSelf and not IsTestMode() and IsBcast() then
      local now = OS.Now()
      if (now - lastSelfXAt) >= 30 then lastSelfXAt = now; Bridge:BroadcastShift(OS.Driver.GetShift()) end
      return
    end
    hostRef.RemoveDriver(Bridge.id, who)
  elseif kind == "Q" then
    stats.rx = stats.rx + 1
    if ch == "CHANNEL" and not isSelf and not isWuberNet and not IsBlocked(rawSender, "driver") then LockLiveChannel(cleanChan) end
    if f[3] and f[3] ~= "" and f[3] ~= "0" then IncStat("ignoredVigFlags") end
    if not IsTestMode() and IsBcast() then
      if ch == "WHISPER" then
        if not isSelf and OS.Driver.NoteRiderAsk then OS.Driver.NoteRiderAsk() end
        local sh = OS.Driver.GetShift()
        if not isSelf and math.floor(OS.Num(sh.price, 0)) >= WUBER_MIN_PRICE and not IsBlocked(rawSender, "rider") then
          local wk, nowT = OS.Key(who), OS.Now()
          for k, ts in pairs(whisperQAt) do if (nowT - ts) >= 60 then whisperQAt[k] = nil end end
          if wk ~= "" and (nowT - (whisperQAt[wk] or -999)) >= 10 and (nowT - lastGlobalWhisperQAt) >= 2 then
            if SendWhisper(rawSender, "D", Bridge.BuildBeaconFields(sh)) then whisperQAt[wk], lastGlobalWhisperQAt = nowT, nowT end
          end
        end
      elseif not isSelf and (OS.Now() - lastBroadcastAt) >= Q_QUIET and not pendingQReply then
        pendingQReply = OS.After(0.5 + math.random() * 2.5, function()
          pendingQReply = nil
          if not IsTestMode() and Enabled() and IsBcast() and (OS.Now() - lastBroadcastAt) >= Q_QUIET then
            Bridge:BroadcastShift(OS.Driver.GetShift())
          end
        end)
      end
    end
  elseif kind == "K" and ch == "WHISPER" then
    stats.rx = stats.rx + 1
    if isSelf or IsBlocked(rawSender, "driver") then return end
    local enqueued = 0
    for i = 1, math.min(GOSSIP_FIELDS, #f) do
      local raw = OS.Str(f[i], ""):match("^%s*(.-)%s*$") or ""
      if raw ~= "" then
        local nm, ageStr = raw:match("^(.-):(%-?%d+%.?%d*)$")
        local valid = true
        if nm then
          local ageMins = OS.Num(ageStr, GOSSIP_AGE)
          if ageMins < 0 or ageMins >= GOSSIP_AGE then valid = false else raw = nm end
        elseif raw:find(":", 1, true) then valid = false end
        if valid and EnqueueGossipTarget(raw) then enqueued = enqueued + 1 end
      end
    end
    if enqueued > 0 then Bridge:WhisperDiscoveryRound(false) end
  elseif kind == "W" then
    local place, rawCopper, fac = OS.Sanitize(f[1] or "", 32), OS.OptNum(f[2]), OS.Str(f[3], ""):upper():sub(1, 1)
    if place == "" or rawCopper == nil or rawCopper < 0 or rawCopper > BOUNTY_MAX_COPPER
      or (fac ~= "H" and fac ~= "A") or fac ~= OS.PlayerFaction() then Drop(); return end
    stats.rx = stats.rx + 1
  elseif ch == "WHISPER" then
    local reqId = f[1]
    if not IsValidReqId(reqId) then Drop(); return end
    local okKind = true
    if kind == "R" then
      hostRef.OnIncomingRequest(Bridge.id, { id = reqId, rider = who, rawRider = rawSender, dest = f[2] or "", price = OS.Num(f[3], 0), version = f[6] or "" })
    elseif kind == "A" then
      hostRef.OnRideEvent(Bridge.id, { kind = "A", id = reqId, from = who, price = OS.Num(f[2], 0), eta = OS.Num(f[3], 0) })
    elseif kind == "N" then
      local rsn = OS.Sanitize(f[2] or "busy", 32)
      hostRef.OnRideEvent(Bridge.id, { kind = "N", id = reqId, from = who, reason = rsn ~= "" and rsn or "busy" })
    elseif kind == "C" then
      lastQueuePos[reqId] = nil
      hostRef.OnRideEvent(Bridge.id, { kind = "C", id = reqId, from = who })
    elseif kind == "P" then
      hostRef.OnRideEvent(Bridge.id, { kind = "P", id = reqId, from = who, pos = OS.Num(f[2], 0), eta = OS.Num(f[3], 0) })
    elseif kind == "S" then
      local stage = OS.Str(f[2], ""):lower()
      if stage == "waiting" then stage = "portal" end
      local payee = (f[3] and OS.CleanName(f[3]) ~= "") and OS.CleanName(f[3]) or nil
      local crew = {}
      for i = 4, 9 do
        if f[i] and f[i] ~= "" then local cn = OS.CleanName(f[i]); if cn ~= "" then crew[#crew + 1] = cn end end
      end
      hostRef.OnRideEvent(Bridge.id, { kind = "S", id = reqId, from = who, stage = stage, payee = payee, crew = #crew > 0 and crew or nil })
    elseif kind == "L" or kind == "Y" then
      hostRef.OnRideEvent(Bridge.id, { kind = kind, id = reqId, from = who })
    elseif kind == "T" then
      return
    else
      okKind = false; Drop()
    end
    if okKind then stats.rx = stats.rx + 1 end
  end
end

local function IsLoginChanReady()
  if type(GetChannelName) ~= "function" then return true end
  local ok, id = pcall(GetChannelName, 1)
  if ok and not OS.IsSecret(id) and type(id) == "number" and id > 0 then return true end
  local list = PrimaryChannelSet()
  for i = 1, #list do if ChanId(list[i]) > 0 then return true end end
  return false
end

local function StartLoginJoin()
  loginTimer, loginDeferred = ClearT(loginTimer), false
  if not IsTestMode() and Enabled() then JoinAndPing(true) end
end

local function ResumeDeferredWalk()
  if IsTestMode() or not Enabled() or IsChanBlocked() then return end
  if loginDeferred and IsLoginChanReady() then StartLoginJoin(); return end
  if not deferredWalk then return end
  deferredWalk = false
  if channelLocked then return end
  if activeChannelName and ChanId(activeChannelName) > 0 then
    if not echoTimer then ArmEchoWatch(activeChannelName, activeSlot) end
  else
    JoinAndPing()
  end
end

local function HandleChannelNotice(_, noticeType, _, _, channelString, _, _, _, _, channelBaseName)
  if IsTestMode() or not Enabled() then return end
  local notice = OS.Str(noticeType, ""):upper()
  if not REFUSALS[notice] and notice ~= "YOU_LEFT" and notice ~= "YOU_JOINED" and notice ~= "YOU_CHANGED" then return end

  local cname = OS.Str(channelBaseName, "")
  if cname == "" then cname = OS.Str(channelString, ""):gsub("^%d+%.%s*", "") end
  cname = cname:match("^%s*(.-)%s*$") or ""

  ResetWalkIfFactionChanged()
  local list = PrimaryChannelSet()
  local matchIdx = (cname ~= "") and FindSlotByName(cname) or nil
  if not matchIdx then
    if loginDeferred and notice == "YOU_JOINED" and IsLoginChanReady() then StartLoginJoin() end
    return
  end
  if loginDeferred and notice == "YOU_JOINED" then loginTimer, loginDeferred = ClearT(loginTimer), false end
  local lower = list[matchIdx]:lower()

  if notice == "YOU_JOINED" or notice == "YOU_CHANGED" then
    if IsLiveLocked() and activeSlot ~= matchIdx then return end
    local prevChan = pendingLeaveChan or activeChannelName
    pendingJoinChan, pendingLeaveChan, pendingJoinTimer = nil, nil, ClearT(pendingJoinTimer)
    if activeSlot ~= matchIdx then slotJoinedAt, resumedSavedSlot = OS.Now(), false end
    activeChannelName, activeSlot, walkIdx, walkInitialized, needsManualJoin = list[matchIdx], matchIdx, matchIdx, true, false
    skippedChannels[lower], hardSkipped[lower], walkTimer = nil, nil, ClearT(walkTimer)
    if pendingVoiceSlot == matchIdx then pendingVoiceSlot = nil end
    if notice == "YOU_JOINED" then LeaveOld(prevChan, lower) end
    if not channelLocked then
      ArmEchoWatch(activeChannelName, matchIdx)
      if pingedSlot ~= matchIdx then pingedSlot = matchIdx; Bridge:Ping() end
    end
    if notice == "YOU_JOINED" and IsBcast() then Bridge:BroadcastShift(OS.Driver.GetShift()) end
    OS.Emit("NETWORKS_CHANGED")
    return
  end

  if notice == "YOU_LEFT" and ((activeSlot ~= nil and matchIdx ~= activeSlot) or (activeSlot == nil and IsSkipped(lower))) then return end
  if (notice == "CHANNEL_PASSWORD_REQUEST" or notice == "WRONG_PASSWORD") and not OS.InCombat() and type(StaticPopup_Hide) == "function" then
    pcall(StaticPopup_Hide, "CHANNEL_PASSWORD")
  end
  if pendingJoinChan and pendingJoinChan:lower() == lower then pendingJoinChan, pendingJoinTimer = nil, ClearT(pendingJoinTimer) end
  AdvanceFromSlot(list[matchIdx], matchIdx, notice ~= "YOU_LEFT", true)
end

local function ParsePlayerNotFound(msg)
  local s = OS.Str(msg, "")
  if s == "" then return nil end
  local fmt = (not OS.IsSecret(_G.ERR_CHAT_PLAYER_NOT_FOUND_S) and type(_G.ERR_CHAT_PLAYER_NOT_FOUND_S) == "string") and _G.ERR_CHAT_PLAYER_NOT_FOUND_S or nil
  if fmt and fmt:find("%s", 1, true) then
    if fmt ~= notFoundFmt then
      notFoundFmt = fmt
      notFoundPat = "^" .. fmt:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%%%s", "(.-)") .. "$"
    end
    local name = s:match(notFoundPat)
    if name and name ~= "" then return name end
  end
  local q = s:match("No player named '([^']+)'") or s:match("No player named ([^%s%.']+)")
  return (q and q ~= "") and q or nil
end

local function HandleSystemMessage(_, msg)
  if not hostRef or OS.IsSecret(msg) or IsTestMode() then return end
  local wuberOn, nativeOn = Enabled(), hostRef.IsEnabled("native")
  if not (wuberOn or nativeOn) then return end
  local missing = ParsePlayerNotFound(msg)
  if not missing then return end
  local key = OS.Key(missing)
  if key == "" then return end
  if wuberOn then
    offlineBackoff[key], gossipQueue[key] = OS.Now() + WD_OFFLINE, nil
    for i = #wdQueue, 1, -1 do if wdQueue[i] and wdQueue[i].key == key then table.remove(wdQueue, i) end end
    hostRef.RemoveDriver("wuber", missing)
  end
  hostRef.RemoveDriver("native", missing)
  OS.Emit("DRIVER_UNREACHABLE", missing)
end

OS.RegisterEvent("CHAT_MSG_ADDON", function(_, prefix, message, dist, sender, _, _, _, chanName)
  if OS.Str(prefix, "") == Bridge.prefix then Bridge.HandleMessage(message, dist, sender, chanName) end
end)
OS.RegisterEvent("CHAT_MSG_CHANNEL_NOTICE", HandleChannelNotice)
OS.RegisterEvent("CHAT_MSG_SYSTEM", HandleSystemMessage)
OS.RegisterEvent("PLAYER_REGEN_ENABLED", ResumeDeferredWalk)
OS.RegisterEvent("ZONE_CHANGED_NEW_AREA", ResumeDeferredWalk)

OS.RegisterEvent("PLAYER_LOGIN", function()
  if IsTestMode() or not (OS.AdapterHost and OS.AdapterHost.IsEnabled(Bridge.id)) then return end
  if IsLoginChanReady() then StartLoginJoin()
  else loginDeferred = true; ClearT(loginTimer); loginTimer = OS.After(8, StartLoginJoin) end
end)

OS.AdapterHost.Register(Bridge)
