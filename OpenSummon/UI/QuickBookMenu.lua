local _, OS = ...
local QBM = {
  built = false, hovering = false, dirty = false, mapTiles = {},
  officialMapLoaded = false, officialMapAttempted = false, lastPrefillFilter = "",
  mapZoom = 1, panX = 0, panY = 0, clusterPopOpen = false, _lastTileZoom = 1, _lastClusters = nil,
}
OS.QuickBookMenu = QBM

local floor, min, max, ceil, sqrt = math.floor, math.min, math.max, math.ceil, math.sqrt
local IsSec, Num, Str, FmtMoney, Trunc = OS.IsSecret, OS.Num, OS.Str, OS.FormatMoney, OS.TruncUtf8
local MAP_W, MAP_H, AZEROTH_MAP_ID = 462, 231, 947
local CROP_U0, CROP_U1, CROP_V0, CROP_V1 = 0.06, 0.94, 0.10, 0.88
local CROP_UW, CROP_VH = CROP_U1 - CROP_U0, CROP_V1 - CROP_V0
local R_MERGE, R_NUDGE, MAX_NUDGE, MAX_PINS, MAX_ROWS = 22, 34, 6, 32, 7
local MAX_CLUSTER_ROWS, MIN_ZOOM, MAX_ZOOM, ZOOM_STEP = 6, 1, 3.5, 0.5
local TIER_GOLD, TIER_BLUE = { 0.984, 0.749, 0.141, 1.0 }, { 0.220, 0.741, 0.973, 1.0 }
local TIER_AMBER, TIER_SLATE = { 0.961, 0.620, 0.043, 1.0 }, { 0.580, 0.639, 0.722, 1.0 }
local PIN_RING_BG, PIN_PRICE_BG = { 0.05, 0.06, 0.09, 0.95 }, { 0.067, 0.078, 0.125, 0.96 }
local PIN_BADGE_BG, PIN_HOVER_BD = { 0.310, 0.145, 0.620, 0.96 }, { 0.88, 0.66, 1.0, 1.0 }
local TL, TR, BR, RT, CT, BT = "TOPLEFT", "TOPRIGHT", "BOTTOMRIGHT", "RIGHT", "CENTER", "BackdropTemplate"
local F_DIS, F_HLS = "GameFontDisableSmall", "GameFontHighlightSmall"
local PROJ_CACHE_MAX, projCache, projCacheSize, scratchVec = 512, {}, 0, nil
local function InvalidateDataCache() QBM._cache = nil end
if type(OS.On) == "function" then
  for _, ev in ipairs({ "DRIVERS_CHANGED", "RIDER_CHANGED", "BLOCKLIST_CHANGED", "TESTMODE_CHANGED", "DB_READY" }) do OS.On(ev, InvalidateDataCache) end
end

local SetShown, HasFocusSafe
local function SetTxt(fs, s) if fs._t ~= s then fs._t = s; fs:SetText(s) end end
local function SetBtn(b, lbl, var, en, T)
  SetTxt(b.text, lbl)
  if var and b._v ~= var then b._v = var; T.ApplyButtonStyle(b, var) end
  if en ~= nil and b._e ~= en then b._e = en; if b.SetEnabled then b:SetEnabled(en) end end
end
local function RefreshRide(f) if OS.MainWindow and OS.MainWindow.RefreshRide then OS.MainWindow.RefreshRide(f) end end
local function OpenDrivers(n) if OS.MainWindow and OS.MainWindow.OpenDriversFiltered then OS.MainWindow.OpenDriversFiltered(n) end end
local function SelectLoc(loc) if loc then OS.MainWindow.selectedLocationKey = loc.key; RefreshRide(true) end end
local function GetBounty() return (OS.Rider and OS.Rider.GetRideBounty) and OS.Rider.GetRideBounty() or nil end
local function EnterList() QBM.hovering = true end
local function FlushHoverDirty()
  QBM.hovering = false
  if QBM.dirty then QBM.dirty = false; RefreshRide() end
end
local function CheckLeaveList()
  if not (QBM.listWrap and QBM.listWrap.IsMouseOver and QBM.listWrap:IsMouseOver()) then FlushHoverDirty() end
end
local function HideOwnedTip(owner)
  local gt = _G.GameTooltip
  if gt and type(gt.IsOwned) == "function" then
    local ok, own = pcall(gt.IsOwned, gt, owner)
    if ok and not IsSec(own) and own then gt:Hide() end
  end
end
local function TierColor(loc)
  if loc and loc.qrAvailable then return TIER_GOLD, "|cfffbbf24" end
  if loc and loc.canBookNormal then return TIER_BLUE, "|cff38bdf8" end
  if loc and loc.normalWinTier == 3 then return TIER_AMBER, "|cfff59e0b" end
  return TIER_SLATE, "|cff94a3b8"
end
local function QrZero(loc) return (loc.qrAvailable or loc.qrIsFree) and "Free" or nil end
local function CompactMoney(copper, zeroLabel)
  local c = floor(Num(copper, 0))
  if c <= 0 then return zeroLabel or "Ask" end
  local g, s = floor(c / 10000), floor((c % 10000) / 100)
  if g > 0 and s > 0 then return g .. "g" .. s .. "s" end
  if g > 0 then return g .. "g" end
  return s > 0 and (s .. "s") or (c .. "c")
end
local function Clamp(v, lo, hi) if v < lo then return lo elseif v > hi then return hi end return v end
local function PosNum(v) return not IsSec(v) and type(v) == "number" and v > 0 end
local function ValidUnitXY(a, b)
  return type(a) == "number" and type(b) == "number" and a == a and b == b and a >= 0 and a <= 1 and b >= 0 and b <= 1 and not (a == 0 and b == 0)
end
local function CacheProj(k, v)
  if projCacheSize >= PROJ_CACHE_MAX then projCache = {}; projCacheSize = 0 end
  projCache[k] = v; projCacheSize = projCacheSize + 1
end
local function GetPosVec(x, y)
  if type(CreateVector2D) == "function" then
    if not scratchVec or type(scratchVec.SetXY) ~= "function" then scratchVec = CreateVector2D(x, y) else scratchVec:SetXY(x, y) end
    return scratchVec
  end
  if not scratchVec then scratchVec = { x = x, y = y, GetXY = function(s) return s.x, s.y end } else scratchVec.x, scratchVec.y = x, y end
  return scratchVec
end

function QBM.ProjectToCroppedAzeroth(mapID, x, y)
  if IsSec(mapID) or IsSec(x) or IsSec(y) then return nil, nil end
  local mid = floor(Num(mapID, 0))
  if mid <= 0 or not ValidUnitXY(x, y) then return nil, nil end
  local u, v, pkey = nil, nil, nil
  if mid == AZEROTH_MAP_ID then u, v = x, y
  else
    pkey = (mid * 1001 + floor(x * 1000)) * 1001 + floor(y * 1000)
    local cached = projCache[pkey]
    if cached ~= nil then if cached == false then return nil, nil end return cached[1], cached[2] end
    local M = C_Map
    if type(M) ~= "table" or type(M.GetWorldPosFromMapPos) ~= "function" or type(M.GetMapPosFromWorldPos) ~= "function" then return nil, nil end
    local ok1, contID, worldPos = pcall(M.GetWorldPosFromMapPos, mid, GetPosVec(x, y))
    if not ok1 or IsSec(contID) or IsSec(worldPos) then return nil, nil end
    if not contID or not worldPos then CacheProj(pkey, false); return nil, nil end
    local ok2, _, outPos = pcall(M.GetMapPosFromWorldPos, contID, worldPos, AZEROTH_MAP_ID)
    if not ok2 or IsSec(outPos) then return nil, nil end
    if type(outPos) ~= "table" or type(outPos.GetXY) ~= "function" then CacheProj(pkey, false); return nil, nil end
    local okXY, ox, oy = pcall(outPos.GetXY, outPos)
    if not okXY or IsSec(ox) or IsSec(oy) then return nil, nil end
    if not ValidUnitXY(ox, oy) then CacheProj(pkey, false); return nil, nil end
    u, v = ox, oy
  end
  local cx, cy = (u - CROP_U0) / CROP_UW, (v - CROP_V0) / CROP_VH
  if cx < -0.05 or cx > 1.05 or cy < -0.05 or cy > 1.05 then
    if pkey then CacheProj(pkey, false) end
    return nil, nil
  end
  cx, cy = Clamp(cx, 0.02, 0.98), Clamp(cy, 0.02, 0.98)
  if pkey then CacheProj(pkey, { cx, cy }) end
  return cx, cy
