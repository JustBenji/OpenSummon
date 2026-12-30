-- OpenSummon: UI/StepBar.lua
-- Reusable Merchant-Master-inspired obsidian/arcane stepped progression bar.
-- Pure Lua 5.1, headless-testable in fengari, clean-room nil-safe UI widget.

local _, OS = ...
OS = OS or {}

local StepBar = {}
OS.StepBar = StepBar

StepBar.RIDER_LABELS = { "Requested", "Join", "Accept", "Pay", "Done" }
StepBar.DRIVER_LABELS = { "Request", "Join", "Summon", "Pay", "Finish" }

local FLAT_BACKDROP = {
  bgFile = "Interface\\Buttons\\WHITE8X8",
  edgeFile = "Interface\\Buttons\\WHITE8X8",
  edgeSize = 1,
  insets = { left = 1, right = 1, top = 1, bottom = 1 },
}

local ACCENTS = {
  purple = {
    primary = { 0.659, 0.333, 0.969, 1.0 },   -- #a855f7
    fill = { 0.380, 0.175, 0.720, 0.98 },
    tint = { 0.780, 0.440, 1.000, 1.0 },
    glow = { 0.720, 0.400, 1.000, 0.50 },
    caption = { 0.922, 0.867, 0.996, 1.0 },
  },
  gold = {
    primary = { 0.984, 0.749, 0.141, 1.0 },   -- #fbbf24
    fill = { 0.480, 0.330, 0.075, 0.98 },
    tint = { 1.000, 0.800, 0.220, 1.0 },
    glow = { 1.000, 0.780, 0.220, 0.50 },
    caption = { 0.996, 0.945, 0.780, 1.0 },
  },
  green = {
    primary = { 0.204, 0.827, 0.600, 1.0 },   -- #34d399
    fill = { 0.110, 0.340, 0.245, 0.98 },
    tint = { 0.260, 0.940, 0.680, 1.0 },
    glow = { 0.260, 0.920, 0.660, 0.50 },
    caption = { 0.820, 0.980, 0.902, 1.0 },
  },
}

local COLORS = {
  trackBorder = { 0.145, 0.165, 0.247, 0.95 },
  trackBg = { 0.045, 0.052, 0.082, 0.98 },
  fillSheen = { 1.0, 1.0, 1.0, 0.22 },
  pillSpec = { 1.0, 1.0, 1.0, 0.08 },
  doneBorder = { 0.204, 0.827, 0.600, 1.0 },  -- #34d399
  doneBg = { 0.082, 0.245, 0.180, 0.98 },
  doneNum = { 0.03, 0.03, 0.05, 1.0 },
  doneLabel = { 0.204, 0.827, 0.600, 1.0 },
  activeNum = { 0.03, 0.03, 0.05, 1.0 },
  activeLabel = { 0.973, 0.980, 0.988, 1.0 },
  mutedBorder = { 0.200, 0.227, 0.325, 1.0 },
  mutedBg = { 0.063, 0.071, 0.102, 0.98 },
  mutedNum = { 0.780, 0.830, 0.920, 1.0 },
  mutedLabel = { 0.460, 0.515, 0.625, 0.85 },
}

local function IsTruthyFlag(v)
  return v ~= nil and v ~= false and v ~= ""
end

local function NormalizeStage(v)
  if type(v) ~= "string" then return "" end
  return v:lower()
end

local function ResolveAccent(accent)
  if type(accent) == "string" then
    local k = accent:lower()
    if ACCENTS[k] then return k, ACCENTS[k] end
  end
  return "purple", ACCENTS.purple
end

local function SetSolid(tex, c)
  if not tex or not c then return end
  if OS.UITheme and type(OS.UITheme.SetSolid) == "function" then
    OS.UITheme.SetSolid(tex, c)
    return
  end
  if type(tex.SetColorTexture) == "function" then
    tex:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
  elseif type(tex.SetTexture) == "function" then
    tex:SetTexture("Interface\\Buttons\\WHITE8X8")
    if type(tex.SetVertexColor) == "function" then
      tex:SetVertexColor(c[1], c[2], c[3], c[4] or 1)
    end
  end
end

local function SafeSetText(obj, text)
  if obj and type(obj.SetText) == "function" then
    obj:SetText(text or "")
  end
end

local function SafeSetWidth(obj, w)
  if obj and type(obj.SetWidth) == "function" then
    obj:SetWidth(w)
  end
