local addonName, OS = ...
if type(OS) ~= "table" then OS = {} end
_G.OpenSummon = OS
local type, pcall, pairs, tostring, tonumber, next, select = type, pcall, pairs, tostring, tonumber, next, select
local floor, max, min, huge = math.floor, math.max, math.min, math.huge
local tconcat, tremove, sbyte, schar = table.concat, table.remove, string.byte, string.char
local function IsFn(v) return type(v) == "function" end
local function IsTbl(v) return type(v) == "table" end
local function IsStr(v) return type(v) == "string" end
local function IsNum(v) return type(v) == "number" end
local function Trim(s) return s:match("^%s*(.-)%s*$") or "" end
OS.NAME, OS.DISPLAY_NAME, OS.PROTO, OS.SOUL_SHARD_ID = addonName or "OpenSummon", "OpenSummons", 1, 6265
OS.VERSION = "0.3.3"
local function IsSecret(v)
 if v ~= nil and type(issecretvalue) == "function" then
  local ok, res = pcall(issecretvalue, v)
  if ok and res then return true end
 end
 return false
end
local function NS(v) return not IsSecret(v) end
OS.IsSecret = IsSecret
function OS.Plain(v, fb) if IsSecret(v) then return fb end; return v end
local function Str(v, fb)
 if IsSecret(v) then return fb or "" end
 local t = type(v)
 if t == "string" then return v end
 if t == "number" or t == "boolean" then return tostring(v) end
 return fb or ""
end
OS.Str = Str
local function OptNum(v)
 if v == nil or IsSecret(v) then return nil end
 local n = tonumber(v)
 if n == nil or n ~= n or n == huge or n == -huge then return nil end
 return n
end
OS.OptNum = OptNum
local function Num(v, fb) local n = OptNum(v); if n == nil then return fb or 0 end; return n end
OS.Num = Num
function OS.TruncUtf8(s, maxBytes)
 local str, lim = Str(s, ""), floor(Num(maxBytes, 0))
 if lim <= 0 then return "" end
 if #str <= lim then return str end
 local cut, nb = lim, sbyte(str, lim + 1)
 if nb and nb >= 128 and nb <= 191 then
  while cut > 0 do
   local b = sbyte(str, cut)
   cut = cut - 1
   if not b or b < 128 or b > 191 then break end
  end
 end
 return cut <= 0 and "" or str:sub(1, cut)
end
function OS.Sanitize(v, maxLen)
 local s = Trim(Str(v, ""):gsub("[%c~|]", " "):gsub("%s+", " "))
 if maxLen and #s > maxLen then s = Trim(OS.TruncUtf8(s, maxLen)) end
 return s
end
local function CleanFull(s)
 if s == "" or not s:find("[%c~|%s]") then return s end
 return Trim(s:gsub("[%c~|]", " "):gsub("%s+", " "))
end
function OS.FullName(name) return CleanFull(Str(name, "")) end
local function FoldLower(s)
 local low = s:lower()
 if not low:find("[\195\208]") then return low end
 return (low:gsub("([\195\208])([\128-\191])", function(a, b)
  local b1, b2 = sbyte(a), sbyte(b)
  if b1 == 195 then if b2 >= 128 and b2 <= 158 and b2 ~= 151 then return "\195" .. schar(b2 + 32) end
  elseif b2 == 129 then return "\209\145"
  elseif b2 >= 144 and b2 <= 159 then return "\208" .. schar(b2 + 32)
  elseif b2 >= 160 and b2 <= 175 then return "\209" .. schar(b2 - 32) end
 end))
end
local function RawRealmVal(fn)
 if not IsFn(fn) then return "" end
 local ok, r = pcall(fn)
 return (ok and NS(r) and IsStr(r) and r ~= "") and r or ""
end
local function SplitDash(s)
 local d = s:find("-", 1, true)
 if not d then return nil end
 return Trim(s:sub(1, d - 1)), Trim(s:sub(d + 1))
end
local cRR, cRC = nil, nil
local function GetOwnRealmComp()
 local own = OS.PlayerRealm()
 if own == "" or own == "Unknown" then return nil end
 if own ~= cRR then cRR, cRC = own, FoldLower(own):gsub("[%s'%-]+", "") end
 return cRC ~= "" and cRC or nil
end
local function StripOwnRealm(full)
 if not full:find("-", 1, true) then return full, false end
 local w, st = full, false
 local tail = Trim(w:gsub("%-[Cc][Aa][Mm][Ww][Oo][Ww][%w%s_%-]*$", ""))
 if tail ~= "" and tail ~= w then w, st = tail, true end
 local tw = w:match("^(%S+ [^%s%-]+)%-.+$")
 if tw then return tw, true end
 local b, t = w:match("^(.-)%-([^%-]+)$")
 if b and b ~= "" and t and t:find("%d") then
  local tl = t:lower()
  if tl:find("realm%d") or tl:find("^eu%d") or tl:find("^us%d") then return b, true end
 end
 local oc = GetOwnRealmComp()
 if oc then
  local pos = 1
  while true do
   local d = w:find("-", pos, true)
   if not d then break end
   local b, r = Trim(w:sub(1, d - 1)), Trim(w:sub(d + 1))
   if b ~= "" and r ~= "" and FoldLower(r):gsub("[%s'%-]+", "") == oc then return b, true end
   pos = d + 1
  end
 end
 return w, st
