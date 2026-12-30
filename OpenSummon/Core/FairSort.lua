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
    local sn = OS.OptNum(seats)
    if sn ~= nil and math.floor(sn) <= 0 then
      return 3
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
  local n = OS.OptNum(v)
  if n == nil then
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

local function NormDestKey(s)
  local dk = OS.Str(s.destKey, ""):lower():match("^%s*(.-)%s*$") or ""
  if dk ~= "" then return dk end
  local d = OS.Str(s.dest, ""):lower():match("^%s*(.-)%s*$") or ""
  if d ~= "" and OS.Places and type(OS.Places.Normalize) == "function" then
    local _, k = OS.Places.Normalize(d)
    return k
  end
  return d
end

local function PreserveSparse(dst, src)
  if type(dst) ~= "table" or type(src) ~= "table" then
    return
  end
  if (dst.note == nil or OS.IsSecret(dst.note) or dst.note == "")
    and src.note ~= nil and not OS.IsSecret(src.note) and type(src.note) == "string" and src.note ~= "" then
    dst.note = src.note
  end
  if dst.seats == nil and src.seats ~= nil then
    dst.seats = NormSeats(src.seats)
  end
  local sameDest = (NormDestKey(dst) == NormDestKey(src))
  local dstState = OS.Str(dst.state, "open"):lower()
  if not dst.quickRide and src.quickRide == true and OS.Num(src.driverLevel, 0) >= 20
    and dst.adapterId ~= "native"
    and dstState == "open"
    and OS.Num(dst.queue, 0) == 0
    and (dst.seats == nil or OS.Num(dst.seats, 0) > 0)
    and sameDest then
    dst.quickRide = true
    dst.driverLevel = math.floor(OS.Num(src.driverLevel, 0))
  end
  if sameDest and OS.Num(dst.mapID, 0) <= 0 and OS.Num(src.mapID, 0) > 0 then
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

-- 4-tier Quick Ride pool pricing based on open lvl 20+ Warlock supply.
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
-- Input: table of { [adapterId] = { [driverKey] = sighting } }.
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

  for _, bucket in pairs(sightingsByAdapter) do
    if type(bucket) == "table" then
      for _, s in pairs(bucket) do
        Ingest(s)
      end
    end
  end

  local out = {}
  for _, v in pairs(merged) do
    v._hadPrice = nil
    if #v.sources > 1 then table.sort(v.sources) end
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
  local n = #list
  if n <= 1 then
    if n == 1 then out[1] = list[1] end
    return out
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

  local keyed = {}
  for i = 1, n do
    local item = list[i]
    local k = OS.Key(item.key or item.name)
    local p = math.max(0, math.floor(OS.Num(item.price, 0)))
    local q = math.max(0, math.floor(OS.Num(item.queue, 0)))
    local dest = ctxDest ~= "" and ctxDest or OS.Str(item.dest, "")
    keyed[i] = {
      item = item,
      k = k,
      ld = IsLetDownActive(letDown[k], nowEpoch),
      fav = favs[k] and true or false,
      rank = FairSort.StateRank(item.state, q, item.seats),
      priced = p > 0,
      price = p,
      queue = q,
      ro = item.readOnly and true or false,
      hash = FairSort.TieHash(k, dest, hour),
    }
  end

  table.sort(keyed, function(a, b)
    -- 1. Local let-down penalty (active only, sorts last).
    if a.ld ~= b.ld then return not a.ld end
    -- 2. Local favorites (user-chosen only, sorts first).
    if a.fav ~= b.fav then return a.fav end
    -- 3. Availability state (open free > open queued > open full > busy > paused).
    if a.rank ~= b.rank then return a.rank < b.rank end
    -- 4. Price ascending (listed > 0 ahead of unpriced == 0).
    if a.priced ~= b.priced then return a.priced end
    if a.price ~= b.price then return a.price < b.price end
    -- 5. Queue length ascending.
    if a.queue ~= b.queue then return a.queue < b.queue end
    -- 6. Structured ([OS]/[W]) ahead of passive readOnly ([Chat]).
    if a.ro ~= b.ro then return not a.ro end
    -- 7. Hourly deterministic TieHash.
    if a.hash ~= b.hash then return a.hash < b.hash end
    -- 8. Canonical driver key.
    return a.k < b.k
  end)

  for i = 1, n do
    out[i] = keyed[i].item
  end
  return out
end
