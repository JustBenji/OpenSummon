-- OpenSummon: Adapters/Native.lua
local _, OS = ...
local stats = { rx = 0, tx = 0, dropped = 0 }
local Native = {
  id = "native", label = "OpenSummon (OPENSUM)", prefix = "OPENSUM",
  enabledDefault = true, readOnly = false, stats = stats,
}
local floor, max, min, type, pcall, pairs, tostring = math.floor, math.max, math.min, type, pcall, pairs, tostring
local Str, Num, OptNum, San, Key, Clean, IsSec = OS.Str, OS.Num, OS.OptNum, OS.Sanitize, OS.Key, OS.CleanName, OS.IsSecret
local hostRef, Q_QUIET, BOUNTY_MAX = nil, 15, 500000
local lastBroadcastAt, pendingQReply = -Q_QUIET, nil
local lastQueuePos, whisperQAt = {}, {}
local lastOwnEchoAt, lastOtherHeardAt, lastGlobalWhisperQAt = 0, 0, -999
local pendingJoin, loginDeferred, loginSettled, loginJoinTmr, loginSettleTmr = false, false, false, nil, nil
local refusedReason, refusedUntil, channelCapHit = nil, 0, false
local VALID_STATES = { open = true, busy = true, paused = true, offline = true }
local REFUSALS = {
  WRONG_PASSWORD = 600, CHANNEL_PASSWORD_REQUEST = 600, CHANNEL_FULL = 600,
  BANNED = 600, THROTTLED = 30, NOT_ALLOWED_IN_CHANNEL = 600, MUTED = 300, NO_CHAT_PERMISSION = 300,
}

local function IsFn(f) return type(f) == "function" end
local function Enabled() return hostRef and hostRef.IsEnabled(Native.id) or false end
local function IsBcast() return OS.Driver and OS.Driver.IsBroadcasting and OS.Driver.IsBroadcasting() or false end
local function Drop() stats.dropped = stats.dropped + 1 end
local function ClearT(t) if t then t.Cancel() end return nil end
local function HideChan(cn) if IsFn(OS.HideAddonChannel) then OS.HideAddonChannel(cn) end end
local function IsBlk(w, r) return OS.Block and OS.Block.IsBlocked(w, r or "any") or false end
local function CleanChan(s) return (Str(s, ""):gsub("^%d+%.%s*", ""):match("^%s*(.-)%s*$") or ""):lower() end
local function ChanName()
  local f = OS.PlayerFaction()
  return f == "A" and "OpenSummonA" or (f == "H" and "OpenSummonH" or "")
end

function Native.ResetReachProofs() lastOwnEchoAt, lastOtherHeardAt = 0, 0 end
local function ClearRefusal() refusedReason, refusedUntil, channelCapHit = nil, 0, false end
Native.ClearRefusal = ClearRefusal

local function IsRefused()
  if channelCapHit then return true, refusedReason or "CHANNEL_FULL" end
  if refusedUntil > 0 then
    if OS.Now() < refusedUntil then return true, refusedReason or "refused" end
    refusedReason, refusedUntil = nil, 0
  end
  return false, nil
end

local function IsValidReqId(id) return type(id) == "string" and #id == 6 and id:find("^[A-Za-z]+$") ~= nil end
local function CancelLoginJoin()
  pendingJoin, loginDeferred = false, false
  loginJoinTmr, loginSettleTmr = ClearT(loginJoinTmr), ClearT(loginSettleTmr)
end

local function IsLoginChanReady()
  if not IsFn(GetChannelName) then return true end
  local ok, id = pcall(GetChannelName, 1)
  return ok and not IsSec(id) and type(id) == "number" and id > 0
end

local function IsJoinBlocked()
  if OS.IsRestricted() then return true end
  local inI, it = OS.PlayerInInstance()
  return inI and (it == "pvp" or it == "arena") or false
end

local TryJoinChannel
local function FinishLoginJoin()
  if not loginDeferred then return end
  loginDeferred, loginSettled = false, true
  loginJoinTmr, loginSettleTmr = ClearT(loginJoinTmr), ClearT(loginSettleTmr)
  if TryJoinChannel() > 0 then OS.Emit("NETWORKS_CHANGED") end
