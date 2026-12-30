-- OpenSummon: UI/MinimapButton.lua
local _, OS = ...
local MM = { alertActive = false, pulseElapsed = 0 }
OS.MinimapButton = MM
local floor, rad, cos, sin, deg, atan2, type, pcall = math.floor, math.rad, math.cos, math.sin, math.deg, math.atan2, type, pcall
local Num, Str = OS.Num, OS.Str
local COALESC, lastBgAt, bgPend, cachedVer, cachedOpen = 0.2, -1, false, nil, 0
local function MinimapRadius()
 local mw = (Minimap and type(Minimap.GetWidth) == "function" and Num(Minimap:GetWidth(), 140)) or 140
 return (mw > 0) and (mw / 2 + 10) or 80
end
local function UpdatePos(btn, r)
 if not btn or not Minimap then return end
 OS.EnsureDB()
 local radius, a = r or MinimapRadius(), rad(Num(OS.db.ui.minimapAngle, 220))
 btn:ClearAllPoints()
 btn:SetPoint("CENTER", Minimap, "CENTER", cos(a) * radius, sin(a) * radius)
end
local function GetOpenCount()
 local ah = OS.AdapterHost
 if not ah or not ah.CountOpenDrivers then return 0 end
 local getVer = type(ah.GetDriversVersion) == "function" and ah.GetDriversVersion or nil
 local ver = getVer and getVer() or nil
 if ver ~= nil and cachedVer == ver then return cachedOpen end
 local open = ah.CountOpenDrivers()
 cachedVer, cachedOpen = (getVer and getVer() or ver), open
 return open
end
local function Counts(needOpen, alertOnly)
 local drv = OS.Driver and OS.Driver.state ~= "closed"
 local qn = (OS.Driver and type(OS.Driver.queue) == "table") and #OS.Driver.queue or 0
 local ra = OS.Rider and (OS.Rider.pendingInviteFrom ~= nil or OS.Rider.pendingSummon == true)
 local al = (drv and qn > 0) or (ra and true or false)
 if alertOnly then return 0, 0, qn, drv and true or false, al end
 local open = (needOpen or not (drv and qn > 0)) and GetOpenCount() or 0
 return (drv and qn > 0) and qn or open, open, qn, drv and true or false, al
end
local function SetBadgeBd(bd, r, g, b)
 if not bd or not bd.SetBackdropBorderColor then return end
 if bd._osBdR == r and bd._osBdG == g and bd._osBdB == b and bd._osBdA == 1 then return end
 bd:SetBackdropBorderColor(r, g, b, 1)
 bd._osBdR, bd._osBdG, bd._osBdB, bd._osBdA = r, g, b, 1
end
local function PaintAlert(btn, alert, phase)
 if not btn then return end
 if not alert then
  if btn._osLogoTex and btn._osLogoTex.SetVertexColor then btn._osLogoTex:SetVertexColor(1, 1, 1, 1) end
  SetBadgeBd(btn.badge, 0.95, 0.78, 0.22)
  return
 end
 local t = phase and (0.5 + 0.5 * sin(phase * 4)) or 1
 local b = 0.85 + 0.15 * t
 if btn._osLogoTex and btn._osLogoTex.SetVertexColor then btn._osLogoTex:SetVertexColor(b, b * 0.96, 1, 1) end
 if phase == nil or btn._badgeShown then SetBadgeBd(btn.badge, 0.95 + 0.05 * t, 0.78 + 0.17 * t, 0.22 + 0.33 * t) end
end
local function SyncPulse(btn, alert)
 local isA, wasA = alert and true or false, MM.alertActive
 MM.alertActive = isA
 if not btn then return end
 if not isA or not btn:IsShown() then
  if btn._pulseRunning then
   btn._pulseRunning, MM.pulseElapsed = false, 0
   if btn.pulseDriver then btn.pulseDriver:SetScript("OnUpdate", nil) end
   PaintAlert(btn, false, nil)
  elseif wasA or btn._pulseInit ~= true then
   btn._pulseInit = true; PaintAlert(btn, false, nil)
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
 if show then MM.button:Show(); MM.Refresh()
 else MM.button:Hide(); SyncPulse(MM.button, MM.alertActive) end
 return show
