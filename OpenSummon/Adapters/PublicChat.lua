-- OpenSummon: Adapters/PublicChat.lua
-- Passive parser for /Services, /say, and /yell summoning ads and demand.
-- Reports read-only [Chat] rows. Outbound ads are strictly restricted to Services.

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
  local g = lowerMsg:match("(%d+%.?%d*)%s*g[^%a]")
  if not g then
    g = lowerMsg:match("(%d+%.?%d*)%s*g$")
  end
  if not g then
    g = lowerMsg:match("(%d+%.?%d*)%s*gold")
  end
  if g then
    local n = OS.Num(g, 0)
    if n > 0 and n <= 500 then
      return math.floor(n * 10000 + 0.5)
    end
  end
  local s = lowerMsg:match("(%d+)%s*s[^%a]")
  if not s then
    s = lowerMsg:match("(%d+)%s*s$")
  end
  if s then
    local n = OS.Num(s, 0)
    if n > 0 and n <= 99 then
      return math.floor(n * 100 + 0.5)
    end
  end
  return 0
end

local function HasWord(lowerMsg, words)
  local padded = " " .. lowerMsg:gsub("[^%w']", " ") .. " "
  for i = 1, #words do
    if padded:find(" " .. words[i] .. " ", 1, true) then
      return true
    end
  end
  return false
end

local SUMMON_WORDS = { "summon", "summons", "summoning", "sum", "sums", "summ", "taxi", "port", "portal", "wuber" }
local SELL_WORDS = { "wts", "selling", "offering", "open", "ready", "clickers", "123", "inv" }
local BUY_WORDS = { "wtb", "lf", "lfm", "looking", "need", "buying", "any" }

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
  local isBuy = HasWord(lower, BUY_WORDS)
  local isSell = HasWord(lower, SELL_WORDS)
  local price = ExtractPrice(lower)

  if isBuy and not isSell then
    return { kind = "demand", sender = who, dest = place.name, destKey = place.key, sample = text }
  end
  if isSell or price > 0 or lower:find("summon to", 1, true) or lower:find("sum to", 1, true) then
    return { kind = "driver", sender = who, dest = place.name, destKey = place.key, price = price, note = text }
  end
  return nil
end

function Chat.HandleChatEvent(event, text, sender, _, channelString, _, _, _, _, channelBaseName)
  if not hostRef or not hostRef.IsEnabled(Chat.id) then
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
    hostRef.ReportDemand(parsed.dest, parsed.sample)
  elseif parsed.kind == "driver" then
    hostRef.ReportDriver(Chat.id, {
      name = parsed.sender,
      dest = parsed.dest,
      price = parsed.price,
      state = "open",
      seats = 0,
      queue = 0,
      faction = OS.PlayerFaction(),
      note = parsed.note,
      readOnly = true,
    })
  end
end

-- Build a whisper command for manual editbox fill (never auto-sends).
function Chat.OpenWhisper(name, dest)
  local clean = OS.CleanName(name)
  if clean == "" then
    return false
  end
  local text = "/w " .. clean .. " Hi, summon to " .. OS.Sanitize(dest or "", 40) .. "?"
  if type(ChatFrame_OpenChat) == "function" then
    pcall(ChatFrame_OpenChat, text)
    return true, text
  end
  return true, text
end

-- Strict ToS/anti-spam guard: ONLY allows posting to the "Services" channel.
function Chat.PostServicesAd(adText, channelIdOverride)
  local restricted, reason = OS.IsRestricted()
  if restricted then
    return false, reason or "restricted"
  end
  local msg = OS.Sanitize(adText, 200)
  if msg == "" then
    return false, "empty"
  end
  local cid = 0
  local cname = ""
  if channelIdOverride and type(GetChannelName) == "function" then
    local ok, id, name = pcall(GetChannelName, channelIdOverride)
    if ok and not OS.IsSecret(id) and OS.Num(id, 0) > 0 then
      cid = OS.Num(id, 0)
      cname = OS.Str(name, "")
    end
  end
  if cid <= 0 then
    cid, cname = OS.GetChannelIdByName("Services")
  end
  if cid <= 0 or not OS.Str(cname, ""):lower():find("services", 1, true) then
    return false, "services_only"
  end
  if type(SendChatMessage) == "function" then
    local ok = pcall(SendChatMessage, msg, "CHANNEL", nil, cid)
    if ok then
      Chat.stats.tx = Chat.stats.tx + 1
      OS.EnsureDB()
      OS.db.stats.servicesPosts = (OS.db.stats.servicesPosts or 0) + 1
      return true, cid
    end
  end
  return false, "send_unavailable"
end

OS.RegisterEvent("CHAT_MSG_CHANNEL", Chat.HandleChatEvent)
OS.RegisterEvent("CHAT_MSG_SAY", Chat.HandleChatEvent)
OS.RegisterEvent("CHAT_MSG_YELL", Chat.HandleChatEvent)

OS.AdapterHost.Register(Chat)