end

local function ArmLoginFallback()
  loginDeferred = true
  if not loginJoinTmr then loginJoinTmr = OS.After(8, function() loginJoinTmr = nil; FinishLoginJoin() end) end
end

local function MarkCapHit()
  channelCapHit, refusedReason, refusedUntil = true, "CHANNEL_FULL", OS.Now() + 600
  if IsFn(OS.NoteChannelCapHit) then OS.NoteChannelCapHit() end
  OS.Emit("NETWORKS_CHANGED")
end

TryJoinChannel = function()
  if OS.IsTestMode() or not Enabled() then CancelLoginJoin(); return 0, "disabled" end
  local cn = ChanName()
  if cn == "" then pendingJoin = true; return 0, "no_faction" end
  local cid = OS.GetChannelIdByName(cn)
  if cid > 0 then CancelLoginJoin(); ClearRefusal(); loginSettled = true; return cid end
  local ref, rsn = IsRefused()
  if ref then return 0, rsn end
  if loginDeferred or (not loginSettled and not IsLoginChanReady()) then
    pendingJoin = true
    if not loginDeferred then ArmLoginFallback() end
    return 0, "login_deferred"
  end
  if IsJoinBlocked() then pendingJoin = true; return 0, "restricted" end
  local j, je = OS.JoinChan(cn)
  if j and j > 0 then CancelLoginJoin(); ClearRefusal(); loginSettled = true; HideChan(cn); return j end
  if je == "channel_cap" then MarkCapHit(); return 0, "channel_cap" end
  pendingJoin = true
  return 0
end

local function Encode(kind, fields)
  local p = { kind, tostring(OS.PROTO) }
  for i = 1, #fields do p[i + 2] = San(fields[i], 64) end
  local msg = table.concat(p, "~")
  if #msg > 250 and kind == "D" and p[13] and p[13] ~= "" then
    local ex, nL = #msg - 250, #p[13]
    p[13] = (ex >= nL) and "" or OS.TruncUtf8(p[13], nL - ex)
    msg = table.concat(p, "~")
  end
  return #msg > 250 and OS.TruncUtf8(msg, 250) or msg
end

local function SendChannel(kind, fields)
  if not Enabled() then return false end
  if OS.IsTestMode() then return true, "test_mode" end
  local cid, err = TryJoinChannel()
  if cid <= 0 then return false, err end
  local ok, e = OS.ChannelOutbox.Enqueue(Native.prefix, kind, Encode(kind, fields), "CHANNEL", cid, ChanName(), Native.id)
  if ok then stats.tx = stats.tx + 1 end
  return ok, e
end

local function SendWhisper(target, kind, fields)
  if not Enabled() then return false, "disabled" end
  if OS.IsTestMode() then return true, "test_mode" end
  local c = Clean(target)
  if c == "" then return false, "target" end
  local ok, err = OS.SendAddonMsg(Native.prefix, Encode(kind, fields), "WHISPER", c)
  if ok then stats.tx = stats.tx + 1 end
  return ok, err
end

function Native:Init(host) hostRef = host; OS.RegisterPrefix(Native.prefix) end

function Native:SetEnabled(on)
  if on then
    OS.RegisterPrefix(Native.prefix); ClearRefusal()
    if not OS.IsTestMode() and TryJoinChannel() > 0 then self:Ping() end
  else
    CancelLoginJoin(); pendingQReply = ClearT(pendingQReply); Native.ResetReachProofs()
    local cn = ChanName()
    if cn ~= "" and not OS.IsTestMode() and IsFn(OS.LeaveChan) and OS.GetChannelIdByName(cn) > 0 then OS.LeaveChan(cn) end
  end
end

