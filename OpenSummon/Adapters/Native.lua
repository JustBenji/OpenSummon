-- OpenSummon: Adapters/Native.lua
-- Clean-room open OPENSUM v1 protocol adapter (equal wire weight for all peers).

local _, OS = ...
local Native = {
  id = "native",
  label = "OpenSummon (OPENSUM)",
  prefix = "OPENSUM",
  enabledDefault = true,
  readOnly = false,
  stats = { rx = 0, tx = 0, dropped = 0 },
}

local hostRef = nil
local channelName = "OpenSummonH"
local Q_QUIET, BOUNTY_MAX_COPPER = 15, 500000
local lastBroadcastAt = -Q_QUIET
local pendingQReply = nil
local lastQueuePos = {}
local lastOwnEchoAt, lastOtherHeardAt, lastGlobalWhisperQAt = 0, 0, -999
local whisperQAt = {}
local VALID_STATES = { open = true, busy = true, paused = true, offline = true }

local function IsTestMode()
  return type(OS.IsTestMode) == "function" and OS.IsTestMode() == true
end

function Native.ResetReachProofs()
  lastOwnEchoAt, lastOtherHeardAt = 0, 0
end

local function IsValidReqId(id)
  return type(id) == "string" and #id == 6
    and id:match("^[A-Za-z][A-Za-z][A-Za-z][A-Za-z][A-Za-z][A-Za-z]$") ~= nil
end

local function ChannelForFaction()
  return OS.PlayerFaction() == "A" and "OpenSummonA" or "OpenSummonH"
end

local function CancelPendingQReply()
  if pendingQReply then pendingQReply.Cancel(); pendingQReply = nil end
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
  if #msg > 250 then msg = OS.TruncUtf8(msg, 250) end
  return msg
end

local function SendChannel(kind, fields)
  if not hostRef or not hostRef.IsEnabled(Native.id) then return false end
  if IsTestMode() then return true, "test_mode" end
  channelName = ChannelForFaction()
  local cid = OS.GetChannelIdByName(channelName)
  if cid <= 0 then cid = OS.JoinChan(channelName) end
  if cid <= 0 then return false end
  local ok, err = OS.ChannelOutbox.Enqueue(Native.prefix, kind, Encode(kind, fields), "CHANNEL", cid)
  if ok then Native.stats.tx = Native.stats.tx + 1 end
  return ok, err
end

local function SendWhisper(target, kind, fields)
  if not hostRef or not hostRef.IsEnabled(Native.id) then return false, "disabled" end
  if IsTestMode() then return true, "test_mode" end
  local clean = OS.CleanName(target)
  if clean == "" then return false, "target" end
  local ok, err = OS.SendAddonMsg(Native.prefix, Encode(kind, fields), "WHISPER", clean)
  if ok then Native.stats.tx = Native.stats.tx + 1 end
  return ok, err
end

function Native:Init(host)
  hostRef = host
  OS.RegisterPrefix(Native.prefix)
  channelName = ChannelForFaction()
end

function Native:SetEnabled(on)
  if on then
    OS.RegisterPrefix(Native.prefix)
    channelName = ChannelForFaction()
    if not IsTestMode() then
      OS.JoinChan(channelName)
      self:Ping()
    end
  else
    CancelPendingQReply()
  end
end

local function BuildShiftFields(shift)
  shift = type(shift) == "table" and shift or {}
  local mapID = math.floor(OS.Num(shift.mapID, 0))
  local sx, sy = OS.Num(shift.x, 0), OS.Num(shift.y, 0)
  if mapID <= 0 and shift.mapID == nil and OS.Places and type(OS.Places.Coords) == "function" then
    mapID, sx, sy = OS.Places.Coords()
  end
  local fMap, fX, fY = "", "", ""
  if mapID > 0 then
    fMap = tostring(mapID)
    fX = tostring(math.floor(sx * 1000 + 0.5))
    fY = tostring(math.floor(sy * 1000 + 0.5))
  end
  local rawState = OS.Str(shift.state, "open"):lower()
  local state = VALID_STATES[rawState] and rawState or "paused"
  local seatsField = ""
  local sn = OS.OptNum(shift.seats)
  if sn ~= nil then seatsField = tostring(math.max(0, math.floor(sn))) end
  local cls, lvl = OS.PlayerClassAndLevel()
  local qrOk = (shift.quickRide == true and cls == "WARLOCK" and lvl >= 20)
  return {
    shift.dest or "", fMap, fX, fY,
    math.max(0, math.floor(OS.Num(shift.price, 0))),
    state, seatsField, math.max(0, math.floor(OS.Num(shift.queue, 0))),
    shift.faction or OS.PlayerFaction(), OS.VERSION, shift.note or "", "",
    OS.Sanitize(shift.realm or OS.PlayerRealm(), 32),
    qrOk and "1" or "",
    (cls == "WARLOCK" and lvl >= 20) and ("WL:" .. tostring(lvl)) or "",
  }