end
function OS.CleanName(name)
 local full = OS.FullName(name)
 if full == "" then return "" end
 return (StripOwnRealm(full))
end
function OS.Key(name)
 local s = Str(name, "")
 if s == "" then return "" end
 if not s:find("[%c~|%s%-\195\208]") then return s:lower() end
 local full = CleanFull(s)
 if full == "" then return "" end
 local low = FoldLower((StripOwnRealm(full)))
 local b, r = SplitDash(low)
 if b then
  r = r:gsub("[%s'%-]+", "")
  if b ~= "" and r ~= "" then return b .. "-" .. r end
 end
 return low
end
function OS.IsSelf(name)
 local pk = OS.Key(OS.PlayerName())
 if pk == "" then return false end
 local k = OS.Key(name)
 if k == "" then return false end
 if k == pk then return true end
 local raw = FoldLower(OS.CleanName(name))
 if pk:find(" ", 1, true) then
  local pd = pk:gsub("%s+", "-")
  return raw == pd or raw:sub(1, #pk + 1) == (pk .. "-") or raw:sub(1, #pd + 1) == (pd .. "-")
 end
 return GetOwnRealmComp() == nil and raw:sub(1, #pk + 1) == (pk .. "-") or false
end
function OS.CompactTarget(name, forSlash)
 local s = OS.CleanName(name)
 if s == "" then return "" end
 local b, r = SplitDash(s)
 if b then
  r = r:gsub("[%s'%-]+", "")
  if b ~= "" and r ~= "" then return b .. "-" .. r end
  return b ~= "" and b or s
 end
 return forSlash and (s:gsub("%s+", "-")) or s
end
function OS.UnitFullNameKey(unit)
 if not IsFn(UnitName) then return nil, nil end
 local ok, nm, r = pcall(UnitName, unit)
 if not ok or IsSecret(nm) or not IsStr(nm) or nm == "" then return nil, nil end
 local full = nm
 if NS(r) and IsStr(r) and r ~= "" then
  full = nm .. ((RawRealmVal(GetRealmName) == "" and RawRealmVal(GetNormalizedRealmName) == "") and " " or "-") .. r
 elseif IsSecret(r) then return nil, nil end
 local k = OS.Key(full)
 return k ~= "" and k or nil, full
end
function OS.Split(str, delim)
 local out, s = {}, Str(str, "")
 if s == "" then return out end
 local sep, st, i = delim or "~", 1, 1
 while true do
  local p = s:find(sep, st, true)
  if not p then out[i] = s:sub(st); break end
  out[i], st, i = s:sub(st, p - 1), p + #sep, i + 1
 end
 return out
end
local idC, ID_A = 0, "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"
function OS.NewId()
 idC = idC + 1
 local seed, ch = floor((OS.Now() * 1000) % 2147483647) + idC * 7919, {}
 for i = 1, 6 do
  seed = (seed * 1103515245 + 12345) % 2147483647
  local p = (seed % #ID_A) + 1
  ch[i] = ID_A:sub(p, p)
 end
 return tconcat(ch)
end
function OS.Now()
 if IsFn(GetTime) then local ok, t = pcall(GetTime); if ok and NS(t) and IsNum(t) then return t end end
 return IsFn(time) and time() or 0
end
function OS.Epoch()
 if IsFn(time) then local ok, t = pcall(time); if ok and NS(t) and IsNum(t) then return t end end
 return floor(OS.Now())
end
function OS.CurrentHour() return floor(OS.Epoch() / 3600) end
function OS.FormatMoney(copper, zLbl)
 local c = floor(Num(copper, 0))
 if c <= 0 then return zLbl or "Ask" end
 local g, s, cp = floor(c / 10000), floor((c % 10000) / 100), c % 100
 if g > 0 then return s > 0 and (g .. "g " .. s .. "s") or (g .. "g") end
 if s > 0 then return cp > 0 and (s .. "s " .. cp .. "c") or (s .. "s") end
 return cp .. "c"
end
function OS.ParseMoney(text)
 local s = Trim(Str(text, ""):lower())
 if s == "" or s == "ask" or s == "free" or s == "0" or s:sub(1, 1) == "-" then return 0 end
 local prev
 repeat prev = s; s = s:gsub("(%d),(%d%d%d)(%D)", "%1%2%3"):gsub("(%d),(%d%d%d)$", "%1%2") until s == prev
 s = s:gsub(",", ".")
 local tot, hit = 0, false
 local function Add(pat, m)
  local x = s:match(pat)
  if not x then return end
  local v = OptNum(x)
  if v and v > 0 then tot = tot + min(999999999, floor(v * m + (m > 1 and 0.5 or 0))) end
  hit = true
 end
 Add("(%d+%.?%d*)%s*g", 10000); Add("(%d+%.?%d*)%s*s", 100); Add("(%d+)%s*c", 1)
 if not hit then local pl = OptNum(s); if pl and pl > 0 then tot = min(999999999, floor(pl * 10000 + 0.5)) end end
 if tot ~= tot or tot == huge or tot == -huge then return 0 end
 return max(0, min(999999999, tot))
end
local TPL_K = { rider = true, driver = true, dest = true, price = true }
function OS.FormatTemplate(tpl, vars, maxB)
 local raw, v = Str(tpl, ""):gsub("[%c|]", " "), IsTbl(vars) and vars or {}
 local out = raw:gsub("{(%a+)}", function(k)
  if not TPL_K[k] then return "{" .. k .. "}" end
  local val = v[k]
  if val == nil then return "" end
  if k == "price" and IsNum(val) then return OS.FormatMoney(val) end
  return Trim(Str(val, ""):gsub("[%c|]", " "):gsub("%s+", " "))
 end)
 out = Trim(out:gsub("[%c|]", " "):gsub("%s+", " "))
 return (maxB and maxB > 0) and OS.TruncUtf8(out, maxB) or out
end
local R_DEF = { { "Combat", 0, "combat" }, { "Encounter", 1, "encounter" }, { "ChallengeMode", 2, "challenge" }, { "PvPMatch", 3, "pvp" }, { "Map", 4, "map" } }
local R_RSN = { [0] = "combat", "encounter", "challenge", "pvp", "map" }
local function SafeFlag(fn, arg)
 if not IsFn(fn) then return false end
 local ok, v
 if arg ~= nil then ok, v = pcall(fn, arg) else ok, v = pcall(fn) end
 return (ok and NS(v) and v) and true or false
end
function OS.InCombat() return SafeFlag(InCombatLockdown) or SafeFlag(UnitAffectingCombat, "player") end
function OS.PlayerClassAndLevel()
 local cls, lvl = "", 0
 if IsFn(UnitClass) then local ok, _, c = pcall(UnitClass, "player"); if ok and NS(c) and IsStr(c) then cls = c:upper() end end
 if IsFn(UnitLevel) then local ok, l = pcall(UnitLevel, "player"); if ok and NS(l) and IsNum(l) and l == l then lvl = max(0, floor(l)) end end
 return cls, lvl
end
function OS.IsQuickRideEligible() local c, l = OS.PlayerClassAndLevel(); return c == "WARLOCK" and l >= 20 end
local cRE, cRL = nil, nil
local function GetRestrList(et)
 if cRL ~= nil and cRE == et then return cRL end
 local list, chk = {}, {}
 for i = 1, #R_DEF do
  local d = R_DEF[i]
  local c = OptNum(et and et[d[1]] or nil) or d[2]
  chk[c], list[#list + 1] = true, { code = c, reason = d[3] }
 end
 if et then
  for nm, rc in pairs(et) do
   local c = OptNum(rc)
   if c ~= nil and not chk[c] then chk[c], list[#list + 1] = true, { code = c, reason = R_RSN[c] or tostring(nm):lower() } end
  end
 end
 cRE, cRL = et, list
 return list
end
function OS.IsRestricted()
 if OS.InCombat() then return true, "combat" end
 if IsTbl(C_ChatInfo) and SafeFlag(C_ChatInfo.InChatMessagingLockdown) then return true, "lockdown" end
 if IsTbl(C_RestrictedActions) and IsFn(C_RestrictedActions.IsAddOnRestrictionActive) then
  local et = (IsTbl(Enum) and NS(Enum) and IsTbl(Enum.AddOnRestrictionType) and NS(Enum.AddOnRestrictionType)) and Enum.AddOnRestrictionType or nil
  local list = GetRestrList(et)
  for i = 1, #list do
   local ok, act = pcall(C_RestrictedActions.IsAddOnRestrictionActive, list[i].code)
   if ok and NS(act) and act then return true, list[i].reason end
  end
 end
 return false, nil
end
function OS.PlayerName()
 if IsFn(UnitName) then local ok, n = pcall(UnitName, "player"); if ok then return OS.CleanName(n) end end
 return "Unknown"
end
function OS.PlayerFaction()
 if IsFn(UnitFactionGroup) then
  local ok, g = pcall(UnitFactionGroup, "player")
  if ok and NS(g) then if g == "Horde" or g == "H" then return "H" elseif g == "Alliance" or g == "A" then return "A" end end
 end
 return ""
end
local lRR, lCR = nil, ""
function OS.PlayerRealm()
 local r = RawRealmVal(GetNormalizedRealmName)
 if r == "" then r = RawRealmVal(GetRealmName) end
 if r == "" then return "" end
 if r ~= lRR then lRR, lCR = r, OS.Sanitize(r) end
 return lCR
end
function OS.ServerId()
 if IsFn(UnitGUID) then
  local ok, raw = pcall(UnitGUID, "player")
  if ok and NS(raw) then
   local g = OS.Plain(raw, nil)
   if IsStr(g) then local id = tonumber(g:match("^Player%-(%d+)%-") or ""); if id and id > 0 and id < 10000000 then return id end end
  end
 end
 return nil
end
function OS.DetectRuleset()
 local sv = OS.db and OS.db.driver and Trim(Str(OS.db.driver.ruleset, "")) or ""
 if sv ~= "" then return sv end
 local wh = _G.WuberHelperData
 if IsTbl(wh) and NS(wh) and IsTbl(wh.servers) and NS(wh.servers) then
  local sid = OS.ServerId()
  if sid then local rs = Trim(Str(wh.servers[sid] or wh.servers[tostring(sid)], "")); if rs ~= "" then return rs end end
 end
 return ""
end
function OS.PlayerIsDead() return SafeFlag(UnitIsDeadOrGhost, "player") end
function OS.PlayerInInstance()
 if IsFn(IsInInstance) then local ok, v, t = pcall(IsInInstance); if ok and NS(v) and v then return true, Str(t, "instance") end end
 return false, nil
end
function OS.PlayerOnTaxi() return SafeFlag(UnitOnTaxi, "player") end
function OS.PlayerIsAFK() return SafeFlag(UnitIsAFK, "player") end
local function TryIC(fn) if IsFn(fn) then local ok, n = pcall(fn, OS.SOUL_SHARD_ID); if ok and NS(n) then return Num(n, 0) end end end
function OS.ShardCount() return TryIC(GetItemCount) or (IsTbl(C_Item) and TryIC(C_Item.GetItemCount)) or 0 end
local SOUNDS = { request = { "TELL_MESSAGE", 3081 }, invite = { "IG_PLAYER_INVITE", 880 }, summon = { "READY_CHECK", 8960 }, arrived = { "IG_QUEST_LIST_COMPLETE", 878 }, cancel = { "IG_QUEST_LIST_CLOSE", 876 } }
function OS.PlayAlert(kind)
 if not (OS.db and OS.db.driver and OS.db.driver.sounds) then return false end
 local e = SOUNDS[Str(kind, ""):lower()] or SOUNDS.request
 local id = (IsTbl(SOUNDKIT) and IsNum(SOUNDKIT[e[1]])) and SOUNDKIT[e[1]] or e[2]
 if IsFn(PlaySound) then pcall(PlaySound, id, "Master") end
 if IsFn(FlashClientIcon) then pcall(FlashClientIcon) end
 return true
end
function OS.RegisterPrefix(pfx)
 local fn = (IsTbl(C_ChatInfo) and IsFn(C_ChatInfo.RegisterAddonMessagePrefix) and C_ChatInfo.RegisterAddonMessagePrefix) or (IsFn(RegisterAddonMessagePrefix) and RegisterAddonMessagePrefix)
 if fn then pcall(fn, pfx); return true end
 return false
end
local function IsThr(res)
 if not IsNum(res) then return false end
 local e = IsTbl(Enum) and Enum.SendAddonMessageResult or nil
 if IsTbl(e) and ((e.AddonMessageThrottle ~= nil and res == e.AddonMessageThrottle) or (e.ChannelThrottle ~= nil and res == e.ChannelThrottle)) then return true end
 return res == 3 or res == 8
end
local function EvalSend(ok, res)
 if not ok then return false, "error" end
 if IsSecret(res) then return false, "secret" end
 local e = IsTbl(Enum) and Enum.SendAddonMessageResult or nil
 if res == nil or res == true or res == ((IsTbl(e) and IsNum(e.Success)) and e.Success or 0) then return true, nil end
 if IsThr(res) then return false, "throttle" end
 if res == ((IsTbl(e) and IsNum(e.AddOnMessageLockdown)) and e.AddOnMessageLockdown or 11) then return false, "restricted" end
 if res == ((IsTbl(e) and IsNum(e.InvalidChannel)) and e.InvalidChannel or 7) then return false, "invalid_channel" end
 return false, res == false and "failed" or tostring(res)
end
function OS.IsTestMode() return (OS.db and OS.db.ui and OS.db.ui.testMode == true) and true or false end
function OS.SendAddonMsg(pfx, msg, ct, tgt)
 local p = Str(msg, "")
 if #p == 0 or #p > 255 then return false, "length" end
 if OS.IsTestMode() then return true, "test_mode" end
 if OS.IsRestricted() then return false, "restricted" end
 local fn = (IsTbl(C_ChatInfo) and IsFn(C_ChatInfo.SendAddonMessage) and C_ChatInfo.SendAddonMessage) or (IsFn(SendAddonMessage) and SendAddonMessage)
 if fn then return EvalSend(pcall(fn, pfx, p, ct, tgt)) end
 return false, "unavailable"
end
local function ReadChanList()
 if not IsFn(GetChannelList) then return nil, 3 end
 local ok, list = pcall(function() return { GetChannelList() } end)
 if not ok or not IsTbl(list) then return nil, 3 end
 return list, (#list >= 3 and (IsSecret(list[3]) or type(list[3]) == "boolean")) and 3 or 2
end
local function IsChDis(id)
 local list, step = ReadChanList()
 if not list or step ~= 3 then return false end
 for i = 1, #list - 2, 3 do
  local cid = list[i]
  if NS(cid) and cid == id then local d = list[i + 2]; return IsSecret(d) or d == true end
 end
 return false
end
OS.channelCap = 20
function OS.GetChannelSlotStats()
 local list, step = ReadChanList()
 local cnt, dis = 0, 0
 if list then
  for i = 1, #list, step do
   local id = list[i]
   if IsSecret(id) or (IsNum(id) and id > 0) then
    cnt = cnt + 1
    if step == 3 and (IsSecret(list[i + 2]) or list[i + 2] == true) then dis = dis + 1 end
   end
  end
 end
 local cap = max(1, floor(Num(OS.channelCap, 20)))
 if cnt > cap then cap = cnt; OS.channelCap = cnt end
 return { count = cnt, disabled = dis, cap = cap, free = max(0, cap - cnt), full = cnt >= cap }
end
function OS.NoteChannelCapHit() OS.channelCap = max(1, OS.GetChannelSlotStats().count); return OS.channelCap end
function OS.GetChannelIdByName(ch)
 if IsFn(GetChannelName) then
  local ok, id, nm = pcall(GetChannelName, ch)
  if ok and NS(id) and IsNum(id) and id > 0 then
   if IsChDis(id) then return 0, nil end
   return id, Str(nm, ch)
  end
 end
 return 0, nil
end
function OS.ResolveAddonChan(lid, ch)
 if ch ~= nil and not IsSecret(ch) and IsStr(ch) and ch ~= "" then return ch end
 local id = OptNum(lid)
 if id and id > 0 and IsFn(GetChannelName) then
  local ok, _, nm = pcall(GetChannelName, floor(id))
  if ok and NS(nm) and IsStr(nm) and nm ~= "" then return nm end
 end
 return ch
end
local function ChanBase(raw) local s = Str(raw, ""):gsub("^%d+%.%s*", ""); return FoldLower(Trim(s:match("^(.-)%s*%-%s*") or s)) end
local SB = {}
for _, k in pairs({
 "services", "trade (services)", "handel (dienste)", "handel (dienstleistungen)", "dienste", "dienstleistungen",
 "commerce (services)", "comercio (servicios)", "servicios", "comércio (serviços)", "serviços",
 "торговля (услуги)", "Торговля (услуги)", "Торговля (Услуги)", "услуги", "Услуги",
}) do SB[k] = true end
OS.SERVICES_BASES = SB
local function BaseMatch(b, ndl) return b == ndl or (ndl == "services" and SB[b] == true) end
function OS.GetChannelIdBySubstr(sub)
 local ndl = FoldLower(Trim(Str(sub, "")))
 if ndl == "" then return 0, nil end
 if IsFn(GetChannelName) then
  for i = 1, 20 do
   local ok, id, nm = pcall(GetChannelName, i)
   if ok and NS(id) and NS(nm) and IsNum(id) and id > 0 and IsStr(nm) and BaseMatch(ChanBase(nm), ndl) and not IsChDis(id) then return id, nm end
  end
  local ok, id, nm = pcall(GetChannelName, sub)
  if ok and NS(id) and NS(nm) and IsNum(id) and id > 0 then
   local s = Str(nm, sub)
   if BaseMatch(ChanBase(s), ndl) and not IsChDis(id) then return id, s end
  end
 end
 local list, step = ReadChanList()
 if list then
  for i = 1, #list, step do
   local id, nm, dis = list[i], list[i + 1], (step == 3 and list[i + 2] or false)
   if NS(dis) and not dis and NS(id) and NS(nm) and IsNum(id) and id > 0 and IsStr(nm) and BaseMatch(ChanBase(nm), ndl) then return id, nm end
  end
 end
 return 0, nil
end
local function IsAddCh(ch) local l = Trim(Str(ch, ""):gsub("^%d+%.%s*", "")):lower(); return l:sub(1, 10) == "opensummon" or l:sub(1, 5) == "wuber" end
local function CanMutCh() if OS.IsRestricted() then return false end; local ii, t = OS.PlayerInInstance(); return not (ii and (t == "pvp" or t == "arena")) end
local pLeaves = {}
local function FlushLeaves()
 if OS.IsTestMode() or not CanMutCh() or not IsFn(LeaveChannelByName) then return end
 for k, ch in pairs(pLeaves) do pLeaves[k] = nil; if IsAddCh(ch) then pcall(LeaveChannelByName, ch) end end
end
function OS.JoinChan(ch)
 if IsSecret(ch) then return 0, "invalid" end
 local nm = Trim(Str(ch, ""))
 if nm == "" then return 0, "invalid" end
 if OS.IsTestMode() then return 99 end
 local rawId = 0
 if IsFn(GetChannelName) then local ok, rid = pcall(GetChannelName, nm); if ok and NS(rid) and IsNum(rid) and rid > 0 then rawId = rid end end
 if rawId > 0 and not IsChDis(rawId) then return rawId end
 if rawId == 0 and OS.GetChannelSlotStats().full then return 0, "channel_cap" end
 if not CanMutCh() then return 0, "restricted" end
 pLeaves[nm:lower()] = nil
 local fn = (IsFn(JoinTemporaryChannel) and JoinTemporaryChannel) or (IsFn(JoinChannelByName) and JoinChannelByName)
 if fn then pcall(fn, nm) end
 return OS.GetChannelIdByName(nm)
end
function OS.LeaveChan(ch)
 local nm = Trim(Str(ch, ""))
 if nm == "" or not IsAddCh(nm) then return false end
 if OS.IsTestMode() then return true end
 if not CanMutCh() then pLeaves[nm:lower()] = nm; return false end
 pLeaves[nm:lower()] = nil
 return IsFn(LeaveChannelByName) and (pcall(LeaveChannelByName, nm) and true or false) or false
end
local cfOn, nfFmt, nfPat = false, nil, nil
OS._suppressNotFoundUntil = 0
local function ChatFn(uK, gF) return (IsTbl(ChatFrameUtil) and IsFn(ChatFrameUtil[uK]) and ChatFrameUtil[uK]) or (IsFn(gF) and gF) or nil end
local function EnsureChatFilters()
 if cfOn then return end
 local addFn = ChatFn("AddMessageEventFilter", ChatFrame_AddMessageEventFilter)
 if not addFn then return end
 cfOn = true
 pcall(addFn, "CHAT_MSG_CHANNEL_NOTICE", function(_, _, _, _, _, cf, _, _, _, _, cb) return IsAddCh(cb) or IsAddCh(cf) end)
 pcall(addFn, "CHAT_MSG_SYSTEM", function(_, _, msg)
  if OS.Now() >= Num(OS._suppressNotFoundUntil, 0) then return false end
  local txt = Str(msg, "")
  if txt == "" then return false end
  local fmt = OS.Plain(_G.ERR_CHAT_PLAYER_NOT_FOUND_S)
  if not IsStr(fmt) or fmt == "" then fmt = "No player named '%s' is currently playing." end
  if fmt ~= nfFmt then nfFmt, nfPat = fmt, "^" .. fmt:gsub("%%[1-9]?%$?s", "\1"):gsub("([%^%$%(%)%.%[%]%*%+%-%?%%])", "%%%1"):gsub("\1", ".+") .. "$" end
  return txt:match(nfPat) ~= nil
 end)
end
EnsureChatFilters()
function OS.HideAddonChannel(ch)
 EnsureChatFilters()
 local nm = Trim(Str(ch, ""))
 if nm == "" or not IsAddCh(nm) then return false end
 local remFn = ChatFn("RemoveChannel", ChatFrame_RemoveChannel)
 if not remFn then return false end
 for i = 1, max(1, floor(Num(NUM_CHAT_WINDOWS, 10))) do
  local cf = rawget(_G, "ChatFrame" .. i)
  if IsTbl(cf) then pcall(remFn, cf, nm) end
 end
 return true
end
local function SafeCall(fn, ...)
 local ok, err = pcall(fn, ...)
 if not ok then local errs = _G.__OS_TEST_ERRORS; if IsTbl(errs) then errs[#errs + 1] = tostring(err) end end
 return ok, err
end
local busL = {}
function OS.On(ev, fn)
 if not IsFn(fn) then return end
 local l = busL[ev]; if not l then l = {}; busL[ev] = l end; l[#l + 1] = fn
end
function OS.Emit(ev, ...) local l = busL[ev]; if l then for i = 1, #l do SafeCall(l[i], ...) end end end
local function DeepCopyDefaults(dst, src)
 for k, v in pairs(src) do
  if IsTbl(v) then if not IsTbl(dst[k]) then dst[k] = {} end; DeepCopyDefaults(dst[k], v)
  elseif dst[k] == nil then dst[k] = v end
 end
end
OS.DEFAULTS = {
 version = OS.VERSION, schemaVersion = 2, blocklist = {},
 adapters = { native = true, wuber = true, chat = true, demondash = false, oddjobs = false, muber = false },
 driver = {
  dest = "Orgrimmar", price = 100000, seats = 3, seatsMode = "auto", ruleset = "",
  minShards = 1, note = "", autoPause = true, holdInCombat = false,
  adText = "WTS Summon to {dest} - {price} (OpenSummons)", adCooldown = 900,
  partyCallout = true, partyText = "Summoning {rider} to {dest} - click the portal!",
  sounds = true, crew = {}, autoInvite = true, acceptQuickRides = false,
  whisperKeyword = "summon", whisperBack = false,
  thanksText = "Thanks for riding with OpenSummons! Safe travels.", autoKickAfterThanks = true,
 },
 rider = {
  favs = {}, letDown = {}, freeCooldown = {}, activeByChar = {},
  autoLeaveOnCancel = false, autoAcceptInvite = true, autoThank = true,
  thanksText = "Thanks for the summon!", bounty = nil,
 },
 history = { rides = 0, summons = 0 },
 stats = { ignoredVigProofs = 0, ignoredVigFlags = 0, chatAdsSeen = 0, servicesPosts = 0, lastServicesPostAt = 0, wuberLiveChannel = {} },
 ui = { minimapAngle = 220, point = "CENTER", x = 0, y = 0, activeTab = "ride", showMinimap = true, showMapPins = true, testMode = false },
}
local function MigrateDB(db)
 if not IsTbl(db) then return db end
 db._osDefaultsApplied = nil
 if floor(Num(db.schemaVersion, 1)) < 2 then
  db.version, db.schemaVersion = OS.VERSION, 2
  if IsTbl(db.ui) and db.ui.activeTab == "fairness" then db.ui.activeTab = "ride" end
  if not IsTbl(db.blocklist) then db.blocklist = {} end
  if IsTbl(db.rider) then
   local nowE = OS.Epoch()
   if IsTbl(db.rider.hidden) then
    local bk = IsTbl(db.rider._hiddenBackupV1) and db.rider._hiddenBackupV1 or {}
    for k, v in pairs(db.rider.hidden) do
     if v then
      bk[k] = v
      local key = OS.Key(k)
      if key ~= "" and not IsTbl(db.blocklist[key]) then db.blocklist[key] = { name = tostring(k), role = "driver", note = "", ts = nowE } end
     end
    end
    db.rider._hiddenBackupV1, db.rider.hidden = bk, {}
   end
   if IsTbl(db.rider.letDown) then
    for k, v in pairs(db.rider.letDown) do
     if v == true then db.rider.letDown[k] = nowE elseif not IsNum(v) then db.rider.letDown[k] = nil end
    end
   end
  end
 else db.version = OS.VERSION end
 if IsTbl(db.rider) and not IsTbl(db.rider.freeCooldown) then db.rider.freeCooldown = {} end
 if IsTbl(db.driver) then
  if db.driver.price ~= nil then db.driver.price = max(0, floor(Num(db.driver.price, 100000))) end
  if db.driver.minShards ~= nil then db.driver.minShards = max(0, floor(Num(db.driver.minShards, 1))) end
  if db.driver.adCooldown ~= nil then db.driver.adCooldown = max(300, min(1800, floor(Num(db.driver.adCooldown, 900)))) end
 end
 if IsTbl(db.blocklist) then for k, v in pairs(db.blocklist) do if not IsTbl(v) then db.blocklist[k] = nil end end end
 return db
end
function OS.EnsureDB()
 local db = _G.OpenSummonDB
 if not IsTbl(db) then db = {}; _G.OpenSummonDB = db end
 local u = db.ui
 if OS.db == db and db._osDefaultsApplied == true and db.schemaVersion == 2
  and IsTbl(db.driver) and IsTbl(db.rider) and IsTbl(db.rider.freeCooldown) and IsTbl(db.stats) and IsTbl(u)
  and IsTbl(db.blocklist) and IsTbl(db.adapters) and IsTbl(db.history) then return db end
 if db.schemaVersion == nil and next(db) ~= nil then MigrateDB(db) end
 DeepCopyDefaults(db, OS.DEFAULTS)
 db._osDefaultsApplied, OS.db = true, db
 return db
end
local function IncHist(k)
 if OS.IsTestMode() then return 0 end
 OS.EnsureDB()
 local h = OS.db.history; if not IsTbl(h) then h = { rides = 0, summons = 0 }; OS.db.history = h end
 h[k] = floor(Num(h[k], 0)) + 1; return h[k]
end
function OS.RecordRide() return IncHist("rides") end
function OS.RecordSummon() return IncHist("summons") end
function OS.Print(msg)
 local line = "|cff38bdf8" .. OS.DISPLAY_NAME .. "|r: " .. Str(msg, "")
 if IsTbl(DEFAULT_CHAT_FRAME) and IsFn(DEFAULT_CHAT_FRAME.AddMessage) then DEFAULT_CHAT_FRAME:AddMessage(line)
 elseif IsFn(print) then print(line) end
end
local evH, frame = {}, nil
if IsFn(CreateFrame) then
 frame = CreateFrame("Frame", "OpenSummonEventFrame")
 frame:SetScript("OnEvent", function(_, ev, ...) local l = evH[ev]; if l then for i = 1, #l do SafeCall(l[i], ev, ...) end end end)
end
function OS.RegisterEvent(ev, fn)
 if not IsFn(fn) then return end
 local l = evH[ev]
 if not l then l = {}; evH[ev] = l; if frame and IsFn(frame.RegisterEvent) then pcall(frame.RegisterEvent, frame, ev) end end
 l[#l + 1] = fn
end
function OS.FireWowEvent(ev, ...) local l = evH[ev]; if l then for i = 1, #l do SafeCall(l[i], ev, ...) end end end
local tks, aftQ = {}, {}
function OS.Every(iv, fn)
 if not IsFn(fn) then return nil end
 local e = { interval = iv or 5, fn = fn, last = OS.Now() }
 tks[#tks + 1] = e
 if IsTbl(C_Timer) and IsFn(C_Timer.NewTicker) then pcall(C_Timer.NewTicker, e.interval, function() SafeCall(fn) end) end
 return e
end
function OS.After(delay, fn)
 if not IsFn(fn) then return nil end
 local d = max(0, Num(delay, 0))
 local e = { due = OS.Now() + d, fn = fn, fired = false, cancelled = false }
 function e.Cancel() e.cancelled = true end
 local function Run() if not e.fired and not e.cancelled then e.fired = true; SafeCall(e.fn) end end
 e._run = Run
 if IsTbl(C_Timer) and IsFn(C_Timer.After) and pcall(C_Timer.After, d, Run) then return e end
 if #aftQ >= 64 then
  local keep = {}
  for i = 1, #aftQ do local a = aftQ[i]; if not a.fired and not a.cancelled then keep[#keep + 1] = a end end
  aftQ = keep
 end
 aftQ[#aftQ + 1] = e
 return e
end
function OS.RunTickers()
 local now = OS.Now()
 for i = 1, #tks do local t = tks[i]; if now - t.last >= t.interval then t.last = now; SafeCall(t.fn) end end
 if #aftQ > 0 then
  local due, keep = {}, {}
  for i = 1, #aftQ do
   local a = aftQ[i]
   if not a.fired and not a.cancelled then if now >= a.due then due[#due + 1] = a else keep[#keep + 1] = a end end
  end
  aftQ = keep
  for i = 1, #due do due[i]._run() end
 end
end
local Outbox = { BURST = 6, RATE = 1, MAX_QUEUE = 40 }
OS.ChannelOutbox = Outbox
local obTok, obLast, obBackoff, obQ, obByK, obPend = Outbox.BURST, OS.Now(), 0, {}, {}, false
local function RefillOB() local now = OS.Now(); if now > obLast then obTok, obLast = min(Outbox.BURST, obTok + (now - obLast) * Outbox.RATE), now end end
local function SchedOB(d) if not obPend then obPend = true; OS.After(max(0.25, Num(d, 1)), function() obPend = false; Outbox.Drain() end) end end
local function PopHead(it) tremove(obQ, 1); obByK[it.key] = nil end
function Outbox.Drain()
 local now = OS.Now()
 if #obQ == 0 then return 0 end
 if now < obBackoff then SchedOB(obBackoff - now); return 0 end
 RefillOB()
 local sent = 0
 while #obQ > 0 and obTok >= 1 do
  local it = obQ[1]
  if it.adapterId and not (OS.AdapterHost and OS.AdapterHost.IsEnabled(it.adapterId)) then
   PopHead(it)
  elseif not OS.IsTestMode() and OS.IsRestricted() then
   SchedOB(1); break
  else
   local tgt, ok, err = it.target, false, nil
   if it.chatType == "CHANNEL" and it.channelName and not OS.IsTestMode() then
    tgt = OS.GetChannelIdByName(it.channelName)
    if tgt <= 0 then err = "left" end
   end
   if not err then ok, err = OS.SendAddonMsg(it.prefix, it.msg, it.chatType, tgt) end
   if ok then
    PopHead(it); obTok, sent = max(0, obTok - 1), sent + 1
   elseif err == "throttle" then
    if it.chatType == "CHANNEL" then PopHead(it) end
    local t = OS.Now()
    obTok, obBackoff, obLast = 0, t + 2, t + 1
    SchedOB(2); break
   elseif err == "restricted" then
    SchedOB(1); break
   elseif err == "invalid_channel" then
    PopHead(it)
    if IsFn(it.onInvalidChan) then SafeCall(it.onInvalidChan, it.channelName) end
   else PopHead(it) end
  end
 end
 if #obQ > 0 and obTok < 1 then SchedOB((1 - obTok) / Outbox.RATE) end
 return sent
end
function Outbox.Enqueue(pfx, kind, msg, ct, tgt, chName, opts, onInv)
 local pay = Str(msg, "")
 if #pay == 0 or #pay > 255 then return false, "length" end
 local aid, invFn = nil, nil
 if IsTbl(opts) then aid, invFn = opts.adapterId, opts.onInvalidChan
 else
  if IsStr(opts) and opts ~= "" then aid = opts end
  if IsFn(onInv) then invFn = onInv end
 end
 local ps, ks = Str(pfx, ""), Str(kind, "")
 if ks == "D" or ks == "X" then
  local okKey = ps .. ":" .. (ks == "D" and "X" or "D")
  local opp = obByK[okKey]
  if opp then obByK[okKey] = nil; for i = #obQ, 1, -1 do if obQ[i] == opp then tremove(obQ, i); break end end end
 end
 local ckey = ks == "W" and (ps .. ":W:" .. (pay:match("^W~[^~]*~([^~]*)") or ""):lower()) or (ps .. ":" .. ks)
 local cn = (IsStr(chName) and chName ~= "") and chName or nil
 local ex = obByK[ckey]
 if ex then
  ex.msg, ex.chatType, ex.target, ex.channelName, ex.adapterId, ex.onInvalidChan = pay, ct, tgt, cn, aid, invFn
  for i = 1, #obQ do if obQ[i] == ex then tremove(obQ, i); break end end
  obQ[#obQ + 1] = ex
 else
  if #obQ >= Outbox.MAX_QUEUE then local d = tremove(obQ, 1); if d then obByK[d.key] = nil end end
  local e = { key = ckey, prefix = pfx, kind = kind, msg = pay, chatType = ct, target = tgt, channelName = cn, adapterId = aid, onInvalidChan = invFn }
  obQ[#obQ + 1], obByK[ckey] = e, e
 end
 return true, Outbox.Drain()
end
local function PurgeOB(pred)
 local n = 0
 for i = #obQ, 1, -1 do local it = obQ[i]; if it and pred(it) then tremove(obQ, i); if it.key then obByK[it.key] = nil end; n = n + 1 end end
 return n
end
function Outbox.PurgeAdapter(id) return id and PurgeOB(function(x) return x.adapterId == id end) or 0 end
function Outbox.DropShiftBeacons() return PurgeOB(function(x) return x.kind == "D" or (IsStr(x.msg) and x.msg:sub(1, 2) == "D~") end) end
function Outbox.Size() return #obQ end
function Outbox.Clear() obQ, obByK, obPend = {}, {}, false end
function Outbox.Reset() Outbox.Clear(); obTok, obLast, obBackoff = Outbox.BURST, OS.Now(), 0 end
local function FlushAll()
 FlushLeaves()
 if OS.Driver and IsFn(OS.Driver.OnCombatExit) then OS.Driver.OnCombatExit() end
 if OS.AdapterHost and IsFn(OS.AdapterHost.FlushCombatDeferred) then OS.AdapterHost.FlushCombatDeferred() end
 Outbox.Drain()
end
OS.Every(1, function()
 local hasDef = next(pLeaves) ~= nil or (OS.AdapterHost and IsFn(OS.AdapterHost.HasCombatDeferred) and OS.AdapterHost.HasCombatDeferred())
 if (#obQ > 0 or hasDef) and not OS.IsRestricted() then FlushAll() end
end)
OS.RegisterEvent("PLAYER_REGEN_ENABLED", FlushAll)
OS.RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED", function() if not OS.IsRestricted() then FlushAll() end end)
OS.db = {}
DeepCopyDefaults(OS.db, OS.DEFAULTS)
OS.RegisterEvent("ADDON_LOADED", function(_, name)
 if Str(name, "") == OS.NAME then
  if not IsTbl(_G.OpenSummonDB) then _G.OpenSummonDB = {} end
  MigrateDB(_G.OpenSummonDB); OS.EnsureDB(); OS.Emit("DB_READY", OS.db)
 end
end)
OS.RegisterEvent("PLAYER_LOGIN", function() OS.EnsureDB(); EnsureChatFilters() end)
