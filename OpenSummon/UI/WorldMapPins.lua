-- OpenSummon: UI/WorldMapPins.lua
local _, OS = ...
local WMP = { pins = {} }
OS.WorldMapPins = WMP
local floor, min, max, pcall, type = math.floor, math.min, math.max, pcall, type
local Num, OptNum, Str, IsSecret, FormatMoney = OS.Num, OS.OptNum, OS.Str, OS.IsSecret, OS.FormatMoney
local GLOW_TEX, GOLD_DIVIDER = "Interface\\Cooldown\\star4", { 0.984, 0.749, 0.141, 0.30 }
local CLUSTER_DIST, PIN_SZ, PIN_W, PIN_H, DROP_SZ, COALESC = 0.025, 26, 40, 54, 54, 0.2
local projCache, projSz, scratchVec = {}, 0, nil
local worldCache, worldSz, worldOm, worldFn = {}, 0, nil, nil
local lastBgAt, bgPend = -1, false

local function IsFn(v) return type(v) == "function" end
local function Fin(v) return type(v) == "number" and OptNum(v) or nil end
local function SeatsOk(d) return d.seats == nil or Num(d.seats, 1) > 0 end
local function IsQrDrv(d) return d.quickRide == true and not d.readOnly and d.state == "open" and SeatsOk(d) and Num(d.queue, 0) == 0 end

local function OpenMapAPI()
  local api = _G.OpenMapAPI
  if type(api) ~= "table" or not IsFn(api.IsStitched) then return nil end
  local ok, on = pcall(api.IsStitched)
  return (ok and not IsSecret(on) and on == true) and api or nil
end

local function GetPosVec(x, y)
  if IsFn(CreateVector2D) then
    if scratchVec and IsFn(scratchVec.SetXY) then scratchVec:SetXY(x, y) else scratchVec = CreateVector2D(x, y) end
    return scratchVec
  end
  if not scratchVec then scratchVec = { x = x, y = y, GetXY = function(s) return s.x, s.y end }
  else scratchVec.x, scratchVec.y = x, y end
  return scratchVec
end

local function CacheProj(sm, mid, pk, v)
  if projSz >= 512 then projCache, projSz = {}, 0 end
  local a = projCache[sm]; if not a then a = {}; projCache[sm] = a end
  local b = a[mid]; if not b then b = {}; a[mid] = b end
  b[pk], projSz = v, projSz + 1
end

local function WorldFromMap(om, mid, x, y)
  if not IsFn(om.WorldFromMap) then return nil, nil end
  if worldOm ~= om or worldFn ~= om.WorldFromMap then worldCache, worldSz, worldOm, worldFn = {}, 0, om, om.WorldFromMap end
  local wk = (mid * 1001 + floor(x * 1000 + 0.5)) * 1001 + floor(y * 1000 + 0.5)
  local c = worldCache[wk]
  if c ~= nil then return c and c[1] or nil, c and c[2] or nil end
  local ok, u, v = pcall(om.WorldFromMap, mid, x, y)
  if not ok or IsSecret(u) or IsSecret(v) then return nil, nil end
  u, v = Fin(u), Fin(v)
  if worldSz >= 512 then worldCache, worldSz = {}, 0 end
  worldSz = worldSz + 1
  if u and v then worldCache[wk] = { u, v }; return u, v end
  worldCache[wk] = false
  return nil, nil
end

local function ProbePt(om, src, x, y, shown)
  local u, v = WorldFromMap(om, src, x, y)
  if u == nil then u, v = x, y end
  local ok, cx, cy = pcall(om.MapFromWorld, shown or src, u, v)
  if ok then
    cx, cy = Fin(cx), Fin(cy)
    if cx and cy then return floor(cx * 10000 + 0.5), floor(cy * 10000 + 0.5) end
  end
  return nil, nil
end

local function ProbeViewport(om, mid)
  if not IsFn(om.MapFromWorld) then return nil end
  local x1, y1 = ProbePt(om, mid, 0.25, 0.25, mid)
  if x1 == nil then return nil end
  local x2, y2 = ProbePt(om, mid, 0.75, 0.75, mid)
  if x2 == nil then return nil end
  return "1:" .. x1 .. "," .. y1 .. "," .. x2 .. "," .. y2
end

local function ProbeClustSig(om, mid, cl)
  local fd = cl[1] and cl[1].drivers and cl[1].drivers[1]
  if not fd then return nil end
  local px, py = ProbePt(om, floor(Num(fd.mapID, 0)), Num(fd.x, 0), Num(fd.y, 0), mid)
  return px and ("1:p" .. px .. "," .. py) or nil
end