end

function Native:BroadcastShift(shift)
  local ok, err = SendChannel("D", BuildShiftFields(shift))
  if ok then lastBroadcastAt = OS.Now() end
  return ok, err
end

function Native:CloseShift(shift)
  CancelPendingQReply()
  lastQueuePos = {}
  return SendChannel("X", { shift and shift.dest or "" })
end

function Native:BroadcastBounty(place, copper, minsLeft)
  if not hostRef or not hostRef.IsEnabled(Native.id) then return false, "disabled" end
  if IsTestMode() then return true, "test_mode" end
  local cleanPlace = OS.Sanitize(place, 32)
  if cleanPlace == "" then return false, "invalid_place" end
  local c = math.max(0, math.floor(OS.Num(copper, 0)))
  local fac = OS.PlayerFaction() == "A" and "A" or "H"
  local mins = math.max(1, math.min(60, math.floor(OS.Num(minsLeft, 30))))
  return SendChannel("W", { cleanPlace, tostring(c), fac, tostring(mins) })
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
  local id, p = OS.Str(reqId, ""), math.floor(OS.Num(pos, 0))
  if id ~= "" and lastQueuePos[id] == p then return true end
  local ok, err = SendWhisper(target, "P", { reqId, p, math.floor(OS.Num(eta, 0)) })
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
      for i = 1, math.min(6, #crew) do fields[3 + i] = OS.Sanitize(crew[i], 32) end
    end
  end
  return SendWhisper(target, "S", fields)
end
function Native:SendLanded(target, reqId) return SendWhisper(target, "L", { reqId }) end
function Native:SendSummonAccepted(target, reqId) return SendWhisper(target, "Y", { reqId }) end
function Native:SendRating(target, reqId, stars)
  local st = math.max(1, math.min(5, math.floor(OS.Num(stars, 0))))
  return SendWhisper(target, "T", { reqId, tostring(st) })
end

function Native:Stats()
  return {
    rx = Native.stats.rx, tx = Native.stats.tx, dropped = Native.stats.dropped,
    seen = hostRef and hostRef.GetSightingCount(Native.id) or 0,
  }
end

function Native.ReachFacts()
  channelName = ChannelForFaction()
  local cid = OS.GetChannelIdByName(channelName)
  return {
    enabled = hostRef and hostRef.IsEnabled(Native.id) or false,
    channel = channelName,
    joined = cid > 0,
    lastOwnEchoAt = lastOwnEchoAt,
    lastOtherHeardAt = lastOtherHeardAt,
  }
end

function Native.HandleMessage(message, dist, sender, chanName)
  if not hostRef or not hostRef.IsEnabled(Native.id) then return end
  local msg = OS.Str(message, "")
  if msg == "" then return end
  local parts = OS.Split(msg, "~")
  local kind, proto = parts[1], OS.Num(parts[2], 0)
  if not kind or proto ~= OS.PROTO then Native.stats.dropped = Native.stats.dropped + 1; return end

  local rawSender = OS.FullName(sender)
  local who, ch = OS.CleanName(rawSender), OS.Str(dist, ""):upper()
  if who == "" then Native.stats.dropped = Native.stats.dropped + 1; return end

  local isBroadcast = (kind == "D" or kind == "X" or kind == "Q" or kind == "W")
  if (isBroadcast and ch ~= "CHANNEL" and ch ~= "WHISPER") or (not isBroadcast and ch ~= "WHISPER") then
    Native.stats.dropped = Native.stats.dropped + 1
    return
  end

  if ch == "CHANNEL" then
    local expectedChan = ChannelForFaction():lower()
    local chanStr = (chanName ~= nil and not OS.IsSecret(chanName)) and OS.Str(chanName, ""):gsub("^%d+%.%s*", ""):match("^%s*(.-)%s*$"):lower() or ""
    if chanStr ~= "" and chanStr ~= expectedChan then
      Native.stats.dropped = Native.stats.dropped + 1
      return
    end
  end

  local isSelf = (OS.Key(who) == OS.Key(OS.PlayerName()))
  if ch == "CHANNEL" and (kind == "D" or kind == "Q" or kind == "W") then
    if isSelf then lastOwnEchoAt = OS.Now() else lastOtherHeardAt = OS.Now() end
  end

  if kind == "D" then
    Native.stats.rx = Native.stats.rx + 1
    local mapID = (parts[4] and parts[4] ~= "") and math.floor(OS.Num(parts[4], 0)) or 0
    local x = (mapID > 0 and parts[5] and parts[5] ~= "") and (OS.Num(parts[5], 0) / 1000) or 0
    local y = (mapID > 0 and parts[6] and parts[6] ~= "") and (OS.Num(parts[6], 0) / 1000) or 0
    local rawState = OS.Str(parts[8], ""):lower()
    local state = VALID_STATES[rawState] and rawState or "paused"
    local seats = nil
    if parts[9] ~= nil and parts[9] ~= "" then
      local sn = OS.OptNum(parts[9])
      if sn ~= nil then seats = math.max(0, math.floor(sn)) end
    end
    local wlLvl = nil
    if type(parts[17]) == "string" then
      local lstr = parts[17]:match("^WL:(%d+)$")
      if lstr then wlLvl = math.floor(OS.Num(lstr, 0)) end
    end
    local isQr = (parts[16] == "1" and wlLvl ~= nil and wlLvl >= 20)
    hostRef.ReportDriver(Native.id, {
      name = who, rawName = rawSender, dest = parts[3] or "",
      mapID = mapID, x = x, y = y, price = OS.Num(parts[7], 0), state = state,
      seats = seats, queue = OS.Num(parts[10], 0), faction = parts[11] or "",
      version = parts[12] or "", note = parts[13] or "",
      realm = parts[15] or "", quickRide = isQr, driverClass = wlLvl and "WARLOCK" or "", driverLevel = wlLvl or 0,
      readOnly = false,
    })
  elseif kind == "X" then
    Native.stats.rx = Native.stats.rx + 1
    hostRef.RemoveDriver(Native.id, who)
  elseif kind == "W" then
    local fac = OS.Str(parts[5], ""):upper():sub(1, 1)
    if (fac ~= "H" and fac ~= "A") or fac ~= OS.PlayerFaction() then
      Native.stats.dropped = Native.stats.dropped + 1
      return
    end
    local place = OS.Sanitize(parts[3] or "", 32)
    local rawCopper = OS.OptNum(parts[4])
    if place == "" or rawCopper == nil or rawCopper < 0 or rawCopper > BOUNTY_MAX_COPPER then
      Native.stats.dropped = Native.stats.dropped + 1
      return
    end
    if isSelf then return end
    if OS.Block and OS.Block.IsBlocked(rawSender, "rider") then
      Native.stats.dropped = Native.stats.dropped + 1
      return
    end
    local copper = math.floor(rawCopper)
    local mins = math.max(1, math.min(60, math.floor(OS.Num(parts[6], 30))))
    Native.stats.rx = Native.stats.rx + 1
    hostRef.ReportDemand(Native.id, {
      place = place,
      copper = copper,
      sender = rawSender,
      minsLeft = mins,
      cancel = (copper == 0),
    })
  elseif kind == "Q" then
    Native.stats.rx = Native.stats.rx + 1
    if IsTestMode() then return end
    if OS.Driver and OS.Driver.IsBroadcasting and OS.Driver.IsBroadcasting() then
      if not isSelf and OS.Driver.NoteRiderAsk then OS.Driver.NoteRiderAsk() end
      if ch == "WHISPER" then
        if not isSelf and not (OS.Block and OS.Block.IsBlocked(rawSender, "rider")) then
          local wk = OS.Key(who)
          local nowT = OS.Now()
          for k, ts in pairs(whisperQAt) do if (nowT - ts) >= 60 then whisperQAt[k] = nil end end
          if wk ~= "" and (nowT - (whisperQAt[wk] or -999)) >= 10 and (nowT - lastGlobalWhisperQAt) >= 2 then
            local okSend = SendWhisper(rawSender, "D", BuildShiftFields(OS.Driver.GetShift()))
            if okSend then
              whisperQAt[wk] = nowT
              lastGlobalWhisperQAt = nowT
            end
          end
        end
      elseif (OS.Now() - lastBroadcastAt) >= Q_QUIET and not pendingQReply then
        pendingQReply = OS.After(0.5 + math.random() * 2.5, function()
          pendingQReply = nil
          if not hostRef or not hostRef.IsEnabled(Native.id) then return end
          if OS.Driver and OS.Driver.IsBroadcasting and OS.Driver.IsBroadcasting()
            and (OS.Now() - lastBroadcastAt) >= Q_QUIET then
            Native:BroadcastShift(OS.Driver.GetShift())
          end
        end)
      end
    end
  elseif ch == "WHISPER" then
    local reqId = parts[3]
    if not IsValidReqId(reqId) then Native.stats.dropped = Native.stats.dropped + 1; return end
    if kind == "R" then
      Native.stats.rx = Native.stats.rx + 1
      hostRef.OnIncomingRequest(Native.id, {
        id = reqId, rider = who, rawRider = rawSender, dest = parts[4] or "",
        price = OS.Num(parts[5], 0), note = parts[6] or "", version = parts[7] or "",
        isQuickRide = (parts[8] == "qr"),
      })
    elseif kind == "A" then
      Native.stats.rx = Native.stats.rx + 1
      hostRef.OnRideEvent(Native.id, { kind = "A", id = reqId, from = who, price = OS.Num(parts[4], 0), eta = OS.Num(parts[5], 0) })
    elseif kind == "N" then
      Native.stats.rx = Native.stats.rx + 1
      hostRef.OnRideEvent(Native.id, { kind = "N", id = reqId, from = who, reason = parts[4] or "busy" })
    elseif kind == "C" then
      Native.stats.rx = Native.stats.rx + 1
      lastQueuePos[reqId] = nil
      hostRef.OnRideEvent(Native.id, { kind = "C", id = reqId, from = who })
    elseif kind == "P" then
      Native.stats.rx = Native.stats.rx + 1
      hostRef.OnRideEvent(Native.id, { kind = "P", id = reqId, from = who, pos = OS.Num(parts[4], 0), eta = OS.Num(parts[5], 0) })
    elseif kind == "S" then
      Native.stats.rx = Native.stats.rx + 1
      local payee = (parts[5] and OS.CleanName(parts[5]) ~= "") and OS.CleanName(parts[5]) or nil
      local crew = {}
      for i = 6, 11 do
        if parts[i] and parts[i] ~= "" then
          local cn = OS.CleanName(parts[i])
          if cn ~= "" then crew[#crew + 1] = cn end
        end
      end
      hostRef.OnRideEvent(Native.id, {
        kind = "S", id = reqId, from = who, stage = parts[4] or "",
        payee = payee, crew = #crew > 0 and crew or nil,
      })
    elseif kind == "L" then
      Native.stats.rx = Native.stats.rx + 1
      hostRef.OnRideEvent(Native.id, { kind = "L", id = reqId, from = who })
    elseif kind == "Y" then
      Native.stats.rx = Native.stats.rx + 1
      hostRef.OnRideEvent(Native.id, { kind = "Y", id = reqId, from = who })
    elseif kind == "T" then
      Native.stats.rx = Native.stats.rx + 1
      hostRef.OnRideEvent(Native.id, { kind = "T", id = reqId, from = who, stars = math.floor(OS.Num(parts[4], 0)) })
    else
      Native.stats.dropped = Native.stats.dropped + 1
    end
  end
end

OS.RegisterEvent("CHAT_MSG_ADDON", function(_, prefix, message, dist, sender, _, _, _, chanName)
  if OS.Str(prefix, "") == Native.prefix then Native.HandleMessage(message, dist, sender, chanName) end
end)

OS.RegisterEvent("CHAT_MSG_CHANNEL_NOTICE", function(_, noticeType, _, _, channelString, _, _, _, _, channelBaseName)
  if IsTestMode() or not hostRef or not hostRef.IsEnabled(Native.id) then return end
  if OS.Str(noticeType, ""):upper() ~= "YOU_JOINED" then return end
  local cname = OS.Str(channelBaseName, "")
  if cname == "" then cname = OS.Str(channelString, ""):gsub("^%d+%.%s*", "") end
  cname = (cname:match("^%s*(.-)%s*$") or ""):lower()
  if cname ~= "" and cname == ChannelForFaction():lower() then
    Native:Ping()
  end
end)

OS.RegisterEvent("PLAYER_LOGIN", function()
  if not IsTestMode() and OS.AdapterHost and OS.AdapterHost.IsEnabled(Native.id) then OS.JoinChan(ChannelForFaction()) end
end)

OS.AdapterHost.Register(Native)
