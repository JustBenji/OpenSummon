-- OpenSummon: Adapters/Native.lua
-- Clean-room open OPENSUM v1 protocol adapter.
-- Zero VIP flags, zero priority tiers, identical wire weight for all peers.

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

local function ChannelForFaction()
  return OS.PlayerFaction() == "A" and "OpenSummonA" or "OpenSummonH"
end

local function Encode(kind, fields)
  local parts = { kind, tostring(OS.PROTO) }
  for i = 1, #fields do
    parts[#parts + 1] = OS.Sanitize(fields[i], 64)
  end
  local msg = table.concat(parts, "~")
  if #msg > 250 then
    msg = msg:sub(1, 250)
  end
  return msg
end

local function SendChannel(kind, fields)
  if not hostRef or not hostRef.IsEnabled(Native.id) then
    return false
  end
  channelName = ChannelForFaction()
  local cid = OS.JoinChan(channelName)
  if cid <= 0 then
    return false
  end
  local ok = OS.SendAddonMsg(Native.prefix, Encode(kind, fields), "CHANNEL", cid)
  if ok then
    Native.stats.tx = Native.stats.tx + 1
  end
  return ok
end

local function SendWhisper(target, kind, fields)
  if not hostRef or not hostRef.IsEnabled(Native.id) then
    return false
  end
  local clean = OS.CleanName(target)
  if clean == "" then
    return false
  end
  local ok = OS.SendAddonMsg(Native.prefix, Encode(kind, fields), "WHISPER", clean)
  if ok then
    Native.stats.tx = Native.stats.tx + 1
  end
  return ok
end

function Native:Init(host)
  hostRef = host
  OS.RegisterPrefix(Native.prefix)
  channelName = ChannelForFaction()
  if host.IsEnabled(Native.id) then
    OS.JoinChan(channelName)
  end
end

function Native:SetEnabled(on)
  if on then
    OS.RegisterPrefix(Native.prefix)
    channelName = ChannelForFaction()
    OS.JoinChan(channelName)
    self:Ping()
  end
end

function Native:BroadcastShift(shift)
  return SendChannel("D", {
    shift.dest or "",
    shift.mapID or 0,
    math.floor((shift.x or 0) * 1000),
    math.floor((shift.y or 0) * 1000),
    shift.price or 0,
    shift.state or "open",
    shift.seats or 3,
    shift.queue or 0,
    shift.faction or OS.PlayerFaction(),
    OS.VERSION,
    shift.note or "",
    shift.avgSummon or 0,
    shift.realm or OS.PlayerRealm(),
  })
end

function Native:CloseShift(shift)
  return SendChannel("X", { shift and shift.dest or "" })
end

function Native:Ping()
  return SendChannel("Q", { OS.PlayerFaction(), OS.VERSION })
end

function Native:SendRequest(target, req)
  return SendWhisper(target, "R", { req.id, req.dest or "", req.price or 0, req.note or "", OS.VERSION })
end

function Native:SendAccept(target, reqId, price, eta)
  return SendWhisper(target, "A", { reqId, price or 0, eta or 0 })
end

function Native:SendDecline(target, reqId, reason)
  return SendWhisper(target, "N", { reqId, reason or "busy" })
end

function Native:SendCancel(target, reqId)
  return SendWhisper(target, "C", { reqId })
end

function Native:SendQueuePos(target, reqId, pos, eta)
  return SendWhisper(target, "P", { reqId, pos or 0, eta or 0 })
end

function Native:SendStage(target, reqId, stage)
  return SendWhisper(target, "S", { reqId, stage or "invited" })
end

function Native:SendLanded(target, reqId)
  return SendWhisper(target, "L", { reqId })
end

function Native:SendSummonAccepted(target, reqId)
  return SendWhisper(target, "Y", { reqId })
end

function Native:Stats()
  return {
    rx = Native.stats.rx,
    tx = Native.stats.tx,
    dropped = Native.stats.dropped,
    seen = hostRef and hostRef.GetSightingCount(Native.id) or 0,
  }
end

function Native.HandleMessage(message, dist, sender)
  if not hostRef or not hostRef.IsEnabled(Native.id) then
    return
  end
  local msg = OS.Str(message, "")
  if msg == "" then
    return
  end
  local parts = OS.Split(msg, "~")
  local kind = parts[1]
  local proto = OS.Num(parts[2], 0)
  if not kind or proto ~= OS.PROTO then
    Native.stats.dropped = Native.stats.dropped + 1
    return
  end
  Native.stats.rx = Native.stats.rx + 1
  local who = OS.CleanName(sender)
  local ch = OS.Str(dist, ""):upper()

  if kind == "D" then
    hostRef.ReportDriver(Native.id, {
      name = who,
      dest = parts[3] or "",
      mapID = OS.Num(parts[4], 0),
      x = OS.Num(parts[5], 0) / 1000,
      y = OS.Num(parts[6], 0) / 1000,
      price = OS.Num(parts[7], 0),
      state = parts[8] or "open",
      seats = OS.Num(parts[9], 0),
      queue = OS.Num(parts[10], 0),
      faction = parts[11] or OS.PlayerFaction(),
      version = parts[12] or "",
      note = parts[13] or "",
      avgSummon = OS.Num(parts[14], 0),
      realm = parts[15] or "",
      readOnly = false,
    })
  elseif kind == "X" then
    hostRef.RemoveDriver(Native.id, who)
  elseif kind == "Q" then
    if OS.Driver and OS.Driver.IsBroadcasting and OS.Driver.IsBroadcasting() then
      Native:BroadcastShift(OS.Driver.GetShift())
    end
  elseif ch == "WHISPER" then
    if kind == "R" then
      hostRef.OnIncomingRequest(Native.id, {
        id = OS.Sanitize(parts[3], 12),
        rider = who,
        dest = parts[4] or "",
        price = OS.Num(parts[5], 0),
        note = parts[6] or "",
        version = parts[7] or "",
      })
    elseif kind == "A" then
      hostRef.OnRideEvent(Native.id, { kind = "A", id = parts[3], from = who, price = OS.Num(parts[4], 0), eta = OS.Num(parts[5], 0) })
    elseif kind == "N" then
      hostRef.OnRideEvent(Native.id, { kind = "N", id = parts[3], from = who, reason = parts[4] or "busy" })
    elseif kind == "C" then
      hostRef.OnRideEvent(Native.id, { kind = "C", id = parts[3], from = who })
    elseif kind == "P" then
      hostRef.OnRideEvent(Native.id, { kind = "P", id = parts[3], from = who, pos = OS.Num(parts[4], 0), eta = OS.Num(parts[5], 0) })
    elseif kind == "S" then
      hostRef.OnRideEvent(Native.id, { kind = "S", id = parts[3], from = who, stage = parts[4] or "" })
    elseif kind == "L" then
      hostRef.OnRideEvent(Native.id, { kind = "L", id = parts[3], from = who })
    elseif kind == "Y" then
      hostRef.OnRideEvent(Native.id, { kind = "Y", id = parts[3], from = who })
    end
  end
end

OS.RegisterEvent("CHAT_MSG_ADDON", function(_, prefix, message, dist, sender)
  if OS.Str(prefix, "") == Native.prefix then
    Native.HandleMessage(message, dist, sender)
  end
end)

OS.RegisterEvent("PLAYER_LOGIN", function()
  if OS.AdapterHost and OS.AdapterHost.IsEnabled(Native.id) then
    OS.JoinChan(ChannelForFaction())
  end
end)

OS.AdapterHost.Register(Native)
