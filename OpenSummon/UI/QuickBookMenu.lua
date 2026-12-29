-- OpenSummon: UI/QuickBookMenu.lua
-- Two-view Quick Book Locations Menu (LIST + Official Cropped Azeroth 947 MAP)
-- with top LIST/MAP/Drivers toggle bar and inline Request a Ride bounty card.
-- Golden = opted-in lvl 20+ Warlock Quick Ride pool (2g/1.5g/1g/50s); Blue = Normal rides.
-- Zero global pin names, zero hidden alpha tricks, strictly pooled frames & map tile textures.

local _, OS = ...
local QBM = {
  built = false,
  hovering = false,
  dirty = false,
  selectedCluster = nil,
  mapTiles = {},
  usingOfficialMap = false,
  officialMapLoaded = false,
  lastPrefillFilter = "",
}
OS.QuickBookMenu = QBM

local MAP_W, MAP_H = 462, 231
local AZEROTH_MAP_ID = 947
local CROP_U0, CROP_U1 = 0.06, 0.94
local CROP_V0, CROP_V1 = 0.10, 0.88
local CROP_UW, CROP_VH = CROP_U1 - CROP_U0, CROP_V1 - CROP_V0
local R_MERGE, R_NUDGE, MAX_NUDGE, MAX_PINS, MAX_ROWS = 22, 34, 6, 32, 7
local CLAMP_X0, CLAMP_X1, CLAMP_Y0, CLAMP_Y1 = 28, 434, 18, 204
local LOGO_TEX = "Interface\\AddOns\\OpenSummon\\Media\\logo64.tga"

QBM.AZEROTH_MAP_ID = AZEROTH_MAP_ID
QBM.CROP_WINDOW = { u0 = CROP_U0, u1 = CROP_U1, v0 = CROP_V0, v1 = CROP_V1 }

local function HasFocusSafe(box)
  if not box or type(box.HasFocus) ~= "function" then return false end
  local ok, f = pcall(box.HasFocus, box)
  return ok and not OS.IsSecret(f) and f and true or false
end

local function ContTag(c)
  if c == "K" then return "|cff64748b[Kal]|r"
  elseif c == "EK" then return "|cff64748b[EK]|r"
  elseif c == "WF" then return "|cffc084fc[WF]|r" end
  return ""
end

local function TierColor(loc)
  if loc and loc.qrAvailable then return { 0.984, 0.749, 0.141, 1.0 }, "|cfffbbf24" end -- Gold
  if loc and loc.canBookNormal then return { 0.220, 0.741, 0.973, 1.0 }, "|cff38bdf8" end -- Blue
  if loc and loc.normalWinTier == 3 then return { 0.961, 0.620, 0.043, 1.0 }, "|cfff59e0b" end -- Amber
  return { 0.580, 0.639, 0.722, 1.0 }, "|cff94a3b8" -- Slate
end

local function ShortHub(name)
  local s = OS.Str(name, "")
  local map = {
    ["Blackrock Spire"] = "BRS", ["Blackrock Depths"] = "BRD", ["Molten Core"] = "MC",
    ["Blackwing Lair"] = "BWL", ["Thorium Point"] = "TP", ["Flame Crest"] = "FC",
    ["Morgan's Vigil"] = "MV", ["Ragefire Chasm"] = "RFC", ["Orgrimmar"] = "Org",
    ["Undercity"] = "UC", ["Stormwind"] = "SW", ["Ironforge"] = "IF",
    ["Thunder Bluff"] = "TB", ["Darnassus"] = "Darn", ["Booty Bay"] = "BB",
    ["Crossroads"] = "XR", ["Wailing Caverns"] = "WC", ["Gadgetzan"] = "Gad",
  }
  return map[s] or OS.TruncUtf8(s, 7)
end

local function CompactMoney(copper)
  local c = math.floor(OS.Num(copper, 0))
  if c <= 0 then return "Ask" end
  local g, s = math.floor(c / 10000), math.floor((c % 10000) / 100)
  if g > 0 and s > 0 then return g .. "g" .. s .. "s" end
  if g > 0 then return g .. "g" end
  return s .. "s"
end

-- Secret-safe projection of a driver's (mapID, x, y) onto cropped Azeroth (mapID 947).
function QBM.ProjectToCroppedAzeroth(mapID, x, y)
  if OS.IsSecret(mapID) or OS.IsSecret(x) or OS.IsSecret(y) then return nil, nil end
  local mid = math.floor(OS.Num(mapID, 0))
  if mid <= 0 or type(x) ~= "number" or type(y) ~= "number" then return nil, nil end
  if x ~= x or y ~= y or x < 0 or x > 1 or y < 0 or y > 1 or (x == 0 and y == 0) then return nil, nil end

  local u, v = nil, nil
  if mid == AZEROTH_MAP_ID then
    u, v = x, y
  else
    if type(C_Map) ~= "table"
      or type(C_Map.GetWorldPosFromMapPos) ~= "function"
      or type(C_Map.GetMapPosFromWorldPos) ~= "function" then
      return nil, nil
    end
    local posObj = (type(CreateVector2D) == "function")
      and CreateVector2D(x, y)
      or { x = x, y = y, GetXY = function(s) return s.x, s.y end }
    local ok1, contID, worldPos = pcall(C_Map.GetWorldPosFromMapPos, mid, posObj)
    if not ok1 or OS.IsSecret(contID) or OS.IsSecret(worldPos) or not contID or not worldPos then
      return nil, nil
    end
    local ok2, _, outPos = pcall(C_Map.GetMapPosFromWorldPos, contID, worldPos, AZEROTH_MAP_ID)
    if not ok2 or OS.IsSecret(outPos) or type(outPos) ~= "table" or type(outPos.GetXY) ~= "function" then
      return nil, nil
    end
    local okXY, ox, oy = pcall(outPos.GetXY, outPos)
    if not okXY or OS.IsSecret(ox) or OS.IsSecret(oy) or type(ox) ~= "number" or type(oy) ~= "number" then
      return nil, nil
    end
    if ox ~= ox or oy ~= oy or ox < 0 or ox > 1 or oy < 0 or oy > 1 or (ox == 0 and oy == 0) then
      return nil, nil
    end
    u, v = ox, oy
  end

  local cx = (u - CROP_U0) / CROP_UW
  local cy = (v - CROP_V0) / CROP_VH
  if cx < -0.05 or cx > 1.05 or cy < -0.05 or cy > 1.05 then return nil, nil end
  if cx < 0.02 then cx = 0.02 elseif cx > 0.98 then cx = 0.98 end
  if cy < 0.02 then cy = 0.02 elseif cy > 0.98 then cy = 0.98 end
  return cx, cy
