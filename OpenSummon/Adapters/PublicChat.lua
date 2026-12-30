-- OpenSummon: Adapters/PublicChat.lua
local _, OS = ...
local stats = { rx = 0, tx = 0, dropped = 0 }
local Chat = {
  id = "chat", label = "Public Chat (/Services)", prefix = nil,
  enabledDefault = true, readOnly = true, stats = stats,
}
local floor, max, type, pcall, pairs, ipairs = math.floor, math.max, type, pcall, pairs, ipairs
local Str, Num, San, Clean, Key, IsSec = OS.Str, OS.Num, OS.Sanitize, OS.CleanName, OS.Key, OS.IsSecret
local hostRef, repliedAt, whisperSentTimes = nil, {}, {}
local WHISPER_PLAYER_COOLDOWN, WHISPER_GLOBAL_GAP, WHISPER_HOURLY_MAX = 3600, 8, 30
local function IsFn(f) return type(f) == "function" end

function Chat:Init(host) hostRef = host end
function Chat:Stats() return { rx = stats.rx, tx = stats.tx, dropped = stats.dropped, seen = hostRef and hostRef.GetSightingCount(Chat.id) or 0 } end

local DUR_PATS = { "(%s)%d+%.?%d*%s*sec[a-z]*([^%a])" }
for _, w in ipairs({ "in", "within", "under", "after", "every", "takes" }) do DUR_PATS[#DUR_PATS + 1] = "(%s)" .. w .. "%s+%d+%.?%d*%s*s([^%a])" end
for _, w in ipairs({ "cd", "cast", "eta", "wait" }) do DUR_PATS[#DUR_PATS + 1] = "(%s)%d+%.?%d*%s*s%s+" .. w .. "([^%a])" end

local function ExtractPrice(lowerMsg)
  local s, prev = " " .. Str(lowerMsg, "") .. " ", nil
  for i = 1, #DUR_PATS do s = s:gsub(DUR_PATS[i], "%1 %2") end
  repeat prev = s; s = s:gsub("(%d),(%d%d%d)(%D)", "%1%2%3") until s == prev
  s = s:gsub("(%d),(%d)", "%1.%2")
  local cg, cs = s:match("[^%w](%d+)%s*g%s*(%d+)%s*s[^%a]")
  if not cg then cg, cs = s:match("[^%w](%d+)%s*gold%s*(%d+)%s*s[^%a]") end
  if cg and cs then
    local gn, sn = Num(cg, 0), Num(cs, 0)
    if gn >= 0 and gn <= 10000 and sn >= 0 and sn <= 9999 then
      local tot = floor(gn * 10000 + sn * 100 + 0.5)
      if tot > 0 then return tot end
    end
  end
  local g = s:match("[^%w](%d+%.?%d*)%s*g[^%a]") or s:match("[^%w](%d+%.?%d*)%s*gold[^%a]")
  if g then local n = Num(g, 0); if n > 0 and n <= 10000 then return floor(n * 10000 + 0.5) end end
  local sv = s:match("[^%w](%d+%.?%d*)%s*s[^%a]") or s:match("[^%w](%d+%.?%d*)%s*silver[^%a]")
  if sv then local n = Num(sv, 0); if n > 0 and n <= 99999 then return floor(n * 100 + 0.5) end end
  return 0
end

local function HasWord(padded, words)
  for i = 1, #words do if padded:find(words[i], 1, true) then return true end end
  return false
end

local SUMMON_WORDS = { " summon ", " summons ", " summoning ", " sum ", " sums ", " summ ", " wuber " }
local EXCLUDE_WORDS = { " tank ", " healer ", " heal ", " dps ", " lfg ", " boost ", " carry ", " layer ", " have summon ", " got summon " }
local STRONG_SELL_WORDS = { " wts ", " selling ", " offering ", " clickers " }
local WEAK_SELL_WORDS = { " 123 ", " inv " }
local BUY_WORDS = { " need ", " wtb ", " lf ", " looking ", " buying " }

function Chat.ParseLine(msg, sender)
  local raw = Str(msg, ""):lower()
  if raw:find("[wuber eats]", 1, true) or not (raw:find("sum", 1, true) or raw:find("wuber", 1, true)) then return nil end
  local text = San(msg, 220)
  if text == "" then return nil end
  local lower = text:lower()
  local padded = " " .. lower:gsub("[%c%p]", " "):gsub("%s+", " ") .. " "
  if not HasWord(padded, SUMMON_WORDS) or HasWord(padded, EXCLUDE_WORDS) or padded:find(" lf%d+m ") then return nil end
  local who = Clean(sender)
  if who == "" then return nil end
  local place = OS.Places.Match(text)
  if not place then return nil end
  local isBuy, isStrong = HasWord(padded, BUY_WORDS), HasWord(padded, STRONG_SELL_WORDS)
  if isBuy and not isStrong then return { kind = "demand", sender = who, dest = place.name, destKey = place.key } end
  local price = ExtractPrice(lower)
  if isStrong or HasWord(padded, WEAK_SELL_WORDS) or price > 0
    or (not lower:find("?", 1, true) and (lower:find("summon to", 1, true) or lower:find("sum to", 1, true))) then
    return { kind = "driver", sender = who, dest = place.name, destKey = place.key, price = price, note = text }
  end
  return nil
end

local function TrySendChat(msg, kind, target, fallback)
  local fn = type(C_ChatInfo) == "table" and IsFn(C_ChatInfo.SendChatMessage) and C_ChatInfo.SendChatMessage or nil
  if fn then
    local ok, res = pcall(fn, msg, kind, nil, target)
    if ok and not IsSec(res) and res ~= false then return true end
    if not fallback then return false, "send_failed" end
  end
  if IsFn(_G.SendChatMessage) then
    local ok, res = pcall(_G.SendChatMessage, msg, kind, nil, target)
    if ok and not IsSec(res) and res ~= false then return true end
    return false, "send_failed"
  end
  return false, fn and "send_failed" or "send_unavailable"
end

local function DispatchWhisper(target, text)
  local w, m = Clean(target), San(text, 220)
  if w == "" or m == "" then return false, "invalid" end
  if w:find("-", 1, true) and IsFn(OS.CompactTarget) then local ct = OS.CompactTarget(w); if ct ~= "" then w = ct end end
  if OS.IsTestMode() then OS.Print("[Test Mode] Blocked whisper to " .. w .. ": " .. OS.TruncUtf8(m, 80)); return true, "test_mode" end
  local ok, err = TrySendChat(m, "WHISPER", w, false)
  if ok then stats.tx = stats.tx + 1; return true end
  return false, err
end

function Chat.SendWhisperSafe(who, text)
  if OS.InCombat() or OS.IsRestricted() then return false, "combat" end
  local w, m = Clean(who), San(text, 200)
  if w == "" or m == "" then return false, "invalid" end
  return DispatchWhisper(w, m)
end

local function IsServicesBaseName(rawName)
  local bases = OS.SERVICES_BASES
  if type(bases) ~= "table" then return false end
  local s = Str(rawName, ""):gsub("^%d+%.%s*", "")
  local base = (s:match("^(.-)%s*%-%s*") or s):match("^%s*(.-)%s*$") or ""
  return bases[base] == true or bases[base:lower()] == true
end

function Chat.TryWhisperBack(who, destKey)
  if OS.IsTestMode() then OS.Print("[Test Mode] Blocked auto-whisper back to " .. Clean(who) .. "."); return false, "test_mode" end
  OS.EnsureDB()
  local dCfg = OS.db.driver or {}
  if not dCfg.whisperBack then return false, "disabled" end
  if not OS.Driver or OS.Driver.state ~= "open" then return false, "not_open" end
  if OS.Driver.ComputeSeats and OS.Driver.ComputeSeats() <= 0 then return false, "full" end
  if OS.InCombat() or OS.IsRestricted() then return false, "combat" end
  if OS.PlayerIsDead and OS.PlayerIsDead() then return false, "dead" end
  if OS.PlayerInInstance and OS.PlayerInInstance() then return false, "instance" end
  if IsFn(IsInRaid) then local okR, inR = pcall(IsInRaid); if okR and not IsSec(inR) and inR then return false, "raid" end end

  local clean, key = Clean(who), Key(who)
  if clean == "" or key == "" or key == Key(OS.PlayerName()) then return false, "self" end
  if OS.Block and OS.Block.IsBlocked(clean, "rider") then return false, "blocked" end
  if OS.Driver.rosterKeys and OS.Driver.rosterKeys[key] then return false, "in_group" end

  local myDest, myKey = OS.Places.Normalize(dCfg.dest or "")
  if myKey == "" or destKey ~= myKey then return false, "dest_mismatch" end
  if hostRef and hostRef.HasStructuredDriver(key) then return false, "driver" end

  local nowE, kept = OS.Epoch(), {}
  for pk, ts in pairs(repliedAt) do if (nowE - ts) >= WHISPER_PLAYER_COOLDOWN then repliedAt[pk] = nil end end
  if repliedAt[key] and (nowE - repliedAt[key]) < WHISPER_PLAYER_COOLDOWN then return false, "player_cd" end
  for i = 1, #whisperSentTimes do if (nowE - whisperSentTimes[i]) < WHISPER_PLAYER_COOLDOWN then kept[#kept + 1] = whisperSentTimes[i] end end
  whisperSentTimes = kept
  if #whisperSentTimes >= WHISPER_HOURLY_MAX then return false, "hourly_cap" end
  if #whisperSentTimes > 0 and (nowE - whisperSentTimes[#whisperSentTimes]) < WHISPER_GLOBAL_GAP then return false, "gap" end

  local kw = San(dCfg.whisperKeyword or "summon", 20)
  if kw == "" then kw = "summon" end
  local msg = myDest .. " summon (" .. OS.FormatMoney(dCfg.price or 0, dCfg.acceptQuickRides and "Free" or nil) .. ") - whisper \"" .. kw .. "\" for an invite!"
  local ok, err = DispatchWhisper(clean, msg)
  if not ok then return false, err end
  repliedAt[key], whisperSentTimes[#whisperSentTimes + 1] = nowE, nowE
  return true, msg
end

function Chat.ResetWhisperBackLimits() repliedAt, whisperSentTimes = {}, {} end

function Chat.HandleChatEvent(event, text, sender, _, channelName, _, _, _, _, channelBaseName)
  if OS.IsTestMode() or not hostRef or not hostRef.IsEnabled(Chat.id) or Str(event, "") == "CHAT_MSG_WHISPER" then return end
  if IsSec(text) or IsSec(sender) then stats.dropped = stats.dropped + 1; return end
  if OS.Block and OS.Block.IsBlocked(sender, "any") then return end
  local parsed = Chat.ParseLine(text, sender)
  if not parsed then return end
  stats.rx = stats.rx + 1
  OS.EnsureDB()
  OS.db.stats.chatAdsSeen = (OS.db.stats.chatAdsSeen or 0) + 1
  if parsed.kind == "demand" then
    if Str(event, "") == "CHAT_MSG_CHANNEL" then
      local cr = (not IsSec(channelBaseName) and Str(channelBaseName, "") ~= "") and channelBaseName or channelName
      if not IsSec(cr) and IsServicesBaseName(cr) then Chat.TryWhisperBack(sender, parsed.destKey) end
    end
  elseif parsed.kind == "driver" then
    hostRef.ReportDriver(Chat.id, {
      name = parsed.sender, rawName = OS.FullName(sender), dest = parsed.dest, price = parsed.price,
      state = "open", seats = nil, queue = 0, faction = OS.PlayerFaction(), note = parsed.note, readOnly = true,
    })
  end
end

function Chat.OpenWhisper(name, dest)
  local clean = Clean(name)
  if clean == "" then return false end
  local tgt = IsFn(OS.CompactTarget) and OS.CompactTarget(name) or clean
  if tgt == "" then tgt = clean end
  local sTgt = IsFn(OS.CompactTarget) and OS.CompactTarget(name, true) or ""
  if sTgt == "" then sTgt = tgt end
  local dTxt = San(dest or "", 40)
  local text = "/w " .. sTgt .. " " .. (dTxt ~= "" and ("Hi, summon to " .. dTxt .. "?") or "Hi, summon available?")
  if OS.IsTestMode() then OS.Print("[Test Mode] Blocked OpenWhisper: " .. text); return true, text end
  if IsFn(ChatFrame_SendTell) and pcall(ChatFrame_SendTell, tgt) then return true, text end
  if IsFn(ChatFrame_OpenChat) then pcall(ChatFrame_OpenChat, text) end
  return true, text
end

function Chat.ServicesCooldownRemaining()
  OS.EnsureDB()
  local cd = max(300, floor(Num(OS.db.driver and OS.db.driver.adCooldown, 900)))
  local lastAt, nowE = floor(Num(OS.db.stats and OS.db.stats.lastServicesPostAt, 0)), OS.Epoch()
  return (lastAt > 0 and nowE >= lastAt and (nowE - lastAt) < cd) and (cd - (nowE - lastAt)) or 0
end

function Chat.PostServicesAd(adText, channelIdOverride)
  if OS.IsTestMode() then OS.Print("[Test Mode] Blocked /Services ad post (no chat traffic sent)."); return false, "test_mode" end
  OS.EnsureDB()
  local restricted, reason = OS.IsRestricted()
  if restricted then return false, reason or "restricted" end
  local dCfg = OS.db.driver or {}
  local tpl = (adText ~= nil and Str(adText, "") ~= "") and adText or dCfg.adText or "WTS Summon to {dest} - {price} (OpenSummons)"
  local sh = (OS.Driver and IsFn(OS.Driver.GetShift)) and OS.Driver.GetShift() or {}
  local sp = sh.price ~= nil and sh.price or dCfg.price or 0
  local msg = OS.FormatTemplate(tpl, {
    dest = sh.dest or dCfg.dest or "", price = (sp == 0 and dCfg.acceptQuickRides) and "Free" or sp, driver = OS.PlayerName(),
  }, 200)
  if msg == "" then return false, "empty" end
  local cid, cname = 0, ""
  if channelIdOverride ~= nil then
    if IsFn(GetChannelName) then
      local ok, id, name = pcall(GetChannelName, channelIdOverride)
      if ok and not IsSec(id) and not IsSec(name) and Num(id, 0) > 0 then cid, cname = Num(id, 0), Str(name, "") end
    end
  else cid, cname = OS.GetChannelIdBySubstr("services") end
  if cid <= 0 or not IsServicesBaseName(cname) then return false, "services_only" end
  local rem = Chat.ServicesCooldownRemaining()
  if rem > 0 then return false, "cooldown", rem end
  if TrySendChat(msg, "CHANNEL", cid, true) then
    stats.tx = stats.tx + 1
    OS.db.stats.servicesPosts = (OS.db.stats.servicesPosts or 0) + 1
    OS.db.stats.lastServicesPostAt = OS.Epoch()
    return true, cid
  end
  if IsFn(ChatFrame_OpenChat) and pcall(ChatFrame_OpenChat, "/" .. tostring(cid) .. " " .. msg) then return true, cid, "chatbox" end
  return false, "send_unavailable"
end

Chat.ExtractPrice = ExtractPrice
OS.RegisterEvent("CHAT_MSG_CHANNEL", Chat.HandleChatEvent)
OS.RegisterEvent("CHAT_MSG_SAY", Chat.HandleChatEvent)
OS.RegisterEvent("CHAT_MSG_YELL", Chat.HandleChatEvent)
OS.AdapterHost.Register(Chat)
