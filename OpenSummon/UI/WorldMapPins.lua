-- OpenSummon: UI/WorldMapPins.lua
-- Clean-room MIT World Map logo pins reusing Media\logo64.tga (Logo 3 medallion).
-- Clusters nearby drivers, shows price & count pills, and opens Ride tab on click.
local _, OS = ...
local WMP = { pins = {} }
OS.WorldMapPins = WMP

local GLOW_TEX = "Interface\\Cooldown\\star4"
local CLUSTER_DIST = 0.025
local PIN_BASE_SZ, ICON_BASE_SZ = 26, 26
local REFRESH_COALESCE = 0.2

local projCache, projCacheSize, scratchVec = {}, 0, nil
local worldCache, worldCacheSize, worldCacheOm, worldCacheFn = {}, 0, nil, nil
local lastBgRefreshAt = -1
local bgRefreshPending = false

local function OpenMapStitchedAPI()
  local api = _G.OpenMapAPI
  if type(api) ~= "table" or type(api.IsStitched) ~= "function" then return nil end
  local ok, on = pcall(api.IsStitched)
  if not ok or OS.IsSecret(on) or on ~= true then return nil end
  return api
end

local function GetPosVec(x, y)
  if type(CreateVector2D) == "function" then
    if not scratchVec then scratchVec = CreateVector2D(x, y)
    elseif type(scratchVec.SetXY) == "function" then scratchVec:SetXY(x, y)
    else scratchVec = CreateVector2D(x, y) end
    return scratchVec
  end
  if not scratchVec then scratchVec = { x = x, y = y, GetXY = function(s) return s.x, s.y end }
  else scratchVec.x, scratchVec.y = x, y end
  return scratchVec
end

local function CacheProj(shownMapID, mapID, pk, v)
  if projCacheSize >= 512 then projCache = {}; projCacheSize = 0 end
  local byShown = projCache[shownMapID]
  if not byShown then byShown = {}; projCache[shownMapID] = byShown end
  local bySrc = byShown[mapID]
  if not bySrc then bySrc = {}; byShown[mapID] = bySrc end
  bySrc[pk] = v
  projCacheSize = projCacheSize + 1
end

local function CachedWorldFromMap(om, mapID, x, y)
  if type(om.WorldFromMap) ~= "function" then return nil, nil end
  if worldCacheOm ~= om or worldCacheFn ~= om.WorldFromMap then
    worldCache, worldCacheSize, worldCacheOm, worldCacheFn = {}, 0, om, om.WorldFromMap
  end
  local qx, qy = math.floor(x * 1000 + 0.5), math.floor(y * 1000 + 0.5)
  local wKey = (mapID * 1001 + qx) * 1001 + qy
  local cached = worldCache[wKey]
  if cached ~= nil then
    if cached == false then return nil, nil end
    return cached[1], cached[2]
  end
  local okW, u, v = pcall(om.WorldFromMap, mapID, x, y)
  if okW and not OS.IsSecret(u) and not OS.IsSecret(v) and type(u) == "number" and type(v) == "number"
    and u == u and v == v and u ~= math.huge and u ~= -math.huge and v ~= math.huge and v ~= -math.huge then
    if worldCacheSize >= 512 then worldCache, worldCacheSize = {}, 0 end
    worldCache[wKey] = { u, v }
    worldCacheSize = worldCacheSize + 1
    return u, v
  end
  if worldCacheSize >= 512 then worldCache, worldCacheSize = {}, 0 end
  worldCache[wKey] = false
  worldCacheSize = worldCacheSize + 1
  return nil, nil
end

local function ProbeStitchedPoint(om, mapID, x, y)
  local u, v = CachedWorldFromMap(om, mapID, x, y)
  if u == nil then u, v = x, y end
  local okM, cx, cy = pcall(om.MapFromWorld, mapID, u, v)
  if okM and not OS.IsSecret(cx) and not OS.IsSecret(cy) and type(cx) == "number" and type(cy) == "number"
    and cx == cx and cy == cy and cx ~= math.huge and cx ~= -math.huge and cy ~= math.huge and cy ~= -math.huge then
    return math.floor(cx * 10000 + 0.5), math.floor(cy * 10000 + 0.5)
  end
  return nil, nil
end

local function ProbeStitchedViewport(om, mapID)
  if type(om.MapFromWorld) ~= "function" then return nil end
  local rx1, ry1 = ProbeStitchedPoint(om, mapID, 0.25, 0.25)
  if rx1 == nil then return nil end
  local rx2, ry2 = ProbeStitchedPoint(om, mapID, 0.75, 0.75)
  if rx2 == nil then return nil end
  return rx1, ry1, rx2, ry2
end