end

function QBM.ComputeClusters(locations, mapW, mapH, projX, projY)
  local w, h, clusters, unmapped, rMergeSq = mapW or MAP_W, mapH or MAP_H, {}, {}, R_MERGE * R_MERGE
  for i = 1, #(locations or {}) do
    local loc = locations[i]
    local ax = (projX and projX[loc] ~= nil) and projX[loc] or loc.ax
    local ay = (projY and projY[loc] ~= nil) and projY[loc] or loc.ay
    if ax == nil or ay == nil then unmapped[#unmapped + 1] = loc
    else
      local lx, ly, hit = ax * w, ay * h, nil
      for j = 1, #clusters do
        local c = clusters[j]; local dx, dy = lx - c.seedX, ly - c.seedY
        if (dx * dx + dy * dy) <= rMergeSq then hit = c; break end
      end
      if hit then hit.locations[#hit.locations + 1] = loc
      elseif #clusters < MAX_PINS then clusters[#clusters + 1] = { seedX = lx, seedY = ly, x = lx, y = ly, primary = loc, locations = { loc } }
      else unmapped[#unmapped + 1] = loc end
    end
  end
  for i = 1, #clusters do
    for j = i + 1, #clusters do
      local a, b = clusters[i], clusters[j]
      local dx, dy = b.x - a.x, b.y - a.y
      local dist = sqrt(dx * dx + dy * dy)
      if dist > 0.01 and dist < R_NUDGE then
        local push, ux, uy = min(MAX_NUDGE, (R_NUDGE - dist) * 0.5), dx / dist, dy / dist
        a.x, a.y, b.x, b.y = a.x - ux * push, a.y - uy * push, b.x + ux * push, b.y + uy * push
      end
    end
  end
  local padL, padR, padT, padB = 28, 28, 18, 27
  for i = 1, #clusters do
    local c = clusters[i]
    c.x = Clamp(c.x, padL, max(padL, w - padR))
    c.y = Clamp(c.y, padT, max(padT, h - padB))
  end
  return clusters, unmapped
end

local function ApplyMapViewport()
  if not QBM.canvas or not QBM.tileHost then return end
  local z = Clamp(QBM.mapZoom or 1, MIN_ZOOM, MAX_ZOOM)
  QBM.mapZoom = z
  QBM.panX = Clamp(QBM.panX or 0, 0, max(0, MAP_W * (z - 1)))
  QBM.panY = Clamp(QBM.panY or 0, 0, max(0, MAP_H * (z - 1)))
  QBM.tileHost:SetSize(MAP_W * z, MAP_H * z)
  QBM.tileHost:ClearAllPoints()
  QBM.tileHost:SetPoint(TL, QBM.canvas, TL, -QBM.panX, QBM.panY)
  if QBM._lastTileZoom ~= z then
    QBM._lastTileZoom = z
    for i = 1, #QBM.mapTiles do
      local t = QBM.mapTiles[i]
      if t and t._x0 ~= nil and t:IsShown() then
        t:ClearAllPoints()
        t:SetPoint(TL, QBM.tileHost, TL, t._x0 * z, -t._y0 * z)
        t:SetSize(t._w0 * z, t._h0 * z)
      end
    end
  end
  if QBM.fallbackLabels then
    local showLbl = (not QBM.officialMapLoaded) and (z <= MIN_ZOOM + 0.01)
    for i = 1, #QBM.fallbackLabels do SetShown(QBM.fallbackLabels[i], showLbl) end
  end
  if QBM.zoomInBtn and QBM.zoomInBtn.SetEnabled then QBM.zoomInBtn:SetEnabled(z < MAX_ZOOM - 0.01) end
  if QBM.zoomOutBtn and QBM.zoomOutBtn.SetEnabled then QBM.zoomOutBtn:SetEnabled(z > MIN_ZOOM + 0.01) end
  if QBM.zoomResetBtn then
    local zoomed = z > MIN_ZOOM + 0.01
    if zoomed then SetTxt(QBM.zoomResetBtn.text, string.format("%.1fx", z)) else SetTxt(QBM.zoomResetBtn.text, "1x") end
    SetShown(QBM.zoomResetBtn, zoomed)
  end
end

local function CursorInCanvas()
  if type(GetCursorPosition) ~= "function" or not QBM.canvas then return nil, nil end
  local cx, cy = GetCursorPosition()
  local sc = (QBM.canvas.GetEffectiveScale and QBM.canvas:GetEffectiveScale()) or 1
  if type(cx) ~= "number" or type(cy) ~= "number" or not sc or sc <= 0 then return nil, nil end
  cx, cy = cx / sc, cy / sc
  return cx, cy
end

local function CanvasFocusFromCursor()
  local cx, cy = CursorInCanvas()
  if not cx or not QBM.canvas.GetLeft or not QBM.canvas.GetTop then return MAP_W * 0.5, MAP_H * 0.5 end
  local l, t = QBM.canvas:GetLeft(), QBM.canvas:GetTop()
  if type(l) ~= "number" or type(t) ~= "number" then return MAP_W * 0.5, MAP_H * 0.5 end
  return Clamp(cx - l, 0, MAP_W), Clamp(t - cy, 0, MAP_H)
end

local function DefaultZoomFocus()
  local MW = OS.MainWindow
  local selKey = MW and MW.selectedLocationKey
  if selKey and QBM._lastClusters then
    for i = 1, #QBM._lastClusters do
      local c = QBM._lastClusters[i]
      for j = 1, #c.locations do
        if c.locations[j].key == selKey then
          local vx, vy = c.x - (QBM.panX or 0), c.y - (QBM.panY or 0)
          if vx >= 0 and vx <= MAP_W and vy >= 0 and vy <= MAP_H then return vx, vy end
        end
      end
    end
  end
  return MAP_W * 0.5, MAP_H * 0.5
end

function QBM.CloseClusterPicker()
  QBM.clusterPopOpen = false
  if QBM.clusterPop then QBM.clusterPop:Hide() end
end

local PinOnHide
local function RepositionVisiblePins()
  if not QBM.pins or not QBM.canvas then return end
  local px, py = QBM.panX or 0, QBM.panY or 0
  for i = 1, MAX_PINS do
    local pin = QBM.pins[i]
    local c = pin and pin.cluster
    if c then
      local vx, vy = c.x - px, c.y - py
      if vx >= -28 and vx <= MAP_W + 28 and vy >= -28 and vy <= MAP_H + 28 then
        if pin._lastX ~= vx or pin._lastY ~= vy then
          pin._lastX, pin._lastY = vx, vy
          pin:ClearAllPoints()
          pin:SetPoint(CT, QBM.canvas, TL, vx, -vy)
        end
        SetShown(pin, true)
      else
        if PinOnHide then PinOnHide(pin) end
        SetShown(pin, false)
      end
    end
  end
end

function QBM.SetMapZoom(newZoom, focusX, focusY)
  local oldZ = Clamp(QBM.mapZoom or 1, MIN_ZOOM, MAX_ZOOM)
  local nz = Clamp(Num(newZoom, 1), MIN_ZOOM, MAX_ZOOM)
  if nz <= MIN_ZOOM + 0.01 then nz = MIN_ZOOM end
  local fx, fy
  if type(focusX) == "number" and type(focusY) == "number" then fx, fy = Clamp(focusX, 0, MAP_W), Clamp(focusY, 0, MAP_H)
  else fx, fy = DefaultZoomFocus() end
  local mapX = ((QBM.panX or 0) + fx) / oldZ
  local mapY = ((QBM.panY or 0) + fy) / oldZ
  QBM.mapZoom = nz
  if nz <= MIN_ZOOM then
    QBM.panX, QBM.panY = 0, 0
  else
    QBM.panX = Clamp(mapX * nz - fx, 0, max(0, MAP_W * (nz - 1)))
    QBM.panY = Clamp(mapY * nz - fy, 0, max(0, MAP_H * (nz - 1)))
  end
  if nz ~= oldZ then QBM.CloseClusterPicker() end
  ApplyMapViewport()
  if QBM.mapWrap and QBM.mapWrap:IsShown() then RefreshRide(true) end
end

function QBM.ZoomBy(delta, focusX, focusY)
  QBM.SetMapZoom((QBM.mapZoom or 1) + Num(delta, 0), focusX, focusY)
end

function QBM.PanBy(dx, dy)
  local z = QBM.mapZoom or 1
  if z <= MIN_ZOOM + 0.01 then return end
  QBM.panX = Clamp((QBM.panX or 0) + Num(dx, 0), 0, max(0, MAP_W * (z - 1)))
  QBM.panY = Clamp((QBM.panY or 0) + Num(dy, 0), 0, max(0, MAP_H * (z - 1)))
  ApplyMapViewport()
  RepositionVisiblePins()
end

function QBM.ResetMapZoom()
  QBM.SetMapZoom(1)
end

function QBM.LoadOfficialMap()
  if not QBM.canvas then return false end
  local okLoad, used, M = false, 0, C_Map
  if type(M) == "table" and type(M.GetMapArtLayers) == "function" and type(M.GetMapArtLayerTextures) == "function" then
    local okL, layers = pcall(M.GetMapArtLayers, AZEROTH_MAP_ID)
    if okL and not IsSec(layers) and type(layers) == "table" and not IsSec(layers[1]) and type(layers[1]) == "table" then
      local l = layers[1]
      local lW, lH, tW, tH = l.layerWidth, l.layerHeight, l.tileWidth, l.tileHeight
      if PosNum(lW) and PosNum(lH) and PosNum(tW) and PosNum(tH) then
        local okT, textures = pcall(M.GetMapArtLayerTextures, AZEROTH_MAP_ID, 1)
        if okT and not IsSec(textures) and type(textures) == "table" and #textures > 0 then
          local cols, rows = ceil(lW / tW), ceil(lH / tH)
          if cols > 0 and rows > 0 and (cols * rows) <= 64 then
            local px0, py0, sX, sY, host = CROP_U0 * lW, CROP_V0 * lH, MAP_W / (CROP_UW * lW), MAP_H / (CROP_VH * lH), QBM.tileHost or QBM.canvas
            for r = 1, rows do
              for c = 1, cols do
                local texId = textures[(r - 1) * cols + c]
                if not IsSec(texId) and (type(texId) == "number" or (type(texId) == "string" and texId ~= "")) then
                  local x0, y0 = ((c - 1) * tW - px0) * sX, ((r - 1) * tH - py0) * sY
                  local x1, y1 = x0 + tW * sX, y0 + tH * sY
                  local cx0, cy0, cx1, cy1 = max(0, x0), max(0, y0), min(MAP_W, x1), min(MAP_H, y1)
                  if cx1 > cx0 + 0.01 and cy1 > cy0 + 0.01 then
                    used = used + 1
                    local t = QBM.mapTiles[used] or host:CreateTexture(nil, "BACKGROUND", nil, 0)
                    QBM.mapTiles[used] = t
                    t:SetTexture(texId); t:ClearAllPoints()
                    t._x0, t._y0, t._w0, t._h0 = cx0, cy0, cx1 - cx0, cy1 - cy0
                    t:SetPoint(TL, host, TL, cx0, -cy0); t:SetSize(t._w0, t._h0)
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
  QBM.officialMapLoaded = okLoad
  SetShown(QBM.fallbackMapTex, not okLoad)
  QBM._lastTileZoom = nil
  ApplyMapViewport()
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
  elseif loc.normalWinTier == 3 then OpenDrivers(loc.name)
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
local function ApplyActBtn(btn, loc, inCombat, T)
  local bLbl, bVar, bEn = ActionButtonSpec(loc)
  btn.loc = loc
  SetBtn(btn, bLbl, (inCombat and (loc.qrAvailable or loc.canBookNormal)) and "subtle" or bVar, bEn, T)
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
  if type(mins) ~= "number" or IsSec(mins) then
    local nowE, exp = OS.Epoch(), Num(b.expiresAt, 0)
    mins = max(1, ceil(((exp > 0) and (exp - nowE) or (1800 - max(0, nowE - Num(b.at, nowE)))) / 60))
  end
  return "Requested " .. Trunc(Str(b.place, "Destination"), 22) .. " for " .. FmtMoney(Num(b.copper, 10000)) .. " (" .. max(1, floor(Num(mins, 1))) .. "m left)"
end
local function ShowLocTooltip(owner, loc, cluster)
  local gt = _G.GameTooltip
  if not gt or not loc then return end
  gt:SetOwner(owner, "ANCHOR_TOP")
  if cluster and #cluster.locations > 1 then
    gt:AddLine("Hub Cluster (" .. #cluster.locations .. " places)", 0.753, 0.518, 0.988)
    for i = 1, min(6, #cluster.locations) do
      local cl = cluster.locations[i]
      local tag = cl.qrAvailable and ("QR " .. FmtMoney(cl.qrPrice, "Free") .. " x" .. cl.qrCount)
        or (cl.canBookNormal and ("Normal " .. FmtMoney(cl.normalBookPrice)) or "Unavailable")
      gt:AddLine(cl.name .. " · " .. tag, 0.92, 0.94, 0.98)
    end
    gt:AddLine("Click to pick hub · Right-click for drivers", 0.659, 0.333, 0.969)
  else
    gt:AddLine(loc.name, 1, 1, 1)
    if loc.qrAvailable then gt:AddLine("Quick Ride: " .. FmtMoney(loc.qrPrice, "Free") .. " (" .. loc.qrCount .. " open)", 0.984, 0.749, 0.141)
    else gt:AddLine("No Quick Ride available", 0.580, 0.639, 0.722) end
    if loc.normalTopDriver then gt:AddLine("Normal list: " .. FmtMoney(loc.normalBookPrice) .. " (" .. loc.openBookableCount .. " open)", 0.220, 0.741, 0.973) end
    local qrZero = QrZero(loc)
    for i = 1, min(4, #(loc.drivers or {})) do
      local d = loc.drivers[i]
      gt:AddLine("  " .. Str(d.name, "?") .. " · " .. FmtMoney(loc.qrAvailable and loc.qrPrice or d.price, qrZero) .. " · Q:" .. Num(d.queue, 0), 0.85, 0.88, 0.94)
    end
    gt:AddLine("Click to select · Right-click for drivers", 0.659, 0.333, 0.969)
  end
  gt:Show()
end
local function RefreshRequestCard(filterText)
  local card, db, pb = QBM.reqCard, QBM.reqDestBox, QBM.reqPriceBox
  if not card then return end
  local flt = OS.Sanitize(filterText, 40)
  SetTxt(card.title, flt ~= "" and ("|cfff8fafcNo drivers for \"" .. Trunc(flt, 22) .. "\"|r") or "|cfff8fafcNo active summon locations yet|r")
  if not HasFocusSafe(db) then
    if flt ~= "" and flt ~= QBM.lastPrefillFilter then db:SetText(flt); QBM.lastPrefillFilter = flt
    elseif (db:GetText() or "") == "" then db:SetText(flt ~= "" and flt or "Orgrimmar"); QBM.lastPrefillFilter = flt
    elseif flt == "" and QBM.lastPrefillFilter ~= "" then
      if db:GetText() == QBM.lastPrefillFilter then db:SetText("Orgrimmar") end
      QBM.lastPrefillFilter = ""
    end
  end
  if not HasFocusSafe(pb) and (pb:GetText() or "") == "" then pb:SetText("1g") end
  local bounty = GetBounty()
  local h = bounty and 152 or 112
  if bounty then SetTxt(card.bountyTxt, "|cffc084fc" .. ActiveBountyText(bounty) .. "|r"); SetShown(card.bountyBar, true)
  else SetShown(card.bountyBar, false) end
  if card._lastH ~= h then card._lastH = h; card:SetHeight(h) end
  SetShown(card, true)
end
local function ApplyPinHover(pin, t)
  local T, baseSz = OS.UITheme, pin._baseSz or 22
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
  local step = ((type(elapsed) == "number" and elapsed > 0 and elapsed < 0.25) and elapsed or 0.016) / 0.12
  if self._hoverGoal > self._hoverT then self._hoverT = min(1, self._hoverT + step)
  elseif self._hoverGoal < self._hoverT then self._hoverT = max(0, self._hoverT - step) end
  ApplyPinHover(self, self._hoverT)
  if self._hoverT == self._hoverGoal then self:SetScript("OnUpdate", nil) end
end
local function PinOnClick(self, mb)
  if not self.cluster then return end
  if mb == "RightButton" then OpenDrivers(self.cluster.primary.name); return end
  if #self.cluster.locations > 1 then
    QBM.clusterPopOpen = true
    local curKey, hasCur = OS.MainWindow.selectedLocationKey, false
    for i = 1, #self.cluster.locations do
      if self.cluster.locations[i].key == curKey then hasCur = true; break end
    end
    if hasCur then RefreshRide(true) else SelectLoc(self.cluster.primary) end
  else
    QBM.CloseClusterPicker()
    SelectLoc(self.cluster.primary)
  end
end
local function PinOnEnter(self)
  self._hoverGoal = 1; if self.SetScript then self:SetScript("OnUpdate", StepPinHover) end
  if self.cluster then ShowLocTooltip(self, self.cluster.primary, self.cluster) end
end
local function PinOnLeave(self)
  self._hoverGoal = 0; if self.SetScript then self:SetScript("OnUpdate", StepPinHover) end
  if _G.GameTooltip then _G.GameTooltip:Hide() end
end
PinOnHide = function(self)
  if self._hoverGoal ~= 0 or self._hoverT ~= 0 or self._hoverBdHi then
    self._hoverGoal, self._hoverT = 0, 0
    if self.SetScript then self:SetScript("OnUpdate", nil) end
    ApplyPinHover(self, 0)
  end
  HideOwnedTip(self)
end
local function ActBtnClick(self) TriggerLocationAction(self.loc) end
local function DrvBtnClick(self) if self.loc then OpenDrivers(self.loc.name) end end
local function OpenListMode() QBM.CloseClusterPicker(); OS.MainWindow.SetRideMode("qb_list") end
local function ClusterRowClick(self, mb)
  if not self.loc then return end
  if mb == "RightButton" then OpenDrivers(self.loc.name) else SelectLoc(self.loc) end
end
local function ClusterRowEnter(self)
  if self.hl then self.hl:Show() end
  if self.loc then ShowLocTooltip(self, self.loc, nil) end
end
local function ClusterRowLeave(self)
  if self.hl then self.hl:Hide() end
  if _G.GameTooltip then _G.GameTooltip:Hide() end
end
local function ClusterRowHide(self)
  if self.hl then self.hl:Hide() end
  HideOwnedTip(self)
end
local function RowOnClick(self, mb)
  if not self.loc then return end
  if mb == "RightButton" then OpenDrivers(self.loc.name) else SelectLoc(self.loc) end
end
local function RowOnEnter(self) QBM.hovering = true; ShowLocTooltip(self, self.loc, nil) end
local function RowOnLeave() if _G.GameTooltip then _G.GameTooltip:Hide() end CheckLeaveList() end
local function AnchorFill(f, p) f:SetPoint(TL, p, TL, 0, 0); f:SetPoint(BR, p, BR, 0, 0) end

function QBM.Build(ridePanel)
  if QBM.built or type(CreateFrame) ~= "function" then return end
  local H, T, CF = OS.MainWindow and OS.MainWindow.Helpers, OS.UITheme, CreateFrame
  if not H or not T then return end
  local Pal = T.PALETTE
  SetShown, HasFocusSafe, QBM.built = H.SetShown, H.HasFocusSafe, true

  local lw = CF("Frame", nil, ridePanel)
  lw:SetSize(464, 262); lw:SetPoint(TL, ridePanel, TL, 8, -72); lw:EnableMouse(true)
  if lw.EnableMouseWheel then lw:EnableMouseWheel(true) end
  lw:SetScript("OnEnter", EnterList)
  lw:SetScript("OnLeave", CheckLeaveList)
  lw:SetScript("OnHide", function() QBM.hovering, QBM.dirty = false, false end)
  lw:SetScript("OnMouseWheel", function(_, d) OS.MainWindow.qbScrollOffset = max(0, (OS.MainWindow.qbScrollOffset or 0) - (d or 0)); RefreshRide(true) end)
  QBM.colHdrs = {
    H.MakeLabel(lw, "|cff94a3b8Destination|r", F_DIS, 24, -1),
    H.MakeLabel(lw, "|cff94a3b8Availability|r", F_DIS, 184, -1),
    H.MakeLabel(lw, "|cff94a3b8Fair Price|r", F_DIS, 296, -1),
    H.MakeLabel(lw, "|cff94a3b8Action|r", F_DIS, 392, -1),
  }

  QBM.rows = {}
  for i = 1, MAX_ROWS do
    local row = CF("Button", nil, lw, BT)
    row:SetSize(464, 30); row:SetPoint(TL, lw, TL, 0, -16 - (i - 1) * 33)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp"); T.ApplyCard(row, false)
    local dot = row:CreateTexture(nil, "OVERLAY"); dot:SetSize(8, 8); dot:SetPoint("LEFT", row, "LEFT", 9, 0); row.dot = dot
    row.actBtn = H.MakeBtn(row, "Book", 80, 22, ActBtnClick, "default", "Book", "Quick Ride or normal booking.")
    row.actBtn:SetPoint(RT, row, RT, -5, 0)
    if row.actBtn.HookScript then row.actBtn:HookScript("OnEnter", EnterList); row.actBtn:HookScript("OnLeave", CheckLeaveList) end
    row.priceTxt = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.priceTxt:SetPoint(RT, row.actBtn, "LEFT", -10, 0)
    row.availTxt = H.MakeClip(row, "", F_HLS, 184, nil, nil, nil, -162)
    row.nameTxt = H.MakeClip(row, "", "GameFontHighlight", 24, nil, nil, nil, -284)
    row:SetScript("OnClick", RowOnClick); row:SetScript("OnEnter", RowOnEnter)
    row:SetScript("OnLeave", RowOnLeave); row:SetScript("OnHide", HideOwnedTip)
    row:Hide(); QBM.rows[i] = row
  end
  QBM.listScroll = T.CreateScrollbar(lw, 8, 228, function(off) OS.MainWindow.qbScrollOffset = off; RefreshRide(true) end)
  QBM.listScroll:SetPoint(TR, lw, TR, 0, -16)
  if QBM.listScroll.HookScript then QBM.listScroll:HookScript("OnEnter", EnterList); QBM.listScroll:HookScript("OnLeave", CheckLeaveList) end
  QBM.footerTxt = H.MakeClip(lw, "", F_DIS, 4, -248, nil, nil, -4)
  lw:Hide(); QBM.listWrap = lw

  local mw = CF("Frame", nil, ridePanel)
  mw:SetSize(464, 262); mw:SetPoint(TL, ridePanel, TL, 8, -72)
  local mcard = H.MakeCard(mw, 464, 233, 0, 0, { 0.043, 0.051, 0.078, 0.98 }, Pal.stoneBorder)
  local canvas = CF("Frame", nil, mcard)
  canvas:SetSize(MAP_W, MAP_H); canvas:SetPoint(TL, mcard, TL, 1, -1)
  canvas:EnableMouse(true)
  if canvas.EnableMouseWheel then canvas:EnableMouseWheel(true) end
  if canvas.SetClipsChildren then canvas:SetClipsChildren(true) end
  local dragPan = nil
  local function StopMapDrag()
    if dragPan then dragPan = nil; canvas:SetScript("OnUpdate", nil) end
  end
  local function StepMapDrag()
    if not dragPan then StopMapDrag(); return end
    if type(IsMouseButtonDown) == "function" and not IsMouseButtonDown("LeftButton") then StopMapDrag(); return end
    local cx, cy = CursorInCanvas()
    if not cx or not cy then return end
    if cx == dragPan.lastX and cy == dragPan.lastY then return end
    dragPan.lastX, dragPan.lastY = cx, cy
    local z = QBM.mapZoom or 1
    QBM.panX = Clamp(dragPan.panX - (cx - dragPan.x), 0, max(0, MAP_W * (z - 1)))
    QBM.panY = Clamp(dragPan.panY + (cy - dragPan.y), 0, max(0, MAP_H * (z - 1)))
    ApplyMapViewport()
    RepositionVisiblePins()
  end
  canvas:SetScript("OnMouseWheel", function(_, delta)
    local fx, fy = CanvasFocusFromCursor()
    QBM.ZoomBy(((delta or 0) > 0) and ZOOM_STEP or -ZOOM_STEP, fx, fy)
  end)
  canvas:SetScript("OnMouseDown", function(_, mb)
    if mb ~= "LeftButton" then return end
    if QBM.clusterPopOpen then QBM.CloseClusterPicker() end
    if (QBM.mapZoom or 1) <= MIN_ZOOM + 0.01 then return end
    local cx, cy = CursorInCanvas()
    if not cx or not cy then return end
    dragPan = { x = cx, y = cy, lastX = cx, lastY = cy, panX = QBM.panX or 0, panY = QBM.panY or 0 }
    canvas:SetScript("OnUpdate", StepMapDrag)
  end)
  canvas:SetScript("OnMouseUp", StopMapDrag)
  canvas:SetScript("OnHide", StopMapDrag)
  QBM._stopMapDrag = StopMapDrag
  local tileHost = CF("Frame", nil, canvas)
  tileHost:SetSize(MAP_W, MAP_H); tileHost:SetPoint(TL, canvas, TL, 0, 0)
  if tileHost.SetClipsChildren then tileHost:SetClipsChildren(true) end
  QBM.tileHost = tileHost
  local mtex = tileHost:CreateTexture(nil, "BACKGROUND", nil, -1)
  mtex:SetTexture(T.WOW.rockBg); AnchorFill(mtex, tileHost)
  QBM.fallbackMapTex = mtex
  QBM.fallbackLabels = {
    H.MakeLabel(canvas, "|cff64748bKalimdor|r", F_DIS, 8, -6),
    H.MakeLabel(canvas, "|cff64748bEastern Kingdoms|r", F_DIS, 362, -6),
  }

  local pShadCol = { 0.02, 0.02, 0.05, 0.78 }
  QBM.pins = {}
  for i = 1, MAX_PINS do
    local pin = CF("Button", nil, canvas)
    pin:SetSize(24, 24); pin:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local ring = CF("Frame", nil, pin, BT)
    AnchorFill(ring, pin); T.PaintBackdrop(ring, PIN_RING_BG, Pal.slateBorder, "pill")
    local glow = ring:CreateTexture(nil, "BACKGROUND", nil, -1)
    glow:SetTexture("Interface\\Cooldown\\star4")
    if glow.SetBlendMode then glow:SetBlendMode("ADD") end
    if glow.SetVertexColor then glow:SetVertexColor(0.68, 0.36, 1.0, 0.14) end
    glow:SetSize(38, 38); glow:SetPoint(CT, ring, CT, 0, 0)
    local icon = ring:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(T.ASSETS.logo64); icon:SetSize(18, 18); icon:SetPoint(CT, ring, CT, 0, 0)
    local pShadow = pin:CreateTexture(nil, "BACKGROUND", nil, -2)
    if T.SetSolid then T.SetSolid(pShadow, pShadCol) end
    local pbg = CF("Frame", nil, pin, BT)
    pbg:SetSize(38, 14); pbg:SetPoint("TOP", pin, "BOTTOM", 0, -1)
    T.PaintBackdrop(pbg, PIN_PRICE_BG, Pal.voidPurpleLight, "pill")
    pShadow:SetPoint(TL, pbg, TL, 1, -1); pShadow:SetPoint(BR, pbg, BR, 1, -2)
    local ptxt = pbg:CreateFontString(nil, "OVERLAY", F_HLS); ptxt:SetPoint(CT, 0, 0)
    local bbg = CF("Frame", nil, pin, BT)
    bbg:SetSize(15, 12); bbg:SetPoint(TR, pin, TR, 5, 4)
    T.PaintBackdrop(bbg, PIN_BADGE_BG, Pal.runeLavender, "pill")
    local btxt = bbg:CreateFontString(nil, "OVERLAY", F_HLS); btxt:SetPoint(CT, 0, 0)
    pin.ring, pin.icon, pin.glow, pin.pbg, pin.ptxt, pin.bbg, pin.btxt = ring, icon, glow, pbg, ptxt, bbg, btxt
    pin._hoverGoal, pin._hoverT, pin._hoverBdHi = 0, 0, false
    pin:SetScript("OnClick", PinOnClick); pin:SetScript("OnEnter", PinOnEnter)
    pin:SetScript("OnLeave", PinOnLeave); pin:SetScript("OnHide", PinOnHide)
    pin:Hide(); QBM.pins[i] = pin
  end
  QBM.unmappedBtn = H.MakeBtn(canvas, "+0 other", 66, 18, OpenListMode, "subtle", "Other Locations", "Open list view for hubs outside the map.")
  QBM.unmappedBtn:SetPoint(BR, canvas, BR, -6, 6); QBM.unmappedBtn:Hide()

  local zLvl = (canvas.GetFrameLevel and (canvas:GetFrameLevel() or 1) or 1) + 20
  QBM.zoomInBtn = H.MakeBtn(canvas, "+", 22, 20, function() QBM.ZoomBy(ZOOM_STEP) end, "default", "Zoom In", "Zoom in on the map (or scroll wheel).")
  QBM.zoomInBtn:SetPoint(TR, canvas, TR, -6, -6)
  if QBM.zoomInBtn.SetFrameLevel then QBM.zoomInBtn:SetFrameLevel(zLvl) end
  QBM.zoomOutBtn = H.MakeBtn(canvas, "-", 22, 20, function() QBM.ZoomBy(-ZOOM_STEP) end, "default", "Zoom Out", "Zoom out on the map.")
  QBM.zoomOutBtn:SetPoint(RT, QBM.zoomInBtn, "LEFT", -3, 0)
  if QBM.zoomOutBtn.SetFrameLevel then QBM.zoomOutBtn:SetFrameLevel(zLvl) end
  QBM.zoomResetBtn = H.MakeBtn(canvas, "1x", 36, 20, QBM.ResetMapZoom, "subtle", "Reset Zoom", "Return to full Azeroth view (1x).")
  QBM.zoomResetBtn:SetPoint(RT, QBM.zoomOutBtn, "LEFT", -3, 0)
  if QBM.zoomResetBtn.SetFrameLevel then QBM.zoomResetBtn:SetFrameLevel(zLvl) end
  QBM.zoomResetBtn:Hide()

  local cp = CF("Frame", nil, canvas, BT)
  cp:SetSize(248, 86); cp:EnableMouse(true)
  if cp.SetFrameLevel then cp:SetFrameLevel(zLvl + 10) end
  T.ApplyPanelFrame(cp, Pal.voidPurpleLight)
  cp.title = H.MakeClip(cp, "Pick a destination", "GameFontNormalSmall", 10, -7, nil, nil, -28)
  cp.closeBtn = H.MakeBtn(cp, "X", 18, 18, QBM.CloseClusterPicker, "danger", "Close", "Close hub picker.")
  cp.closeBtn:SetPoint(TR, cp, TR, -6, -5)
  cp.rows = {}
  for i = 1, MAX_CLUSTER_ROWS do
    local row = CF("Button", nil, cp, BT)
    row:SetSize(232, 24); row:SetPoint(TL, cp, TL, 8, -26 - (i - 1) * 25)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp"); T.ApplyCard(row, false)
    local hl = row:CreateTexture(nil, "OVERLAY", nil, 1)
    hl:SetTexture(T.WOW.questHl)
    if hl.SetBlendMode then hl:SetBlendMode("ADD") end
    hl:SetPoint(TL, row, TL, 2, -2); hl:SetPoint(BR, row, BR, -2, 2); hl:Hide()
    row.hl = hl
    local dot = row:CreateTexture(nil, "OVERLAY", nil, 2)
    dot:SetSize(6, 6); dot:SetPoint("LEFT", row, "LEFT", 8, 0); row.dot = dot
    row.priceTxt = row:CreateFontString(nil, "OVERLAY", F_HLS)
    row.priceTxt:SetPoint(RT, row, RT, -8, 0)
    row.nameTxt = H.MakeClip(row, "", F_HLS, 19, nil, row.priceTxt, "LEFT", -6)
    row:SetScript("OnClick", ClusterRowClick)
    row:SetScript("OnEnter", ClusterRowEnter)
    row:SetScript("OnLeave", ClusterRowLeave)
    row:SetScript("OnHide", ClusterRowHide)
    row:Hide(); cp.rows[i] = row
  end
  cp.moreBtn = H.MakeBtn(cp, "View all in List", 232, 18, OpenListMode, "subtle", "View all in List", "Open list view for all hubs in this cluster.")
  cp.moreBtn:SetPoint(TL, cp, TL, 8, -26); cp.moreBtn:Hide()
  cp:Hide(); QBM.clusterPop = cp

  local strip = H.MakeCard(mw, 464, 27, 0, -235, Pal.bannerBg, Pal.stoneBorder)
  strip.line1 = H.MakeClip(strip, "Select a hub pin on the map", F_HLS, 8, -2, nil, nil, -148)
  strip.line2 = H.MakeClip(strip, "", F_DIS, 8, -14, nil, nil, -148)
  strip.drvBtn = H.MakeBtn(strip, "Drivers", 52, 21, DrvBtnClick, "default", "View Drivers", "Open full driver list for this hub.")
  strip.drvBtn:SetPoint(RT, strip, RT, -90, 0)
  strip.actBtn = H.MakeBtn(strip, "Select", 80, 21, ActBtnClick, "subtle", "Book", "Quick Ride or normal booking.")
  strip.actBtn:SetPoint(RT, strip, RT, -5, 0)
  QBM.strip, QBM.canvas = strip, canvas
  ApplyMapViewport()
  mw:Hide(); QBM.mapWrap = mw

  local rc = H.MakeCard(ridePanel, 380, 112, 50, -184, Pal.obsidian, Pal.voidPurpleLight)
  T.ApplyPanelFrame(rc, Pal.voidPurpleLight)
  if ridePanel.GetFrameLevel and rc.SetFrameLevel then rc:SetFrameLevel((ridePanel:GetFrameLevel() or 1) + 12) end
  rc.title = H.MakeClip(rc, "|cfff8fafcNo active summon locations yet|r", "GameFontNormal", 12, -10, nil, nil, -12)
  H.MakeClip(rc, "|cff94a3b8Broadcast a ride request bounty to Warlocks on your network:|r", F_DIS, 12, -28, nil, nil, -12)
  H.MakeLabel(rc, "Dest:", F_HLS, 12, -52)
  local dBox = H.MakeBox(rc, 186, 22); dBox:SetPoint(TL, rc, TL, 50, -47); dBox:SetText("Orgrimmar"); QBM.reqDestBox = dBox
  H.MakeLabel(rc, "Price:", F_HLS, 246, -52)
  local pBox = H.MakeBox(rc, 80, 22); pBox:SetPoint(TL, rc, TL, 288, -47); pBox:SetText("1g"); QBM.reqPriceBox = pBox

  local function SubmitBounty()
    local dest = OS.Sanitize(dBox:GetText(), 40); if dest == "" then dest = "Orgrimmar" end
    local copper = OS.ParseMoney(OS.Sanitize(pBox:GetText(), 24)); if copper <= 0 then copper = 10000 end
    if dBox.ClearFocus then pcall(dBox.ClearFocus, dBox) end
    if pBox.ClearFocus then pcall(pBox.ClearFocus, pBox) end
    if OS.Rider and OS.Rider.RequestRideBounty then
      local ok, err = OS.Rider.RequestRideBounty(dest, copper)
      if not ok and err then OS.Print("Request a Ride failed: " .. Str(err, "invalid")) end
    end
    RefreshRide(true)
  end
  local function OnEnterSubmit(self) if self.ClearFocus then self:ClearFocus() end SubmitBounty() end
  dBox:SetScript("OnEnterPressed", OnEnterSubmit); pBox:SetScript("OnEnterPressed", OnEnterSubmit)

  QBM.reqSubmitBtn = H.MakeBtn(rc, "Request a Ride", 156, 24, SubmitBounty, "primary", "Request a Ride", "Broadcast a ride bounty so nearby Warlocks can offer a summon.")
  QBM.reqSubmitBtn:SetPoint(TL, rc, TL, 12, -78)
  local reqPingBtn = H.MakeBtn(rc, "Refresh", 82, 24, function()
    if OS.AdapterHost and OS.AdapterHost.PingAll then OS.AdapterHost.PingAll() end
    RefreshRide(true)
  end, "default", "Refresh Networks", "Ping active networks for drivers (20s cooldown).")
  reqPingBtn:SetPoint("LEFT", QBM.reqSubmitBtn, RT, 8, 0)

  local bbar = H.MakeCard(rc, 356, 32, 12, -110, Pal.bannerBg, Pal.voidPurpleLight)
  rc.cancelBtn = H.MakeBtn(bbar, "Cancel", 60, 20, function()
    if OS.Rider and OS.Rider.CancelRideBounty then OS.Rider.CancelRideBounty("cancel") end
    RefreshRide(true)
  end, "danger", "Cancel Request", "Cancel your active ride bounty request.")
  rc.cancelBtn:SetPoint(RT, bbar, RT, -6, 0)
  rc.bountyTxt = H.MakeClip(bbar, "", F_HLS, 8, nil, rc.cancelBtn, "LEFT", -6)
  bbar:Hide(); rc.bountyBar = bbar; QBM.reqCancelBtn = rc.cancelBtn; rc:Hide(); QBM.reqCard = rc
end

function QBM.SetTopOffset(y)
  local topY = Num(y, -72)
  if QBM._lastTopY == topY then return end
  QBM._lastTopY = topY
  local p = (QBM.listWrap and QBM.listWrap.GetParent) and QBM.listWrap:GetParent() or nil
  if not p then return end
  if QBM.listWrap then QBM.listWrap:ClearAllPoints(); QBM.listWrap:SetPoint(TL, p, TL, 8, topY) end
  if QBM.mapWrap then QBM.mapWrap:ClearAllPoints(); QBM.mapWrap:SetPoint(TL, p, TL, 8, topY) end
  if QBM.reqCard then QBM.reqCard:ClearAllPoints(); QBM.reqCard:SetPoint(TL, p, TL, 50, topY - 56) end
end

function QBM.HideAll()
  QBM.hovering, QBM.dirty = false, false
  QBM.CloseClusterPicker()
  if QBM._stopMapDrag then QBM._stopMapDrag() end
  QBM.mapZoom, QBM.panX, QBM.panY = 1, 0, 0
  if QBM.tileHost then ApplyMapViewport() end
  if QBM.listWrap then QBM.listWrap:Hide() end
  if QBM.listScroll then QBM.listScroll:Hide() end
  if QBM.mapWrap then QBM.mapWrap:Hide() end
  if QBM.reqCard then QBM.reqCard:Hide() end
  if QBM.pins then for i = 1, #QBM.pins do PinOnHide(QBM.pins[i]) end end
end

function QBM.Refresh(mode, filterText, force)
  if not QBM.built then return nil, nil end
  if mode ~= "qb_list" and mode ~= "qb_map" then QBM.HideAll(); return nil, nil end
  local lw = QBM.listWrap
  if QBM.hovering and lw and type(lw.IsMouseOver) == "function" and not lw:IsMouseOver() then QBM.hovering = false end
  if not force and mode == "qb_list" and lw and lw:IsShown() and QBM.hovering and not (QBM.reqCard and QBM.reqCard:IsShown()) then
    QBM.dirty = true; return QBM.lastLoc, QBM.lastMeta
  end
  if force then QBM.dirty = false end

  local T, MW, getVer = OS.UITheme, OS.MainWindow, OS.AdapterHost and OS.AdapterHost.GetDriversVersion
  local Pal = T.PALETTE
  local ver, fltKey = (type(getVer) == "function") and getVer() or nil, filterText or ""
  local z = Clamp(QBM.mapZoom or 1, MIN_ZOOM, MAX_ZOOM)
  local zoomKey = (mode == "qb_map") and floor(z * 100 + 0.5) or 100
  local nowE = (type(OS.Epoch) == "function") and OS.Epoch() or 0
  local hour = (type(OS.CurrentHour) == "function") and OS.CurrentHour() or 0
  local faction = (type(OS.PlayerFaction) == "function") and OS.PlayerFaction() or ""
  local selfKey = (type(OS.Key) == "function" and type(OS.PlayerName) == "function") and OS.Key(OS.PlayerName()) or ""
  local cached, locs, meta, clusters, unmapped = QBM._cache, nil, nil, nil, nil
  if ver ~= nil and cached and cached.ver == ver and cached.mode == mode and cached.filter == fltKey and cached.zoomKey == zoomKey and cached.hour == hour and cached.faction == faction and cached.selfKey == selfKey and (not cached.nextCdExp or nowE < cached.nextCdExp) then
    locs, meta, clusters, unmapped = cached.locs, cached.meta, cached.clusters, cached.unmapped
  else
    locs, meta = OS.Rider.GetQuickBookLocations({ filter = filterText })
    if mode == "qb_map" then
      local projX, projY = {}, {}
      for i = 1, #locs do
        local loc = locs[i]
        if type(loc.drivers) == "table" then
          for j = 1, #loc.drivers do
            local d = loc.drivers[j]
            if d and d.mapID and d.mapID > 0 and d.x and d.y and (d.x ~= 0 or d.y ~= 0) then
              local px, py = QBM.ProjectToCroppedAzeroth(d.mapID, d.x, d.y)
              if px and py then projX[loc], projY[loc] = px, py; break end
            end
          end
        end
      end
      clusters, unmapped = QBM.ComputeClusters(locs, MAP_W * z, MAP_H * z, projX, projY)
    end
    local nextCdExp, freeCd = nil, OS.db and OS.db.rider and OS.db.rider.freeCooldown
    if type(freeCd) == "table" then
      for _, exp in pairs(freeCd) do
        if type(exp) == "number" and exp > nowE and (not nextCdExp or exp < nextCdExp) then nextCdExp = exp end
      end
    end
    local postVer = (type(getVer) == "function") and getVer() or nil
    QBM._cache = (postVer ~= nil) and { ver = postVer, mode = mode, filter = fltKey, zoomKey = zoomKey, hour = hour, faction = faction, selfKey = selfKey, nextCdExp = nextCdExp, locs = locs, meta = meta, clusters = clusters, unmapped = unmapped } or nil
  end
  if mode == "qb_map" then QBM._lastClusters = clusters end

  QBM.lastMeta = meta
  local selKey, selLoc = MW.selectedLocationKey, nil
  for i = 1, #locs do if locs[i].key == selKey then selLoc = locs[i]; break end end
  if not selLoc and selKey then MW.selectedLocationKey = nil end
  QBM.lastLoc = selLoc

  local inCombat = OS.InCombat()
  if mode == "qb_list" then
    QBM.CloseClusterPicker()
    SetShown(QBM.mapWrap, false); SetShown(lw, true)
    local off = min(MW.qbScrollOffset or 0, max(0, #locs - MAX_ROWS))
    MW.qbScrollOffset = off
    local empty = (#locs == 0)
    if QBM.colHdrs and QBM._colHdrsShown ~= (not empty) then
      QBM._colHdrsShown = not empty
      for i = 1, #QBM.colHdrs do SetShown(QBM.colHdrs[i], not empty) end
    end
    if empty then RefreshRequestCard(filterText) else SetShown(QBM.reqCard, false) end
    local rowW = (QBM.listScroll and QBM.listScroll:Update(off, MAX_ROWS, #locs)) and 452 or 464
    for i = 1, MAX_ROWS do
      local row, loc = QBM.rows[i], locs[off + i]
      if loc then
        if row._lastW ~= rowW then row._lastW = rowW; row:SetWidth(rowW) end
        local rgba, hex, isSel = TierColor(loc)
        isSel = (loc.key == selKey)
        local bg, bd = isSel and Pal.cardSelected or Pal.cardBg, (isSel or loc.qrAvailable) and rgba or Pal.stoneBorder
        if row._lastBg ~= bg or row._lastBd ~= bd then row._lastBg, row._lastBd = bg, bd; T.PaintBackdrop(row, bg, bd) end
        if row._lastLoc ~= loc or row._lastCombat ~= inCombat then
          row.loc, row._lastLoc, row._lastCombat = loc, loc, inCombat
          if row._lastDot ~= rgba then row._lastDot = rgba; T.SetSolid(row.dot, rgba) end
          SetTxt(row.nameTxt, "|cfff8fafc" .. Trunc(loc.name, 22) .. "|r")
          SetTxt(row.availTxt, AvailText(loc))
          SetTxt(row.priceTxt, hex .. FmtMoney(loc.displayPrice, QrZero(loc)) .. "|r")
          ApplyActBtn(row.actBtn, loc, inCombat, T)
        end
        SetShown(row, true)
      else row.loc, row._lastLoc = nil, nil; SetShown(row, false) end
    end
    local rem, activeB = #locs - (off + MAX_ROWS), GetBounty()
    local footStr = empty and ""
      or (rem > 0 and ("+" .. rem .. " more (scroll wheel)")
      or (activeB and ("|cffc084fc" .. ActiveBountyText(activeB) .. "|r")
      or (meta.totalLocations .. " active locations · " .. meta.qrLocations .. " Quick Ride")))
    SetTxt(QBM.footerTxt, footStr)
  elseif mode == "qb_map" then
    SetShown(lw, false); SetShown(QBM.mapWrap, true)
    if not QBM.officialMapLoaded and not QBM.officialMapAttempted then QBM.officialMapAttempted = true; QBM.LoadOfficialMap() end
    ApplyMapViewport()
    if #locs == 0 then RefreshRequestCard(filterText) else SetShown(QBM.reqCard, false) end

    local px, py = QBM.panX or 0, QBM.panY or 0
    local matchedCluster = nil
    for i = 1, MAX_PINS do
      local pin, c = QBM.pins[i], clusters[i]
      if c then
        local isSel = false
        for j = 1, #c.locations do if c.locations[j].key == selKey then isSel = true; matchedCluster = c; break end end
        local vx, vy = c.x - px, c.y - py
        local inView = (vx >= -28 and vx <= MAP_W + 28 and vy >= -28 and vy <= MAP_H + 28)
        local sameCluster = (pin._lastCluster == c)
        pin.cluster = c
        if not (sameCluster and pin._lastIsSel == isSel and pin._lastX == vx and pin._lastY == vy and pin:IsShown() == inView) then
          pin._lastCluster, pin._lastIsSel = c, isSel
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
          local bdColor = isSel and Pal.runeLavender or rgba
          if pin._lastRingBd ~= bdColor then pin._lastRingBd = bdColor; T.PaintBackdrop(pin.ring, PIN_RING_BG, bdColor) end
          pin._pbgBorder = bdColor
          if not pin._hoverBdHi and pin._lastPbgBd ~= bdColor then pin._lastPbgBd = bdColor; T.PaintBackdrop(pin.pbg, PIN_PRICE_BG, bdColor) end
          if not sameCluster then
            local pStr = CompactMoney(p.displayPrice, QrZero(p))
            local pDisp = hex .. pStr .. "|r"
            if pin._lastPriceTxt ~= pDisp then
              pin._lastPriceTxt = pDisp; pin.ptxt:SetText(pDisp); pin.pbg:SetWidth(max(30, min(58, #pStr * 6 + 12)))
            end
            local cCount = #c.locations
            if pin._lastClusterCount ~= cCount then
              pin._lastClusterCount = cCount
              if cCount > 1 then pin.btxt:SetText(tostring(cCount)) end
              SetShown(pin.bbg, cCount > 1)
            end
          end
          if inView then
            if pin._lastX ~= vx or pin._lastY ~= vy then
              if pin._lastX ~= nil and not sameCluster then PinOnHide(pin) end
              pin._lastX, pin._lastY = vx, vy; pin:ClearAllPoints(); pin:SetPoint(CT, QBM.canvas, TL, vx, -vy)
            end
            SetShown(pin, true)
          else
            PinOnHide(pin); SetShown(pin, false)
          end
        end
      else pin.cluster, pin._lastCluster, pin._lastIsSel, pin._lastX, pin._lastY = nil, nil, nil, nil, nil; PinOnHide(pin); SetShown(pin, false) end
    end
    local unmCount = #unmapped
    if QBM._lastUnmappedCount ~= unmCount then
      QBM._lastUnmappedCount = unmCount
      if unmCount > 0 then SetTxt(QBM.unmappedBtn.text, "+" .. unmCount .. " other") end
      SetShown(QBM.unmappedBtn, unmCount > 0)
    end

    local cp = QBM.clusterPop
    if cp and QBM.clusterPopOpen and matchedCluster and #matchedCluster.locations > 1 then
      local total, visRows = #matchedCluster.locations, min(MAX_CLUSTER_ROWS, #matchedCluster.locations)
      local hasMore = total > MAX_CLUSTER_ROWS
      SetTxt(cp.title, "|cffffd100Pick a destination (" .. total .. ")|r")
      for i = 1, MAX_CLUSTER_ROWS do
        local row, cl = cp.rows[i], matchedCluster.locations[i]
        if cl then
          local rgba, hex = TierColor(cl)
          local isRowSel = (cl.key == selKey)
          local bg = isRowSel and Pal.cardSelected or Pal.cardBg
          local bd = (isRowSel or cl.qrAvailable) and rgba or Pal.stoneBorder
          if row._lastBg ~= bg or row._lastBd ~= bd then row._lastBg, row._lastBd = bg, bd; T.PaintBackdrop(row, bg, bd) end
          if row._lastDot ~= rgba then row._lastDot = rgba; T.SetSolid(row.dot, rgba) end
          row.loc = cl
          SetTxt(row.nameTxt, (isRowSel and "|cffffd100" or "|cfff8fafc") .. cl.name .. "|r")
          local pLbl = (cl.qrAvailable and "QR " or "") .. FmtMoney(cl.displayPrice, QrZero(cl))
          SetTxt(row.priceTxt, hex .. pLbl .. "|r")
          SetShown(row, true)
        else row.loc = nil; SetShown(row, false) end
      end
      if hasMore then
        SetTxt(cp.moreBtn.text, "+" .. (total - MAX_CLUSTER_ROWS) .. " more in List")
        cp.moreBtn:ClearAllPoints(); cp.moreBtn:SetPoint(TL, cp, TL, 8, -26 - visRows * 25)
        SetShown(cp.moreBtn, true)
      else SetShown(cp.moreBtn, false) end
      local popH = 28 + visRows * 25 + (hasMore and 21 or 4)
      if cp._lastH ~= popH then cp._lastH = popH; cp:SetHeight(popH) end
      local pinVx, pinVy = matchedCluster.x - px, matchedCluster.y - py
      local popX = (pinVx > MAP_W * 0.5) and (pinVx - 264) or (pinVx + 18)
      popX = Clamp(popX, 6, max(6, MAP_W - 254))
      local popY = Clamp(pinVy - 16, 28, max(28, MAP_H - popH - 6))
      if cp._lastX ~= popX or cp._lastY ~= popY then
        cp._lastX, cp._lastY = popX, popY
        cp:ClearAllPoints(); cp:SetPoint(TL, QBM.canvas, TL, popX, -popY)
      end
      SetShown(cp, true)
    else
      QBM.CloseClusterPicker()
    end

    local st = QBM.strip
    if selLoc then
      SetTxt(st.line1, selLoc.name .. " · " .. FmtMoney(selLoc.displayPrice, QrZero(selLoc)))
      SetTxt(st.line2, selLoc.qrAvailable and ("|cfffbbf24Quick Ride · " .. selLoc.qrCount .. " open|r") or ("|cff38bdf8" .. (selLoc.canBookNormal and "Normal list" or "Unavailable for instant book") .. "|r"))
    else
      local activeB = GetBounty()
      SetTxt(st.line1, #locs > 0 and "Click a hub pin to select" or "No active locations yet")
      SetTxt(st.line2, activeB and ("|cffc084fc" .. ActiveBountyText(activeB) .. "|r") or (#locs > 0 and "" or "Use Request a Ride above"))
    end
    st.drvBtn.loc = selLoc
    if selLoc then ApplyActBtn(st.actBtn, selLoc, inCombat, T); SetShown(st.drvBtn, true)
    else st.actBtn.loc = nil; SetBtn(st.actBtn, "Select pin", "subtle", false, T); SetShown(st.drvBtn, false) end
  end
  return selLoc, meta
end
