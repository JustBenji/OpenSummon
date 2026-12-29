-- OpenSummon: UI/MinimapButton.lua
-- Draggable minimap toggle with corner badge, alert highlight, live refresh,
-- right-click Settings shortcut, and persisted visibility.

local _, OS = ...
local MM = { alertActive = false, pulseElapsed = 0 }
OS.MinimapButton = MM

local BG = { 0.071, 0.078, 0.110, 0.96 }
local IDLE = { 0.486, 0.227, 0.929, 0.95 }
local GLOW = { 0.753, 0.518, 0.988, 1.0 }

local function Pal()
  return OS.UITheme and OS.UITheme.PALETTE or nil
end

local function UpdatePosition(btn)
  if not btn or not Minimap then return end
  OS.EnsureDB()
  local a = math.rad(OS.Num(OS.db.ui.minimapAngle, 220))
  btn:ClearAllPoints()
  btn:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * 80, math.sin(a) * 80)
end

local function Counts()
  local driving = OS.Driver and OS.Driver.state ~= "closed"
  local qn = (OS.Driver and type(OS.Driver.queue) == "table") and #OS.Driver.queue or 0
  local open = 0
  if OS.AdapterHost and OS.AdapterHost.GetDrivers then
    local list = OS.AdapterHost.GetDrivers("")
    for i = 1, #list do
      if list[i].state == "open" then open = open + 1 end
    end
  end
  local rAlert = OS.Rider and (OS.Rider.pendingInviteFrom ~= nil or OS.Rider.pendingSummon == true)
  local badge = (driving and qn > 0) and qn or open
  return badge, open, qn, driving and true or false, (driving and qn > 0) or (rAlert and true or false)
end

local function PaintBorder(btn, alert, phase)
  if not btn then return end
  local p = Pal()
  local c1, c2 = (p and p.voidPurple) or IDLE, (p and p.runeLavender) or GLOW
  if not alert then
    if btn.SetBackdropBorderColor then btn:SetBackdropBorderColor(c1[1], c1[2], c1[3], c1[4] or 0.95) end
    if btn._osAlertRing then btn._osAlertRing:Hide() end
    return
  end
  local t = phase and (0.5 + 0.5 * math.sin(phase * 4)) or 1
  if btn.SetBackdropBorderColor then
    btn:SetBackdropBorderColor(c1[1] + (c2[1] - c1[1]) * t, c1[2] + (c2[2] - c1[2]) * t, c1[3] + (c2[3] - c1[3]) * t, 1.0)
  end
  if btn._osAlertRing then
    if btn._osAlertRing.SetAlpha then btn._osAlertRing:SetAlpha(0.12 + 0.18 * t) end
    btn._osAlertRing:Show()
  end
end

local function SyncPulse(btn, alert)
  MM.alertActive = alert and true or false
  if not btn then return end
  if not alert or not btn:IsShown() then
    if btn.pulseDriver then btn.pulseDriver:SetScript("OnUpdate", nil) end
    MM.pulseElapsed = 0
    PaintBorder(btn, alert, nil)
    return
  end
  PaintBorder(btn, true, 1)
  if btn.pulseDriver then
    local acc = 0
    btn.pulseDriver:SetScript("OnUpdate", function(_, dt)
      acc = acc + (dt or 0)
      if acc < 0.05 then return end
      MM.pulseElapsed, acc = MM.pulseElapsed + acc, 0
      if not MM.alertActive or not btn:IsShown() then
        btn.pulseDriver:SetScript("OnUpdate", nil)
        return
      end
      PaintBorder(btn, true, MM.pulseElapsed)
    end)
  end
end