local function ProjectToMap(mapID, x, y, shownMapID, om)
  if mapID <= 0 or OS.IsSecret(x) or OS.IsSecret(y) or type(x) ~= "number" or type(y) ~= "number" then return nil, nil end
  if x ~= x or y ~= y or x < 0 or x > 1 or y < 0 or y > 1 or (x == 0 and y == 0) then return nil, nil end
  if om and type(om.WorldFromMap) == "function" and type(om.MapFromWorld) == "function" then
    local u, v = CachedWorldFromMap(om, mapID, x, y)
    if u ~= nil then
      local okM, cx, cy = pcall(om.MapFromWorld, shownMapID, u, v)
      if okM and not OS.IsSecret(cx) and not OS.IsSecret(cy) and type(cx) == "number" and type(cy) == "number" and cx == cx and cy == cy then
        return cx, cy
      end
    end
  end
  if mapID == shownMapID then return x, y end
  local pk = math.floor(x * 1000 + 0.5) * 1001 + math.floor(y * 1000 + 0.5)
  local byShown = projCache[shownMapID]
  local bySrc = byShown and byShown[mapID]
  local cached = bySrc and bySrc[pk]
  if cached ~= nil then
    if cached == false then return nil, nil end
    return cached[1], cached[2]
  end
  if type(C_Map) ~= "table" or type(C_Map.GetWorldPosFromMapPos) ~= "function" or type(C_Map.GetMapPosFromWorldPos) ~= "function" then
    return nil, nil
  end
  local ok1, contID, worldPos = pcall(C_Map.GetWorldPosFromMapPos, mapID, GetPosVec(x, y))
  if not ok1 or OS.IsSecret(contID) or OS.IsSecret(worldPos) or not contID or not worldPos then CacheProj(shownMapID, mapID, pk, false); return nil, nil end
  local ok2, _, outPos = pcall(C_Map.GetMapPosFromWorldPos, contID, worldPos, shownMapID)
  if not ok2 or OS.IsSecret(outPos) or type(outPos) ~= "table" or type(outPos.GetXY) ~= "function" then CacheProj(shownMapID, mapID, pk, false); return nil, nil end
  local okXY, ox, oy = pcall(outPos.GetXY, outPos)
  if not okXY or OS.IsSecret(ox) or OS.IsSecret(oy) or type(ox) ~= "number" or type(oy) ~= "number" or ox ~= ox or oy ~= oy or ox < 0 or ox > 1 or oy < 0 or oy > 1 then
    CacheProj(shownMapID, mapID, pk, false); return nil, nil
  end
  CacheProj(shownMapID, mapID, pk, { ox, oy })
  return ox, oy
end

