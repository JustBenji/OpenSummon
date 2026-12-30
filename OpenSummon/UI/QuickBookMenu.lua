-- OpenSummon: UI/QuickBookMenu.lua (LIST + Cropped Azeroth 947 MAP + Request a Ride bounty)
-- Gold = Quick Ride pool (2g/1.5g/1g/50s); Blue = Normal rides.
local _, OS = ...
local QBM = {
  built = false, hovering = false, dirty = false,
  mapTiles = {}, usingOfficialMap = false, officialMapLoaded = false,
  officialMapAttempted = false, lastPrefillFilter = "", _cache = nil, _lastTopY = nil,
}
OS.QuickBookMenu = QBM

local MAP_W, MAP_H, AZEROTH_MAP_ID = 462, 231, 947
local CROP_U0, CROP_U1, CROP_V0, CROP_V1 = 0.06, 0.94, 0.10, 0.88
local CROP_UW, CROP_VH = CROP_U1 - CROP_U0, CROP_V1 - CROP_V0
local R_MERGE, R_NUDGE, MAX_NUDGE, MAX_PINS, MAX_ROWS = 22, 34, 6, 32, 7
local CLAMP_X0, CLAMP_X1, CLAMP_Y0, CLAMP_Y1 = 28, 434, 18, 204

local TIER_GOLD = { 0.984, 0.749, 0.141, 1.0 }
local TIER_BLUE = { 0.220, 0.741, 0.973, 1.0 }
local TIER_AMBER = { 0.961, 0.620, 0.043, 1.0 }
local TIER_SLATE = { 0.580, 0.639, 0.722, 1.0 }
local PIN_RING_BG = { 0.05, 0.06, 0.09, 0.95 }
local PIN_PRICE_BG = { 0.067, 0.078, 0.125, 0.96 }
local PIN_BADGE_BG = { 0.310, 0.145, 0.620, 0.96 }
local PIN_HOVER_BD = { 0.88, 0.66, 1.0, 1.0 }

local SHORT_HUB_MAP = {
  ["Blackrock Spire"] = "BRS", ["Blackrock Depths"] = "BRD", ["Molten Core"] = "MC",
  ["Blackwing Lair"] = "BWL", ["Thorium Point"] = "TP", ["Flame Crest"] = "FC",
  ["Morgan's Vigil"] = "MV", ["Ragefire Chasm"] = "RFC", ["Orgrimmar"] = "Org",
  ["Undercity"] = "UC", ["Stormwind"] = "SW", ["Ironforge"] = "IF",
  ["Thunder Bluff"] = "TB", ["Darnassus"] = "Darn", ["Booty Bay"] = "BB",
  ["Crossroads"] = "XR", ["Wailing Caverns"] = "WC", ["Gadgetzan"] = "Gad",
}

local PROJ_CACHE_MAX, projCache, projCacheSize, scratchVec = 512, {}, 0, nil
local function InvalidateDataCache() QBM._cache = nil end
function QBM.InvalidateCache()
  QBM._cache = nil; projCache = {}; projCacheSize = 0
  if OS.Places and type(OS.Places.InvalidateProjCache) == "function" then OS.Places.InvalidateProjCache() end
end
if type(OS.On) == "function" then
  for _, ev in ipairs({ "BLOCKLIST_CHANGED", "TESTMODE_CHANGED", "DB_READY" }) do
    OS.On(ev, InvalidateDataCache)
  end
end

local function SetShown(f, on)
  if not f then return end
  if on then if not f:IsShown() then f:Show() end
  elseif f:IsShown() then f:Hide() end
end
local function SetTxt(fs, s) if fs._t ~= s then fs._t = s; fs:SetText(s) end end
local function SetBtn(b, lbl, var, en, T)
  SetTxt(b.text, lbl)
  if var and b._v ~= var then b._v = var; T.ApplyButtonStyle(b, var) end
  if en ~= nil and b._e ~= en then b._e = en; if b.SetEnabled then b:SetEnabled(en) end end
end
local function FlushHoverDirty()
  QBM.hovering = false
  if QBM.dirty then
    QBM.dirty = false
    if OS.MainWindow and OS.MainWindow.RefreshRide then OS.MainWindow.RefreshRide() end
  end
end
local function HasFocusSafe(box)
  if not box or type(box.HasFocus) ~= "function" then return false end
  local ok, f = pcall(box.HasFocus, box)
  return ok and not OS.IsSecret(f) and f and true or false
end
local function TierColor(loc)
  if loc and loc.qrAvailable then return TIER_GOLD, "|cfffbbf24" end
  if loc and loc.canBookNormal then return TIER_BLUE, "|cff38bdf8" end
  if loc and loc.normalWinTier == 3 then return TIER_AMBER, "|cfff59e0b" end
  return TIER_SLATE, "|cff94a3b8"
end
local function ShortHub(name)
  local s = OS.Str(name, "")
  return SHORT_HUB_MAP[s] or OS.TruncUtf8(s, 7)
end
local function CompactMoney(copper)
  local c = math.floor(OS.Num(copper, 0))
  if c <= 0 then return "Ask" end
  local g, s = math.floor(c / 10000), math.floor((c % 10000) / 100)
  if g > 0 and s > 0 then return g .. "g" .. s .. "s" end
  return g > 0 and (g .. "g") or (s .. "s")
end

local function CacheProj(k, v)
  if projCacheSize >= PROJ_CACHE_MAX then projCache = {}; projCacheSize = 0 end
  projCache[k] = v; projCacheSize = projCacheSize + 1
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