end

local function SafeSetHeight(obj, h)
  if obj and type(obj.SetHeight) == "function" then
    obj:SetHeight(h)
  end
end

local function SafeSetSize(obj, w, h)
  if not obj then return end
  if type(obj.SetSize) == "function" then
    obj:SetSize(w, h)
  else
    SafeSetWidth(obj, w)
    SafeSetHeight(obj, h)
  end
end

local function SafeSetPoint(obj, ...)
  if obj and type(obj.SetPoint) == "function" then
    obj:SetPoint(...)
  end
end

local function SafeClearAllPoints(obj)
  if obj and type(obj.ClearAllPoints) == "function" then
    obj:ClearAllPoints()
  end
end

local function SafeSetTextColor(obj, c)
  if obj and c and type(obj.SetTextColor) == "function" then
    obj:SetTextColor(c[1], c[2], c[3], c[4] or 1)
  end
end

local function SafeShow(obj)
  if obj and type(obj.Show) == "function" then obj:Show() end
end

local function SafeHide(obj)
  if obj and type(obj.Hide) == "function" then obj:Hide() end
end

local function SafeCreateTexture(frame, layer, sub)
  if not frame or type(frame.CreateTexture) ~= "function" then return nil end
  return frame:CreateTexture(nil, layer or "ARTWORK", nil, sub or 0)
end

local function SafeCreateFontString(frame, layer, fontObj)
  if not frame or type(frame.CreateFontString) ~= "function" then return nil end
  return frame:CreateFontString(nil, layer or "OVERLAY", fontObj or "GameFontHighlightSmall")
end

local function PaintNode(node, bg, bd)
  if not node then return end
  if type(node.SetBackdrop) == "function" then
    if not node._backdropApplied then
      node:SetBackdrop(FLAT_BACKDROP)
      node._backdropApplied = true
    end
    if type(node.SetBackdropColor) == "function" then
      node:SetBackdropColor(bg[1], bg[2], bg[3], bg[4] or 0.98)
    end
    if type(node.SetBackdropBorderColor) == "function" then
      node:SetBackdropBorderColor(bd[1], bd[2], bd[3], bd[4] or 1.0)
    end
  else
    SetSolid(node._fbBorder, bd)
    SetSolid(node._fbBg, bg)
  end
end

-- Pure headless-testable helper: compute clamped progress fraction (0..1).
function StepBar.ComputeProgress(currentStep, stepCount)
  local count = math.floor(tonumber(stepCount) or 5)
  local step = math.floor(tonumber(currentStep) or 0)
  if count <= 1 then
    return (step >= 1) and 1 or 0
  end
  if step <= 0 then
    return 0
  end
  local p = (step - 1) / (count - 1)
  if p < 0 then return 0 end
  if p > 1 then return 1 end
  return p
end

-- Pure headless-testable helper: map active rider state to step (0..5) and caption.
function StepBar.RiderStep(active, pendingInvite, pendingSummon)
  if type(active) ~= "table" then
    return 0, ""
  end
  local st = NormalizeStage(active.stage)
  local price = math.floor(tonumber(active.price) or 0)
  if st == "done" then
    return 5, "Done - rate & finish"
  elseif st == "paid" then
    return 5, "Paid - thank, rate & leave"
  elseif st == "arrived" then
    if price <= 0 then
      return 5, "Free ride - thank, rate & leave"
    end
    return 4, "Pay summoner via trade"
  elseif IsTruthyFlag(pendingSummon) then
    return 3, "Accept summon popup"
  elseif st == "summon_accepted" then
    return 3, "Teleporting to destination"
  elseif st == "portal" then
    return 3, "Portal ready - accept summon"
  elseif st == "summoning" then
    return 3, "Warlock casting summon"
  elseif st == "failed" then
    return 3, "Summon failed - waiting retry"
  elseif IsTruthyFlag(pendingInvite) then
    return 2, "Accept group invite"
  elseif st == "ingroup" then
    return 2, "In group - waiting for summon"
  elseif st == "invited" then
    return 2, "Invite sent - join group"
  elseif st == "accepted" then
    return 2, "Accepted - waiting invite"
  end
  return 1, "Summon requested"
end

