-- OpenSummon: Core/FairSort.lua
-- Provably fair, Zero-VIP sorting and cross-network deduplication.
-- Sort order:
--   1. Local let-down penalty (non-penalized first; 24h TTL on epoch timestamps)
--   2. Local favorites (user-chosen only)
--   3. State: open(free) > open(queued) > open(seats==0) > busy > paused
--   4. Price ascending (listed > 0 before unpriced == 0)
--   5. Lower queue length
--   6. Structured ([OS]/[W]) ahead of readOnly ([Chat])
--   7. Deterministic hourly TieHash(driverKey, dest, hour)
--   8. Canonical driver key ascending

local _, OS = ...
local FairSort = {}
OS.FairSort = FairSort

local MOD = 2147483647
local LETDOWN_TTL = 86400

-- Deterministic pure-Lua 5.1 rolling hash with hourly split-mix (zero bitwise ops).
function FairSort.TieHash(driverKey, dest, hour)
  local input = tostring(math.floor(OS.Num(hour, 0)))
    .. "|" .. OS.Str(driverKey, ""):lower()
    .. "|" .. OS.Str(dest, ""):lower()
  local h = 5381
  for i = 1, #input do
    local b = string.byte(input, i)
    h = (h * 33 + b) % MOD
  end
  for _ = 1, 2 do
    local lo = h % 65536
    local hi = math.floor(h / 65536)
    h = (lo * 48271 + hi * 65537 + lo * hi) % MOD
  end
  return h
end

function FairSort.StateRank(state, queue, seats)
  local s = OS.Str(state, ""):lower()
  local q = math.floor(OS.Num(queue, 0))
  if s == "open" then
    if seats ~= nil and not OS.IsSecret(seats) then
      local sn = tonumber(seats)
      if sn ~= nil and sn == sn and math.floor(sn) <= 0 then
        return 3
      end
    end
    if q <= 0 then
      return 1
    end
    return 2
  elseif s == "busy" then
    return 4
  elseif s == "paused" then
    return 5
  end
  return 6
end

local function NormSeats(v)
  if v == nil or OS.IsSecret(v) then
    return nil
  end
  local n = tonumber(v)
  if n == nil or n ~= n then
    return nil
  end
  return math.max(0, math.floor(n))
end

local function CopyTable(src)
  local dst = {}
  for k, v in pairs(src) do
    dst[k] = v
  end
  return dst
end

local function PreserveSparse(dst, src)
  if type(dst) ~= "table" or type(src) ~= "table" then
    return
  end
  if (dst.avgSummon == nil or OS.Num(dst.avgSummon, 0) <= 0)
    and src.avgSummon ~= nil and OS.Num(src.avgSummon, 0) > 0 then
    dst.avgSummon = math.floor(OS.Num(src.avgSummon, 0))
  end
  if (dst.note == nil or dst.note == "") and type(src.note) == "string" and src.note ~= "" then
    dst.note = src.note
  end
  if dst.seats == nil and src.seats ~= nil then
    dst.seats = NormSeats(src.seats)
  end
  if (dst.danger == nil or dst.danger == "") and src.danger ~= nil and not OS.IsSecret(src.danger) and src.danger ~= "" then
    dst.danger = src.danger
  end
  if dst.guildHouse == nil and src.guildHouse ~= nil and not OS.IsSecret(src.guildHouse) then
    dst.guildHouse = src.guildHouse
  end
  if (dst.team == nil or OS.Num(dst.team, 0) <= 0)
    and src.team ~= nil and OS.Num(src.team, 0) > 0 then
    dst.team = math.floor(OS.Num(src.team, 0))
  end
  if not dst.quickRide and src.quickRide == true and OS.Num(src.driverLevel, 0) >= 20 then
    dst.quickRide = true
    dst.driverLevel = math.floor(OS.Num(src.driverLevel, 0))
  end
  if OS.Num(dst.mapID, 0) <= 0 and OS.Num(src.mapID, 0) > 0 then
    dst.mapID = math.floor(OS.Num(src.mapID, 0))
    dst.x = OS.Num(src.x, 0)
    dst.y = OS.Num(src.y, 0)
  end
end