local function BuildShiftFields(sh)
  sh = type(sh) == "table" and sh or {}
  local mapID, sx, sy = floor(Num(sh.mapID, 0)), Num(sh.x, 0), Num(sh.y, 0)
  if mapID <= 0 and sh.mapID == nil and OS.Places and IsFn(OS.Places.Coords) then mapID, sx, sy = OS.Places.Coords() end
  local fM, fX, fY = "", "", ""
  if mapID > 0 then fM, fX, fY = tostring(mapID), tostring(floor(sx * 1000 + 0.5)), tostring(floor(sy * 1000 + 0.5)) end
  local rs, sn, cls, lvl = Str(sh.state, "open"):lower(), OptNum(sh.seats), OS.PlayerClassAndLevel()
  local wl = cls == "WARLOCK" and lvl >= 20
  return {
    sh.dest or "", fM, fX, fY, max(0, floor(Num(sh.price, 0))), VALID_STATES[rs] and rs or "paused",
    sn ~= nil and tostring(max(0, floor(sn))) or "", max(0, floor(Num(sh.queue, 0))),
    sh.faction or OS.PlayerFaction(), OS.VERSION, sh.note or "", "",
    San(sh.realm or OS.PlayerRealm(), 32), (sh.quickRide == true and wl) and "1" or "", wl and ("WL:" .. lvl) or "",
  }
end

function Native:BroadcastShift(sh)
  local ok, sent = SendChannel("D", BuildShiftFields(sh))
  if ok and (sent == "test_mode" or (type(sent) == "number" and sent > 0)) then lastBroadcastAt = OS.Now() end
  return ok, sent
end

function Native:CloseShift(sh)
  pendingQReply = ClearT(pendingQReply); lastQueuePos = {}
  return SendChannel("X", { sh and sh.dest or "" })
end

function Native:BroadcastBounty(place, copper, minsLeft)
  if not Enabled() then return false, "disabled" end
  if OS.IsTestMode() then return true, "test_mode" end
  local fac, cp = OS.PlayerFaction(), San(place, 32)
  if fac ~= "A" and fac ~= "H" then return false, "no_faction" end
  if cp == "" then return false, "invalid_place" end
  return SendChannel("W", { cp, tostring(min(BOUNTY_MAX, max(0, floor(Num(copper, 0))))), fac, tostring(max(1, min(60, floor(Num(minsLeft, 30))))) })
end

function Native:Ping()
  local f = OS.PlayerFaction()
  if f == "" then return false, "no_faction" end
  return SendChannel("Q", { f, OS.VERSION })
end
function Native:SendRequest(t, req) return SendWhisper(t, "R", { req.id, req.dest or "", req.price or 0, req.note or "", OS.VERSION, req.isQuickRide and "qr" or "" }) end
function Native:SendAccept(t, id, p, eta) return SendWhisper(t, "A", { id, p or 0, eta or 0 }) end
function Native:SendDecline(t, id, r)
  if id then lastQueuePos[Str(id, "")] = nil end
  return SendWhisper(t, "N", { id, r or "busy" })
end
function Native:SendCancel(t, id)
  if id then lastQueuePos[Str(id, "")] = nil end
  return SendWhisper(t, "C", { id })
end
function Native:SendQueuePos(t, reqId, pos, eta)
  local id, p = Str(reqId, ""), floor(Num(pos, 0))
  if id ~= "" and lastQueuePos[id] == p then return true end
  local ok, err = SendWhisper(t, "P", { reqId, p, floor(Num(eta, 0)) })
  if ok and id ~= "" then lastQueuePos[id] = p end
  return ok, err
