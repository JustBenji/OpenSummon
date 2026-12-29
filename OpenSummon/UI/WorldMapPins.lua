-- OpenSummon: UI/WorldMapPins.lua
-- Clean-room MIT World Map logo pins reusing Media\logo64.tga (Logo 3 medallion).
-- Clusters nearby drivers, shows price & count pills, and opens Ride tab on click.
local _, OS = ...
local WMP = { pins = {}, used = 0, timer = nil }
OS.WorldMapPins = WMP

local LOGO_TEX = "Interface\\AddOns\\OpenSummon\\Media\\logo64.tga"
local CLUSTER_DIST = 0.025

local function ProjectToMap(mapID, x, y, shownMapID)
  if mapID <= 0 or OS.IsSecret(x) or OS.IsSecret(y) or type(x) ~= "number" or type(y) ~= "number" then return nil, nil end
  if x ~= x or y ~= y or x < 0 or x > 1 or y < 0 or y > 1 or (x == 0 and y == 0) then return nil, nil end
  if mapID == shownMapID then return x, y end
  if type(C_Map) ~= "table" or type(C_Map.GetWorldPosFromMapPos) ~= "function" or type(C_Map.GetMapPosFromWorldPos) ~= "function" then
    return nil, nil
  end
  local posObj = (type(CreateVector2D) == "function") and CreateVector2D(x, y) or { x = x, y = y, GetXY = function(s) return s.x, s.y end }
  local ok1, contID, worldPos = pcall(C_Map.GetWorldPosFromMapPos, mapID, posObj)
  if not ok1 or OS.IsSecret(contID) or OS.IsSecret(worldPos) or not contID or not worldPos then return nil, nil end
  local ok2, _, outPos = pcall(C_Map.GetMapPosFromWorldPos, contID, worldPos, shownMapID)
  if not ok2 or OS.IsSecret(outPos) or type(outPos) ~= "table" or type(outPos.GetXY) ~= "function" then return nil, nil end
  local okXY, ox, oy = pcall(outPos.GetXY, outPos)
  if not okXY or OS.IsSecret(ox) or OS.IsSecret(oy) or type(ox) ~= "number" or type(oy) ~= "number" then return nil, nil end
  if ox ~= ox or oy ~= oy or ox < 0 or ox > 1 or oy < 0 or oy > 1 then return nil, nil end
  return ox, oy
end