local function ShouldReplace(existing, candidate)
  -- Always prefer structured (non-readOnly) sightings over passive chat rows.
  if existing.readOnly and not candidate.readOnly then
    return true
  end
  if not existing.readOnly and candidate.readOnly then
    return false
  end
  local ets = OS.Num(existing.ts, 0)
  local cts = OS.Num(candidate.ts, 0)
  if cts ~= ets then
    return cts > ets
  end
  -- Exact timestamp tie: prefer native protocol deterministically.
  if candidate.adapterId == "native" and existing.adapterId ~= "native" then
    return true
  end
  return false
end

local function IsLetDownActive(val, nowEpoch)
  if val == true then
    return true
  end
  if type(val) == "number" then
    return (nowEpoch - val) <= LETDOWN_TTL
  end
  return false
end
FairSort.IsLetDownActive = IsLetDownActive

-- 4-tier Golden Quick Ride pool pricing based on open lvl 20+ Warlock supply.
function FairSort.QuickRidePrice(openQrCount)
  local n = math.floor(OS.Num(openQrCount, 0))
  if n <= 0 then return nil end
  if n <= 2 then return 20000 end  -- 2g
  if n <= 5 then return 15000 end  -- 1g 50s
  if n <= 9 then return 10000 end  -- 1g
  return 5000                      -- 50s
end

function FairSort.SortLocations(list)
  local out = {}
  if type(list) ~= "table" then return out end
  for i = 1, #list do out[i] = list[i] end
  table.sort(out, function(a, b)
    local pa, pb = a.allPenalized and true or false, b.allPenalized and true or false
    if pa ~= pb then return not pa end
    if a.availTier ~= b.availTier then return a.availTier < b.availTier end
    local ap, bp = math.max(0, math.floor(OS.Num(a.displayPrice, 0))), math.max(0, math.floor(OS.Num(b.displayPrice, 0)))
    if (ap > 0) ~= (bp > 0) then return ap > 0 end
    if ap ~= bp then return ap < bp end
    local af, bf = OS.Num(a.freeCount, 0), OS.Num(b.freeCount, 0)
    if af ~= bf then return af > bf end
    local ao, bo = OS.Num(a.openBookableCount, 0), OS.Num(b.openBookableCount, 0)
    if ao ~= bo then return ao > bo end
    local aq, bq = OS.Num(a.minQueue, 0), OS.Num(b.minQueue, 0)
    if aq ~= bq then return aq < bq end
    return OS.Str(a.key, "") < OS.Str(b.key, "")
  end)
  return out
end

