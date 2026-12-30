-- OpenSummon: Adapters/WuberBridge.lua
-- Clean-room WUBER v1 wire bridge (drops priority flags & signed proofs: f[25], f[34], Q f[3], VG).

local _, OS = ...
local Bridge = {
  id = "wuber",
  label = "Wuber Bridge (WUBER)",
  prefix = "WUBER",
  enabledDefault = true,
  readOnly = false,
  stats = { rx = 0, tx = 0, dropped = 0, ignoredFlags = 0, ignoredProofs = 0 },
}

local hostRef = nil
local CHAN_WORDS = { "Ride", "Lift", "Road", "Trip", "Fare", "Route", "Wheel", "Lane", "Mile", "Path", "Hop", "Way" }
local MAX_ROUNDS, JOIN_GAP, ECHO_TIMEOUT, Q_QUIET, WUBER_MIN_PRICE, HINT_MAX_AGE = 4, 4, 10, 15, 5000, 86400
local WALK_SLOTS = MAX_ROUNDS * #CHAN_WORDS
local SLOT_VOICE_TTL, BOUNTY_MAX_COPPER = 600, 500000
local KNOWN_DRIVERS_CAP, KNOWN_DRIVERS_TTL = 40, 14 * 86400
local GOSSIP_QUEUE_CAP, GOSSIP_MAX_FIELDS, GOSSIP_MAX_AGE_MINS = 40, 8, 10
local WHISPER_DISC_INTERVAL, WHISPER_DISC_MAX_PER_MIN = 1, 12
local WHISPER_DISC_DRIVER_GAP, WHISPER_DISC_HEARD_FRESH = 45, 90
local WHISPER_DISC_OFFLINE_BACKOFF, WHISPER_DISC_ROUND_GAP = 300, 15
local BOUNTY_WHISPER_MAX = 6

local RULESET_CODES = {
  ["EU-PVE"] = "A", ["EU-PVP"] = "B", ["EU-RP"] = "C", ["EU-RP-PVP"] = "D", ["EU-RPPVP"] = "D", ["EU-HC"] = "E",
  ["US-PVE"] = "F", ["US-PVP"] = "G", ["US-RP"] = "H", ["US-RP-PVP"] = "I", ["US-RPPVP"] = "I", ["US-HC"] = "J",
}

local VALID_STATES = { open = true, busy = true, paused = true, offline = true }
local ORDER_DAY0, SKIP_TTL = 1793491200, 1800

local walkIdx, walkFaction, walkInitialized, walkWrapped = 1, nil, false, false
local activeChannelName, activeSlot, lastAttemptedChannel, pingedSlot, pendingVoiceSlot = nil, nil, nil, nil, nil
local channelLocked, needsManualJoin, heardPeers = false, false, false
local skippedChannels, lastQueuePos, slotVoices = {}, {}, {}
local driverLastHeardAt, gossipQueue, offlineBackoff = {}, {}, {}
local whisperDiscPerDriver, whisperDiscSentTimes, whisperDiscQueue = {}, {}, {}
local whisperDiscTimer, lastWhisperDiscAt, lastWhisperRoundAt, whdSeeded = nil, -WHISPER_DISC_INTERVAL, -WHISPER_DISC_ROUND_GAP, false
local nextJoinAt, walkTimer, echoTimer, pendingQReply = 0, nil, nil, nil
local sessionOrder, lastBroadcastAt = 0, -Q_QUIET
local lastOwnEchoAt, lastOtherHeardAt, lastGlobalWhisperQAt = 0, 0, -999
local lastLiveWriteAt, lastVoicePruneAt, lastMapPruneAt = 0, 0, 0
local primaryCache = {}
local notFoundFmt, notFoundPat = nil, nil
local whisperQAt = {} -- [lowerKey] = lastReplyAt (10s quiet)

local function IsTestMode()
  return type(OS.IsTestMode) == "function" and OS.IsTestMode() == true
end

function Bridge.ResetReachProofs()
  lastOwnEchoAt, lastOtherHeardAt = 0, 0
end

local function NextSessionOrder()
  OS.EnsureDB()
  local stored = math.floor(OS.Num(OS.db and OS.db.stats and OS.db.stats.wuberOrderLast, 0))
  local epochSeq = math.max(1, math.floor(OS.Epoch() - ORDER_DAY0))
  sessionOrder = math.max(sessionOrder, stored, epochSeq - 1) + 1
  if OS.db and OS.db.stats then OS.db.stats.wuberOrderLast = sessionOrder end
  return sessionOrder
end

local function IsSkipped(lower)
  local ts = skippedChannels[lower]
  if not ts then return false end
  if type(ts) == "number" and (OS.Now() - ts) >= SKIP_TTL then
    skippedChannels[lower] = nil
    return false
  end
  return true
end

local function IsValidReqId(id)
  return type(id) == "string" and #id == 6
    and id:match("^[A-Za-z][A-Za-z][A-Za-z][A-Za-z][A-Za-z][A-Za-z]$") ~= nil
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
  if RULESET_CODES[upper] then return RULESET_CODES[upper] end
  if #upper == 1 and upper:match("^[A-J]$") then return upper end
  return ""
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
      list[idx] = nm
      byLower[nm:lower()] = idx
    end
  end
  cached = { list = list, byLower = byLower }
  primaryCache[f] = cached
  return list, byLower
end

local function PrimaryChannels(roundOnly)
  if type(roundOnly) == "number" then
    local f = OS.PlayerFaction() == "A" and "A" or "H"
    local r = math.max(1, math.min(MAX_ROUNDS, math.floor(roundOnly)))
    local suffix = (r == 1) and "" or tostring(r)
    local list = {}
    for i = 1, #CHAN_WORDS do list[#list + 1] = "Wuber" .. CHAN_WORDS[i] .. f .. suffix end
    return list
  end
  local list = PrimaryChannelSet()
  return list
end

local function CancelWalkTimer() if walkTimer then walkTimer.Cancel(); walkTimer = nil end end
local function CancelEchoTimer() if echoTimer then echoTimer.Cancel(); echoTimer = nil end end
local function CancelPendingQReply() if pendingQReply then pendingQReply.Cancel(); pendingQReply = nil end end
local function CancelWhisperDiscTimer() if whisperDiscTimer then whisperDiscTimer.Cancel(); whisperDiscTimer = nil end end

local function ResetWalkIfFactionChanged()
  local f = OS.PlayerFaction()
  if walkFaction ~= f then
    walkFaction, walkIdx, walkInitialized, walkWrapped = f, 1, false, false
    activeChannelName, activeSlot, lastAttemptedChannel, pingedSlot, pendingVoiceSlot = nil, nil, nil, nil, nil
    channelLocked, needsManualJoin, skippedChannels, slotVoices = false, false, {}, {}
    driverLastHeardAt, gossipQueue, offlineBackoff, whisperDiscPerDriver, whisperDiscQueue, whdSeeded = {}, {}, {}, {}, {}, false
    lastLiveWriteAt, lastVoicePruneAt, lastMapPruneAt = 0, 0, 0
    CancelWalkTimer()
    CancelEchoTimer()
    CancelWhisperDiscTimer()
  end
