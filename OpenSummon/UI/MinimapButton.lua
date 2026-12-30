-- OpenSummon: UI/MinimapButton.lua
-- Clean circular minimap medallion with 1px flat badge, pulse tint, and drag support.
local _, OS = ...
local MM = { alertActive = false, pulseElapsed = 0 }
OS.MinimapButton = MM

local REFRESH_COALESCE = 0.2
local lastBgRefreshAt = -1
local bgRefreshPending = false
local cachedOpenVer = nil
local cachedOpenCount = 0

local function Pal() return OS.UITheme and OS.UITheme.PALETTE or nil end

local function MinimapRadius()
  local mw = (Minimap and type(Minimap.GetWidth) == "function" and OS.Num(Minimap:GetWidth(), 140)) or 140
  return (mw > 0) and (mw / 2 + 10) or 80
end

local function UpdatePosition(btn, radOverride)
  if not btn or not Minimap then return end
  OS.EnsureDB()
  local rad = radOverride or MinimapRadius()
  local a = math.rad(OS.Num(OS.db.ui.minimapAngle, 220))
  btn:ClearAllPoints()
  btn:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * rad, math.sin(a) * rad)
end

local function GetOpenDriverCount()
  if not OS.AdapterHost or not OS.AdapterHost.GetDrivers then return 0 end
  local ver = (type(OS.AdapterHost.GetDriversVersion) == "function") and OS.AdapterHost.GetDriversVersion() or nil
  if ver ~= nil and cachedOpenVer == ver then return cachedOpenCount end
  local list, open = OS.AdapterHost.GetDrivers(""), 0
  for i = 1, #list do if list[i].state == "open" then open = open + 1 end end
  cachedOpenVer, cachedOpenCount = ver, open
  return open
end

local function Counts(needOpen)
  local driving = OS.Driver and OS.Driver.state ~= "closed"
  local qn = (OS.Driver and type(OS.Driver.queue) == "table") and #OS.Driver.queue or 0
  local open = (needOpen or not (driving and qn > 0)) and GetOpenDriverCount() or 0
  local rAlert = OS.Rider and (OS.Rider.pendingInviteFrom ~= nil or OS.Rider.pendingSummon == true)
  local badge = (driving and qn > 0) and qn or open
  return badge, open, qn, driving and true or false, (driving and qn > 0) or (rAlert and true or false)
end

local function SetBadgeBd(bd, r, g, b)
  if not bd or not bd.SetBackdropBorderColor then return end
  if bd._osBdR == r and bd._osBdG == g and bd._osBdB == b and bd._osBdA == 1 then return end
  bd:SetBackdropBorderColor(r, g, b, 1)
  bd._osBdR, bd._osBdG, bd._osBdB, bd._osBdA = r, g, b, 1
end

local function PaintAlert(btn, alert, phase)
  if not btn then return end
  local p = Pal()
  local idleBd = (p and p.voidPurple) or { 0.486, 0.227, 0.929, 1 }
  local glowBd = (p and p.runeLavender) or { 0.753, 0.518, 0.988, 1 }
  if not alert then
    if btn._osLogoTex and btn._osLogoTex.SetVertexColor then btn._osLogoTex:SetVertexColor(1, 1, 1, 1) end
    SetBadgeBd(btn.badge, idleBd[1], idleBd[2], idleBd[3])
    return
  end
  local t = phase and (0.5 + 0.5 * math.sin(phase * 4)) or 1
  local b = 0.85 + 0.15 * t
  if btn._osLogoTex and btn._osLogoTex.SetVertexColor then btn._osLogoTex:SetVertexColor(b, b * 0.96, 1, 1) end
  if phase == nil or btn._badgeShown then
    SetBadgeBd(btn.badge, idleBd[1] + (glowBd[1] - idleBd[1]) * t, idleBd[2] + (glowBd[2] - idleBd[2]) * t, idleBd[3] + (glowBd[3] - idleBd[3]) * t)
  end
end