-- Pure headless-testable helper: map driver queue entry + tradeState to step (0..5) and caption.
function StepBar.DriverStep(entry, tradeState)
  if type(entry) ~= "table" then
    return 0, ""
  end
  local st = NormalizeStage(entry.stage)
  local price = math.floor(tonumber(entry.price) or 0)
  local tradeOpen = type(tradeState) == "table" and tradeState.open
    and (not tradeState.reqId or not entry.id or tradeState.reqId == entry.id)
  if st == "paid" then
    return 5, "Paid - click Thank & Finish"
  elseif st == "done" then
    return 5, "Done"
  elseif st == "arrived" and price <= 0 then
    return 5, "Free ride - click Finish"
  elseif tradeOpen then
    return 4, "Trading - verify & confirm"
  elseif st == "arrived" then
    return 4, "Waiting for trade & payment"
  elseif st == "summon_accepted" then
    return 3, "Rider accepted - teleporting"
  elseif st == "portal" then
    return 3, "Portal up - waiting accept"
  elseif st == "summoning" then
    return 3, "Casting - crew click portal"
  elseif st == "joined" then
    return 3, "In group - click Summon"
  elseif st == "invited" then
    return 2, "Invited - waiting to join"
  elseif st == "accepted" then
    return 2, "Accepted - click Invite"
  end
  return 1, "Request received"
end

local function SetNodeUV(tex, state, accentKey)
  if not tex or type(tex.SetTexCoord) ~= "function" then return end
  if state == "done" then
    tex:SetTexCoord(0.5, 1, 0, 0.5)
  elseif state == "active" then
    if accentKey == "green" then tex:SetTexCoord(0.5, 1, 0, 0.5)
    elseif accentKey == "gold" then tex:SetTexCoord(0.5, 1, 0.5, 1)
    else tex:SetTexCoord(0, 0.5, 0.5, 1) end
  else
    tex:SetTexCoord(0, 0.5, 0, 0.5)
  end
end

local function AssetsTable()
  return (OS.UITheme and type(OS.UITheme.ASSETS) == "table") and OS.UITheme.ASSETS or nil
end

local function LayoutBar(bar, newWidth)
  local w = (type(newWidth) == "number" and newWidth > 0) and newWidth or bar._width
  local h = bar._height
  local count = bar._stepCount
  local pillSize = bar._pillSize
  local compact = bar._compact
  local trackH = compact and 12 or 18
  local fillH = compact and 7 or 10
  local capW = compact and 14 or 18

  bar._width = w
  SafeSetSize(bar, w, h)

  local halfPill = math.floor(pillSize / 2)
  local insetX
  if compact then
    insetX = halfPill + 2
  else
    insetX = math.max(halfPill + 6, math.min(34, math.floor(w / (count * 2))))
  end
  local trackSpan = math.max(1, w - 2 * insetX)
  local centerY = compact and -math.floor(h / 2) or -(halfPill + 5)

  bar._insetX = insetX
  bar._trackSpan = trackSpan
  bar._centerY = centerY
  bar._fillH = fillH

  if bar._hasTrackArt then
    if bar.trackLeft then
      SafeClearAllPoints(bar.trackLeft)
      SafeSetPoint(bar.trackLeft, "LEFT", bar, "TOPLEFT", insetX - 4, centerY)
      SafeSetSize(bar.trackLeft, capW, trackH)
    end
    if bar.trackRight then
      SafeClearAllPoints(bar.trackRight)
      SafeSetPoint(bar.trackRight, "RIGHT", bar, "TOPLEFT", insetX + trackSpan + 4, centerY)
      SafeSetSize(bar.trackRight, capW, trackH)
    end
    if bar.trackMid then
      SafeClearAllPoints(bar.trackMid)
      SafeSetPoint(bar.trackMid, "LEFT", bar.trackLeft, "RIGHT", 0, 0)
      SafeSetPoint(bar.trackMid, "RIGHT", bar.trackRight, "LEFT", 0, 0)
      SafeSetHeight(bar.trackMid, trackH)
    end
  else
    if bar.trackBorder then
      SafeClearAllPoints(bar.trackBorder)
      SafeSetPoint(bar.trackBorder, "LEFT", bar, "TOPLEFT", insetX - 1, centerY)
      SafeSetSize(bar.trackBorder, trackSpan + 2, 6)
    end
    if bar.trackBg then
      SafeClearAllPoints(bar.trackBg)
      SafeSetPoint(bar.trackBg, "LEFT", bar, "TOPLEFT", insetX, centerY)
      SafeSetSize(bar.trackBg, trackSpan, 4)
    end
  end
  if bar.trackFill then
    SafeClearAllPoints(bar.trackFill)
    SafeSetPoint(bar.trackFill, "LEFT", bar, "TOPLEFT", insetX, centerY)
    SafeSetHeight(bar.trackFill, bar._hasFillArt and fillH or 4)
  end
  if bar.trackSheen then
    SafeClearAllPoints(bar.trackSheen)
    SafeSetPoint(bar.trackSheen, "TOPLEFT", bar, "TOPLEFT", insetX, centerY + 2)
    SafeSetHeight(bar.trackSheen, 1)
  end

  local stepGap = (count > 1) and (trackSpan / (count - 1)) or 0
  for i = 1, count do
    local node = bar.nodes[i]
    if node then
      local cx = insetX + stepGap * (i - 1)
      local sz = (node.state == "active") and (pillSize + (compact and 4 or 6)) or pillSize
      SafeClearAllPoints(node)
      SafeSetPoint(node, "CENTER", bar, "TOPLEFT", cx, centerY)
      SafeSetSize(node, sz, sz)
    end
  end
