-- OpenSummon: Adapters/Native.lua
local _, OS = ...
local stats = { rx = 0, tx = 0, dropped = 0 }
local Native = {
  id = "native",
  label = "OpenSummon (OPENSUM)",
  prefix = "OPENSUM",
  enabledDefault = true,
  readOnly = false,
  stats = stats,
}

local floor, max, min = math.floor, math.max, math.min
local hostRef = nil
local Q_QUIET, BOUNTY_MAX_COPPER = 15, 500000
local lastBroadcastAt, pendingQReply = -Q_QUIET, nil
local lastQueuePos, whisperQAt = {}, {}
local lastOwnEchoAt, lastOtherHeardAt, lastGlobalWhisperQAt = 0, 0, -999
local pendingJoin, loginDeferred, loginJoinTimer = false, false, nil
local VALID_STATES = { open = true, busy = true, paused = true, offline = true }

local function Enabled() return hostRef and hostRef.IsEnabled(Native.id) or false end
local function IsBcast() return OS.Driver and OS.Driver.IsBroadcasting and OS.Driver.IsBroadcasting() or false end
local function Drop() stats.dropped = stats.dropped + 1 end
local function ChanName() return OS.PlayerFaction() == "A" and "OpenSummonA" or "OpenSummonH" end

function Native.ResetReachProofs()
  lastOwnEchoAt, lastOtherHeardAt = 0, 0
end

local function IsValidReqId(id)
  return type(id) == "string" and #id == 6 and id:find("^[A-Za-z]+$") ~= nil
end

local function CancelPendingQReply()
  if pendingQReply then pendingQReply.Cancel(); pendingQReply = nil end
end

local function CancelLoginJoin()
  pendingJoin, loginDeferred = false, false
  if loginJoinTimer then loginJoinTimer.Cancel(); loginJoinTimer = nil end
end

local function IsLoginChanReady()
  if type(GetChannelName) ~= "function" then return true end
  local ok, id = pcall(GetChannelName, 1)
  return ok and not OS.IsSecret(id) and type(id) == "number" and id > 0
end

local function IsJoinBlocked()
  if OS.IsRestricted() then return true end
  if type(IsInInstance) == "function" then
    local ok, inI, it = pcall(IsInInstance)
    if ok and not OS.IsSecret(inI) and inI and not OS.IsSecret(it) and (it == "pvp" or it == "arena") then return true end
  end
  return false
end

local function TryJoinChannel()
  if OS.IsTestMode() or not Enabled() then CancelLoginJoin(); return 0 end
  local cn = ChanName()
  local cid = OS.GetChannelIdByName(cn)
  if cid > 0 then CancelLoginJoin(); return cid end
  if IsJoinBlocked() then pendingJoin = true; return 0 end
  CancelLoginJoin()
  return OS.JoinChan(cn)
end

local function Encode(kind, fields)
  local parts = { kind, tostring(OS.PROTO) }
  for i = 1, #fields do parts[i + 2] = OS.Sanitize(fields[i], 64) end
  local msg = table.concat(parts, "~")
  if #msg > 250 and kind == "D" and parts[13] and parts[13] ~= "" then
    local excess, noteLen = #msg - 250, #parts[13]
    parts[13] = (excess >= noteLen) and "" or OS.TruncUtf8(parts[13], noteLen - excess)
    msg = table.concat(parts, "~")
  end
  return #msg > 250 and OS.TruncUtf8(msg, 250) or msg
end

local function SendChannel(kind, fields)
  if not Enabled() then return false end
  if OS.IsTestMode() then return true, "test_mode" end
  local cn = ChanName()
  local cid = OS.GetChannelIdByName(cn)
  if cid <= 0 then
    if IsJoinBlocked() then return false, "restricted" end
    cid = OS.JoinChan(cn)
  end
  if cid <= 0 then return false end
  local ok, err = OS.ChannelOutbox.Enqueue(Native.prefix, kind, Encode(kind, fields), "CHANNEL", cid, cn)
  if ok then stats.tx = stats.tx + 1 end
  return ok, err