end

local function WorldKey()
  return CurrentRuleset() .. "|" .. (OS.PlayerFaction() == "A" and "A" or "H")
end

local function FindSlotByName(list, name)
  local target = OS.Str(name, ""):lower()
  if target == "" then return nil end
  local cachedList, byLower = PrimaryChannelSet()
  if list == cachedList then return byLower[target] end
  for i = 1, #list do
    if list[i]:lower() == target then return i end
  end
  return nil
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
  local rs = CurrentRuleset()
  local f = OS.PlayerFaction() == "A" and "A" or "H"
  local fFull = (f == "A") and "Alliance" or "Horde"
  local chans = not OS.IsSecret(root.channels) and type(root.channels) == "table" and root.channels or nil
  local byRule = chans and LookupKeyCI(chans, rs) or nil
  local byFac = (type(byRule) == "table") and (byRule[f] or byRule[fFull]) or nil
  return root, (type(byFac) == "table") and byFac or nil
end

local function ReadWuberHelperHint(list)
  local root, byFac = ReadWuberHelperFacet()
  if not byFac then return nil, 0 end
  local live = byFac.live
  if OS.IsSecret(live) then return nil, 0 end
  local hintName = nil
  if type(live) == "table" then
    hintName = live.channel or live.name
  elseif type(live) == "string" then
    hintName = live
  elseif type(live) == "number" then
    local n = math.floor(OS.Num(live, 0))
    if n >= 1 and n <= WALK_SLOTS then hintName = list[n] end
  end
  local tsRaw = (type(live) == "table" and (live.made or live.ts or live.updatedAt))
    or byFac.made or byFac.ts or byFac.updatedAt
    or (root and (root.made or root.ts or root.updatedAt))
  local tsNum = tsRaw ~= nil and OS.Num(tsRaw, 0) or 0
  local fresh = (tsRaw == nil) or (tsNum > 0 and (OS.Epoch() - tsNum) <= HINT_MAX_AGE)
  if not fresh then return nil, 0 end
  local idx = FindSlotByName(list, hintName)
  if idx and idx <= WALK_SLOTS and not IsSkipped(list[idx]:lower()) then
    return idx, tsNum
  end
  return nil, 0
end

local function ResolveStartSlot(list)
  -- (a) Locked active walk channel stays authoritative while joined.
  if channelLocked and activeChannelName and not IsSkipped(activeChannelName:lower())
    and OS.GetChannelIdByName(activeChannelName) > 0 then
    local idx = FindSlotByName(list, activeChannelName)
    if idx then return idx end
  end
  -- (b) Compare saved live channel vs read-only WuberHelperData freshness (prefer fresher).
  local nowE = OS.Epoch()
  local savedIdx, savedTs, savedFresh = nil, 0, false
  local savedMap = OS.db and OS.db.stats and OS.db.stats.wuberLiveChannel
  if type(savedMap) == "table" then
    local entry = savedMap[WorldKey()]
    local savedName = type(entry) == "table" and entry.name or (type(entry) == "string" and entry or nil)
    local idx = FindSlotByName(list, savedName)
    if idx and idx <= WALK_SLOTS and not IsSkipped(list[idx]:lower()) then
      savedIdx = idx
      savedTs = type(entry) == "table" and OS.Num(entry.ts, 0) or 0
      savedFresh = (savedTs > 0 and (nowE - savedTs) <= HINT_MAX_AGE)
    end
  end
  local whdIdx, whdTs = ReadWuberHelperHint(list)
  if whdIdx and whdTs > savedTs then
    return whdIdx
  end
  if savedIdx and savedFresh then
    return savedIdx
  end
  -- (c) Already-joined walk channel (highest-index joined slot).
  for i = WALK_SLOTS, 1, -1 do
    local nm = list[i]
    if not IsSkipped(nm:lower()) and OS.GetChannelIdByName(nm) > 0 then return i end
  end
  -- (d) Stale saved channel or undated WuberHelperData hint.
  if savedIdx then return savedIdx end
  if whdIdx then return whdIdx end
  -- (e) Default slot 1.
  return 1
end

local TryJoinCurrent

local function ScheduleNextWalk()
  CancelWalkTimer()
  if IsTestMode() then return false end
  local list = PrimaryChannels()
  if walkIdx > #list then
    if not walkWrapped then
      walkWrapped, walkIdx = true, 1
      while walkIdx <= #list and IsSkipped(list[walkIdx]:lower()) do walkIdx = walkIdx + 1 end
    end
    if walkIdx > #list then
      needsManualJoin = (activeChannelName == nil)
      OS.Emit("NETWORKS_CHANGED")
      return false
    end
  end
  local now = OS.Now()
  local delay = math.max(JOIN_GAP, nextJoinAt - now)
  nextJoinAt = now + delay
  walkTimer = OS.After(delay, function()
    walkTimer = nil
    if IsTestMode() then return end
    if hostRef and hostRef.IsEnabled(Bridge.id) and not channelLocked then
      local cid = TryJoinCurrent()
      if cid > 0 and not channelLocked and pingedSlot ~= activeSlot then
        pingedSlot = activeSlot
        Bridge:Ping()
      end
    end
  end)
  return true
end

local function AdvanceFromSlot(chanName, slotIdx, shouldLeave)
  CancelEchoTimer()
  pingedSlot = nil
  if IsTestMode() then
    CancelWalkTimer()
    return
  end
  local lower = OS.Str(chanName, ""):lower()
  if lower ~= "" then
    skippedChannels[lower] = OS.Now()
    if shouldLeave and type(OS.LeaveChan) == "function" then OS.LeaveChan(chanName) end
    if activeChannelName and activeChannelName:lower() == lower then
      activeChannelName, activeSlot, channelLocked = nil, nil, false
    end
    if pendingVoiceSlot and slotIdx == pendingVoiceSlot then pendingVoiceSlot = nil end
  end
  if slotIdx and slotIdx >= walkIdx then
    walkIdx = slotIdx + 1
  elseif not slotIdx then
    walkIdx = walkIdx + 1
  end
  ScheduleNextWalk()
end

local function ArmEchoWatch(chanName, slotIdx)
  if channelLocked or IsTestMode() then return end
  CancelEchoTimer()
  echoTimer = OS.After(ECHO_TIMEOUT, function()
    echoTimer = nil
    if IsTestMode() or channelLocked or not hostRef or not hostRef.IsEnabled(Bridge.id) then return end
    if activeChannelName and activeChannelName:lower() == chanName:lower() then
      AdvanceFromSlot(chanName, slotIdx, true)
    end
  end)
end