-- Pure clustering function (headless-testable in fengari).
function WMP.ComputePins(shownMapID, omArg)
  local mid = math.floor(OS.Num(shownMapID, 0))
  if mid <= 0 or not OS.AdapterHost or not OS.AdapterHost.GetDrivers then return {} end
  OS.EnsureDB()
  if OS.db and OS.db.ui and OS.db.ui.showMapPins == false then return {} end

  local om = (omArg == nil) and OpenMapStitchedAPI() or (omArg or nil)
  local drivers = OS.AdapterHost.GetDrivers("", false, 0)
  local clusters = {}
  local cDistSq = CLUSTER_DIST * CLUSTER_DIST
  for i = 1, #drivers do
    local d = drivers[i]
    local px, py = ProjectToMap(math.floor(OS.Num(d.mapID, 0)), OS.Num(d.x, 0), OS.Num(d.y, 0), mid, om)
    if px and py then
      local matched = nil
      for j = 1, #clusters do
        local c = clusters[j]
        local dx, dy = c.x - px, c.y - py
        if (dx * dx + dy * dy) <= cDistSq then
          matched = c
          break
        end
      end
      if not matched then
        matched = {
          x = px, y = py, dest = OS.Str(d.dest, ""), minPrice = 0, _openMin = 0, _anyMin = 0,
          count = 0, qrCount = 0, hasQuickRide = false, hasOpen = false, drivers = {},
        }
        clusters[#clusters + 1] = matched
      end
      matched.count = matched.count + 1
      matched.drivers[#matched.drivers + 1] = d
      local seatsOk = (d.seats == nil or OS.Num(d.seats, 1) > 0)
      local dOpen = (d.state == "open" and seatsOk)
      if dOpen then matched.hasOpen = true end
      if d.quickRide == true and not d.readOnly and dOpen and OS.Num(d.queue, 0) == 0 then
        matched.qrCount = matched.qrCount + 1
        matched.hasQuickRide = true
      end
      local dp = math.floor(OS.Num(d.price, 0))
      if dp > 0 then
        if matched._anyMin == 0 or dp < matched._anyMin then matched._anyMin = dp end
        if dOpen and (matched._openMin == 0 or dp < matched._openMin) then matched._openMin = dp end
      end
      if matched.dest == "" and d.dest then matched.dest = OS.Str(d.dest, "") end
    end
  end
  for i = 1, #clusters do
    local c = clusters[i]
    c.minPrice = (c._openMin > 0) and c._openMin or c._anyMin
    c._openMin, c._anyMin = nil, nil
  end
  return clusters
end

local function GetCanvas()
  local map = _G.WorldMapFrame
  local sc = map and map.ScrollContainer
  local child = sc and sc.Child
  if type(child) == "table" and type(child.GetWidth) == "function" and type(child.CreateTexture) == "function" then
    return child
  end
  return nil
end

local function SetPriceBorder(pin, r, g, b, a)
  local bg = pin and pin.priceBg
  if not bg or not bg.SetBackdropBorderColor then return end
  if bg._osBdR == r and bg._osBdG == g and bg._osBdB == b and bg._osBdA == a then return end
  bg:SetBackdropBorderColor(r, g, b, a)
  bg._osBdR, bg._osBdG, bg._osBdB, bg._osBdA = r, g, b, a
end

local function ApplyPinHover(pin, t)
  local icSz = ICON_BASE_SZ * (1 + t * 0.18)
  local glSz = 42 + t * 20
  local pH = 15 + t * 2
  local baseW = pin._priceBaseW or 46
  pin.icon:SetSize(icSz, icSz)
  pin.glow:SetSize(glSz, glSz)
  pin.priceBg:SetSize(baseW + t * 4, pH)
  if pin.glow.SetVertexColor then
    local c = pin.cluster
    if c and c.hasQuickRide then pin.glow:SetVertexColor(0.984, 0.749, 0.141, 0.22 + t * 0.62)
    elseif c and c.hasOpen then pin.glow:SetVertexColor(0.76, 0.44, 1.0, 0.14 + t * 0.66)
    else pin.glow:SetVertexColor(0.58, 0.56, 0.72, 0.08 + t * 0.42) end
  end
  if pin.cluster and pin.cluster.hasQuickRide then SetPriceBorder(pin, 0.984, 0.749, 0.141, 1.0)
  elseif t > 0.05 then SetPriceBorder(pin, 0.88, 0.66, 1.0, 1.0)
  else SetPriceBorder(pin, 0.659, 0.333, 0.969, 0.95) end
  pin._hoverLevel = t
end

local function StepPinHover(self, elapsed)
  local dt = (type(elapsed) == "number" and elapsed > 0 and elapsed < 0.25) and elapsed or 0.016
  local step = dt / 0.12
  if self._hoverGoal > self._hoverT then self._hoverT = math.min(1, self._hoverT + step)
  elseif self._hoverGoal < self._hoverT then self._hoverT = math.max(0, self._hoverT - step) end
  ApplyPinHover(self, self._hoverT)
  if self._hoverT == self._hoverGoal then self:SetScript("OnUpdate", nil) end
end

local function PinOnClick(self)
  if self.cluster then WMP.ShowPopover(self) end
end

local function PinOnEnter(self)
  self._hoverGoal = 1
  if self.SetScript then self:SetScript("OnUpdate", StepPinHover) end
  local c = self.cluster
  if not c or not _G.GameTooltip then return end
  _G.GameTooltip:SetOwner(self, "ANCHOR_TOP")
  _G.GameTooltip:AddLine((c.dest ~= "" and c.dest or "Summon Spot") .. " (" .. c.count .. ")", 0.753, 0.518, 0.988)
  for i = 1, math.min(6, #c.drivers) do
    local d = c.drivers[i]
    local st = (d.seats ~= nil and not OS.IsSecret(d.seats)) and (" · " .. tostring(d.seats) .. " seats") or ""
    local src = d.readOnly and " [Chat]" or ""
    local dst = OS.Str(d.dest, "") ~= "" and (" · " .. OS.Str(d.dest, "")) or ""
    _G.GameTooltip:AddLine(OS.Str(d.name, "?") .. dst .. " · " .. OS.FormatMoney(d.price) .. " · " .. OS.Str(d.state, "?") .. st .. src, 0.90, 0.92, 0.98)
  end
  if #c.drivers > 6 then _G.GameTooltip:AddLine("+" .. (#c.drivers - 6) .. " more", 0.65, 0.70, 0.80) end
  _G.GameTooltip:AddLine("Click to request summon or browse", 0.659, 0.333, 0.969)
  _G.GameTooltip:Show()
end

local function PinOnLeave(self)
  self._hoverGoal = 0
  if self.SetScript then self:SetScript("OnUpdate", StepPinHover) end
  if _G.GameTooltip then _G.GameTooltip:Hide() end
end

local function PinOnHide(self)
  if self._hoverGoal ~= 0 or self._hoverT ~= 0 or self._hoverLevel ~= 0 then
    self._hoverGoal, self._hoverT = 0, 0
    if self.SetScript then self:SetScript("OnUpdate", nil) end
    ApplyPinHover(self, 0)
  end
end

local function EnsurePin(idx, canvas)
  local pin = WMP.pins[idx]
  if pin then return pin end
  if type(CreateFrame) ~= "function" then return nil end
  pin = CreateFrame("Button", "OpenSummonMapPin" .. idx, canvas)
  pin:SetSize(PIN_BASE_SZ, PIN_BASE_SZ)
  pin:SetFrameStrata("HIGH")
  if canvas.GetFrameLevel and pin.SetFrameLevel then pin:SetFrameLevel((canvas:GetFrameLevel() or 1) + 300) end
  pin:RegisterForClicks("LeftButtonUp")

  -- Outer ADD-blend glow halo (stays visible softly at idle, blooms on hover)
  local glow = pin:CreateTexture(nil, "BACKGROUND", nil, -1)
  glow:SetTexture(GLOW_TEX)
  if glow.SetBlendMode then glow:SetBlendMode("ADD") end
  if glow.SetVertexColor then glow:SetVertexColor(0.680, 0.360, 1.000, 0.14) end
  glow:SetSize(42, 42)
  glow:SetPoint("CENTER", pin, "CENTER", 0, 0)
  pin.glow = glow

  local icon = pin:CreateTexture(nil, "ARTWORK")
  icon:SetTexture((OS.UITheme and OS.UITheme.ASSETS and OS.UITheme.ASSETS.logo64) or "Interface\\AddOns\\OpenSummon\\Media\\logo64.tga")
  icon:SetSize(ICON_BASE_SZ, ICON_BASE_SZ)
  icon:SetPoint("CENTER", pin, "CENTER", 0, 0)
  pin.icon = icon

  -- Layered obsidian arcane price pill (shadow + body + top specular rim + gold text)
  local pShadow = pin:CreateTexture(nil, "BACKGROUND", nil, -2)
  if OS.UITheme and OS.UITheme.SetSolid then
    OS.UITheme.SetSolid(pShadow, { 0.02, 0.02, 0.05, 0.80 })
  end
  local priceBg = CreateFrame("Frame", nil, pin, "BackdropTemplate")
  priceBg:SetSize(46, 15)
  priceBg:SetPoint("TOP", pin, "BOTTOM", 0, -1)
  if OS.UITheme and OS.UITheme.PaintBackdrop then
    OS.UITheme.PaintBackdrop(priceBg, { 0.067, 0.078, 0.125, 0.96 }, { 0.659, 0.333, 0.969, 0.95 })
  end
  local pSpec = priceBg:CreateTexture(nil, "OVERLAY", nil, 1)
  if OS.UITheme and OS.UITheme.SetSolid then
    OS.UITheme.SetSolid(pSpec, { 0.85, 0.72, 1.0, 0.30 })
  end
  pSpec:SetPoint("TOPLEFT", priceBg, "TOPLEFT", 1, -1)
  pSpec:SetPoint("TOPRIGHT", priceBg, "TOPRIGHT", -1, -1)
  pSpec:SetHeight(1)
  pShadow:SetPoint("TOPLEFT", priceBg, "TOPLEFT", 1, -1)
  pShadow:SetPoint("BOTTOMRIGHT", priceBg, "BOTTOMRIGHT", 1, -2)
  local pText = priceBg:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  pText:SetPoint("CENTER", 0, 0)
  pin.priceBg, pin.priceText, pin.priceShadow, pin.priceSpec = priceBg, pText, pShadow, pSpec

  -- Smooth hover micro-animation: glow + slight grow centered around pin anchor (never shifts pin coords!)
  pin._hoverGoal, pin._hoverT, pin._hoverLevel = 0, 0, 0
  pin:SetScript("OnClick", PinOnClick)
  pin:SetScript("OnEnter", PinOnEnter)
  pin:SetScript("OnLeave", PinOnLeave)
  pin:SetScript("OnHide", PinOnHide)

  WMP.pins[idx] = pin
  return pin
end

local function FindClusterQrLoc(cluster, locs)
  if not cluster or not cluster.hasQuickRide or type(locs) ~= "table" then return nil end
  local _, primaryKey = OS.Places.Normalize(OS.Str(cluster.dest, ""))
  if primaryKey ~= "" then
    for i = 1, #locs do
      local loc = locs[i]
      if loc.key == primaryKey and loc.qrAvailable then return loc end
    end
  end
  local drvs = cluster.drivers or {}
  for j = 1, #drvs do
    local d = drvs[j]
    local seatsOk = (d.seats == nil or OS.Num(d.seats, 1) > 0)
    if d.quickRide == true and not d.readOnly and d.state == "open" and seatsOk and OS.Num(d.queue, 0) == 0 then
      local dk = (d.destKey and d.destKey ~= "") and d.destKey or select(2, OS.Places.Normalize(OS.Str(d.dest, "")))
      if dk ~= "" and dk ~= primaryKey then
        for i = 1, #locs do
          local loc = locs[i]
          if loc.key == dk and loc.qrAvailable then return loc end
        end
      end
    end
  end
  return nil
end

local function ResolvePinOffer(cluster, qrLocs)
  local rawDest = OS.Str(cluster.dest, "")
  local normName, destKey = OS.Places.Normalize(rawDest)
  if cluster.hasQuickRide and OS.Rider and type(OS.Rider.GetQuickBookLocations) == "function" then
    local locs = qrLocs or OS.Rider.GetQuickBookLocations({ maxPrice = 0 })
    local loc = FindClusterQrLoc(cluster, locs)
    if loc then
      return {
        isQuick = true, dest = loc.name, destKey = loc.key, price = loc.qrPrice,
        qrCount = loc.qrCount, count = cluster.count,
        driver = (loc.qrDrivers and loc.qrDrivers[1]) or cluster.drivers[1],
        canBook = true, isChat = false,
      }
    end
  end
  local top, busy = nil, nil
  for i = 1, #(cluster.drivers or {}) do
    local d = cluster.drivers[i]
    local seatsOk = (d.seats == nil or OS.Num(d.seats, 1) > 0)
    if d.state == "open" and not d.readOnly and seatsOk then top = d; break end
    if not busy and (d.state == "busy" or (d.state == "open" and not seatsOk)) and not d.readOnly then busy = d end
  end
  top = top or busy or (cluster.drivers and cluster.drivers[1]) or nil
  local canBook = (top ~= nil and not top.readOnly and (top.state == "open" or top.state == "busy"))
  return {
    isQuick = false,
    dest = (rawDest ~= "" and rawDest) or (normName ~= "" and normName) or (top and OS.Str(top.dest, "")) or "Summon",
    destKey = destKey,
    price = (top and OS.Num(top.price, 0)) or cluster.minPrice or 0,
    driver = top, count = cluster.count or 1,
    canBook = canBook, isChat = (top ~= nil and top.readOnly == true),
  }
end

local function EnsurePopover()
  local pop = WMP.popover
  if pop then return pop end
  if type(CreateFrame) ~= "function" then return nil end
  local T = OS.UITheme
  local host = _G.WorldMapFrame or UIParent
  pop = CreateFrame("Frame", "OpenSummonMapPopover", host)
  pop:SetSize(308, 192)
  pop:SetFrameStrata("DIALOG")
  pop:SetFrameLevel(9100)
  pop:EnableMouse(true)
  if pop.SetClampedToScreen then pop:SetClampedToScreen(true) end
  if T and T.ApplyWindowChrome then T.ApplyWindowChrome(pop, { compact = true, noSurface = true }) end

  local cb = CreateFrame("Button", nil, pop, "BackdropTemplate")
  cb:SetSize(20, 20)
  cb:SetPoint("TOPRIGHT", pop, "TOPRIGHT", -30, -16)
  if T and T.ApplyButtonStyle then T.ApplyButtonStyle(cb, "danger") end
  cb.text = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  cb.text:SetPoint("CENTER", 0, 0)
  cb.text:SetText("X")
  cb:SetScript("OnClick", function() WMP.HidePopover() end)
  pop.closeBtn = cb

  pop.priceTxt = pop:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  pop.priceTxt:SetPoint("TOPRIGHT", pop, "TOPRIGHT", -56, -18)

  pop.titleTxt = pop:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  pop.titleTxt:SetPoint("TOPLEFT", pop, "TOPLEFT", 28, -16)
  pop.titleTxt:SetPoint("RIGHT", pop.priceTxt, "LEFT", -6, 0)
  if pop.titleTxt.SetJustifyH then pop.titleTxt:SetJustifyH("LEFT") end
  if pop.titleTxt.SetWordWrap then pop.titleTxt:SetWordWrap(false) end

  pop.badgeTxt = pop:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  pop.badgeTxt:SetPoint("TOPLEFT", pop, "TOPLEFT", 28, -36)
  pop.badgeTxt:SetPoint("RIGHT", pop.priceTxt, "LEFT", -6, 0)
  if pop.badgeTxt.SetJustifyH then pop.badgeTxt:SetJustifyH("LEFT") end
  if pop.badgeTxt.SetWordWrap then pop.badgeTxt:SetWordWrap(false) end

  local div = pop:CreateTexture(nil, "BORDER", nil, 1)
  if T and T.SetSolid then T.SetSolid(div, T.PALETTE.divider) end
  div:SetPoint("TOPLEFT", pop, "TOPLEFT", 22, -56)
  div:SetPoint("TOPRIGHT", pop, "TOPRIGHT", -22, -56)
  div:SetHeight(1)
  pop.divider = div

  local rb = CreateFrame("Button", "OpenSummonMapReqBtn", pop, "BackdropTemplate")
  rb:SetSize(264, 52)
  rb:SetPoint("TOP", pop, "TOP", 0, -68)
  rb.text = rb:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  rb.text:SetPoint("CENTER", 0, 6)
  rb.text:SetText("Request Summon")
  if T and T.ApplySummonButton then T.ApplySummonButton(rb) end
  rb:SetScript("OnClick", function()
    local o = pop.offer
    if not o then WMP.HidePopover(); return end
    if o.isQuick then
      OS.Rider.QuickRideLocation(o.destKey, o.price)
      WMP.HidePopover()
    elseif o.canBook and o.driver then
      OS.Rider.BookDriver(o.driver)
      WMP.HidePopover()
    elseif o.isChat and o.driver then
      local ch = OS.AdapterHost and OS.AdapterHost.Get("chat")
      if ch and ch.OpenWhisper then ch.OpenWhisper(o.driver.name, o.driver.dest) end
      WMP.HidePopover()
    else
      WMP.HidePopover()
      if OS.MainWindow and OS.MainWindow.OpenDriversFiltered then
        OS.MainWindow.OpenDriversFiltered(o.dest, o.driver and o.driver.key or nil)
      end
    end
  end)
  pop.reqBtn = rb

  local bb = CreateFrame("Button", nil, pop, "BackdropTemplate")
  bb:SetSize(248, 24)
  bb:SetPoint("BOTTOM", pop, "BOTTOM", 0, 22)
  if T and T.ApplyButtonStyle then T.ApplyButtonStyle(bb, "default") end
  bb.text = bb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  bb.text:SetPoint("CENTER", 0, 0)
  bb:SetScript("OnClick", function()
    local o = pop.offer
    WMP.HidePopover()
    if o and OS.MainWindow and OS.MainWindow.OpenDriversFiltered then
      OS.MainWindow.OpenDriversFiltered(o.dest, o.driver and o.driver.key or nil)
    end
  end)
  pop.browseBtn = bb

  pop:Hide()
  WMP.popover = pop
  return pop
end

function WMP.HidePopover()
  if WMP.popover then
    if OS.UITheme and OS.UITheme.SetButtonAttention then OS.UITheme.SetButtonAttention(WMP.popover.reqBtn, false) end
    WMP.popover:Hide()
  end
  WMP._activePin = nil
end

local function PopulatePopover(pop, pin, offer)
  local T = OS.UITheme
  local o = offer or ResolvePinOffer(pin.cluster)
  pop.offer = o
  WMP._activePin = pin

  local pStr = OS.FormatMoney(o.price)
  local accent = o.isQuick and "gold" or "purple"
  if T and T.SetWindowChromeAccent then T.SetWindowChromeAccent(pop, accent) end
  if T and T.SetSummonButtonAccent then T.SetSummonButtonAccent(pop.reqBtn, accent) end
  if T and T.SetSolid and pop.divider then
    T.SetSolid(pop.divider, o.isQuick and { 0.984, 0.749, 0.141, 0.30 } or T.PALETTE.divider)
  end
  pop.titleTxt:SetText("|cfff8fafc" .. OS.TruncUtf8(o.dest, 20) .. "|r")
  pop.priceTxt:SetText((o.isQuick and "|cfffbbf24" or "|cfffef08a") .. pStr .. "|r")
  if o.isQuick then
    pop.badgeTxt:SetText("|cfffbbf24QUICK RIDE · " .. tostring(o.qrCount) .. " open|r")
  elseif o.driver then
    local dName = OS.TruncUtf8(OS.Str(o.driver.name, "Driver"), 18)
    local st = (o.driver.seats ~= nil and not OS.IsSecret(o.driver.seats)) and (" · " .. tostring(o.driver.seats) .. " seats") or ""
    pop.badgeTxt:SetText("|cff94a3b8" .. dName .. st .. "|r")
  end

  pop.reqBtn.text:SetText("Request Summon")
  if pop.reqBtn.sub then
    if o.isQuick then pop.reqBtn.sub:SetText("Quick Ride · " .. pStr)
    elseif o.canBook and o.driver then pop.reqBtn.sub:SetText(pStr .. " · " .. OS.TruncUtf8(OS.Str(o.driver.name, ""), 18))
    elseif o.isChat then pop.reqBtn.sub:SetText("Whisper [Chat] driver")
    else pop.reqBtn.sub:SetText("Driver paused · browse below") end
  end
  if T and T.SetSummonButtonDim then T.SetSummonButtonDim(pop.reqBtn, not (o.isQuick or o.canBook or o.isChat)) end
  if T and T.SetButtonAttention then T.SetButtonAttention(pop.reqBtn, o.isQuick or o.canBook, o.isQuick and "gold" or "purple") end
  pop.browseBtn.text:SetText(o.count > 1 and ("Browse drivers (" .. o.count .. ")") or "Browse list")

  pop:ClearAllPoints()
  if (pin.cluster.x or 0) > 0.65 then pop:SetPoint("TOPRIGHT", pin, "TOPLEFT", -10, 16)
  else pop:SetPoint("TOPLEFT", pin, "TOPRIGHT", 10, 16) end
  if not pop:IsShown() then pop:Show() end
end

function WMP.ShowPopover(pin)
  if not pin or not pin.cluster then return end
  if WMP._activePin == pin and WMP.popover and WMP.popover:IsShown() then
    WMP.HidePopover(); return
  end
  local pop = EnsurePopover()
  if not pop then return end
  if _G.GameTooltip then _G.GameTooltip:Hide() end
  if _G.WorldMapFrame and type(pop.GetParent) == "function" and type(pop.SetParent) == "function" and pop:GetParent() ~= _G.WorldMapFrame then
    pcall(pop.SetParent, pop, _G.WorldMapFrame)
  end
  PopulatePopover(pop, pin)
end

function WMP.HideAll()
  WMP._lastRefreshSig = nil
  WMP.HidePopover()
  for i = 1, #WMP.pins do
    local p = WMP.pins[i]
    p.cluster = nil
    PinOnHide(p)
    p:Hide()
  end
end

local function IsWorldMapShown()
  local map = _G.WorldMapFrame
  if not map or type(map.IsShown) ~= "function" then return false end
  local ok, shown = pcall(map.IsShown, map)
  return ok and not OS.IsSecret(shown) and shown and true or false
end

function WMP.Refresh()
  local map = _G.WorldMapFrame
  if not map or type(map.IsShown) ~= "function" then return end
  if not IsWorldMapShown() then WMP.HideAll(); return end
  local canvas = GetCanvas()
  if not canvas then WMP.HideAll(); return end
  local okM, mapID = pcall(map.GetMapID, map)
  if not okM or OS.IsSecret(mapID) or type(mapID) ~= "number" or mapID <= 0 then WMP.HideAll(); return end
  local okW, cw = pcall(canvas.GetWidth, canvas)
  local okH, ch = pcall(canvas.GetHeight, canvas)
  local w, h = (okW and not OS.IsSecret(cw)) and OS.Num(cw, 0) or 0, (okH and not OS.IsSecret(ch)) and OS.Num(ch, 0) or 0
  if w <= 0 or h <= 0 then WMP.HideAll(); return end
  local pinScale = 1
  if type(canvas.GetScale) == "function" then
    local okSc, sc = pcall(canvas.GetScale, canvas)
    if okSc and not OS.IsSecret(sc) and type(sc) == "number" and sc > 0 then pinScale = 1 / sc end
  end
  local om = OpenMapStitchedAPI()
  local level = ((canvas.GetFrameLevel and canvas:GetFrameLevel()) or 1) + 300
  if om and type(om.ArtTopLevel) == "function" then
    local okTop, top = pcall(om.ArtTopLevel)
    if okTop and not OS.IsSecret(top) and type(top) == "number" and (top + 10) > level then level = math.min(9000, math.floor(top + 10)) end
  end
  local showPins = not (OS.db and OS.db.ui and OS.db.ui.showMapPins == false)
  local dVer = (OS.AdapterHost and type(OS.AdapterHost.GetDriversVersion) == "function") and OS.AdapterHost.GetDriversVersion() or nil
  local canSig, omSig = (dVer ~= nil), "0"
  if om and canSig then
    local rx1, ry1, rx2, ry2 = ProbeStitchedViewport(om, mapID)
    if rx1 ~= nil then omSig = "1:" .. rx1 .. "," .. ry1 .. "," .. rx2 .. "," .. ry2
    else canSig = false end
  end
  local sig = canSig and (dVer .. ":" .. mapID .. ":" .. math.floor(w + 0.5) .. "x" .. math.floor(h + 0.5) .. ":" .. math.floor(pinScale * 1000 + 0.5) .. ":" .. level .. ":" .. (showPins and "1" or "0") .. ":" .. omSig) or nil
  if sig ~= nil and WMP._lastRefreshSig == sig then return end
  WMP._lastRefreshSig = sig

  local clusters = WMP.ComputePins(mapID, om or false)
  local qrLocs = nil
  if OS.Rider and type(OS.Rider.GetQuickBookLocations) == "function" then
    for i = 1, #clusters do
      if clusters[i].hasQuickRide then qrLocs = OS.Rider.GetQuickBookLocations({ maxPrice = 0 }); break end
    end
  end
  for i = 1, #clusters do
    local c = clusters[i]
    local pin = EnsurePin(i, canvas)
    if pin then
      pin.cluster = c
      if pin.SetFrameLevel and pin._lastLevel ~= level then pin._lastLevel = level; pin:SetFrameLevel(level) end
      if pin.SetScale and pin._lastScale ~= pinScale then pin._lastScale = pinScale; pin:SetScale(pinScale) end
      local px, py = (c.x * w) / pinScale, -(c.y * h) / pinScale
      if pin._lastCanvas ~= canvas or pin._lastPx ~= px or pin._lastPy ~= py then
        pin._lastCanvas, pin._lastPx, pin._lastPy = canvas, px, py
        pin:ClearAllPoints()
        pin:SetPoint("CENTER", canvas, "TOPLEFT", px, py)
      end
      if pin.icon and pin.icon.SetVertexColor and pin._lastOpen ~= c.hasOpen then
        pin._lastOpen = c.hasOpen
        if c.hasOpen then pin.icon:SetVertexColor(1, 1, 1, 1) else pin.icon:SetVertexColor(0.55, 0.55, 0.65, 1) end
      end
      local qrLoc = c.hasQuickRide and FindClusterQrLoc(c, qrLocs) or nil
      local dispPrice = (qrLoc and qrLoc.qrPrice) or c.minPrice
      local pLabel = (not qrLoc and c.count > 1) and ("~" .. OS.FormatMoney(dispPrice)) or OS.FormatMoney(dispPrice)
      local pTxt = (c.hasQuickRide and "|cfffbbf24" or (c.hasOpen and "|cfffef08a" or "|cff94a3b8")) .. pLabel .. "|r"
      if pin._lastPriceTxt ~= pTxt then pin._lastPriceTxt = pTxt; pin.priceText:SetText(pTxt) end
      local pw = math.max(36, math.min(68, #pLabel * 6 + 14))
      pin._priceBaseW = pw
      local ht = pin._hoverT or 0
      if ht > 0 then
        pin._lastPw, pin._lastGlowMode = nil, nil
        ApplyPinHover(pin, ht)
      else
        if pin._lastPw ~= pw then pin._lastPw = pw; pin.priceBg:SetWidth(pw) end
        if c.hasQuickRide then SetPriceBorder(pin, 0.984, 0.749, 0.141, 1.0)
        else SetPriceBorder(pin, 0.659, 0.333, 0.969, 0.95) end
        local gMode = c.hasQuickRide and 2 or (c.hasOpen and 1 or 0)
        if pin.glow and pin.glow.SetVertexColor and pin._lastGlowMode ~= gMode then
          pin._lastGlowMode = gMode
          if gMode == 2 then pin.glow:SetVertexColor(0.984, 0.749, 0.141, 0.22)
          elseif gMode == 1 then pin.glow:SetVertexColor(0.680, 0.360, 1.000, 0.14)
          else pin.glow:SetVertexColor(0.58, 0.56, 0.72, 0.08) end
        end
      end
      if not pin:IsShown() then pin:Show() end
    end
  end
  for i = #clusters + 1, #WMP.pins do
    local p = WMP.pins[i]
    p.cluster = nil
    PinOnHide(p)
    if p:IsShown() then p:Hide() end
  end

  if WMP.popover and WMP.popover:IsShown() then
    local ap, prevO = WMP._activePin, WMP.popover.offer
    if not ap or not ap.cluster or not ap:IsShown() or not prevO then
      WMP.HidePopover()
    else
      local nextO = ResolvePinOffer(ap.cluster, qrLocs)
      local sameDest = (prevO.destKey ~= "" and nextO.destKey ~= "")
        and (prevO.destKey == nextO.destKey)
        or (OS.Str(prevO.dest, ""):lower() == OS.Str(nextO.dest, ""):lower())
      if not sameDest then WMP.HidePopover()
      else PopulatePopover(WMP.popover, ap, nextO) end
    end
  end
end

local function ScheduleBackgroundRefresh()
  if not IsWorldMapShown() then return end
  local now = OS.Now()
  if (now - lastBgRefreshAt) >= REFRESH_COALESCE or now < lastBgRefreshAt then
    lastBgRefreshAt, bgRefreshPending = now, false
    WMP.Refresh()
  elseif not bgRefreshPending then
    bgRefreshPending = true
    OS.After(REFRESH_COALESCE, function()
      bgRefreshPending, lastBgRefreshAt = false, OS.Now()
      if IsWorldMapShown() then WMP.Refresh() end
    end)
  end
end

local function HookMap()
  local map = _G.WorldMapFrame
  if not map or WMP._hooked or type(map.HookScript) ~= "function" then return end
  WMP._hooked = true
  map:HookScript("OnShow", function() WMP.Refresh() end)
  map:HookScript("OnHide", function() WMP.HideAll() end)
  map:HookScript("OnSizeChanged", function() WMP.Refresh() end)
  if type(hooksecurefunc) == "function" then
    if type(map.OnMapChanged) == "function" then hooksecurefunc(map, "OnMapChanged", function() WMP.HidePopover(); WMP.Refresh() end) end
    if type(map.SetMapID) == "function" then hooksecurefunc(map, "SetMapID", function() WMP.HidePopover(); WMP.Refresh() end) end
  end
end

OS.On("DRIVERS_CHANGED", ScheduleBackgroundRefresh)
OS.On("BLOCKLIST_CHANGED", function() WMP._lastRefreshSig = nil; ScheduleBackgroundRefresh() end)
OS.On("RIDER_CHANGED", function() if OS.Rider and OS.Rider.active then WMP.HidePopover() end end)
OS.On("DB_READY", function() HookMap(); WMP.Refresh() end)
OS.RegisterEvent("PLAYER_LOGIN", function() HookMap() end)
OS.Every(0.5, function()
  if IsWorldMapShown() then WMP.Refresh() end
end)
