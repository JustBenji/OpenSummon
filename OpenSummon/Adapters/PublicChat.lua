-- OpenSummon: Adapters/PublicChat.lua
-- Passive parser for /Services, /say, and /yell summoning ads and demand.
-- Reports read-only [Chat] rows. Outbound ads are strictly restricted to Services.
-- Never parses CHAT_MSG_WHISPER. Opt-in /Services whisper-back is strictly rate-limited.

local _, OS = ...
local Chat = {
  id = "chat",
  label = "Public Chat (/Services)",
  prefix = nil,
  enabledDefault = true,
  readOnly = true,
  stats = { rx = 0, tx = 0, dropped = 0 },
}

local hostRef = nil
local repliedAt = {} -- [lowerKey] = epoch
local whisperSentTimes = {} -- list of epoch timestamps (30/hr cap, >=8s gap)
local WHISPER_PLAYER_COOLDOWN = 3600
local WHISPER_GLOBAL_GAP = 8
local WHISPER_HOURLY_MAX = 30

function Chat:Init(host)
  hostRef = host
end

function Chat:Stats()
  return {
    rx = Chat.stats.rx,
    tx = Chat.stats.tx,
    dropped = Chat.stats.dropped,
    seen = hostRef and hostRef.GetSightingCount(Chat.id) or 0,
  }
end

local function ExtractPrice(lowerMsg)
  local s = " " .. OS.Str(lowerMsg, "") .. " "

  -- Ignore time durations such as "in 5s", "within 10s", "5s cd/cast/eta/wait", "5 sec".
  s = s:gsub("(%s)in%s+%d+%.?%d*%s*s([^%a])", "%1 %2")
  s = s:gsub("(%s)within%s+%d+%.?%d*%s*s([^%a])", "%1 %2")
  s = s:gsub("(%s)under%s+%d+%.?%d*%s*s([^%a])", "%1 %2")
  s = s:gsub("(%s)after%s+%d+%.?%d*%s*s([^%a])", "%1 %2")
  s = s:gsub("(%s)every%s+%d+%.?%d*%s*s([^%a])", "%1 %2")
  s = s:gsub("(%s)takes%s+%d+%.?%d*%s*s([^%a])", "%1 %2")
  s = s:gsub("(%s)%d+%.?%d*%s*s%s+cd([^%a])", "%1 %2")
  s = s:gsub("(%s)%d+%.?%d*%s*s%s+cast([^%a])", "%1 %2")
  s = s:gsub("(%s)%d+%.?%d*%s*s%s+eta([^%a])", "%1 %2")
  s = s:gsub("(%s)%d+%.?%d*%s*s%s+wait([^%a])", "%1 %2")
  s = s:gsub("(%s)%d+%.?%d*%s*sec[a-z]*([^%a])", "%1 %2")

  -- Strip thousands commas (",000") before converting EU decimal commas (",5").
  local prev
  repeat
    prev = s
    s = s:gsub("(%d),(%d%d%d)(%D)", "%1%2%3")
  until s == prev
  s = s:gsub("(%d),(%d)", "%1.%2")

  -- Combined gold + silver (e.g. "1g 50s", "1g50s", "1 gold 50s").
  local cg, cs = s:match("[^%w](%d+)%s*g%s*(%d+)%s*s[^%a]")
  if not cg then
    cg, cs = s:match("[^%w](%d+)%s*gold%s*(%d+)%s*s[^%a]")
  end
  if cg and cs then
    local gn = OS.Num(cg, 0)
    local sn = OS.Num(cs, 0)
    if gn >= 0 and gn <= 10000 and sn >= 0 and sn <= 9999 then
      local total = math.floor(gn * 10000 + sn * 100 + 0.5)
      if total > 0 then
        return total
      end
    end
  end

  -- Standalone gold (e.g. "10g", "1.5g", "1,5g", "1,000g", "5 gold").
  local g = s:match("[^%w](%d+%.?%d*)%s*g[^%a]")
  if not g then
    g = s:match("[^%w](%d+%.?%d*)%s*gold[^%a]")
  end
  if g then
    local n = OS.Num(g, 0)
    if n > 0 and n <= 10000 then
      return math.floor(n * 10000 + 0.5)
    end
  end

  -- Standalone silver (e.g. "50s", "100s", "150 silver").
  local sv = s:match("[^%w](%d+%.?%d*)%s*s[^%a]")
  if not sv then
    sv = s:match("[^%w](%d+%.?%d*)%s*silver[^%a]")
  end
  if sv then
    local n = OS.Num(sv, 0)
    if n > 0 and n <= 99999 then
      return math.floor(n * 100 + 0.5)
    end
  end

  return 0
