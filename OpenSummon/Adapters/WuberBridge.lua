-- OpenSummon: Adapters/WuberBridge.lua
-- Clean-room WUBER v1 wire bridge.
-- Interoperates cleanly with existing Wuber channels and whispers while
-- explicitly dropping signed status/proof fields (field 25, field 34, kind VG).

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

local function PrimaryChannels()
  local f = OS.PlayerFaction() == "A" and "A" or "H"
  local list = {}
  for i = 1, #CHAN_WORDS do
    list[#list + 1] = "Wuber" .. CHAN_WORDS[i] .. f
  end
  list[#list + 1] = "WuberNet"
  return list
end

local function ActiveChannelId()
  local list = PrimaryChannels()
  for i = 1, #list do
    local cid = OS.GetChannelIdByName(list[i])
    if cid > 0 then
      return cid, list[i]
    end
  end
  -- Join the first walk channel when none are currently joined.
  local cid = OS.JoinChan(list[1])
  return cid, list[1]
end

local function IncStat(key)
  OS.EnsureDB()
  OS.db.stats[key] = (OS.db.stats[key] or 0) + 1
end

local function Encode(kind, fields)
  local parts = { kind, tostring(OS.PROTO) }
  for i = 1, #fields do
    parts[#parts + 1] = OS.Sanitize(fields[i], 48)
  end
  local msg = table.concat(parts, "~")
  if #msg > 250 then
    msg = msg:sub(1, 250)
  end
  return msg
end

local function SendChannel(kind, fields)
  if not hostRef or not hostRef.IsEnabled(Bridge.id) then
    return false
  end
  local cid = ActiveChannelId()
  if cid <= 0 then
    return false
  end
  local ok = OS.SendAddonMsg(Bridge.prefix, Encode(kind, fields), "CHANNEL", cid)
  if ok then
    Bridge.stats.tx = Bridge.stats.tx + 1
  end
  return ok
end

local function SendWhisper(target, kind, fields)
  if not hostRef or not hostRef.IsEnabled(Bridge.id) then
    return false
  end
  local clean = OS.CleanName(target)
  if clean == "" then
    return false
  end
  local ok = OS.SendAddonMsg(Bridge.prefix, Encode(kind, fields), "WHISPER", clean)
  if ok then
    Bridge.stats.tx = Bridge.stats.tx + 1
  end
  return ok
end

function Bridge:Init(host)
  hostRef = host
  OS.RegisterPrefix(Bridge.prefix)
  if host.IsEnabled(Bridge.id) then
    local list = PrimaryChannels()
    OS.JoinChan(list[1])
  end
end

function Bridge:SetEnabled(on)
  if on then
    OS.RegisterPrefix(Bridge.prefix)
    local list = PrimaryChannels()
    OS.JoinChan(list[1])
    self:Ping()
  end
end

-- Outbound D beacon strictly <= 250 bytes.
-- Fields 25 and 34 are always left blank (OpenSummon emits zero status/proof flags).
function Bridge.BuildBeaconFields(shift)
  local f = {}
  for i = 1, 35 do
    f[i] = ""
  end
  local price = math.max(5000, math.floor(OS.Num(shift.price, 0)))
  if OS.Num(shift.price, 0) <= 0 then
    price = 5000
  end
  f[1] = OS.Sanitize(shift.dest or "", 28)
  f[2] = tostring(math.floor(OS.Num(shift.mapID, 0)))
  f[3] = tostring(math.floor(OS.Num(shift.x, 0) * 1000))
  f[4] = tostring(math.floor(OS.Num(shift.y, 0) * 1000))
  f[5] = tostring(price)
  f[6] = "summon"
  f[7] = OS.Str(shift.state, "open")
  f[8] = "1"
  f[9] = tostring(math.floor(OS.Num(shift.seats, 3)))
  f[10] = OS.Str(shift.faction, OS.PlayerFaction())
  f[11] = OS.VERSION
  f[12] = ""
  f[13] = tostring(math.floor(OS.Num(shift.queue, 0)))
  f[14] = "1"
  f[15] = OS.Sanitize(shift.realm or OS.PlayerRealm(), 20)
  f[16] = "1"
  f[17] = OS.Sanitize(shift.name or OS.PlayerName(), 24)
  f[21] = tostring(math.floor(OS.Num(shift.avgSummon, 0)))
  f[23] = OS.Sanitize(shift.note or "", 36)
  f[25] = "" -- always empty
  f[34] = "" -- always empty
  return f
end

function Bridge:BroadcastShift(shift)
  return SendChannel("D", Bridge.BuildBeaconFields(shift))
end

function Bridge:CloseShift(shift)
  return SendChannel("X", { shift and shift.dest or "" })
end

function Bridge:Ping()
  return SendChannel("Q", { "1", "", "", "", "", "", OS.VERSION })
end

function Bridge:SendRequest(target, req)
  return SendWhisper(target, "R", { req.id, req.dest or "", req.price or 0, "0", "0", OS.VERSION })
end

function Bridge:SendAccept(target, reqId, price, eta)
  return SendWhisper(target, "A", { reqId, price or 0, eta or 0 })
end

function Bridge:SendDecline(target, reqId, reason)
  return SendWhisper(target, "N", { reqId, reason or "busy" })
end

function Bridge:SendCancel(target, reqId)
  return SendWhisper(target, "C", { reqId })
end

function Bridge:SendQueuePos(target, reqId, pos, eta)
  return SendWhisper(target, "P", { reqId, pos or 0, eta or 0 })
end

function Bridge:SendStage(target, reqId, stage)
  return SendWhisper(target, "S", { reqId, stage or "invited" })
end

function Bridge:SendLanded(target, reqId)
  return SendWhisper(target, "L", { reqId })
end

function Bridge:SendSummonAccepted(target, reqId)
  return SendWhisper(target, "Y", { reqId })
end

function Bridge:Stats()
  return {
    rx = Bridge.stats.rx,
    tx = Bridge.stats.tx,
    dropped = Bridge.stats.dropped,
    ignoredFlags = Bridge.stats.ignoredFlags,
    ignoredProofs = Bridge.stats.ignoredProofs,
    seen = hostRef and hostRef.GetSightingCount(Bridge.id) or 0,
  }
end

-- Parse WUBER v1 wire packets.
-- Note: fields table after "D~1~" starts at parts[3] == f[1].
function Bridge.HandleMessage(message, dist, sender)
  if not hostRef or not hostRef.IsEnabled(Bridge.id) then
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
    Bridge.stats.dropped = Bridge.stats.dropped + 1
    return
  end

  -- Explicitly drop third-party signed verification packets (kind "VG").
  if kind == "VG" then
    Bridge.stats.dropped = Bridge.stats.dropped + 1
    Bridge.stats.ignoredProofs = Bridge.stats.ignoredProofs + 1
    IncStat("ignoredVigProofs")
    return
  end

  Bridge.stats.rx = Bridge.stats.rx + 1
  local who = OS.CleanName(sender)
  local ch = OS.Str(dist, ""):upper()

  -- Shift fields so f[1] is the first field after "<kind>~1~".
  local f = {}
  for i = 3, #parts do
    f[i - 2] = parts[i]
  end

  if kind == "D" then
    -- Audit and strictly discard fields 25 (priority flag) and 34 (signed proof).
    if f[25] and f[25] ~= "" and f[25] ~= "0" then
      Bridge.stats.ignoredFlags = Bridge.stats.ignoredFlags + 1
      IncStat("ignoredVigFlags")
    end
    if f[34] and f[34] ~= "" and f[34] ~= "0" then
      Bridge.stats.ignoredProofs = Bridge.stats.ignoredProofs + 1
      IncStat("ignoredVigProofs")
    end

    local driverName = (f[17] and OS.CleanName(f[17]) ~= "") and OS.CleanName(f[17]) or who
    hostRef.ReportDriver(Bridge.id, {
      name = driverName,
      dest = f[1] or "",
      mapID = OS.Num(f[2], 0),
      x = OS.Num(f[3], 0) / 1000,
      y = OS.Num(f[4], 0) / 1000,
      price = OS.Num(f[5], 0),
      state = f[7] or "open",
      seats = OS.Num(f[9], 0),
      faction = f[10] or OS.PlayerFaction(),
      version = f[11] or "",
      queue = OS.Num(f[13], 0),
      realm = f[15] or "",
      avgSummon = OS.Num(f[21], 0),
      note = f[23] or "",
      readOnly = false,
    })
  elseif kind == "X" then
    hostRef.RemoveDriver(Bridge.id, who)
  elseif kind == "Q" then
    if OS.Driver and OS.Driver.IsBroadcasting and OS.Driver.IsBroadcasting() then
      Bridge:BroadcastShift(OS.Driver.GetShift())
    end
  elseif ch == "WHISPER" then
    if kind == "R" then
      hostRef.OnIncomingRequest(Bridge.id, {
        id = OS.Sanitize(f[1], 12),
        rider = who,
        dest = f[2] or "",
        price = OS.Num(f[3], 0),
        version = f[6] or "",
      })
    elseif kind == "A" then
      hostRef.OnRideEvent(Bridge.id, { kind = "A", id = f[1], from = who, price = OS.Num(f[2], 0), eta = OS.Num(f[3], 0) })
    elseif kind == "N" then
      hostRef.OnRideEvent(Bridge.id, { kind = "N", id = f[1], from = who, reason = f[2] or "busy" })
    elseif kind == "C" then
      hostRef.OnRideEvent(Bridge.id, { kind = "C", id = f[1], from = who })
    elseif kind == "P" then
      hostRef.OnRideEvent(Bridge.id, { kind = "P", id = f[1], from = who, pos = OS.Num(f[2], 0), eta = OS.Num(f[3], 0) })
    elseif kind == "S" then
      local stage = OS.Str(f[2], ""):lower()
      if stage == "waiting" then
        stage = "portal"
      end
      hostRef.OnRideEvent(Bridge.id, { kind = "S", id = f[1], from = who, stage = stage })
    elseif kind == "L" then
      hostRef.OnRideEvent(Bridge.id, { kind = "L", id = f[1], from = who })
    elseif kind == "Y" then
      hostRef.OnRideEvent(Bridge.id, { kind = "Y", id = f[1], from = who })
    end
  end
end

Bridge.PrimaryChannels = PrimaryChannels

OS.RegisterEvent("CHAT_MSG_ADDON", function(_, prefix, message, dist, sender)
  if OS.Str(prefix, "") == Bridge.prefix then
    Bridge.HandleMessage(message, dist, sender)
  end
end)

OS.RegisterEvent("PLAYER_LOGIN", function()
  if OS.AdapterHost and OS.AdapterHost.IsEnabled(Bridge.id) then
    local list = PrimaryChannels()
    OS.JoinChan(list[1])
  end
end)

OS.AdapterHost.Register(Bridge)