local function ProjectToMap(mid, x, y, shown, om)
  if mid <= 0 then return nil, nil end
  x, y = Fin(x), Fin(y)
  if not x or not y or x < 0 or x > 1 or y < 0 or y > 1 or (x == 0 and y == 0) then return nil, nil end
  if om and IsFn(om.WorldFromMap) and IsFn(om.MapFromWorld) then
    local u, v = WorldFromMap(om, mid, x, y)
    if u ~= nil then
      local ok, cx, cy = pcall(om.MapFromWorld, shown, u, v)
      cx, cy = ok and Fin(cx) or nil, ok and Fin(cy) or nil
      if cx and cy and cx >= -0.05 and cx <= 1.05 and cy >= -0.05 and cy <= 1.05 and not (cx == 0 and cy == 0) then return cx, cy end
    end
    return nil, nil
  end
  if mid == shown then return x, y end
  local pk = floor(x * 1000 + 0.5) * 1001 + floor(y * 1000 + 0.5)
  local a = projCache[shown]; local b = a and a[mid]; local c = b and b[pk]
  if c ~= nil then return c and c[1] or nil, c and c[2] or nil end
  if type(C_Map) ~= "table" or not IsFn(C_Map.GetWorldPosFromMapPos) or not IsFn(C_Map.GetMapPosFromWorldPos) then return nil, nil end
  local ok1, cid, wp = pcall(C_Map.GetWorldPosFromMapPos, mid, GetPosVec(x, y))
  if not ok1 or IsSecret(cid) or IsSecret(wp) then return nil, nil end
  if not cid or not wp then CacheProj(shown, mid, pk, false); return nil, nil end
  local ok2, _, op = pcall(C_Map.GetMapPosFromWorldPos, cid, wp, shown)
  if not ok2 or IsSecret(op) then return nil, nil end
  if type(op) ~= "table" or not IsFn(op.GetXY) then CacheProj(shown, mid, pk, false); return nil, nil end
  local ok3, ox, oy = pcall(op.GetXY, op)
  if not ok3 or IsSecret(ox) or IsSecret(oy) then return nil, nil end
  ox, oy = Fin(ox), Fin(oy)
  if not ox or not oy or ox < 0 or ox > 1 or oy < 0 or oy > 1 or (ox == 0 and oy == 0) then CacheProj(shown, mid, pk, false); return nil, nil end
  CacheProj(shown, mid, pk, { ox, oy })
  return ox, oy
end