-- Merge sightings grouped by adapterId into one deduplicated array.
-- Input: table of { [adapterId] = { [driverKey] = sighting } } OR flat array of sightings.
function FairSort.Merge(sightingsByAdapter)
  local merged = {}
  if type(sightingsByAdapter) ~= "table" then
    return {}
  end

  local function Ingest(s)
    if type(s) ~= "table" then
      return
    end
    local key = OS.Key(s.key or s.name)
    if key == "" then
      return
    end
    local state = OS.Str(s.state, "open"):lower()
    if state == "offline" then
      return
    end
    local hadPrice = (s.price ~= nil and not OS.IsSecret(s.price))
    local entry = merged[key]
    if not entry then
      local copy = CopyTable(s)
      copy.key = key
      copy.name = OS.CleanName(s.name or key)
      copy.price = math.max(0, math.floor(OS.Num(s.price, 0)))
      copy._hadPrice = hadPrice
      copy.queue = math.max(0, math.floor(OS.Num(s.queue, 0)))
      copy.seats = NormSeats(s.seats)
      copy.sources = {}
      if s.adapterId then
        copy.sources[1] = s.adapterId
      end
      merged[key] = copy
    else
      local src = s.adapterId
      local hasSrc = false
      if src then
        for i = 1, #entry.sources do
          if entry.sources[i] == src then
            hasSrc = true
            break
          end
        end
        if not hasSrc then
          entry.sources[#entry.sources + 1] = src
        end
      end
      local prevPrice = entry.price
      local prevHadPrice = entry._hadPrice
      local prevSources = entry.sources
      if ShouldReplace(entry, s) then
        local replacement = CopyTable(s)
        replacement.key = key
        replacement.name = OS.CleanName(s.name or key)
        replacement.price = math.max(0, math.floor(OS.Num(s.price, 0)))
        replacement._hadPrice = hadPrice
        if not hadPrice and prevHadPrice and prevPrice > 0 then
          replacement.price = prevPrice
          replacement._hadPrice = true
        end
        replacement.queue = math.max(0, math.floor(OS.Num(s.queue, 0)))
        replacement.seats = NormSeats(s.seats)
        replacement.sources = prevSources
        PreserveSparse(replacement, entry)
        merged[key] = replacement
      else
        if not prevHadPrice and hadPrice and OS.Num(s.price, 0) > 0 then
          entry.price = math.floor(OS.Num(s.price, 0))
          entry._hadPrice = true
        end
        PreserveSparse(entry, s)
      end
    end
  end

  -- Support flat array or nested map-of-maps.
  if #sightingsByAdapter > 0 then
    for i = 1, #sightingsByAdapter do
      Ingest(sightingsByAdapter[i])
    end
  else
    for _, bucket in pairs(sightingsByAdapter) do
      if type(bucket) == "table" then
        for _, s in pairs(bucket) do
          Ingest(s)
        end
      end
    end
  end

  local out = {}
  for _, v in pairs(merged) do
    v._hadPrice = nil
    table.sort(v.sources)
    out[#out + 1] = v
  end
  return out
end

-- Zero-VIP total-order comparator.
-- Ignores any unknown or third-party status fields completely.
function FairSort.Sort(list, ctx)
  local out = {}
  if type(list) ~= "table" then
    return out
  end
  for i = 1, #list do
    out[i] = list[i]
  end

  ctx = type(ctx) == "table" and ctx or {}
  local favs = type(ctx.favs) == "table" and ctx.favs or {}
  local letDown = type(ctx.letDown) == "table" and ctx.letDown or {}
  local hour = ctx.hour
  if hour == nil then
    hour = OS.CurrentHour()
  end
  local nowEpoch = ctx.epoch
  if nowEpoch == nil then
    nowEpoch = OS.Epoch()
  end
  local ctxDest = OS.Str(ctx.dest, "")

  table.sort(out, function(a, b)
    local ka = OS.Key(a.key or a.name)
    local kb = OS.Key(b.key or b.name)

    -- 1. Local let-down penalty (active only, sorts last).
    local lda = IsLetDownActive(letDown[ka], nowEpoch)
    local ldb = IsLetDownActive(letDown[kb], nowEpoch)
    if lda ~= ldb then
      return not lda
    end

    -- 2. Local favorites (user-chosen only, sorts first).
    local fa = favs[ka] and true or false
    local fb = favs[kb] and true or false
    if fa ~= fb then
      return fa
    end

    -- 3. Availability state (open free > open queued > open full > busy > paused).
    local ra = FairSort.StateRank(a.state, a.queue, a.seats)
    local rb = FairSort.StateRank(b.state, b.queue, b.seats)
    if ra ~= rb then
      return ra < rb
    end

    -- 4. Price ascending (listed > 0 ahead of unpriced == 0).
    local pa = math.max(0, math.floor(OS.Num(a.price, 0)))
    local pb = math.max(0, math.floor(OS.Num(b.price, 0)))
    local aPriced = pa > 0
    local bPriced = pb > 0
    if aPriced ~= bPriced then
      return aPriced
    end
    if pa ~= pb then
      return pa < pb
    end

    -- 5. Queue length ascending.
    local qa = math.max(0, math.floor(OS.Num(a.queue, 0)))
    local qb = math.max(0, math.floor(OS.Num(b.queue, 0)))
    if qa ~= qb then
      return qa < qb
    end

    -- 6. Structured ([OS]/[W]) ahead of passive readOnly ([Chat]).
    local roA = a.readOnly and true or false
    local roB = b.readOnly and true or false
    if roA ~= roB then
      return not roA
    end

    -- 7. Hourly deterministic TieHash.
    local destA = ctxDest ~= "" and ctxDest or OS.Str(a.dest, "")
    local destB = ctxDest ~= "" and ctxDest or OS.Str(b.dest, "")
    local ha = FairSort.TieHash(ka, destA, hour)
    local hb = FairSort.TieHash(kb, destB, hour)
    if ha ~= hb then
      return ha < hb
    end

    -- 8. Canonical driver key.
    return ka < kb
  end)

  return out
end