local function LockLiveChannel(hintChanName)
  ResetWalkIfFactionChanged()
  local list = PrimaryChannels()
  local cleanHint = StripChanPrefix(hintChanName)
  local idx = (cleanHint ~= "") and FindSlotByName(list, cleanHint) or nil
  if cleanHint ~= "" and not idx then return end
  if idx and idx > WALK_SLOTS then return end -- never lock/persist retired WuberNet
  local name = idx and list[idx] or nil
  if not name and activeChannelName and OS.GetChannelIdByName(activeChannelName) > 0 then
    local aidx = activeSlot or FindSlotByName(list, activeChannelName)
    if aidx and aidx <= WALK_SLOTS then name, idx = activeChannelName, aidx end
  end
  if not name then
    for i = WALK_SLOTS, 1, -1 do
      if OS.GetChannelIdByName(list[i]) > 0 then name, idx = list[i], i; break end
    end
  end
  if not name then return end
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
  if idx then walkIdx = idx end
  skippedChannels[name:lower()] = nil
  CancelEchoTimer()
  CancelWalkTimer()
  OS.Emit("NETWORKS_CHANGED")
end

local function SwitchToSlot(slotIdx)
  if IsTestMode() or not hostRef or not hostRef.IsEnabled(Bridge.id) then return false end
  if type(slotIdx) ~= "number" or slotIdx < 1 or slotIdx > WALK_SLOTS then return false end
  ResetWalkIfFactionChanged()
  local list = PrimaryChannels()
  local targetName = list[slotIdx]
  if not targetName or IsSkipped(targetName:lower()) then return false end
  if channelLocked and activeChannelName and OS.GetChannelIdByName(activeChannelName) > 0 then
    return false
  end
  local oldChan = activeChannelName
  channelLocked = false
  walkIdx, walkInitialized, pingedSlot, pendingVoiceSlot = slotIdx, true, nil, slotIdx
  CancelEchoTimer()
  CancelWalkTimer()

  local cid = OS.GetChannelIdByName(targetName)
  if cid <= 0 then
    local now = OS.Now()
    if now < nextJoinAt then
      ScheduleNextWalk()
      return true
    end
    nextJoinAt = now + JOIN_GAP
    lastAttemptedChannel = targetName
    cid = OS.JoinChan(targetName)
  end
  if cid > 0 then
    if oldChan and oldChan:lower() ~= targetName:lower() and type(OS.LeaveChan) == "function" then
      OS.LeaveChan(oldChan)
    end
    activeChannelName, activeSlot, needsManualJoin = targetName, slotIdx, false
    LockLiveChannel(targetName)
    pingedSlot = slotIdx
    Bridge:Ping()
    return true
  end
  needsManualJoin = true
  ScheduleNextWalk()
  return false
end

local function RecordSlotVoice(driverKey, rawSlot)
  if not driverKey or driverKey == "" then return false end
  local slotNum = OS.OptNum(rawSlot)
  if slotNum == nil then return false end
  slotNum = math.floor(slotNum)
  if slotNum < 1 or slotNum > WALK_SLOTS then return false end

  local now = OS.Now()
  local cur = slotVoices[driverKey]
  if cur then
    cur.slot, cur.ts = slotNum, now
  else
    slotVoices[driverKey] = { slot = slotNum, ts = now }
  end

  if channelLocked and activeChannelName and OS.GetChannelIdByName(activeChannelName) > 0 then
    if (now - lastVoicePruneAt) >= 60 or now < lastVoicePruneAt then
      lastVoicePruneAt = now
      for k, v in pairs(slotVoices) do
        if (now - v.ts) > SLOT_VOICE_TTL then slotVoices[k] = nil end
      end
    end
    return false
  end

  local list = PrimaryChannels()
  local counts, latest = {}, {}
  lastVoicePruneAt = now
  for k, v in pairs(slotVoices) do
    if (now - v.ts) > SLOT_VOICE_TTL then
      slotVoices[k] = nil
    elseif v.slot >= 1 and v.slot <= WALK_SLOTS and not IsSkipped(list[v.slot]:lower()) then
      counts[v.slot] = (counts[v.slot] or 0) + 1
      if not latest[v.slot] or v.ts > latest[v.slot] then latest[v.slot] = v.ts end
    end
  end

  local bestSlot, bestCount, bestTs = nil, 0, -1
  for s, c in pairs(counts) do
    local t = latest[s] or 0
    if c > bestCount or (c == bestCount and t > bestTs) then
      bestSlot, bestCount, bestTs = s, c, t
    end
  end
  if not bestSlot then return false end

  if bestSlot == activeSlot and activeChannelName and OS.GetChannelIdByName(activeChannelName) > 0 then
    if not channelLocked then LockLiveChannel(list[bestSlot]) end
    return false
  end
  if not channelLocked or not activeChannelName or OS.GetChannelIdByName(activeChannelName) <= 0 then
    return SwitchToSlot(bestSlot)
  end
  return false
end

TryJoinCurrent = function()
  ResetWalkIfFactionChanged()
  if IsTestMode() then return 0, activeChannelName end
  local list = PrimaryChannels()
  if not walkInitialized then
    walkIdx = ResolveStartSlot(list)
    walkInitialized = true
  end
  while walkIdx <= #list and IsSkipped(list[walkIdx]:lower()) do walkIdx = walkIdx + 1 end
  if walkIdx > #list and not walkWrapped then
    walkWrapped, walkIdx = true, 1
    while walkIdx <= #list and IsSkipped(list[walkIdx]:lower()) do walkIdx = walkIdx + 1 end
  end
  if walkIdx > #list then
    needsManualJoin = (activeChannelName == nil)
    OS.Emit("NETWORKS_CHANGED")
    return 0, nil
  end
  local name = list[walkIdx]
  lastAttemptedChannel = name
  local oldChan = activeChannelName
  local cid = OS.GetChannelIdByName(name)
  if cid <= 0 then
    local now = OS.Now()
    if now < nextJoinAt then
      ScheduleNextWalk()
      return 0, nil
    end
    nextJoinAt = now + JOIN_GAP
    cid = OS.JoinChan(name)
  end
  if cid > 0 then
    local isVoiceTarget = (pendingVoiceSlot == walkIdx)
    if isVoiceTarget and oldChan and oldChan:lower() ~= name:lower() and type(OS.LeaveChan) == "function" then
      OS.LeaveChan(oldChan)
    end
    activeChannelName, activeSlot, needsManualJoin = name, walkIdx, false
    if isVoiceTarget then
      LockLiveChannel(name)
      if pingedSlot ~= walkIdx then
        pingedSlot = walkIdx
        Bridge:Ping()
      end
    else
      ArmEchoWatch(name, walkIdx)
      OS.Emit("NETWORKS_CHANGED")
    end
    return cid, name
  end
  needsManualJoin = true
  ScheduleNextWalk()
  return 0, nil
end

local function ActiveChannelId()
  ResetWalkIfFactionChanged()
  if IsTestMode() then return 0, activeChannelName end
  if channelLocked and activeChannelName and not IsSkipped(activeChannelName:lower()) then
    local cid = OS.GetChannelIdByName(activeChannelName)
    if cid > 0 then return cid, activeChannelName end
  end
  local list = PrimaryChannels()
  if not walkInitialized then return TryJoinCurrent() end
  for i = WALK_SLOTS, 1, -1 do
    local name = list[i]
    if not IsSkipped(name:lower()) then
      local cid = OS.GetChannelIdByName(name)
      if cid > 0 then
        activeChannelName, activeSlot, walkIdx, needsManualJoin = name, i, i, false
        return cid, name
      end
    end
  end
  return TryJoinCurrent()
