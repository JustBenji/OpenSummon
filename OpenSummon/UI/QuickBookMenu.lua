-- OpenSummon: UI/QuickBookMenu.lua
-- Two-view Quick Book Locations Menu (Overview List + Lightweight Mini-Azeroth Map).
-- Golden = opted-in lvl 20+ Warlock Quick Ride pool (2g/1.5g/1g/50s); Blue = Normal rides.
-- Zero C_Map calls, zero global pin names, strictly pooled frames.

local _, OS = ...
local QBM = { built = false, hovering = false, dirty = false, selectedCluster = nil, chipKeys = {} }
OS.QuickBookMenu = QBM

local MAP_W, MAP_H = 462, 231
local R_MERGE, R_NUDGE, MAX_NUDGE, MAX_PINS, MAX_ROWS = 22, 34, 6, 32, 7
local CLAMP_X0, CLAMP_X1, CLAMP_Y0, CLAMP_Y1 = 28, 434, 18, 204
local LOGO_TEX = "Interface\\AddOns\\OpenSummon\\Media\\logo64.tga"

local function ContTag(c)
  if c == "K" then return "|cff64748b[Kal]|r"
  elseif c == "EK" then return "|cff64748b[EK]|r"
  elseif c == "WF" then return "|cffc084fc[WF]|r" end
  return ""
end

local function TierColor(loc)
  if loc and loc.qrAvailable then return { 0.984, 0.749, 0.141, 1.0 }, "|cfffbbf24" end -- Gold
  if loc and (loc.canBookNormal) then return { 0.220, 0.741, 0.973, 1.0 }, "|cff38bdf8" end -- Blue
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
  if loc.qrAvailable then return "Quick Ride " .. CompactMoney(loc.qrPrice), "gold", true end
  if loc.canBookNormal then return "Book " .. CompactMoney(loc.normalBookPrice), "blue", true end
  if loc.normalWinTier == 3 then return "View Busy", "default", true end
  if loc.normalWinTier == 4 then return "Whisper", "default", true end
  return "Paused", "subtle", false
end

local function AvailText(loc)
  if loc.qrAvailable then return "|cfffbbf24QR x" .. loc.qrCount .. "|r" end
  if loc.canBookNormal then
    local sub = loc.freeCount > 0 and (loc.freeCount .. " open") or (loc.queuedCount .. " q'd")
    return "|cff38bdf8No QR · " .. sub .. "|r"
  end
  if loc.normalWinTier == 3 then return "|cfff59e0b" .. loc.busyCount .. " busy|r" end
  if loc.normalWinTier == 4 then return "|cff94a3b8" .. loc.chatCount .. " chat|r" end
  return "|cff94a3b8" .. loc.pausedCount .. " paused|r"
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

