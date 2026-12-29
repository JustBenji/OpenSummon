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
  lastWuberHour = nil,
}

local hostRef = nil
local CHAN_WORDS = { "Ride", "Lift", "Road", "Trip", "Fare", "Route", "Wheel", "Lane", "Mile", "Path", "Hop", "Way" }
local MAX_ROUNDS, JOIN_GAP, ECHO_TIMEOUT, Q_QUIET, WUBER_MIN_PRICE, HINT_MAX_AGE = 4, 4, 10, 15, 5000, 86400

local RULESET_CODES = {
  ["EU-PVE"] = "A", ["EU-PVP"] = "B", ["EU-RP"] = "C", ["EU-RP-PVP"] = "D", ["EU-RPPVP"] = "D", ["EU-HC"] = "E",
  ["US-PVE"] = "F", ["US-PVP"] = "G", ["US-RP"] = "H", ["US-RP-PVP"] = "I", ["US-RPPVP"] = "I", ["US-HC"] = "J",
}
Bridge.RULESET_CODES = RULESET_CODES

local VALID_STATES = { open = true, busy = true, paused = true, offline = true }
local ORDER_DAY0, SKIP_TTL = 1793491200, 1800

local walkIdx, walkFaction, walkInitialized, walkWrapped = 1, nil, false, false
local activeChannelName, activeSlot, lastAttemptedChannel, pingedSlot = nil, nil, nil, nil
local channelLocked, needsManualJoin, heardPeers = false, false, false
local skippedChannels, lastQueuePos = {}, {}
local nextJoinAt, walkTimer, echoTimer, pendingQReply = 0, nil, nil, nil
local sessionOrder, lastBroadcastAt = 0, -Q_QUIET
local lastOwnEchoAt, lastOtherHeardAt, lastChannelSentAt, lastGlobalWhisperQAt = 0, 0, 0, -999
local whisperQAt = {} -- [lowerKey] = lastReplyAt (10s quiet)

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

