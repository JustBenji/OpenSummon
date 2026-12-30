local _, OS = ...
local StepBar = {}
OS.StepBar = StepBar
local floor, max, min, sin = math.floor, math.max, math.min, math.sin

StepBar.RIDER_LABELS = { "Requested", "Join", "Accept", "Pay", "Done" }
StepBar.DRIVER_LABELS = { "Request", "Join", "Summon", "Pay", "Finish" }

local ACCENTS = {
  purple = { tint = { 0.780, 0.440, 1.000, 1.0 }, glow = { 0.720, 0.400, 1.000, 0.50 }, caption = { 0.922, 0.867, 0.996, 1.0 } },
  green = { tint = { 0.260, 0.940, 0.680, 1.0 }, glow = { 0.260, 0.920, 0.660, 0.50 }, caption = { 0.820, 0.980, 0.902, 1.0 } },
}
local COLORS = {
  doneNum = { 0.03, 0.03, 0.05, 1.0 }, doneLabel = { 0.204, 0.827, 0.600, 1.0 },
  activeNum = { 0.03, 0.03, 0.05, 1.0 }, activeLabel = { 0.973, 0.980, 0.988, 1.0 },
  mutedNum = { 0.780, 0.830, 0.920, 1.0 }, mutedLabel = { 0.460, 0.515, 0.625, 0.85 },
}

local function IsTruthyFlag(v) return v ~= nil and v ~= false and v ~= "" end
local function NormalizeStage(v) return type(v) == "string" and v:lower() or "" end
local function ResolveAccent(accent)
  if type(accent) == "string" then local k = accent:lower(); if ACCENTS[k] then return k, ACCENTS[k] end end
  return "purple", ACCENTS.purple
end
local function SetCol(obj, c) obj:SetTextColor(c[1], c[2], c[3], c[4] or 1) end
local function SetShadow(fs, r, g, b, a, ox, oy)
  if fs.SetShadowColor then fs:SetShadowColor(r, g, b, a) end
  if fs.SetShadowOffset then fs:SetShadowOffset(ox, oy) end
end

function StepBar.ComputeProgress(currentStep, stepCount)
  local count, step = floor(tonumber(stepCount) or 5), floor(tonumber(currentStep) or 0)
  if count <= 1 then return (step >= 1) and 1 or 0 end
  if step <= 0 then return 0 end
  local p = (step - 1) / (count - 1)
  return p > 1 and 1 or p
end

function StepBar.RiderStep(active, pendingInvite, pendingSummon)
  if type(active) ~= "table" then return 0, "" end
  local st, price = NormalizeStage(active.stage), floor(tonumber(active.price) or 0)
  if st == "done" then return 5, "Done - rate & finish"
  elseif st == "paid" then return 5, "Paid - thank, rate & leave"
  elseif st == "arrived" then
    if price <= 0 then return 5, "Free ride - thank, rate & leave" end
    return 4, "Pay summoner via trade"
  elseif IsTruthyFlag(pendingSummon) then return 3, "Accept summon popup"
  elseif st == "summon_accepted" then return 3, "Teleporting to destination"
  elseif st == "portal" then return 3, "Portal open - waiting clickers"
  elseif st == "summoning" then return 3, "Warlock casting summon"
  elseif st == "failed" then return 3, "Summon failed - waiting retry"
  elseif IsTruthyFlag(pendingInvite) then return 2, "Accept group invite"
  elseif st == "ingroup" then return 2, "In group - waiting for summon"
  elseif st == "invited" then return 2, "Invite sent - join group"
  elseif st == "accepted" then return 2, "Accepted - waiting invite" end
  return 1, "Summon requested"
end

function StepBar.DriverStep(entry, tradeState)
  if type(entry) ~= "table" then return 0, "" end
  local st, price = NormalizeStage(entry.stage), floor(tonumber(entry.price) or 0)
  local tradeOpen = type(tradeState) == "table" and tradeState.open and (not tradeState.reqId or not entry.id or tradeState.reqId == entry.id)
  if st == "paid" then return 5, "Paid - click Thank & Finish"
  elseif st == "arrived" and price <= 0 then return 5, "Free ride - click Finish"
  elseif tradeOpen then return 4, "Trading - verify & confirm"
  elseif st == "arrived" then return 4, "Waiting for trade & payment"
  elseif st == "summon_accepted" then return 3, "Rider accepted - teleporting"
  elseif st == "portal" then return 3, "Portal up - waiting accept"
  elseif st == "summoning" then return 3, "Casting - crew click portal"
  elseif st == "joined" then return 3, "In group - click Summon"
  elseif st == "invited" then return 2, "Invited - waiting to join"
  elseif st == "accepted" then return 2, "Accepted - click Invite" end
  return 1, "Request received"
