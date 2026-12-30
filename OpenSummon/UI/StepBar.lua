local _, OS = ...
local StepBar = {}
OS.StepBar = StepBar
local floor, max, sin = math.floor, math.max, math.sin
StepBar.RIDER_LABELS = { "Requested", "Join", "Accept", "Pay", "Done" }
StepBar.DRIVER_LABELS = { "Request", "Join", "Summon", "Pay", "Finish" }
local CL_TRK = { edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 8, insets = { left = 2, right = 2, top = 2, bottom = 2 } }
local CL_ACC = {
 purple = { tint = { 0.26, 0.58, 0.94, 1 }, glow = { 0.26, 0.58, 0.94, 0.45 }, caption = { 1, 0.86, 0.35, 1 }, act = { 0.18, 0.44, 0.84, 1 } },
 green = { tint = { 0.20, 0.85, 0.32, 1 }, glow = { 0.20, 0.85, 0.32, 0.45 }, caption = { 0.65, 0.95, 0.70, 1 }, act = { 0.16, 0.68, 0.28, 1 } },
}
local C_CL = {
 w = { 1, 1, 1, 1 }, dl = { 0.25, 0.88, 0.35, 1 }, al = { 1, 0.82, 0, 1 }, mn = { 0.76, 0.72, 0.62, 1 }, ml = { 0.62, 0.58, 0.50, 0.90 },
 da = { 0.16, 0.58, 0.24, 1 }, dr = { 0.75, 0.65, 0.38, 1 }, ar = { 1, 0.86, 0.35, 1 }, ma = { 0.18, 0.16, 0.14, 1 }, mr = { 0.48, 0.44, 0.38, 0.90 },
}
local function IsTruthy(v) return v ~= nil and v ~= false and v ~= "" end
local function Norm(v) return type(v) == "string" and v:lower() or "" end
local function ResolveAccent(a)
 if type(a) == "string" then local k = a:lower(); if CL_ACC[k] then return k, CL_ACC[k] end end
 return "purple", CL_ACC.purple
end
local function SetCol(o, c) o:SetTextColor(c[1], c[2], c[3], c[4] or 1) end
local function VC(o, c) if o and o.SetVertexColor then o:SetVertexColor(c[1], c[2], c[3], c[4] or 1) end end
local function Sh(o, on) if o then if on then o:Show() else o:Hide() end end end
local function SetShadow(fs, r, g, b, a, ox, oy) if fs.SetShadowColor then fs:SetShadowColor(r, g, b, a) end; if fs.SetShadowOffset then fs:SetShadowOffset(ox, oy) end end
function StepBar.ComputeProgress(step, count)
 local c, s = floor(tonumber(count) or 5), floor(tonumber(step) or 0)
 if c <= 1 then return s >= 1 and 1 or 0 end
 if s <= 0 then return 0 end
 local p = (s - 1) / (c - 1); return p > 1 and 1 or p
end
function StepBar.RiderStep(a, pendInv, pendSum)
 if type(a) ~= "table" then return 0, "" end
 local st, pr = Norm(a.stage), floor(tonumber(a.price) or 0)
 if st == "done" then return 5, "Done - finish"
 elseif st == "paid" then return 5, "Paid - thank & leave"
 elseif st == "arrived" then return pr <= 0 and 5 or 4, pr <= 0 and "Free ride - thank & leave" or "Pay summoner via trade"
 elseif IsTruthy(pendSum) then return 3, "Accept summon popup"
 elseif st == "summon_accepted" then return 3, "Teleporting to destination"
 elseif st == "portal" then return 3, "Portal open - waiting clickers"
 elseif st == "summoning" then return 3, "Warlock casting summon"
 elseif st == "failed" then return 3, "Summon failed - waiting retry"
 elseif IsTruthy(pendInv) then return 2, "Accept group invite"
 elseif st == "ingroup" then return 2, "In group - waiting for summon"
 elseif st == "invited" then return 2, "Invite sent - join group"
 elseif st == "accepted" then return 2, "Accepted - waiting invite" end
 return 1, "Summon requested"