end

-- Create a pooled stepped progression bar Frame.
function StepBar.Create(parent, width, stepCount, compact)
  if type(CreateFrame) ~= "function" then
    return nil
  end
  local host = parent or UIParent
  local w = (type(width) == "number" and width > 0) and width or 280
  local count = (type(stepCount) == "number" and stepCount >= 2) and math.floor(stepCount) or 5
  local isCompact = compact and true or false
  local h = isCompact and 34 or 58
  local pillSize = isCompact and 22 or 28
  local assets = AssetsTable()
  local trackArt = assets and assets.step_track or nil
  local fillArt = assets and assets.step_fill or nil
  local nodesArt = assets and assets.step_nodes or nil

  local bar = CreateFrame("Frame", nil, host)
  bar._width = w
  bar._height = h
  bar._stepCount = count
  bar._compact = isCompact
  bar._pillSize = pillSize
  bar._hasTrackArt = (trackArt ~= nil)
  bar._hasFillArt = (fillArt ~= nil)
  bar._hasNodesArt = (nodesArt ~= nil)
  bar._pulseT = 0
  bar.currentStep = 0
  bar.progress = 0
  bar.accent = "purple"
  bar.captionText = ""
  bar.nodes = {}

  if type(bar.EnableMouse) == "function" then
    bar:EnableMouse(false)
  end

  -- 3-slice carved obsidian track when step_track.tga exists; flat fallback otherwise.
  local trackBorder = SafeCreateTexture(bar, "BACKGROUND", 0)
  SetSolid(trackBorder, COLORS.trackBorder)
  bar.trackBorder = trackBorder

  local trackBg = SafeCreateTexture(bar, "BACKGROUND", 1)
  SetSolid(trackBg, COLORS.trackBg)
  bar.trackBg = trackBg

  if trackArt then
    SafeHide(trackBorder)
    SafeHide(trackBg)
    local tl = SafeCreateTexture(bar, "BACKGROUND", 1)
    if tl and type(tl.SetTexture) == "function" then
      tl:SetTexture(trackArt)
      if type(tl.SetTexCoord) == "function" then tl:SetTexCoord(0, 0.125, 0, 1) end
    end
    local tr = SafeCreateTexture(bar, "BACKGROUND", 1)
    if tr and type(tr.SetTexture) == "function" then
      tr:SetTexture(trackArt)
      if type(tr.SetTexCoord) == "function" then tr:SetTexCoord(0.875, 1, 0, 1) end
    end
    local tm = SafeCreateTexture(bar, "BACKGROUND", 1)
    if tm and type(tm.SetTexture) == "function" then
      tm:SetTexture(trackArt)
      if type(tm.SetTexCoord) == "function" then tm:SetTexCoord(0.125, 0.875, 0, 1) end
    end
    bar.trackLeft, bar.trackMid, bar.trackRight = tl, tm, tr
  end

  local trackFill = SafeCreateTexture(bar, "ARTWORK", 0)
  if fillArt and trackFill and type(trackFill.SetTexture) == "function" then
    trackFill:SetTexture(fillArt)
    if type(trackFill.SetVertexColor) == "function" then
      local c = ACCENTS.purple.tint
      trackFill:SetVertexColor(c[1], c[2], c[3], c[4])
    end
  else
    SetSolid(trackFill, ACCENTS.purple.primary)
  end
  SafeHide(trackFill)
  bar.trackFill = trackFill

  local trackSheen = SafeCreateTexture(bar, "ARTWORK", 1)
  SetSolid(trackSheen, COLORS.fillSheen)
  SafeHide(trackSheen)
  bar.trackSheen = trackSheen

  local trackTip = SafeCreateTexture(bar, "ARTWORK", 2)
  if trackTip and type(trackTip.SetTexture) == "function" then
    trackTip:SetTexture("Interface\\Cooldown\\star4")
    if type(trackTip.SetBlendMode) == "function" then trackTip:SetBlendMode("ADD") end
    local tipSz = isCompact and 16 or 22
    SafeSetSize(trackTip, tipSz, tipSz)
    if trackFill then SafeSetPoint(trackTip, "CENTER", trackFill, "RIGHT", 0, 0) end
  end
  SafeHide(trackTip)
  bar.trackTip = trackTip

  -- Optional caption FontString positioned cleanly above the bar when provided.
  local captionFS = SafeCreateFontString(bar, "OVERLAY", "GameFontHighlightSmall")
  if captionFS then
    SafeSetPoint(captionFS, "BOTTOMLEFT", bar, "TOPLEFT", 0, 2)
    SafeSetPoint(captionFS, "BOTTOMRIGHT", bar, "TOPRIGHT", 0, 2)
    if type(captionFS.SetJustifyH) == "function" then captionFS:SetJustifyH("LEFT") end
    if type(captionFS.SetWordWrap) == "function" then captionFS:SetWordWrap(false) end
    SafeSetText(captionFS, "")
    SafeHide(captionFS)
  end
  bar.caption = captionFS

  -- Pooled rune medallion nodes (1..stepCount).
  local baseLevel = (type(bar.GetFrameLevel) == "function" and bar:GetFrameLevel()) or 1
  local numFont = isCompact and "GameFontNormalSmall" or "GameFontNormal"

  for i = 1, count do
    local node = nodesArt and CreateFrame("Frame", nil, bar) or CreateFrame("Frame", nil, bar, "BackdropTemplate")
    node.index = i
    node.state = "upcoming"
    if type(node.EnableMouse) == "function" then node:EnableMouse(false) end
    if type(node.SetFrameLevel) == "function" then node:SetFrameLevel(baseLevel + 2) end

    -- Subtle outer arcane glow behind the active node (toggled via Show/Hide + sine pulse).
    local glow = SafeCreateTexture(node, "BACKGROUND", -1)
    if glow then
      SafeSetPoint(glow, "CENTER", node, "CENTER", 0, 0)
      SafeSetSize(glow, pillSize + 16, pillSize + 16)
      if type(glow.SetTexture) == "function" then
        glow:SetTexture("Interface\\Cooldown\\star4")
        if type(glow.SetBlendMode) == "function" then glow:SetBlendMode("ADD") end
        if type(glow.SetVertexColor) == "function" then
          local gc = ACCENTS.purple.glow
          glow:SetVertexColor(gc[1], gc[2], gc[3], gc[4])
        end
      else
        SetSolid(glow, ACCENTS.purple.glow)
      end
      SafeHide(glow)
    end
    node.glow = glow

    if nodesArt then
      local art = SafeCreateTexture(node, "ARTWORK", 0)
      if art then
        if type(art.SetTexture) == "function" then art:SetTexture(nodesArt) end
        SafeSetPoint(art, "TOPLEFT", node, "TOPLEFT", 0, 0)
        SafeSetPoint(art, "BOTTOMRIGHT", node, "BOTTOMRIGHT", 0, 0)
        SetNodeUV(art, "upcoming", "purple")
      end
      node.art = art
    else
      -- Fallback textures when step_nodes.tga / SetBackdrop is unavailable.
      if type(node.SetBackdrop) ~= "function" then
        local fbBorder = SafeCreateTexture(node, "BACKGROUND", 0)
        if fbBorder then
          SafeSetPoint(fbBorder, "TOPLEFT", node, "TOPLEFT", 0, 0)
          SafeSetPoint(fbBorder, "BOTTOMRIGHT", node, "BOTTOMRIGHT", 0, 0)
        end
        local fbBg = SafeCreateTexture(node, "BACKGROUND", 1)
        if fbBg then
          SafeSetPoint(fbBg, "TOPLEFT", node, "TOPLEFT", 1, -1)
          SafeSetPoint(fbBg, "BOTTOMRIGHT", node, "BOTTOMRIGHT", -1, 1)
        end
        node._fbBorder = fbBorder
        node._fbBg = fbBg
      end
      local spec = SafeCreateTexture(node, "ARTWORK", 1)
      if spec then
        SetSolid(spec, COLORS.pillSpec)
        SafeSetPoint(spec, "TOPLEFT", node, "TOPLEFT", 1, -1)
        SafeSetPoint(spec, "TOPRIGHT", node, "TOPRIGHT", -1, -1)
        SafeSetHeight(spec, 1)
      end
      node.spec = spec
    end

    local num = SafeCreateFontString(node, "OVERLAY", numFont)
    if num then
      SafeSetPoint(num, "CENTER", node, "CENTER", 0, 0)
      if type(num.SetShadowColor) == "function" then num:SetShadowColor(0, 0, 0, 1) end
      if type(num.SetShadowOffset) == "function" then num:SetShadowOffset(1, -1) end
      SafeSetText(num, tostring(i))
    end
    node.num = num

    if not isCompact then
      local lbl = SafeCreateFontString(node, "OVERLAY", "GameFontHighlightSmall")
      if lbl then
        SafeSetPoint(lbl, "TOP", node, "BOTTOM", 0, -4)
        if type(lbl.SetJustifyH) == "function" then lbl:SetJustifyH("CENTER") end
        if type(lbl.SetWordWrap) == "function" then lbl:SetWordWrap(false) end
        SafeSetText(lbl, "")
      end
      node.label = lbl
    end

    if not nodesArt then PaintNode(node, COLORS.mutedBg, COLORS.mutedBorder) end
    SafeSetTextColor(num, COLORS.mutedNum)
    if node.label then SafeSetTextColor(node.label, COLORS.mutedLabel) end

    bar.nodes[i] = node
  end

  local function StopPulse()
    if type(bar.SetScript) == "function" then bar:SetScript("OnUpdate", nil) end
  end

  local function UpdatePulse(_, elapsed)
    if type(bar.IsShown) == "function" and not bar:IsShown() then
      StopPulse()
      return
    end
    local dt = (type(elapsed) == "number" and elapsed > 0 and elapsed < 0.25) and elapsed or 0.016
    bar._pulseT = (bar._pulseT or 0) + dt
    local a = 0.52 + math.sin(bar._pulseT * 3.6) * 0.20 -- 0.32..0.72 (never SetAlpha(0))
    local activeNode = bar.nodes[bar.currentStep]
    if activeNode and activeNode.glow and type(activeNode.glow.SetAlpha) == "function" then
      activeNode.glow:SetAlpha(a)
    end
  end

  function bar:Layout(newWidth)
    LayoutBar(self, newWidth)
    if self.progress > 0 and self.trackFill then
      local fw = math.max(1, self._trackSpan * self.progress)
      SafeSetWidth(self.trackFill, fw)
      if self._hasFillArt and type(self.trackFill.SetTexCoord) == "function" then
        self.trackFill:SetTexCoord(0, math.max(0.05, self.progress), 0, 1)
      end
      if self.trackSheen then SafeSetWidth(self.trackSheen, fw) end
    end
  end

  function bar:SetState(currentStep, labels, accent, caption)
    local step = math.floor(tonumber(currentStep) or 0)
    local n = self._stepCount
    if step < 0 then step = 0 elseif step > n then step = n end

    local accentKey, theme = ResolveAccent(accent)
    local progress = StepBar.ComputeProgress(step, n)

    self.currentStep = step
    self.progress = progress
    self.accent = accentKey

    -- Update smooth flowing energy fill bar.
    if self._hasFillArt and self.trackFill and type(self.trackFill.SetVertexColor) == "function" then
      local tc = theme.tint
      self.trackFill:SetVertexColor(tc[1], tc[2], tc[3], tc[4])
    else
      SetSolid(self.trackFill, theme.primary)
    end
    if progress > 0 then
      local fillW = math.max(1, self._trackSpan * progress)
      SafeSetWidth(self.trackFill, fillW)
      if self._hasFillArt and type(self.trackFill.SetTexCoord) == "function" then
        self.trackFill:SetTexCoord(0, math.max(0.05, progress), 0, 1)
      end
      SafeShow(self.trackFill)
      if self.trackSheen then
        if self._hasFillArt then
          SafeHide(self.trackSheen)
        else
          SafeSetWidth(self.trackSheen, fillW)
          SafeShow(self.trackSheen)
        end
      end
      if self.trackTip then
        if progress < 1 then
          if type(self.trackTip.SetVertexColor) == "function" then
            local tc = theme.tint
            self.trackTip:SetVertexColor(tc[1], tc[2], tc[3], 0.90)
          end
          SafeShow(self.trackTip)
        else
          SafeHide(self.trackTip)
        end
      end
    else
      SafeHide(self.trackFill)
      SafeHide(self.trackSheen)
      SafeHide(self.trackTip)
    end

    -- Update pooled rune medallion nodes.
    local hasLabels = (type(labels) == "table")
    for i = 1, n do
      local node = self.nodes[i]
      if node then
        if hasLabels and node.label then
          SafeSetText(node.label, labels[i] or "")
        end
        if step > 0 and i < step then
          node.state = "done"
          if self._hasNodesArt then
            SetNodeUV(node.art, "done", accentKey)
          else
            PaintNode(node, COLORS.doneBg, COLORS.doneBorder)
          end
          SafeSetSize(node, self._pillSize, self._pillSize)
          SafeSetTextColor(node.num, self._hasNodesArt and COLORS.doneNum or COLORS.doneNum)
          if node.num and type(node.num.SetShadowColor) == "function" then
            node.num:SetShadowColor(1, 1, 1, 0.35)
            if type(node.num.SetShadowOffset) == "function" then node.num:SetShadowOffset(0, -1) end
          end
          if node.label then SafeSetTextColor(node.label, COLORS.doneLabel) end
          SafeHide(node.glow)
        elseif step > 0 and i == step then
          node.state = "active"
          if self._hasNodesArt then
            SetNodeUV(node.art, "active", accentKey)
          else
            PaintNode(node, theme.fill, theme.primary)
          end
          SafeSetSize(node, self._pillSize + (self._compact and 4 or 6), self._pillSize + (self._compact and 4 or 6))
          SafeSetTextColor(node.num, COLORS.activeNum)
          if node.num and type(node.num.SetShadowColor) == "function" then
            node.num:SetShadowColor(1, 1, 1, 0.35)
            if type(node.num.SetShadowOffset) == "function" then node.num:SetShadowOffset(0, -1) end
          end
          if node.label then SafeSetTextColor(node.label, COLORS.activeLabel) end
          if node.glow then
            if type(node.glow.SetVertexColor) == "function" then
              local gc = theme.glow
              node.glow:SetVertexColor(gc[1], gc[2], gc[3], gc[4])
            else
              SetSolid(node.glow, theme.glow)
            end
            SafeShow(node.glow)
          end
        else
          node.state = "upcoming"
          if self._hasNodesArt then
            SetNodeUV(node.art, "upcoming", accentKey)
          else
            PaintNode(node, COLORS.mutedBg, COLORS.mutedBorder)
          end
          SafeSetSize(node, self._pillSize, self._pillSize)
          SafeSetTextColor(node.num, COLORS.mutedNum)
          if node.num and type(node.num.SetShadowColor) == "function" then
            node.num:SetShadowColor(0, 0, 0, 0.95)
            if type(node.num.SetShadowOffset) == "function" then node.num:SetShadowOffset(1, -1) end
          end
          if node.label then SafeSetTextColor(node.label, COLORS.mutedLabel) end
          SafeHide(node.glow)
        end
      end
    end

    if step > 0 and type(self.SetScript) == "function" then
      self:SetScript("OnUpdate", UpdatePulse)
    else
      StopPulse()
    end

    -- Update optional caption line.
    if type(caption) == "string" and caption ~= "" then
      self.captionText = caption
      SafeSetText(self.caption, caption)
      SafeSetTextColor(self.caption, theme.caption)
      SafeShow(self.caption)
    else
      self.captionText = ""
      SafeSetText(self.caption, "")
      SafeHide(self.caption)
    end
  end

  if type(bar.HookScript) == "function" then
    bar:HookScript("OnHide", StopPulse)
  end

  LayoutBar(bar, w)
  bar:SetState(0, nil, "purple", nil)
  return bar
end
