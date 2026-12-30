-- OpenSummon: Adapters/PublicChat.lua
local _, OS = ...
local stats = { rx = 0, tx = 0, dropped = 0 }
local Chat = {
  id = "chat",
  label = "Public Chat (/Services)",
  prefix = nil,
  enabledDefault = true,
  readOnly = true,
  stats = stats,
}

local floor, max = math.floor, math.max
local hostRef, repliedAt, whisperSentTimes = nil, {}, {}
local WHISPER_PLAYER_COOLDOWN, WHISPER_GLOBAL_GAP, WHISPER_HOURLY_MAX = 3600, 8, 30

function Chat:Init(host) hostRef = host end

function Chat:Stats()
  return { rx = stats.rx, tx = stats.tx, dropped = stats.dropped, seen = hostRef and hostRef.GetSightingCount(Chat.id) or 0 }
end

local DUR_PATS = { "(%s)%d+%.?%d*%s*sec[a-z]*([^%a])" }
for _, w in ipairs({ "in", "within", "under", "after", "every", "takes" }) do DUR_PATS[#DUR_PATS + 1] = "(%s)" .. w .. "%s+%d+%.?%d*%s*s([^%a])" end
for _, w in ipairs({ "cd", "cast", "eta", "wait" }) do DUR_PATS[#DUR_PATS + 1] = "(%s)%d+%.?%d*%s*s%s+" .. w .. "([^%a])" end

local function ExtractPrice(lowerMsg)
  local s = " " .. OS.Str(lowerMsg, "") .. " "
  for i = 1, #DUR_PATS do s = s:gsub(DUR_PATS[i], "%1 %2") end
  local prev
  repeat prev = s; s = s:gsub("(%d),(%d%d%d)(%D)", "%1%2%3") until s == prev
  s = s:gsub("(%d),(%d)", "%1.%2")

  local cg, cs = s:match("[^%w](%d+)%s*g%s*(%d+)%s*s[^%a]")
  if not cg then cg, cs = s:match("[^%w](%d+)%s*gold%s*(%d+)%s*s[^%a]") end
  if cg and cs then
    local gn, sn = OS.Num(cg, 0), OS.Num(cs, 0)
    if gn >= 0 and gn <= 10000 and sn >= 0 and sn <= 9999 then
      local total = floor(gn * 10000 + sn * 100 + 0.5)
      if total > 0 then return total end
    end
  end

  local g = s:match("[^%w](%d+%.?%d*)%s*g[^%a]") or s:match("[^%w](%d+%.?%d*)%s*gold[^%a]")
  if g then
    local n = OS.Num(g, 0)
    if n > 0 and n <= 10000 then return floor(n * 10000 + 0.5) end
  end

  local sv = s:match("[^%w](%d+%.?%d*)%s*s[^%a]") or s:match("[^%w](%d+%.?%d*)%s*silver[^%a]")
  if sv then
    local n = OS.Num(sv, 0)
    if n > 0 and n <= 99999 then return floor(n * 100 + 0.5) end
  end
  return 0
end

local function HasPaddedWord(padded, words)
  for i = 1, #words do if padded:find(words[i], 1, true) then return true end end
  return false
end

local SUMMON_WORDS = { " summon ", " summons ", " summoning ", " sum ", " sums ", " summ ", " wuber " }
local EXCLUDE_WORDS = { " tank ", " healer ", " heal ", " dps ", " lfg ", " boost ", " carry ", " layer ", " have summon ", " got summon " }
local STRONG_SELL_WORDS = { " wts ", " selling ", " offering ", " open ", " ready ", " clickers " }
local WEAK_SELL_WORDS = { " 123 ", " inv " }
local BUY_WORDS = { " need ", " wtb ", " lf ", " lfm ", " looking ", " buying " }

function Chat.ParseLine(msg, sender)
  local raw = OS.Str(msg, ""):lower()
  if not (raw:find("sum", 1, true) or raw:find("wuber", 1, true)) then return nil end
  local text = OS.Sanitize(msg, 220)
  if text == "" then return nil end
  local lower = text:lower()
  local padded = " " .. lower:gsub("[%c%p]", " "):gsub("%s+", " ") .. " "
  if not HasPaddedWord(padded, SUMMON_WORDS) or HasPaddedWord(padded, EXCLUDE_WORDS) or padded:find(" lf%d+m ") then return nil end
  local who = OS.CleanName(sender)
  if who == "" then return nil end
  local place = OS.Places.Match(text)
  if not place then return nil end

  local isBuy = HasPaddedWord(padded, BUY_WORDS)
  local isStrongSell = HasPaddedWord(padded, STRONG_SELL_WORDS)
  local isSell = isStrongSell or HasPaddedWord(padded, WEAK_SELL_WORDS)
  local price = ExtractPrice(lower)

  if isBuy and not isStrongSell then
    return { kind = "demand", sender = who, dest = place.name, destKey = place.key }
  end
  if isSell or price > 0 or lower:find("summon to", 1, true) or lower:find("sum to", 1, true) then
    return { kind = "driver", sender = who, dest = place.name, destKey = place.key, price = price, note = text }
  end
  return nil
end

local function TrySendChat(msg, kind, target, fallback)
  local fn = type(C_ChatInfo) == "table" and type(C_ChatInfo.SendChatMessage) == "function" and C_ChatInfo.SendChatMessage or nil
  if fn then
    local ok, res = pcall(fn, msg, kind, nil, target)
    if ok and res ~= false then return true end
    if not fallback then return false, "send_failed" end
  end
  if type(_G.SendChatMessage) == "function" then
    local ok, res = pcall(_G.SendChatMessage, msg, kind, nil, target)
    if ok and res ~= false then return true end
    return false, "send_failed"
  end
  return false, fn and "send_failed" or "send_unavailable"
end

local function DispatchWhisper(target, text)
  local cleanWho, cleanMsg = OS.CleanName(target), OS.Sanitize(text, 220)
  if cleanWho == "" or cleanMsg == "" then return false, "invalid" end
  if OS.IsTestMode() then
    OS.Print("[Test Mode] Blocked whisper to " .. cleanWho .. ": " .. OS.TruncUtf8(cleanMsg, 80))
    return true, "test_mode"
  end
  local ok, err = TrySendChat(cleanMsg, "WHISPER", cleanWho, false)
  if ok then stats.tx = stats.tx + 1; return true end
  return false, err
end

function Chat.SendWhisperSafe(who, text)
  if OS.InCombat() or OS.IsRestricted() then return false, "combat" end
  local cleanWho, cleanMsg = OS.CleanName(who), OS.Sanitize(text, 200)
  if cleanWho == "" or cleanMsg == "" then return false, "invalid" end
  return DispatchWhisper(cleanWho, cleanMsg)
end

local SERVICES_BASES = {
  services = true, ["trade (services)"] = true, ["handel (dienste)"] = true,
  ["commerce (services)"] = true, ["comercio (servicios)"] = true,
  ["comércio (serviços)"] = true, ["торговля (услуги)"] = true, ["Торговля (Услуги)"] = true,
}

local function IsServicesBaseName(rawName)
  local s = OS.Str(rawName, ""):gsub("^%d+%.%s*", "")
  local base = ((s:match("^(.-)%s*%-%s*") or s):match("^%s*(.-)%s*$") or ""):lower()
  return SERVICES_BASES[base] == true
end

function Chat.TryWhisperBack(who, destKey)
  if OS.IsTestMode() then
    OS.Print("[Test Mode] Blocked auto-whisper back to " .. OS.CleanName(who) .. ".")
    return false, "test_mode"
  end
  OS.EnsureDB()
  local dCfg = OS.db.driver or {}
  if not dCfg.whisperBack then return false, "disabled" end
  if not OS.Driver or OS.Driver.state ~= "open" then return false, "not_open" end
  if OS.Driver.ComputeSeats and OS.Driver.ComputeSeats() <= 0 then return false, "full" end
  if OS.InCombat() or OS.IsRestricted() then return false, "combat" end
  if type(IsInInstance) == "function" then
    local okI, inI = pcall(IsInInstance)
    if okI and not OS.IsSecret(inI) and inI then return false, "instance" end
  end
  if type(IsInRaid) == "function" then
    local okR, inR = pcall(IsInRaid)
    if okR and not OS.IsSecret(inR) and inR then return false, "raid" end
  end

  local clean, key = OS.CleanName(who), OS.Key(who)
  if clean == "" or key == "" or key == OS.Key(OS.PlayerName()) then return false, "self" end
  if OS.Block and OS.Block.IsBlocked(clean, "rider") then return false, "blocked" end
  if OS.Driver.rosterKeys and OS.Driver.rosterKeys[key] then return false, "in_group" end

  local myDest, myKey = OS.Places.Normalize(dCfg.dest or "")
  if myKey == "" or destKey ~= myKey then return false, "dest_mismatch" end
  if hostRef and hostRef.HasStructuredDriver(key) then return false, "driver" end

  local nowE = OS.Epoch()
  for pk, ts in pairs(repliedAt) do
    if (nowE - ts) >= WHISPER_PLAYER_COOLDOWN then repliedAt[pk] = nil end
  end
  if repliedAt[key] and (nowE - repliedAt[key]) < WHISPER_PLAYER_COOLDOWN then return false, "player_cd" end
  local kept = {}
  for i = 1, #whisperSentTimes do
    if (nowE - whisperSentTimes[i]) < WHISPER_PLAYER_COOLDOWN then kept[#kept + 1] = whisperSentTimes[i] end
  end
  whisperSentTimes = kept
  if #whisperSentTimes >= WHISPER_HOURLY_MAX then return false, "hourly_cap" end
  if #whisperSentTimes > 0 and (nowE - whisperSentTimes[#whisperSentTimes]) < WHISPER_GLOBAL_GAP then return false, "gap" end

  local kw = OS.Sanitize(dCfg.whisperKeyword or "summon", 20)
  if kw == "" then kw = "summon" end
  local msg = myDest .. " summon (" .. OS.FormatMoney(dCfg.price or 0) .. ") - whisper \"" .. kw .. "\" for an invite!"
  local ok, err = DispatchWhisper(clean, msg)
  if not ok then return false, err end
  repliedAt[key] = nowE
  whisperSentTimes[#whisperSentTimes + 1] = nowE
  return true, msg
end

function Chat.ResetWhisperBackLimits()
  repliedAt, whisperSentTimes = {}, {}
end

function Chat.HandleChatEvent(event, text, sender, _, channelName, _, _, _, _, channelBaseName)
  if not hostRef or not hostRef.IsEnabled(Chat.id) or OS.Str(event, "") == "CHAT_MSG_WHISPER" then return end
  if OS.IsSecret(text) or OS.IsSecret(sender) then stats.dropped = stats.dropped + 1; return end
  local parsed = Chat.ParseLine(text, sender)
  if not parsed then return end
  stats.rx = stats.rx + 1
  OS.EnsureDB()
  OS.db.stats.chatAdsSeen = (OS.db.stats.chatAdsSeen or 0) + 1

  if parsed.kind == "demand" then
    if OS.Str(event, "") == "CHAT_MSG_CHANNEL" then
      local chanRaw = (not OS.IsSecret(channelBaseName) and OS.Str(channelBaseName, "") ~= "") and channelBaseName or channelName
      if not OS.IsSecret(chanRaw) and IsServicesBaseName(chanRaw) then Chat.TryWhisperBack(sender, parsed.destKey) end
    end
  elseif parsed.kind == "driver" then
    hostRef.ReportDriver(Chat.id, {
      name = parsed.sender, rawName = OS.FullName(sender), dest = parsed.dest, price = parsed.price,
      state = "open", seats = nil, queue = 0, faction = OS.PlayerFaction(), note = parsed.note, readOnly = true,
    })
  end
end

function Chat.OpenWhisper(name, dest)
  local clean = OS.CleanName(name)
  if clean == "" then return false end
  local dTxt = OS.Sanitize(dest or "", 40)
  local text = "/w " .. clean .. " " .. (dTxt ~= "" and ("Hi, summon to " .. dTxt .. "?") or "Hi, summon available?")
  if OS.IsTestMode() then OS.Print("[Test Mode] Blocked OpenWhisper: " .. text); return true, text end
  if type(ChatFrame_SendTell) == "function" and pcall(ChatFrame_SendTell, clean) then return true, text end
  if type(ChatFrame_OpenChat) == "function" then pcall(ChatFrame_OpenChat, text) end
  return true, text
end

function Chat.ServicesCooldownRemaining()
  OS.EnsureDB()
  local cd = max(300, floor(OS.Num(OS.db.driver and OS.db.driver.adCooldown, 900)))
  local lastAt, nowE = floor(OS.Num(OS.db.stats and OS.db.stats.lastServicesPostAt, 0)), OS.Epoch()
  if lastAt > 0 and nowE >= lastAt and (nowE - lastAt) < cd then return cd - (nowE - lastAt) end
  return 0
end

function Chat.PostServicesAd(adText, channelIdOverride)
  if OS.IsTestMode() then OS.Print("[Test Mode] Blocked /Services ad post (no chat traffic sent)."); return false, "test_mode" end
  OS.EnsureDB()
  local restricted, reason = OS.IsRestricted()
  if restricted then return false, reason or "restricted" end

  local dCfg = OS.db.driver or {}
  local tpl = (adText ~= nil and OS.Str(adText, "") ~= "") and adText or dCfg.adText or "WTS Summon to {dest} - {price} (OpenSummons)"
  local shift = (OS.Driver and type(OS.Driver.GetShift) == "function") and OS.Driver.GetShift() or {}
  local msg = OS.FormatTemplate(tpl, {
    dest = shift.dest or dCfg.dest or "",
    price = shift.price ~= nil and shift.price or dCfg.price or 0,
    driver = OS.PlayerName(),
  }, 200)
  if msg == "" then return false, "empty" end

  local cid, cname = 0, ""
  if channelIdOverride ~= nil then
    if type(GetChannelName) == "function" then
      local ok, id, name = pcall(GetChannelName, channelIdOverride)
      if ok and not OS.IsSecret(id) and not OS.IsSecret(name) and OS.Num(id, 0) > 0 then
        cid, cname = OS.Num(id, 0), OS.Str(name, "")
      end
    end
  else
    cid, cname = OS.GetChannelIdBySubstr("services")
  end
  if cid <= 0 or not IsServicesBaseName(cname) then return false, "services_only" end

  local rem = Chat.ServicesCooldownRemaining()
  if rem > 0 then return false, "cooldown", rem end

  if TrySendChat(msg, "CHANNEL", cid, true) then
    stats.tx = stats.tx + 1
    OS.db.stats.servicesPosts = (OS.db.stats.servicesPosts or 0) + 1
    OS.db.stats.lastServicesPostAt = OS.Epoch()
    return true, cid
  end
  if type(ChatFrame_OpenChat) == "function" and pcall(ChatFrame_OpenChat, "/" .. tostring(cid) .. " " .. msg) then
    return true, cid, "chatbox"
  end
  return false, "send_unavailable"
end

Chat.ExtractPrice = ExtractPrice
OS.RegisterEvent("CHAT_MSG_CHANNEL", Chat.HandleChatEvent)
OS.RegisterEvent("CHAT_MSG_SAY", Chat.HandleChatEvent)
OS.RegisterEvent("CHAT_MSG_YELL", Chat.HandleChatEvent)
OS.AdapterHost.Register(Chat)