end
function MM.SetShown(show)
 OS.EnsureDB()
 OS.db.ui.showMinimap = show and true or false
 return MM.ApplyVisibility()
end
function MM.Toggle() OS.EnsureDB(); return MM.SetShown(not (OS.db.ui.showMinimap ~= false)) end
function MM.Refresh()
 local btn = MM.button
 if not btn then return end
 if btn.IsShown and not btn:IsShown() then SyncPulse(btn, select(5, Counts(false, true))); return end
 local badge, _, qn, drv, alert = Counts()
 if btn.badge and btn.badgeText then
  if badge > 0 then
   local txt = badge > 99 and "99+" or tostring(badge)
   if btn._lastBadgeText ~= txt then btn.badgeText:SetText(txt); btn._lastBadgeText = txt end
   local dq = (drv and qn > 0) and true or false
   if btn._lastBadgeDriveQ ~= dq and btn.badge.SetBackdropColor then
    btn._lastBadgeDriveQ = dq
    btn.badge:SetBackdropColor(dq and 0.45 or 0.08, dq and 0.10 or 0.07, dq and 0.08 or 0.05, 1)
   end
   if not btn._badgeShown then btn.badge:Show(); btn._badgeShown = true end
  else
   if btn._lastBadgeText ~= "" then btn.badgeText:SetText(""); btn._lastBadgeText = "" end
   if btn._badgeShown ~= false then btn.badge:Hide(); btn._badgeShown = false end
  end
 end
 SyncPulse(btn, alert)
