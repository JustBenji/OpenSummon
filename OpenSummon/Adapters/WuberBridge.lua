-- OpenSummon: Adapters/WuberBridge.lua
-- Clean-room WUBER v1 wire bridge (drops priority flags & signed proofs: f[25], f[34], Q f[3], VG).

local _, OS = ...
local type, pairs, ipairs, pcall, tostring, tonumber = type, pairs, ipairs, pcall, tostring, tonumber
local floor, max, min, ceil, sort, tcat, trem, tins = math.floor, math.max, math.min, math.ceil, table.sort, table.concat, table.remove, table.insert
local Str, Num, OptNum, IsSec, San = OS.Str, OS.Num, OS.OptNum, OS.IsSecret, OS.Sanitize
local Key, Clean, FullName, Now, Epoch, Fac, PName, After = OS.Key, OS.CleanName, OS.FullName, OS.Now, OS.Epoch, OS.PlayerFaction, OS.PlayerName, OS.After

local Bridge = {
  id = "wuber", label = "Wuber Bridge (WUBER)", prefix = "WUBER",
  enabledDefault = true, readOnly = false, stats = { rx = 0, tx = 0, dropped = 0 },
}

local hostRef, stats = nil, Bridge.stats
local CHAN_WORDS = { "Ride", "Lift", "Road", "Trip", "Fare", "Route", "Wheel", "Lane", "Mile", "Path", "Hop", "Way" }
local CHAN_WIDX = {}
for i = 1, #CHAN_WORDS do CHAN_WIDX[CHAN_WORDS[i]:lower()] = i end
local JOIN_GAP, Q_QUIET, WUBER_MIN_PRICE, BTY_MAX, ORDER_DAY0, SILENCE_TTL = 4, 15, 10000, 500000, 1793491200, 180

local RULESET_CODES = {
  ["EU-PVE"] = "A", ["EU-PVP"] = "B", ["EU-RP"] = "C", ["EU-RP-PVP"] = "D", ["EU-RPPVP"] = "D", ["EU-HC"] = "E",
  ["US-PVE"] = "F", ["US-PVP"] = "G", ["US-RP"] = "H", ["US-RP-PVP"] = "I", ["US-RPPVP"] = "I", ["US-HC"] = "J",
}
local VALID_STATES = { open = true, busy = true, paused = true, offline = true }
local REFUSALS = {
  WRONG_PASSWORD = 1, CHANNEL_PASSWORD_REQUEST = 1, NOT_ALLOWED_IN_CHANNEL = 1,
  BANNED = 1, CHANNEL_FULL = 1, THROTTLED = 1, INVALID_NAME = 1, MUTED = 1, NO_CHAT_PERMISSION = 1,
}

local S = {
  wIdx = 1, wLim = 48, ordN = 0, nxtJoin = 0, sOrd = 0, sJoinAt = 0, ownEcho = 0, otherAt = 0,
  lastWd = -1, lastWdR = -15, lastBc = -Q_QUIET, lastSX = -999, globWhQ = -999, liveWr = 0, vPrune = 0, mPrune = 0,
  skip = {}, hSkip = {}, qPos = {}, voices = {}, qPeers = {}, ord = {}, dWire = {},
  heard = {}, gossip = {}, off = {}, wdDrv = {}, wdSent = {}, wdQ = {}, whQ = {},
}

local function IsFn(v) return type(v) == "function" end
local function IsTbl(v) return type(v) == "table" end
local function IsStr(v) return type(v) == "string" end
local function IsTest() return OS.IsTestMode() end
local function Enabled() return hostRef and hostRef.IsEnabled(Bridge.id) end
local function ClearT(t) if t then t.Cancel() end return nil end
local function ChanId(n) return OS.GetChannelIdByName(n) end
local function IsBlocked(w, r) return OS.Block and OS.Block.IsBlocked(w, r) end
local function IsBcast() return OS.Driver and OS.Driver.IsBroadcasting and OS.Driver.IsBroadcasting() end
local function IsLocked() return S.lock and S.ch and ChanId(S.ch) > 0 end
local function Drop() stats.dropped = stats.dropped + 1 end
local function EmitNet() OS.Emit("NETWORKS_CHANGED") end
local function SortTsDesc(a, b) return a.ts > b.ts end
local function StatDb() OS.EnsureDB(); return OS.db.stats end
local function IncStat(k) local d = StatDb(); d[k] = (d[k] or 0) + 1 end
local function IncVig(v, k) if v and v ~= "" and v ~= "0" then IncStat(k) end end
local function HideChan(n) if n and n ~= "" and IsFn(OS.HideAddonChannel) then OS.HideAddonChannel(n) end end
local function HidePwd() if not OS.InCombat() and IsFn(StaticPopup_Hide) then pcall(StaticPopup_Hide, "CHAT_CHANNEL_PASSWORD") end end
local function LeaveOld(old, newL) if old and old:lower() ~= newL and IsFn(OS.LeaveChan) then OS.LeaveChan(old) end end

local function IsWuberLoaded()
  local fn = (IsTbl(C_AddOns) and IsFn(C_AddOns.IsAddOnLoaded) and C_AddOns.IsAddOnLoaded) or (IsFn(IsAddOnLoaded) and IsAddOnLoaded)
  if not fn then return false end
  local ok, v = pcall(fn, "Wuber")
  return (ok and not IsSec(v) and v) and true or false
end

local function IsChanBlocked()
  if OS.IsRestricted() then return true end
  local inI, t = OS.PlayerInInstance()
  return inI and (t == "pvp" or t == "arena") or false
end

local function ServerSeq()
  local t = Epoch()
  if IsFn(GetServerTime) then
    local ok, st = pcall(GetServerTime)
    if ok and not IsSec(st) and type(st) == "number" and st > 0 and st == st then t = st end
  end
  return max(1, floor(t - ORDER_DAY0))
end

function Bridge.ResetReachProofs() S.ownEcho, S.otherAt = 0, 0 end

local function NextOrder()
  local sd, seq = StatDb(), ServerSeq()
  local cap = seq + 120
  S.sOrd = min(cap, max(min(cap, S.sOrd), min(cap, floor(Num(sd.wuberOrderLast, 0))), seq - 1) + 1)
  sd.wuberOrderLast = S.sOrd
  return S.sOrd
end

local function AcceptOrder(sk, rawOrd, isX)
  local ord = OptNum(rawOrd); if ord == nil or ord <= 0 then return true end
  ord = floor(ord); local seq, now = ServerSeq(), Now()
  if ord > seq + 86400 then return false end
  local prev = S.ord[sk]
  if prev and prev.ahead and (now - prev.ts) > 120 then S.ord[sk], prev, S.ordN = nil, nil, max(0, S.ordN - 1) end
  if prev then
    if ord < prev.ord or (ord == prev.ord and prev.isX and not isX) then return false end
  else
    if S.ordN >= 200 then
      local kept, oK, oT = 0, nil, nil
      for k, v in pairs(S.ord) do
        if (now - v.ts) > (v.ahead and 120 or 900) then S.ord[k] = nil
        else kept = kept + 1; if not oT or v.ts < oT then oT, oK = v.ts, k end end
      end
      if kept >= 200 and oK then S.ord[oK], kept = nil, kept - 1 end
      S.ordN = kept
    end
    S.ordN = S.ordN + 1
  end
  S.ord[sk] = { ord = ord, ts = now, isX = isX and true or false, ahead = ord > (seq + 120) }; return true
end

local function IsSkipped(low) local e = S.skip[low]; if not e then return false end; if Now() > e then S.skip[low], S.hSkip[low] = nil, nil; return false end; return true end
local function IsValidReqId(id) return IsStr(id) and #id == 6 and id:match("^[A-Za-z][A-Za-z][A-Za-z][A-Za-z][A-Za-z][A-Za-z]$") ~= nil end

local function CurRuleset()
  if IsFn(OS.DetectRuleset) then local dr = San(OS.DetectRuleset(), 16); if dr ~= "" then return dr end end
  local rs = San((OS.db and OS.db.driver and OS.db.driver.ruleset) or "", 16)
  if rs ~= "" then return rs end
  local root, sid = _G.WuberHelperData, IsFn(OS.ServerId) and OS.ServerId() or nil
  if sid and not IsSec(root) and IsTbl(root) and not IsSec(root.servers) and IsTbl(root.servers) then
    local sr = root.servers[sid] or root.servers[tostring(sid)]
    if sr and not IsSec(sr) then rs = San(sr, 16) end
  end
  return rs
end