-- Secret-safe projection of a driver's (mapID, x, y) onto cropped Azeroth (mapID 947).
function QBM.ProjectToCroppedAzeroth(mapID, x, y)
  if OS.IsSecret(mapID) or OS.IsSecret(x) or OS.IsSecret(y) then return nil, nil end
  local mid = math.floor(OS.Num(mapID, 0))
  if mid <= 0 or type(x) ~= "number" or type(y) ~= "number" then return nil, nil end
  if x ~= x or y ~= y or x < 0 or x > 1 or y < 0 or y > 1 or (x == 0 and y == 0) then return nil, nil end
  local u, v, pkey = nil, nil, nil
  if mid == AZEROTH_MAP_ID then
    u, v = x, y
  else
    pkey = (mid * 1001 + math.floor(x * 1000)) * 1001 + math.floor(y * 1000)
    local cached = projCache[pkey]
    if cached ~= nil then
      if cached == false then return nil, nil end
      return cached[1], cached[2]
    end
    if type(C_Map) ~= "table" or type(C_Map.GetWorldPosFromMapPos) ~= "function" or type(C_Map.GetMapPosFromWorldPos) ~= "function" then return nil, nil end
    local ok1, contID, worldPos = pcall(C_Map.GetWorldPosFromMapPos, mid, GetPosVec(x, y))
    if not ok1 or OS.IsSecret(contID) or OS.IsSecret(worldPos) or not contID or not worldPos then CacheProj(pkey, false); return nil, nil end
    local ok2, _, outPos = pcall(C_Map.GetMapPosFromWorldPos, contID, worldPos, AZEROTH_MAP_ID)
    if not ok2 or OS.IsSecret(outPos) or type(outPos) ~= "table" or type(outPos.GetXY) ~= "function" then CacheProj(pkey, false); return nil, nil end
    local okXY, ox, oy = pcall(outPos.GetXY, outPos)
    if not okXY or OS.IsSecret(ox) or OS.IsSecret(oy) or type(ox) ~= "number" or type(oy) ~= "number" then CacheProj(pkey, false); return nil, nil end
    if ox ~= ox or oy ~= oy or ox < 0 or ox > 1 or oy < 0 or oy > 1 or (ox == 0 and oy == 0) then CacheProj(pkey, false); return nil, nil end
    u, v = ox, oy
  end
  local cx, cy = (u - CROP_U0) / CROP_UW, (v - CROP_V0) / CROP_VH
  if cx < -0.05 or cx > 1.05 or cy < -0.05 or cy > 1.05 then
    if pkey then CacheProj(pkey, false) end
    return nil, nil
  end
  if cx < 0.02 then cx = 0.02 elseif cx > 0.98 then cx = 0.98 end
  if cy < 0.02 then cy = 0.02 elseif cy > 0.98 then cy = 0.98 end
  if pkey then CacheProj(pkey, { cx, cy }) end
  return cx, cy
end