end

local function SetNodeUV(tex, state, accentKey)
  if state == "done" or (state == "active" and accentKey == "green") then tex:SetTexCoord(0.5, 1, 0, 0.5)
  elseif state == "active" then tex:SetTexCoord(0, 0.5, 0.5, 1)
  else tex:SetTexCoord(0, 0.5, 0, 0.5) end
end

local function IsBarVisible(f)
  if type(f.IsVisible) == "function" then return f:IsVisible() and true or false end
  return not f.IsShown or f:IsShown()
end

local function LayoutBar(bar, newWidth)
  local w = (type(newWidth) == "number" and newWidth > 0) and newWidth or bar._width
  local h, count, pillSize, compact = bar._height, bar._stepCount, bar._pillSize, bar._compact
  local trackH, fillH, capW = compact and 12 or 18, compact and 7 or 10, compact and 14 or 18
  bar._width = w; bar:SetSize(w, h)
  local halfPill = floor(pillSize / 2)
  local insetX = compact and (halfPill + 2) or max(halfPill + 6, min(34, floor(w / (count * 2))))
  local trackSpan = max(1, w - 2 * insetX)
  local centerY = compact and -floor(h / 2) or -(halfPill + 5)
  bar._trackSpan, bar._lastFillW = trackSpan, nil
  bar.trackLeft:ClearAllPoints(); bar.trackLeft:SetPoint("LEFT", bar, "TOPLEFT", insetX - 4, centerY); bar.trackLeft:SetSize(capW, trackH)
  bar.trackRight:ClearAllPoints(); bar.trackRight:SetPoint("RIGHT", bar, "TOPLEFT", insetX + trackSpan + 4, centerY); bar.trackRight:SetSize(capW, trackH)
  bar.trackMid:ClearAllPoints(); bar.trackMid:SetPoint("LEFT", bar.trackLeft, "RIGHT", 0, 0); bar.trackMid:SetPoint("RIGHT", bar.trackRight, "LEFT", 0, 0); bar.trackMid:SetHeight(trackH)
  bar.trackFill:ClearAllPoints(); bar.trackFill:SetPoint("LEFT", bar, "TOPLEFT", insetX, centerY); bar.trackFill:SetHeight(fillH)
  local stepGap = (count > 1) and (trackSpan / (count - 1)) or 0
  for i = 1, count do
    local node = bar.nodes[i]
    if node then
      local sz = (node.state == "active") and (pillSize + (compact and 4 or 6)) or pillSize
      node:ClearAllPoints(); node:SetPoint("CENTER", bar, "TOPLEFT", insetX + stepGap * (i - 1), centerY); node:SetSize(sz, sz)
    end
  end
end