end
function StepBar.DriverStep(e, ts)
 if type(e) ~= "table" then return 0, "" end
 local st, pr = Norm(e.stage), floor(tonumber(e.price) or 0)
 local tr = type(ts) == "table" and ts.open and (not ts.reqId or not e.id or ts.reqId == e.id)
 if st == "paid" then return 5, "Paid - click Thank & Finish"
 elseif st == "arrived" and pr <= 0 then return 5, "Free ride - click Finish"
 elseif tr then return 4, "Trading - verify & confirm"
 elseif st == "arrived" then return 4, "Waiting for trade & payment"
 elseif st == "summon_accepted" then return 3, "Rider accepted - teleporting"
 elseif st == "portal" then return 3, "Portal up - waiting accept"
 elseif st == "summoning" then return 3, "Casting - crew click portal"
 elseif st == "joined" then return 3, "In group - click Summon"
 elseif st == "invited" then return 2, "Invited - waiting to join"
 elseif st == "accepted" then return 2, "Accepted - click Invite" end
 return 1, "Request received"
end
local function IsBarVisible(f)
 if type(f.IsVisible) == "function" then return f:IsVisible() and true or false end
 return not f.IsShown or f:IsShown()
end
local function LayoutBar(bar, nw)
 local w = (type(nw) == "number" and nw > 0) and nw or bar._width
 local h, n, ps, cmp = bar._height, bar._stepCount, bar._pillSize, bar._compact
 local tH, fH = cmp and 12 or 18, cmp and 7 or 10
 bar._width = w; bar:SetSize(w, h)
 local hp = floor(ps / 2)
 local ix = cmp and (hp + 2) or max(hp + 6, math.min(34, floor(w / (n * 2))))
 local span, cy = max(1, w - 2 * ix), cmp and -floor(h / 2) or -(hp + 5)
 bar._trackSpan, bar._lastFillW = span, nil
 bar.trackMid:ClearAllPoints(); bar.trackMid:SetPoint("LEFT", bar, "TOPLEFT", ix, cy); bar.trackMid:SetSize(span, max(4, tH - 4))
 if bar.classicTrackBg then bar.classicTrackBg:ClearAllPoints(); bar.classicTrackBg:SetPoint("TOPLEFT", bar.trackMid, "TOPLEFT", -2, 2); bar.classicTrackBg:SetPoint("BOTTOMRIGHT", bar.trackMid, "BOTTOMRIGHT", 2, -2) end
 bar.trackFill:ClearAllPoints(); bar.trackFill:SetPoint("LEFT", bar, "TOPLEFT", ix, cy); bar.trackFill:SetHeight(fH)
 local gap = n > 1 and (span / (n - 1)) or 0
 for i = 1, n do
  local nd = bar.nodes[i]
  if nd then
   local sz = nd.state == "active" and (ps + (cmp and 4 or 6)) or ps
   nd:ClearAllPoints(); nd:SetPoint("CENTER", bar, "TOPLEFT", ix + gap * (i - 1), cy); nd:SetSize(sz, sz)
  end
 end
end
local function PaintNode(nd, ps, sz, st, ca)
 nd:SetSize(st == "active" and sz or ps, st == "active" and sz or ps)
 if st == "done" then VC(nd.art, C_CL.da); VC(nd.ring, C_CL.dr); SetCol(nd.num, C_CL.w); if nd.label then SetCol(nd.label, C_CL.dl) end; nd.glow:Hide()
 elseif st == "active" then VC(nd.art, ca.act); VC(nd.ring, C_CL.ar); SetCol(nd.num, C_CL.w); if nd.label then SetCol(nd.label, C_CL.al) end; VC(nd.glow, ca.glow); nd.glow:Show()
 else VC(nd.art, C_CL.ma); VC(nd.ring, C_CL.mr); SetCol(nd.num, C_CL.mn); if nd.label then SetCol(nd.label, C_CL.ml) end; nd.glow:Hide() end
 SetShadow(nd.num, 0, 0, 0, 0.95, 1, -1)