end

-- Preserve UTF-8 non-ASCII bytes (0x80..0xFF) while normalizing ASCII punctuation.
local function HasPaddedWord(padded, words)
  for i = 1, #words do
    if padded:find(words[i], 1, true) then
      return true
    end
  end
  return false
end

local SUMMON_WORDS = { " summon ", " summons ", " summoning ", " sum ", " sums ", " summ ", " wuber " }
local STRONG_SELL_WORDS = { " wts ", " selling ", " offering ", " open ", " ready ", " clickers " }
local WEAK_SELL_WORDS = { " 123 ", " inv " }
local BUY_WORDS = { " need ", " wtb ", " lf ", " lfm ", " looking ", " buying " }

function Chat.ParseLine(msg, sender)
  local text = OS.Sanitize(msg, 220)
  if text == "" then
    return nil
  end
  local lower = text:lower()
  local padded = " " .. lower:gsub("[%c%p]", " "):gsub("%s+", " ") .. " "
  if not HasPaddedWord(padded, SUMMON_WORDS) then
    return nil
  end
  local who = OS.CleanName(sender)
  if who == "" then
    return nil
  end
  local place = OS.Places.Match(text)
  if not place then
    return nil
  end

  local isBuy = HasPaddedWord(padded, BUY_WORDS)
  local isStrongSell = HasPaddedWord(padded, STRONG_SELL_WORDS)
  local isSell = isStrongSell or HasPaddedWord(padded, WEAK_SELL_WORDS)
  local price = ExtractPrice(lower)

  -- Prioritize BUY over weak cues ("inv"/"123") when combined with demand verbs.
  if isBuy and not isStrongSell then
    return { kind = "demand", sender = who, dest = place.name, destKey = place.key }
  end
  if isSell or price > 0 or lower:find("summon to", 1, true) or lower:find("sum to", 1, true) then
    return { kind = "driver", sender = who, dest = place.name, destKey = place.key, price = price, note = text }
  end
  return nil
end

local function DispatchWhisper(target, text)
  local cleanWho = OS.CleanName(target)
  local cleanMsg = OS.Sanitize(text, 220)
  if cleanWho == "" or cleanMsg == "" then return false, "invalid" end
  if OS.IsTestMode() then
    OS.Print("[Test Mode] Blocked whisper to " .. cleanWho .. ": " .. OS.TruncUtf8(cleanMsg, 80))
    return true, "test_mode"
  end
  if type(C_ChatInfo) == "table" and type(C_ChatInfo.SendChatMessage) == "function" then
    local ok, sent = pcall(C_ChatInfo.SendChatMessage, cleanMsg, "WHISPER", nil, cleanWho)
    if ok and sent ~= false then Chat.stats.tx = Chat.stats.tx + 1; return true end
    return false, "send_failed"
  end
  if type(_G.SendChatMessage) == "function" then
    local ok, sent = pcall(_G.SendChatMessage, cleanMsg, "WHISPER", nil, cleanWho)
    if ok and sent ~= false then Chat.stats.tx = Chat.stats.tx + 1; return true end
    return false, "send_failed"
  end
  return false, "send_unavailable"
end

-- Hardware-click helper for Rider/Driver manual thanks whispers.
function Chat.SendWhisperSafe(who, text)
  if OS.InCombat() or OS.IsRestricted() then return false, "combat" end
  local cleanWho = OS.CleanName(who)
  local cleanMsg = OS.Sanitize(text, 200)
  if cleanWho == "" or cleanMsg == "" then return false, "invalid" end
  return DispatchWhisper(cleanWho, cleanMsg)
end

local function IsServicesBaseName(rawName)
  local s = OS.Str(rawName, "")
  s = s:gsub("^%d+%.%s*", "")
  local base = s:match("^(.-)%s*%-%s*") or s
  base = (base:match("^%s*(.-)%s*$") or ""):lower()
  return base == "services" or base == "trade (services)"
end