function StepBar.Create(parent, width, stepCount, compact)
  if type(CreateFrame) ~= "function" then return nil end
  local w = (type(width) == "number" and width > 0) and width or 280
  local count = (type(stepCount) == "number" and stepCount >= 2) and floor(stepCount) or 5
  local isCompact = compact and true or false
  local h, pillSize, assets = isCompact and 34 or 58, isCompact and 22 or 28, OS.UITheme.ASSETS
  local bar = CreateFrame("Frame", nil, parent or UIParent)
  bar._width, bar._height, bar._stepCount, bar._compact, bar._pillSize = w, h, count, isCompact, pillSize
  bar._pulseT, bar._pulseRunning, bar.currentStep, bar.progress, bar.accent, bar.captionText, bar.nodes = 0, false, 0, 0, "purple", "", {}
  bar:EnableMouse(false)

  local tl = bar:CreateTexture(nil, "BACKGROUND", nil, 1); tl:SetTexture(assets.step_track); tl:SetTexCoord(0, 0.125, 0, 1)
  local tr = bar:CreateTexture(nil, "BACKGROUND", nil, 1); tr:SetTexture(assets.step_track); tr:SetTexCoord(0.875, 1, 0, 1)
  local tm = bar:CreateTexture(nil, "BACKGROUND", nil, 1); tm:SetTexture(assets.step_track); tm:SetTexCoord(0.125, 0.875, 0, 1)
  bar.trackLeft, bar.trackMid, bar.trackRight = tl, tm, tr

  local trackFill = bar:CreateTexture(nil, "ARTWORK", nil, 0)
  trackFill:SetTexture(assets.step_fill)
  bar.trackFill = trackFill

  local trackTip = bar:CreateTexture(nil, "ARTWORK", nil, 2)
  trackTip:SetTexture("Interface\\Cooldown\\star4"); trackTip:SetBlendMode("ADD")
  local tipSz = isCompact and 16 or 22
  trackTip:SetSize(tipSz, tipSz); trackTip:SetPoint("CENTER", trackFill, "RIGHT", 0, 0)
  bar.trackTip = trackTip

  local captionFS = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  captionFS:SetPoint("BOTTOMLEFT", bar, "TOPLEFT", 0, 2); captionFS:SetPoint("BOTTOMRIGHT", bar, "TOPRIGHT", 0, 2)
  captionFS:SetJustifyH("LEFT"); captionFS:SetWordWrap(false)
  bar.caption = captionFS

  local baseLevel, numFont = bar:GetFrameLevel() or 1, isCompact and "GameFontNormalSmall" or "GameFontNormal"
  for i = 1, count do
    local node = CreateFrame("Frame", nil, bar)
    node:EnableMouse(false); node:SetFrameLevel(baseLevel + 2)
    local glow = node:CreateTexture(nil, "BACKGROUND", nil, -1)
    glow:SetPoint("CENTER", node, "CENTER", 0, 0); glow:SetSize(pillSize + 16, pillSize + 16)
    glow:SetTexture("Interface\\Cooldown\\star4"); glow:SetBlendMode("ADD")
    node.glow = glow
    local art = node:CreateTexture(nil, "ARTWORK", nil, 0)
    art:SetTexture(assets.step_nodes); art:SetPoint("TOPLEFT", node, "TOPLEFT", 0, 0); art:SetPoint("BOTTOMRIGHT", node, "BOTTOMRIGHT", 0, 0)
    node.art = art
    local num = node:CreateFontString(nil, "OVERLAY", numFont)
    num:SetPoint("CENTER", node, "CENTER", 0, 0); num:SetText(tostring(i))
    node.num = num
    if not isCompact then
      local lbl = node:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      lbl:SetPoint("TOP", node, "BOTTOM", 0, -4); lbl:SetJustifyH("CENTER"); lbl:SetWordWrap(false); lbl:SetText("")
      node.label = lbl
    end
    bar.nodes[i] = node
  end

  local pulseAcc = 0
  local function StopPulse()
    if not bar._pulseRunning then return end
    bar._pulseRunning, pulseAcc = false, 0
    bar:SetScript("OnUpdate", nil)
  end
  local function UpdatePulse(_, elapsed)
    if not IsBarVisible(bar) then StopPulse(); return end
    local dt = (type(elapsed) == "number" and elapsed > 0 and elapsed < 0.25) and elapsed or 0.016
    pulseAcc = pulseAcc + dt
    if pulseAcc < 0.05 then return end
    bar._pulseT, pulseAcc = bar._pulseT + pulseAcc, 0
    local activeNode = bar.nodes[bar.currentStep]
    if activeNode and activeNode.glow then activeNode.glow:SetAlpha(0.52 + sin(bar._pulseT * 3.6) * 0.20) end
  end
  local function StartPulse()
    if bar.currentStep > 0 and IsBarVisible(bar) then
      if not bar._pulseRunning then bar._pulseRunning, pulseAcc = true, 0.05; bar:SetScript("OnUpdate", UpdatePulse) end
    else StopPulse() end
  end

  function bar:Layout(newWidth)
    LayoutBar(self, newWidth)
    if self.progress > 0 then
      local fw = max(1, self._trackSpan * self.progress)
      self._lastFillW = fw; self.trackFill:SetWidth(fw); self.trackFill:SetTexCoord(0, max(0.05, self.progress), 0, 1)
    end
  end

  function bar:SetState(currentStep, labels, accent, caption)
    local step, n = floor(tonumber(currentStep) or 0), self._stepCount
    if step < 0 then step = 0 elseif step > n then step = n end
    local accentKey, theme = ResolveAccent(accent)
    local progress = StepBar.ComputeProgress(step, n)
    self.currentStep, self.progress, self.accent = step, progress, accentKey
    if self._lastFillAccent ~= accentKey then
      self._lastFillAccent = accentKey
      local tc = theme.tint
      self.trackFill:SetVertexColor(tc[1], tc[2], tc[3], tc[4])
      self.trackTip:SetVertexColor(tc[1], tc[2], tc[3], 0.90)
    end
    if progress > 0 then
      local fillW = max(1, self._trackSpan * progress)
      if self._lastFillW ~= fillW or self._lastProgress ~= progress then
        self._lastFillW, self._lastProgress = fillW, progress
        self.trackFill:SetWidth(fillW); self.trackFill:SetTexCoord(0, max(0.05, progress), 0, 1)
      end
      if not self._fillShown then self._fillShown = true; self.trackFill:Show() end
      local wantTip = (progress < 1)
      if self._tipShown ~= wantTip then self._tipShown = wantTip; if wantTip then self.trackTip:Show() else self.trackTip:Hide() end end
    else
      self._lastProgress, self._lastFillW = 0, 0
      if self._fillShown ~= false then self._fillShown = false; self.trackFill:Hide() end
      if self._tipShown ~= false then self._tipShown = false; self.trackTip:Hide() end
    end

    local hasLabels, activeSize = (type(labels) == "table"), self._pillSize + (self._compact and 4 or 6)
    for i = 1, n do
      local node = self.nodes[i]
      if node then
        if hasLabels and node.label then
          local txt = labels[i] or ""
          if node._lastLabel ~= txt then node._lastLabel = txt; node.label:SetText(txt) end
        end
        local nextState = (step > 0 and i < step) and "done" or ((step > 0 and i == step) and "active" or "upcoming")
        if node._lastState ~= nextState or (nextState == "active" and node._lastAccent ~= accentKey) then
          node._lastState, node._lastAccent, node.state = nextState, accentKey, nextState
          SetNodeUV(node.art, nextState, accentKey)
          if nextState == "done" then
            node:SetSize(self._pillSize, self._pillSize); SetCol(node.num, COLORS.doneNum); SetShadow(node.num, 1, 1, 1, 0.35, 0, -1)
            if node.label then SetCol(node.label, COLORS.doneLabel) end
            node.glow:Hide()
          elseif nextState == "active" then
            node:SetSize(activeSize, activeSize); SetCol(node.num, COLORS.activeNum); SetShadow(node.num, 1, 1, 1, 0.35, 0, -1)
            if node.label then SetCol(node.label, COLORS.activeLabel) end
            local gc = theme.glow
            node.glow:SetVertexColor(gc[1], gc[2], gc[3], gc[4]); node.glow:Show()
          else
            node:SetSize(self._pillSize, self._pillSize); SetCol(node.num, COLORS.mutedNum); SetShadow(node.num, 0, 0, 0, 0.95, 1, -1)
            if node.label then SetCol(node.label, COLORS.mutedLabel) end
            node.glow:Hide()
          end
        end
      end
    end

    StartPulse()

    local capTxt = (type(caption) == "string") and caption or ""
    self.captionText = capTxt
    if capTxt ~= "" then
      if self._lastCaption ~= capTxt then self._lastCaption = capTxt; self.caption:SetText(capTxt) end
      if self._lastCapAccent ~= accentKey then self._lastCapAccent = accentKey; SetCol(self.caption, theme.caption) end
      if not self._capShown then self._capShown = true; self.caption:Show() end
    else
      if self._lastCaption ~= "" then self._lastCaption = ""; self.caption:SetText("") end
      if self._capShown ~= false then self._capShown = false; self.caption:Hide() end
    end
  end

  bar:HookScript("OnShow", StartPulse)
  bar:HookScript("OnHide", StopPulse)
  LayoutBar(bar, w)
  bar:SetState(0, nil, "purple", nil)
  return bar
end
