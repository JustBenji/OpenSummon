-- OpenSummon: Core/FairSort.lua
local _, OS = ...
local FairSort = {}
OS.FairSort = FairSort

local floor, max, min, sort, byte = math.floor, math.max, math.min, table.sort, string.byte
local MOD, LETDOWN_TTL, EMPTY = 2147483647, 86400, {}

function FairSort.TieHash(driverKey, dest, hour)
  local input = tostring(floor(OS.Num(hour, 0))) .. "|" .. OS.Str(driverKey, ""):lower() .. "|" .. OS.Str(dest, ""):lower()
  local h = 5381
  for i = 1, #input do h = (h * 33 + byte(input, i)) % MOD end
  for _ = 1, 2 do
    local lo, hi = h % 65536, floor(h / 65536)
    h = (lo * 48271 + hi * 65537 + lo * hi) % MOD
  end
  return h
end

function FairSort.StateRank(state, queue, seats)
  local s = OS.Str(state, ""):lower()
  if s == "open" then
    local sn = OS.OptNum(seats)
    if sn ~= nil and floor(sn) <= 0 then return 3 end
    return floor(OS.Num(queue, 0)) <= 0 and 1 or 2
  elseif s == "busy" then return 4
  elseif s == "paused" then return 5
  end
  return 6
end

local function NormSeats(v)
  local n = OS.OptNum(v)
  return n ~= nil and max(0, floor(n)) or nil
end

local function CopyTable(src)
  local dst = {}
  for k, v in pairs(src) do dst[k] = v end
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
  if type(dst) ~= "table" or type(src) ~= "table" then return end
  if dst.seats == nil and src.seats ~= nil then dst.seats = NormSeats(src.seats) end
  local needNote = (dst.note == nil or OS.IsSecret(dst.note) or dst.note == "")
    and src.note ~= nil and not OS.IsSecret(src.note) and type(src.note) == "string" and src.note ~= ""
  local needQr = not dst.quickRide and src.quickRide == true and OS.Num(src.driverLevel, 0) >= 20
    and dst.adapterId ~= "native" and OS.Num(dst.queue, 0) == 0
    and (dst.seats == nil or OS.Num(dst.seats, 0) > 0) and OS.Str(dst.state, "open"):lower() == "open"
  local needMap = OS.Num(dst.mapID, 0) <= 0 and OS.Num(src.mapID, 0) > 0
  if not (needNote or needQr or needMap) or NormDestKey(dst) ~= NormDestKey(src) then return end
  if needNote then dst.note = src.note end
  if needQr then
    dst.quickRide = true
    dst.driverLevel = floor(OS.Num(src.driverLevel, 0))
  end
  if needMap then
    dst.mapID = floor(OS.Num(src.mapID, 0))
    dst.x, dst.y = OS.Num(src.x, 0), OS.Num(src.y, 0)
  end
end

local function ShouldReplace(existing, candidate)
  local er, cr = existing.readOnly and true or false, candidate.readOnly and true or false
  if er ~= cr then return er end
  local ets, cts = OS.Num(existing.ts, 0), OS.Num(candidate.ts, 0)
  if cts ~= ets then return cts > ets end
  return candidate.adapterId == "native" and existing.adapterId ~= "native"
end

local function IsLetDownActive(val, nowEpoch)
  if val == true then return true end
  return type(val) == "number" and (nowEpoch - val) <= LETDOWN_TTL
end
FairSort.IsLetDownActive = IsLetDownActive