-- Pure clustering function (headless-testable in fengari).
function WMP.ComputePins(shownMapID)
  local mid = math.floor(OS.Num(shownMapID, 0))
  if mid <= 0 or not OS.AdapterHost or not OS.AdapterHost.GetDrivers then return {} end
  OS.EnsureDB()
  if OS.db and OS.db.ui and OS.db.ui.showMapPins == false then return {} end

  local drivers = OS.AdapterHost.GetDrivers("", false, 0)
  local clusters = {}
  for i = 1, #drivers do
    local d = drivers[i]
    local px, py = ProjectToMap(math.floor(OS.Num(d.mapID, 0)), OS.Num(d.x, 0), OS.Num(d.y, 0), mid)
    if px and py then
      local matched = nil
      for j = 1, #clusters do
        local c = clusters[j]
        local dx, dy = c.x - px, c.y - py
        if (dx * dx + dy * dy) <= (CLUSTER_DIST * CLUSTER_DIST) then
          matched = c
          break
        end
      end
      if not matched then
        matched = {
          x = px, y = py, dest = OS.Str(d.dest, ""), minPrice = 0,
          count = 0, totalSeats = 0, hasSeats = false, hasOpen = false, drivers = {},
        }
        clusters[#clusters + 1] = matched
      end
      matched.count = matched.count + 1
      matched.drivers[#matched.drivers + 1] = d
      local dOpen = (d.state == "open" and (d.seats == nil or OS.Num(d.seats, 1) > 0))
      if dOpen then matched.hasOpen = true end
      local dp = math.floor(OS.Num(d.price, 0))
      if dp > 0 and (dOpen or not matched.hasOpen) and (matched.minPrice == 0 or dp < matched.minPrice) then
        matched.minPrice = dp
      end
      if d.seats ~= nil and not OS.IsSecret(d.seats) and OS.Num(d.seats, -1) >= 0 then
        matched.hasSeats = true
        matched.totalSeats = matched.totalSeats + math.floor(OS.Num(d.seats, 0))
      end
      if matched.dest == "" and d.dest then matched.dest = OS.Str(d.dest, "") end
    end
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

local function EnsurePin(idx, canvas)
  local pin = WMP.pins[idx]
  if pin then return pin end
  if type(CreateFrame) ~= "function" then return nil end
  pin = CreateFrame("Button", "OpenSummonMapPin" .. idx, canvas)
  pin:SetSize(26, 26)
  pin:SetFrameStrata("HIGH")
  if canvas.GetFrameLevel and pin.SetFrameLevel then pin:SetFrameLevel((canvas:GetFrameLevel() or 1) + 300) end
  pin:RegisterForClicks("LeftButtonUp")

  local icon = pin:CreateTexture(nil, "ARTWORK")
  icon:SetTexture(LOGO_TEX)
  icon:SetPoint("TOPLEFT", pin, "TOPLEFT", 0, 0)
  icon:SetPoint("BOTTOMRIGHT", pin, "BOTTOMRIGHT", 0, 0)
  pin.icon = icon

  local priceBg = CreateFrame("Frame", nil, pin, "BackdropTemplate")
  priceBg:SetSize(44, 14)
  priceBg:SetPoint("TOP", pin, "BOTTOM", 0, 1)
  if OS.UITheme and OS.UITheme.PaintBackdrop then
    OS.UITheme.PaintBackdrop(priceBg, { 0.063, 0.071, 0.102, 0.94 }, { 0.659, 0.333, 0.969, 0.95 })
  end
  local pText = priceBg:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  pText:SetPoint("CENTER", 0, 0)
  pin.priceBg, pin.priceText = priceBg, pText

  local badgeBg = CreateFrame("Frame", nil, pin, "BackdropTemplate")
  badgeBg:SetSize(16, 13)
  badgeBg:SetPoint("TOPRIGHT", pin, "TOPRIGHT", 5, 4)
  if OS.UITheme and OS.UITheme.PaintBackdrop then
    OS.UITheme.PaintBackdrop(badgeBg, { 0.310, 0.145, 0.620, 0.96 }, { 0.753, 0.518, 0.988, 1.0 })
  end
  local bText = badgeBg:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  bText:SetPoint("CENTER", 0, 0)
  pin.badgeBg, pin.badgeText = badgeBg, bText

  pin:SetScript("OnClick", function(self)
    local c = self.cluster
    if not c or not OS.MainWindow then return end
    local top = nil
    if type(c.drivers) == "table" then
      for i = 1, #c.drivers do
        if c.drivers[i].state == "open" then top = c.drivers[i]; break end
      end
      if not top then top = c.drivers[1] end
    end
    if type(OS.MainWindow.OpenDriversFiltered) == "function" then
      OS.MainWindow.OpenDriversFiltered(c.dest, top and top.key or nil)
    else
      if top then OS.MainWindow.selectedDriverKey = top.key end
      if type(OS.MainWindow.ShowTab) == "function" then OS.MainWindow.ShowTab("ride") end
      local rp = OS.MainWindow.panels and OS.MainWindow.panels.ride
      if rp and rp.filterBox and c.dest and c.dest ~= "" then
        rp.filterBox:SetText(c.dest)
        if type(OS.MainWindow.RefreshRide) == "function" then OS.MainWindow.RefreshRide() end
      end
    end
  end)

  pin:SetScript("OnEnter", function(self)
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
    _G.GameTooltip:AddLine("Click to book in OpenSummons", 0.659, 0.333, 0.969)
    _G.GameTooltip:Show()
  end)
  pin:SetScript("OnLeave", function() if _G.GameTooltip then _G.GameTooltip:Hide() end end)

  WMP.pins[idx] = pin
  return pin
end

function WMP.HideAll()
  for i = 1, #WMP.pins do
    WMP.pins[i].cluster = nil
    WMP.pins[i]:Hide()
  end
  WMP.used = 0
end

function WMP.Refresh()
  local map = _G.WorldMapFrame
  if not map or type(map.IsShown) ~= "function" then return end
  local okS, shown = pcall(map.IsShown, map)
  if not okS or OS.IsSecret(shown) or not shown then WMP.HideAll(); return end
  local canvas = GetCanvas()
  if not canvas then WMP.HideAll(); return end
  local okM, mapID = pcall(map.GetMapID, map)
  if not okM or OS.IsSecret(mapID) or type(mapID) ~= "number" or mapID <= 0 then WMP.HideAll(); return end
  local okW, cw = pcall(canvas.GetWidth, canvas)
  local okH, ch = pcall(canvas.GetHeight, canvas)
  local w = (okW and not OS.IsSecret(cw)) and OS.Num(cw, 0) or 0
  local h = (okH and not OS.IsSecret(ch)) and OS.Num(ch, 0) or 0
  if w <= 0 or h <= 0 then WMP.HideAll(); return end
  local pinScale = 1
  if type(canvas.GetScale) == "function" then
    local okSc, sc = pcall(canvas.GetScale, canvas)
    if okSc and not OS.IsSecret(sc) and type(sc) == "number" and sc > 0 then pinScale = 1 / sc end
  end

  local clusters = WMP.ComputePins(mapID)
  for i = 1, #clusters do
    local c = clusters[i]
    local pin = EnsurePin(i, canvas)
    if pin then
      pin.cluster = c
      if pin.SetScale then pin:SetScale(pinScale) end
      pin:ClearAllPoints()
      pin:SetPoint("CENTER", canvas, "TOPLEFT", c.x * w, -c.y * h)
      if pin.icon and pin.icon.SetVertexColor then
        if c.hasOpen then pin.icon:SetVertexColor(1, 1, 1, 1) else pin.icon:SetVertexColor(0.55, 0.55, 0.65, 1) end
      end
      local pLabel = c.count > 1 and ("~" .. OS.FormatMoney(c.minPrice)) or OS.FormatMoney(c.minPrice)
      pin.priceText:SetText(pLabel)
      pin.priceBg:SetWidth(math.max(32, math.min(64, #pLabel * 6 + 10)))
      local badgeVal = (c.count == 1 and c.hasSeats) and c.totalSeats or c.count
      pin.badgeText:SetText(tostring(badgeVal))
      pin:Show()
    end
  end
  for i = #clusters + 1, #WMP.pins do
    WMP.pins[i].cluster = nil
    WMP.pins[i]:Hide()
  end
  WMP.used = #clusters
end

local function HookMap()
  local map = _G.WorldMapFrame
  if not map or WMP._hooked or type(map.HookScript) ~= "function" then return end
  WMP._hooked = true
  map:HookScript("OnShow", function() WMP.Refresh() end)
  map:HookScript("OnHide", function() WMP.HideAll() end)
  map:HookScript("OnSizeChanged", function() WMP.Refresh() end)
  if type(hooksecurefunc) == "function" then
    if type(map.OnMapChanged) == "function" then hooksecurefunc(map, "OnMapChanged", function() WMP.Refresh() end) end
    if type(map.SetMapID) == "function" then hooksecurefunc(map, "SetMapID", function() WMP.Refresh() end) end
  end
end

OS.On("DRIVERS_CHANGED", function() WMP.Refresh() end)
OS.On("DB_READY", function() HookMap(); WMP.Refresh() end)
OS.RegisterEvent("PLAYER_LOGIN", function() HookMap() end)
OS.Every(0.5, function()
  local map = _G.WorldMapFrame
  if map and type(map.IsShown) == "function" then
    local ok, shown = pcall(map.IsShown, map)
    if ok and not OS.IsSecret(shown) and shown then WMP.Refresh() end
  end
end)