end
function StepBar.Create(parent, width, stepCount, compact)
 if type(CreateFrame) ~= "function" then return nil end
 local w = (type(width) == "number" and width > 0) and width or 280
 local n, cmp = (type(stepCount) == "number" and stepCount >= 2) and floor(stepCount) or 5, compact and true or false
 local h, ps, W = cmp and 34 or 58, cmp and 22 or 28, OS.UITheme.WOW
 local bar = CreateFrame("Frame", nil, parent or UIParent)
 bar._width, bar._height, bar._stepCount, bar._compact, bar._pillSize = w, h, n, cmp, ps
 bar._pulseT, bar._pulseRunning, bar.currentStep, bar.progress, bar.accent, bar.captionText, bar.nodes = 0, false, 0, 0, "purple", "", {}
 bar:EnableMouse(false)
 local tb = CreateFrame("Frame", nil, bar, "BackdropTemplate")
 if tb.EnableMouse then tb:EnableMouse(false) end
 if tb.SetFrameLevel and bar.GetFrameLevel then tb:SetFrameLevel((bar:GetFrameLevel() or 1) + 1) end
 if tb.SetBackdrop then tb:SetBackdrop(CL_TRK); tb:SetBackdropBorderColor(0.65, 0.56, 0.38, 0.95) end
 bar.classicTrackBg = tb
 local tm = bar:CreateTexture(nil, "BACKGROUND", nil, 1); tm:SetTexture(W.statusBar); VC(tm, { 0.16, 0.13, 0.09, 1 }); bar.trackMid = tm
 local tf = bar:CreateTexture(nil, "ARTWORK", nil, 0); tf:SetTexture(W.statusBar); bar.trackFill = tf
 local tip = bar:CreateTexture(nil, "ARTWORK", nil, 2); tip:SetTexture("Interface\\Cooldown\\star4"); tip:SetBlendMode("ADD")
 tip:SetSize(cmp and 16 or 22, cmp and 16 or 22); tip:SetPoint("CENTER", tf, "RIGHT", 0, 0); bar.trackTip = tip
 local cap = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
 cap:SetPoint("BOTTOMLEFT", bar, "TOPLEFT", 0, 2); cap:SetPoint("BOTTOMRIGHT", bar, "TOPRIGHT", 0, 2); cap:SetJustifyH("LEFT"); cap:SetWordWrap(false); bar.caption = cap
 local bl, nf = bar:GetFrameLevel() or 1, cmp and "GameFontNormalSmall" or "GameFontNormal"
 for i = 1, n do
  local nd = CreateFrame("Frame", nil, bar); nd:EnableMouse(false); nd:SetFrameLevel(bl + 2)
  local gl = nd:CreateTexture(nil, "BACKGROUND", nil, -1); gl:SetPoint("CENTER", nd, "CENTER", 0, 0); gl:SetSize(ps + 16, ps + 16); gl:SetTexture("Interface\\Cooldown\\star4"); gl:SetBlendMode("ADD"); nd.glow = gl
  local ar = nd:CreateTexture(nil, "ARTWORK", nil, 0); ar:SetTexture(W.mmBg); ar:SetPoint("TOPLEFT", nd, "TOPLEFT", 0, 0); ar:SetPoint("BOTTOMRIGHT", nd, "BOTTOMRIGHT", 0, 0); nd.art = ar
  local rg = nd:CreateTexture(nil, "ARTWORK", nil, 2); rg:SetTexture(W.goldRing); rg:SetPoint("TOPLEFT", nd, "TOPLEFT", -2, 2); rg:SetPoint("BOTTOMRIGHT", nd, "BOTTOMRIGHT", 2, -2); nd.ring = rg
  local nm = nd:CreateFontString(nil, "OVERLAY", nf); nm:SetPoint("CENTER", nd, "CENTER", 0, 0); nm:SetText(tostring(i)); nd.num = nm
  if not cmp then local lb = nd:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); lb:SetPoint("TOP", nd, "BOTTOM", 0, -4); lb:SetJustifyH("CENTER"); lb:SetWordWrap(false); lb:SetText(""); nd.label = lb end
  bar.nodes[i] = nd
 end
 local acc = 0
 local function StopPulse() if bar._pulseRunning then bar._pulseRunning, acc = false, 0; bar:SetScript("OnUpdate", nil) end end
 local function UpdatePulse(_, el)
  if not IsBarVisible(bar) then StopPulse(); return end
  acc = acc + ((type(el) == "number" and el > 0 and el < 0.25) and el or 0.016); if acc < 0.05 then return end
  bar._pulseT, acc = bar._pulseT + acc, 0
  local nd = bar.nodes[bar.currentStep]; if nd and nd.glow then nd.glow:SetAlpha(0.52 + sin(bar._pulseT * 3.6) * 0.20) end
 end
 local function StartPulse()
  if bar.currentStep > 0 and IsBarVisible(bar) then if not bar._pulseRunning then bar._pulseRunning, acc = true, 0.05; bar:SetScript("OnUpdate", UpdatePulse) end
  else StopPulse() end
 end
 function bar:Layout(nw)
  LayoutBar(self, nw)
  if self.progress > 0 then local fw = max(1, self._trackSpan * self.progress); self._lastFillW = fw; self.trackFill:SetWidth(fw); self.trackFill:SetTexCoord(0, max(0.05, self.progress), 0, 1) end
 end
 function bar:SetState(step, labels, accent, caption)
  local st, cnt = floor(tonumber(step) or 0), self._stepCount
  if st < 0 then st = 0 elseif st > cnt then st = cnt end
  local ak, ca = ResolveAccent(accent)
  local p = StepBar.ComputeProgress(st, cnt)
  self.currentStep, self.progress, self.accent = st, p, ak
  if self._lastFillAccent ~= ak then self._lastFillAccent = ak; VC(self.trackFill, ca.tint); self.trackTip:SetVertexColor(ca.tint[1], ca.tint[2], ca.tint[3], 0.90) end
  if p > 0 then
   local fw = max(1, self._trackSpan * p)
   if self._lastFillW ~= fw or self._lastProgress ~= p then self._lastFillW, self._lastProgress = fw, p; self.trackFill:SetWidth(fw); self.trackFill:SetTexCoord(0, max(0.05, p), 0, 1) end
   if not self._fillShown then self._fillShown = true; self.trackFill:Show() end
   local wt = p < 1; if self._tipShown ~= wt then self._tipShown = wt; Sh(self.trackTip, wt) end
  else
   self._lastProgress, self._lastFillW = 0, 0
   if self._fillShown ~= false then self._fillShown = false; self.trackFill:Hide() end
   if self._tipShown ~= false then self._tipShown = false; self.trackTip:Hide() end
  end
  local hl, asz = type(labels) == "table", self._pillSize + (self._compact and 4 or 6)
  for i = 1, cnt do
   local nd = self.nodes[i]
   if nd then
    if hl and nd.label then local txt = labels[i] or ""; if nd._lastLabel ~= txt then nd._lastLabel = txt; nd.label:SetText(txt) end end
    local ns = (st > 0 and i < st) and "done" or ((st > 0 and i == st) and "active" or "upcoming")
    if nd._lastState ~= ns or (ns == "active" and nd._lastAccent ~= ak) then nd._lastState, nd._lastAccent, nd.state = ns, ak, ns; PaintNode(nd, self._pillSize, asz, ns, ca) end
   end
  end
  StartPulse()
  local ct = type(caption) == "string" and caption or ""; self.captionText = ct
  if ct ~= "" then
   if self._lastCaption ~= ct then self._lastCaption = ct; self.caption:SetText(ct) end
   if self._lastCapAccent ~= ak then self._lastCapAccent = ak; SetCol(self.caption, ca.caption) end
   if not self._capShown then self._capShown = true; self.caption:Show() end
  else
   if self._lastCaption ~= "" then self._lastCaption = ""; self.caption:SetText("") end
   if self._capShown ~= false then self._capShown = false; self.caption:Hide() end
  end
 end
 bar:HookScript("OnShow", StartPulse); bar:HookScript("OnHide", StopPulse)
 LayoutBar(bar, w)
 return bar
end