function FairSort.QuickRidePrice(paidCount, paidPrices)
  local n = floor(OS.Num(paidCount, 0))
  if n <= 0 then return nil end
  local supplyPrice = (n <= 2 and 20000) or (n <= 5 and 15000) or (n <= 9 and 10000)
    or max(1000, 5000 - floor((n - 10) / 2) * 1000)
  if type(paidPrices) == "table" and #paidPrices > 0 then
    local p = {}
    for i = 1, #paidPrices do
      local v = floor(OS.Num(paidPrices[i], 0))
      if v > 0 then p[#p + 1] = v end
    end
    local m = #p
    if m > 0 then
      sort(p)
      local med = (m % 2 == 1) and p[(m + 1) / 2] or floor((p[m / 2] + p[m / 2 + 1]) / 2)
      return min(supplyPrice, max(1000, min(20000, floor(med / 1000) * 1000)))
    end
  end
  return supplyPrice
end

local function CompareLocations(a, b)
  local pa, pb = a.allPenalized and true or false, b.allPenalized and true or false
  if pa ~= pb then return not pa end
  if a.availTier ~= b.availTier then return a.availTier < b.availTier end
  local ap, bp = max(0, floor(OS.Num(a.displayPrice, 0))), max(0, floor(OS.Num(b.displayPrice, 0)))
  if (a.availTier or 2) > 1 and (ap > 0) ~= (bp > 0) then return ap > 0 end
  if ap ~= bp then return ap < bp end
  local af, bf = OS.Num(a.freeCount, 0), OS.Num(b.freeCount, 0)
  if af ~= bf then return af > bf end
  local ao, bo = OS.Num(a.openBookableCount, 0), OS.Num(b.openBookableCount, 0)
  if ao ~= bo then return ao > bo end
  local aq, bq = OS.Num(a.minQueue, 0), OS.Num(b.minQueue, 0)
  if aq ~= bq then return aq < bq end
  return OS.Str(a.key, "") < OS.Str(b.key, "")
end

function FairSort.SortLocations(list)
  local out = {}
  if type(list) ~= "table" then return out end
  for i = 1, #list do out[i] = list[i] end
  sort(out, CompareLocations)
  return out
end

local function MakeEntry(s, key, hadPrice, sources)
  local c = CopyTable(s)
  c.key = key
  c.name = OS.CleanName(s.name or key)
  c.price = max(0, floor(OS.Num(s.price, 0)))
  c._hadPrice = hadPrice
  c.queue = max(0, floor(OS.Num(s.queue, 0)))
  c.seats = NormSeats(s.seats)
  c.sources = sources
  return c
end

local function Ingest(merged, s)
  if type(s) ~= "table" then return end
  local key = OS.Key(s.key or s.name)
  if key == "" or OS.Str(s.state, "open"):lower() == "offline" then return end
  local hadPrice = s.price ~= nil and not OS.IsSecret(s.price)
  local entry = merged[key]
  if not entry then
    merged[key] = MakeEntry(s, key, hadPrice, s.adapterId and { s.adapterId } or {})
    return
  end
  local src = s.adapterId
  if src then
    local hasSrc = false
    for i = 1, #entry.sources do
      if entry.sources[i] == src then hasSrc = true; break end
    end
    if not hasSrc then entry.sources[#entry.sources + 1] = src end
  end
  if ShouldReplace(entry, s) then
    local r = MakeEntry(s, key, hadPrice, entry.sources)
    if not hadPrice and entry._hadPrice and entry.price > 0 then
      r.price, r._hadPrice = entry.price, true
    end
    PreserveSparse(r, entry)
    merged[key] = r
  else
    if not entry._hadPrice and hadPrice and OS.Num(s.price, 0) > 0 then
      entry.price, entry._hadPrice = floor(OS.Num(s.price, 0)), true
    end
    PreserveSparse(entry, s)
  end
end

function FairSort.Merge(sightingsByAdapter)
  if type(sightingsByAdapter) ~= "table" then return {} end
  local merged = {}
  for _, bucket in pairs(sightingsByAdapter) do
    if type(bucket) == "table" then
      for _, s in pairs(bucket) do Ingest(merged, s) end
    end
  end
  local out = {}
  for _, v in pairs(merged) do
    v._hadPrice = nil
    if #v.sources > 1 then sort(v.sources) end
    out[#out + 1] = v
  end
  return out
end

local function CompareKeyed(a, b)
  if a.ld ~= b.ld then return not a.ld end
  if a.fav ~= b.fav then return a.fav end
  if a.rank ~= b.rank then return a.rank < b.rank end
  if a.priced ~= b.priced then return a.priced end
  if a.price ~= b.price then return a.price < b.price end
  if a.queue ~= b.queue then return a.queue < b.queue end
  if a.ro ~= b.ro then return not a.ro end
  if a.hash ~= b.hash then return a.hash < b.hash end
  return a.k < b.k
end

function FairSort.Sort(list, ctx)
  local out = {}
  if type(list) ~= "table" then return out end
  local n = #list
  if n <= 1 then
    if n == 1 then out[1] = list[1] end
    return out
  end
  ctx = type(ctx) == "table" and ctx or EMPTY
  local favs = type(ctx.favs) == "table" and ctx.favs or EMPTY
  local letDown = type(ctx.letDown) == "table" and ctx.letDown or EMPTY
  local hour = ctx.hour
  if hour == nil then hour = OS.CurrentHour() end
  local nowEpoch = ctx.epoch
  if nowEpoch == nil then nowEpoch = OS.Epoch() end
  local ctxDest = OS.Str(ctx.dest, "")
  local keyed = {}
  for i = 1, n do
    local item = list[i]
    local k = OS.Key(item.key or item.name)
    local p = max(0, floor(OS.Num(item.price, 0)))
    local q = max(0, floor(OS.Num(item.queue, 0)))
    keyed[i] = {
      item = item, k = k,
      ld = IsLetDownActive(letDown[k], nowEpoch),
      fav = favs[k] and true or false,
      rank = FairSort.StateRank(item.state, q, item.seats),
      priced = p > 0, price = p, queue = q,
      ro = item.readOnly and true or false,
      hash = FairSort.TieHash(k, ctxDest ~= "" and ctxDest or OS.Str(item.dest, ""), hour),
    }
  end
  sort(keyed, CompareKeyed)
  for i = 1, n do out[i] = keyed[i].item end
  return out
end