local function SyncPulse(btn, alert)
  local isAlert, wasActive = alert and true or false, MM.alertActive
  MM.alertActive = isAlert
  if not btn then return end
  if not isAlert or not btn:IsShown() then
    if btn._pulseRunning then
      btn._pulseRunning, MM.pulseElapsed = false, 0
      if btn.pulseDriver then btn.pulseDriver:SetScript("OnUpdate", nil) end
      PaintAlert(btn, false, nil)
    elseif wasActive or btn._pulseInit ~= true then
      btn._pulseInit = true
      PaintAlert(btn, false, nil)
    end
    return
  end
  if btn._pulseRunning then return end
  btn._pulseRunning, btn._pulseInit = true, true
  PaintAlert(btn, true, 1)
  if btn.pulseDriver then
    if not btn._pulseStep then
      local acc = 0
      btn._pulseStep = function(_, dt)
        acc = acc + (dt or 0)
        if acc < 0.05 then return end
        MM.pulseElapsed, acc = MM.pulseElapsed + acc, 0
        if not MM.alertActive or not btn:IsShown() then btn._pulseRunning = false; btn.pulseDriver:SetScript("OnUpdate", nil); return end
        PaintAlert(btn, true, MM.pulseElapsed)
      end
    end
    btn.pulseDriver:SetScript("OnUpdate", btn._pulseStep)
  end
end

function MM.ApplyVisibility()
  OS.EnsureDB()
  local show = OS.db.ui.showMinimap ~= false
  if not MM.button then return show end
  if show then
    MM.button:Show()
    MM.Refresh()
  else
    MM.button:Hide()
    SyncPulse(MM.button, MM.alertActive)
  end
  return show
end

function MM.SetShown(show)
  OS.EnsureDB()
  OS.db.ui.showMinimap = show and true or false
  return MM.ApplyVisibility()
end

function MM.Toggle()
  OS.EnsureDB()
  return MM.SetShown(not (OS.db.ui.showMinimap ~= false))
end

function MM.Refresh()
  local btn = MM.button
  if not btn then return end
  local badge, _, qn, driving, alert = Counts()
  if btn.badge and btn.badgeText then
    if badge > 0 then
      local txt = badge > 99 and "99+" or tostring(badge)
      if btn._lastBadgeText ~= txt then btn.badgeText:SetText(txt); btn._lastBadgeText = txt end
      local dq = (driving and qn > 0) and true or false
      if btn._lastBadgeDriveQ ~= dq and btn.badge.SetBackdropColor then
        btn._lastBadgeDriveQ = dq
        local r, g, b = dq and 0.310 or 0.082, dq and 0.145 or 0.094, dq and 0.620 or 0.141
        btn.badge:SetBackdropColor(r, g, b, 0.98)
      end
      if not btn._badgeShown then btn.badge:Show(); btn._badgeShown = true end
    else
      if btn._lastBadgeText ~= "" then btn.badgeText:SetText(""); btn._lastBadgeText = "" end
      if btn._badgeShown ~= false then btn.badge:Hide(); btn._badgeShown = false end
    end
  end
  SyncPulse(btn, alert)
end