end
local function AddTex(p, l, s, tx, w, h, pt, ox, oy) local t = p:CreateTexture(nil, l, nil, s); t:SetTexture(tx); t:SetSize(w, h); t:SetPoint(pt, p, pt, ox or 0, oy or 0); return t end
function MM.Create()
 if MM.button or type(CreateFrame) ~= "function" then return MM.button end
 local parent = Minimap or UIParent
 if not parent then return nil end
 local btn = CreateFrame("Button", "OpenSummonMinimapButton", parent)
 local T, W = OS.UITheme, OS.UITheme.WOW
 btn:SetSize(32, 32); btn:SetFrameStrata("FULLSCREEN"); btn:SetMovable(true)
 if btn.SetClampedToScreen then btn:SetClampedToScreen(true) end
 btn:RegisterForClicks("LeftButtonUp", "RightButtonUp"); btn:RegisterForDrag("LeftButton")
 btn._osMmBg = AddTex(btn, "BACKGROUND", -1, W.mmBg, 22, 22, "CENTER")
 btn._osMmRing = AddTex(btn, "OVERLAY", 1, W.mmRing, 53, 53, "TOPLEFT")
 local hl = AddTex(btn, "OVERLAY", 2, W.mmHl, 32, 32, "CENTER"); if hl.SetBlendMode then hl:SetBlendMode("ADD") end; hl:Hide(); btn._osMmHl = hl
 local badge = CreateFrame("Frame", nil, btn, "BackdropTemplate")
 badge:SetSize(18, 14); badge:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 3, -2)
 T.PaintBackdrop(badge, { 0.08, 0.07, 0.05, 1 }, { 0.95, 0.78, 0.22, 1 }, "pill")
 local bt = badge:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
 bt:SetPoint("CENTER", 0, 0); bt:SetText(""); badge:Hide()
 btn.badge, btn.badgeText, btn.pulseDriver = badge, bt, CreateFrame("Frame", nil, btn)
 T.ApplyMinimapLogo(btn)
 btn:SetScript("OnClick", function(_, mb)
  local mw = OS.MainWindow
  if not mw then return end
  if mb == "RightButton" then if mw.ShowTab then mw.ShowTab("settings") end
  elseif mw.Toggle then mw.Toggle() end
 end)
 local lx, ly, dr, la = nil, nil, nil, nil
 local function StepDrag(self)
  if not Minimap or type(GetCursorPosition) ~= "function" then return end
  local cx, cy = GetCursorPosition()
  if cx == lx and cy == ly then return end
  lx, ly = cx, cy
  local mx, my = Minimap:GetCenter()
  local sc = (type(Minimap.GetEffectiveScale) == "function" and Num(Minimap:GetEffectiveScale(), 1)) or 1
  if sc <= 0 then sc = 1 end
  if mx and my then
   local ang = floor(deg(atan2((cy / sc) - my, (cx / sc) - mx)) * 2 + 0.5) * 0.5
   if ang == la then return end
   la = ang; OS.EnsureDB(); OS.db.ui.minimapAngle = ang; UpdatePos(self, dr)
  end
 end
 local function StopDrag(self) self:SetScript("OnUpdate", nil); lx, ly, dr, la = nil, nil, nil, nil end
 btn:SetScript("OnDragStart", function(self) dr, lx, ly, la = MinimapRadius(), nil, nil, nil; self:SetScript("OnUpdate", StepDrag) end)
 btn:SetScript("OnDragStop", StopDrag)
 btn:SetScript("OnHide", function(self)
  StopDrag(self)
  if self._osMmHl then self._osMmHl:Hide() end
  if GameTooltip and GameTooltip.IsOwned then
   local ok, owned = pcall(GameTooltip.IsOwned, GameTooltip, self)
   if ok and owned and GameTooltip.Hide then GameTooltip:Hide() end
  end
  if self._pulseRunning then
   self._pulseRunning, MM.pulseElapsed = false, 0
   if self.pulseDriver then self.pulseDriver:SetScript("OnUpdate", nil) end
   PaintAlert(self, false, nil)
  end
 end)
 btn:SetScript("OnShow", function(self) if MM.alertActive then SyncPulse(self, true) end end)
 btn:SetScript("OnEnter", function(self)
  if self._osMmHl then self._osMmHl:Show() end
  if not GameTooltip then return end
  local _, open, qn, drv = Counts(true)
  GameTooltip:SetOwner(self, "ANCHOR_LEFT")
  GameTooltip:AddLine("OpenSummons v" .. OS.VERSION, 1, 0.82, 0)
  if drv then GameTooltip:AddLine("Driving: " .. Str(OS.Driver.state, "open") .. " (Queue: " .. qn .. ")", 0.96, 0.90, 0.78) end
  GameTooltip:AddLine("Open drivers: " .. open, 1, 1, 1)
  GameTooltip:AddLine("Left-click: Toggle window", 0.85, 0.80, 0.70)
  GameTooltip:AddLine("Right-click: Settings", 0.85, 0.80, 0.70)
  GameTooltip:AddLine("Drag: Move icon", 0.85, 0.80, 0.70)
  GameTooltip:Show()
 end)
 btn:SetScript("OnLeave", function(self) if self._osMmHl then self._osMmHl:Hide() end if GameTooltip then GameTooltip:Hide() end end)
 UpdatePos(btn)
 MM.button = btn
 MM.ApplyVisibility()
 return btn
end
local function SchedRefresh()
 if not MM.button or (MM.button.IsShown and not MM.button:IsShown()) then return end
 local now = OS.Now()
 if (now - lastBgAt) >= COALESC or now < lastBgAt then lastBgAt, bgPend = now, false; MM.Refresh()
 elseif not bgPend then
  bgPend = true
  OS.After(COALESC, function() bgPend, lastBgAt = false, OS.Now(); MM.Refresh() end)
 end
end
OS.On("DRIVERS_CHANGED", SchedRefresh)
OS.On("DRIVER_CHANGED", MM.Refresh)
OS.On("RIDER_CHANGED", MM.Refresh)
OS.On("DB_READY", MM.ApplyVisibility)
OS.RegisterEvent("PLAYER_LOGIN", MM.Create)