function QBM.Build(ridePanel)
  if QBM.built or type(CreateFrame) ~= "function" then return end
  local H = OS.MainWindow and OS.MainWindow.Helpers
  local T = OS.UITheme
  if not H or not T then return end
  QBM.built = true

  -- View 1: Overview List
  local lw = CreateFrame("Frame", nil, ridePanel)
  lw:SetSize(464, 274)
  lw:SetPoint("TOPLEFT", ridePanel, "TOPLEFT", 8, -130)
  lw:EnableMouse(true)
  lw:SetScript("OnEnter", function() QBM.hovering = true end)
  lw:SetScript("OnLeave", function() QBM.hovering = false; if QBM.dirty then QBM.dirty = false; if OS.MainWindow.RefreshRide then OS.MainWindow.RefreshRide() end end end)
  lw:SetScript("OnMouseWheel", function(_, d)
    OS.MainWindow.qbScrollOffset = math.max(0, (OS.MainWindow.qbScrollOffset or 0) - (d or 0))
    OS.MainWindow.RefreshRide()
  end)
  H.MakeLabel(lw, "|cff94a3b8Location|r", "GameFontDisableSmall", 24, -2)
  H.MakeLabel(lw, "|cff94a3b8Pool / Status|r", "GameFontDisableSmall", 184, -2)
  H.MakeLabel(lw, "|cff94a3b8Price|r", "GameFontDisableSmall", 290, -2)
  H.MakeLabel(lw, "|cff94a3b8Action|r", "GameFontDisableSmall", 362, -2)

  QBM.rows = {}
  for i = 1, MAX_ROWS do
    local row = CreateFrame("Button", nil, lw, "BackdropTemplate")
    row:SetSize(464, 31)
    row:SetPoint("TOPLEFT", lw, "TOPLEFT", 0, -18 - (i - 1) * 34)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    T.ApplyCard(row, false)
    local dot = row:CreateTexture(nil, "OVERLAY")
    dot:SetSize(8, 8); dot:SetPoint("LEFT", row, "LEFT", 9, 0)
    row.dot = dot
    row.actBtn = H.MakeBtn(row, "Quick Ride", 104, 22, function(self) TriggerLocationAction(self.loc) end, "gold", "Book", "Quick Ride or normal booking.")
    row.actBtn:SetPoint("RIGHT", row, "RIGHT", -5, 0)
    row.priceTxt = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.priceTxt:SetPoint("RIGHT", row.actBtn, "LEFT", -8, 0)
    row.availTxt = H.MakeClip(row, "", "GameFontHighlightSmall", 184, nil, nil, nil, -172)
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
  QBM.emptyTxt = H.MakeClip(lw, "No active summon locations yet.", "GameFontDisableSmall", 14, -76, nil, nil, -14)
  QBM.emptyBtn = H.MakeBtn(lw, "Ping", 110, 24, function() OS.AdapterHost.PingAll(); OS.MainWindow.RefreshRide() end, "primary", "Ping Networks", "Request beacons (20s cooldown).")
  QBM.emptyBtn:SetPoint("TOPLEFT", lw, "TOPLEFT", 14, -98)
  QBM.footerTxt = H.MakeClip(lw, "", "GameFontDisableSmall", 4, -258, nil, nil, -180)
  H.MakeLabel(lw, "|cfffbbf24Gold|r=Quick  |cff38bdf8Blue|r=Normal", "GameFontDisableSmall", 282, -258)
  lw:Hide()
  QBM.listWrap = lw

  -- View 2: Lightweight Mini-Azeroth Map (462x231 exact 2:1)
  local mw = CreateFrame("Frame", nil, ridePanel)
  mw:SetSize(464, 274)
  mw:SetPoint("TOPLEFT", ridePanel, "TOPLEFT", 8, -130)
  local mcard = H.MakeCard(mw, 464, 233, 0, 0, { 0.043, 0.051, 0.078, 0.98 }, T.PALETTE.stoneBorder)
  local canvas = CreateFrame("Frame", nil, mcard)
  canvas:SetSize(MAP_W, MAP_H)
  canvas:SetPoint("TOPLEFT", mcard, "TOPLEFT", 1, -1)
  local mtex = canvas:CreateTexture(nil, "BACKGROUND")
  mtex:SetTexture(T.ASSETS.mini_azeroth)
  mtex:SetPoint("TOPLEFT", canvas, "TOPLEFT", 0, 0)
  mtex:SetPoint("BOTTOMRIGHT", canvas, "BOTTOMRIGHT", 0, 0)
  H.MakeLabel(canvas, "|cff64748bKalimdor|r", "GameFontDisableSmall", 8, -6)
  H.MakeLabel(canvas, "|cff64748bEastern Kingdoms|r", "GameFontDisableSmall", 362, -6)

  QBM.pins = {}
  for i = 1, MAX_PINS do
    local pin = CreateFrame("Button", nil, canvas)
    pin:SetSize(24, 24)
    pin:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local ring = CreateFrame("Frame", nil, pin, "BackdropTemplate")
    ring:SetPoint("TOPLEFT", pin, "TOPLEFT", 0, 0)
    ring:SetPoint("BOTTOMRIGHT", pin, "BOTTOMRIGHT", 0, 0)
    T.PaintBackdrop(ring, { 0.05, 0.06, 0.09, 0.95 }, T.PALETTE.slateBorder)
    local icon = ring:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(LOGO_TEX)
    icon:SetSize(18, 18)
    icon:SetPoint("CENTER", ring, "CENTER", 0, 0)
    local pbg = CreateFrame("Frame", nil, pin, "BackdropTemplate")
    pbg:SetSize(38, 13); pbg:SetPoint("TOP", pin, "BOTTOM", 0, 1)
    T.PaintBackdrop(pbg, { 0.051, 0.059, 0.090, 0.95 }, T.PALETTE.stoneBorder)
    local ptxt = pbg:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ptxt:SetPoint("CENTER", 0, 0)
    local bbg = CreateFrame("Frame", nil, pin, "BackdropTemplate")
    bbg:SetSize(15, 12); bbg:SetPoint("TOPRIGHT", pin, "TOPRIGHT", 5, 4)
    T.PaintBackdrop(bbg, { 0.310, 0.145, 0.620, 0.96 }, T.PALETTE.runeLavender)
    local btxt = bbg:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    btxt:SetPoint("CENTER", 0, 0)
    pin.ring, pin.icon, pin.pbg, pin.ptxt, pin.bbg, pin.btxt = ring, icon, pbg, ptxt, bbg, btxt
    pin:SetScript("OnClick", function(self, mb)
      if not self.cluster then return end
      if mb == "RightButton" then OS.MainWindow.OpenDriversFiltered(self.cluster.primary.name); return end
      QBM.selectedCluster = self.cluster
      OS.MainWindow.selectedLocationKey = self.cluster.primary.key
      OS.MainWindow.RefreshRide()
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

  -- Bottom selection strip (2-click select-then-confirm)
  local strip = H.MakeCard(mw, 464, 38, 0, -236, T.PALETTE.bannerBg, T.PALETTE.stoneBorder)
  strip.line1 = H.MakeClip(strip, "Select a hub pin on the map", "GameFontHighlightSmall", 10, -5, nil, nil, -172)
  strip.line2 = H.MakeClip(strip, "", "GameFontDisableSmall", 10, -20, nil, nil, -172)
  strip.chips = {}
  for i = 1, 3 do
    local ch = H.MakeBtn(strip, "", 68, 16, function(self)
      if self.loc then OS.MainWindow.selectedLocationKey = self.loc.key; OS.MainWindow.RefreshRide() end
    end, "default", "Select Hub", "Pick this hub from cluster.")
    ch:SetPoint("TOPLEFT", strip, "TOPLEFT", 8 + (i - 1) * 72, -3)
    ch:Hide()
    strip.chips[i] = ch
  end
  strip.moreBtn = H.MakeBtn(strip, "+0", 30, 16, function() OS.MainWindow.SetRideMode("qb_list") end, "subtle", "More Hubs", "Open list view for all hubs in this cluster.")
  strip.moreBtn:SetPoint("TOPLEFT", strip, "TOPLEFT", 224, -3)
  strip.moreBtn:Hide()
  strip.drvBtn = H.MakeBtn(strip, "Drivers", 54, 24, function(self)
    if self.loc then OS.MainWindow.OpenDriversFiltered(self.loc.name) end
  end, "default", "View Drivers", "Open full driver list for this hub.")
  strip.drvBtn:SetPoint("RIGHT", strip, "RIGHT", -116, 0)
  strip.actBtn = H.MakeBtn(strip, "Select", 104, 24, function(self) TriggerLocationAction(self.loc) end, "gold", "Book", "Quick Ride or normal booking.")
  strip.actBtn:SetPoint("RIGHT", strip, "RIGHT", -6, 0)
  QBM.strip = strip
  QBM.canvas = canvas
  mw:Hide()
  QBM.mapWrap = mw
end

function QBM.HideAll()
  if QBM.listWrap then QBM.listWrap:Hide() end
  if QBM.mapWrap then QBM.mapWrap:Hide() end
end

function QBM.Refresh(mode, filterText, maxPrice)
  if not QBM.built then return nil, nil end
  if mode == "qb_list" and QBM.hovering then
    QBM.dirty = true
    return QBM.lastLoc, QBM.lastMeta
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
      QBM.emptyTxt:SetText(filterText ~= "" and "No locations match current filter." or "No active summon locations yet.")
      QBM.emptyTxt:Show(); QBM.emptyBtn:Show()
    else
      QBM.emptyTxt:Hide(); QBM.emptyBtn:Hide()
    end
    local T = OS.UITheme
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
    QBM.footerTxt:SetText(rem > 0 and ("+" .. rem .. " more (scroll wheel)") or (meta.totalLocations .. " active locations · " .. meta.qrLocations .. " Golden QR"))
  elseif mode == "qb_map" then
    QBM.listWrap:Hide()
    QBM.mapWrap:Show()
    local clusters, unmapped = QBM.ComputeClusters(locs, MAP_W, MAP_H)
    local T = OS.UITheme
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
        pin:SetSize(sz, sz)
        pin:ClearAllPoints()
        pin:SetPoint("CENTER", QBM.canvas, "TOPLEFT", c.x, -c.y)
        T.PaintBackdrop(pin.ring, { 0.05, 0.06, 0.09, 0.95 }, isSel and T.PALETTE.runeLavender or rgba)
        local pStr = CompactMoney(p.displayPrice)
        pin.ptxt:SetText(hex .. pStr .. "|r")
        pin.pbg:SetWidth(math.max(28, math.min(54, #pStr * 6 + 10)))
        if #c.locations > 1 then
          pin.btxt:SetText(tostring(#c.locations))
          T.PaintBackdrop(pin.bbg, { 0.310, 0.145, 0.620, 0.96 }, T.PALETTE.runeLavender)
          pin.bbg:Show()
        elseif p.freeCount > 0 then
          pin.btxt:SetText(tostring(p.freeCount))
          T.PaintBackdrop(pin.bbg, { 0.08, 0.10, 0.16, 0.96 }, rgba)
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
        st.line2:SetText(selLoc.qrAvailable and ("|cfffbbf24QR " .. OS.FormatMoney(selLoc.qrPrice) .. " (" .. selLoc.qrCount .. " WL)|r") or ("|cff38bdf8No QR · " .. OS.FormatMoney(selLoc.displayPrice) .. " normal|r"))
      else st.line2:SetText("Pick a hub chip above") end
    else
      for i = 1, 3 do st.chips[i]:Hide() end
      st.moreBtn:Hide()
      st.line1:Show()
      if selLoc then
        st.line1:SetText(selLoc.name .. " " .. ContTag(selLoc.continent) .. " · " .. OS.FormatMoney(selLoc.displayPrice))
        st.line2:SetText(selLoc.qrAvailable and ("|cfffbbf24Golden Quick Ride · " .. selLoc.qrCount .. " lvl 20+ WL|r") or ("|cff38bdf8" .. (selLoc.canBookNormal and "No Quick Ride · Normal list" or "Unavailable for instant book") .. "|r"))
      else
        st.line1:SetText(#locs > 0 and "Click a hub pin to select" or "No active locations yet")
        st.line2:SetText("")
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
