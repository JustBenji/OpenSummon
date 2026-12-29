-- OpenSummon: Core/FairSort.lua
-- Provably fair, Zero-VIP sorting and cross-network deduplication.
-- Sort order:
--   1. Local let-down penalty (non-penalized first)
--   2. Local favorites (user-chosen only)
--   3. State: open(free) > open(queued) > busy > paused
--   4. Price ascending (listed > 0 before unpriced == 0)
--   5. Lower queue length
--   6. Deterministic hourly TieHash(driverKey, dest, hour)
--   7. Canonical driver key ascending

local _, OS = ...
local FairSort = {}
OS.FairSort = FairSort

local MOD = 2147483647

-- Deterministic pure-Lua 5.1 rolling hash (zero bitwise ops).
function FairSort.TieHash(driverKey, dest, hour)
  local input = OS.Str(driverKey, ""):lower()
    .. "|" .. OS.Str(dest, ""):lower()
    .. "|" .. tostring(math.floor(OS.Num(hour, 0)))
  local h = 5381
  for i = 1, #input do
    local b = string.byte(input, i)
    h = (h * 33 + b) % MOD
  end
  return h
end

function FairSort.StateRank(state, queue)
  local s = OS.Str(state, ""):lower()
  local q = math.floor(OS.Num(queue, 0))
  if s == "open" then
    if q <= 0 then
      return 1
    end
    return 2
  elseif s == "busy" then
    return 3
  elseif s == "paused" then
    return 4
  end
  return 5
end

local function CopyTable(src)
  local dst = {}
  for k, v in pairs(src) do
    dst[k] = v
  end
  return dst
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
    local entry = merged[key]
    if not entry then
      local copy = CopyTable(s)
      copy.key = key
      copy.name = OS.CleanName(s.name or key)
      copy.price = math.max(0, math.floor(OS.Num(s.price, 0)))
      copy.queue = math.max(0, math.floor(OS.Num(s.queue, 0)))
      copy.seats = math.max(0, math.floor(OS.Num(s.seats, 0)))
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
      local prevSources = entry.sources
      if ShouldReplace(entry, s) then
        local replacement = CopyTable(s)
        replacement.key = key
        replacement.name = OS.CleanName(s.name or key)
        replacement.price = math.max(0, math.floor(OS.Num(s.price, 0)))
        if replacement.price == 0 and prevPrice > 0 then
          replacement.price = prevPrice
        end
        replacement.queue = math.max(0, math.floor(OS.Num(s.queue, 0)))
        replacement.seats = math.max(0, math.floor(OS.Num(s.seats, 0)))
        replacement.sources = prevSources
        merged[key] = replacement
      elseif entry.price == 0 and OS.Num(s.price, 0) > 0 then
        entry.price = math.floor(OS.Num(s.price, 0))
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
  local ctxDest = OS.Str(ctx.dest, "")

  table.sort(out, function(a, b)
    local ka = OS.Key(a.key or a.name)
    local kb = OS.Key(b.key or b.name)

    -- 1. Local let-down penalty (sorts last).
    local lda = letDown[ka] and true or false
    local ldb = letDown[kb] and true or false
    if lda ~= ldb then
      return not lda
    end

    -- 2. Local favorites (user-chosen only, sorts first).
    local fa = favs[ka] and true or false
    local fb = favs[kb] and true or false
    if fa ~= fb then
      return fa
    end

    -- 3. Availability state.
    local ra = FairSort.StateRank(a.state, a.queue)
    local rb = FairSort.StateRank(b.state, b.queue)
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

    -- 6. Hourly deterministic TieHash.
    local destA = ctxDest ~= "" and ctxDest or OS.Str(a.dest, "")
    local destB = ctxDest ~= "" and ctxDest or OS.Str(b.dest, "")
    local ha = FairSort.TieHash(ka, destA, hour)
    local hb = FairSort.TieHash(kb, destB, hour)
    if ha ~= hb then
      return ha < hb
    end

    -- 7. Canonical driver key.
    return ka < kb
  end)

  return out
end
