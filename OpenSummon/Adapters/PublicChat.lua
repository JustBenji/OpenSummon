-- OpenSummon: Adapters/PublicChat.lua
-- Passive parser for /Services, /say, and /yell summoning ads and demand.
-- Reports read-only [Chat] rows. Outbound ads are strictly restricted to Services.
-- Never parses CHAT_MSG_WHISPER and never sends background whispers.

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

function Chat:Init(host)
  hostRef = host
end

function Chat:SetEnabled()
  -- Passive listener; nothing to join automatically.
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
local function HasWord(lowerMsg, words)
  local norm = lowerMsg:gsub("[%c%p]", " ")
  local padded = " " .. norm:gsub("%s+", " ") .. " "
  for i = 1, #words do
    if padded:find(" " .. words[i] .. " ", 1, true) then
      return true
    end
  end
  return false
end

local SUMMON_WORDS = { "summon", "summons", "summoning", "sum", "sums", "summ", "wuber" }
local STRONG_SELL_WORDS = { "wts", "selling", "offering", "open", "ready", "clickers" }
local WEAK_SELL_WORDS = { "123", "inv" }
local STRONG_BUY_WORDS = { "need", "wtb", "lf" }
local BUY_WORDS = { "wtb", "lf", "lfm", "looking", "need", "buying" }

function Chat.ParseLine(msg, sender)
  local text = OS.Sanitize(msg, 220)
  local who = OS.CleanName(sender)
  if text == "" or who == "" then
    return nil
  end
  local lower = text:lower()
  if not HasWord(lower, SUMMON_WORDS) then
    return nil
  end
  local place = OS.Places.Match(text)
  if not place then
    return nil
  end

  local isStrongBuy = HasWord(lower, STRONG_BUY_WORDS)
  local isBuy = isStrongBuy or HasWord(lower, BUY_WORDS)
  local isStrongSell = HasWord(lower, STRONG_SELL_WORDS)
  local isWeakSell = HasWord(lower, WEAK_SELL_WORDS)
  local isSell = isStrongSell or isWeakSell
  local price = ExtractPrice(lower)

  -- Prioritize BUY over weak cues ("inv"/"123") when combined with "need"/"wtb"/"lf".
  if isStrongBuy and not isStrongSell then
    return { kind = "demand", sender = who, dest = place.name, destKey = place.key, sample = text }
  end
  if isBuy and not isSell then
    return { kind = "demand", sender = who, dest = place.name, destKey = place.key, sample = text }
  end
  if isSell or price > 0 or lower:find("summon to", 1, true) or lower:find("sum to", 1, true) then
    return { kind = "driver", sender = who, dest = place.name, destKey = place.key, price = price, note = text }
  end
  return nil
end

function Chat.HandleChatEvent(event, text, sender)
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
    hostRef.ReportDemand(parsed.dest, parsed.sample, OS.Key(parsed.sender))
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

local function IsServicesBaseName(rawName)
  local s = OS.Str(rawName, "")
  s = s:gsub("^%d+%.%s*", "")
  local base = s:match("^(.-)%s*%-%s*") or s
  base = (base:match("^%s*(.-)%s*$") or ""):lower()
  return base == "services"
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
    local ok = pcall(C_ChatInfo.SendChatMessage, msg, "CHANNEL", nil, cid)
    if ok then
      sent = true
    end
  end
  if not sent and type(_G.SendChatMessage) == "function" then
    local ok = pcall(_G.SendChatMessage, msg, "CHANNEL", nil, cid)
    if ok then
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