end

local function SendWhisper(target, kind, fields)
  if not Enabled() then return false, "disabled" end
  if OS.IsTestMode() then return true, "test_mode" end
  local clean = OS.CleanName(target)
  if clean == "" then return false, "target" end
  local ok, err = OS.SendAddonMsg(Native.prefix, Encode(kind, fields), "WHISPER", clean)
  if ok then stats.tx = stats.tx + 1 end
  return ok, err
end

function Native:Init(host)
  hostRef = host
  OS.RegisterPrefix(Native.prefix)
end

function Native:SetEnabled(on)
  if on then
    OS.RegisterPrefix(Native.prefix)
    if not OS.IsTestMode() and TryJoinChannel() > 0 then self:Ping() end
  else
    CancelLoginJoin()
    CancelPendingQReply()
  end
end

local function BuildShiftFields(shift)
  shift = type(shift) == "table" and shift or {}
  local mapID = floor(OS.Num(shift.mapID, 0))
  local sx, sy = OS.Num(shift.x, 0), OS.Num(shift.y, 0)
  if mapID <= 0 and shift.mapID == nil and OS.Places and type(OS.Places.Coords) == "function" then
    mapID, sx, sy = OS.Places.Coords()
  end
  local fMap, fX, fY = "", "", ""
  if mapID > 0 then fMap, fX, fY = tostring(mapID), tostring(floor(sx * 1000 + 0.5)), tostring(floor(sy * 1000 + 0.5)) end
  local rawState = OS.Str(shift.state, "open"):lower()
  local sn = OS.OptNum(shift.seats)
  local cls, lvl = OS.PlayerClassAndLevel()
  local wl = cls == "WARLOCK" and lvl >= 20
  return {
    shift.dest or "", fMap, fX, fY,
    max(0, floor(OS.Num(shift.price, 0))),
    VALID_STATES[rawState] and rawState or "paused",
    sn ~= nil and tostring(max(0, floor(sn))) or "",
    max(0, floor(OS.Num(shift.queue, 0))),
    shift.faction or OS.PlayerFaction(), OS.VERSION, shift.note or "", "",
    OS.Sanitize(shift.realm or OS.PlayerRealm(), 32),
    (shift.quickRide == true and wl) and "1" or "",
    wl and ("WL:" .. tostring(lvl)) or "",
  }
end

function Native:BroadcastShift(shift)
  local ok, sent = SendChannel("D", BuildShiftFields(shift))
  if ok and (sent == "test_mode" or (type(sent) == "number" and sent > 0)) then lastBroadcastAt = OS.Now() end
  return ok, sent
end

function Native:CloseShift(shift)
  CancelPendingQReply()
  lastQueuePos = {}
  return SendChannel("X", { shift and shift.dest or "" })
end

function Native:BroadcastBounty(place, copper, minsLeft)
  if not Enabled() then return false, "disabled" end
  if OS.IsTestMode() then return true, "test_mode" end
  local cleanPlace = OS.Sanitize(place, 32)
  if cleanPlace == "" then return false, "invalid_place" end
  return SendChannel("W", {
    cleanPlace,
    tostring(max(0, floor(OS.Num(copper, 0)))),
    OS.PlayerFaction() == "A" and "A" or "H",
    tostring(max(1, min(60, floor(OS.Num(minsLeft, 30))))),
  })
end

function Native:Ping() return SendChannel("Q", { OS.PlayerFaction(), OS.VERSION }) end
function Native:SendRequest(target, req)
  return SendWhisper(target, "R", { req.id, req.dest or "", req.price or 0, req.note or "", OS.VERSION, req.isQuickRide and "qr" or "" })
end
function Native:SendAccept(target, reqId, price, eta) return SendWhisper(target, "A", { reqId, price or 0, eta or 0 }) end
function Native:SendDecline(target, reqId, reason)
  if reqId then lastQueuePos[OS.Str(reqId, "")] = nil end
  return SendWhisper(target, "N", { reqId, reason or "busy" })
