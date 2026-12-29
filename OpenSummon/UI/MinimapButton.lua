-- OpenSummon: UI/MinimapButton.lua
-- Draggable minimap toggle button with live open-driver count tooltip.

local _, OS = ...
local MM = {}
OS.MinimapButton = MM

local function UpdatePosition(btn)
  if not btn or not Minimap then
    return
  end
  OS.EnsureDB()
  local angle = math.rad(OS.Num(OS.db.ui.minimapAngle, 220))
  local radius = 80
  btn:ClearAllPoints()
  btn:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

function MM.Create()
  if MM.button or type(CreateFrame) ~= "function" then
    return MM.button
  end
  local parent = Minimap or UIParent
  if not parent then
    return nil
  end
  local btn = CreateFrame("Button", "OpenSummonMinimapButton", parent, "BackdropTemplate")
  btn:SetSize(30, 30)
  btn:SetFrameStrata("MEDIUM")
  btn:SetMovable(true)
  btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  btn:RegisterForDrag("LeftButton")

  if btn.SetBackdrop then
    btn:SetBackdrop({
      bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
      edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
      edgeSize = 10,
      insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    btn:SetBackdropColor(0.07, 0.08, 0.11, 0.95)
    btn:SetBackdropBorderColor(0.22, 0.74, 0.97, 0.95)
  end

  local label = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  label:SetPoint("CENTER", 0, 0)
  label:SetText("|cff38bdf8OS|r")
  btn.label = label

  btn:SetScript("OnClick", function(_, mouseBtn)
    if mouseBtn == "RightButton" then
      if OS.MainWindow and OS.MainWindow.ShowTab then
        OS.MainWindow.ShowTab("fairness")
      end
    else
      if OS.MainWindow and OS.MainWindow.Toggle then
        OS.MainWindow.Toggle()
      end
    end
  end)

  btn:SetScript("OnDragStart", function(self)
    self:SetScript("OnUpdate", function()
      if not Minimap or type(GetCursorPosition) ~= "function" then
        return
      end
      local mx, my = Minimap:GetCenter()
      local cx, cy = GetCursorPosition()
      local scale = Minimap:GetEffectiveScale() or 1
      if mx and my then
        local deg = math.deg(math.atan2((cy / scale) - my, (cx / scale) - mx))
        OS.EnsureDB()
        OS.db.ui.minimapAngle = deg
        UpdatePosition(self)
      end
    end)
  end)

  btn:SetScript("OnDragStop", function(self)
    self:SetScript("OnUpdate", nil)
  end)

  btn:SetScript("OnEnter", function(self)
    if not GameTooltip then
      return
    end
    local drivers = OS.AdapterHost and OS.AdapterHost.GetDrivers("") or {}
    local openCount = 0
    for i = 1, #drivers do
      if drivers[i].state == "open" then
        openCount = openCount + 1
      end
    end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine("OpenSummon v" .. OS.VERSION, 0.22, 0.74, 0.97)
    GameTooltip:AddLine("Open drivers: " .. openCount, 1, 1, 1)
    GameTooltip:AddLine("Left-click: Toggle window", 0.75, 0.8, 0.88)
    GameTooltip:AddLine("Right-click: Fairness tab", 0.75, 0.8, 0.88)
    GameTooltip:Show()
  end)

  btn:SetScript("OnLeave", function()
    if GameTooltip then
      GameTooltip:Hide()
    end
  end)

  UpdatePosition(btn)
  MM.button = btn
  return btn
end

OS.RegisterEvent("PLAYER_LOGIN", function()
  MM.Create()
end)