-- Opt-in, strictly rate-limited auto-whisper back for clear public /Services demand.
function Chat.TryWhisperBack(who, dest, destKey)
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
    local okInst, inInst = pcall(IsInInstance)
    if okInst and not OS.IsSecret(inInst) and inInst then return false, "instance" end
  end
  if type(IsInRaid) == "function" then
    local okRaid, inRaid = pcall(IsInRaid)
    if okRaid and not OS.IsSecret(inRaid) and inRaid then return false, "raid" end
  end

  local clean = OS.CleanName(who)
  local key = OS.Key(who)
  if clean == "" or key == "" or key == OS.Key(OS.PlayerName()) then return false, "self" end
  if OS.Block and OS.Block.IsBlocked(clean, "rider") then return false, "blocked" end
  if OS.Driver.rosterKeys and OS.Driver.rosterKeys[key] then return false, "in_group" end

  local myDest, myKey = OS.Places.Normalize(dCfg.dest or "")
  if myKey == "" or destKey ~= myKey then return false, "dest_mismatch" end

  if hostRef then
    if type(hostRef.HasStructuredDriver) == "function" then
      if hostRef.HasStructuredDriver(key) then return false, "driver" end
    elseif hostRef.GetDrivers then
      local known = hostRef.GetDrivers("", true)
      for i = 1, #known do if known[i].key == key and not known[i].readOnly then return false, "driver" end end
    end
  end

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
  local priceStr = OS.FormatMoney(dCfg.price or 0)
  local msg = myDest .. " summon (" .. priceStr .. ") - whisper \"" .. kw .. "\" for an invite!"
  local ok, err = DispatchWhisper(clean, msg)
  if not ok then return false, err end
  repliedAt[key] = nowE
  whisperSentTimes[#whisperSentTimes + 1] = nowE
  return true, msg
end

function Chat.ResetWhisperBackLimits()
  repliedAt = {}
  whisperSentTimes = {}
end

function Chat.HandleChatEvent(event, text, sender, _, channelName, _, _, _, _, channelBaseName)
  if not hostRef or not hostRef.IsEnabled(Chat.id) then
    return
  end
  if OS.Str(event, "") == "CHAT_MSG_WHISPER" then
    return
  end
  -- Ignore secret values safely.
  if OS.IsSecret(text) or OS.IsSecret(sender) then
    Chat.stats.dropped = Chat.stats.dropped + 1
    return
  end
  local parsed = Chat.ParseLine(text, sender)
  if not parsed then
    return
  end
  Chat.stats.rx = Chat.stats.rx + 1
  OS.EnsureDB()
  OS.db.stats.chatAdsSeen = (OS.db.stats.chatAdsSeen or 0) + 1

  if parsed.kind == "demand" then
    local senderKey = OS.Key(parsed.sender)
    if senderKey ~= "" and senderKey ~= OS.Key(OS.PlayerName()) and not (OS.Block and OS.Block.IsBlocked(parsed.sender, "rider")) then
      hostRef.ReportDemand(parsed.dest, nil, senderKey)
    end
    if OS.Str(event, "") == "CHAT_MSG_CHANNEL" then
      local chanRaw = (not OS.IsSecret(channelBaseName) and OS.Str(channelBaseName, "") ~= "") and channelBaseName or channelName
      if not OS.IsSecret(chanRaw) and IsServicesBaseName(chanRaw) then
        Chat.TryWhisperBack(sender, parsed.dest, parsed.destKey)
      end
    end
  elseif parsed.kind == "driver" then
    hostRef.ReportDriver(Chat.id, {
      name = parsed.sender,
      rawName = OS.FullName(sender),
      dest = parsed.dest,
      price = parsed.price,
      state = "open",
      seats = nil,
      queue = 0,
      faction = OS.PlayerFaction(),
      note = parsed.note,
      readOnly = true,
    })
  end
end

-- Open a manual whisper editbox (never auto-sends).
function Chat.OpenWhisper(name, dest)
  local clean = OS.CleanName(name)
  if clean == "" then
    return false
  end
  local destText = OS.Sanitize(dest or "", 40)
  local prompt = destText ~= ""
    and ("Hi, summon to " .. destText .. "?")
    or "Hi, summon available?"
  local text = "/w " .. clean .. " " .. prompt
  if OS.IsTestMode() then
    OS.Print("[Test Mode] Blocked OpenWhisper: " .. text)
    return true, text
  end
  if type(ChatFrame_SendTell) == "function" then
    local ok = pcall(ChatFrame_SendTell, clean)
    if ok then
      return true, text
    end
  end
  if type(ChatFrame_OpenChat) == "function" then
    pcall(ChatFrame_OpenChat, text)
    return true, text
  end
  return true, text
end

function Chat.ServicesCooldownRemaining()
  OS.EnsureDB()
  local cooldown = math.max(300, math.floor(OS.Num(OS.db.driver and OS.db.driver.adCooldown, 900)))
  local lastAt = math.floor(OS.Num(OS.db.stats and OS.db.stats.lastServicesPostAt, 0))
  local nowEpoch = OS.Epoch()
  if lastAt > 0 and nowEpoch >= lastAt then
    local elapsed = nowEpoch - lastAt
    if elapsed < cooldown then
      return cooldown - elapsed
    end
  end
  return 0
end

-- Strict ToS/anti-spam guard: ONLY allows posting to the "Services" channel.
function Chat.PostServicesAd(adText, channelIdOverride)
  if OS.IsTestMode() then
    OS.Print("[Test Mode] Blocked /Services ad post (no chat traffic sent).")
    return false, "test_mode"
  end
  OS.EnsureDB()
  local restricted, reason = OS.IsRestricted()
  if restricted then
    return false, reason or "restricted"
  end

  local tpl = adText
  if tpl == nil or OS.Str(tpl, "") == "" then
    tpl = (OS.db.driver and OS.db.driver.adText) or "WTS Summon to {dest} - {price} (OpenSummons)"
  end
  local shift = (OS.Driver and type(OS.Driver.GetShift) == "function") and OS.Driver.GetShift() or {}
  local msg = OS.FormatTemplate(tpl, {
    dest = shift.dest or (OS.db.driver and OS.db.driver.dest) or "",
    price = shift.price ~= nil and shift.price or (OS.db.driver and OS.db.driver.price) or 0,
    driver = OS.PlayerName(),
  }, 200)
  if msg == "" then
    return false, "empty"
  end

  local cid = 0
  local cname = ""
  if channelIdOverride ~= nil then
    if type(GetChannelName) == "function" then
      local ok, id, name = pcall(GetChannelName, channelIdOverride)
      if ok and not OS.IsSecret(id) and not OS.IsSecret(name) and OS.Num(id, 0) > 0 then
        cid = OS.Num(id, 0)
        cname = OS.Str(name, "")
      end
    end
    if cid <= 0 or not IsServicesBaseName(cname) then
      return false, "services_only"
    end
  else
    cid, cname = OS.GetChannelIdBySubstr("services")
    if cid <= 0 or not IsServicesBaseName(cname) then
      return false, "services_only"
    end
  end

  local remaining = Chat.ServicesCooldownRemaining()
  if remaining > 0 then
    return false, "cooldown", remaining
  end

  local sent = false
  if type(C_ChatInfo) == "table" and type(C_ChatInfo.SendChatMessage) == "function" then
    local ok, res = pcall(C_ChatInfo.SendChatMessage, msg, "CHANNEL", nil, cid)
    if ok and res ~= false then
      sent = true
    end
  end
  if not sent and type(_G.SendChatMessage) == "function" then
    local ok, res = pcall(_G.SendChatMessage, msg, "CHANNEL", nil, cid)
    if ok and res ~= false then
      sent = true
    end
  end
  if sent then
    Chat.stats.tx = Chat.stats.tx + 1
    OS.db.stats.servicesPosts = (OS.db.stats.servicesPosts or 0) + 1
    OS.db.stats.lastServicesPostAt = OS.Epoch()
    return true, cid
  end
  if type(ChatFrame_OpenChat) == "function" then
    local ok = pcall(ChatFrame_OpenChat, "/" .. tostring(cid) .. " " .. msg)
    if ok then
      return true, cid, "chatbox"
    end
  end
  return false, "send_unavailable"
end

Chat.ExtractPrice = ExtractPrice

OS.RegisterEvent("CHAT_MSG_CHANNEL", Chat.HandleChatEvent)
OS.RegisterEvent("CHAT_MSG_SAY", Chat.HandleChatEvent)
OS.RegisterEvent("CHAT_MSG_YELL", Chat.HandleChatEvent)

OS.AdapterHost.Register(Chat)