local function RulesetCode(ruleset)
  local raw = Str(ruleset, ""); if raw == "" then raw = CurRuleset() end
  raw = San(raw, 16); if raw == "" then return "" end
  local up = raw:upper()
  return RULESET_CODES[up] or (#up == 1 and up:match("^[A-J]$") and up) or ""
end
Bridge.RulesetCode = RulesetCode

local function StripChanPfx(n) return (n ~= nil and not IsSec(n)) and (Str(n, ""):gsub("^%d+%.%s*", ""):match("^%s*(.-)%s*$") or "") or "" end

local function SlotName(idx, fac)
  if type(idx) ~= "number" or idx < 1 or idx > 400 then return nil end
  local f = fac or Fac(); if f ~= "A" and f ~= "H" then return nil end
  local r = floor((idx - 1) / 12) + 1; if r > 34 then return nil end
  return "Wuber" .. CHAN_WORDS[((idx - 1) % 12) + 1] .. f .. (r == 1 and "" or tostring(r))
end

local function FindSlot(name)
  local f = Fac(); if f ~= "A" and f ~= "H" then return nil end
  local w, fc, suf = Str(name, ""):lower():match("^wuber([a-z]+)([ha])(%d*)$")
  local wi = (w and fc == f:lower()) and CHAN_WIDX[w] or nil
  local r = wi and ((suf == "") and 1 or tonumber(suf)) or nil
  if not r or r < 1 or r > 34 or (suf ~= "" and r < 2) then return nil end
  local idx = (r - 1) * 12 + wi
  return (idx >= 1 and idx <= 400) and idx or nil
end

local function ExpandLimit(s) if type(s) == "number" and s > S.wLim and s <= 400 then S.wLim = min(400, ceil(s / 12) * 12) end end

local function ScanChanList(fn)
  if not IsFn(GetChannelList) then return end
  local ok, list = pcall(function() return { GetChannelList() } end)
  if not ok or not IsTbl(list) or #list < 2 then return end
  local step = (#list >= 3 and (IsSec(list[3]) or type(list[3]) == "boolean")) and 3 or 2
  for i = 1, #list, step do
    local cid, nm, dis = list[i], list[i + 1], (step == 3 and list[i + 2])
    if not IsSec(cid) and not IsSec(nm) and IsStr(nm) then fn(cid, nm, IsSec(dis) or dis == true) end
  end
end

local function FindJoinedSlot(chkSkip)
  local bI, bN = nil, nil
  ScanChanList(function(cid, nm, dis)
    if not dis and type(cid) == "number" and cid > 0 then
      local idx = FindSlot(nm)
      if idx and (not chkSkip or not IsSkipped(nm:lower())) and (not bI or idx > bI) then bI, bN = idx, SlotName(idx) end
    end
  end)
  if bI then ExpandLimit(bI); return bI, bN end
  for i = S.wLim, 1, -1 do
    local nm = SlotName(i)
    if nm and (not chkSkip or not IsSkipped(nm:lower())) and ChanId(nm) > 0 then return i, nm end
  end
  return nil, nil
end

local function LeaveOtherWuber(keepL)
  if IsWuberLoaded() or not IsFn(OS.LeaveChan) then return false end
  local left = false
  if S.ch and S.ch:lower() ~= keepL and ChanId(S.ch) > 0 and OS.LeaveChan(S.ch) then left = true end
  ScanChanList(function(_, nm) if nm:lower() ~= keepL and FindSlot(nm) and OS.LeaveChan(nm) then left = true end end)
  return left
end

local function StopTimers(all)
  S.tWalk, S.tEcho, S.tPJoin, S.tConf, S.tWrap = ClearT(S.tWalk), ClearT(S.tEcho), ClearT(S.tPJoin), ClearT(S.tConf), ClearT(S.tWrap)
  if all then S.tQ, S.tWd, S.tLog = ClearT(S.tQ), ClearT(S.tWd), ClearT(S.tLog) end
end

local function MarkCapHit()
  S.cap = true
  if IsFn(OS.NoteChannelCapHit) then OS.NoteChannelCapHit() end
  StopTimers(false)
  S.pJoin, S.pLeave, S.awConf, S.manual = nil, nil, nil, (S.ch == nil)
  EmitNet()
end

local function ResetWalkState()
  S.wIdx, S.wLim, S.wInit, S.wWrap, S.sJoinAt, S.ordN = 1, 48, false, false, 0, 0
  S.ch, S.slot, S.lastCh, S.pingSlot, S.vSlot, S.pJoin, S.pLeave, S.awConf = nil, nil, nil, nil, nil, nil, nil, nil
  S.lock, S.manual, S.rSav, S.rEx, S.silent, S.defW, S.pEcho, S.pWalk = false, false, false, false, false, false, false, false
  S.skip, S.hSkip, S.voices, S.qPeers, S.ord = {}, {}, {}, {}, {}
  StopTimers(false)
end

local function ResetIfFacChanged()
  local f = Fac()
  if S.wFac ~= f then
    local had = (S.wFac ~= nil and S.wFac ~= "")
    S.wFac = f
    if had then
      ResetWalkState()
      S.cap, S.dWire, S.heard, S.gossip, S.off, S.wdDrv, S.wdQ, S.whd = false, {}, {}, {}, {}, {}, {}, false
      S.liveWr, S.vPrune, S.mPrune, S.tWd = 0, 0, 0, ClearT(S.tWd)
    end
  end
end

local function WorldKey() local rs = CurRuleset(); return (rs ~= "" and rs or "auto") .. "|" .. (Fac() == "A" and "A" or "H") end

local function LookupCI(t, key)
  if not IsTbl(t) or not IsStr(key) or key == "" then return nil end
  if t[key] ~= nil then return t[key] end
  local up = key:upper(); if t[up] ~= nil then return t[up] end
  local lw = key:lower()
  for k, v in pairs(t) do if IsStr(k) and k:lower() == lw then return v end end
  return nil
end

local function ReadHelperFacet()
  local root = _G.WuberHelperData
  if IsSec(root) or not IsTbl(root) then return nil, nil end
  local f, rs = Fac(), CurRuleset(); if f == "" or rs == "" then return root, nil end
  local ch = not IsSec(root.channels) and IsTbl(root.channels) and root.channels or nil
  local byR = ch and LookupCI(ch, rs) or nil
  local byF = IsTbl(byR) and (byR[f] or byR[f == "A" and "Alliance" or "Horde"]) or nil
  return root, IsTbl(byF) and byF or nil
end

local function ReadHelperHint()
  local root, byF = ReadHelperFacet()
  if not byF or IsSec(byF.live) then return nil, 0 end
  local lv = byF.live
  local hn = IsTbl(lv) and (lv.channel or lv.name) or (IsStr(lv) and lv) or (type(lv) == "number" and SlotName(floor(Num(lv, 0)))) or nil
  local tsR = (IsTbl(lv) and (lv.made or lv.ts or lv.updatedAt)) or byF.made or byF.ts or byF.updatedAt or (root and (root.made or root.ts or root.updatedAt))
  local nowE, tsN = Epoch(), tsR ~= nil and Num(tsR, 0) or 0
  if tsR ~= nil and not (tsN > 0 and tsN <= (nowE + 300) and (nowE - tsN) <= 86400) then return nil, 0 end
  local idx = FindSlot(hn); local nm = idx and SlotName(idx) or nil
  if idx and nm and not IsSkipped(nm:lower()) then ExpandLimit(idx); return idx, tsN end
  return nil, 0
end

local function ResolveStartSlot()
  if IsLocked() and not IsSkipped(S.ch:lower()) then local idx = FindSlot(S.ch); if idx then ExpandLimit(idx); return idx, false end end
  local nowE, sIdx, sTs, sFresh, sMap = Epoch(), nil, 0, false, OS.db and OS.db.stats and OS.db.stats.wuberLiveChannel
  if IsTbl(sMap) then
    local e = sMap[WorldKey()]
    local idx = FindSlot(IsTbl(e) and e.name or (IsStr(e) and e or nil))
    local nm = idx and SlotName(idx) or nil
    if idx and nm and not IsSkipped(nm:lower()) then
      sIdx = idx; local rt = IsTbl(e) and Num(e.ts, 0) or 0
      sTs = (rt > 0 and rt <= (nowE + 300)) and rt or 0; sFresh = (sTs > 0 and (nowE - sTs) <= 86400)
    end
  end
  local wIdx, wTs = ReadHelperHint()
  if wIdx and wTs > sTs then ExpandLimit(wIdx); return wIdx, false end
  if sIdx and sFresh then ExpandLimit(sIdx); return sIdx, true end
  local jIdx = FindJoinedSlot(true); if jIdx then return jIdx, false end
  if sIdx then ExpandLimit(sIdx); return sIdx, false end
  if wIdx then ExpandLimit(wIdx); return wIdx, false end
  return 1, false
end

local TryJoinCurrent, ArmEchoWatch, AdvanceFromSlot

local function JoinAndPing(withDisc)
  if IsChanBlocked() or S.lDef or Fac() == "" then S.defW = true; return end
  local cid, _, fresh = TryJoinCurrent()
  if cid > 0 and not fresh and not S.lock and S.pingSlot ~= S.slot then S.pingSlot = S.slot; Bridge:Ping()
  elseif withDisc then Bridge:WhisperDiscoveryRound(false) end
end

local function ArmPendJoin(cname, sIdx, oldC)
  if S.inLoad then S.pWalk = true; return end
  if oldC and oldC:lower() ~= cname:lower() then S.pLeave = oldC end
  S.pJoin, S.manual, S.tPJoin = cname, false, ClearT(S.tPJoin)
  S.tPJoin = After(JOIN_GAP, function()
    S.tPJoin = nil
    if IsTest() or S.lock or not Enabled() or S.pJoin ~= cname then return end
    if IsChanBlocked() or S.inLoad then S.defW = true; return end
    if ChanId(cname) > 0 then return end
    S.pJoin, S.pLeave, S.vSlot = nil, nil, nil
    if S.cap then S.manual = (S.ch == nil); EmitNet()
    elseif S.ch == nil then AdvanceFromSlot(cname, sIdx, false, false)
    elseif not S.tEcho and S.slot then ArmEchoWatch(S.ch, S.slot) end
  end)
end

local function FindWalkSlot()
  if Fac() == "" or S.cap then return false end
  for pass = 1, 2 do
    while S.wIdx <= S.wLim do local nm = SlotName(S.wIdx); if nm and not IsSkipped(nm:lower()) then return true end; S.wIdx = S.wIdx + 1 end
    if pass == 1 and not S.wWrap then S.wWrap, S.wIdx = true, 1 else break end
  end
  local anyH = false
  for i = 1, S.wLim do local nm = SlotName(i); if nm and IsSkipped(nm:lower()) and S.hSkip[nm:lower()] then anyH = true; break end end
  S.tWrap = ClearT(S.tWrap)
  if not anyH then
    S.skip, S.hSkip, S.wWrap, S.wIdx, S.silent, S.manual = {}, {}, false, 1, true, false
    S.tWrap = After(SILENCE_TTL, function() S.tWrap = nil; S.silent, S.wWrap = false, false end)
    return true
  end
  S.manual = (S.ch == nil); EmitNet(); Bridge:WhisperDiscoveryRound(false)
  S.tWrap = After(SILENCE_TTL, function()
    S.tWrap = nil; if not IsTest() and not S.lock and not S.cap and Enabled() then S.wWrap, S.wIdx = false, 1; JoinAndPing(true) end
  end)
  return false
end

local function ScheduleNextWalk(keep)
  if S.inLoad then S.pWalk = true; return false end
  if S.cap or S.lDef or Fac() == "" then return false end
  if keep and S.tWalk then return true end
  S.tWalk = ClearT(S.tWalk)
  if IsTest() or not FindWalkSlot() then return false end
  local now = Now(); local d = (S.nxtJoin > now) and (S.nxtJoin - now) or JOIN_GAP
  if S.nxtJoin <= now then S.nxtJoin = now + d end
  S.tWalk = After(d, function() S.tWalk = nil; if not IsTest() and Enabled() and not S.lock and not S.cap and not S.inLoad then JoinAndPing() end end)
  return true
end

AdvanceFromSlot = function(cname, sIdx, doLeave, isHard)
  S.tEcho, S.tPJoin, S.tConf = ClearT(S.tEcho), ClearT(S.tPJoin), ClearT(S.tConf)
  S.pingSlot, S.pJoin, S.awConf, S.rSav, S.rEx, S.silent = nil, nil, nil, false, false, false
  if IsTest() then S.tWalk = ClearT(S.tWalk); return end
  local now, low, clr = Now(), Str(cname, ""):lower(), false
  if low ~= "" then
    S.skip[low], S.hSkip[low], S.qPeers[low] = now + (isHard and 1800 or SILENCE_TTL), isHard and true or nil, nil
    if S.ch and S.ch:lower() == low then S.ch, S.slot, S.lock, clr = nil, nil, false, true; Bridge.ResetReachProofs() end
    if S.vSlot and sIdx == S.vSlot then S.vSlot = nil end
    if doLeave and IsFn(OS.LeaveChan) then OS.LeaveChan(cname) end
  end
  if sIdx and sIdx >= S.wIdx then S.wIdx = sIdx + 1 elseif not sIdx then S.wIdx = S.wIdx + 1 end
  S.nxtJoin = max(S.nxtJoin, now + JOIN_GAP)
  local ok = ScheduleNextWalk(false)
  if clr and ok then EmitNet() end
end

ArmEchoWatch = function(cname, sIdx)
  if S.lock or IsTest() or S.silent then return end
  if S.inLoad then S.pEcho = true; return end
  S.tEcho = ClearT(S.tEcho)
  S.tEcho = After(10, function()
    S.tEcho = nil
    if IsTest() or S.lock or not Enabled() then return end
    if IsChanBlocked() or S.inLoad then S.defW = true; return end
    if S.ch and S.ch:lower() == cname:lower() then
      if S.ownEcho > 0 and S.ownEcho >= S.sJoinAt and (IsBcast() or S.rSav or S.rEx) then return end
      AdvanceFromSlot(cname, sIdx, not IsWuberLoaded(), false)
    end
  end)
end

local function LockLiveChannel(hint)
  ResetIfFacChanged()
  local ch = StripChanPfx(hint)
  local idx = (ch ~= "") and FindSlot(ch) or nil; if ch ~= "" and not idx then return end
  local name = idx and SlotName(idx) or nil
  if not name and S.ch and ChanId(S.ch) > 0 then idx = S.slot or FindSlot(S.ch); if idx then name = S.ch end end
  if not name then idx, name = FindJoinedSlot(false) end
  if not name or ChanId(name) <= 0 or (IsLocked() and S.ch:lower() ~= name:lower()) then return end
  ExpandLimit(idx)
  local nowE, chg = Epoch(), (not S.lock) or (not S.ch) or (S.ch:lower() ~= name:lower()) or (S.slot ~= idx) or S.manual
  if not chg and (nowE - S.liveWr) < 60 and nowE >= S.liveWr then return end
  local sd = StatDb(); if not IsTbl(sd.wuberLiveChannel) then sd.wuberLiveChannel = {} end
  sd.wuberLiveChannel[WorldKey()], S.liveWr = { name = name, slot = idx or 1, ts = nowE }, nowE
  if not chg then return end
  S.ch, S.slot, S.lock, S.manual, S.vSlot, S.rSav, S.rEx, S.silent, S.awConf = name, idx, true, false, nil, false, false, false, nil
  if idx then S.wIdx = idx end
  S.skip[name:lower()], S.hSkip[name:lower()] = nil, nil; StopTimers(false); EmitNet()
end

local function JoinSlot(sIdx, isVoice)
  if S.lDef or Fac() == "" then return 0, nil, false end
  local name, oldC = SlotName(sIdx), S.ch; if not name then return 0, nil, false end
  ExpandLimit(sIdx); S.lastCh = name
  local cid, fresh, jerr = ChanId(name), false, nil
  if cid <= 0 then
    local now = Now()
    if (S.nxtJoin - now) > 0.05 then
      if isVoice and oldC and oldC:lower() ~= name:lower() then S.pLeave = oldC end
      if isVoice or not S.tWalk then ScheduleNextWalk(true) end
      return 0, nil, false
    end
    local cap = Num(OS.channelCap, 20)
    if IsFn(OS.GetChannelSlotStats) then
      local st = OS.GetChannelSlotStats()
      if st and Num(st.count, 0) >= cap then
        local st2 = LeaveOtherWuber(name:lower()) and OS.GetChannelSlotStats() or st
        if not st2 or Num(st2.count, 0) >= cap then MarkCapHit(); return 0, nil, false end
      end
    elseif S.cap then return 0, nil, false end
    S.tWalk, S.nxtJoin, fresh = ClearT(S.tWalk), now + JOIN_GAP, true
    cid, jerr = OS.JoinChan(name); if jerr == "channel_cap" then MarkCapHit(); return 0, nil, false end
  end
  if cid > 0 then
    S.pJoin, S.pLeave, S.tPJoin = nil, nil, ClearT(S.tPJoin)
    if S.slot ~= sIdx then S.sJoinAt = Now(); if not fresh and not S.slot then S.rEx = true end end
    S.ch, S.slot, S.manual = name, sIdx, false; if isVoice then S.vSlot, S.rSav, S.rEx = nil, false, false end
    HideChan(name); LeaveOld(oldC, name:lower()); ArmEchoWatch(name, sIdx)
    S.awConf, S.tConf = fresh and name or nil, ClearT(S.tConf)
    if fresh then
      S.tConf = After(3, function()
        S.tConf = nil; if IsTest() or S.lock or not Enabled() or S.awConf ~= name then return end
        S.awConf = nil; if S.slot == sIdx and ChanId(name) > 0 and S.pingSlot ~= sIdx then S.pingSlot = sIdx; Bridge:Ping() end
      end)
    elseif isVoice and S.pingSlot ~= sIdx then S.pingSlot = sIdx; Bridge:Ping() end
    EmitNet(); return cid, name, fresh
  end
  ArmPendJoin(name, sIdx, isVoice and oldC or nil); return 0, nil, false
end

local function SwitchToSlot(sIdx)
  if IsTest() or not Enabled() or type(sIdx) ~= "number" or sIdx < 1 or sIdx > 400 then return false end
  if IsChanBlocked() or S.lDef or S.cap or Fac() == "" then S.defW = true; return false end
  ResetIfFacChanged()
  local nm = SlotName(sIdx); if not nm or IsSkipped(nm:lower()) or IsLocked() then return false end
  ExpandLimit(sIdx); S.lock, S.rSav, S.rEx, S.silent = false, false, false, false
  S.wIdx, S.wInit, S.pingSlot, S.vSlot = sIdx, true, nil, sIdx
  Bridge.ResetReachProofs(); StopTimers(false); JoinSlot(sIdx, true); return true
end

local function RecordSlotVoice(dk, rawSlot, ch)
  if not dk or dk == "" or IsBlocked(dk, "driver") then return false end
  local sn = OptNum(rawSlot); if sn == nil then return false end
  sn = floor(sn); if sn < 1 or sn > 400 then return false end
  ExpandLimit(sn)
  local now, isCh, cur = Now(), (ch == "CHANNEL"), S.voices[dk]
  if cur then cur.viaCh = (cur.slot == sn) and (cur.viaCh or isCh) or isCh; cur.slot, cur.ts = sn, now
  else S.voices[dk] = { slot = sn, ts = now, viaCh = isCh } end
  if IsLocked() then
    if (now - S.vPrune) >= 60 or now < S.vPrune then S.vPrune = now; for k, v in pairs(S.voices) do if (now - v.ts) > 600 then S.voices[k] = nil end end end
    return false
  end
  local cnt, chOk, lat = {}, {}, {}
  S.vPrune = now
  for k, v in pairs(S.voices) do
    local nm = SlotName(v.slot)
    if (now - v.ts) > 600 or IsBlocked(k, "driver") then S.voices[k] = nil
    elseif nm and not IsSkipped(nm:lower()) then
      cnt[v.slot] = (cnt[v.slot] or 0) + 1; if v.viaCh then chOk[v.slot] = true end
      if not lat[v.slot] or v.ts > lat[v.slot] then lat[v.slot] = v.ts end
    end
  end
  local bS, bC, bT = nil, 0, -1
  for s, c in pairs(cnt) do if chOk[s] or c >= 3 then local t = lat[s] or 0; if c > bC or (c == bC and t > bT) then bS, bC, bT = s, c, t end end end
  if not bS or (bS == S.slot and S.ch and ChanId(S.ch) > 0) then return false end
  local bn = SlotName(bS)
  if bS == S.vSlot and (S.tWalk or (S.pJoin and bn and S.pJoin:lower() == bn:lower())) then return false end
  return SwitchToSlot(bS)
end

TryJoinCurrent = function()
  ResetIfFacChanged()
  if IsTest() or Fac() == "" then return 0, S.ch, false end
  if IsChanBlocked() or S.lDef then S.defW = true; return 0, S.ch, false end
  if not S.wInit then S.wIdx, S.rSav = ResolveStartSlot(); S.wInit = true end
  if not FindWalkSlot() then return 0, nil, false end
  return JoinSlot(S.wIdx, S.vSlot == S.wIdx)
end

local function ActiveChanId()
  ResetIfFacChanged()
  if IsTest() or Fac() == "" then return 0, S.ch end
  if S.ch and not IsSkipped(S.ch:lower()) then local c = ChanId(S.ch); if c > 0 then return c, S.ch end end
  if not S.wInit then local c, n = TryJoinCurrent(); return c, n end
  local idx, nm = FindJoinedSlot(true)
  if idx and nm and ChanId(nm) > 0 then
    S.ch, S.slot, S.wIdx, S.manual, S.lock, S.sJoinAt, S.rSav, S.rEx = nm, idx, idx, false, false, Now(), false, true
    ArmEchoWatch(nm, idx); return ChanId(nm), nm
  end
  local c, n = TryJoinCurrent(); return c, n
end

function Bridge.ResetWalk()
  if IsTest() or S.lock then return end
  S.cap = false; for k in pairs(S.skip) do if not S.hSkip[k] then S.skip[k] = nil end end
  S.wWrap, S.silent, S.tWrap = false, false, ClearT(S.tWrap)
  if (not S.ch or ChanId(S.ch) <= 0) and Enabled() and not S.lDef then S.wIdx = 1; JoinAndPing() end
end

function Bridge.ActiveChannelName()
  ResetIfFacChanged()
  if S.ch and S.ch ~= "" then return S.ch end
  if not S.wInit then local _, nm = FindJoinedSlot(true); if nm then return nm end end
  return S.lastCh or SlotName(1) or ""
end

function Bridge.NeedsManualJoin() return S.manual and true or false end

function Bridge.ReachFacts()
  local en = Enabled() and true or false
  local ch = en and Bridge.ActiveChannelName() or (S.ch or "")
  return {
    enabled = en, channel = ch, joined = (en and ch ~= "" and ChanId(ch) > 0) and true or false,
    locked = en and S.lock and true or false, needsManualJoin = en and S.manual and true or false,
    channelCapHit = en and S.cap and true or false, loginDeferred = en and S.lDef and true or false,
    lastOwnEchoAt = S.ownEcho, lastOtherHeardAt = S.otherAt,
  }
end

local function KnownDB() local d = StatDb(); if not IsTbl(d.wuberKnownDrivers) then d.wuberKnownDrivers = {} end; return d.wuberKnownDrivers end

local function PruneKnown()
  local known, nowE, now = KnownDB(), Epoch(), Now()
  if (now - S.mPrune) >= 60 or now < S.mPrune then
    S.mPrune = now
    for k, e in pairs(S.off) do if now >= e then S.off[k] = nil end end
    for k, t in pairs(S.wdDrv) do if (now - t) >= 60 then S.wdDrv[k] = nil end end
    for k, t in pairs(S.heard) do if (now - t) > 3600 then S.heard[k] = nil end end
    for k, v in pairs(S.ord) do if (now - v.ts) > (v.ahead and 120 or 900) then S.ord[k] = nil; S.ordN = max(0, S.ordN - 1) end end
  end
  local arr = {}
  for k, v in pairs(known) do
    if not IsTbl(v) or Str(v.rawName or v.name, "") == "" or (nowE - Num(v.ts, 0)) > 1209600 then known[k] = nil
    else arr[#arr + 1] = { key = k, ts = Num(v.ts, 0) } end
  end
  if #arr > 40 then sort(arr, SortTsDesc); for i = 41, #arr do known[arr[i].key] = nil end end
  return known
end

local function RecordKnown(who, rawS, isWh)
  local raw = FullName(rawS or who); local cl, k = Clean(raw), Key(raw)
  if cl == "" or k == "" or k == Key(PName()) then return end
  S.heard[k], S.gossip[k] = Now(), nil; if isWh then S.off[k] = nil end
  local known, nowE, rs, f, rm = KnownDB(), Epoch(), CurRuleset(), Fac(), OS.PlayerRealm()
  local ex = known[k]
  if IsTbl(ex) then ex.name, ex.rawName, ex.realm, ex.ts, ex.ruleset, ex.faction = cl, raw, rm, nowE, rs, f
  else known[k] = { name = cl, rawName = raw, realm = rm, ts = nowE, ruleset = rs, faction = f }; PruneKnown() end
end

local function EnqueueGossip(rawN, tsO)
  local cl, k = Clean(rawN), Key(rawN)
  if cl == "" or k == "" or k == Key(PName()) or IsBlocked(cl, "driver") then return false end
  local now = Now()
  if (S.heard[k] and (now - S.heard[k]) < 90) or (S.off[k] and now < S.off[k]) then return false end
  local ts = tsO or now
  if S.gossip[k] then S.gossip[k].name, S.gossip[k].ts = cl, ts; return true end
  local cnt, oK, oT = 0, nil, nil
  for gk, v in pairs(S.gossip) do cnt = cnt + 1; if not oT or v.ts < oT then oT, oK = v.ts, gk end end
  if cnt >= 40 and oK then S.gossip[oK] = nil end
  S.gossip[k] = { name = cl, ts = ts }; return true
end

local function CollectHelperPipe(tbl)
  if IsSec(tbl) or not IsTbl(tbl) then return 0 end
  local rows, now = {}, Now()
  for _, v in pairs(tbl) do
    if IsStr(v) and not IsSec(v) and v:find("|", 1, true) then
      local p = OS.Split(v, "|"); if p[1] and p[1] ~= "" and Str(p[2], ""):lower() == "d" then rows[#rows + 1] = { name = p[1], heard = Num(p[3], 0) } end
    end
  end
  if #rows == 0 then return 0 end
  sort(rows, function(a, b) return a.heard > b.heard end)
  local n = 0; for i = 1, min(40, #rows) do if EnqueueGossip(rows[i].name, now - i * 0.001) then n = n + 1 end end
  return n
end

local function CollectHelperDrivers(tbl)
  if IsSec(tbl) or not IsTbl(tbl) then return end
  local f, rs = Fac(), CurRuleset(); local fF = (f == "A") and "Alliance" or "Horde"
  local byR = (rs ~= "") and LookupCI(tbl, rs) or nil
  if IsTbl(byR) then tbl = IsTbl(byR[f] or byR[fF]) and (byR[f] or byR[fF]) or byR
  elseif IsTbl(tbl[f] or tbl[fF]) then tbl = tbl[f] or tbl[fF] end
  if CollectHelperPipe(tbl) > 0 then return end
  for k, v in pairs(tbl) do
    if not IsSec(v) then
      local nm = (IsStr(v) and not v:find("|", 1, true) and v)
        or (IsTbl(v) and (v.name or v.driver or (IsStr(k) and k or nil)))
        or ((type(v) == "number" or type(v) == "boolean") and IsStr(k) and k) or nil
      if nm and not IsSec(nm) then EnqueueGossip(nm) end
    end
  end
end

local function SeedFromHelper()
  if S.whd then return end
  local root, byF = ReadHelperFacet(); if not root then return end
  local rs, f = CurRuleset(), Fac()
  if rs ~= "" and f ~= "" then
    S.whd = true
    local byR = LookupCI(root, rs)
    local ft = IsTbl(byR) and (byR[f] or byR[f == "A" and "Alliance" or "Horde"]) or nil
    if IsTbl(ft) then CollectHelperPipe(ft) end
  end
  if byF and IsTbl(byF.drivers) then CollectHelperDrivers(byF.drivers) end
  if IsTbl(root.drivers) then CollectHelperDrivers(root.drivers) end
end

local function Encode(kind, fields)
  local parts, maxF = { kind, tostring(OS.PROTO) }, (kind == "S") and 64 or 48
  for i = 1, #fields do parts[i + 2] = San(fields[i], maxF) end
  local msg = tcat(parts, "~")
  if #msg > 250 and kind == "D" then
    for _, idx in ipairs({ 25, 17, 3 }) do
      if #msg <= 250 then break end
      local c = parts[idx]
      if c and c ~= "" then local ex = #msg - 250; parts[idx] = (ex >= #c) and "" or OS.TruncUtf8(c, #c - ex); msg = tcat(parts, "~") end
    end
  end
  return (#msg > 250) and OS.TruncUtf8(msg, 250) or msg
end

local function OnInvalidChan()
  if IsTest() or not Enabled() or not S.ch or (S.lock and ChanId(S.ch) > 0) then return end
  S.lock = false; AdvanceFromSlot(S.ch, S.slot, false, true)
end

local function SendChannel(kind, fields)
  if IsTest() then return true, "test_mode" end
  if not Enabled() then return false end
  local cid, cname = ActiveChanId(); if cid <= 0 then return false end
  local ok, sent = OS.ChannelOutbox.Enqueue(Bridge.prefix, kind, Encode(kind, fields), "CHANNEL", cid, cname, { adapterId = Bridge.id, onInvalidChan = OnInvalidChan })
  if ok then stats.tx = stats.tx + 1 end
  return ok, sent
end

local function SendWhisper(target, kind, fields)
  if IsTest() then return true, "test_mode" end
  if not Enabled() then return false, "disabled" end
  local cl = Clean(target); if cl == "" then return false, "target" end
  if cl:find("-", 1, true) and IsFn(OS.CompactTarget) then local ct = OS.CompactTarget(cl); if ct ~= "" then cl = ct end end
  local ok, err = OS.SendAddonMsg(Bridge.prefix, Encode(kind, fields), "WHISPER", cl)
  if ok then stats.tx = stats.tx + 1 end
  return ok, err
end

local function PruneWd(now)
  local k = {}; for i = 1, #S.wdSent do if (now - S.wdSent[i]) < 60 then k[#k + 1] = S.wdSent[i] end end
  S.wdSent = k; return #k
end

local function IsDiscElig(k, name, now, sk)
  return k ~= "" and k ~= sk and not IsBlocked(name, "driver")
    and not (S.off[k] and now < S.off[k]) and not (S.heard[k] and (now - S.heard[k]) < 90)
    and not (S.wdDrv[k] and (now - S.wdDrv[k]) < 60)
end

local function PumpWD()
  S.tWd = nil
  if IsTest() or not Enabled() then S.wdQ = {}; return end
  if #S.wdQ == 0 then return end
  if IsChanBlocked() then S.tWd = After(2, PumpWD); return end
  local now = Now(); if PruneWd(now) >= 12 then S.wdQ = {}; return end
  if (now - S.lastWd) < 1 then S.tWd = After(1 - (now - S.lastWd), PumpWD); return end
  local sk = Key(PName())
  while #S.wdQ > 0 do
    local it = trem(S.wdQ, 1); local k = it and it.key or ""
    if it and IsDiscElig(k, it.name, now, sk) then
      OS._suppressNotFoundUntil = max(Num(OS._suppressNotFoundUntil, 0), now + 6)
      local ok, err = SendWhisper(it.name, "Q", { S.peers and "1" or "", "", "", "", "", "", OS.VERSION })
      if ok then
        if it.isG then S.gossip[k] = nil end
        S.lastWd, S.wdDrv[k], S.wdSent[#S.wdSent + 1] = now, now, now
        if #S.wdQ > 0 and PruneWd(now) < 12 then S.tWd = After(1, PumpWD) end
      elseif err == "restricted" or err == "throttle" then tins(S.wdQ, 1, it); S.tWd = After(2, PumpWD)
      elseif it.isG then S.gossip[k] = nil end
      return
    end
  end
end

local function ResolveKnown(e, sk, curRs, curF, myRm)
  local tn = Str(e.rawName, "") ~= "" and e.rawName or Str(e.name, ""); if tn == "" then return nil, nil end
  local eRs, eRm = Str(e.ruleset, ""):upper(), Str(e.realm, "")
  if (curRs ~= "" and eRs ~= "" and eRs ~= curRs) or Str(e.faction, "") ~= curF then return nil, nil end
  if not tn:find("-", 1, true) and eRm ~= "" and myRm ~= "" and eRm:lower() ~= myRm:lower() then return nil, nil end
  local rk = Key(tn); return (rk ~= "" and rk ~= sk) and tn or nil, rk
end

function Bridge:WhisperDiscoveryRound(force)
  if IsTest() then S.tWd, S.wdQ = ClearT(S.tWd), {}; return 0, "test_mode" end
  if not Enabled() then return 0, "disabled" end
  local now = Now()
  if not force and (now - S.lastWdR) < 15 then return 0, "cooldown" end
  if PruneWd(now) >= 12 then return 0, "rate_limit" end
  SeedFromHelper()
  local sk, curRs, curF, myRm, qk = Key(PName()), CurRuleset():upper(), Fac(), OS.PlayerRealm(), {}
  for i = 1, #S.wdQ do if S.wdQ[i] and S.wdQ[i].key then qk[S.wdQ[i].key] = true end end
  local kL, gL = {}, {}
  for _, e in pairs(PruneKnown()) do
    local tn, rk = ResolveKnown(e, sk, curRs, curF, myRm)
    if tn and not qk[rk] and IsDiscElig(rk, tn, now, sk) then kL[#kL + 1] = { name = tn, key = rk, ts = Num(e.ts, 0), isG = false } end
  end
  sort(kL, SortTsDesc)
  for k, e in pairs(S.gossip) do if not qk[k] and IsDiscElig(k, e.name, now, sk) then gL[#gL + 1] = { name = e.name, key = k, ts = Num(e.ts, 0), isG = true } end end
  sort(gL, SortTsDesc)
  local added = 0
  for _, src in ipairs({ gL, kL }) do
    for i = 1, #src do if not qk[src[i].key] then qk[src[i].key] = true; S.wdQ[#S.wdQ + 1] = src[i]; added = added + 1 end end
  end
  if #S.wdQ == 0 then return 0 end
  S.lastWdR = now; if not S.tWd then PumpWD() end; return added
end

local IsLoginReady, StartLoginJoin

function Bridge:Init(host) hostRef = host; OS.RegisterPrefix(Bridge.prefix) end

function Bridge:SetEnabled(on)
  if on then
    OS.RegisterPrefix(Bridge.prefix); S.tLog = ClearT(S.tLog)
    local prev = S.ch; ResetWalkState()
    if prev and ChanId(prev) > 0 then S.ch = prev end
    S.nxtJoin, S.bcast, S.cap = 0, false, false
    if not IsTest() then
      if Fac() ~= "" and IsLoginReady() then S.lDef, S.lSet = false, false; JoinAndPing(true)
      else S.lDef, S.lSet, S.tLog = true, false, After(8, StartLoginJoin) end
    end
  else
    local old = S.ch; StopTimers(true)
    S.wdQ, S.pJoin, S.pLeave, S.awConf, S.bcast, S.defW, S.lDef, S.lSet = {}, nil, nil, nil, false, false, false, false
    Bridge.ResetReachProofs(); ResetWalkState()
    if old and not IsTest() and not IsWuberLoaded() and IsFn(OS.LeaveChan) then OS.LeaveChan(old) end
  end
end

local function OnlineCrewCnt(shift)
  if type(shift.onlineCrew) == "number" then return floor(shift.onlineCrew) end
  if IsTbl(shift.onlineCrew) then return #shift.onlineCrew end
  local drv, crew = OS.Driver, OS.db and OS.db.driver and OS.db.driver.crew
  if not drv or not IsTbl(crew) then return 0 end
  local n = 0
  for i = 1, #crew do
    local k = Key(crew[i])
    if k ~= "" and ((drv.crewOnline and drv.crewOnline[k]) or (drv.rosterKeys and drv.rosterKeys[k] and drv.rosterKeys[k].online)) then n = n + 1 end
  end
  return n
end

local function CloseFields(dest)
  local f = {}; for i = 1, 25 do f[i] = "" end
  f[1], f[26] = San(dest or "", 32), tostring(NextOrder())
  return f
end

function Bridge.BuildBeaconFields(shift)
  shift = IsTbl(shift) and shift or {}
  local f = {}; for i = 1, 35 do f[i] = "" end
  local mid, rs = floor(Num(shift.mapID, 0)), RulesetCode(shift.ruleset)
  local sid, st = IsFn(OS.ServerId) and OS.ServerId() or nil, Str(shift.state, "open"):lower()
  f[1] = San(shift.dest or "", 32)
  if mid > 0 then f[2], f[3], f[4] = tostring(mid), tostring(floor(Num(shift.x, 0) * 1000 + 0.5)), tostring(floor(Num(shift.y, 0) * 1000 + 0.5)) end
  f[5], f[6], f[7], f[8] = tostring(max(0, floor(Num(shift.price, 0)))), "", VALID_STATES[st] and st or "paused", (OnlineCrewCnt(shift) >= 2) and "0" or "1"
  local sn = OptNum(shift.seats); if sn ~= nil then f[9] = tostring(max(0, floor(sn))) end
  f[10], f[11], f[13] = Str(shift.faction, Fac()), OS.VERSION, tostring(max(0, floor(Num(shift.queue, 0))))
  f[14] = (S.otherAt > 0 and (Now() - S.otherAt) <= 180) and "1" or ""
  f[15], f[16], f[23] = San(shift.realm or OS.PlayerRealm(), 32), "1", San(shift.note or "", 48)
  f[25], f[26], f[27] = "", tostring(NextOrder()), (S.lock and S.slot) and tostring(S.slot) or ""
  f[29], f[32], f[34] = rs, (rs ~= "" and type(sid) == "number") and (rs .. tostring(sid)) or "", ""
  return f
end

function Bridge:BroadcastShift(shift)
  if not IsTbl(shift) then return false, "invalid" end
  if floor(Num(shift.price, 0)) < WUBER_MIN_PRICE then
    if S.bcast then S.bcast = false; SendChannel("X", CloseFields(shift.dest)) end
    return false, "price_below_wuber_min"
  end
  local ok, sent = SendChannel("D", Bridge.BuildBeaconFields(shift))
  if ok then S.bcast = true; if sent == "test_mode" or (type(sent) == "number" and sent > 0) then S.lastBc = Now() end end
  return ok, sent
end

function Bridge:CloseShift(shift) S.tQ, S.qPos, S.bcast = ClearT(S.tQ), {}, false; return SendChannel("X", CloseFields(shift and shift.dest or "")) end

function Bridge:Ping()
  if IsTest() then return true, "test_mode" end
  local ok, err = SendChannel("Q", { S.peers and "1" or "", "", "", "", "", "", OS.VERSION, OS.NewId():sub(1, 4) })
  local q = self:WhisperDiscoveryRound(false)
  return (ok or (type(q) == "number" and q > 0)) and true or false, err
end

function Bridge:BroadcastBounty(place, copper, minsLeft)
  if IsTest() then return true, "test_mode" end
  if not Enabled() then return false, "disabled" end
  local cp, fac, cleanP = min(BTY_MAX, max(0, floor(Num(copper, 0)))), Fac(), San(place, 32)
  if cleanP == "" then return false, "place" end
  if fac == "" then return false, "faction" end
  local fields = { cleanP, tostring(cp), fac, tostring(max(1, min(60, floor(Num(minsLeft, cp == 0 and 1 or 30))))) }
  local okC, errC = SendChannel("W", fields)
  local now, sk, curRs, myRm, cands = Now(), Key(PName()), CurRuleset():upper(), OS.PlayerRealm(), {}
  for _, e in pairs(PruneKnown()) do
    local tn, rk = ResolveKnown(e, sk, curRs, fac, myRm)
    local hAt = rk and S.heard[rk] or nil
    if tn and hAt and (now - hAt) <= 330 and not IsBlocked(tn, "driver") and not (S.off[rk] and now < S.off[rk]) then
      cands[#cands + 1] = { name = tn, rec = hAt, ts = Num(e.ts, 0) }
    end
  end
  sort(cands, function(a, b) return a.rec ~= b.rec and a.rec > b.rec or a.ts > b.ts end)
  local ws = 0; for i = 1, min(6, #cands) do if SendWhisper(cands[i].name, "W", fields) then ws = ws + 1 end end
  local tot = ((okC and type(errC) == "number") and errC or 0) + ws
  return (okC or ws > 0) and true or false, (okC or ws > 0) and tot or (errC or "no_channel")
end

function Bridge:SendRequest(target, req)
  local dest = (req.destWire and req.destWire ~= "") and req.destWire or nil
  if not dest then
    local c = S.dWire[Key(target)]
    if c and c ~= "" and req.dest and OS.Places and OS.Places.Normalize then
      local _, ck = OS.Places.Normalize(c); local _, rk = OS.Places.Normalize(req.dest)
      if ck ~= "" and ck == rk then dest = c end
    end
  end
  return SendWhisper(target, "R", { req.id, San(dest or req.dest or "", 32), req.price or 0, "0", "0", OS.VERSION })
end
function Bridge:SendAccept(target, id, price, eta) return SendWhisper(target, "A", { id, price or 0, eta or 0 }) end
function Bridge:SendDecline(target, id, reason) if id then S.qPos[Str(id, "")] = nil end; return SendWhisper(target, "N", { id, reason or "busy" }) end
function Bridge:SendCancel(target, id) if id then S.qPos[Str(id, "")] = nil end; return SendWhisper(target, "C", { id }) end
function Bridge:SendQueuePos(target, id, pos, eta)
  local k, p = Str(id, ""), floor(Num(pos, 0))
  if k ~= "" and S.qPos[k] == p then return true end
  local ok, err = SendWhisper(target, "P", { id, p, floor(Num(eta, 0)) })
  if ok and k ~= "" then S.qPos[k] = p end; return ok, err
end
function Bridge:SendStage(target, id, stage, payee, crew)
  local st = Str(stage, "invited"):lower()
  if st == "ingroup" then return true, "skipped" end
  if st == "done" and id then S.qPos[Str(id, "")] = nil end
  if st == "portal" then st = "waiting" end
  local f = { id, st }
  if payee or (IsTbl(crew) and #crew > 0) then
    f[3] = San(payee or "", 64)
    if IsTbl(crew) then for i = 1, min(6, #crew) do f[3 + i] = San(crew[i], 64) end end
  end
  return SendWhisper(target, "S", f)
end
function Bridge:SendLanded(target, id) return SendWhisper(target, "L", { id }) end
function Bridge:SendSummonAccepted(target, id) return SendWhisper(target, "Y", { id }) end
function Bridge:Stats() return { rx = stats.rx, tx = stats.tx, dropped = stats.dropped, seen = hostRef and hostRef.GetSightingCount(Bridge.id) or 0, channel = Bridge.ActiveChannelName() } end

local function IngestRelay(raw)
  local enq, seen = 0, 0
  for tok in Str(raw, ""):gmatch("[^,;]+") do
    if seen >= 8 then break end
    local nm = (tok:match("^([^|:]+)") or ""):match("^%s*(.-)%s*$") or ""
    if #nm >= 2 and nm:match("%a") then seen = seen + 1; if EnqueueGossip(nm) then enq = enq + 1 end end
  end
  return enq
end

local function NoteChanQPeer(ch, sk)
  local lw = ch:lower(); if lw == "" or sk == "" then return false end
  local t = S.qPeers[lw]; if not t then t = {}; S.qPeers[lw] = t end
  t[sk] = true; local n = 0; for _ in pairs(t) do n = n + 1; if n >= 2 then return true end end
  return false
end

local function ReplyWhisperQ(rawS, who)
  if OS.Driver.NoteRiderAsk then OS.Driver.NoteRiderAsk() end
  local sh = OS.Driver.GetShift()
  if floor(Num(sh.price, 0)) >= WUBER_MIN_PRICE then
    local wk, nowT = Key(who), Now()
    for k, ts in pairs(S.whQ) do if (nowT - ts) >= 60 then S.whQ[k] = nil end end
    if wk ~= "" and (nowT - (S.whQ[wk] or -999)) >= 10 and (nowT - S.globWhQ) >= 2 then
      if SendWhisper(rawS, "D", Bridge.BuildBeaconFields(sh)) then S.whQ[wk], S.globWhQ = nowT, nowT end
    end
  end
end

function Bridge.HandleMessage(message, dist, sender, chanName)
  if not Enabled() then return end
  if IsSec(message) then Drop(); return end
  local msg = Str(message, "")
  if msg == "" or #msg > 255 then if msg ~= "" then Drop() end; return end
  local parts = OS.Split(msg, "~")
  local kind, proto = parts[1], Num(parts[2], 0)
  if not kind or proto ~= OS.PROTO then Drop(); return end
  local rawS = FullName(sender); local who, ch = Clean(rawS), Str(dist, ""):upper()
  if who == "" then Drop(); return end

  local isGrp = (ch == "GUILD" or ch == "PARTY" or ch == "RAID")
  local okCh = (kind == "D" or kind == "X" or kind == "W" or kind == "VG") and (ch == "CHANNEL" or ch == "WHISPER")
    or (kind == "Q" and (ch == "CHANNEL" or ch == "WHISPER" or isGrp))
    or (kind == "K" and (ch == "WHISPER" or isGrp)) or (ch == "WHISPER")
  if not okCh then Drop(); return end

  local isSelf, sk = (Key(who) == Key(PName())), Key(rawS)
  if ch == "CHANNEL" and IsSec(chanName) then Drop(); return end
  local cleanCh = StripChanPfx(chanName); local isWNet = (cleanCh:lower() == "wubernet")
  if ch == "CHANNEL" and ((chanName ~= nil and cleanCh == "") or (cleanCh ~= "" and not isWNet and not FindSlot(cleanCh))) then Drop(); return end
  if kind == "VG" then Drop(); if isSelf or not IsBlocked(rawS, "any") then IncStat("ignoredVigProofs") end; return end

  local f, blkAny = {}, (not isSelf) and IsBlocked(rawS, "any")
  for i = 3, #parts do f[i - 2] = parts[i] end
  local isActCh = S.ch ~= nil and ((cleanCh == "" and chanName == nil) or cleanCh:lower() == S.ch:lower())
  if ch == "CHANNEL" and (kind == "D" or kind == "Q") then
    if isSelf then if not isWNet and isActCh then S.ownEcho = Now() end
    elseif not blkAny then if not isWNet and isActCh then S.otherAt = Now() end; S.peers = true end
  elseif not isSelf and not blkAny then S.peers = true end
  if ch == "WHISPER" and not isSelf and sk ~= "" then S.off[sk] = nil end

  if kind == "D" then
    if not isSelf and IsBlocked(rawS, "driver") then Drop(); return end
    local myC, rxC = RulesetCode(), Str(f[29], ""):upper()
    if myC ~= "" and rxC ~= "" and rxC:match("^[A-J]$") and rxC ~= myC then
      local sid = IsFn(OS.ServerId) and OS.ServerId() or nil
      if not (type(sid) == "number" and Str(f[32], ""):upper() == (rxC .. tostring(sid))) then Drop(); return end
    end
    if not AcceptOrder(sk, f[26], false) then Drop(); return end
    IncVig(f[25], "ignoredVigFlags"); IncVig(f[34], "ignoredVigProofs"); stats.rx = stats.rx + 1
    local dest, rawSt = San(f[1] or "", 32), Str(f[7], ""):lower()
    local st, sn = VALID_STATES[rawSt] and rawSt or "paused", (f[9] and f[9] ~= "") and OptNum(f[9]) or nil
    local mid = (f[2] and f[2] ~= "") and floor(Num(f[2], 0)) or 0
    local ahead = (f[28] and f[28] ~= "") and max(0, floor(Num(f[28], 0))) or 0
    if st == "offline" then S.voices[sk], S.dWire[sk] = nil, nil end
    local acc = hostRef.ReportDriver(Bridge.id, {
      name = who, rawName = rawS, dest = dest, destWire = dest, mapID = mid,
      x = (mid > 0 and f[3] and f[3] ~= "") and (Num(f[3], 0) / 1000) or 0,
      y = (mid > 0 and f[4] and f[4] ~= "") and (Num(f[4], 0) / 1000) or 0,
      price = Num(f[5], 0), state = st, seats = sn and max(0, floor(sn)) or nil, faction = f[10] or "",
      queue = max(Num(f[13], 0), ahead), ahead = ahead, realm = San(f[15] or "", 32), note = f[23] or "", readOnly = false,
    })
    local mf = Fac()
    if acc and dest ~= "" and st ~= "offline" and not isSelf and mf ~= "" and Str(f[10], ""):upper():sub(1, 1) == mf then
      S.dWire[sk] = dest; RecordKnown(who, rawS, ch == "WHISPER")
      if f[35] and f[35] ~= "" and IngestRelay(f[35]) > 0 then Bridge:WhisperDiscoveryRound(false) end
      local sw = (st == "open" and f[27] and f[27] ~= "") and RecordSlotVoice(sk, f[27], ch) or false
      if ch == "CHANNEL" and not isWNet and not sw then LockLiveChannel(cleanCh) end
    end
  elseif kind == "X" then
    if not isSelf and IsBlocked(rawS, "driver") then Drop(); return end
    if not AcceptOrder(sk, (f[26] and f[26] ~= "") and f[26] or f[2], true) then Drop(); return end
    stats.rx, S.voices[sk], S.dWire[sk] = stats.rx + 1, nil, nil
    if isSelf and not IsTest() and IsBcast() then
      local now = Now(); if (now - S.lastSX) >= 30 then S.lastSX = now; Bridge:BroadcastShift(OS.Driver.GetShift()) end; return
    end
    hostRef.RemoveDriver(Bridge.id, who)
  elseif kind == "Q" then
    if blkAny then Drop(); return end
    stats.rx = stats.rx + 1
    if ch == "CHANNEL" and not isSelf and not isWNet and NoteChanQPeer(cleanCh ~= "" and cleanCh or (S.ch or ""), sk) then LockLiveChannel(cleanCh) end
    IncVig(f[3], "ignoredVigFlags")
    if not IsTest() and IsBcast() and not isSelf then
      if ch == "WHISPER" or isGrp then if not IsBlocked(rawS, "rider") then ReplyWhisperQ(rawS, who) end
      elseif (Now() - S.lastBc) >= Q_QUIET and not S.tQ then
        S.tQ = After(0.5 + math.random() * 2.5, function()
          S.tQ = nil; if not IsTest() and Enabled() and IsBcast() and (Now() - S.lastBc) >= Q_QUIET then Bridge:BroadcastShift(OS.Driver.GetShift()) end
        end)
      end
    end
  elseif kind == "K" then
    if isSelf or IsBlocked(rawS, "driver") then Drop(); return end
    stats.rx = stats.rx + 1
    local enq = 0
    for i = 1, min(8, #f) do
      local raw = Str(f[i], ""):match("^%s*(.-)%s*$") or ""
      if raw ~= "" then
        local nm, ageS = raw:match("^(.-):(%-?%d+%.?%d*)$"); local ok = true
        if nm then local am = Num(ageS, 10); if am < 0 or am >= 10 then ok = false else raw = nm end
        elseif raw:find(":", 1, true) then ok = false end
        if ok and EnqueueGossip(raw) then enq = enq + 1 end
      end
    end
    if enq > 0 then Bridge:WhisperDiscoveryRound(false) end
  elseif kind == "W" then
    if blkAny then Drop(); return end
    local pl, cp, fc = San(f[1] or "", 32), OptNum(f[2]), Str(f[3], ""):upper():sub(1, 1)
    if pl == "" or cp == nil or cp < 0 or cp > BTY_MAX or (fc ~= "H" and fc ~= "A") or fc ~= Fac() then Drop(); return end
    stats.rx = stats.rx + 1
  elseif ch == "WHISPER" then
    local id = f[1]; if not IsValidReqId(id) then Drop(); return end
    local okK, evt = true, nil
    if kind == "R" then hostRef.OnIncomingRequest(Bridge.id, { id = id, rider = who, rawRider = rawS, dest = f[2] or "", price = Num(f[3], 0), version = f[6] or "" })
    elseif kind == "A" then evt = { price = OptNum(f[2]), eta = Num(f[3], 0) }
    elseif kind == "N" then local r = San(f[2] or "busy", 32); evt = { reason = r ~= "" and r or "busy" }
    elseif kind == "C" then S.qPos[id], evt = nil, {}
    elseif kind == "P" then evt = { pos = Num(f[2], 0), eta = Num(f[3], 0) }
    elseif kind == "S" then
      local st = Str(f[2], ""):lower(); if st == "waiting" then st = "portal" end
      local free = (st == "gift" and Str(f[3], ""):lower() == "g") or nil
      local rp, cr = (not free and f[3]) and Clean(f[3]) or "", {}
      for i = 4, 9 do if f[i] and f[i] ~= "" then local c = Clean(f[i]); if c ~= "" then cr[#cr + 1] = c end end end
      evt = { stage = st, free = free, payee = rp ~= "" and rp or nil, crew = #cr > 0 and cr or nil }
    elseif kind == "L" or kind == "Y" then evt = {}
    elseif kind == "T" then return
    else okK = false; Drop() end
    if evt then evt.kind, evt.id, evt.from = kind, id, who; hostRef.OnRideEvent(Bridge.id, evt) end
    if okK then stats.rx = stats.rx + 1 end
  end
end

IsLoginReady = function()
  if Fac() == "" then return false end
  if not IsFn(GetChannelName) then return true end
  local ok, id = pcall(GetChannelName, 1)
  return (ok and not IsSec(id) and type(id) == "number" and id > 0) or (FindJoinedSlot(false) ~= nil)
end

StartLoginJoin = function()
  S.tLog = ClearT(S.tLog)
  if Fac() == "" then S.lDef, S.lSet = true, false; return end
  S.lDef, S.lSet = false, false; if not IsTest() and Enabled() then JoinAndPing(true) end
end

local function ResumeDefWalk()
  if IsTest() or not Enabled() or IsChanBlocked() or S.inLoad then return end
  if #S.wdQ > 0 and not S.tWd then PumpWD() end
  if S.lDef then if IsLoginReady() then StartLoginJoin() end; return end
  if not S.defW then return end
  S.defW = false; if S.lock or S.cap then return end
  if S.ch and ChanId(S.ch) > 0 then if not S.tEcho then ArmEchoWatch(S.ch, S.slot) end else JoinAndPing() end
end

local function NoticeChan(cStr, cBase)
  if IsSec(cBase) and IsSec(cStr) then return "" end
  local c = Str(cBase, ""); if c == "" then c = StripChanPfx(cStr) end
  return c:match("^%s*(.-)%s*$") or ""
end

local function FailSlot(idx, doLeave)
  local nm = SlotName(idx); if not nm then return end
  if S.pJoin and S.pJoin:lower() == nm:lower() then S.pJoin, S.tPJoin = nil, ClearT(S.tPJoin) end
  AdvanceFromSlot(nm, idx, doLeave, true)
end

local function HandleChannelNotice(_, nType, _, _, cStr, _, _, _, _, cBase)
  if IsTest() or not Enabled() then return end
  local nt = Str(nType, ""):upper()
  if not REFUSALS[nt] and nt ~= "YOU_LEFT" and nt ~= "YOU_JOINED" and nt ~= "YOU_CHANGED" then return end
  if S.cap and nt == "YOU_LEFT" then S.cap, S.manual = false, false; EmitNet(); if not S.ch and not S.lock and not S.lDef then ScheduleNextWalk(false) end end
  local cname = NoticeChan(cStr, cBase); ResetIfFacChanged()
  local idx = (cname ~= "") and FindSlot(cname) or nil
  if not idx then
    if S.lDef and nt == "YOU_JOINED" and IsLoginReady() and not S.lSet then S.lSet, S.tLog = true, ClearT(S.tLog); S.tLog = After(2, StartLoginJoin) end
    return
  end
  if S.lDef and nt == "YOU_JOINED" then S.tLog, S.lDef, S.lSet = ClearT(S.tLog), false, false end
  local nm = SlotName(idx); if not nm then return end
  local low = nm:lower(); ExpandLimit(idx)
  if nt == "YOU_JOINED" or nt == "YOU_CHANGED" then
    if IsLocked() and S.slot ~= idx then return end
    local prevC = S.pLeave or S.ch
    S.pJoin, S.pLeave, S.awConf, S.tPJoin, S.tConf = nil, nil, nil, ClearT(S.tPJoin), ClearT(S.tConf)
    if S.slot ~= idx then S.sJoinAt, S.rSav, S.rEx = Now(), false, false end
    S.ch, S.slot, S.wIdx, S.wInit, S.manual, S.skip[low], S.hSkip[low], S.tWalk = nm, idx, idx, true, false, nil, nil, ClearT(S.tWalk)
    if S.vSlot == idx then S.vSlot = nil end
    if nt == "YOU_JOINED" then HideChan(nm); LeaveOld(prevC, low) end
    if not S.lock then ArmEchoWatch(S.ch, idx); if S.pingSlot ~= idx then S.pingSlot = idx; Bridge:Ping() end end
    if nt == "YOU_JOINED" and IsBcast() then Bridge:BroadcastShift(OS.Driver.GetShift()) end
    EmitNet(); return
  end
  if nt == "YOU_LEFT" and ((S.slot ~= nil and idx ~= S.slot) or (S.slot == nil and IsSkipped(low))) then return end
  if nt == "CHANNEL_PASSWORD_REQUEST" or nt == "WRONG_PASSWORD" then HidePwd() end
  FailSlot(idx, nt ~= "YOU_LEFT")
end

local function HandlePwdReq(_, ch) if not IsTest() and Enabled() then local i = FindSlot(StripChanPfx(ch)); if i then HidePwd(); FailSlot(i, true) end end end

local function HandleNoticeUser(_, nType, tgt, _, cStr, _, _, _, _, cBase)
  if IsTest() or not Enabled() then return end
  local nt = Str(nType, ""):upper()
  if nt ~= "PASSWORD_CHANGED" and nt ~= "PLAYER_KICKED" and nt ~= "PLAYER_BANNED" and nt ~= "BANNED" then return end
  local idx = FindSlot(NoticeChan(cStr, cBase)); if not idx then return end
  if nt ~= "PASSWORD_CHANGED" then
    local t = Str(tgt, ""); if t == "" or Key(t) == Key(PName()) then FailSlot(idx, false) end
  else
    local nm = SlotName(idx); HidePwd()
    if S.slot == idx or (S.pJoin and nm and S.pJoin:lower() == nm:lower()) then FailSlot(idx, true) end
  end
end

local function FmtPat(g, cap) return "^" .. g:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%%%%d%%%$[ds]", cap):gsub("%%%%[ds]", cap) .. "$" end

local function IsCapMsg(s)
  local lw = s:lower()
  if lw:find("maximum number of channels", 1, true) or lw:find("too many chat channels", 1, true) then return true end
  for _, g in ipairs({ _G.ERR_TOO_MANY_CHAT_CHANNELS, _G.ERR_CHAT_CHANNEL_LIMIT_EXCEEDED }) do
    if not IsSec(g) and IsStr(g) and g ~= "" and (s == g or ((g:find("%%[ds]") or g:find("%%%d%$[ds]")) and s:match(FmtPat(g, ".+")))) then return true end
  end
  return false
end

local function ParseNotFound(s)
  local fmt = (not IsSec(_G.ERR_CHAT_PLAYER_NOT_FOUND_S) and IsStr(_G.ERR_CHAT_PLAYER_NOT_FOUND_S)) and _G.ERR_CHAT_PLAYER_NOT_FOUND_S or nil
  if fmt and (fmt:find("%%s") or fmt:find("%%%d%$s")) then
    if fmt ~= S.nfFmt then S.nfFmt, S.nfPat = fmt, FmtPat(fmt, "(.+)") end
    local nm = s:match(S.nfPat); if nm and nm ~= "" then return nm end
  end
  local q = s:match("No player named '(.+)' is currently playing") or s:match("No player named '(.+)'") or s:match("No player named ([^%.]+)")
  return (q and q ~= "") and q or nil
end

local function HandleSystemMsg(_, msg)
  if not hostRef or IsSec(msg) or IsTest() then return end
  local wOn, nOn = Enabled(), hostRef.IsEnabled("native")
  if not (wOn or nOn) then return end
  local s = Str(msg, ""); if s == "" then return end
  if wOn and IsCapMsg(s) then MarkCapHit(); return end
  local miss = ParseNotFound(s); if not miss then return end
  local k = Key(miss); if k == "" then return end
  if wOn then
    S.off[k], S.gossip[k] = Now() + 360, nil
    for i = #S.wdQ, 1, -1 do if S.wdQ[i] and S.wdQ[i].key == k then trem(S.wdQ, i) end end
    hostRef.RemoveDriver("wuber", miss)
  end
  hostRef.RemoveDriver("native", miss); OS.Emit("DRIVER_UNREACHABLE", miss)
end

OS.RegisterEvent("CHAT_MSG_ADDON", function(_, pfx, m, d, s, _, _, _, ch) if Str(pfx, "") == Bridge.prefix then Bridge.HandleMessage(m, d, s, ch) end end)
OS.RegisterEvent("CHAT_MSG_CHANNEL_NOTICE", HandleChannelNotice)
OS.RegisterEvent("CHAT_MSG_CHANNEL_NOTICE_USER", HandleNoticeUser)
OS.RegisterEvent("CHANNEL_PASSWORD_REQUEST", HandlePwdReq)
OS.RegisterEvent("CHAT_MSG_SYSTEM", HandleSystemMsg)
for _, ev in ipairs({ "PLAYER_REGEN_ENABLED", "ADDON_RESTRICTION_STATE_CHANGED", "ZONE_CHANGED_NEW_AREA", "PLAYER_ENTERING_WORLD" }) do OS.RegisterEvent(ev, ResumeDefWalk) end
OS.RegisterEvent("LOADING_SCREEN_ENABLED", function()
  S.inLoad, S.pEcho, S.pWalk = true, S.tEcho ~= nil, (S.tWalk ~= nil or S.tPJoin ~= nil)
  S.tEcho, S.tWalk, S.tPJoin, S.tConf = ClearT(S.tEcho), ClearT(S.tWalk), ClearT(S.tPJoin), ClearT(S.tConf)
end)
OS.RegisterEvent("LOADING_SCREEN_DISABLED", function()
  S.inLoad = false; if IsTest() or not Enabled() then S.pEcho, S.pWalk = false, false; return end
  local pe, pw = S.pEcho, S.pWalk; S.pEcho, S.pWalk = false, false
  if not S.lock and not S.cap then if pe and S.ch and ChanId(S.ch) > 0 then ArmEchoWatch(S.ch, S.slot) elseif pw then ScheduleNextWalk(false) end end
  ResumeDefWalk()
end)
OS.RegisterEvent("PLAYER_LOGIN", function()
  if IsTest() or not (OS.AdapterHost and OS.AdapterHost.IsEnabled(Bridge.id)) then return end
  if IsLoginReady() then StartLoginJoin()
  else S.lDef, S.lSet, S.tLog = true, false, ClearT(S.tLog); S.tLog = After(8, StartLoginJoin) end
end)

OS.AdapterHost.Register(Bridge)