end

function Bridge.ActiveChannelName()
  ResetWalkIfFactionChanged()
  if activeChannelName and activeChannelName ~= "" then return activeChannelName end
  local list = PrimaryChannels()
  for i = WALK_SLOTS, 1, -1 do
    if not IsSkipped(list[i]:lower()) and OS.GetChannelIdByName(list[i]) > 0 then return list[i] end
  end
  return lastAttemptedChannel or list[1] or ""
end

function Bridge.NeedsManualJoin()
  return needsManualJoin and true or false
end

function Bridge.ReachFacts()
  local ch = Bridge.ActiveChannelName()
  local cid = (ch and ch ~= "") and OS.GetChannelIdByName(ch) or 0
  return {
    enabled = hostRef and hostRef.IsEnabled(Bridge.id) or false,
    channel = ch,
    joined = cid > 0,
    locked = channelLocked and true or false,
    needsManualJoin = needsManualJoin and true or false,
    lastOwnEchoAt = lastOwnEchoAt,
    lastOtherHeardAt = lastOtherHeardAt,
  }
end

local function IncStat(key)
  OS.EnsureDB()
  OS.db.stats[key] = (OS.db.stats[key] or 0) + 1
end

local function EnsureKnownDriversDB()
  OS.EnsureDB()
  if type(OS.db.stats.wuberKnownDrivers) ~= "table" then OS.db.stats.wuberKnownDrivers = {} end
  return OS.db.stats.wuberKnownDrivers
end