end
function Native:SendStage(t, id, stage, payee, crew)
  local st, f = Str(stage, "invited"):lower(), { id, nil }
  f[2] = st
  if st == "done" and id then lastQueuePos[Str(id, "")] = nil end
  if payee or (type(crew) == "table" and #crew > 0) then
    f[3] = San(payee or "", 64)
    if type(crew) == "table" then for i = 1, min(6, #crew) do f[3 + i] = San(crew[i], 64) end end
  end
  return SendWhisper(t, "S", f)
end
function Native:SendLanded(t, id) return SendWhisper(t, "L", { id }) end
function Native:SendSummonAccepted(t, id) return SendWhisper(t, "Y", { id }) end
function Native:Stats() return { rx = stats.rx, tx = stats.tx, dropped = stats.dropped, seen = hostRef and hostRef.GetSightingCount(Native.id) or 0 } end

function Native.ReachFacts()
  local cn, ref, rsn = ChanName(), IsRefused()
  return {
    enabled = Enabled(), channel = cn, joined = (cn ~= "" and OS.GetChannelIdByName(cn) > 0) and true or false,
    lastOwnEchoAt = lastOwnEchoAt, lastOtherHeardAt = lastOtherHeardAt,
    refusedReason = ref and rsn or nil, refusedUntil = ref and refusedUntil or 0,
    channelCapHit = channelCapHit and true or false, loginDeferred = loginDeferred and true or false,
  }
end

local function RecordReach(isSelfMsg)
  local now = OS.Now()
  local stale = isSelfMsg and (lastOwnEchoAt <= 0 or (now - lastOwnEchoAt) > 600)
    or (not isSelfMsg and (lastOtherHeardAt <= 0 or (now - lastOtherHeardAt) > 300))
  if isSelfMsg then lastOwnEchoAt = now else lastOtherHeardAt = now end
  if stale then OS.Emit("NETWORKS_CHANGED") end
end

local function EmitRide(ev) stats.rx = stats.rx + 1; hostRef.OnRideEvent(Native.id, ev) end

function Native.HandleMessage(message, dist, sender, chanName)
  if not Enabled() then return end
  if IsSec(message) then Drop(); return end
  local msg = Str(message, "")
  if msg == "" then return end
  local p = OS.Split(msg, "~")
  local kind, proto = p[1], Num(p[2], 0)
  if not kind or proto ~= OS.PROTO then Drop(); return end

  local rawS = OS.FullName(sender)
  local who, ch = Clean(rawS), Str(dist, ""):upper()
  if who == "" then Drop(); return end

  local isB = (kind == "D" or kind == "X" or kind == "Q" or kind == "W")
  if (isB and ch ~= "CHANNEL" and ch ~= "WHISPER") or (not isB and ch ~= "WHISPER") then Drop(); return end

  local myFac = OS.PlayerFaction()
  if ch == "CHANNEL" then
    if chanName == nil or IsSec(chanName) then Drop(); return end
    local cs, exp = CleanChan(chanName), ChanName():lower()
    if cs == "" or exp == "" or cs ~= exp then Drop(); return end
  end

  local isSelf = (Key(who) == Key(OS.PlayerName()))
  if kind == "D" then
    local fac = Str(p[11], ""):upper():sub(1, 1)
    if (fac ~= "H" and fac ~= "A") or myFac == "" or fac ~= myFac then Drop(); return end
    local dest = San(p[3] or "", 64)
    local rp = type(p[7]) == "string" and (p[7]:match("^%s*(.-)%s*$") or "") or ""
    local price = (rp ~= "" and rp:find("^%d+$") ~= nil) and OptNum(rp) or nil
    if dest == "" or price == nil or price < 0 or price > 999999999 then Drop(); return end
    if ch == "CHANNEL" and (isSelf or not IsBlk(rawS, "any")) then RecordReach(isSelf) end
    stats.rx = stats.rx + 1
    local mID = (p[4] and p[4] ~= "") and floor(Num(p[4], 0)) or 0
    local x = (mID > 0 and p[5] and p[5] ~= "") and (Num(p[5], 0) / 1000) or 0
    local y = (mID > 0 and p[6] and p[6] ~= "") and (Num(p[6], 0) / 1000) or 0
    local rs, sn = Str(p[8], ""):lower(), (p[9] and p[9] ~= "") and OptNum(p[9]) or nil
    local ls = type(p[17]) == "string" and p[17]:match("^WL:(%d+)$") or nil
    local wl = ls and floor(Num(ls, 0)) or nil
    if wl and wl <= 0 then wl = nil end
    hostRef.ReportDriver(Native.id, {
      name = who, rawName = rawS, dest = dest, destWire = dest, mapID = mID, x = x, y = y, price = price,
      state = VALID_STATES[rs] and rs or "paused", seats = sn ~= nil and max(0, floor(sn)) or nil,
      queue = Num(p[10], 0), faction = fac, note = p[13] or "",
      quickRide = (p[16] == "1" and wl ~= nil and wl >= 20),
      driverClass = wl and "WARLOCK" or "", driverLevel = wl or 0, readOnly = false,
    })
  elseif kind == "X" then
    stats.rx = stats.rx + 1; hostRef.RemoveDriver(Native.id, who)
  elseif kind == "W" then
    local fac = Str(p[5], ""):upper():sub(1, 1)
    if (fac ~= "H" and fac ~= "A") or myFac == "" or fac ~= myFac then Drop(); return end
    local pl, rc = San(p[3] or "", 32), OptNum(p[4])
    if pl == "" or rc == nil or rc < 0 or rc > BOUNTY_MAX then Drop(); return end
    if not isSelf and IsBlk(rawS, "any") then Drop(); return end
    if ch == "CHANNEL" then RecordReach(isSelf) end
    if isSelf then return end
    stats.rx = stats.rx + 1
  elseif kind == "Q" then
    local qf = Str(p[3], ""):upper():sub(1, 1)
    if qf ~= "" and (myFac == "" or qf ~= myFac) then Drop(); return end
    if not isSelf and IsBlk(rawS, "any") then Drop(); return end
    if ch == "CHANNEL" then RecordReach(isSelf) end
    stats.rx = stats.rx + 1
    if OS.IsTestMode() or not IsBcast() or isSelf then return end
    if ch == "WHISPER" then
      if OS.Driver.NoteRiderAsk then OS.Driver.NoteRiderAsk() end
      local wk, nowT = Key(who), OS.Now()
      for k, ts in pairs(whisperQAt) do if (nowT - ts) >= 60 then whisperQAt[k] = nil end end
      if wk ~= "" and (nowT - (whisperQAt[wk] or -999)) >= 10 and (nowT - lastGlobalWhisperQAt) >= 2 then
        if SendWhisper(rawS, "D", BuildShiftFields(OS.Driver.GetShift())) then whisperQAt[wk], lastGlobalWhisperQAt = nowT, nowT end
      end
    elseif (OS.Now() - lastBroadcastAt) >= Q_QUIET and not pendingQReply then
      pendingQReply = OS.After(0.5 + math.random() * 2.5, function()
        pendingQReply = nil
        if Enabled() and IsBcast() and (OS.Now() - lastBroadcastAt) >= Q_QUIET then Native:BroadcastShift(OS.Driver.GetShift()) end
      end)
    end
  elseif ch == "WHISPER" then
    local id = p[3]
    if not IsValidReqId(id) then Drop(); return end
    if kind == "R" then
      stats.rx = stats.rx + 1
      hostRef.OnIncomingRequest(Native.id, {
        id = id, rider = who, rawRider = rawS, dest = p[4] or "",
        price = Num(p[5], 0), note = p[6] or "", version = p[7] or "", isQuickRide = (p[8] == "qr"),
      })
    elseif kind == "A" then EmitRide({ kind = "A", id = id, from = who, price = OptNum(p[4]), eta = Num(p[5], 0) })
    elseif kind == "N" then local r = San(p[4] or "", 32); EmitRide({ kind = "N", id = id, from = who, reason = r ~= "" and r or "busy" })
    elseif kind == "C" then lastQueuePos[id] = nil; EmitRide({ kind = "C", id = id, from = who })
    elseif kind == "P" then EmitRide({ kind = "P", id = id, from = who, pos = Num(p[4], 0), eta = Num(p[5], 0) })
    elseif kind == "S" then
      local p5, crew = p[5] and Clean(p[5]) or "", {}
      for i = 6, 11 do
        if p[i] and p[i] ~= "" then local cn = Clean(p[i]); if cn ~= "" then crew[#crew + 1] = cn end end
      end
      EmitRide({ kind = "S", id = id, from = who, stage = p[4] or "", payee = p5 ~= "" and p5 or nil, crew = #crew > 0 and crew or nil })
    elseif kind == "L" or kind == "Y" then EmitRide({ kind = kind, id = id, from = who })
    elseif kind == "T" then return
    else Drop() end
  end
end

OS.RegisterEvent("CHAT_MSG_ADDON", function(_, pfx, msg, dist, snd, _, _, _, chN)
  if not OS.IsTestMode() and Str(pfx, "") == Native.prefix then Native.HandleMessage(msg, dist, snd, chN) end
end)

local function RetryDeferredJoin()
  if OS.IsTestMode() or not Enabled() then return end
  if loginDeferred then
    if IsLoginChanReady() and not loginSettleTmr then loginSettleTmr = OS.After(2, function() loginSettleTmr = nil; FinishLoginJoin() end) end
    return
  end
  if pendingJoin and TryJoinChannel() > 0 then OS.Emit("NETWORKS_CHANGED") end
end

local function HidePw() if not OS.InCombat() and IsFn(StaticPopup_Hide) then pcall(StaticPopup_Hide, "CHAT_CHANNEL_PASSWORD") end end

OS.RegisterEvent("CHANNEL_PASSWORD_REQUEST", function(_, chN)
  if OS.IsTestMode() or not Enabled() then return end
  local exp = ChanName():lower()
  if exp == "" or CleanChan(chN) ~= exp then return end
  HidePw(); refusedReason, refusedUntil = "CHANNEL_PASSWORD_REQUEST", OS.Now() + 600
  OS.Emit("NETWORKS_CHANGED")
end)

OS.RegisterEvent("CHAT_MSG_CHANNEL_NOTICE", function(_, ntRaw, _, _, chStr, _, _, _, _, chBase)
  if OS.IsTestMode() or not Enabled() then return end
  local nt = Str(ntRaw, ""):upper()
  local rw = REFUSALS[nt]
  if not rw and nt ~= "YOU_JOINED" and nt ~= "YOU_CHANGED" and nt ~= "YOU_LEFT" then return end
  local cn = CleanChan(Str(chBase, "") ~= "" and chBase or chStr)
  local exp = ChanName():lower()
  if nt == "YOU_LEFT" and channelCapHit then ClearRefusal(); pendingJoin = true; RetryDeferredJoin() end
  if (nt == "YOU_JOINED" or nt == "YOU_CHANGED") and (loginDeferred or pendingJoin) and cn ~= exp then RetryDeferredJoin() end
  if exp == "" or cn ~= exp then return end
  if rw then
    if nt == "WRONG_PASSWORD" or nt == "CHANNEL_PASSWORD_REQUEST" then HidePw() end
    if nt == "CHANNEL_FULL" then MarkCapHit() else
      refusedReason, refusedUntil = nt, OS.Now() + rw
      if nt == "THROTTLED" then pendingJoin = true end
      OS.Emit("NETWORKS_CHANGED")
    end
    return
  end
  if nt == "YOU_JOINED" or nt == "YOU_CHANGED" then
    CancelLoginJoin(); ClearRefusal(); loginSettled = true; HideChan(ChanName())
    if nt == "YOU_JOINED" then Native:Ping(); if IsBcast() then Native:BroadcastShift(OS.Driver.GetShift()) end end
  elseif nt == "YOU_LEFT" then Native.ResetReachProofs() end
  OS.Emit("NETWORKS_CHANGED")
end)

OS.RegisterEvent("PLAYER_REGEN_ENABLED", RetryDeferredJoin)
OS.RegisterEvent("ZONE_CHANGED_NEW_AREA", RetryDeferredJoin)
OS.RegisterEvent("PLAYER_ENTERING_WORLD", RetryDeferredJoin)
OS.RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED", RetryDeferredJoin)

OS.RegisterEvent("PLAYER_LOGIN", function()
  if OS.IsTestMode() or not Enabled() then return end
  local cn = ChanName()
  if cn == "" then pendingJoin = true; return end
  if OS.GetChannelIdByName(cn) > 0 then
    loginSettled = true; HideChan(cn); if not IsJoinBlocked() then Native:Ping() end
  elseif IsLoginChanReady() then loginSettled = true; TryJoinChannel()
  else pendingJoin = true; ArmLoginFallback() end
end)

OS.AdapterHost.Register(Native)
