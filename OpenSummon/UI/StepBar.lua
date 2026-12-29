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
    glow = { 0.659, 0.333, 0.969, 0.28 },
    caption = { 0.922, 0.867, 0.996, 1.0 },
  },
  gold = {
    primary = { 0.984, 0.749, 0.141, 1.0 },   -- #fbbf24
    fill = { 0.480, 0.330, 0.075, 0.98 },
    glow = { 0.984, 0.749, 0.141, 0.28 },
    caption = { 0.996, 0.945, 0.780, 1.0 },
  },
  green = {
    primary = { 0.204, 0.827, 0.600, 1.0 },   -- #34d399
    fill = { 0.110, 0.340, 0.245, 0.98 },
    glow = { 0.204, 0.827, 0.600, 0.28 },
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
  doneNum = { 0.431, 0.906, 0.718, 1.0 },
  doneLabel = { 0.204, 0.827, 0.600, 1.0 },
  activeNum = { 1.0, 1.0, 1.0, 1.0 },
  activeLabel = { 0.973, 0.980, 0.988, 1.0 },
  mutedBorder = { 0.200, 0.227, 0.325, 1.0 },
  mutedBg = { 0.063, 0.071, 0.102, 0.98 },
  mutedNum = { 0.460, 0.515, 0.625, 0.95 },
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

local function LayoutBar(bar, newWidth)
  local w = (type(newWidth) == "number" and newWidth > 0) and newWidth or bar._width
  local h = bar._height
  local count = bar._stepCount
  local pillSize = bar._pillSize
  local compact = bar._compact

  bar._width = w
  SafeSetSize(bar, w, h)

  local halfPill = math.floor(pillSize / 2)
  local insetX
  if compact then
    insetX = halfPill + 2
  else
    insetX = math.max(halfPill + 2, math.min(26, math.floor(w / (count * 2))))
  end
  local trackSpan = math.max(1, w - 2 * insetX)
  local centerY = compact and -math.floor(h / 2) or -(halfPill + 3)

  bar._insetX = insetX
  bar._trackSpan = trackSpan
  bar._centerY = centerY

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
  if bar.trackFill then
    SafeClearAllPoints(bar.trackFill)
    SafeSetPoint(bar.trackFill, "LEFT", bar, "TOPLEFT", insetX, centerY)
    SafeSetHeight(bar.trackFill, 4)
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
      SafeClearAllPoints(node)
      SafeSetPoint(node, "CENTER", bar, "TOPLEFT", cx, centerY)
      SafeSetSize(node, pillSize, pillSize)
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
  local h = isCompact and 26 or 38
  local pillSize = isCompact and 14 or 18

  local bar = CreateFrame("Frame", nil, host)
  bar._width = w
  bar._height = h
  bar._stepCount = count
  bar._compact = isCompact
  bar._pillSize = pillSize
  bar.currentStep = 0
  bar.progress = 0
  bar.accent = "purple"
  bar.captionText = ""
  bar.nodes = {}

  if type(bar.EnableMouse) == "function" then
    bar:EnableMouse(false)
  end

  -- Recessed 4px track with 1px stone outer border + colored fill + 1px sheen.
  local trackBorder = SafeCreateTexture(bar, "BACKGROUND", 0)
  SetSolid(trackBorder, COLORS.trackBorder)
  bar.trackBorder = trackBorder

  local trackBg = SafeCreateTexture(bar, "BACKGROUND", 1)
  SetSolid(trackBg, COLORS.trackBg)
  bar.trackBg = trackBg

  local trackFill = SafeCreateTexture(bar, "ARTWORK", 0)
  SetSolid(trackFill, ACCENTS.purple.primary)
  SafeHide(trackFill)
  bar.trackFill = trackFill

  local trackSheen = SafeCreateTexture(bar, "ARTWORK", 1)
  SetSolid(trackSheen, COLORS.fillSheen)
  SafeHide(trackSheen)
  bar.trackSheen = trackSheen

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

  -- Pooled pill nodes (1..stepCount).
  local baseLevel = (type(bar.GetFrameLevel) == "function" and bar:GetFrameLevel()) or 1
  local numFont = isCompact and "GameFontHighlightSmall" or "GameFontNormalSmall"

  for i = 1, count do
    local node = CreateFrame("Frame", nil, bar, "BackdropTemplate")
    node.index = i
    node.state = "upcoming"
    if type(node.EnableMouse) == "function" then node:EnableMouse(false) end
    if type(node.SetFrameLevel) == "function" then node:SetFrameLevel(baseLevel + 2) end

    -- Subtle outer arcane glow behind the active node (toggled via Show/Hide).
    local glow = SafeCreateTexture(node, "BACKGROUND", -1)
    if glow then
      SafeSetPoint(glow, "CENTER", node, "CENTER", 0, 0)
      SafeSetSize(glow, pillSize + 6, pillSize + 6)
      SetSolid(glow, ACCENTS.purple.glow)
      SafeHide(glow)
    end
    node.glow = glow

    -- Fallback textures when SetBackdrop is unavailable.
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

    -- Top 1px inner specular accent for flat dark chrome finish.
    local spec = SafeCreateTexture(node, "ARTWORK", 1)
    if spec then
      SetSolid(spec, COLORS.pillSpec)
      SafeSetPoint(spec, "TOPLEFT", node, "TOPLEFT", 1, -1)
      SafeSetPoint(spec, "TOPRIGHT", node, "TOPRIGHT", -1, -1)
      SafeSetHeight(spec, 1)
    end
    node.spec = spec

    local num = SafeCreateFontString(node, "OVERLAY", numFont)
    if num then
      SafeSetPoint(num, "CENTER", node, "CENTER", 0, 0)
      SafeSetText(num, tostring(i))
    end
    node.num = num

    if not isCompact then
      local lbl = SafeCreateFontString(node, "OVERLAY", "GameFontDisableSmall")
      if lbl then
        SafeSetPoint(lbl, "TOP", node, "BOTTOM", 0, -3)
        if type(lbl.SetJustifyH) == "function" then lbl:SetJustifyH("CENTER") end
        if type(lbl.SetWordWrap) == "function" then lbl:SetWordWrap(false) end
        SafeSetText(lbl, "")
      end
      node.label = lbl
    end

    PaintNode(node, COLORS.mutedBg, COLORS.mutedBorder)
    SafeSetTextColor(num, COLORS.mutedNum)
    if node.label then SafeSetTextColor(node.label, COLORS.mutedLabel) end

    bar.nodes[i] = node
  end

  function bar:Layout(newWidth)
    LayoutBar(self, newWidth)
    if self.progress > 0 and self.trackFill then
      local fw = math.max(1, self._trackSpan * self.progress)
      SafeSetWidth(self.trackFill, fw)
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

    -- Update smooth progress fill bar.
    SetSolid(self.trackFill, theme.primary)
    if progress > 0 then
      local fillW = math.max(1, self._trackSpan * progress)
      SafeSetWidth(self.trackFill, fillW)
      SafeShow(self.trackFill)
      if self.trackSheen then
        SafeSetWidth(self.trackSheen, fillW)
        SafeShow(self.trackSheen)
      end
    else
      SafeHide(self.trackFill)
      SafeHide(self.trackSheen)
    end

    -- Update pooled pill nodes.
    local hasLabels = (type(labels) == "table")
    for i = 1, n do
      local node = self.nodes[i]
      if node then
        if hasLabels and node.label then
          SafeSetText(node.label, labels[i] or "")
        end
        if step > 0 and i < step then
          node.state = "done"
          PaintNode(node, COLORS.doneBg, COLORS.doneBorder)
          SafeSetTextColor(node.num, COLORS.doneNum)
          if node.label then SafeSetTextColor(node.label, COLORS.doneLabel) end
          SafeHide(node.glow)
        elseif step > 0 and i == step then
          node.state = "active"
          PaintNode(node, theme.fill, theme.primary)
          SafeSetTextColor(node.num, COLORS.activeNum)
          if node.label then SafeSetTextColor(node.label, COLORS.activeLabel) end
          SetSolid(node.glow, theme.glow)
          SafeShow(node.glow)
        else
          node.state = "upcoming"
          PaintNode(node, COLORS.mutedBg, COLORS.mutedBorder)
          SafeSetTextColor(node.num, COLORS.mutedNum)
          if node.label then SafeSetTextColor(node.label, COLORS.mutedLabel) end
          SafeHide(node.glow)
        end
      end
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

  LayoutBar(bar, w)
  bar:SetState(0, nil, "purple", nil)
  return bar
end