local function PruneKnownDrivers()
  local known = EnsureKnownDriversDB()
  local nowE = OS.Epoch()
  local now = OS.Now()
  if (now - lastMapPruneAt) >= 60 or now < lastMapPruneAt then
    lastMapPruneAt = now
    for k, exp in pairs(offlineBackoff) do if now >= exp then offlineBackoff[k] = nil end end
    for k, ts in pairs(whisperDiscPerDriver) do if (now - ts) >= WHISPER_DISC_DRIVER_GAP then whisperDiscPerDriver[k] = nil end end
    for k, ts in pairs(driverLastHeardAt) do if (now - ts) > 3600 then driverLastHeardAt[k] = nil end end
  end
  local entries = {}
  for k, v in pairs(known) do
    if type(v) ~= "table" or OS.Str(v.name, "") == "" or (nowE - OS.Num(v.ts, 0)) > KNOWN_DRIVERS_TTL then
      known[k] = nil
    else
      entries[#entries + 1] = { key = k, ts = OS.Num(v.ts, 0) }
    end
  end
  if #entries > KNOWN_DRIVERS_CAP then
    table.sort(entries, function(a, b) return a.ts > b.ts end)
    for i = KNOWN_DRIVERS_CAP + 1, #entries do
      known[entries[i].key] = nil
    end
  end
  return known
end

local function RecordKnownDriver(who, rawSender)
  local clean = OS.CleanName(rawSender or who)
  local key = OS.Key(rawSender or who)
  if clean == "" or key == "" or key == OS.Key(OS.PlayerName()) then return end
  driverLastHeardAt[key] = OS.Now()
  gossipQueue[key] = nil
  offlineBackoff[key] = nil
  local known = EnsureKnownDriversDB()
  local existing = known[key]
  local nowE, rs = OS.Epoch(), CurrentRuleset()
  if type(existing) == "table" then
    existing.name, existing.key, existing.ts, existing.ruleset = clean, key, nowE, rs
  else
    known[key] = { name = clean, key = key, ts = nowE, ruleset = rs }
    PruneKnownDrivers()
  end
end

local function EnqueueGossipTarget(rawName)
  local clean = OS.CleanName(rawName)
  local key = OS.Key(rawName)
  if clean == "" or key == "" or key == OS.Key(OS.PlayerName()) then return false end
  if OS.Block and OS.Block.IsBlocked(clean, "driver") then return false end
  local now = OS.Now()
  if driverLastHeardAt[key] and (now - driverLastHeardAt[key]) < WHISPER_DISC_HEARD_FRESH then return false end
  if offlineBackoff[key] and now < offlineBackoff[key] then return false end
  if gossipQueue[key] then
    gossipQueue[key].name = clean
    gossipQueue[key].ts = now
    return true
  end
  local count, oldestKey, oldestTs = 0, nil, nil
  for k, v in pairs(gossipQueue) do
    count = count + 1
    if oldestTs == nil or v.ts < oldestTs then
      oldestTs, oldestKey = v.ts, k
    end
  end
  if count >= GOSSIP_QUEUE_CAP and oldestKey then
    gossipQueue[oldestKey] = nil
  end
  gossipQueue[key] = { name = clean, key = key, ts = now }
  return true
end

local function CollectHelperDriverNames(tbl)
  if OS.IsSecret(tbl) or type(tbl) ~= "table" then return end
  local rs = CurrentRuleset()
  local f = OS.PlayerFaction() == "A" and "A" or "H"
  local fFull = (f == "A") and "Alliance" or "Horde"
  local byRule = LookupKeyCI(tbl, rs)
  if type(byRule) == "table" then
    local byFac = byRule[f] or byRule[fFull]
    tbl = (type(byFac) == "table") and byFac or byRule
  elseif type(tbl[f]) == "table" or type(tbl[fFull]) == "table" then
    tbl = tbl[f] or tbl[fFull]
  end
  for k, v in pairs(tbl) do
    if not OS.IsSecret(v) then
      if type(v) == "string" then
        EnqueueGossipTarget(v)
      elseif type(v) == "table" then
        local nm = v.name or v.driver or (type(k) == "string" and k or nil)
        if nm and not OS.IsSecret(nm) then EnqueueGossipTarget(nm) end
      elseif (type(v) == "number" or type(v) == "boolean") and type(k) == "string" then
        EnqueueGossipTarget(k)
      end
    end
  end
end

local function SeedFromWuberHelperData()
  if whdSeeded then return end
  whdSeeded = true
  local root, byFac = ReadWuberHelperFacet()
  if byFac and type(byFac.drivers) == "table" then
    CollectHelperDriverNames(byFac.drivers)
  end
  if root and type(root.drivers) == "table" then
    CollectHelperDriverNames(root.drivers)
  end
end

local function Encode(kind, fields)
  local parts = { kind, tostring(OS.PROTO) }
  for i = 1, #fields do parts[i + 2] = OS.Sanitize(fields[i], 48) end
  local msg = table.concat(parts, "~")
  -- Trim f[23] note (parts[25]) first so trailing fields (f[26]/f[27]/f[29]/f[32]/f[34]) survive.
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
  if not hostRef or not hostRef.IsEnabled(Bridge.id) then return false end
  local cid = ActiveChannelId()
  if cid <= 0 then return false end
  local ok, err = OS.ChannelOutbox.Enqueue(Bridge.prefix, kind, Encode(kind, fields), "CHANNEL", cid)
  if ok then
    Bridge.stats.tx = Bridge.stats.tx + 1
  end
  return ok, err
end

local function SendWhisper(target, kind, fields)
  if IsTestMode() then return true, "test_mode" end
  if not hostRef or not hostRef.IsEnabled(Bridge.id) then return false, "disabled" end
  local clean = OS.CleanName(target)
  if clean == "" then return false, "target" end
  local ok, err = OS.SendAddonMsg(Bridge.prefix, Encode(kind, fields), "WHISPER", clean)
  if ok then Bridge.stats.tx = Bridge.stats.tx + 1 end
  return ok, err
end

local function PruneWhisperDiscWindow(now)
  local kept = {}
  for i = 1, #whisperDiscSentTimes do
    if (now - whisperDiscSentTimes[i]) < 60 then
      kept[#kept + 1] = whisperDiscSentTimes[i]
    end
  end
  whisperDiscSentTimes = kept
  return #whisperDiscSentTimes
end

local function IsDiscTargetEligible(key, name, now, selfKey)
  if key == "" or key == selfKey then return false end
  if OS.Block and OS.Block.IsBlocked(name, "driver") then return false end
  if offlineBackoff[key] and now < offlineBackoff[key] then return false end
  if driverLastHeardAt[key] and (now - driverLastHeardAt[key]) < WHISPER_DISC_HEARD_FRESH then return false end
  if whisperDiscPerDriver[key] and (now - whisperDiscPerDriver[key]) < WHISPER_DISC_DRIVER_GAP then return false end
  return true
end

local function PumpWhisperDiscovery()
  whisperDiscTimer = nil
  if IsTestMode() or not hostRef or not hostRef.IsEnabled(Bridge.id) then
    whisperDiscQueue = {}
    return
  end
  local now = OS.Now()
  if PruneWhisperDiscWindow(now) >= WHISPER_DISC_MAX_PER_MIN then
    whisperDiscQueue = {}
    return
  end
  if (now - lastWhisperDiscAt) < WHISPER_DISC_INTERVAL then
    if #whisperDiscQueue > 0 then
      whisperDiscTimer = OS.After(WHISPER_DISC_INTERVAL - (now - lastWhisperDiscAt), PumpWhisperDiscovery)
    end
    return
  end
  local selfKey = OS.Key(OS.PlayerName())
  while #whisperDiscQueue > 0 do
    local item = table.remove(whisperDiscQueue, 1)
    local key = item and item.key or ""
    if item and IsDiscTargetEligible(key, item.name, now, selfKey) then
      if item.isGossip then gossipQueue[key] = nil end
      local ok = SendWhisper(item.name, "Q", { heardPeers and "1" or "", "", "", "", "", "", OS.VERSION })
      if ok then
        lastWhisperDiscAt = now
        whisperDiscPerDriver[key] = now
        whisperDiscSentTimes[#whisperDiscSentTimes + 1] = now
        if #whisperDiscQueue > 0 and PruneWhisperDiscWindow(now) < WHISPER_DISC_MAX_PER_MIN then
          whisperDiscTimer = OS.After(WHISPER_DISC_INTERVAL, PumpWhisperDiscovery)
        end
        return
      end
      return
    end
  end
end

function Bridge:WhisperDiscoveryRound(force)
  if IsTestMode() then
    CancelWhisperDiscTimer()
    whisperDiscQueue = {}
    return 0, "test_mode"
  end
  if not hostRef or not hostRef.IsEnabled(Bridge.id) then return 0, "disabled" end
  local now = OS.Now()
  if not force and (now - lastWhisperRoundAt) < WHISPER_DISC_ROUND_GAP then return 0, "cooldown" end
  if PruneWhisperDiscWindow(now) >= WHISPER_DISC_MAX_PER_MIN then return 0, "rate_limit" end

  SeedFromWuberHelperData()

  local selfKey, curRs, queuedKeys = OS.Key(OS.PlayerName()), CurrentRuleset():upper(), {}
  for i = 1, #whisperDiscQueue do
    if whisperDiscQueue[i] and whisperDiscQueue[i].key then queuedKeys[whisperDiscQueue[i].key] = true end
  end

  local knownList, gossipList = {}, {}
  for k, entry in pairs(PruneKnownDrivers()) do
    local entryRs = OS.Str(entry.ruleset, ""):upper()
    if (entryRs == "" or entryRs == curRs) and not queuedKeys[k] and IsDiscTargetEligible(k, entry.name, now, selfKey) then
      knownList[#knownList + 1] = { name = entry.name, key = k, ts = OS.Num(entry.ts, 0), isGossip = false }
    end
  end
  table.sort(knownList, function(a, b) return a.ts > b.ts end)

  for k, entry in pairs(gossipQueue) do
    if not queuedKeys[k] and IsDiscTargetEligible(k, entry.name, now, selfKey) then
      gossipList[#gossipList + 1] = { name = entry.name, key = k, ts = OS.Num(entry.ts, 0), isGossip = true }
    end
  end
  table.sort(gossipList, function(a, b) return a.ts > b.ts end)

  local added = 0
  local function AppendList(src)
    for i = 1, #src do
      if not queuedKeys[src[i].key] then
        queuedKeys[src[i].key] = true
        whisperDiscQueue[#whisperDiscQueue + 1] = src[i]
        added = added + 1
      end
    end
  end
  AppendList(knownList)
  AppendList(gossipList)

  if #whisperDiscQueue == 0 then return 0 end
  lastWhisperRoundAt = now
  if not whisperDiscTimer then PumpWhisperDiscovery() end
  return added
end

function Bridge:Init(host)
  hostRef = host
  OS.RegisterPrefix(Bridge.prefix)
end

function Bridge:SetEnabled(on)
  if on then
    OS.RegisterPrefix(Bridge.prefix)
    walkIdx, walkInitialized, walkWrapped = 1, false, false
    activeChannelName, activeSlot, lastAttemptedChannel, pingedSlot, pendingVoiceSlot = nil, nil, nil, nil, nil
    channelLocked, needsManualJoin, skippedChannels, slotVoices, nextJoinAt = false, false, {}, {}, 0
    if not IsTestMode() then
      local cid = TryJoinCurrent()
      if cid > 0 and not channelLocked and pingedSlot ~= activeSlot then
        pingedSlot = activeSlot
        self:Ping()
      else
        self:WhisperDiscoveryRound(false)
      end
    end
  else
    CancelWalkTimer()
    CancelEchoTimer()
    CancelPendingQReply()
    CancelWhisperDiscTimer()
    whisperDiscQueue = {}
  end
end

function Bridge.BuildBeaconFields(shift)
  shift = type(shift) == "table" and shift or {}
  local f = {}
  for i = 1, 35 do f[i] = "" end
  local price = math.max(0, math.floor(OS.Num(shift.price, 0)))
  local mapID = math.floor(OS.Num(shift.mapID, 0))
  local rawState = OS.Str(shift.state, "open"):lower()
  local state = VALID_STATES[rawState] and rawState or "paused"
  local rulesetCode = RulesetCode(shift.ruleset)
  local serverId = (type(OS.ServerId) == "function") and OS.ServerId() or nil
  local realmClaim = (rulesetCode ~= "" and type(serverId) == "number") and (rulesetCode .. tostring(serverId)) or ""
  local order = NextSessionOrder()

  f[1] = OS.Sanitize(shift.dest or "", 28)
  if mapID > 0 then
    f[2] = tostring(mapID)
    f[3] = tostring(math.floor(OS.Num(shift.x, 0) * 1000 + 0.5))
    f[4] = tostring(math.floor(OS.Num(shift.y, 0) * 1000 + 0.5))
  end
  f[5] = tostring(price)
  f[6] = "summon"
  f[7] = state
  f[8] = tostring(math.max(1, math.floor(OS.Num(shift.team, 1))))
  local sn = OS.OptNum(shift.seats)
  if sn ~= nil then f[9] = tostring(math.max(0, math.floor(sn))) end
  f[10] = OS.Str(shift.faction, OS.PlayerFaction())
  f[11] = OS.VERSION
  f[13] = tostring(math.max(0, math.floor(OS.Num(shift.queue, 0))))
  f[14] = (lastOtherHeardAt > 0 and (OS.Now() - lastOtherHeardAt) <= 180) and "1" or ""
  f[15] = OS.Sanitize(shift.realm or OS.PlayerRealm(), 32)
  f[16] = "1"
  f[17] = ""
  f[21] = ""
  f[23] = OS.Sanitize(shift.note or "", 48)
  f[25] = ""
  f[26] = tostring(order)
  f[27] = (channelLocked and activeSlot and activeSlot >= 1 and activeSlot <= WALK_SLOTS) and tostring(activeSlot) or ""
  f[29] = rulesetCode
  f[32] = realmClaim
  f[34] = ""
  return f
end

function Bridge:BroadcastShift(shift)
  if type(shift) ~= "table" then return false, "invalid" end
  if math.floor(OS.Num(shift.price, 0)) < WUBER_MIN_PRICE then return false, "price_below_wuber_min" end
  local ok, err = SendChannel("D", Bridge.BuildBeaconFields(shift))
  if ok then lastBroadcastAt = OS.Now() end
  return ok, err
end

function Bridge:CloseShift(shift)
  CancelPendingQReply()
  lastQueuePos = {}
  return SendChannel("X", { shift and shift.dest or "", tostring(NextSessionOrder()) })
end

function Bridge:Ping()
  if IsTestMode() then return true, "test_mode" end
  local ok, err = SendChannel("Q", { heardPeers and "1" or "", "", "", "", "", "", OS.VERSION })
  local queued = (not channelLocked or not ok) and self:WhisperDiscoveryRound(false) or 0
  if ok or (type(queued) == "number" and queued > 0) then
    return true, err
  end
  return false, err
end

function Bridge:BroadcastBounty(place, copper, minsLeft)
  if IsTestMode() then return true, "test_mode" end
  if not hostRef or not hostRef.IsEnabled(Bridge.id) then return false, "disabled" end
  local cleanPlace = OS.Sanitize(place, 32)
  if cleanPlace == "" then return false, "place" end
  local cp = math.max(0, math.floor(OS.Num(copper, 0)))
  local fac = OS.PlayerFaction() == "A" and "A" or "H"
  local defaultMins = (cp == 0) and 1 or 30
  local mins = math.max(1, math.min(60, math.floor(OS.Num(minsLeft, defaultMins))))
  local fields = { cleanPlace, tostring(cp), fac, tostring(mins) }

  local okChan, errChan = SendChannel("W", fields)

  -- Also whisper up to 6 recent Wuber drivers (current session first, then persisted known drivers).
  local now = OS.Now()
  local selfKey = OS.Key(OS.PlayerName())
  local curRs = CurrentRuleset():upper()
  local known = PruneKnownDrivers()
  local cands = {}
  for k, entry in pairs(known) do
    local entryRs = OS.Str(entry.ruleset, ""):upper()
    if (entryRs == "" or entryRs == curRs) and k ~= selfKey
      and not (OS.Block and OS.Block.IsBlocked(entry.name, "driver"))
      and not (offlineBackoff[k] and now < offlineBackoff[k]) then
      local recentTs = driverLastHeardAt[k] or 0
      cands[#cands + 1] = { name = entry.name, recent = recentTs, ts = OS.Num(entry.ts, 0) }
    end
  end
  table.sort(cands, function(a, b)
    if (a.recent > 0) ~= (b.recent > 0) then return a.recent > 0 end
    if a.recent ~= b.recent then return a.recent > b.recent end
    return a.ts > b.ts
  end)

  local whisperSent = 0
  for i = 1, math.min(BOUNTY_WHISPER_MAX, #cands) do
    local okW = SendWhisper(cands[i].name, "W", fields)
    if okW then whisperSent = whisperSent + 1 end
  end

  if okChan or whisperSent > 0 then
    return true, whisperSent
  end
  return false, errChan or "no_channel"
end

function Bridge:SendRequest(target, req)
  return SendWhisper(target, "R", { req.id, req.dest or "", req.price or 0, "0", "0", OS.VERSION })
end

function Bridge:SendAccept(target, reqId, price, eta)
  return SendWhisper(target, "A", { reqId, price or 0, eta or 0 })
end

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
function Bridge:SendRating(target, reqId, stars)
  local st = math.max(1, math.min(5, math.floor(OS.Num(stars, 0))))
  return SendWhisper(target, "T", { reqId, tostring(st) })
end

function Bridge:Stats()
  return {
    rx = Bridge.stats.rx, tx = Bridge.stats.tx, dropped = Bridge.stats.dropped,
    ignoredFlags = Bridge.stats.ignoredFlags, ignoredProofs = Bridge.stats.ignoredProofs,
    seen = hostRef and hostRef.GetSightingCount(Bridge.id) or 0,
    channel = Bridge.ActiveChannelName(), walkIndex = walkIdx,
  }
end

function Bridge.HandleMessage(message, dist, sender, chanName)
  if not hostRef or not hostRef.IsEnabled(Bridge.id) then return end
  local msg = OS.Str(message, "")
  if msg == "" then return end
  local parts = OS.Split(msg, "~")
  local kind, proto = parts[1], OS.Num(parts[2], 0)
  if not kind or proto ~= OS.PROTO then
    Bridge.stats.dropped = Bridge.stats.dropped + 1
    return
  end
  if kind == "VG" then
    Bridge.stats.dropped = Bridge.stats.dropped + 1
    Bridge.stats.ignoredProofs = Bridge.stats.ignoredProofs + 1
    IncStat("ignoredVigProofs")
    return
  end
  local rawSender = OS.FullName(sender)
  local who, ch = OS.CleanName(rawSender), OS.Str(dist, ""):upper()
  if who == "" then Bridge.stats.dropped = Bridge.stats.dropped + 1; return end

  local f = {}
  for i = 3, #parts do f[i - 2] = parts[i] end

  local isBroadcast = (kind == "D" or kind == "X" or kind == "Q" or kind == "W")
  if (isBroadcast and ch ~= "CHANNEL" and ch ~= "WHISPER") or (not isBroadcast and ch ~= "WHISPER") then
    Bridge.stats.dropped = Bridge.stats.dropped + 1
    return
  end
  local isSelf = (OS.Key(who) == OS.Key(OS.PlayerName()))
  local cleanChan = StripChanPrefix(chanName)
  local isWuberNet = (cleanChan:lower() == "wubernet")
  if ch == "CHANNEL" and cleanChan ~= "" and not isWuberNet and not FindSlotByName(PrimaryChannels(), cleanChan) then
    Bridge.stats.dropped = Bridge.stats.dropped + 1
    return
  end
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

  if kind == "D" then
    if f[25] and f[25] ~= "" and f[25] ~= "0" then
      Bridge.stats.ignoredFlags = Bridge.stats.ignoredFlags + 1
      IncStat("ignoredVigFlags")
    end
    if f[34] and f[34] ~= "" and f[34] ~= "0" then
      Bridge.stats.ignoredProofs = Bridge.stats.ignoredProofs + 1
      IncStat("ignoredVigProofs")
    end
    -- Drop cross-ruleset beacons unless ServerId claim matches own realm.
    local myCode = RulesetCode()
    local rxCode = OS.Str(f[29], ""):upper()
    if myCode ~= "" and rxCode ~= "" and rxCode:match("^[A-J]$") and rxCode ~= myCode then
      local mySid = (type(OS.ServerId) == "function") and OS.ServerId() or nil
      local rxClaim = OS.Str(f[32], ""):upper()
      local sameServer = (type(mySid) == "number") and (rxClaim == (rxCode .. tostring(mySid)))
      if not sameServer then
        Bridge.stats.dropped = Bridge.stats.dropped + 1
        return
      end
    end
    Bridge.stats.rx = Bridge.stats.rx + 1

    local rxFac = OS.Str(f[10], ""):upper():sub(1, 1)
    local sameFaction = (rxFac == OS.PlayerFaction())
    local switchedSlot, shouldLock = false, false
    if not isSelf and sameFaction and not (OS.Block and OS.Block.IsBlocked(rawSender, "driver")) then
      RecordKnownDriver(who, rawSender)
      if f[27] and f[27] ~= "" then
        switchedSlot = RecordSlotVoice(OS.Key(rawSender), f[27])
      end
      if ch == "CHANNEL" and not isWuberNet and not switchedSlot then
        shouldLock = true
      end
    end

    local rawState = OS.Str(f[7], ""):lower()
    local state = VALID_STATES[rawState] and rawState or "paused"
    local seats = nil
    if f[9] ~= nil and f[9] ~= "" then
      local sn = OS.OptNum(f[9])
      if sn ~= nil then seats = math.max(0, math.floor(sn)) end
    end
    local mapID = (f[2] and f[2] ~= "") and math.floor(OS.Num(f[2], 0)) or 0
    local x = (mapID > 0 and f[3] and f[3] ~= "") and (OS.Num(f[3], 0) / 1000) or 0
    local y = (mapID > 0 and f[4] and f[4] ~= "") and (OS.Num(f[4], 0) / 1000) or 0
    local team = nil
    if f[8] ~= nil and f[8] ~= "" then
      local tn = OS.OptNum(f[8])
      if tn ~= nil and tn > 0 then team = math.floor(tn) end
    end

    hostRef.ReportDriver(Bridge.id, {
      name = who, rawName = rawSender, dest = f[1] or "",
      mapID = mapID, x = x, y = y, price = OS.Num(f[5], 0), state = state,
      seats = seats, team = team, faction = f[10] or "", version = f[11] or "",
      queue = OS.Num(f[13], 0), realm = f[15] or "",
      note = f[23] or "", readOnly = false,
    })
    if shouldLock then
      LockLiveChannel(cleanChan)
    end
  elseif kind == "X" then
    Bridge.stats.rx = Bridge.stats.rx + 1
    hostRef.RemoveDriver(Bridge.id, who)
  elseif kind == "Q" then
    Bridge.stats.rx = Bridge.stats.rx + 1
    if ch == "CHANNEL" and not isSelf and not isWuberNet then
      LockLiveChannel(cleanChan)
    end
    if f[3] and f[3] ~= "" and f[3] ~= "0" then
      Bridge.stats.ignoredFlags = Bridge.stats.ignoredFlags + 1
      IncStat("ignoredVigFlags")
    end
    if not IsTestMode() and OS.Driver and OS.Driver.IsBroadcasting and OS.Driver.IsBroadcasting() then
      if not isSelf and OS.Driver.NoteRiderAsk then OS.Driver.NoteRiderAsk() end
      if ch == "WHISPER" then
        local sh = OS.Driver.GetShift()
        if not isSelf and math.floor(OS.Num(sh.price, 0)) >= WUBER_MIN_PRICE and not (OS.Block and OS.Block.IsBlocked(rawSender, "rider")) then
          local wk = OS.Key(who)
          local nowT = OS.Now()
          for k, ts in pairs(whisperQAt) do if (nowT - ts) >= 60 then whisperQAt[k] = nil end end
          if wk ~= "" and (nowT - (whisperQAt[wk] or -999)) >= 10 and (nowT - lastGlobalWhisperQAt) >= 2 then
            local okSend = SendWhisper(rawSender, "D", Bridge.BuildBeaconFields(sh))
            if okSend then
              whisperQAt[wk] = nowT
              lastGlobalWhisperQAt = nowT
            end
          end
        end
      elseif (OS.Now() - lastBroadcastAt) >= Q_QUIET and not pendingQReply then
        pendingQReply = OS.After(0.5 + math.random() * 2.5, function()
          pendingQReply = nil
          if IsTestMode() or not hostRef or not hostRef.IsEnabled(Bridge.id) then return end
          if OS.Driver and OS.Driver.IsBroadcasting and OS.Driver.IsBroadcasting()
            and (OS.Now() - lastBroadcastAt) >= Q_QUIET then
            Bridge:BroadcastShift(OS.Driver.GetShift())
          end
        end)
      end
    end
  elseif kind == "K" and ch == "WHISPER" then
    Bridge.stats.rx = Bridge.stats.rx + 1
    if isSelf or (OS.Block and OS.Block.IsBlocked(rawSender, "driver")) then return end
    for i = 1, math.min(GOSSIP_MAX_FIELDS, #f) do
      local raw = OS.Str(f[i], ""):match("^%s*(.-)%s*$") or ""
      if raw ~= "" then
        local nm, ageStr = raw:match("^(.-):(%-?%d+%.?%d*)$")
        local valid = true
        if nm then
          local ageMins = OS.Num(ageStr, GOSSIP_MAX_AGE_MINS)
          if ageMins < 0 or ageMins >= GOSSIP_MAX_AGE_MINS then
            valid = false
          else
            raw = nm
          end
        elseif raw:find(":", 1, true) then
          valid = false
        end
        if valid then EnqueueGossipTarget(raw) end
      end
    end
  elseif kind == "W" then
    local place = OS.Sanitize(f[1] or "", 32)
    local rawCopper = OS.OptNum(f[2])
    local fac = OS.Str(f[3], ""):upper():sub(1, 1)
    if place == "" or rawCopper == nil or rawCopper < 0 or rawCopper > BOUNTY_MAX_COPPER
      or (fac ~= "H" and fac ~= "A") or fac ~= OS.PlayerFaction() then
      Bridge.stats.dropped = Bridge.stats.dropped + 1
      return
    end
    local copper = math.floor(rawCopper)
    local mins = math.max(0, math.floor(OS.Num(f[4], 0)))
    Bridge.stats.rx = Bridge.stats.rx + 1
    if isSelf or (OS.Block and OS.Block.IsBlocked(rawSender, "rider")) then return end
    local sk = OS.Key(rawSender)
    hostRef.ReportDemand(Bridge.id, {
      place = place,
      copper = copper,
      senderKey = sk,
      minsLeft = mins > 0 and mins or 30,
      cancel = (copper <= 0),
    })
  elseif ch == "WHISPER" then
    local reqId = f[1]
    if not IsValidReqId(reqId) then Bridge.stats.dropped = Bridge.stats.dropped + 1; return end
    local okKind = true
    if kind == "R" then
      hostRef.OnIncomingRequest(Bridge.id, {
        id = reqId, rider = who, rawRider = rawSender, dest = f[2] or "",
        price = OS.Num(f[3], 0), version = f[6] or "",
      })
    elseif kind == "A" then
      hostRef.OnRideEvent(Bridge.id, { kind = "A", id = reqId, from = who, price = OS.Num(f[2], 0), eta = OS.Num(f[3], 0) })
    elseif kind == "N" then
      hostRef.OnRideEvent(Bridge.id, { kind = "N", id = reqId, from = who, reason = f[2] or "busy" })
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
        if f[i] and f[i] ~= "" then
          local cn = OS.CleanName(f[i])
          if cn ~= "" then crew[#crew + 1] = cn end
        end
      end
      hostRef.OnRideEvent(Bridge.id, {
        kind = "S", id = reqId, from = who, stage = stage,
        payee = payee, crew = #crew > 0 and crew or nil,
      })
    elseif kind == "L" then
      hostRef.OnRideEvent(Bridge.id, { kind = "L", id = reqId, from = who })
    elseif kind == "Y" then
      hostRef.OnRideEvent(Bridge.id, { kind = "Y", id = reqId, from = who })
    elseif kind == "T" then
      hostRef.OnRideEvent(Bridge.id, { kind = "T", id = reqId, from = who, stars = math.floor(OS.Num(f[2], 0)) })
    else
      okKind = false
      Bridge.stats.dropped = Bridge.stats.dropped + 1
    end
    if okKind then Bridge.stats.rx = Bridge.stats.rx + 1 end
  end
end

local function HandleChannelNotice(_, noticeType, _, _, channelString, _, _, _, _, channelBaseName)
  if IsTestMode() or not hostRef or not hostRef.IsEnabled(Bridge.id) then return end
  local notice = OS.Str(noticeType, ""):upper()
  if notice ~= "WRONG_PASSWORD" and notice ~= "CHANNEL_PASSWORD_REQUEST"
    and notice ~= "NOT_ALLOWED_IN_CHANNEL" and notice ~= "BANNED"
    and notice ~= "YOU_LEFT" and notice ~= "YOU_JOINED" and notice ~= "YOU_CHANGED" then return end

  local cname = OS.Str(channelBaseName, "")
  if cname == "" then cname = OS.Str(channelString, ""):gsub("^%d+%.%s*", "") end
  cname = cname:match("^%s*(.-)%s*$") or ""
  if cname == "" then return end

  ResetWalkIfFactionChanged()
  local list = PrimaryChannels()
  local matchIdx = FindSlotByName(list, cname)
  if not matchIdx then return end
  local lower = list[matchIdx]:lower()

  if notice == "YOU_JOINED" or notice == "YOU_CHANGED" then
    if channelLocked and activeSlot ~= matchIdx and activeChannelName and OS.GetChannelIdByName(activeChannelName) > 0 then
      return
    end
    activeChannelName, activeSlot, walkIdx, walkInitialized, needsManualJoin = list[matchIdx], matchIdx, matchIdx, true, false
    skippedChannels[lower] = nil
    CancelWalkTimer()
    if pendingVoiceSlot == matchIdx then
      LockLiveChannel(activeChannelName)
      if pingedSlot ~= matchIdx then
        pingedSlot = matchIdx
        Bridge:Ping()
      end
    else
      if not channelLocked then
        ArmEchoWatch(activeChannelName, matchIdx)
        if pingedSlot ~= matchIdx then
          pingedSlot = matchIdx
          Bridge:Ping()
        end
      end
      OS.Emit("NETWORKS_CHANGED")
    end
    return
  end
  AdvanceFromSlot(list[matchIdx], matchIdx, notice ~= "YOU_LEFT")
end

local function ParsePlayerNotFound(msg)
  local s = OS.Str(msg, "")
  if s == "" then return nil end
  local fmt = (not OS.IsSecret(_G.ERR_CHAT_PLAYER_NOT_FOUND_S) and type(_G.ERR_CHAT_PLAYER_NOT_FOUND_S) == "string")
    and _G.ERR_CHAT_PLAYER_NOT_FOUND_S or nil
  if fmt and fmt:find("%s", 1, true) then
    if fmt ~= notFoundFmt then
      notFoundFmt = fmt
      notFoundPat = "^" .. fmt:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%%%s", "(.-)") .. "$"
    end
    local name = s:match(notFoundPat)
    if name and name ~= "" then return name end
  end
  local q = s:match("No player named '([^']+)'")
  if q and q ~= "" then return q end
  local bare = s:match("No player named ([^%s%.']+)")
  if bare and bare ~= "" then return bare end
  return nil
end

local function HandleSystemMessage(_, msg)
  if not hostRef or not hostRef.IsEnabled(Bridge.id) then return end
  if OS.IsSecret(msg) then return end
  local missing = ParsePlayerNotFound(msg)
  if not missing then return end
  local key = OS.Key(missing)
  if key == "" then return end
  offlineBackoff[key] = OS.Now() + WHISPER_DISC_OFFLINE_BACKOFF
  gossipQueue[key] = nil
  for i = #whisperDiscQueue, 1, -1 do
    if whisperDiscQueue[i] and whisperDiscQueue[i].key == key then
      table.remove(whisperDiscQueue, i)
    end
  end
end

Bridge.PrimaryChannels = PrimaryChannels

OS.RegisterEvent("CHAT_MSG_ADDON", function(_, prefix, message, dist, sender, _, _, _, chanName)
  if OS.Str(prefix, "") == Bridge.prefix then Bridge.HandleMessage(message, dist, sender, chanName) end
end)

OS.RegisterEvent("CHAT_MSG_CHANNEL_NOTICE", HandleChannelNotice)
OS.RegisterEvent("CHAT_MSG_SYSTEM", HandleSystemMessage)

OS.RegisterEvent("PLAYER_LOGIN", function()
  if IsTestMode() then return end
  if OS.AdapterHost and OS.AdapterHost.IsEnabled(Bridge.id) then
    local cid = TryJoinCurrent()
    if cid > 0 and not channelLocked and pingedSlot ~= activeSlot then
      pingedSlot = activeSlot
      Bridge:Ping()
    else
      Bridge:WhisperDiscoveryRound(false)
    end
  end
end)

OS.AdapterHost.Register(Bridge)