local function PrimaryChannels(roundOnly)
  local f = OS.PlayerFaction() == "A" and "A" or "H"
  local list, rStart, rEnd = {}, 1, MAX_ROUNDS
  if type(roundOnly) == "number" then
    local r = math.max(1, math.min(MAX_ROUNDS, math.floor(roundOnly)))
    rStart, rEnd = r, r
  end
  for round = rStart, rEnd do
    local suffix = (round == 1) and "" or tostring(round)
    for i = 1, #CHAN_WORDS do list[#list + 1] = "Wuber" .. CHAN_WORDS[i] .. f .. suffix end
  end
  if roundOnly == nil then list[#list + 1] = "WuberNet" end
  return list
end

local function CancelWalkTimer() if walkTimer then walkTimer.Cancel(); walkTimer = nil end end
local function CancelEchoTimer() if echoTimer then echoTimer.Cancel(); echoTimer = nil end end
local function CancelPendingQReply() if pendingQReply then pendingQReply.Cancel(); pendingQReply = nil end end

local function ResetWalkIfFactionChanged()
  local f = OS.PlayerFaction()
  if walkFaction ~= f then
    walkFaction, walkIdx, walkInitialized, walkWrapped = f, 1, false, false
    activeChannelName, activeSlot, lastAttemptedChannel, pingedSlot = nil, nil, nil, nil
    channelLocked, needsManualJoin, skippedChannels = false, false, {}
    CancelWalkTimer()
    CancelEchoTimer()
  end
end

local function WorldKey()
  local rs = OS.Sanitize((OS.db and OS.db.driver and OS.db.driver.ruleset) or "EU-PvE", 16)
  if rs == "" then rs = "EU-PvE" end
  return rs .. "|" .. (OS.PlayerFaction() == "A" and "A" or "H")
end

local function FindSlotByName(list, name)
  local target = OS.Str(name, ""):lower()
  if target == "" then return nil end
  for i = 1, #list do
    if list[i]:lower() == target then return i end
  end
  return nil
end

local function ResolveStartSlot(list)
  local walkCount = MAX_ROUNDS * #CHAN_WORDS
  -- (a) Already-joined walk channel: locked first, else highest-index joined slot.
  if channelLocked and activeChannelName and OS.GetChannelIdByName(activeChannelName) > 0 then
    local idx = FindSlotByName(list, activeChannelName)
    if idx then return idx end
  end
  for i = walkCount, 1, -1 do
    local nm = list[i]
    if not IsSkipped(nm:lower()) and OS.GetChannelIdByName(nm) > 0 then return i end
  end
  if list[#list] and not IsSkipped(list[#list]:lower()) and OS.GetChannelIdByName(list[#list]) > 0 then
    return #list
  end
  -- (b) Saved live channel for ruleset|faction.
  local savedMap = OS.db and OS.db.stats and OS.db.stats.wuberLiveChannel
  if type(savedMap) == "table" then
    local entry = savedMap[WorldKey()]
    local savedName = type(entry) == "table" and entry.name or (type(entry) == "string" and entry or nil)
    local idx = FindSlotByName(list, savedName)
    if idx and idx <= walkCount and not IsSkipped(list[idx]:lower()) then return idx end
  end
  -- (c) Optional read-only WuberHelperData hint if fresh (<= 86400s).
  local whd = type(_G.WuberHelperData) == "table" and _G.WuberHelperData.channels or nil
  if type(whd) == "table" then
    local rs = OS.Sanitize((OS.db and OS.db.driver and OS.db.driver.ruleset) or "EU-PvE", 16)
    local f = OS.PlayerFaction() == "A" and "A" or "H"
    local byRule = whd[rs]
    local byFac = type(byRule) == "table" and (byRule[f] or byRule[f == "A" and "Alliance" or "Horde"]) or nil
    if type(byFac) == "table" then
      local live = byFac.live
      local hintName = type(live) == "table" and (live.channel or live.name) or (type(live) == "string" and live or nil)
      local ts = (type(live) == "table" and (live.ts or live.updatedAt)) or byFac.ts or byFac.updatedAt
      local fresh = ts == nil or (OS.Num(ts, 0) > 0 and (OS.Epoch() - OS.Num(ts, 0)) <= HINT_MAX_AGE)
      if fresh then
        local idx = FindSlotByName(list, hintName)
        if idx and not skippedChannels[list[idx]:lower()] then return idx end
      end
    end
  end
  -- (d) Default slot 1.
  return 1
end

local TryJoinCurrent

local function ScheduleNextWalk()
  CancelWalkTimer()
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
  local lower = OS.Str(chanName, ""):lower()
  if lower ~= "" then
    skippedChannels[lower] = OS.Now()
    if shouldLeave and type(OS.LeaveChan) == "function" then OS.LeaveChan(chanName) end
    if activeChannelName and activeChannelName:lower() == lower then
      activeChannelName, activeSlot, channelLocked = nil, nil, false
    end
  end
  if slotIdx and slotIdx >= walkIdx then
    walkIdx = slotIdx + 1
  elseif not slotIdx then
    walkIdx = walkIdx + 1
  end
  ScheduleNextWalk()
end

local function ArmEchoWatch(chanName, slotIdx)
  if channelLocked then return end
  CancelEchoTimer()
  echoTimer = OS.After(ECHO_TIMEOUT, function()
    echoTimer = nil
    if channelLocked or not hostRef or not hostRef.IsEnabled(Bridge.id) then return end
    if activeChannelName and activeChannelName:lower() == chanName:lower() then
      AdvanceFromSlot(chanName, slotIdx, true)
    end
  end)
end

local function LockLiveChannel(hintChanName)
  ResetWalkIfFactionChanged()
  local list = PrimaryChannels()
  local walkCount = MAX_ROUNDS * #CHAN_WORDS
  local idx = FindSlotByName(list, hintChanName)
  if idx and idx > walkCount then return end -- never lock/persist retired WuberNet
  local name = idx and list[idx] or nil
  if not name and activeChannelName and OS.GetChannelIdByName(activeChannelName) > 0 then
    local aidx = activeSlot or FindSlotByName(list, activeChannelName)
    if aidx and aidx <= walkCount then name, idx = activeChannelName, aidx end
  end
  if not name then
    for i = walkCount, 1, -1 do
      if OS.GetChannelIdByName(list[i]) > 0 then name, idx = list[i], i; break end
    end
  end
  if not name then return end
  activeChannelName, activeSlot, channelLocked, needsManualJoin = name, idx, true, false
  if idx then walkIdx = idx end
  skippedChannels[name:lower()] = nil
  CancelEchoTimer()
  CancelWalkTimer()
  OS.EnsureDB()
  if type(OS.db.stats.wuberLiveChannel) ~= "table" then OS.db.stats.wuberLiveChannel = {} end
  OS.db.stats.wuberLiveChannel[WorldKey()] = { name = name, slot = idx or 1, ts = OS.Epoch() }
  OS.Emit("NETWORKS_CHANGED")
end

TryJoinCurrent = function()
  ResetWalkIfFactionChanged()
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
  local cid = OS.GetChannelIdByName(name)
  if cid > 0 then
    activeChannelName, activeSlot, needsManualJoin = name, walkIdx, false
    ArmEchoWatch(name, walkIdx)
    OS.Emit("NETWORKS_CHANGED")
    return cid, name
  end
  local now = OS.Now()
  if now < nextJoinAt then
    ScheduleNextWalk()
    return 0, nil
  end
  nextJoinAt = now + JOIN_GAP
  cid = OS.JoinChan(name)
  if cid > 0 then
    activeChannelName, activeSlot, needsManualJoin = name, walkIdx, false
    ArmEchoWatch(name, walkIdx)
    OS.Emit("NETWORKS_CHANGED")
    return cid, name
  end
  needsManualJoin = true
  ScheduleNextWalk()
  return 0, nil
end

local function ActiveChannelId()
  ResetWalkIfFactionChanged()
  if channelLocked and activeChannelName and not skippedChannels[activeChannelName:lower()] then
    local cid = OS.GetChannelIdByName(activeChannelName)
    if cid > 0 then return cid, activeChannelName end
  end
  local list = PrimaryChannels()
  if not walkInitialized then return TryJoinCurrent() end
  for i = MAX_ROUNDS * #CHAN_WORDS, 1, -1 do
    local name = list[i]
    if not skippedChannels[name:lower()] then
      local cid = OS.GetChannelIdByName(name)
      if cid > 0 then
        activeChannelName, activeSlot, walkIdx, needsManualJoin = name, i, i, false
        return cid, name
      end
    end
  end
  if list[#list] and not skippedChannels[list[#list]:lower()] then
    local cid = OS.GetChannelIdByName(list[#list])
    if cid > 0 then
      activeChannelName, activeSlot, walkIdx, needsManualJoin = list[#list], #list, #list, false
      return cid, list[#list]
    end
  end
  return TryJoinCurrent()
end

function Bridge.ActiveChannelName()
  ResetWalkIfFactionChanged()
  if activeChannelName and activeChannelName ~= "" then return activeChannelName end
  local list = PrimaryChannels()
  for i = MAX_ROUNDS * #CHAN_WORDS, 1, -1 do
    if not skippedChannels[list[i]:lower()] and OS.GetChannelIdByName(list[i]) > 0 then return list[i] end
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
    lastChannelSentAt = lastChannelSentAt,
  }
end

local function IncStat(key)
  OS.EnsureDB()
  OS.db.stats[key] = (OS.db.stats[key] or 0) + 1
end

local function Encode(kind, fields)
  local parts = { kind, tostring(OS.PROTO) }
  for i = 1, #fields do parts[i + 2] = OS.Sanitize(fields[i], 48) end
  local msg = table.concat(parts, "~")
  -- Trim f[23] note (parts[25]) first so trailing fields (f[26]/f[29]/f[32]/f[34]) survive.
  if #msg > 250 and kind == "D" and parts[25] and parts[25] ~= "" then
    local excess, noteLen = #msg - 250, #parts[25]
    parts[25] = (excess >= noteLen) and "" or OS.TruncUtf8(parts[25], noteLen - excess)
    msg = table.concat(parts, "~")
  end
  if #msg > 250 then msg = OS.TruncUtf8(msg, 250) end
  return msg
end

local function SendChannel(kind, fields)
  if not hostRef or not hostRef.IsEnabled(Bridge.id) then return false end
  local cid = ActiveChannelId()
  if cid <= 0 then return false end
  local ok, err = OS.ChannelOutbox.Enqueue(Bridge.prefix, kind, Encode(kind, fields), "CHANNEL", cid)
  if ok then
    Bridge.stats.tx = Bridge.stats.tx + 1
    lastChannelSentAt = OS.Now()
  end
  return ok, err
end

local function SendWhisper(target, kind, fields)
  if not hostRef or not hostRef.IsEnabled(Bridge.id) then return false, "disabled" end
  local clean = OS.CleanName(target)
  if clean == "" then return false, "target" end
  local ok, err = OS.SendAddonMsg(Bridge.prefix, Encode(kind, fields), "WHISPER", clean)
  if ok then Bridge.stats.tx = Bridge.stats.tx + 1 end
  return ok, err
end

function Bridge:Init(host)
  hostRef = host
  OS.RegisterPrefix(Bridge.prefix)
end

function Bridge:SetEnabled(on)
  if on then
    OS.RegisterPrefix(Bridge.prefix)
    walkIdx, walkInitialized, walkWrapped = 1, false, false
    activeChannelName, activeSlot, lastAttemptedChannel, pingedSlot = nil, nil, nil, nil
    channelLocked, needsManualJoin, skippedChannels, nextJoinAt = false, false, {}, 0
    local cid = TryJoinCurrent()
    if cid > 0 and not channelLocked and pingedSlot ~= activeSlot then
      pingedSlot = activeSlot
      self:Ping()
    end
  else
    CancelWalkTimer()
    CancelEchoTimer()
    CancelPendingQReply()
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
  local avg = math.floor(OS.Num(shift.avgSummon, 0))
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
  if shift.seats ~= nil and not OS.IsSecret(shift.seats) then
    local sn = tonumber(shift.seats)
    if sn ~= nil and sn == sn then f[9] = tostring(math.max(0, math.floor(sn))) end
  end
  f[10] = OS.Str(shift.faction, OS.PlayerFaction())
  f[11] = OS.VERSION
  f[13] = tostring(math.max(0, math.floor(OS.Num(shift.queue, 0))))
  f[14] = (lastOtherHeardAt > 0 and (OS.Now() - lastOtherHeardAt) <= 180) and "1" or ""
  f[15] = OS.Sanitize(shift.realm or OS.PlayerRealm(), 32)
  f[16] = "1"
  f[17] = ""
  f[21] = (avg >= 20 and avg <= 900) and tostring(avg) or ""
  f[23] = OS.Sanitize(shift.note or "", 48)
  f[25] = ""
  f[26] = tostring(order)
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
  return SendChannel("Q", { heardPeers and "1" or "", "", "", "", "", "", OS.VERSION })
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

  local isBroadcast = (kind == "D" or kind == "X" or kind == "Q")
  if (isBroadcast and ch ~= "CHANNEL" and ch ~= "WHISPER") or (not isBroadcast and ch ~= "WHISPER") then
    Bridge.stats.dropped = Bridge.stats.dropped + 1
    return
  end
  local isSelf = (OS.Key(who) == OS.Key(OS.PlayerName()))
  local cleanChan = (chanName ~= nil and not OS.IsSecret(chanName)) and OS.Str(chanName, ""):gsub("^%d+%.%s*", ""):match("^%s*(.-)%s*$") or ""
  local isWuberNet = (cleanChan:lower() == "wubernet")
  local isActiveChan = (cleanChan == "") or (activeChannelName and cleanChan:lower() == activeChannelName:lower())
  if ch == "CHANNEL" and (kind == "D" or kind == "Q") then
    if isSelf then
      if not isWuberNet and isActiveChan then lastOwnEchoAt = OS.Now() end
      if not isWuberNet then LockLiveChannel(chanName) end
    else
      if not isWuberNet and isActiveChan then lastOtherHeardAt = OS.Now() end
      heardPeers = true
    end
  elseif not isSelf then
    heardPeers = true
  end

  if kind == "D" then
    Bridge.stats.rx = Bridge.stats.rx + 1
    if ch == "CHANNEL" and not isWuberNet then LockLiveChannel(chanName) end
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

    local rawState = OS.Str(f[7], ""):lower()
    local state = VALID_STATES[rawState] and rawState or "paused"
    local seats = nil
    if f[9] ~= nil and f[9] ~= "" then
      local sn = tonumber(f[9])
      if sn ~= nil and sn == sn then seats = math.max(0, math.floor(sn)) end
    end
    local mapID = (f[2] and f[2] ~= "") and math.floor(OS.Num(f[2], 0)) or 0
    local x = (mapID > 0 and f[3] and f[3] ~= "") and (OS.Num(f[3], 0) / 1000) or 0
    local y = (mapID > 0 and f[4] and f[4] ~= "") and (OS.Num(f[4], 0) / 1000) or 0
    local avgRaw = math.floor(OS.Num(f[21], 0))
    local avgSummon = (avgRaw >= 20 and avgRaw <= 900) and avgRaw or 0
    local team = nil
    if f[8] and f[8] ~= "" then
      local tn = tonumber(f[8])
      if tn ~= nil and tn == tn and tn > 0 then team = math.floor(tn) end
    end
    local danger = OS.Sanitize(f[18] or "", 16)
    if danger == "" then danger = nil end
    local guildHouse = nil
    if f[31] and f[31] ~= "" then
      local gh = OS.Str(f[31], ""):lower()
      if gh == "1" or gh == "true" or gh == "yes" then guildHouse = true
      elseif gh == "0" or gh == "false" or gh == "no" then guildHouse = false
      else guildHouse = OS.Sanitize(f[31], 32) end
    end
    if f[33] and f[33] ~= "" then
      local wh = tonumber(f[33])
      if wh ~= nil and wh == wh then Bridge.lastWuberHour = math.floor(wh) end
    end

    hostRef.ReportDriver(Bridge.id, {
      name = who, rawName = rawSender, dest = f[1] or "",
      mapID = mapID, x = x, y = y, price = OS.Num(f[5], 0), state = state,
      seats = seats, team = team, faction = f[10] or "", version = f[11] or "",
      queue = OS.Num(f[13], 0), realm = f[15] or "", danger = danger,
      avgSummon = avgSummon, note = f[23] or "", guildHouse = guildHouse, readOnly = false,
    })
  elseif kind == "X" then
    Bridge.stats.rx = Bridge.stats.rx + 1
    hostRef.RemoveDriver(Bridge.id, who)
  elseif kind == "Q" then
    Bridge.stats.rx = Bridge.stats.rx + 1
    if ch == "CHANNEL" then LockLiveChannel(chanName) end
    if f[3] and f[3] ~= "" and f[3] ~= "0" then
      Bridge.stats.ignoredFlags = Bridge.stats.ignoredFlags + 1
      IncStat("ignoredVigFlags")
    end
    if OS.Driver and OS.Driver.IsBroadcasting and OS.Driver.IsBroadcasting() then
      if not isSelf and OS.Driver.NoteRiderAsk then OS.Driver.NoteRiderAsk() end
      local sh = OS.Driver.GetShift()
      if ch == "WHISPER" then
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
          if not hostRef or not hostRef.IsEnabled(Bridge.id) then return end
          if OS.Driver and OS.Driver.IsBroadcasting and OS.Driver.IsBroadcasting()
            and (OS.Now() - lastBroadcastAt) >= Q_QUIET then
            Bridge:BroadcastShift(OS.Driver.GetShift())
          end
        end)
      end
    end
  elseif ch == "WHISPER" then
    local reqId = f[1]
    if not IsValidReqId(reqId) then Bridge.stats.dropped = Bridge.stats.dropped + 1; return end
    Bridge.stats.rx = Bridge.stats.rx + 1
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
      Bridge.stats.dropped = Bridge.stats.dropped + 1
    end
  end
end

local function HandleChannelNotice(_, noticeType, _, _, channelString, _, _, _, _, channelBaseName)
  if not hostRef or not hostRef.IsEnabled(Bridge.id) then return end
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
    activeChannelName, activeSlot, walkIdx, walkInitialized, needsManualJoin = list[matchIdx], matchIdx, matchIdx, true, false
    skippedChannels[lower] = nil
    CancelWalkTimer()
    if not channelLocked then
      ArmEchoWatch(activeChannelName, matchIdx)
      if pingedSlot ~= matchIdx then
        pingedSlot = matchIdx
        Bridge:Ping()
      end
    end
    OS.Emit("NETWORKS_CHANGED")
    return
  end
  AdvanceFromSlot(list[matchIdx], matchIdx, notice ~= "YOU_LEFT")
end

Bridge.PrimaryChannels = PrimaryChannels
Bridge.Encode = Encode

OS.RegisterEvent("CHAT_MSG_ADDON", function(_, prefix, message, dist, sender, _, _, _, chanName)
  if OS.Str(prefix, "") == Bridge.prefix then Bridge.HandleMessage(message, dist, sender, chanName) end
end)

OS.RegisterEvent("CHAT_MSG_CHANNEL_NOTICE", HandleChannelNotice)

OS.RegisterEvent("PLAYER_LOGIN", function()
  if OS.AdapterHost and OS.AdapterHost.IsEnabled(Bridge.id) then
    local cid = TryJoinCurrent()
    if cid > 0 and not channelLocked and pingedSlot ~= activeSlot then
      pingedSlot = activeSlot
      Bridge:Ping()
    end
  end
end)

OS.AdapterHost.Register(Bridge)