function WMP.ComputePins(shownMapID, omArg)
  local mid = floor(Num(shownMapID, 0))
  if mid <= 0 or not OS.AdapterHost or not OS.AdapterHost.GetDrivers then return {} end
  OS.EnsureDB()
  if OS.db and OS.db.ui and OS.db.ui.showMapPins == false then return {} end
  local om = (omArg == nil) and OpenMapAPI() or (omArg or nil)
  local drivers = OS.AdapterHost.GetDrivers("", false)
  local clusters, dSq = {}, CLUSTER_DIST * CLUSTER_DIST
  for i = 1, #drivers do
    local d = drivers[i]
    local px, py = ProjectToMap(floor(Num(d.mapID, 0)), Num(d.x, 0), Num(d.y, 0), mid, om)
    if px and py then
      local m = nil
      for j = 1, #clusters do
        local c = clusters[j]; local dx, dy = c.x - px, c.y - py
        if (dx * dx + dy * dy) <= dSq then m = c; break end
      end
      if not m then
        m = { x = px, y = py, dest = Str(d.dest, ""), minPrice = 0, _hasS = false, _sOpen = false, _cOpen = false, _sMin = 0, _cMin = 0, _anyMin = 0, count = 0, hasQuickRide = false, hasOpen = false, drivers = {} }
        clusters[#clusters + 1] = m
      end
      m.count = m.count + 1
      m.drivers[#m.drivers + 1] = d
      local dOpen, dp = (d.state == "open" and SeatsOk(d)), floor(Num(d.price, 0))
      if dp > 0 and (m._anyMin == 0 or dp < m._anyMin) then m._anyMin = dp end
      if not d.readOnly then
        m._hasS = true
        if dOpen then
          m._sOpen = true
          if dp > 0 and (m._sMin == 0 or dp < m._sMin) then m._sMin = dp end
          if d.quickRide == true and Num(d.queue, 0) == 0 then m.hasQuickRide = true end
        end
      elseif dOpen then
        m._cOpen = true
        if dp > 0 and (m._cMin == 0 or dp < m._cMin) then m._cMin = dp end
      end
      if m.dest == "" and d.dest then m.dest = Str(d.dest, "") end
    end
  end
  for i = 1, #clusters do
    local c = clusters[i]
    if c._hasS then c.hasOpen = c._sOpen else c.hasOpen = c._cOpen end
    local omMin = c._hasS and c._sMin or c._cMin
    c.minPrice = (omMin > 0) and omMin or c._anyMin
    c._hasS, c._sOpen, c._cOpen, c._sMin, c._cMin, c._anyMin = nil, nil, nil, nil, nil, nil
  end
  return clusters
end

local function GetCanvas()
  local sc = _G.WorldMapFrame and _G.WorldMapFrame.ScrollContainer
  local ch = sc and sc.Child
  return (type(ch) == "table" and IsFn(ch.GetWidth) and IsFn(ch.CreateTexture)) and ch or nil
end

local function SetPriceBorder(pin, r, g, b, a)
  local bg = pin and pin.priceBg
  if not bg or not bg.SetBackdropBorderColor then return end
  if bg._osBdR == r and bg._osBdG == g and bg._osBdB == b and bg._osBdA == a then return end
  bg:SetBackdropBorderColor(r, g, b, a)
  bg._osBdR, bg._osBdG, bg._osBdB, bg._osBdA = r, g, b, a
end

local ResolvePinOffer

local function TintPin(pin, t)
  local c, o = pin.cluster, pin._offer
  local isQr
  if o ~= nil then isQr = o.isQuick else isQr = c and c.hasQuickRide end
  if pin.drop and pin.drop.SetVertexColor then
    if isQr then pin.drop:SetVertexColor(0.984 + t * 0.016, 0.749 + t * 0.151, 0.141 + t * 0.279, 1)
    elseif c and c.hasOpen then pin.drop:SetVertexColor(0.58 + t * 0.20, 0.30 + t * 0.24, 0.94 + t * 0.06, 1)
    else pin.drop:SetVertexColor(0.46 + t * 0.22, 0.46 + t * 0.22, 0.54 + t * 0.24, 1) end
  end
  if pin.glow and pin.glow.SetVertexColor then
    if isQr then pin.glow:SetVertexColor(0.984, 0.749, 0.141, 0.22 + t * 0.56)
    elseif c and c.hasOpen then pin.glow:SetVertexColor(0.76, 0.44, 1.0, 0.14 + t * 0.56)
    else pin.glow:SetVertexColor(0.58, 0.56, 0.72, 0.08 + t * 0.36) end
  end
  if pin.icon and pin.icon.SetVertexColor then
    if c and c.hasOpen then pin.icon:SetVertexColor(1, 1, 1, 1)
    else local b = 0.62 + t * 0.25; pin.icon:SetVertexColor(b, b, b + 0.06, 1) end
  end
  if isQr then SetPriceBorder(pin, 0.984, 0.749, 0.141, 1.0)
  elseif t > 0.05 then SetPriceBorder(pin, 1.0, 0.86, 0.35, 1.0)
  else SetPriceBorder(pin, 0.95, 0.78, 0.25, 0.95) end
  pin._hoverLevel = t
end
local ApplyPinHover = TintPin

local function StepPinHover(self, el)
  local step = ((type(el) == "number" and el > 0 and el < 0.25) and el or 0.016) / 0.12
  if self._hoverGoal > self._hoverT then self._hoverT = min(1, self._hoverT + step)
  elseif self._hoverGoal < self._hoverT then self._hoverT = max(0, self._hoverT - step) end
  ApplyPinHover(self, self._hoverT)
  if self._hoverT == self._hoverGoal then self:SetScript("OnUpdate", nil) end
end

local function PinOnClick(self) if self.cluster then WMP.ShowPopover(self) end end

local function PinOnEnter(self)
  self._hoverGoal = 1
  if self.SetScript then self:SetScript("OnUpdate", StepPinHover) end
  local c, gt = self.cluster, _G.GameTooltip
  if not c or not gt then return end
  local o = self._offer or ResolvePinOffer(c)
  local dest = (o and o.dest ~= "" and o.dest) or (c.dest ~= "" and c.dest) or "Summon Spot"
  gt:SetOwner(self, "ANCHOR_TOP")
  gt:AddLine(dest .. " (" .. c.count .. ")", 0.753, 0.518, 0.988)
  if o and o.isQuick then gt:AddLine("Quick Ride · " .. FormatMoney(o.price, "Free"), 0.984, 0.749, 0.141) end
  local nowE = OS.Epoch()
  local freeCd = OS.db and OS.db.rider and OS.db.rider.freeCooldown
  local sk = OS.Key(OS.PlayerName())
  for i = 1, min(6, #c.drivers) do
    local d = c.drivers[i]
    local st = (d.seats ~= nil and not IsSecret(d.seats)) and (" · " .. tostring(d.seats) .. " seats") or ""
    local dst = Str(d.dest, "") ~= "" and (" · " .. Str(d.dest, "")) or ""
    local freeLbl = (IsQrDrv(d) and (sk == "" or d.key ~= sk) and (not freeCd or (freeCd[d.key] or 0) <= nowE)) and "Free" or nil
    gt:AddLine(Str(d.name, "?") .. dst .. " · " .. FormatMoney(d.price, freeLbl) .. " · " .. Str(d.state, "?") .. st .. (d.readOnly and " [Chat]" or ""), 0.90, 0.92, 0.98)
  end
  if #c.drivers > 6 then gt:AddLine("+" .. (#c.drivers - 6) .. " more", 0.65, 0.70, 0.80) end
  gt:AddLine("Click to request summon or browse", 0.659, 0.333, 0.969)
  gt:Show()
end

local function PinOnLeave(self)
  self._hoverGoal = 0
  if self.SetScript then self:SetScript("OnUpdate", StepPinHover) end
  if _G.GameTooltip then _G.GameTooltip:Hide() end
end

local function PinOnHide(self)
  self._lastGlowMode = nil
  local gt = _G.GameTooltip
  if gt and gt.IsOwned then
    local ok, owned = pcall(gt.IsOwned, gt, self)
    if ok and owned and gt.Hide then gt:Hide() end
  end
  if self._hoverGoal ~= 0 or self._hoverT ~= 0 or self._hoverLevel ~= 0 then
    self._hoverGoal, self._hoverT = 0, 0
    if self.SetScript then self:SetScript("OnUpdate", nil) end
    ApplyPinHover(self, 0)
  end
end

local function OrientPin(pin, flip)
  if pin._lastFlip == flip then return end
  pin._lastFlip = flip
  if pin.drop and pin.drop.SetTexCoord then
    if flip then pin.drop:SetTexCoord(0, 1, 1, 0) else pin.drop:SetTexCoord(0, 1, 0, 1) end
  end
  if flip then
    pin.icon:ClearAllPoints(); pin.icon:SetPoint("CENTER", pin, "BOTTOM", 0, 18)
    pin.glow:ClearAllPoints(); pin.glow:SetPoint("CENTER", pin, "BOTTOM", 0, 18)
    pin.priceBg:ClearAllPoints(); pin.priceBg:SetPoint("TOP", pin, "BOTTOM", 0, -1)
  else
    pin.icon:ClearAllPoints(); pin.icon:SetPoint("CENTER", pin, "TOP", 0, -18)
    pin.glow:ClearAllPoints(); pin.glow:SetPoint("CENTER", pin, "TOP", 0, -18)
    pin.priceBg:ClearAllPoints(); pin.priceBg:SetPoint("BOTTOM", pin, "TOP", 0, 1)
  end
end

local function EnsurePin(idx, canvas)
  local pin = WMP.pins[idx]
  if pin or not IsFn(CreateFrame) then return pin end
  local T = OS.UITheme
  pin = CreateFrame("Button", "OpenSummonMapPin" .. idx, canvas)
  pin:SetSize(PIN_W, PIN_H); pin:SetFrameStrata("HIGH")
  if canvas.GetFrameLevel and pin.SetFrameLevel then pin:SetFrameLevel(max(2600, (canvas:GetFrameLevel() or 1) + 300)) end
  pin:RegisterForClicks("LeftButtonUp")
  local glow = pin:CreateTexture(nil, "BACKGROUND", nil, -1)
  glow:SetTexture(GLOW_TEX)
  if glow.SetBlendMode then glow:SetBlendMode("ADD") end
  if glow.SetVertexColor then glow:SetVertexColor(0.680, 0.360, 1.000, 0.14) end
  glow:SetSize(44, 44); glow:SetPoint("CENTER", pin, "TOP", 0, -18)
  local drop = pin:CreateTexture(nil, "ARTWORK", nil, 0)
  drop:SetTexture(T.ASSETS.pin_drop); drop:SetSize(DROP_SZ, DROP_SZ); drop:SetPoint("CENTER", pin, "CENTER", 0, 0)
  local icon = pin:CreateTexture(nil, "ARTWORK", nil, 2)
  icon:SetTexture(T.ASSETS.logo64); icon:SetSize(PIN_SZ, PIN_SZ); icon:SetPoint("CENTER", pin, "TOP", 0, -18)
  local pShadow = pin:CreateTexture(nil, "BACKGROUND", nil, -2)
  T.SetSolid(pShadow, { 0.02, 0.02, 0.05, 0.80 })
  local priceBg = CreateFrame("Frame", nil, pin, "BackdropTemplate")
  priceBg:SetSize(46, 15); priceBg:SetPoint("BOTTOM", pin, "TOP", 0, 1)
  T.PaintBackdrop(priceBg, { 0.067, 0.078, 0.125, 0.96 }, { 0.95, 0.78, 0.25, 0.95 }, "pill")
  pShadow:SetPoint("TOPLEFT", priceBg, "TOPLEFT", 1, -1); pShadow:SetPoint("BOTTOMRIGHT", priceBg, "BOTTOMRIGHT", 1, -2)
  local pText = priceBg:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  pText:SetPoint("CENTER", 0, 0)
  pin.glow, pin.drop, pin.icon, pin.priceBg, pin.priceText, pin.priceShadow = glow, drop, icon, priceBg, pText, pShadow
  pin._hoverGoal, pin._hoverT, pin._hoverLevel, pin._lastFlip = 0, 0, 0, false
  pin:SetScript("OnClick", PinOnClick); pin:SetScript("OnEnter", PinOnEnter)
  pin:SetScript("OnLeave", PinOnLeave); pin:SetScript("OnHide", PinOnHide)
  WMP.pins[idx] = pin
  return pin
end

local function BuildQrByKey(locs)
  if type(locs) ~= "table" then return nil end
  local m = {}
  for i = 1, #locs do local l = locs[i]; if l.qrAvailable and l.key and l.key ~= "" then m[l.key] = l end end
  return m
end

local function FindClusterQrLoc(c, byKey)
  if not c or not c.hasQuickRide or type(byKey) ~= "table" then return nil end
  local _, pk = OS.Places.Normalize(Str(c.dest, ""))
  if pk ~= "" and byKey[pk] then return byKey[pk] end
  for j = 1, #(c.drivers or {}) do
    local d = c.drivers[j]
    if IsQrDrv(d) then
      local dk = (d.destKey and d.destKey ~= "") and d.destKey or select(2, OS.Places.Normalize(Str(d.dest, "")))
      if dk ~= "" and byKey[dk] then return byKey[dk] end
    end
  end
  return nil
end

ResolvePinOffer = function(c, qrByKey)
  local raw = Str(c.dest, "")
  local norm, dk = OS.Places.Normalize(raw)
  if c.hasQuickRide and OS.Rider and IsFn(OS.Rider.GetQuickBookLocations) then
    local loc = FindClusterQrLoc(c, qrByKey or BuildQrByKey(OS.Rider.GetQuickBookLocations()))
    if loc then
      return { isQuick = true, dest = loc.name, destKey = loc.key, price = loc.qrPrice, qrCount = loc.qrCount, count = c.count, driver = (loc.qrDrivers and loc.qrDrivers[1]) or c.drivers[1], canBook = true, isChat = false }
    end
  end
  local top, busy = nil, nil
  for i = 1, #(c.drivers or {}) do
    local d = c.drivers[i]; local sOk = SeatsOk(d)
    if d.state == "open" and not d.readOnly and sOk then top = d; break end
    if not busy and (d.state == "busy" or (d.state == "open" and not sOk)) and not d.readOnly then busy = d end
  end
  top = top or busy or (c.drivers and c.drivers[1]) or nil
  return {
    isQuick = false, dest = (raw ~= "" and raw) or (norm ~= "" and norm) or (top and Str(top.dest, "")) or "Summon",
    destKey = dk, price = (top and Num(top.price, 0)) or c.minPrice or 0, driver = top, count = c.count or 1,
    canBook = (top ~= nil and not top.readOnly and (top.state == "open" or top.state == "busy")),
    isChat = (top ~= nil and top.readOnly == true),
  }
end

local function EnsurePopover()
  local pop = WMP.popover
  if pop or not IsFn(CreateFrame) then return pop end
  local T = OS.UITheme
  pop = CreateFrame("Frame", "OpenSummonMapPopover", _G.WorldMapFrame or UIParent, "BackdropTemplate")
  pop:SetSize(308, 192); pop:SetFrameStrata("DIALOG"); pop:SetFrameLevel(9100); pop:EnableMouse(true)
  if pop.SetClampedToScreen then pop:SetClampedToScreen(true) end
  T.ApplyWindowChrome(pop, { compact = true })
  local cb = CreateFrame("Button", nil, pop, "BackdropTemplate")
  cb:SetSize(20, 20); cb:SetPoint("TOPRIGHT", pop, "TOPRIGHT", -30, -16)
  T.ApplyButtonStyle(cb, "danger")
  cb.text = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  cb.text:SetPoint("CENTER", 0, 0); cb.text:SetText("X")
  cb:SetScript("OnClick", function() WMP.HidePopover() end)
  pop.closeBtn = cb
  pop.priceTxt = pop:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  pop.priceTxt:SetPoint("TOPRIGHT", pop, "TOPRIGHT", -56, -18)
  local function MkHdr(font, y)
    local fs = pop:CreateFontString(nil, "OVERLAY", font)
    fs:SetPoint("TOPLEFT", pop, "TOPLEFT", 28, y); fs:SetPoint("RIGHT", pop.priceTxt, "LEFT", -6, 0)
    if fs.SetJustifyH then fs:SetJustifyH("LEFT") end
    if fs.SetWordWrap then fs:SetWordWrap(false) end
    return fs
  end
  pop.titleTxt, pop.badgeTxt = MkHdr("GameFontNormal", -16), MkHdr("GameFontHighlightSmall", -36)
  local div = pop:CreateTexture(nil, "BORDER", nil, 1)
  T.SetSolid(div, T.PALETTE.divider)
  div:SetPoint("TOPLEFT", pop, "TOPLEFT", 22, -56); div:SetPoint("TOPRIGHT", pop, "TOPRIGHT", -22, -56); div:SetHeight(1)
  pop.divider = div
  local rb = CreateFrame("Button", "OpenSummonMapReqBtn", pop)
  rb:SetSize(264, 52); rb:SetPoint("TOP", pop, "TOP", 0, -68)
  rb.text = rb:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  T.ApplySummonButton(rb)
  rb:SetScript("OnClick", function(self)
    if self._osDimmed then return end
    local o = pop.offer
    if not o then WMP.HidePopover(); return end
    if o.isQuick then OS.Rider.QuickRideLocation(o.destKey, o.price); WMP.HidePopover()
    elseif o.canBook and o.driver then
      local ok, err = OS.Rider.BookDriver(o.driver)
      if not ok and (err == "send_failed" or err == "paused" or err == "invalid") then OS.Print("Book failed: " .. Str(err, "error")) end
      WMP.HidePopover()
    elseif o.isChat and o.driver then
      local ch = OS.AdapterHost and OS.AdapterHost.Get("chat")
      if ch and ch.OpenWhisper then ch.OpenWhisper(o.driver.name, o.driver.dest) end
      WMP.HidePopover()
    end
  end)
  pop.reqBtn = rb
  local bb = CreateFrame("Button", nil, pop, "BackdropTemplate")
  bb:SetSize(248, 24); bb:SetPoint("BOTTOM", pop, "BOTTOM", 0, 22)
  T.ApplyButtonStyle(bb, "default")
  bb.text = bb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  bb.text:SetPoint("CENTER", 0, 0)
  bb:SetScript("OnClick", function()
    local o = pop.offer; WMP.HidePopover()
    if o and OS.MainWindow and OS.MainWindow.OpenDriversFiltered then OS.MainWindow.OpenDriversFiltered(o.dest, o.driver and o.driver.key or nil) end
  end)
  pop.browseBtn = bb
  pop:Hide()
  WMP.popover = pop
  return pop
end

function WMP.HidePopover()
  if WMP.popover then
    OS.UITheme.SetButtonAttention(WMP.popover.reqBtn, false)
    WMP.popover:Hide()
  end
  WMP._activePin, WMP._popMeta = nil, nil
end

local function IsPinInViewport(pin)
  local sc = _G.WorldMapFrame and _G.WorldMapFrame.ScrollContainer
  if not pin or not sc or not pin.GetCenter or not sc.GetLeft then return true end
  local okC, cx, cy = pcall(pin.GetCenter, pin)
  local okL, l = pcall(sc.GetLeft, sc); local okR, r = pcall(sc.GetRight, sc)
  local okT, t = pcall(sc.GetTop, sc); local okB, b = pcall(sc.GetBottom, sc)
  if not (okC and okL and okR and okT and okB) then return true end
  cx, cy, l, r, t, b = OptNum(cx), OptNum(cy), OptNum(l), OptNum(r), OptNum(t), OptNum(b)
  return not (cx and cy and l and r and t and b) or r <= l or t <= b or (cx >= l and cx <= r and cy >= b and cy <= t)
end

local function PlacePin(pin, canvas, c, w, h, sc, lvl)
  if pin.SetFrameLevel and pin._lastLevel ~= lvl then pin._lastLevel = lvl; pin:SetFrameLevel(lvl) end
  if pin.SetScale and pin._lastScale ~= sc then pin._lastScale = sc; pin:SetScale(sc) end
  local flip = (c.y or 0.5) < 0.14
  OrientPin(pin, flip)
  local anchor, px, py = flip and "TOP" or "BOTTOM", (c.x * w) / sc, -(c.y * h) / sc
  if pin._lastCanvas ~= canvas or pin._lastPx ~= px or pin._lastPy ~= py or pin._lastAnchor ~= anchor then
    pin._lastCanvas, pin._lastPx, pin._lastPy, pin._lastAnchor = canvas, px, py, anchor
    pin:ClearAllPoints(); pin:SetPoint(anchor, canvas, "TOPLEFT", px, py)
  end
end

local function PopulatePopover(pop, pin, offer, mapID)
  local T, o = OS.UITheme, offer or ResolvePinOffer(pin.cluster)
  pop.offer, WMP._activePin = o, pin
  WMP._popMeta = { mapID = mapID or WMP._lastMapID, x = pin.cluster and pin.cluster.x or nil, y = pin.cluster and pin.cluster.y or nil, isQr = o.isQuick and true or false, dKey = (o.driver and o.driver.key) or "" }
  local pStr, acc = FormatMoney(o.price, o.isQuick and "Free" or nil), o.isQuick and "gold" or "purple"
  T.SetWindowChromeAccent(pop, acc); T.SetSummonButtonAccent(pop.reqBtn, acc)
  if pop.divider then T.SetSolid(pop.divider, o.isQuick and GOLD_DIVIDER or { 0.62, 0.52, 0.30, 0.90 }) end
  pop.titleTxt:SetText("|cfff8fafc" .. OS.TruncUtf8(o.dest, 20) .. "|r")
  pop.priceTxt:SetText((o.isQuick and "|cfffbbf24" or "|cfff8fafc") .. pStr .. "|r")
  if o.isQuick then pop.badgeTxt:SetText("|cfffbbf24QUICK RIDE · " .. tostring(o.qrCount) .. " open|r")
  elseif o.driver then
    local st = (o.driver.seats ~= nil and not IsSecret(o.driver.seats)) and (" · " .. tostring(o.driver.seats) .. " seats") or ""
    pop.badgeTxt:SetText("|cff94a3b8" .. OS.TruncUtf8(Str(o.driver.name, "Driver"), 18) .. st .. "|r")
  end
  pop.reqBtn.text:SetText("Request Summon")
  if pop.reqBtn.sub then
    if o.isQuick then pop.reqBtn.sub:SetText("Quick Ride · " .. pStr)
    elseif o.canBook and o.driver then pop.reqBtn.sub:SetText(pStr .. " · " .. OS.TruncUtf8(Str(o.driver.name, ""), 18))
    elseif o.isChat then pop.reqBtn.sub:SetText("Whisper [Chat] driver")
    else pop.reqBtn.sub:SetText("Driver paused · browse below") end
  end
  T.SetSummonButtonDim(pop.reqBtn, not (o.isQuick or o.canBook or o.isChat))
  T.SetButtonAttention(pop.reqBtn, o.isQuick or o.canBook, acc)
  pop.browseBtn.text:SetText(o.count > 1 and ("Browse drivers (" .. o.count .. ")") or "Browse list")
  pop:ClearAllPoints()
  if (pin.cluster.x or 0) > 0.65 then pop:SetPoint("TOPRIGHT", pin, "TOPLEFT", -10, 16)
  else pop:SetPoint("TOPLEFT", pin, "TOPRIGHT", 10, 16) end
  if not pop:IsShown() then pop:Show() end
end

function WMP.ShowPopover(pin)
  if not pin or not pin.cluster then return end
  if WMP._activePin == pin and WMP.popover and WMP.popover:IsShown() then WMP.HidePopover(); return end
  local pop = EnsurePopover()
  if not pop then return end
  if _G.GameTooltip then _G.GameTooltip:Hide() end
  local map = _G.WorldMapFrame
  if map and IsFn(pop.GetParent) and IsFn(pop.SetParent) and pop:GetParent() ~= map then pcall(pop.SetParent, pop, map) end
  local curMid = WMP._lastMapID
  if not curMid and map and IsFn(map.GetMapID) then local ok, m = pcall(map.GetMapID, map); curMid = ok and OptNum(m) or nil end
  PopulatePopover(pop, pin, nil, curMid)
end

local function NextFreeCdExp()
  local cd = OS.db and OS.db.rider and OS.db.rider.freeCooldown
  if type(cd) ~= "table" then return nil end
  local nowE, best = OS.Epoch(), nil
  for _, exp in pairs(cd) do if type(exp) == "number" and exp > nowE and (not best or exp < best) then best = exp end end
  return best
end

function WMP.HideAll()
  WMP._lastDataSig, WMP._lastViewSig, WMP._lastMapID, WMP._cachedClusters, WMP._nextCdExp = nil, nil, nil, nil, nil
  WMP.HidePopover()
  for i = 1, #WMP.pins do
    local p = WMP.pins[i]; p.cluster, p._offer, p._lastCx, p._lastCy = nil, nil, nil, nil
    PinOnHide(p); p:Hide()
  end
end

local function IsMapShown()
  local map = _G.WorldMapFrame
  if not map or not IsFn(map.IsShown) then return false end
  local ok, on = pcall(map.IsShown, map)
  return ok and not IsSecret(on) and on and true or false
end

function WMP.Refresh()
  local map = _G.WorldMapFrame
  if not map or not IsFn(map.IsShown) then return end
  if not IsMapShown() then WMP.HideAll(); return end
  if OS.db and OS.db.ui and OS.db.ui.showMapPins == false then
    if WMP._lastDataSig ~= "hidden" then WMP.HideAll(); WMP._lastDataSig = "hidden" end
    return
  end
  local canvas = GetCanvas()
  if not canvas then WMP.HideAll(); return end
  local okM, mid = pcall(map.GetMapID, map)
  local mapID = okM and Fin(mid) or 0
  if mapID <= 0 then WMP.HideAll(); return end
  local okW, cw = pcall(canvas.GetWidth, canvas); local okH, ch = pcall(canvas.GetHeight, canvas)
  local w, h = okW and Num(cw, 0) or 0, okH and Num(ch, 0) or 0
  if w <= 0 or h <= 0 then WMP.HideAll(); return end
  WMP._lastMapID = mapID
  if WMP.popover and WMP.popover:IsShown() then
    local ap, pm = WMP._activePin, WMP._popMeta
    if (pm and pm.mapID and pm.mapID ~= mapID) or not ap or not ap:IsShown() or not IsPinInViewport(ap) then WMP.HidePopover() end
  end
  local pinScale, s = 1, nil
  local sc = map.ScrollContainer
  if sc and IsFn(sc.GetCanvasScale) then local ok, cs = pcall(sc.GetCanvasScale, sc); s = ok and Fin(cs) or nil end
  if (not s or s <= 0) and IsFn(canvas.GetScale) then local ok, cs = pcall(canvas.GetScale, canvas); s = ok and Fin(cs) or nil end
  if s and s > 0 then pinScale = max(0.15, min(4, 1 / s)) end
  local om = OpenMapAPI()
  local level = max(2600, ((canvas.GetFrameLevel and canvas:GetFrameLevel()) or 1) + 300)
  if om and IsFn(om.ArtTopLevel) then local ok, top = pcall(om.ArtTopLevel); top = ok and Fin(top) or nil; if top and (top + 10) > level then level = min(9000, floor(top + 10)) end end
  local getVer = OS.AdapterHost and IsFn(OS.AdapterHost.GetDriversVersion) and OS.AdapterHost.GetDriversVersion or nil
  local dVer = getVer and getVer() or nil
  local canSig, omSig, probed = (dVer ~= nil), "0", false
  if om and canSig then
    local vs = ProbeViewport(om, mapID) or (WMP._cachedClusters and ProbeClustSig(om, mapID, WMP._cachedClusters) or nil)
    if vs then omSig, probed = vs, true else canSig = false end
  end
  local dataSig = canSig and (dVer .. ":" .. mapID .. ":" .. omSig) or nil
  local viewSig = floor(w + 0.5) .. "x" .. floor(h + 0.5) .. ":" .. floor(pinScale * 1000 + 0.5) .. ":" .. level
  local cdExp = (WMP._nextCdExp ~= nil and OS.Epoch() >= WMP._nextCdExp)
  local dataChg = (cdExp or dataSig == nil or WMP._lastDataSig ~= dataSig or WMP._cachedClusters == nil)
  if not dataChg and WMP._lastViewSig == viewSig then return end
  if not dataChg then
    WMP._lastViewSig = viewSig
    for i = 1, #WMP._cachedClusters do local pin = WMP.pins[i]; if pin then PlacePin(pin, canvas, WMP._cachedClusters[i], w, h, pinScale, level) end end
    if WMP.popover and WMP.popover:IsShown() and not IsPinInViewport(WMP._activePin) then WMP.HidePopover() end
    return
  end
  local clusters, qrByKey = WMP.ComputePins(mapID, om or false), nil
  if OS.Rider and IsFn(OS.Rider.GetQuickBookLocations) then
    for i = 1, #clusters do if clusters[i].hasQuickRide then qrByKey = BuildQrByKey(OS.Rider.GetQuickBookLocations()); break end end
  end
  local postVer = getVer and getVer() or dVer
  if om and not probed and postVer ~= nil then local cs = ProbeClustSig(om, mapID, clusters); if cs then omSig, probed = cs, true end end
  WMP._lastDataSig = (postVer ~= nil and (not om or probed)) and (postVer .. ":" .. mapID .. ":" .. omSig) or nil
  WMP._lastViewSig, WMP._cachedClusters, WMP._nextCdExp = viewSig, clusters, NextFreeCdExp()
  for i = 1, #clusters do
    local c, pin = clusters[i], EnsurePin(i, canvas)
    if pin then
      if pin._lastCx ~= nil and (pin._lastCx ~= c.x or pin._lastCy ~= c.y) and (pin._hoverGoal ~= 0 or pin._hoverT ~= 0) then PinOnHide(pin) end
      local offer = ResolvePinOffer(c, qrByKey)
      pin.cluster, pin._offer, pin._lastCx, pin._lastCy = c, offer, c.x, c.y
      PlacePin(pin, canvas, c, w, h, pinScale, level)
      if pin.icon and pin.icon.SetVertexColor and pin._lastOpen ~= c.hasOpen then
        pin._lastOpen = c.hasOpen
        if c.hasOpen then pin.icon:SetVertexColor(1, 1, 1, 1) else pin.icon:SetVertexColor(0.55, 0.55, 0.65, 1) end
      end
      local isQr = offer.isQuick
      local pFmt = FormatMoney(offer.price, isQr and "Free" or nil)
      local pLbl = (not isQr and c.count > 1) and ("~" .. pFmt) or pFmt
      local pTxt = (isQr and "|cfffbbf24" or (c.hasOpen and "|cfffef08a" or "|cff94a3b8")) .. pLbl .. "|r"
      if pin._lastPriceTxt ~= pTxt then pin._lastPriceTxt = pTxt; pin.priceText:SetText(pTxt) end
      local pw, ht = max(36, min(68, #pLbl * 6 + 14)), pin._hoverT or 0
      pin._priceBaseW = pw
      if ht > 0 then pin._lastPw, pin._lastGlowMode = nil, nil; ApplyPinHover(pin, ht)
      else
        if pin._lastPw ~= pw then pin._lastPw = pw; pin.priceBg:SetWidth(pw) end
        local gm = isQr and 2 or (c.hasOpen and 1 or 0)
        if pin._lastGlowMode ~= gm then pin._lastGlowMode = gm; TintPin(pin, 0) end
      end
      if not pin:IsShown() then pin:Show() end
    end
  end
  for i = #clusters + 1, #WMP.pins do
    local p = WMP.pins[i]; p.cluster, p._offer, p._lastCx, p._lastCy = nil, nil, nil, nil
    PinOnHide(p); if p:IsShown() then p:Hide() end
  end
  if WMP.popover and WMP.popover:IsShown() then
    local prevO, pm, mPin, mOff = WMP.popover.offer, WMP._popMeta, nil, nil
    if prevO and pm and pm.x and pm.y and (not pm.mapID or pm.mapID == mapID) then
      for i = 1, #clusters do
        local p = WMP.pins[i]; local c = p and p.cluster
        if p and c and p:IsShown() then
          local dx, dy = (c.x or 0) - pm.x, (c.y or 0) - pm.y
          if (dx * dx + dy * dy) <= 0.0001 then
            local no = p._offer or ResolvePinOffer(c, qrByKey)
            local same
            if prevO.destKey ~= "" and no.destKey ~= "" then same = (prevO.destKey == no.destKey)
            else same = (Str(prevO.dest, ""):lower() == Str(no.dest, ""):lower()) end
            if same then mPin, mOff = p, no; break end
          end
        end
      end
    end
    local nKey = mOff and mOff.driver and mOff.driver.key or ""
    if not mPin or not IsPinInViewport(mPin) or (pm.isQr and not mOff.isQuick) or (not pm.isQr and pm.dKey ~= "" and nKey ~= pm.dKey) then WMP.HidePopover()
    else PopulatePopover(WMP.popover, mPin, mOff, mapID) end
  end
end

local function SchedBgRefresh()
  if not IsMapShown() then return end
  local now = OS.Now()
  if (now - lastBgAt) >= COALESC or now < lastBgAt then lastBgAt, bgPend = now, false; WMP.Refresh()
  elseif not bgPend then
    bgPend = true
    OS.After(COALESC, function() bgPend, lastBgAt = false, OS.Now(); if IsMapShown() then WMP.Refresh() end end)
  end
end

local function HookMap()
  local map = _G.WorldMapFrame
  if not map or WMP._hooked or not IsFn(map.HookScript) then return end
  WMP._hooked = true
  map:HookScript("OnShow", WMP.Refresh); map:HookScript("OnHide", WMP.HideAll); map:HookScript("OnSizeChanged", WMP.Refresh)
  if IsFn(hooksecurefunc) then
    if IsFn(map.OnMapChanged) then hooksecurefunc(map, "OnMapChanged", function() WMP.HidePopover(); WMP.Refresh() end) end
    if IsFn(map.SetMapID) then hooksecurefunc(map, "SetMapID", function() WMP.HidePopover(); WMP.Refresh() end) end
    local sc = map.ScrollContainer
    if sc then
      for _, fn in ipairs({ "OnCanvasScaleChanged", "SetCanvasScale", "ZoomIn", "ZoomOut" }) do
        if IsFn(sc[fn]) then hooksecurefunc(sc, fn, WMP.Refresh) end
      end
    end
  end
end

local function InvalidateAndRefresh()
  if WMP._lastDataSig ~= "hidden" then WMP._lastDataSig = nil end
  SchedBgRefresh()
end

OS.On("DRIVERS_CHANGED", InvalidateAndRefresh)
OS.On("RIDER_CHANGED", function() if OS.Rider and OS.Rider.active then WMP.HidePopover() end; InvalidateAndRefresh() end)
OS.On("DB_READY", function() HookMap(); WMP.Refresh() end)
OS.RegisterEvent("PLAYER_LOGIN", HookMap)
OS.Every(0.5, function() if IsMapShown() then WMP.Refresh() end end)