function MM.ApplyVisibility()
  OS.EnsureDB()
  local show = OS.db.ui.showMinimap ~= false
  if not MM.button then return show end
  if show then MM.button:Show() else MM.button:Hide() end
  SyncPulse(MM.button, MM.alertActive)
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
      btn.badgeText:SetText(badge > 99 and "99+" or tostring(badge))
      if btn.badge.SetBackdropColor then
        if driving and qn > 0 then btn.badge:SetBackdropColor(0.486, 0.227, 0.929, 0.98)
        else btn.badge:SetBackdropColor(0.11, 0.16, 0.26, 0.96) end
      end
      btn.badge:Show()
    else
      btn.badgeText:SetText("")
      btn.badge:Hide()
    end
  end
  SyncPulse(btn, alert)
end

function MM.Create()
  if MM.button or type(CreateFrame) ~= "function" then return MM.button end
  local parent = Minimap or UIParent
  if not parent then return nil end
  local btn = CreateFrame("Button", "OpenSummonMinimapButton", parent, "BackdropTemplate")
  btn:SetSize(30, 30)
  btn:SetFrameStrata("MEDIUM")
  btn:SetMovable(true)
  btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  btn:RegisterForDrag("LeftButton")

  local bg = (Pal() and Pal().obsidian) or BG
  if btn.SetBackdrop then
    btn:SetBackdrop({
      bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
      edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
      edgeSize = 10,
      insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    btn:SetBackdropColor(bg[1], bg[2], bg[3], bg[4] or 0.96)
  end
  PaintBorder(btn, false, nil)

  local label = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  label:SetPoint("CENTER", 0, 0)
  label:SetText("|cffc084fcOS|r")
  btn.label = label

  local badge = CreateFrame("Frame", nil, btn, "BackdropTemplate")
  badge:SetSize(18, 13)
  badge:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 4, -3)
  if badge.SetBackdrop then
    badge:SetBackdrop({
      bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
      edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
      edgeSize = 6,
      insets = { left = 1, right = 1, top = 1, bottom = 1 },
    })
    badge:SetBackdropColor(0.11, 0.16, 0.26, 0.96)
    badge:SetBackdropBorderColor(0.753, 0.518, 0.988, 0.95)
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

  btn:SetScript("OnDragStart", function(self)
    self:SetScript("OnUpdate", function()
      if not Minimap or type(GetCursorPosition) ~= "function" then return end
      local mx, my = Minimap:GetCenter()
      local cx, cy = GetCursorPosition()
      local sc = Minimap:GetEffectiveScale() or 1
      if mx and my then
        OS.EnsureDB()
        OS.db.ui.minimapAngle = math.deg(math.atan2((cy / sc) - my, (cx / sc) - mx))
        UpdatePosition(self)
      end
    end)
  end)
  btn:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)

  btn:SetScript("OnEnter", function(self)
    if not GameTooltip then return end
    local _, open, qn, driving = Counts()
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine("OpenSummons v" .. OS.VERSION, 0.753, 0.518, 0.988)
    if driving then
      GameTooltip:AddLine("Driving: " .. OS.Str(OS.Driver.state, "open") .. " (Queue: " .. qn .. ")", 0.659, 0.333, 0.969)
    end
    GameTooltip:AddLine("Open drivers: " .. open, 1, 1, 1)
    GameTooltip:AddLine("Left-click: Toggle window", 0.75, 0.8, 0.88)
    GameTooltip:AddLine("Right-click: Settings", 0.75, 0.8, 0.88)
    GameTooltip:Show()
  end)
  btn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

  UpdatePosition(btn)
  MM.button = btn
  MM.ApplyVisibility()
  MM.Refresh()
  return btn
end

OS.On("DRIVERS_CHANGED", function() MM.Refresh() end)
OS.On("DRIVER_CHANGED", function() MM.Refresh() end)
OS.On("RIDER_CHANGED", function() MM.Refresh() end)
OS.On("BLOCKLIST_CHANGED", function() MM.Refresh() end)
OS.On("DB_READY", function() MM.ApplyVisibility(); MM.Refresh() end)
OS.RegisterEvent("PLAYER_LOGIN", function() MM.Create() end)