-- Pure headless-testable pixel-space clustering on 462x231 canvas.
function QBM.ComputeClusters(locations, mapW, mapH, projX, projY)
  local w, h, clusters, unmapped = mapW or MAP_W, mapH or MAP_H, {}, {}
  local rMergeSq = R_MERGE * R_MERGE
  for i = 1, #(locations or {}) do
    local loc = locations[i]
    local ax = (projX and projX[loc] ~= nil) and projX[loc] or loc.ax
    local ay = (projY and projY[loc] ~= nil) and projY[loc] or loc.ay
    if ax == nil or ay == nil then
      unmapped[#unmapped + 1] = loc
    else
      local lx, ly, hit = ax * w, ay * h, nil
      for j = 1, #clusters do
        local c = clusters[j]
        local dx, dy = lx - c.seedX, ly - c.seedY
        if (dx * dx + dy * dy) <= rMergeSq then hit = c; break end
      end
      if hit then hit.locations[#hit.locations + 1] = loc
      elseif #clusters < MAX_PINS then
        clusters[#clusters + 1] = { seedX = lx, seedY = ly, x = lx, y = ly, primary = loc, locations = { loc } }
      else unmapped[#unmapped + 1] = loc end
    end
  end
  for i = 1, #clusters do
    for j = i + 1, #clusters do
      local a, b = clusters[i], clusters[j]
      local dx, dy = b.x - a.x, b.y - a.y
      local dist = math.sqrt(dx * dx + dy * dy)
      if dist > 0.01 and dist < R_NUDGE then
        local push = math.min(MAX_NUDGE, (R_NUDGE - dist) * 0.5)
        local ux, uy = dx / dist, dy / dist
        a.x, a.y = a.x - ux * push, a.y - uy * push
        b.x, b.y = b.x + ux * push, b.y + uy * push
      end
    end
  end
  for i = 1, #clusters do
    local c = clusters[i]
    if c.x < CLAMP_X0 then c.x = CLAMP_X0 elseif c.x > CLAMP_X1 then c.x = CLAMP_X1 end
    if c.y < CLAMP_Y0 then c.y = CLAMP_Y0 elseif c.y > CLAMP_Y1 then c.y = CLAMP_Y1 end
  end
  return clusters, unmapped
end

-- Pooled official WoW Azeroth (mapID 947) tile loader with mini_azeroth.tga fallback.
function QBM.LoadOfficialMap()
  if not QBM.canvas then return false end
  local okLoad, used = false, 0
  if type(C_Map) == "table" and type(C_Map.GetMapArtLayers) == "function" and type(C_Map.GetMapArtLayerTextures) == "function" then
    local okL, layers = pcall(C_Map.GetMapArtLayers, AZEROTH_MAP_ID)
    if okL and not OS.IsSecret(layers) and type(layers) == "table" and not OS.IsSecret(layers[1]) and type(layers[1]) == "table" then
      local l = layers[1]
      local lW, lH, tW, tH = l.layerWidth, l.layerHeight, l.tileWidth, l.tileHeight
      local valid = not OS.IsSecret(lW) and not OS.IsSecret(lH) and not OS.IsSecret(tW) and not OS.IsSecret(tH)
        and type(lW) == "number" and type(lH) == "number" and type(tW) == "number" and type(tH) == "number"
        and lW > 0 and lH > 0 and tW > 0 and tH > 0
      if valid then
        local okT, textures = pcall(C_Map.GetMapArtLayerTextures, AZEROTH_MAP_ID, 1)
        if okT and not OS.IsSecret(textures) and type(textures) == "table" and #textures > 0 then
          local cols, rows = math.ceil(lW / tW), math.ceil(lH / tH)
          if cols > 0 and rows > 0 and (cols * rows) <= 64 then
            local px0, py0 = CROP_U0 * lW, CROP_V0 * lH
            local sX, sY, host = MAP_W / (CROP_UW * lW), MAP_H / (CROP_VH * lH), QBM.tileHost or QBM.canvas
            for r = 1, rows do
              for c = 1, cols do
                local texId = textures[(r - 1) * cols + c]
                if not OS.IsSecret(texId) and (type(texId) == "number" or (type(texId) == "string" and texId ~= "")) then
                  local x0, y0 = ((c - 1) * tW - px0) * sX, ((r - 1) * tH - py0) * sY
                  local x1, y1 = x0 + tW * sX, y0 + tH * sY
                  local cx0, cy0, cx1, cy1 = math.max(0, x0), math.max(0, y0), math.min(MAP_W, x1), math.min(MAP_H, y1)
                  if cx1 > cx0 + 0.01 and cy1 > cy0 + 0.01 then
                    used = used + 1
                    local t = QBM.mapTiles[used] or host:CreateTexture(nil, "BACKGROUND", nil, 0)
                    QBM.mapTiles[used] = t
                    t:SetTexture(texId); t:ClearAllPoints()
                    t:SetPoint("TOPLEFT", host, "TOPLEFT", cx0, -cy0); t:SetSize(cx1 - cx0, cy1 - cy0)
                    if t.SetTexCoord then
                      local tw, th = x1 - x0, y1 - y0
                      t:SetTexCoord((cx0 - x0) / tw, (cx1 - x0) / tw, (cy0 - y0) / th, (cy1 - y0) / th)
                    end
                    t:Show()
                  end
                end
              end
            end
            okLoad = (used > 0)
          end
        end
      end
    end
  end
  for i = used + 1, #QBM.mapTiles do QBM.mapTiles[i]:Hide() end
  QBM.usingOfficialMap, QBM.officialMapLoaded = okLoad, okLoad
  if QBM.fallbackMapTex then if okLoad then QBM.fallbackMapTex:Hide() else QBM.fallbackMapTex:Show() end end
  if QBM.fallbackLabels then
    for i = 1, #QBM.fallbackLabels do if okLoad then QBM.fallbackLabels[i]:Hide() else QBM.fallbackLabels[i]:Show() end end
  end
  return okLoad
end

local function TriggerLocationAction(loc)
  if not loc then return end
  if loc.qrAvailable then
    if OS.InCombat() then OS.Print("Finish combat before booking."); return end
    OS.Rider.QuickRideLocation(loc.key, loc.qrPrice)
  elseif loc.canBookNormal then
    if OS.InCombat() then OS.Print("Finish combat before booking."); return end
    OS.Rider.QuickBookLocation(loc.key, loc.normalBookPrice)
  elseif loc.normalWinTier == 3 then
    if OS.MainWindow and OS.MainWindow.OpenDriversFiltered then OS.MainWindow.OpenDriversFiltered(loc.name) end
  elseif loc.normalWinTier == 4 and loc.normalTopDriver then
    local chat = OS.AdapterHost and OS.AdapterHost.Get("chat")
    if chat and chat.OpenWhisper then chat.OpenWhisper(loc.normalTopDriver.rawName or loc.normalTopDriver.name, loc.name) end
  end
end

local function ActionButtonSpec(loc)
  if loc.qrAvailable then return "Book", "gold", true end
  if loc.canBookNormal then return "Book", "blue", true end
  if loc.normalWinTier == 3 then return "View Busy", "default", true end
  if loc.normalWinTier == 4 then return "Whisper", "default", true end
  return "Paused", "subtle", false
end

local function AvailText(loc)
  if loc.qrAvailable then return "|cfffbbf24QR x" .. loc.qrCount .. "|r" end
  if loc.canBookNormal then return "|cff38bdf8" .. (loc.freeCount > 0 and (loc.freeCount .. " open") or (loc.queuedCount .. " q'd")) .. "|r" end
  if loc.normalWinTier == 3 then return "|cfff59e0b" .. loc.busyCount .. " busy|r" end
  if loc.normalWinTier == 4 then return "|cff94a3b8" .. loc.chatCount .. " chat|r" end
  return "|cff94a3b8" .. loc.pausedCount .. " paused|r"
end

local function ActiveBountyText(b)
  if type(b) ~= "table" then return "" end
  local mins = b.minsLeft
  if type(mins) ~= "number" or OS.IsSecret(mins) then
    local nowE, exp = OS.Epoch(), OS.Num(b.expiresAt, 0)
    mins = math.max(1, math.ceil(((exp > 0) and (exp - nowE) or (1800 - math.max(0, nowE - OS.Num(b.at, nowE)))) / 60))
  end
  return "Requested " .. OS.TruncUtf8(OS.Str(b.place, "Destination"), 22) .. " for " .. OS.FormatMoney(OS.Num(b.copper, 10000)) .. " (" .. math.max(1, math.floor(OS.Num(mins, 1))) .. "m left)"
end

local function ShowLocTooltip(owner, loc, cluster)
  local gt = _G.GameTooltip
  if not gt or not loc then return end
  gt:SetOwner(owner, "ANCHOR_TOP")
  if cluster and #cluster.locations > 1 then
    gt:AddLine("Hub Cluster (" .. #cluster.locations .. " places)", 0.753, 0.518, 0.988)
    for i = 1, math.min(6, #cluster.locations) do
      local cl = cluster.locations[i]
      local tag = cl.qrAvailable and ("QR " .. OS.FormatMoney(cl.qrPrice) .. " x" .. cl.qrCount)
        or (cl.canBookNormal and ("Normal " .. OS.FormatMoney(cl.normalBookPrice)) or "Unavailable")
      gt:AddLine(cl.name .. " · " .. tag, 0.92, 0.94, 0.98)
    end
    gt:AddLine("Click to pick hub · Right-click for drivers", 0.659, 0.333, 0.969)
  else
    gt:AddLine(loc.name, 1, 1, 1)
    if loc.qrAvailable then gt:AddLine("Quick Ride: " .. OS.FormatMoney(loc.qrPrice) .. " (" .. loc.qrCount .. " open)", 0.984, 0.749, 0.141)
    else gt:AddLine("No Quick Ride available", 0.580, 0.639, 0.722) end
    if loc.normalTopDriver then gt:AddLine("Normal list: " .. OS.FormatMoney(loc.normalBookPrice) .. " (" .. loc.openBookableCount .. " open)", 0.220, 0.741, 0.973) end
    for i = 1, math.min(4, #(loc.drivers or {})) do
      local d = loc.drivers[i]
      gt:AddLine("  " .. OS.Str(d.name, "?") .. " · " .. OS.FormatMoney(loc.qrAvailable and loc.qrPrice or d.price) .. " · Q:" .. OS.Num(d.queue, 0), 0.85, 0.88, 0.94)
    end
    gt:AddLine("Click to select · Right-click for drivers", 0.659, 0.333, 0.969)
  end
  gt:Show()
end

local function RefreshRequestCard(filterText)
  local card = QBM.reqCard
  if not card then return end
  local flt = OS.Sanitize(filterText, 40)
  SetTxt(card.title, flt ~= "" and ("|cfff8fafcNo drivers for \"" .. OS.TruncUtf8(flt, 22) .. "\"|r") or "|cfff8fafcNo active summon locations yet|r")
  if not HasFocusSafe(QBM.reqDestBox) then
    if flt ~= "" and flt ~= QBM.lastPrefillFilter then QBM.reqDestBox:SetText(flt); QBM.lastPrefillFilter = flt
    elseif (QBM.reqDestBox:GetText() or "") == "" then QBM.reqDestBox:SetText(flt ~= "" and flt or "Orgrimmar"); QBM.lastPrefillFilter = flt
    elseif flt == "" and QBM.lastPrefillFilter ~= "" then
      if QBM.reqDestBox:GetText() == QBM.lastPrefillFilter then QBM.reqDestBox:SetText("Orgrimmar") end
      QBM.lastPrefillFilter = ""
    end
  end
  if not HasFocusSafe(QBM.reqPriceBox) and (QBM.reqPriceBox:GetText() or "") == "" then QBM.reqPriceBox:SetText("1g") end
  local bounty = (OS.Rider and OS.Rider.GetRideBounty) and OS.Rider.GetRideBounty() or nil
  local h = bounty and 152 or 112
  if bounty then
    SetTxt(card.bountyTxt, "|cfffbbf24" .. ActiveBountyText(bounty) .. "|r")
    SetShown(card.bountyBar, true)
  else SetShown(card.bountyBar, false) end
  if card._lastH ~= h then card._lastH = h; card:SetHeight(h) end
  SetShown(card, true)
end

local function ApplyPinHover(pin, t)
  local T = OS.UITheme
  local baseSz = pin._baseSz or 22
  local icSz, glSz = (baseSz - 4) * (1 + t * 0.18), (baseSz + 14) + t * 14
  pin.icon:SetSize(icSz, icSz); pin.glow:SetSize(glSz, glSz)
  if pin.glow.SetVertexColor then pin.glow:SetVertexColor(0.72, 0.42, 1.0, 0.14 + t * 0.62) end
  local hi = (t > 0.05)
  if pin._hoverBdHi ~= hi then
    pin._hoverBdHi = hi
    local bd = hi and PIN_HOVER_BD or (pin._pbgBorder or (T and T.PALETTE.voidPurpleLight))
    pin._lastPbgBd = bd; if T and T.PaintBackdrop then T.PaintBackdrop(pin.pbg, PIN_PRICE_BG, bd) end
  end
end
local function StepPinHover(self, elapsed)
  local dt = (type(elapsed) == "number" and elapsed > 0 and elapsed < 0.25) and elapsed or 0.016
  local step = dt / 0.12
  if self._hoverGoal > self._hoverT then self._hoverT = math.min(1, self._hoverT + step)
  elseif self._hoverGoal < self._hoverT then self._hoverT = math.max(0, self._hoverT - step) end
  ApplyPinHover(self, self._hoverT)
  if self._hoverT == self._hoverGoal then self:SetScript("OnUpdate", nil) end
end
local function PinOnClick(self, mb)
  if not self.cluster then return end
  if mb == "RightButton" then OS.MainWindow.OpenDriversFiltered(self.cluster.primary.name); return end
  OS.MainWindow.selectedLocationKey = self.cluster.primary.key; OS.MainWindow.RefreshRide(true)
end
local function PinOnEnter(self)
  self._hoverGoal = 1; if self.SetScript then self:SetScript("OnUpdate", StepPinHover) end
  if self.cluster then ShowLocTooltip(self, self.cluster.primary, self.cluster) end
end
local function PinOnLeave(self)
  self._hoverGoal = 0; if self.SetScript then self:SetScript("OnUpdate", StepPinHover) end
  if _G.GameTooltip then _G.GameTooltip:Hide() end
end
local function PinOnHide(self)
  if self._hoverGoal ~= 0 or self._hoverT ~= 0 or self._hoverBdHi then
    self._hoverGoal, self._hoverT = 0, 0
    if self.SetScript then self:SetScript("OnUpdate", nil) end
    ApplyPinHover(self, 0)
  end
end

function QBM.Build(ridePanel)
  if QBM.built or type(CreateFrame) ~= "function" then return end
  local H, T = OS.MainWindow and OS.MainWindow.Helpers, OS.UITheme
  if not H or not T then return end
  QBM.built = true

  -- View 1: Overview List (464x262)
  local lw = CreateFrame("Frame", nil, ridePanel)
  lw:SetSize(464, 262); lw:SetPoint("TOPLEFT", ridePanel, "TOPLEFT", 8, -72); lw:EnableMouse(true)
  if lw.EnableMouseWheel then lw:EnableMouseWheel(true) end
  lw:SetScript("OnEnter", function() QBM.hovering = true end)
  lw:SetScript("OnLeave", FlushHoverDirty)
  lw:SetScript("OnMouseWheel", function(_, d)
    OS.MainWindow.qbScrollOffset = math.max(0, (OS.MainWindow.qbScrollOffset or 0) - (d or 0))
    OS.MainWindow.RefreshRide(true)
  end)
  QBM.colHdrs = {
    H.MakeLabel(lw, "|cff94a3b8Destination|r", "GameFontDisableSmall", 24, -1),
    H.MakeLabel(lw, "|cff94a3b8Availability|r", "GameFontDisableSmall", 184, -1),
    H.MakeLabel(lw, "|cff94a3b8Fair Price|r", "GameFontDisableSmall", 296, -1),
    H.MakeLabel(lw, "|cff94a3b8Action|r", "GameFontDisableSmall", 392, -1),
  }

  QBM.rows = {}
  for i = 1, MAX_ROWS do
    local row = CreateFrame("Button", nil, lw, "BackdropTemplate")
    row:SetSize(464, 30); row:SetPoint("TOPLEFT", lw, "TOPLEFT", 0, -16 - (i - 1) * 33)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp"); T.ApplyCard(row, false)
    local dot = row:CreateTexture(nil, "OVERLAY"); dot:SetSize(8, 8); dot:SetPoint("LEFT", row, "LEFT", 9, 0); row.dot = dot
    row.actBtn = H.MakeBtn(row, "Book", 80, 22, function(self) TriggerLocationAction(self.loc) end, "gold", "Book", "Quick Ride or normal booking.")
    row.actBtn:SetPoint("RIGHT", row, "RIGHT", -5, 0)
    row.priceTxt = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.priceTxt:SetPoint("RIGHT", row.actBtn, "LEFT", -10, 0)
    row.availTxt = H.MakeClip(row, "", "GameFontHighlightSmall", 184, nil, nil, nil, -162)
    row.nameTxt = H.MakeClip(row, "", "GameFontHighlight", 24, nil, nil, nil, -284)
    row:SetScript("OnClick", function(self, mb)
      if not self.loc then return end
      if mb == "RightButton" then OS.MainWindow.OpenDriversFiltered(self.loc.name)
      else OS.MainWindow.selectedLocationKey = self.loc.key; OS.MainWindow.RefreshRide(true) end
    end)
    row:SetScript("OnEnter", function(self) QBM.hovering = true; ShowLocTooltip(self, self.loc, nil) end)
    row:SetScript("OnLeave", function()
      if _G.GameTooltip then _G.GameTooltip:Hide() end
      if not (QBM.listWrap and QBM.listWrap.IsMouseOver and QBM.listWrap:IsMouseOver()) then FlushHoverDirty() end
    end)
    row:Hide(); QBM.rows[i] = row
  end
  QBM.listScroll = T.CreateScrollbar(lw, 8, 228, function(off) OS.MainWindow.qbScrollOffset = off; OS.MainWindow.RefreshRide(true) end)
  QBM.listScroll:SetPoint("TOPRIGHT", lw, "TOPRIGHT", 0, -16)
  QBM.footerTxt = H.MakeClip(lw, "", "GameFontDisableSmall", 4, -248, nil, nil, -4)
  lw:Hide(); QBM.listWrap = lw

  -- View 2: Official Cropped Azeroth (mapID 947) Map (462x231 canvas + 27px bottom strip)
  local mw = CreateFrame("Frame", nil, ridePanel)
  mw:SetSize(464, 262); mw:SetPoint("TOPLEFT", ridePanel, "TOPLEFT", 8, -72)
  local mcard = H.MakeCard(mw, 464, 233, 0, 0, { 0.043, 0.051, 0.078, 0.98 }, T.PALETTE.stoneBorder)
  local canvas = CreateFrame("Frame", nil, mcard)
  canvas:SetSize(MAP_W, MAP_H); canvas:SetPoint("TOPLEFT", mcard, "TOPLEFT", 1, -1)
  if canvas.SetClipsChildren then canvas:SetClipsChildren(true) end
  local tileHost = CreateFrame("Frame", nil, canvas)
  tileHost:SetSize(MAP_W, MAP_H); tileHost:SetPoint("TOPLEFT", canvas, "TOPLEFT", 0, 0)
  if tileHost.SetClipsChildren then tileHost:SetClipsChildren(true) end
  QBM.tileHost = tileHost
  local mtex = tileHost:CreateTexture(nil, "BACKGROUND", nil, -1)
  mtex:SetTexture(T.ASSETS.mini_azeroth); mtex:SetPoint("TOPLEFT", tileHost, "TOPLEFT", 0, 0); mtex:SetPoint("BOTTOMRIGHT", tileHost, "BOTTOMRIGHT", 0, 0)
  QBM.fallbackMapTex = mtex
  QBM.fallbackLabels = {
    H.MakeLabel(canvas, "|cff64748bKalimdor|r", "GameFontDisableSmall", 8, -6),
    H.MakeLabel(canvas, "|cff64748bEastern Kingdoms|r", "GameFontDisableSmall", 362, -6),
  }

  QBM.pins = {}
  for i = 1, MAX_PINS do
    local pin = CreateFrame("Button", nil, canvas)
    pin:SetSize(24, 24); pin:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local ring = CreateFrame("Frame", nil, pin, "BackdropTemplate")
    ring:SetPoint("TOPLEFT", pin, "TOPLEFT", 0, 0); ring:SetPoint("BOTTOMRIGHT", pin, "BOTTOMRIGHT", 0, 0)
    T.PaintBackdrop(ring, PIN_RING_BG, T.PALETTE.slateBorder)
    local glow = ring:CreateTexture(nil, "BACKGROUND", nil, -1)
    glow:SetTexture("Interface\\Cooldown\\star4")
    if glow.SetBlendMode then glow:SetBlendMode("ADD") end
    if glow.SetVertexColor then glow:SetVertexColor(0.68, 0.36, 1.0, 0.14) end
    glow:SetSize(38, 38); glow:SetPoint("CENTER", ring, "CENTER", 0, 0)
    local icon = ring:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(T.ASSETS.logo64); icon:SetSize(18, 18); icon:SetPoint("CENTER", ring, "CENTER", 0, 0)
    local pShadow = pin:CreateTexture(nil, "BACKGROUND", nil, -2)
    if T.SetSolid then T.SetSolid(pShadow, { 0.02, 0.02, 0.05, 0.78 }) end
    local pbg = CreateFrame("Frame", nil, pin, "BackdropTemplate")
    pbg:SetSize(38, 14); pbg:SetPoint("TOP", pin, "BOTTOM", 0, -1)
    T.PaintBackdrop(pbg, PIN_PRICE_BG, T.PALETTE.voidPurpleLight)
    local pSpec = pbg:CreateTexture(nil, "OVERLAY", nil, 1)
    if T.SetSolid then T.SetSolid(pSpec, { 0.85, 0.72, 1.0, 0.28 }) end
    pSpec:SetPoint("TOPLEFT", pbg, "TOPLEFT", 1, -1); pSpec:SetPoint("TOPRIGHT", pbg, "TOPRIGHT", -1, -1); pSpec:SetHeight(1)
    pShadow:SetPoint("TOPLEFT", pbg, "TOPLEFT", 1, -1); pShadow:SetPoint("BOTTOMRIGHT", pbg, "BOTTOMRIGHT", 1, -2)
    local ptxt = pbg:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); ptxt:SetPoint("CENTER", 0, 0)
    local bbg = CreateFrame("Frame", nil, pin, "BackdropTemplate")
    bbg:SetSize(15, 12); bbg:SetPoint("TOPRIGHT", pin, "TOPRIGHT", 5, 4)
    T.PaintBackdrop(bbg, PIN_BADGE_BG, T.PALETTE.runeLavender)
    local btxt = bbg:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); btxt:SetPoint("CENTER", 0, 0)
    pin.ring, pin.icon, pin.glow, pin.pbg, pin.ptxt, pin.bbg, pin.btxt = ring, icon, glow, pbg, ptxt, bbg, btxt
    pin._hoverGoal, pin._hoverT, pin._hoverBdHi = 0, 0, false
    pin:SetScript("OnClick", PinOnClick)
    pin:SetScript("OnEnter", PinOnEnter)
    pin:SetScript("OnLeave", PinOnLeave)
    pin:SetScript("OnHide", PinOnHide)
    pin:Hide(); QBM.pins[i] = pin
  end
  QBM.unmappedBtn = H.MakeBtn(canvas, "+0 other", 66, 18, function() OS.MainWindow.SetRideMode("qb_list") end, "subtle", "Other Locations", "Open list view for hubs outside the map.")
  QBM.unmappedBtn:SetPoint("BOTTOMRIGHT", canvas, "BOTTOMRIGHT", -6, 6); QBM.unmappedBtn:Hide()

  -- Bottom selection strip (27px compact, 2-click select-then-confirm)
  local strip = H.MakeCard(mw, 464, 27, 0, -235, T.PALETTE.bannerBg, T.PALETTE.stoneBorder)
  strip.line1 = H.MakeClip(strip, "Select a hub pin on the map", "GameFontHighlightSmall", 8, -2, nil, nil, -148)
  strip.line2 = H.MakeClip(strip, "", "GameFontDisableSmall", 8, -14, nil, nil, -148)
  strip.chips = {}
  for i = 1, 3 do
    local ch = H.MakeBtn(strip, "", 68, 14, function(self)
      if self.loc then OS.MainWindow.selectedLocationKey = self.loc.key; OS.MainWindow.RefreshRide(true) end
    end, "default", "Select Hub", "Pick this hub from cluster.")
    ch:SetPoint("TOPLEFT", strip, "TOPLEFT", 6 + (i - 1) * 71, -1); ch:Hide(); strip.chips[i] = ch
  end
  strip.moreBtn = H.MakeBtn(strip, "+0", 28, 14, function() OS.MainWindow.SetRideMode("qb_list") end, "subtle", "More Hubs", "Open list view for all hubs in this cluster.")
  strip.moreBtn:SetPoint("TOPLEFT", strip, "TOPLEFT", 219, -1); strip.moreBtn:Hide()
  strip.drvBtn = H.MakeBtn(strip, "Drivers", 52, 21, function(self) if self.loc then OS.MainWindow.OpenDriversFiltered(self.loc.name) end end, "default", "View Drivers", "Open full driver list for this hub.")
  strip.drvBtn:SetPoint("RIGHT", strip, "RIGHT", -90, 0)
  strip.actBtn = H.MakeBtn(strip, "Select", 80, 21, function(self) TriggerLocationAction(self.loc) end, "gold", "Book", "Quick Ride or normal booking.")
  strip.actBtn:SetPoint("RIGHT", strip, "RIGHT", -5, 0)
  QBM.strip, QBM.canvas = strip, canvas
  QBM.LoadOfficialMap(); mw:Hide(); QBM.mapWrap = mw

  -- Shared Empty-State "Request a Ride" Card
  local rc = H.MakeCard(ridePanel, 380, 112, 50, -184, T.PALETTE.obsidian, T.PALETTE.voidPurpleLight)
  if ridePanel.GetFrameLevel and rc.SetFrameLevel then rc:SetFrameLevel((ridePanel:GetFrameLevel() or 1) + 12) end
  rc.title = H.MakeClip(rc, "|cfff8fafcNo active summon locations yet|r", "GameFontNormal", 12, -10, nil, nil, -12)
  rc.sub = H.MakeClip(rc, "|cff94a3b8Broadcast a ride request bounty to Warlocks on your network:|r", "GameFontDisableSmall", 12, -28, nil, nil, -12)
  H.MakeLabel(rc, "Dest:", "GameFontHighlightSmall", 12, -52)
  local dBox = H.MakeBox(rc, 186, 22); dBox:SetPoint("TOPLEFT", rc, "TOPLEFT", 50, -47); dBox:SetText("Orgrimmar"); QBM.reqDestBox = dBox
  H.MakeLabel(rc, "Price:", "GameFontHighlightSmall", 246, -52)
  local pBox = H.MakeBox(rc, 80, 22); pBox:SetPoint("TOPLEFT", rc, "TOPLEFT", 288, -47); pBox:SetText("1g"); QBM.reqPriceBox = pBox

  local function SubmitBounty()
    local dest = OS.Sanitize(QBM.reqDestBox:GetText(), 40); if dest == "" then dest = "Orgrimmar" end
    local copper = OS.ParseMoney(OS.Sanitize(QBM.reqPriceBox:GetText(), 24)); if copper <= 0 then copper = 10000 end
    if QBM.reqDestBox.ClearFocus then pcall(QBM.reqDestBox.ClearFocus, QBM.reqDestBox) end
    if QBM.reqPriceBox.ClearFocus then pcall(QBM.reqPriceBox.ClearFocus, QBM.reqPriceBox) end
    if OS.Rider and OS.Rider.RequestRideBounty then
      local ok, err = OS.Rider.RequestRideBounty(dest, copper)
      if not ok and err then OS.Print("Request a Ride failed: " .. OS.Str(err, "invalid")) end
    end
    if OS.MainWindow and OS.MainWindow.RefreshRide then OS.MainWindow.RefreshRide(true) end
  end
  dBox:SetScript("OnEnterPressed", function(self) if self.ClearFocus then self:ClearFocus() end SubmitBounty() end)
  pBox:SetScript("OnEnterPressed", function(self) if self.ClearFocus then self:ClearFocus() end SubmitBounty() end)

  QBM.reqSubmitBtn = H.MakeBtn(rc, "Request a Ride", 156, 24, SubmitBounty, "primary", "Request a Ride", "Broadcast a ride bounty so nearby Warlocks can offer a summon.")
  QBM.reqSubmitBtn:SetPoint("TOPLEFT", rc, "TOPLEFT", 12, -78)
  local reqPingBtn = H.MakeBtn(rc, "Refresh", 82, 24, function()
    if OS.AdapterHost and OS.AdapterHost.PingAll then OS.AdapterHost.PingAll() end
    if OS.MainWindow and OS.MainWindow.RefreshRide then OS.MainWindow.RefreshRide(true) end
  end, "default", "Refresh Networks", "Ping active networks for drivers (20s cooldown).")
  reqPingBtn:SetPoint("LEFT", QBM.reqSubmitBtn, "RIGHT", 8, 0)

  local bbar = H.MakeCard(rc, 356, 32, 12, -110, T.PALETTE.bannerBg, T.PALETTE.voidPurpleLight)
  rc.cancelBtn = H.MakeBtn(bbar, "Cancel", 60, 20, function()
    if OS.Rider and OS.Rider.CancelRideBounty then OS.Rider.CancelRideBounty("cancel") end
    if OS.MainWindow and OS.MainWindow.RefreshRide then OS.MainWindow.RefreshRide(true) end
  end, "danger", "Cancel Request", "Cancel your active ride bounty request.")
  rc.cancelBtn:SetPoint("RIGHT", bbar, "RIGHT", -6, 0)
  rc.bountyTxt = H.MakeClip(bbar, "", "GameFontHighlightSmall", 8, nil, rc.cancelBtn, "LEFT", -6)
  bbar:Hide(); rc.bountyBar = bbar; QBM.reqCancelBtn = rc.cancelBtn; rc:Hide(); QBM.reqCard = rc
end

function QBM.SetTopOffset(y)
  local topY = OS.Num(y, -72)
  if QBM._lastTopY == topY then return end
  QBM._lastTopY = topY
  local parent = (QBM.listWrap and QBM.listWrap.GetParent) and QBM.listWrap:GetParent() or nil
  if not parent then return end
  if QBM.listWrap then QBM.listWrap:ClearAllPoints(); QBM.listWrap:SetPoint("TOPLEFT", parent, "TOPLEFT", 8, topY) end
  if QBM.mapWrap then QBM.mapWrap:ClearAllPoints(); QBM.mapWrap:SetPoint("TOPLEFT", parent, "TOPLEFT", 8, topY) end
  if QBM.reqCard then QBM.reqCard:ClearAllPoints(); QBM.reqCard:SetPoint("TOPLEFT", parent, "TOPLEFT", 50, topY - 56) end
end

function QBM.HideAll()
  QBM.hovering, QBM.dirty = false, false
  if QBM.listWrap then QBM.listWrap:Hide() end
  if QBM.listScroll then QBM.listScroll:Hide() end
  if QBM.mapWrap then QBM.mapWrap:Hide() end
  if QBM.reqCard then QBM.reqCard:Hide() end
  if QBM.pins then for i = 1, #QBM.pins do PinOnHide(QBM.pins[i]) end end
end

function QBM.Refresh(mode, filterText, maxPrice, force)
  if not QBM.built then return nil, nil end
  if mode ~= "qb_list" and mode ~= "qb_map" then QBM.HideAll(); return nil, nil end
  if not force and mode == "qb_list" and QBM.listWrap and QBM.listWrap:IsShown() and QBM.hovering and not (QBM.reqCard and QBM.reqCard:IsShown()) then
    QBM.dirty = true; return QBM.lastLoc, QBM.lastMeta
  end
  if force then QBM.dirty = false end

  local T = OS.UITheme
  local getVer = OS.AdapterHost and OS.AdapterHost.GetDriversVersion
  local ver = (type(getVer) == "function") and getVer() or nil
  local fltKey, capKey = filterText or "", maxPrice or 0
  local hour = (type(OS.CurrentHour) == "function") and OS.CurrentHour() or 0
  local faction = (type(OS.PlayerFaction) == "function") and OS.PlayerFaction() or ""
  local selfKey = (type(OS.Key) == "function" and type(OS.PlayerName) == "function") and OS.Key(OS.PlayerName()) or ""
  local cached, locs, meta, clusters, unmapped = QBM._cache, nil, nil, nil, nil
  if ver ~= nil and cached and cached.ver == ver and cached.mode == mode and cached.filter == fltKey and cached.maxPrice == capKey and cached.hour == hour and cached.faction == faction and cached.selfKey == selfKey then
    locs, meta, clusters, unmapped = cached.locs, cached.meta, cached.clusters, cached.unmapped
  else
    locs, meta = OS.Rider.GetQuickBookLocations({ filter = filterText, maxPrice = maxPrice })
    if mode == "qb_map" then
      local projX, projY = {}, {}
      for i = 1, #locs do
        local loc = locs[i]
        if type(loc.drivers) == "table" then
          for j = 1, #loc.drivers do
            local d = loc.drivers[j]
            if d and d.mapID and d.x and d.y then
              local px, py = QBM.ProjectToCroppedAzeroth(d.mapID, d.x, d.y)
              if px and py then projX[loc], projY[loc] = px, py; break end
            end
          end
        end
      end
      clusters, unmapped = QBM.ComputeClusters(locs, MAP_W, MAP_H, projX, projY)
    end
    QBM._cache = (ver ~= nil) and { ver = ver, mode = mode, filter = fltKey, maxPrice = capKey, hour = hour, faction = faction, selfKey = selfKey, locs = locs, meta = meta, clusters = clusters, unmapped = unmapped } or nil
  end

  QBM.lastMeta = meta
  local selKey, selLoc = OS.MainWindow.selectedLocationKey, nil
  for i = 1, #locs do if locs[i].key == selKey then selLoc = locs[i]; break end end
  if not selLoc and selKey then OS.MainWindow.selectedLocationKey = nil end
  QBM.lastLoc = selLoc

  local inCombat = OS.InCombat()
  if mode == "qb_list" then
    SetShown(QBM.mapWrap, false); SetShown(QBM.listWrap, true)
    local off = math.min(OS.MainWindow.qbScrollOffset or 0, math.max(0, #locs - MAX_ROWS))
    OS.MainWindow.qbScrollOffset = off
    local empty = (#locs == 0)
    if QBM.colHdrs and QBM._colHdrsShown ~= (not empty) then
      QBM._colHdrsShown = not empty
      for i = 1, #QBM.colHdrs do if empty then QBM.colHdrs[i]:Hide() else QBM.colHdrs[i]:Show() end end
    end
    if empty then RefreshRequestCard(filterText) else SetShown(QBM.reqCard, false) end
    local rowW = (QBM.listScroll and QBM.listScroll:Update(off, MAX_ROWS, #locs)) and 452 or 464
    for i = 1, MAX_ROWS do
      local row, loc = QBM.rows[i], locs[off + i]
      if loc then
        if row._lastW ~= rowW then row._lastW = rowW; row:SetWidth(rowW) end
        local rgba, hex = TierColor(loc)
        local isSel = (loc.key == selKey)
        local bg = isSel and T.PALETTE.cardSelected or T.PALETTE.cardBg
        local bd = (isSel or loc.qrAvailable) and rgba or T.PALETTE.stoneBorder
        if row._lastBg ~= bg or row._lastBd ~= bd then row._lastBg, row._lastBd = bg, bd; T.PaintBackdrop(row, bg, bd) end
        if row._lastLoc ~= loc or row._lastCombat ~= inCombat then
          row.loc, row._lastLoc, row._lastCombat = loc, loc, inCombat
          if row._lastDot ~= rgba then row._lastDot = rgba; T.SetSolid(row.dot, rgba) end
          SetTxt(row.nameTxt, "|cfff8fafc" .. OS.TruncUtf8(loc.name, 22) .. "|r")
          SetTxt(row.availTxt, AvailText(loc))
          SetTxt(row.priceTxt, hex .. OS.FormatMoney(loc.displayPrice) .. "|r")
          local bLbl, bVar, bEn = ActionButtonSpec(loc)
          row.actBtn.loc = loc
          SetBtn(row.actBtn, bLbl, (inCombat and (loc.qrAvailable or loc.canBookNormal)) and "subtle" or bVar, bEn, T)
        end
        SetShown(row, true)
      else row.loc, row._lastLoc = nil, nil; SetShown(row, false) end
    end
    local rem = #locs - (off + MAX_ROWS)
    local activeB = (OS.Rider and OS.Rider.GetRideBounty) and OS.Rider.GetRideBounty() or nil
    local footStr = empty and ""
      or (rem > 0 and ("+" .. rem .. " more (scroll wheel)")
      or (activeB and ("|cfffbbf24" .. ActiveBountyText(activeB) .. "|r")
      or (meta.totalLocations .. " active locations · " .. meta.qrLocations .. " Quick Ride")))
    SetTxt(QBM.footerTxt, footStr)
  elseif mode == "qb_map" then
    SetShown(QBM.listWrap, false); SetShown(QBM.mapWrap, true)
    if not QBM.officialMapLoaded and not QBM.officialMapAttempted then QBM.officialMapAttempted = true; QBM.LoadOfficialMap() end
    if #locs == 0 then RefreshRequestCard(filterText) else SetShown(QBM.reqCard, false) end

    local matchedCluster = nil
    for i = 1, MAX_PINS do
      local pin, c = QBM.pins[i], clusters[i]
      if c then
        local isSel = false
        for j = 1, #c.locations do if c.locations[j].key == selKey then isSel = true; matchedCluster = c; break end end
        local sameCluster = (pin._lastCluster == c)
        if not (sameCluster and pin._lastIsSel == isSel and pin:IsShown()) then
          pin.cluster, pin._lastCluster, pin._lastIsSel = c, c, isSel
          local p = c.primary
          local rgba, hex = TierColor(p)
          local sz = isSel and 26 or 22
          if pin._baseSz ~= sz then
            pin._baseSz = sz; pin:SetSize(sz, sz)
            local t = pin._hoverT or 0
            local icSz = (sz - 4) * (1 + t * 0.18)
            pin.icon:SetSize(icSz, icSz)
            if t > 0 then pin.glow:SetSize((sz + 14) + t * 14, (sz + 14) + t * 14) end
          end
          local bdColor = isSel and T.PALETTE.runeLavender or rgba
          if pin._lastRingBd ~= bdColor then pin._lastRingBd = bdColor; T.PaintBackdrop(pin.ring, PIN_RING_BG, bdColor) end
          pin._pbgBorder = bdColor
          if not pin._hoverBdHi and pin._lastPbgBd ~= bdColor then pin._lastPbgBd = bdColor; T.PaintBackdrop(pin.pbg, PIN_PRICE_BG, bdColor) end
          if not sameCluster then
            if pin._lastX ~= c.x or pin._lastY ~= c.y then
              pin._lastX, pin._lastY = c.x, c.y; pin:ClearAllPoints(); pin:SetPoint("CENTER", QBM.canvas, "TOPLEFT", c.x, -c.y)
            end
            local pStr = CompactMoney(p.displayPrice)
            local pDisp = hex .. pStr .. "|r"
            if pin._lastPriceTxt ~= pDisp then
              pin._lastPriceTxt = pDisp; pin.ptxt:SetText(pDisp); pin.pbg:SetWidth(math.max(30, math.min(58, #pStr * 6 + 12)))
            end
            local cCount = #c.locations
            if pin._lastClusterCount ~= cCount then
              pin._lastClusterCount = cCount
              if cCount > 1 then pin.btxt:SetText(tostring(cCount)); pin.bbg:Show() else pin.bbg:Hide() end
            end
          end
          SetShown(pin, true)
        end
      else pin.cluster, pin._lastCluster, pin._lastIsSel = nil, nil, nil; PinOnHide(pin); SetShown(pin, false) end
    end
    local unmCount = #unmapped
    if QBM._lastUnmappedCount ~= unmCount then
      QBM._lastUnmappedCount = unmCount
      if unmCount > 0 then SetTxt(QBM.unmappedBtn.text, "+" .. unmCount .. " other"); QBM.unmappedBtn:Show() else QBM.unmappedBtn:Hide() end
    end

    local st = QBM.strip
    local showCluster = matchedCluster and #matchedCluster.locations > 1
    if showCluster then
      SetShown(st.line1, false)
      for i = 1, 3 do
        local cl, ch = matchedCluster.locations[i], st.chips[i]
        if cl then
          ch.loc = cl
          SetBtn(ch, ShortHub(cl.name) .. " " .. CompactMoney(cl.displayPrice), (cl.key == selKey) and (cl.qrAvailable and "gold" or "blue") or "default", nil, T)
          SetShown(ch, true)
        else ch.loc = nil; SetShown(ch, false) end
      end
      if #matchedCluster.locations > 3 then SetTxt(st.moreBtn.text, "+" .. (#matchedCluster.locations - 3)); SetShown(st.moreBtn, true)
      else SetShown(st.moreBtn, false) end
      SetTxt(st.line2, selLoc and (selLoc.qrAvailable and ("|cfffbbf24QR " .. OS.FormatMoney(selLoc.qrPrice) .. " · " .. selLoc.qrCount .. " open|r") or ("|cff38bdf8Normal · " .. OS.FormatMoney(selLoc.displayPrice) .. "|r")) or "Pick a hub chip above")
    else
      for i = 1, 3 do SetShown(st.chips[i], false) end
      SetShown(st.moreBtn, false); SetShown(st.line1, true)
      if selLoc then
        SetTxt(st.line1, selLoc.name .. " · " .. OS.FormatMoney(selLoc.displayPrice))
        SetTxt(st.line2, selLoc.qrAvailable and ("|cfffbbf24Quick Ride · " .. selLoc.qrCount .. " open|r") or ("|cff38bdf8" .. (selLoc.canBookNormal and "Normal list" or "Unavailable for instant book") .. "|r"))
      else
        local activeB = (OS.Rider and OS.Rider.GetRideBounty) and OS.Rider.GetRideBounty() or nil
        SetTxt(st.line1, #locs > 0 and "Click a hub pin to select" or "No active locations yet")
        SetTxt(st.line2, activeB and ("|cfffbbf24" .. ActiveBountyText(activeB) .. "|r") or (#locs > 0 and "" or "Use Request a Ride above"))
      end
    end
    st.drvBtn.loc, st.actBtn.loc = selLoc, selLoc
    if selLoc then
      local bLbl, bVar, bEn = ActionButtonSpec(selLoc)
      SetBtn(st.actBtn, bLbl, (inCombat and (selLoc.qrAvailable or selLoc.canBookNormal)) and "subtle" or bVar, bEn, T)
      SetShown(st.drvBtn, true)
    else
      SetBtn(st.actBtn, "Select pin", "subtle", false, T); SetShown(st.drvBtn, false)
    end
  end
  return selLoc, meta
end