end

-- Pure headless-testable pixel-space clustering on 462x231 canvas.
function QBM.ComputeClusters(locations, mapW, mapH)
  local w, h = mapW or MAP_W, mapH or MAP_H
  local clusters, unmapped = {}, {}
  for i = 1, #(locations or {}) do
    local loc = locations[i]
    if loc.ax == nil or loc.ay == nil then
      unmapped[#unmapped + 1] = loc
    else
      local lx, ly = loc.ax * w, loc.ay * h
      local hit = nil
      for j = 1, #clusters do
        local c = clusters[j]
        local dx, dy = lx - c.seedX, ly - c.seedY
        if (dx * dx + dy * dy) <= (R_MERGE * R_MERGE) then hit = c; break end
      end
      if hit then
        hit.locations[#hit.locations + 1] = loc
      elseif #clusters < MAX_PINS then
        clusters[#clusters + 1] = {
          seedX = lx, seedY = ly, x = lx, y = ly,
          primary = loc, locations = { loc },
        }
      else
        unmapped[#unmapped + 1] = loc
      end
    end
  end
  -- 1-pass deterministic soft nudge for nearby non-merged pins.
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

-- Pooled official WoW Azeroth (mapID 947) tile loader with clean mini_azeroth.tga fallback.
function QBM.LoadOfficialMap()
  if not QBM.canvas then return false end
  local okLoad = false
  local used = 0

  if type(C_Map) == "table"
    and type(C_Map.GetMapArtLayers) == "function"
    and type(C_Map.GetMapArtLayerTextures) == "function" then
    local okL, layers = pcall(C_Map.GetMapArtLayers, AZEROTH_MAP_ID)
    if okL and not OS.IsSecret(layers) and type(layers) == "table" and not OS.IsSecret(layers[1]) and type(layers[1]) == "table" then
      local layer = layers[1]
      local layerW, layerH = layer.layerWidth, layer.layerHeight
      local tileW, tileH = layer.tileWidth, layer.tileHeight
      local validDims = not OS.IsSecret(layerW) and not OS.IsSecret(layerH)
        and not OS.IsSecret(tileW) and not OS.IsSecret(tileH)
        and type(layerW) == "number" and type(layerH) == "number"
        and type(tileW) == "number" and type(tileH) == "number"
        and layerW > 0 and layerH > 0 and tileW > 0 and tileH > 0
      if validDims then
        local okT, textures = pcall(C_Map.GetMapArtLayerTextures, AZEROTH_MAP_ID, 1)
        if okT and not OS.IsSecret(textures) and type(textures) == "table" and #textures > 0 then
          local cols = math.ceil(layerW / tileW)
          local rows = math.ceil(layerH / tileH)
          if cols > 0 and rows > 0 and (cols * rows) <= 64 then
            local cropPxX0 = CROP_U0 * layerW
            local cropPxY0 = CROP_V0 * layerH
            local scaleX = MAP_W / (CROP_UW * layerW)
            local scaleY = MAP_H / (CROP_VH * layerH)
            local host = QBM.tileHost or QBM.canvas
            for r = 1, rows do
              for c = 1, cols do
                local idx = (r - 1) * cols + c
                local texId = textures[idx]
                if not OS.IsSecret(texId) and (type(texId) == "number" or (type(texId) == "string" and texId ~= "")) then
                  local x0 = ((c - 1) * tileW - cropPxX0) * scaleX
                  local y0 = ((r - 1) * tileH - cropPxY0) * scaleY
                  local x1 = x0 + tileW * scaleX
                  local y1 = y0 + tileH * scaleY
                  local cx0 = math.max(0, x0)
                  local cy0 = math.max(0, y0)
                  local cx1 = math.min(MAP_W, x1)
                  local cy1 = math.min(MAP_H, y1)
                  if cx1 > cx0 + 0.01 and cy1 > cy0 + 0.01 then
                    used = used + 1
                    local t = QBM.mapTiles[used]
                    if not t then
                      t = host:CreateTexture(nil, "BACKGROUND", nil, 0)
                      QBM.mapTiles[used] = t
                    end
                    t:SetTexture(texId)
                    t:ClearAllPoints()
                    t:SetPoint("TOPLEFT", host, "TOPLEFT", cx0, -cy0)
                    t:SetSize(cx1 - cx0, cy1 - cy0)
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

  for i = used + 1, #QBM.mapTiles do
    QBM.mapTiles[i]:Hide()
  end

  QBM.usingOfficialMap = okLoad
  QBM.officialMapLoaded = okLoad
  if QBM.fallbackMapTex then
    if okLoad then QBM.fallbackMapTex:Hide() else QBM.fallbackMapTex:Show() end
  end
  if QBM.fallbackLabels then
    for i = 1, #QBM.fallbackLabels do
      if okLoad then QBM.fallbackLabels[i]:Hide() else QBM.fallbackLabels[i]:Show() end
    end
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
  if loc.canBookNormal then
    local sub = loc.freeCount > 0 and (loc.freeCount .. " open") or (loc.queuedCount .. " q'd")
    return "|cff38bdf8" .. sub .. "|r"
  end
  if loc.normalWinTier == 3 then return "|cfff59e0b" .. loc.busyCount .. " busy|r" end
  if loc.normalWinTier == 4 then return "|cff94a3b8" .. loc.chatCount .. " chat|r" end
  return "|cff94a3b8" .. loc.pausedCount .. " paused|r"
end

local function ActiveBountyText(b)
  if type(b) ~= "table" then return "" end
  local mins = b.minsLeft
  if type(mins) ~= "number" or OS.IsSecret(mins) then
    local nowE = OS.Epoch()
    local exp = OS.Num(b.expiresAt, 0)
    if exp > 0 then
      mins = math.max(1, math.ceil((exp - nowE) / 60))
    else
      local age = math.max(0, nowE - OS.Num(b.at, nowE))
      mins = math.max(1, math.ceil((1800 - age) / 60))
    end
  end
  mins = math.max(1, math.floor(OS.Num(mins, 1)))
  local placeName = OS.TruncUtf8(OS.Str(b.place, "Destination"), 22)
  local priceStr = OS.FormatMoney(OS.Num(b.copper, 10000))
  return "Requested " .. placeName .. " for " .. priceStr .. " (" .. mins .. "m left)"
end

local function ShowLocTooltip(owner, loc, cluster)
  if not _G.GameTooltip or not loc then return end
  _G.GameTooltip:SetOwner(owner, "ANCHOR_TOP")
  if cluster and #cluster.locations > 1 then
    _G.GameTooltip:AddLine("Hub Cluster (" .. #cluster.locations .. " places)", 0.753, 0.518, 0.988)
    for i = 1, math.min(6, #cluster.locations) do
      local cl = cluster.locations[i]
      local tag = cl.qrAvailable and ("QR " .. OS.FormatMoney(cl.qrPrice) .. " x" .. cl.qrCount)
        or (cl.canBookNormal and ("Normal " .. OS.FormatMoney(cl.normalBookPrice)) or "Unavailable")
      _G.GameTooltip:AddLine(cl.name .. " · " .. tag, 0.92, 0.94, 0.98)
    end
    _G.GameTooltip:AddLine("Click to pick hub · Right-click for drivers", 0.659, 0.333, 0.969)
  else
    _G.GameTooltip:AddLine(loc.name .. " " .. ContTag(loc.continent), 1, 1, 1)
    if loc.qrAvailable then
      _G.GameTooltip:AddLine("Golden Quick Ride: " .. OS.FormatMoney(loc.qrPrice) .. " (" .. loc.qrCount .. " lvl 20+ Warlocks)", 0.984, 0.749, 0.141)
    else
      _G.GameTooltip:AddLine("No Quick Ride available (0 opted-in lvl 20+ Warlocks)", 0.580, 0.639, 0.722)
    end
    if loc.normalTopDriver then
      _G.GameTooltip:AddLine("Normal list: " .. OS.FormatMoney(loc.normalBookPrice) .. " (" .. loc.openBookableCount .. " open)", 0.220, 0.741, 0.973)
    end
    for i = 1, math.min(4, #(loc.drivers or {})) do
      local d = loc.drivers[i]
      local pr = loc.qrAvailable and loc.qrPrice or d.price
      _G.GameTooltip:AddLine("  " .. OS.Str(d.name, "?") .. " · " .. OS.FormatMoney(pr) .. " · Q:" .. OS.Num(d.queue, 0), 0.85, 0.88, 0.94)
    end
    _G.GameTooltip:AddLine("Click to select · Right-click for drivers", 0.659, 0.333, 0.969)
  end
  _G.GameTooltip:Show()
end

local function RefreshRequestCard(filterText)
  local card = QBM.reqCard
  if not card then return end
  local flt = OS.Sanitize(filterText, 40)
  if flt ~= "" then
    card.title:SetText("|cfff8fafcNo drivers for \"" .. OS.TruncUtf8(flt, 22) .. "\"|r")
  else
    card.title:SetText("|cfff8fafcNo active summon locations yet|r")
  end

  if not HasFocusSafe(QBM.reqDestBox) then
    if flt ~= "" and flt ~= QBM.lastPrefillFilter then
      QBM.reqDestBox:SetText(flt)
      QBM.lastPrefillFilter = flt
    elseif (QBM.reqDestBox:GetText() or "") == "" then
      QBM.reqDestBox:SetText(flt ~= "" and flt or "Orgrimmar")
      QBM.lastPrefillFilter = flt
    elseif flt == "" and QBM.lastPrefillFilter ~= "" then
      if QBM.reqDestBox:GetText() == QBM.lastPrefillFilter then
        QBM.reqDestBox:SetText("Orgrimmar")
      end
      QBM.lastPrefillFilter = ""
    end
  end
  if not HasFocusSafe(QBM.reqPriceBox) and (QBM.reqPriceBox:GetText() or "") == "" then
    QBM.reqPriceBox:SetText("1g")
  end

  local bounty = (OS.Rider and OS.Rider.GetRideBounty) and OS.Rider.GetRideBounty() or nil
  if bounty then
    card.bountyTxt:SetText("|cfffbbf24" .. ActiveBountyText(bounty) .. "|r")
    card.bountyBar:Show()
    card:SetHeight(152)
  else
    card.bountyBar:Hide()
    card:SetHeight(112)
  end
  card:Show()
end

function QBM.Build(ridePanel)
  if QBM.built or type(CreateFrame) ~= "function" then return end
  local H = OS.MainWindow and OS.MainWindow.Helpers
  local T = OS.UITheme
  if not H or not T then return end
  QBM.built = true

  -- Shared Top Mode Toggle Bar (LIST | MAP | legend | Drivers)
  local tb = CreateFrame("Frame", nil, ridePanel)
  tb:SetSize(464, 20)
  tb:SetPoint("TOPLEFT", ridePanel, "TOPLEFT", 8, -126)
  QBM.listModeBtn = H.MakeBtn(tb, "LIST", 68, 20, function()
    if OS.MainWindow and OS.MainWindow.SetRideMode then OS.MainWindow.SetRideMode("qb_list") end
  end, "tabActive", "Locations List", "View active summon destinations as a sorted list.")
  QBM.listModeBtn:SetPoint("TOPLEFT", tb, "TOPLEFT", 0, 0)

  QBM.mapModeBtn = H.MakeBtn(tb, "MAP", 68, 20, function()
    if OS.MainWindow and OS.MainWindow.SetRideMode then OS.MainWindow.SetRideMode("qb_map") end
  end, "default", "Azeroth Map", "View active summon hubs on the official Azeroth map.")
  QBM.mapModeBtn:SetPoint("LEFT", QBM.listModeBtn, "RIGHT", 4, 0)

  QBM.legendTxt = H.MakeLabel(tb, "|cfffbbf24Gold|r=Quick  |cff38bdf8Blue|r=Normal", "GameFontDisableSmall", 156, -4)

  QBM.driversModeBtn = H.MakeBtn(tb, "Drivers", 66, 20, function()
    if OS.MainWindow and OS.MainWindow.SetRideMode then OS.MainWindow.SetRideMode("drivers") end
  end, "subtle", "All Drivers", "Return to the full driver directory.")
  QBM.driversModeBtn:SetPoint("TOPRIGHT", tb, "TOPRIGHT", 0, 0)
  tb:Hide()
  QBM.topBar = tb

  -- View 1: Overview List (464x262 at TOPLEFT 8, -148)
  local lw = CreateFrame("Frame", nil, ridePanel)
  lw:SetSize(464, 262)
  lw:SetPoint("TOPLEFT", ridePanel, "TOPLEFT", 8, -148)
  lw:EnableMouse(true)
  if lw.EnableMouseWheel then lw:EnableMouseWheel(true) end
  lw:SetScript("OnEnter", function() QBM.hovering = true end)
  lw:SetScript("OnLeave", function()
    QBM.hovering = false
    if QBM.dirty then
      QBM.dirty = false
      if OS.MainWindow and OS.MainWindow.RefreshRide then OS.MainWindow.RefreshRide() end
    end
  end)
  lw:SetScript("OnMouseWheel", function(_, d)
    OS.MainWindow.qbScrollOffset = math.max(0, (OS.MainWindow.qbScrollOffset or 0) - (d or 0))
    OS.MainWindow.RefreshRide()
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
    row:SetSize(464, 30)
    row:SetPoint("TOPLEFT", lw, "TOPLEFT", 0, -16 - (i - 1) * 33)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    T.ApplyCard(row, false)
    local dot = row:CreateTexture(nil, "OVERLAY")
    dot:SetSize(8, 8)
    dot:SetPoint("LEFT", row, "LEFT", 9, 0)
    row.dot = dot
    row.actBtn = H.MakeBtn(row, "Book", 80, 22, function(self) TriggerLocationAction(self.loc) end, "gold", "Book", "Quick Ride or normal booking.")
    row.actBtn:SetPoint("RIGHT", row, "RIGHT", -5, 0)
    row.priceTxt = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.priceTxt:SetPoint("RIGHT", row.actBtn, "LEFT", -10, 0)
    row.availTxt = H.MakeClip(row, "", "GameFontHighlightSmall", 184, nil, nil, nil, -162)
    row.nameTxt = H.MakeClip(row, "", "GameFontHighlight", 24, nil, nil, nil, -284)
    row:SetScript("OnClick", function(self, mb)
      if not self.loc then return end
      if mb == "RightButton" then OS.MainWindow.OpenDriversFiltered(self.loc.name)
      else OS.MainWindow.selectedLocationKey = self.loc.key; OS.MainWindow.RefreshRide() end
    end)
    row:SetScript("OnEnter", function(self) QBM.hovering = true; ShowLocTooltip(self, self.loc, nil) end)
    row:SetScript("OnLeave", function() if _G.GameTooltip then _G.GameTooltip:Hide() end end)
    row:Hide()
    QBM.rows[i] = row
  end
  QBM.footerTxt = H.MakeClip(lw, "", "GameFontDisableSmall", 4, -248, nil, nil, -4)
  lw:Hide()
  QBM.listWrap = lw

  -- View 2: Official Cropped Azeroth (mapID 947) Map (462x231 canvas + 27px bottom strip)
  local mw = CreateFrame("Frame", nil, ridePanel)
  mw:SetSize(464, 262)
  mw:SetPoint("TOPLEFT", ridePanel, "TOPLEFT", 8, -148)
  local mcard = H.MakeCard(mw, 464, 233, 0, 0, { 0.043, 0.051, 0.078, 0.98 }, T.PALETTE.stoneBorder)
  local canvas = CreateFrame("Frame", nil, mcard)
  canvas:SetSize(MAP_W, MAP_H)
  canvas:SetPoint("TOPLEFT", mcard, "TOPLEFT", 1, -1)
  if canvas.SetClipsChildren then canvas:SetClipsChildren(true) end

  local tileHost = CreateFrame("Frame", nil, canvas)
  tileHost:SetSize(MAP_W, MAP_H)
  tileHost:SetPoint("TOPLEFT", canvas, "TOPLEFT", 0, 0)
  if tileHost.SetClipsChildren then tileHost:SetClipsChildren(true) end
  QBM.tileHost = tileHost

  local mtex = tileHost:CreateTexture(nil, "BACKGROUND", nil, -1)
  mtex:SetTexture(T.ASSETS.mini_azeroth)
  mtex:SetPoint("TOPLEFT", tileHost, "TOPLEFT", 0, 0)
  mtex:SetPoint("BOTTOMRIGHT", tileHost, "BOTTOMRIGHT", 0, 0)
  QBM.fallbackMapTex = mtex
  QBM.fallbackLabels = {
    H.MakeLabel(canvas, "|cff64748bKalimdor|r", "GameFontDisableSmall", 8, -6),
    H.MakeLabel(canvas, "|cff64748bEastern Kingdoms|r", "GameFontDisableSmall", 362, -6),
  }

  QBM.pins = {}
  for i = 1, MAX_PINS do
    local pin = CreateFrame("Button", nil, canvas)
    pin:SetSize(24, 24)
    pin:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local ring = CreateFrame("Frame", nil, pin, "BackdropTemplate")
    ring:SetPoint("TOPLEFT", pin, "TOPLEFT", 0, 0)
    ring:SetPoint("BOTTOMRIGHT", pin, "BOTTOMRIGHT", 0, 0)
    T.PaintBackdrop(ring, { 0.05, 0.06, 0.09, 0.95 }, T.PALETTE.slateBorder)
    local glow = ring:CreateTexture(nil, "BACKGROUND", nil, -1)
    glow:SetTexture("Interface\\Cooldown\\star4")
    if glow.SetBlendMode then glow:SetBlendMode("ADD") end
    if glow.SetVertexColor then glow:SetVertexColor(0.68, 0.36, 1.0, 0.14) end
    glow:SetSize(38, 38)
    glow:SetPoint("CENTER", ring, "CENTER", 0, 0)
    local icon = ring:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(LOGO_TEX)
    icon:SetSize(18, 18)
    icon:SetPoint("CENTER", ring, "CENTER", 0, 0)
    local pShadow = pin:CreateTexture(nil, "BACKGROUND", nil, -2)
    if T.SetSolid then T.SetSolid(pShadow, { 0.02, 0.02, 0.05, 0.78 }) end
    local pbg = CreateFrame("Frame", nil, pin, "BackdropTemplate")
    pbg:SetSize(38, 14); pbg:SetPoint("TOP", pin, "BOTTOM", 0, -1)
    T.PaintBackdrop(pbg, { 0.067, 0.078, 0.125, 0.96 }, T.PALETTE.voidPurpleLight)
    local pSpec = pbg:CreateTexture(nil, "OVERLAY", nil, 1)
    if T.SetSolid then T.SetSolid(pSpec, { 0.85, 0.72, 1.0, 0.28 }) end
    pSpec:SetPoint("TOPLEFT", pbg, "TOPLEFT", 1, -1)
    pSpec:SetPoint("TOPRIGHT", pbg, "TOPRIGHT", -1, -1)
    pSpec:SetHeight(1)
    pShadow:SetPoint("TOPLEFT", pbg, "TOPLEFT", 1, -1)
    pShadow:SetPoint("BOTTOMRIGHT", pbg, "BOTTOMRIGHT", 1, -2)
    local ptxt = pbg:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ptxt:SetPoint("CENTER", 0, 0)
    local bbg = CreateFrame("Frame", nil, pin, "BackdropTemplate")
    bbg:SetSize(15, 12); bbg:SetPoint("TOPRIGHT", pin, "TOPRIGHT", 5, 4)
    T.PaintBackdrop(bbg, { 0.310, 0.145, 0.620, 0.96 }, T.PALETTE.runeLavender)
    local btxt = bbg:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    btxt:SetPoint("CENTER", 0, 0)
    pin.ring, pin.icon, pin.glow, pin.pbg, pin.ptxt, pin.bbg, pin.btxt = ring, icon, glow, pbg, ptxt, bbg, btxt
    pin._hoverGoal, pin._hoverT = 0, 0
    local function ApplyPinHover(t)
      local baseSz = pin._baseSz or 22
      local icSz = (baseSz - 4) * (1 + t * 0.18)
      local glSz = (baseSz + 14) + t * 14
      icon:SetSize(icSz, icSz)
      glow:SetSize(glSz, glSz)
      if glow.SetVertexColor then
        glow:SetVertexColor(0.72, 0.42, 1.0, 0.14 + t * 0.62)
      end
      if pbg.SetBackdropBorderColor then
        if t > 0.05 then pbg:SetBackdropBorderColor(0.88, 0.66, 1.0, 1.0)
        else pbg:SetBackdropBorderColor(0.659, 0.333, 0.969, 0.95) end
      end
    end
    pin:SetScript("OnClick", function(self, mb)
      if not self.cluster then return end
      if mb == "RightButton" then OS.MainWindow.OpenDriversFiltered(self.cluster.primary.name); return end
      QBM.selectedCluster = self.cluster
      OS.MainWindow.selectedLocationKey = self.cluster.primary.key
      OS.MainWindow.RefreshRide()
    end)
    pin:HookScript("OnEnter", function(self)
      self._hoverGoal = 1
      if self.SetScript then
        self:SetScript("OnUpdate", function(_, elapsed)
          local dt = (type(elapsed) == "number" and elapsed > 0 and elapsed < 0.25) and elapsed or 0.016
          local step = dt / 0.12
          if self._hoverGoal > self._hoverT then self._hoverT = math.min(1, self._hoverT + step)
          elseif self._hoverGoal < self._hoverT then self._hoverT = math.max(0, self._hoverT - step) end
          ApplyPinHover(self._hoverT)
          if self._hoverT == self._hoverGoal then self:SetScript("OnUpdate", nil) end
        end)
      end
    end)
    pin:HookScript("OnLeave", function(self)
      self._hoverGoal = 0
      if self.SetScript then
        self:SetScript("OnUpdate", function(_, elapsed)
          local dt = (type(elapsed) == "number" and elapsed > 0 and elapsed < 0.25) and elapsed or 0.016
          local step = dt / 0.12
          if self._hoverGoal > self._hoverT then self._hoverT = math.min(1, self._hoverT + step)
          elseif self._hoverGoal < self._hoverT then self._hoverT = math.max(0, self._hoverT - step) end
          ApplyPinHover(self._hoverT)
          if self._hoverT == self._hoverGoal then self:SetScript("OnUpdate", nil) end
        end)
      end
    end)
    pin:SetScript("OnEnter", function(self)
      if self.cluster then ShowLocTooltip(self, self.cluster.primary, self.cluster) end
    end)
    pin:SetScript("OnLeave", function() if _G.GameTooltip then _G.GameTooltip:Hide() end end)
    pin:Hide()
    QBM.pins[i] = pin
  end
  QBM.unmappedBtn = H.MakeBtn(canvas, "+0 other", 66, 18, function() OS.MainWindow.SetRideMode("qb_list") end, "subtle", "Other Locations", "Open list view for hubs outside the map.")
  QBM.unmappedBtn:SetPoint("BOTTOMRIGHT", canvas, "BOTTOMRIGHT", -6, 6)
  QBM.unmappedBtn:Hide()

  -- Bottom selection strip (27px compact, 2-click select-then-confirm)
  local strip = H.MakeCard(mw, 464, 27, 0, -235, T.PALETTE.bannerBg, T.PALETTE.stoneBorder)
  strip.line1 = H.MakeClip(strip, "Select a hub pin on the map", "GameFontHighlightSmall", 8, -2, nil, nil, -148)
  strip.line2 = H.MakeClip(strip, "", "GameFontDisableSmall", 8, -14, nil, nil, -148)
  strip.chips = {}
  for i = 1, 3 do
    local ch = H.MakeBtn(strip, "", 68, 14, function(self)
      if self.loc then OS.MainWindow.selectedLocationKey = self.loc.key; OS.MainWindow.RefreshRide() end
    end, "default", "Select Hub", "Pick this hub from cluster.")
    ch:SetPoint("TOPLEFT", strip, "TOPLEFT", 6 + (i - 1) * 71, -1)
    ch:Hide()
    strip.chips[i] = ch
  end
  strip.moreBtn = H.MakeBtn(strip, "+0", 28, 14, function() OS.MainWindow.SetRideMode("qb_list") end, "subtle", "More Hubs", "Open list view for all hubs in this cluster.")
  strip.moreBtn:SetPoint("TOPLEFT", strip, "TOPLEFT", 219, -1)
  strip.moreBtn:Hide()
  strip.drvBtn = H.MakeBtn(strip, "Drivers", 52, 21, function(self)
    if self.loc then OS.MainWindow.OpenDriversFiltered(self.loc.name) end
  end, "default", "View Drivers", "Open full driver list for this hub.")
  strip.drvBtn:SetPoint("RIGHT", strip, "RIGHT", -90, 0)
  strip.actBtn = H.MakeBtn(strip, "Select", 80, 21, function(self) TriggerLocationAction(self.loc) end, "gold", "Book", "Quick Ride or normal booking.")
  strip.actBtn:SetPoint("RIGHT", strip, "RIGHT", -5, 0)
  QBM.strip = strip
  QBM.canvas = canvas
  QBM.LoadOfficialMap()
  mw:Hide()
  QBM.mapWrap = mw

  -- Shared Empty-State "Request a Ride" Card (shown on BOTH LIST and MAP when 0 matches)
  local rc = H.MakeCard(ridePanel, 380, 112, 50, -184, T.PALETTE.obsidian, T.PALETTE.voidPurpleLight)
  if ridePanel.GetFrameLevel and rc.SetFrameLevel then
    rc:SetFrameLevel((ridePanel:GetFrameLevel() or 1) + 12)
  end
  rc.title = H.MakeClip(rc, "|cfff8fafcNo active summon locations yet|r", "GameFontNormal", 12, -10, nil, nil, -12)
  rc.sub = H.MakeClip(rc, "|cff94a3b8Broadcast a ride request bounty to Warlocks on your network:|r", "GameFontDisableSmall", 12, -28, nil, nil, -12)

  H.MakeLabel(rc, "Dest:", "GameFontHighlightSmall", 12, -52)
  local dBox = H.MakeBox(rc, 186, 22)
  dBox:SetPoint("TOPLEFT", rc, "TOPLEFT", 50, -47)
  dBox:SetText("Orgrimmar")
  QBM.reqDestBox = dBox

  H.MakeLabel(rc, "Price:", "GameFontHighlightSmall", 246, -52)
  local pBox = H.MakeBox(rc, 80, 22)
  pBox:SetPoint("TOPLEFT", rc, "TOPLEFT", 288, -47)
  pBox:SetText("1g")
  QBM.reqPriceBox = pBox

  local function SubmitBounty()
    local dest = OS.Sanitize(QBM.reqDestBox:GetText(), 40)
    if dest == "" then dest = "Orgrimmar" end
    local priceTxt = OS.Sanitize(QBM.reqPriceBox:GetText(), 24)
    local copper = OS.ParseMoney(priceTxt)
    if copper <= 0 then copper = 10000 end
    if QBM.reqDestBox.ClearFocus then pcall(QBM.reqDestBox.ClearFocus, QBM.reqDestBox) end
    if QBM.reqPriceBox.ClearFocus then pcall(QBM.reqPriceBox.ClearFocus, QBM.reqPriceBox) end
    if OS.Rider and OS.Rider.RequestRideBounty then
      local ok, err = OS.Rider.RequestRideBounty(dest, copper)
      if not ok and err then OS.Print("Request a Ride failed: " .. OS.Str(err, "invalid")) end
    end
    if OS.MainWindow and OS.MainWindow.RefreshRide then OS.MainWindow.RefreshRide() end
  end

  dBox:SetScript("OnEnterPressed", function(self) if self.ClearFocus then self:ClearFocus() end SubmitBounty() end)
  pBox:SetScript("OnEnterPressed", function(self) if self.ClearFocus then self:ClearFocus() end SubmitBounty() end)

  QBM.reqSubmitBtn = H.MakeBtn(rc, "Request a Ride", 156, 24, SubmitBounty, "gold", "Request a Ride", "Broadcast a ride bounty so nearby Warlocks can offer a summon.")
  QBM.reqSubmitBtn:SetPoint("TOPLEFT", rc, "TOPLEFT", 12, -78)

  QBM.reqPingBtn = H.MakeBtn(rc, "Refresh", 82, 24, function()
    if OS.AdapterHost and OS.AdapterHost.PingAll then OS.AdapterHost.PingAll() end
    if OS.MainWindow and OS.MainWindow.RefreshRide then OS.MainWindow.RefreshRide() end
  end, "default", "Refresh Networks", "Ping active networks for drivers (20s cooldown).")
  QBM.reqPingBtn:SetPoint("LEFT", QBM.reqSubmitBtn, "RIGHT", 8, 0)

  local bbar = H.MakeCard(rc, 356, 32, 12, -110, T.PALETTE.bannerBg, T.PALETTE.goldBorder)
  rc.cancelBtn = H.MakeBtn(bbar, "Cancel", 60, 20, function()
    if OS.Rider and OS.Rider.CancelRideBounty then OS.Rider.CancelRideBounty("cancel") end
    if OS.MainWindow and OS.MainWindow.RefreshRide then OS.MainWindow.RefreshRide() end
  end, "danger", "Cancel Request", "Cancel your active ride bounty request.")
  rc.cancelBtn:SetPoint("RIGHT", bbar, "RIGHT", -6, 0)
  rc.bountyTxt = H.MakeClip(bbar, "", "GameFontHighlightSmall", 8, nil, rc.cancelBtn, "LEFT", -6)
  bbar:Hide()
  rc.bountyBar = bbar
  QBM.reqCancelBtn = rc.cancelBtn

  rc:Hide()
  QBM.reqCard = rc
end

function QBM.HideAll()
  if QBM.topBar then QBM.topBar:Hide() end
  if QBM.listWrap then QBM.listWrap:Hide() end
  if QBM.mapWrap then QBM.mapWrap:Hide() end
  if QBM.reqCard then QBM.reqCard:Hide() end
end

function QBM.Refresh(mode, filterText, maxPrice)
  if not QBM.built then return nil, nil end
  if mode ~= "qb_list" and mode ~= "qb_map" then
    QBM.HideAll()
    return nil, nil
  end
  if mode == "qb_list" and QBM.hovering and not (QBM.reqCard and QBM.reqCard:IsShown()) then
    QBM.dirty = true
    return QBM.lastLoc, QBM.lastMeta
  end

  local T = OS.UITheme
  if QBM.topBar then
    QBM.topBar:Show()
    T.ApplyButtonStyle(QBM.listModeBtn, mode == "qb_list" and "tabActive" or "default")
    T.ApplyButtonStyle(QBM.mapModeBtn, mode == "qb_map" and "tabActive" or "default")
  end

  local locs, meta = OS.Rider.GetQuickBookLocations({ filter = filterText, maxPrice = maxPrice })
  QBM.lastMeta = meta
  local selKey = OS.MainWindow.selectedLocationKey
  local selLoc = nil
  for i = 1, #locs do if locs[i].key == selKey then selLoc = locs[i]; break end end
  if not selLoc and selKey then
    OS.MainWindow.selectedLocationKey = nil
    QBM.selectedCluster = nil
  end
  QBM.lastLoc = selLoc

  local inCombat = OS.InCombat()
  if mode == "qb_list" then
    QBM.mapWrap:Hide()
    QBM.listWrap:Show()
    local maxOff = math.max(0, #locs - MAX_ROWS)
    local off = math.min(OS.MainWindow.qbScrollOffset or 0, maxOff)
    OS.MainWindow.qbScrollOffset = off
    if #locs == 0 then
      if QBM.colHdrs then for i = 1, #QBM.colHdrs do QBM.colHdrs[i]:Hide() end end
      RefreshRequestCard(filterText)
    else
      if QBM.colHdrs then for i = 1, #QBM.colHdrs do QBM.colHdrs[i]:Show() end end
      if QBM.reqCard then QBM.reqCard:Hide() end
    end
    for i = 1, MAX_ROWS do
      local row, loc = QBM.rows[i], locs[off + i]
      if loc then
        local rgba, hex = TierColor(loc)
        row.loc = loc
        T.PaintBackdrop(row, (loc.key == selKey) and T.PALETTE.cardSelected or T.PALETTE.cardBg, (loc.key == selKey or loc.qrAvailable) and rgba or T.PALETTE.stoneBorder)
        T.SetSolid(row.dot, rgba)
        row.nameTxt:SetText("|cfff8fafc" .. OS.TruncUtf8(loc.name, 16) .. "|r " .. ContTag(loc.continent))
        row.availTxt:SetText(AvailText(loc))
        row.priceTxt:SetText(hex .. OS.FormatMoney(loc.displayPrice) .. "|r")
        local bLbl, bVar, bEn = ActionButtonSpec(loc)
        row.actBtn.loc = loc
        row.actBtn.text:SetText(bLbl)
        T.ApplyButtonStyle(row.actBtn, (inCombat and (loc.qrAvailable or loc.canBookNormal)) and "subtle" or bVar)
        if row.actBtn.SetEnabled then row.actBtn:SetEnabled(bEn) end
        row:Show()
      else row.loc = nil; row:Hide() end
    end
    local rem = #locs - (off + MAX_ROWS)
    local activeB = (OS.Rider and OS.Rider.GetRideBounty) and OS.Rider.GetRideBounty() or nil
    if #locs == 0 then
      QBM.footerTxt:SetText("")
    elseif rem > 0 then
      QBM.footerTxt:SetText("+" .. rem .. " more (scroll wheel)")
    elseif activeB then
      QBM.footerTxt:SetText("|cfffbbf24" .. ActiveBountyText(activeB) .. "|r")
    else
      QBM.footerTxt:SetText(meta.totalLocations .. " active locations · " .. meta.qrLocations .. " Golden QR")
    end
  elseif mode == "qb_map" then
    QBM.listWrap:Hide()
    QBM.mapWrap:Show()
    if not QBM.officialMapLoaded then QBM.LoadOfficialMap() end

    -- Project real driver (mapID, x, y) onto cropped Azeroth 947 when available.
    for i = 1, #locs do
      local loc = locs[i]
      if type(loc.drivers) == "table" then
        for j = 1, #loc.drivers do
          local d = loc.drivers[j]
          if d and d.mapID and d.x and d.y then
            local px, py = QBM.ProjectToCroppedAzeroth(d.mapID, d.x, d.y)
            if px and py then
              loc.ax, loc.ay = px, py
              break
            end
          end
        end
      end
    end

    if #locs == 0 then
      RefreshRequestCard(filterText)
    elseif QBM.reqCard then
      QBM.reqCard:Hide()
    end

    local clusters, unmapped = QBM.ComputeClusters(locs, MAP_W, MAP_H)
    local matchedCluster = nil
    for i = 1, MAX_PINS do
      local pin, c = QBM.pins[i], clusters[i]
      if c then
        pin.cluster = c
        local p = c.primary
        local rgba, hex = TierColor(p)
        local isSel = false
        for j = 1, #c.locations do if c.locations[j].key == selKey then isSel = true; matchedCluster = c; break end end
        local sz = isSel and 26 or 22
        pin._baseSz = sz
        pin:SetSize(sz, sz)
        pin.icon:SetSize(sz - 4, sz - 4)
        pin:ClearAllPoints()
        pin:SetPoint("CENTER", QBM.canvas, "TOPLEFT", c.x, -c.y)
        T.PaintBackdrop(pin.ring, { 0.05, 0.06, 0.09, 0.95 }, isSel and T.PALETTE.runeLavender or rgba)
        local pStr = CompactMoney(p.displayPrice)
        pin.ptxt:SetText(hex .. pStr .. "|r")
        pin.pbg:SetWidth(math.max(30, math.min(58, #pStr * 6 + 12)))
        T.PaintBackdrop(pin.pbg, { 0.067, 0.078, 0.125, 0.96 }, isSel and T.PALETTE.runeLavender or rgba)
        if #c.locations > 1 then
          pin.btxt:SetText(tostring(#c.locations))
          T.PaintBackdrop(pin.bbg, { 0.310, 0.145, 0.620, 0.96 }, T.PALETTE.runeLavender)
          pin.bbg:Show()
        else
          pin.bbg:Hide()
        end
        pin:Show()
      else pin.cluster = nil; pin:Hide() end
    end
    if #unmapped > 0 then QBM.unmappedBtn.text:SetText("+" .. #unmapped .. " other"); QBM.unmappedBtn:Show()
    else QBM.unmappedBtn:Hide() end

    local st = QBM.strip
    local showCluster = matchedCluster and #matchedCluster.locations > 1
    if showCluster then
      st.line1:Hide()
      for i = 1, 3 do
        local cl = matchedCluster.locations[i]
        local ch = st.chips[i]
        if cl then
          ch.loc = cl
          ch.text:SetText(ShortHub(cl.name) .. " " .. CompactMoney(cl.displayPrice))
          T.ApplyButtonStyle(ch, (cl.key == selKey) and (cl.qrAvailable and "gold" or "blue") or "default")
          ch:Show()
        else ch.loc = nil; ch:Hide() end
      end
      if #matchedCluster.locations > 3 then st.moreBtn.text:SetText("+" .. (#matchedCluster.locations - 3)); st.moreBtn:Show()
      else st.moreBtn:Hide() end
      if selLoc then
        st.line2:SetText(selLoc.qrAvailable and ("|cfffbbf24QR " .. OS.FormatMoney(selLoc.qrPrice) .. " (" .. selLoc.qrCount .. " WL)|r") or ("|cff38bdf8Normal · " .. OS.FormatMoney(selLoc.displayPrice) .. "|r"))
      else st.line2:SetText("Pick a hub chip above") end
    else
      for i = 1, 3 do st.chips[i]:Hide() end
      st.moreBtn:Hide()
      st.line1:Show()
      if selLoc then
        st.line1:SetText(selLoc.name .. " " .. ContTag(selLoc.continent) .. " · " .. OS.FormatMoney(selLoc.displayPrice))
        st.line2:SetText(selLoc.qrAvailable and ("|cfffbbf24Golden Quick Ride · " .. selLoc.qrCount .. " lvl 20+ WL|r") or ("|cff38bdf8" .. (selLoc.canBookNormal and "Normal list" or "Unavailable for instant book") .. "|r"))
      else
        local activeB = (OS.Rider and OS.Rider.GetRideBounty) and OS.Rider.GetRideBounty() or nil
        if #locs > 0 then
          st.line1:SetText("Click a hub pin to select")
          st.line2:SetText(activeB and ("|cfffbbf24" .. ActiveBountyText(activeB) .. "|r") or "")
        else
          st.line1:SetText("No active locations yet")
          st.line2:SetText(activeB and ("|cfffbbf24" .. ActiveBountyText(activeB) .. "|r") or "Use Request a Ride above")
        end
      end
    end
    st.drvBtn.loc = selLoc
    st.actBtn.loc = selLoc
    if selLoc then
      local bLbl, bVar, bEn = ActionButtonSpec(selLoc)
      st.actBtn.text:SetText(bLbl)
      T.ApplyButtonStyle(st.actBtn, (inCombat and (selLoc.qrAvailable or selLoc.canBookNormal)) and "subtle" or bVar)
      if st.actBtn.SetEnabled then st.actBtn:SetEnabled(bEn) end
      st.drvBtn:Show()
    else
      st.actBtn.text:SetText("Select pin")
      T.ApplyButtonStyle(st.actBtn, "subtle")
      st.drvBtn:Hide()
    end
  end
  return selLoc, meta
end