end
function Native:SendCancel(target, reqId)
  if reqId then lastQueuePos[OS.Str(reqId, "")] = nil end
  return SendWhisper(target, "C", { reqId })
end
function Native:SendQueuePos(target, reqId, pos, eta)
  local id, p = OS.Str(reqId, ""), floor(OS.Num(pos, 0))
  if id ~= "" and lastQueuePos[id] == p then return true end
  local ok, err = SendWhisper(target, "P", { reqId, p, floor(OS.Num(eta, 0)) })
  if ok and id ~= "" then lastQueuePos[id] = p end
  return ok, err
end
function Native:SendStage(target, reqId, stage, payee, crew)
  local st = OS.Str(stage, "invited"):lower()
  if st == "done" and reqId then lastQueuePos[OS.Str(reqId, "")] = nil end
  local fields = { reqId, st }
  if payee or (type(crew) == "table" and #crew > 0) then
    fields[3] = OS.Sanitize(payee or "", 32)
    if type(crew) == "table" then
      for i = 1, min(6, #crew) do fields[3 + i] = OS.Sanitize(crew[i], 32) end
    end
  end
  return SendWhisper(target, "S", fields)
end
function Native:SendLanded(target, reqId) return SendWhisper(target, "L", { reqId }) end
function Native:SendSummonAccepted(target, reqId) return SendWhisper(target, "Y", { reqId }) end

function Native:Stats()
  return { rx = stats.rx, tx = stats.tx, dropped = stats.dropped, seen = hostRef and hostRef.GetSightingCount(Native.id) or 0 }
end

function Native.ReachFacts()
  local cn = ChanName()
  return {
    enabled = Enabled(), channel = cn, joined = OS.GetChannelIdByName(cn) > 0,
    lastOwnEchoAt = lastOwnEchoAt, lastOtherHeardAt = lastOtherHeardAt,
  }
end

local function EmitRide(ev)
  stats.rx = stats.rx + 1
  hostRef.OnRideEvent(Native.id, ev)
end

function Native.HandleMessage(message, dist, sender, chanName)
  if not Enabled() then return end
  local msg = OS.Str(message, "")
  if msg == "" then return end
  local parts = OS.Split(msg, "~")
  local kind, proto = parts[1], OS.Num(parts[2], 0)
  if not kind or proto ~= OS.PROTO then Drop(); return end

  local rawSender = OS.FullName(sender)
  local who, ch = OS.CleanName(rawSender), OS.Str(dist, ""):upper()
  if who == "" then Drop(); return end

  local isB = (kind == "D" or kind == "X" or kind == "Q" or kind == "W")
  if (isB and ch ~= "CHANNEL" and ch ~= "WHISPER") or (not isB and ch ~= "WHISPER") then Drop(); return end

  if ch == "CHANNEL" then
    local chanStr = (chanName ~= nil and not OS.IsSecret(chanName)) and OS.Str(chanName, ""):gsub("^%d+%.%s*", ""):match("^%s*(.-)%s*$"):lower() or ""
    if chanStr ~= "" and chanStr ~= ChanName():lower() then Drop(); return end
  end

  local isSelf = (OS.Key(who) == OS.Key(OS.PlayerName()))
  if ch == "CHANNEL" and (kind == "D" or kind == "Q" or kind == "W") then
    local now = OS.Now()
    local stale = isSelf and (lastOwnEchoAt <= 0 or (now - lastOwnEchoAt) > 600) or (not isSelf and (lastOtherHeardAt <= 0 or (now - lastOtherHeardAt) > 300))
    if isSelf then lastOwnEchoAt = now else lastOtherHeardAt = now end
    if stale then OS.Emit("NETWORKS_CHANGED") end
  end

  if kind == "D" then
    stats.rx = stats.rx + 1
    local mapID = (parts[4] and parts[4] ~= "") and floor(OS.Num(parts[4], 0)) or 0
    local x = (mapID > 0 and parts[5] and parts[5] ~= "") and (OS.Num(parts[5], 0) / 1000) or 0
    local y = (mapID > 0 and parts[6] and parts[6] ~= "") and (OS.Num(parts[6], 0) / 1000) or 0
    local rawState = OS.Str(parts[8], ""):lower()
    local sn = (parts[9] and parts[9] ~= "") and OS.OptNum(parts[9]) or nil
    local lstr = type(parts[17]) == "string" and parts[17]:match("^WL:(%d+)$") or nil
    local wlLvl = lstr and floor(OS.Num(lstr, 0)) or nil
    hostRef.ReportDriver(Native.id, {
      name = who, rawName = rawSender, dest = parts[3] or "",
      mapID = mapID, x = x, y = y, price = OS.Num(parts[7], 0),
      state = VALID_STATES[rawState] and rawState or "paused",
      seats = sn ~= nil and max(0, floor(sn)) or nil,
      queue = OS.Num(parts[10], 0), faction = parts[11] or "", note = parts[13] or "",
      quickRide = (parts[16] == "1" and wlLvl ~= nil and wlLvl >= 20),
      driverClass = wlLvl and "WARLOCK" or "", driverLevel = wlLvl or 0, readOnly = false,
    })
  elseif kind == "X" then
    stats.rx = stats.rx + 1
    hostRef.RemoveDriver(Native.id, who)
  elseif kind == "W" then
    local fac = OS.Str(parts[5], ""):upper():sub(1, 1)
    if (fac ~= "H" and fac ~= "A") or fac ~= OS.PlayerFaction() then Drop(); return end
    local place, rawCopper = OS.Sanitize(parts[3] or "", 32), OS.OptNum(parts[4])
    if place == "" or rawCopper == nil or rawCopper < 0 or rawCopper > BOUNTY_MAX_COPPER then Drop(); return end
    if isSelf then return end
    if OS.Block and OS.Block.IsBlocked(rawSender, "rider") then Drop(); return end
    stats.rx = stats.rx + 1
  elseif kind == "Q" then
    stats.rx = stats.rx + 1
    if OS.IsTestMode() or not IsBcast() then return end
    if ch == "WHISPER" then
      if not isSelf and not (OS.Block and OS.Block.IsBlocked(rawSender, "rider")) then
        if OS.Driver.NoteRiderAsk then OS.Driver.NoteRiderAsk() end
        local wk, nowT = OS.Key(who), OS.Now()
        for k, ts in pairs(whisperQAt) do if (nowT - ts) >= 60 then whisperQAt[k] = nil end end
        if wk ~= "" and (nowT - (whisperQAt[wk] or -999)) >= 10 and (nowT - lastGlobalWhisperQAt) >= 2 then
          if SendWhisper(rawSender, "D", BuildShiftFields(OS.Driver.GetShift())) then
            whisperQAt[wk], lastGlobalWhisperQAt = nowT, nowT
          end
        end
      end
    elseif not isSelf and (OS.Now() - lastBroadcastAt) >= Q_QUIET and not pendingQReply then
      pendingQReply = OS.After(0.5 + math.random() * 2.5, function()
        pendingQReply = nil
        if Enabled() and IsBcast() and (OS.Now() - lastBroadcastAt) >= Q_QUIET then
          Native:BroadcastShift(OS.Driver.GetShift())
        end
      end)
    end
  elseif ch == "WHISPER" then
    local reqId = parts[3]
    if not IsValidReqId(reqId) then Drop(); return end
    if kind == "R" then
      stats.rx = stats.rx + 1
      hostRef.OnIncomingRequest(Native.id, {
        id = reqId, rider = who, rawRider = rawSender, dest = parts[4] or "",
        price = OS.Num(parts[5], 0), note = parts[6] or "", version = parts[7] or "",
        isQuickRide = (parts[8] == "qr"),
      })
    elseif kind == "A" then
      EmitRide({ kind = "A", id = reqId, from = who, price = OS.Num(parts[4], 0), eta = OS.Num(parts[5], 0) })
    elseif kind == "N" then
      local r = OS.Sanitize(parts[4] or "", 32)
      EmitRide({ kind = "N", id = reqId, from = who, reason = r ~= "" and r or "busy" })
    elseif kind == "C" then
      lastQueuePos[reqId] = nil
      EmitRide({ kind = "C", id = reqId, from = who })
    elseif kind == "P" then
      EmitRide({ kind = "P", id = reqId, from = who, pos = OS.Num(parts[4], 0), eta = OS.Num(parts[5], 0) })
    elseif kind == "S" then
      local p5 = parts[5] and OS.CleanName(parts[5]) or ""
      local crew = {}
      for i = 6, 11 do
        if parts[i] and parts[i] ~= "" then
          local cn = OS.CleanName(parts[i])
          if cn ~= "" then crew[#crew + 1] = cn end
        end
      end
      EmitRide({ kind = "S", id = reqId, from = who, stage = parts[4] or "", payee = p5 ~= "" and p5 or nil, crew = #crew > 0 and crew or nil })
    elseif kind == "L" or kind == "Y" then
      EmitRide({ kind = kind, id = reqId, from = who })
    elseif kind == "T" then
      return
    else
      Drop()
    end
  end
end

OS.RegisterEvent("CHAT_MSG_ADDON", function(_, prefix, message, dist, sender, _, _, _, chanName)
  if OS.Str(prefix, "") == Native.prefix then Native.HandleMessage(message, dist, sender, chanName) end
end)

local function RetryDeferredJoin()
  if OS.IsTestMode() or not Enabled() then return end
  if loginDeferred then
    if not IsLoginChanReady() then return end
    loginDeferred = false
    if loginJoinTimer then loginJoinTimer.Cancel(); loginJoinTimer = nil end
    if TryJoinChannel() > 0 then OS.Emit("NETWORKS_CHANGED") end
    return
  end
  if pendingJoin and TryJoinChannel() > 0 then OS.Emit("NETWORKS_CHANGED") end
end

OS.RegisterEvent("CHAT_MSG_CHANNEL_NOTICE", function(_, noticeType, _, _, channelString, _, _, _, _, channelBaseName)
  if OS.IsTestMode() or not Enabled() then return end
  local nt = OS.Str(noticeType, ""):upper()
  if nt ~= "YOU_JOINED" and nt ~= "YOU_CHANGED" and nt ~= "YOU_LEFT" then return end
  local cname = OS.Str(channelBaseName, "")
  if cname == "" then cname = OS.Str(channelString, ""):gsub("^%d+%.%s*", "") end
  cname = (cname:match("^%s*(.-)%s*$") or ""):lower()
  local exp = ChanName():lower()
  if nt == "YOU_JOINED" and (loginDeferred or pendingJoin) and cname ~= exp then RetryDeferredJoin() end
  if cname ~= "" and cname == exp then
    if nt == "YOU_JOINED" then
      CancelLoginJoin()
      Native:Ping()
      if IsBcast() then Native:BroadcastShift(OS.Driver.GetShift()) end
    end
    OS.Emit("NETWORKS_CHANGED")
  end
end)

OS.RegisterEvent("PLAYER_REGEN_ENABLED", RetryDeferredJoin)
OS.RegisterEvent("ZONE_CHANGED_NEW_AREA", RetryDeferredJoin)

OS.RegisterEvent("PLAYER_LOGIN", function()
  if OS.IsTestMode() or not Enabled() then return end
  local cn = ChanName()
  if OS.GetChannelIdByName(cn) > 0 then
    if not IsJoinBlocked() then Native:Ping() end
    return
  end
  if IsLoginChanReady() then
    TryJoinChannel()
  else
    loginDeferred = true
    if not loginJoinTimer then
      loginJoinTimer = OS.After(8, function()
        loginJoinTimer = nil
        if loginDeferred then
          loginDeferred = false
          if TryJoinChannel() > 0 then OS.Emit("NETWORKS_CHANGED") end
        end
      end)
    end
  end
end)

OS.AdapterHost.Register(Native)