function MM.Create()
  if MM.button or type(CreateFrame) ~= "function" then return MM.button end
  local parent = Minimap or UIParent
  if not parent then return nil end
  local btn = CreateFrame("Button", "OpenSummonMinimapButton", parent)
  btn:SetSize(32, 32)
  btn:SetFrameStrata("DIALOG")
  btn:SetMovable(true)
  btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  btn:RegisterForDrag("LeftButton")

  local badge = CreateFrame("Frame", nil, btn, "BackdropTemplate")
  badge:SetSize(18, 14)
  badge:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 3, -2)
  if OS.UITheme and OS.UITheme.PaintBackdrop then
    OS.UITheme.PaintBackdrop(badge, { 0.082, 0.094, 0.141, 0.98 }, { 0.659, 0.333, 0.969, 1 })
  end
  local bt = badge:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  bt:SetPoint("CENTER", 0, 0)
  bt:SetText("")
  badge:Hide()
  btn.badge, btn.badgeText = badge, bt
  btn.pulseDriver = CreateFrame("Frame", nil, btn)

  if OS.UITheme and OS.UITheme.ApplyMinimapLogo then OS.UITheme.ApplyMinimapLogo(btn) end

  btn:SetScript("OnClick", function(_, mb)
    if mb == "RightButton" then
      if OS.MainWindow and OS.MainWindow.ShowTab then OS.MainWindow.ShowTab("settings") end
    elseif OS.MainWindow and OS.MainWindow.Toggle then
      OS.MainWindow.Toggle()
    end
  end)

  local dragLastX, dragLastY, dragRad, dragLastAng = nil, nil, nil, nil
  local function StepDrag(self)
    if not Minimap or type(GetCursorPosition) ~= "function" then return end
    local cx, cy = GetCursorPosition()
    if cx == dragLastX and cy == dragLastY then return end
    dragLastX, dragLastY = cx, cy
    local mx, my = Minimap:GetCenter()
    local sc = (type(Minimap.GetEffectiveScale) == "function" and OS.Num(Minimap:GetEffectiveScale(), 1)) or 1
    if sc <= 0 then sc = 1 end
    if mx and my then
      local ang = math.floor(math.deg(math.atan2((cy / sc) - my, (cx / sc) - mx)) * 2 + 0.5) * 0.5
      if ang == dragLastAng then return end
      dragLastAng = ang
      OS.EnsureDB()
      OS.db.ui.minimapAngle = ang
      UpdatePosition(self, dragRad)
    end
  end
  local function StopDrag(self)
    self:SetScript("OnUpdate", nil)
    dragLastX, dragLastY, dragRad, dragLastAng = nil, nil, nil, nil
  end
  btn:SetScript("OnDragStart", function(self)
    dragRad = MinimapRadius()
    dragLastX, dragLastY, dragLastAng = nil, nil, nil
    self:SetScript("OnUpdate", StepDrag)
  end)
  btn:SetScript("OnDragStop", StopDrag)
  btn:SetScript("OnHide", function(self)
    StopDrag(self)
    if self._pulseRunning then
      self._pulseRunning, MM.pulseElapsed = false, 0
      if self.pulseDriver then self.pulseDriver:SetScript("OnUpdate", nil) end
      PaintAlert(self, false, nil)
    end
  end)
  btn:SetScript("OnShow", function(self)
    if MM.alertActive then SyncPulse(self, true) end
  end)

  btn:SetScript("OnEnter", function(self)
    if not GameTooltip then return end
    local _, open, qn, driving = Counts(true)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine("OpenSummons v" .. OS.VERSION, 0.753, 0.518, 0.988)
    if driving then GameTooltip:AddLine("Driving: " .. OS.Str(OS.Driver.state, "open") .. " (Queue: " .. qn .. ")", 0.659, 0.333, 0.969) end
    GameTooltip:AddLine("Open drivers: " .. open, 1, 1, 1)
    GameTooltip:AddLine("Left-click: Toggle window", 0.75, 0.8, 0.88)
    GameTooltip:AddLine("Right-click: Settings", 0.75, 0.8, 0.88)
    GameTooltip:AddLine("Drag: Move icon", 0.75, 0.8, 0.88)
    GameTooltip:Show()
  end)
  btn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

  UpdatePosition(btn)
  MM.button = btn
  if not MM.ApplyVisibility() then MM.Refresh() end
  return btn
end

local function ScheduleDriversRefresh()
  if not MM.button or (MM.button.IsShown and not MM.button:IsShown()) then return end
  local now = OS.Now()
  if (now - lastBgRefreshAt) >= REFRESH_COALESCE or now < lastBgRefreshAt then
    lastBgRefreshAt, bgRefreshPending = now, false
    MM.Refresh()
  elseif not bgRefreshPending then
    bgRefreshPending = true
    OS.After(REFRESH_COALESCE, function() bgRefreshPending, lastBgRefreshAt = false, OS.Now(); MM.Refresh() end)
  end
end

OS.On("DRIVERS_CHANGED", ScheduleDriversRefresh)
OS.On("DRIVER_CHANGED", function() MM.Refresh() end)
OS.On("RIDER_CHANGED", function() MM.Refresh() end)
OS.On("BLOCKLIST_CHANGED", ScheduleDriversRefresh)
OS.On("DB_READY", function() MM.ApplyVisibility(); MM.Refresh() end)
OS.RegisterEvent("PLAYER_LOGIN", function() MM.Create() end)
