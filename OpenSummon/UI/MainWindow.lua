-- OpenSummon: UI/MainWindow.lua (520x580 Concept A + 1-Button Ride/Drive + Floating Mini-HUD)
local _, OS = ...
local UI = {
  activeTab = "ride", rideMode = "choose", driverScrollOffset = 0, blockScrollOffset = 0, queueScrollOffset = 0,
  selectedReqId = nil, selectedDriverKey = nil, blockRoleIdx = 1, castButtonDirty = false,
  forceMiniHud = false, hadActiveRide = false, lastReachTick = 0,
}
OS.MainWindow = UI

local MAX_DRIVER_ROWS, MAX_QUEUE_ROWS, MAX_NET_ROWS, MAX_CREW_ROWS, MAX_BLOCK_ROWS, MAX_CONN_ROWS = 10, 3, 6, 3, 9, 8
local SUMMON_SPELL_ID, LETDOWN_TTL = 698, 86400
local RULESETS = { "EU-PvE", "EU-PvP", "EU-RP", "EU-RP-PvP", "EU-HC", "US-PvE", "US-PvP", "US-RP", "US-RP-PvP", "US-HC" }
local BLOCK_ROLES, SEATS_MODES = { "both", "driver", "rider" }, { "auto", "raid", "manual" }
local Theme = OS.UITheme
local PaintBox, QUEUE_NORM_BORDER = Theme.PaintBackdrop, { 0.220, 0.741, 0.973, 0.7 }

local function SetShown(f, on)
  if not f then return end
  if on then
    if not f:IsShown() then f:Show() end
  else
    if f:IsShown() then f:Hide() end
  end
end

local function QuickRideTipBody()
  if OS.db and OS.db.driver and OS.db.driver.autoInvite == false then return "Auto-invite must be enabled" end
  return "Opt in to the Quick Ride pool (50s - 2g)."
end

local function UpdateQrBtn(btn, onLbl, offLbl)
  if not btn then return end
  local canQr = OS.IsQuickRideEligible() and not (OS.db and OS.db.driver and OS.db.driver.autoInvite == false)
  local qrOn = canQr and OS.db and OS.db.driver and OS.db.driver.acceptQuickRides == true
  if btn.SetEnabled then btn:SetEnabled(canQr) end
  btn.text:SetText(qrOn and onLbl or offLbl)
  Theme.ApplyButtonStyle(btn, qrOn and "gold" or "subtle")
end

local function SetStepBarStateCached(sb, step, labels, accent, caption)
  if not sb or not sb.SetState then return end
  local cap = caption or ""
  if sb.currentStep == step and sb.accent == accent and sb._osLastStep == step and sb._osLastAccent == accent and sb._osLastCaption == cap and sb._osLastLabels == labels then return end
  sb._osLastStep, sb._osLastAccent, sb._osLastCaption, sb._osLastLabels = step, accent, cap, labels
  sb:SetState(step, labels, accent, caption)
end

local function RunRiderPlan()
  local plan = OS.Rider.NextButtonPlan(nil)
  if plan.kind == "summon" then OS.Rider.AcceptPendingSummon()
  elseif plan.kind == "invite" then OS.Rider.AcceptPendingInvite()
  elseif plan.kind == "trade" then OS.Rider.OpenTradeWithDriver()
  elseif plan.kind == "thanks" then OS.Rider.ThankAndLeave() end
end

local function SetTestModeEnabled(nxt)
  if OS.TestMode and type(OS.TestMode.SetEnabled) == "function" then OS.TestMode.SetEnabled(nxt)
  else OS.EnsureDB(); OS.db.ui.testMode = nxt end
end

local function SetRideCta(rb, plan, btnTitle, btnSub, dim)
  UI.lastRidePlan = plan
  local t, s = btnTitle or "", btnSub or ""
  if rb._osLastTitle ~= t then rb._osLastTitle = t; rb.text:SetText(t) end
  if rb.sub and rb._osLastSub ~= s then rb._osLastSub = s; rb.sub:SetText(s) end
  if Theme.SetSummonButtonDim then Theme.SetSummonButtonDim(rb, dim and true or false) end
end

local BuildCastButton
local function HasFocusSafe(box)
  if not box or type(box.HasFocus) ~= "function" then return false end
  local ok, f = pcall(box.HasFocus, box)
  return ok and not OS.IsSecret(f) and f and true or false
end

local function MakeLabel(parent, text, fontObj, x, y, anchor)
  local fs = parent:CreateFontString(nil, "OVERLAY", fontObj or "GameFontHighlightSmall")
  fs:SetPoint(anchor or "TOPLEFT", parent, anchor or "TOPLEFT", x or 0, y or 0)
  fs:SetText(text or "")
  return fs
end

local function MakeClip(parent, text, fontObj, lx, ty, rTarget, rAnchor, rx)
  local fs = parent:CreateFontString(nil, "OVERLAY", fontObj or "GameFontHighlightSmall")
  if ty ~= nil then
    fs:SetPoint("TOPLEFT", parent, "TOPLEFT", lx or 8, ty)
    fs:SetPoint("TOPRIGHT", rTarget or parent, rTarget and (rAnchor or "TOPLEFT") or "TOPRIGHT", rx or -8, rTarget and 0 or ty)
  else
    fs:SetPoint("LEFT", parent, "LEFT", lx or 8, 0)
    fs:SetPoint("RIGHT", rTarget or parent, rTarget and (rAnchor or "LEFT") or "RIGHT", rx or -8, 0)
  end
  if fs.SetWordWrap then fs:SetWordWrap(false) end
  if fs.SetJustifyH then fs:SetJustifyH("LEFT") end
  fs:SetText(text or "")
  return fs
end

local function MakeCard(parent, w, h, x, y, bg, bd)
  local c = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  c:SetSize(w, h)
  c:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
  PaintBox(c, bg or Theme.PALETTE.cardBg, bd or Theme.PALETTE.stoneBorder)
  return c
end

local function AttachTip(w, title, body)
  if not w then return end
  w._osTipTitle, w._osTipBody = title, body
  local function RestoreIdle(self)
    if self._osIsTab then
      local tc = self._osTabActive and Theme.PALETTE.tabActiveText or Theme.PALETTE.tabIdleText
      if self.text and self.text.SetTextColor then self.text:SetTextColor(tc[1], tc[2], tc[3], tc[4]) end
      if self._osTabGlow and not self._osTabActive then self._osTabGlow:Hide() end
    elseif not self._osSummonTex and self._osBg then
      PaintBox(self, self._osBg, self._osBorder or Theme.PALETTE.btnBorder)
    end
  end
  w:SetScript("OnEnter", function(self)
    if self._osIsTab then
      if self.text and self.text.SetTextColor and not self._osTabActive then self.text:SetTextColor(0.90, 0.92, 0.98, 1) end
      if self._osTabGlow and not self._osTabActive then self._osTabGlow:Show() end
    elseif not self._osSummonTex and self._osBg then
      local bd = (self._osVariant == "primary") and Theme.PALETTE.runeLavender or Theme.PALETTE.voidPurpleLight
      PaintBox(self, Theme.PALETTE.btnHover, bd)
    end
    if not GameTooltip or not self._osTipTitle then return end
    local tt = type(self._osTipTitle) == "function" and self._osTipTitle(self) or self._osTipTitle
    local tb = type(self._osTipBody) == "function" and self._osTipBody(self) or self._osTipBody
    if not tt or tt == "" then return end
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine(tt, 0.753, 0.518, 0.988)
    if tb and tb ~= "" then GameTooltip:AddLine(tb, 0.85, 0.88, 0.94, true) end
    GameTooltip:Show()
  end)
  w:SetScript("OnLeave", function(self)
    RestoreIdle(self)
    if GameTooltip then GameTooltip:Hide() end
  end)
  w:SetScript("OnHide", function(self)
    RestoreIdle(self)
    if GameTooltip and type(GameTooltip.IsOwned) == "function" then
      local ok, owned = pcall(GameTooltip.IsOwned, GameTooltip, self)
      if ok and owned then GameTooltip:Hide() end
    end
  end)
end

local function MakeBtn(parent, label, w, h, onClick, variant, tipTitle, tipBody)
  local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
  btn:SetSize(w, h)
  local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  fs:SetPoint("CENTER", 0, 0)
  fs:SetText(label)
  btn.text = fs
  btn:SetScript("OnClick", function(self, ...) if onClick then onClick(self, ...) end end)
  AttachTip(btn, tipTitle or label, tipBody)
  Theme.ApplyButtonStyle(btn, variant or "default")
  return btn
end

local function MakeBox(parent, w, h, onCommit)
  local box = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
  box:SetSize(w, h)
  box:SetAutoFocus(false)
  if box.SetFontObject then box:SetFontObject("ChatFontNormal") end
  if box.SetTextInsets then box:SetTextInsets(6, 6, 2, 2) end
  PaintBox(box, Theme.PALETTE.inputBg, Theme.PALETTE.stoneBorder)
  box:SetScript("OnEscapePressed", function(self) if self.ClearFocus then self:ClearFocus() end end)
  if onCommit then
    box:SetScript("OnEnterPressed", function(self) if self.ClearFocus then self:ClearFocus() end onCommit(self) end)
    box:SetScript("OnEditFocusLost", function(self) onCommit(self) end)
  end
  return box
end

local function SourceBadge(d)
  local tags, srcs = {}, d.sources or (d.adapterId and { d.adapterId }) or {}
  for i = 1, #srcs do
    local id = srcs[i]
    if id == "native" then tags[#tags + 1] = "|cff38bdf8OS|r"
    elseif id == "wuber" then tags[#tags + 1] = "|cffa855f7W|r"
    elseif id == "chat" then tags[#tags + 1] = "|cff94a3b8Chat|r"
    else tags[#tags + 1] = id end
  end
  return #tags == 0 and "[?]" or ("[" .. table.concat(tags, "+") .. "]")
end

local function StateColor(st)
  if st == "open" then return "|cff34d399available|r"
  elseif st == "busy" then return "|cfffbbf24busy|r"
  elseif st == "paused" then return "|cfffb7185paused|r" end
  return "|cff94a3b8" .. OS.Str(st, "?") .. "|r"
end

local function WaitMMSS(secs)
  local s = math.max(0, math.floor(OS.Num(secs, 0)))
  return string.format("Wait %02d:%02d", math.floor(s / 60), s % 60)
end

local cachedSummonSpellName = nil
local function SummonSpellName()
  if cachedSummonSpellName then return cachedSummonSpellName end
  if type(C_Spell) == "table" and type(C_Spell.GetSpellName) == "function" then
    local ok, nm = pcall(C_Spell.GetSpellName, SUMMON_SPELL_ID)
    if ok and not OS.IsSecret(nm) and type(nm) == "string" and nm ~= "" then
      cachedSummonSpellName = OS.Sanitize(nm, 48)
      return cachedSummonSpellName
    end
  end
  if type(GetSpellInfo) == "function" then
    local ok, nm = pcall(GetSpellInfo, SUMMON_SPELL_ID)
    if ok and not OS.IsSecret(nm) and type(nm) == "string" and nm ~= "" then
      cachedSummonSpellName = OS.Sanitize(nm, 48)
      return cachedSummonSpellName
    end
  end
  return "Ritual of Summoning"
end

local function IsMountedSafe()
  if type(IsMounted) ~= "function" then return false end
  local ok, m = pcall(IsMounted)
  return ok and not OS.IsSecret(m) and m and true or false
end

local function FindQueueEntry(reqId)
  local q = OS.Driver and OS.Driver.queue
  if not reqId or type(q) ~= "table" then return nil end
  for i = 1, #q do if q[i].id == reqId then return q[i] end end
  return nil
end

function UI.BuildSummonMacro(entry)
  local lines = {}
  if IsMountedSafe() then lines[#lines + 1] = "/dismount" end
  if entry then
    local unit = OS.Driver and OS.Driver.FindUnitToken and OS.Driver.FindUnitToken(entry.rawRider or entry.rider) or nil
    if unit then
      lines[#lines + 1] = "/target [@" .. unit .. "]"
    else
      local clean = OS.Sanitize(entry.rider or "", 48):gsub("[%[%];]", "")
      if clean ~= "" then lines[#lines + 1] = "/targetexact " .. clean end
    end
  end
  lines[#lines + 1] = "/cast " .. SummonSpellName()
  local base = table.concat(lines, "\n")
  if entry and OS.db and OS.db.driver and OS.db.driver.partyCallout then
    local dCfg = OS.db.driver
    local tpl = OS.Str(dCfg.partyText, "")
    if tpl ~= "" then
      local msg = OS.FormatTemplate(tpl, {
        rider = entry.rider, driver = OS.PlayerName(),
        dest = OS.Str(dCfg.dest, ""), price = entry.price or math.floor(OS.Num(dCfg.price, 0)),
      })
      local avail = 255 - #base - 4
      if msg ~= "" and avail > 0 then
        local trimmed = OS.TruncUtf8(msg, avail)
        if trimmed ~= "" then base = base .. "\n/p " .. trimmed end
      end
    end
  end
  return #base > 255 and OS.TruncUtf8(base, 255) or base
end

-- Floating Driver Mini-HUD (sole active shift window) + Queue Drawer ---------
local function UpdateMiniAdButton()
  local mh = UI.miniHud
  if not mh or not mh.postAdBtn then return end
  local chat = OS.AdapterHost.Get("chat")
  local cd = (chat and chat.ServicesCooldownRemaining) and chat.ServicesCooldownRemaining() or 0
  local txt = cd > 0 and WaitMMSS(cd) or "Post Ad"
  if mh.postAdBtn._osLastTxt ~= txt then mh.postAdBtn._osLastTxt = txt; mh.postAdBtn.text:SetText(txt) end
end

local function UpdateMiniReachBadge()
  local mh = UI.miniHud
  if not mh or not mh.reachBtn or not OS.Driver or not OS.Driver.ReachabilityStatus then return end
  local rs = OS.Driver.ReachabilityStatus()
  mh.lastReachSummary = rs.summary or "Checking"
  mh.lastReachFix = rs.fixText or "Open 6-check live reachability status."
  local lbl = (rs.level == "ok") and "Visible" or ((rs.level == "bad") and "Fix" or "Check")
  local rv = (rs.level == "ok") and "success" or ((rs.level == "bad") and "danger" or "default")
  mh.reachBtn.text:SetText(lbl)
  Theme.ApplyButtonStyle(mh.reachBtn, rv)
end

local function PositionQueueDrawer(mh, drawerH)
  local dr = mh and mh.queueDrawer
  if not dr then return end
  dr:ClearAllPoints()
  local bottom = (type(mh.GetBottom) == "function") and mh:GetBottom() or nil
  if type(bottom) == "number" and bottom < (drawerH + 12) then
    local left = (type(mh.GetLeft) == "function") and mh:GetLeft() or nil
    local screenW = (UIParent and type(UIParent.GetWidth) == "function") and UIParent:GetWidth() or 1024
    if type(left) == "number" and (left + 416) > (screenW - 428) then
      dr:SetPoint("TOPRIGHT", mh, "TOPLEFT", -4, 0)
    else
      dr:SetPoint("TOPLEFT", mh, "TOPRIGHT", 4, 0)
    end
  else
    dr:SetPoint("TOP", mh, "BOTTOM", 0, -4)
  end
end

local function SetQBtn(btn, lbl, var, tip, fn)
  btn.text:SetText(lbl)
  btn.actionFn, btn._osTipTitle, btn._osTipBody = fn, lbl, tip
  Theme.ApplyButtonStyle(btn, var)
  btn:Show()
end

local function RefreshQueueDrawer()
  local mh = UI.miniHud
  if not mh or not mh.queueDrawer then return end
  local dr = mh.queueDrawer
  local q = (OS.Driver and OS.Driver.queue) or {}
  if not mh:IsShown() or #q == 0 then UI.queueScrollOffset = 0; dr:Hide(); return end
  local chat, maxOff = OS.AdapterHost.Get("chat"), math.max(0, #q - MAX_QUEUE_ROWS)
  UI.queueScrollOffset = math.max(0, math.min(UI.queueScrollOffset, maxOff))
  local visible, hasMore = math.min(MAX_QUEUE_ROWS, #q), (#q > MAX_QUEUE_ROWS)
  local drawerH = 12 + visible * 50 + (hasMore and 16 or 0)
  dr:SetSize(416, drawerH)
  PositionQueueDrawer(mh, drawerH)

  for i = 1, MAX_QUEUE_ROWS do
    local row, qIdx = dr.rows[i], UI.queueScrollOffset + i
    local e = q[qIdx]
    if e then
      local isSel = (e.id == UI.selectedReqId)
      PaintBox(row, isSel and Theme.PALETTE.cardSelected or Theme.PALETTE.cardBg,
        e.isQuickRide and Theme.PALETTE.goldBorder or (isSel and Theme.PALETTE.voidPurpleLight or QUEUE_NORM_BORDER))
      row.reqId = e.id
      local stg, rid, rawR, dest = OS.Str(e.stage, e.status), e.id, e.rawRider or e.rider, e.dest
      row.text:SetText("#" .. qIdx .. " " .. (e.isQuickRide and "|cfffbbf24[QUICK]|r " or "|cff38bdf8[NORM]|r ") .. OS.TruncUtf8(e.rider, 16) .. " · " .. OS.FormatMoney(e.price) .. " · " .. stg)
      if stg == "queued" or e.status == "pending" then
        SetQBtn(row.btn1, "Accept", "primary", "Accept request.", function() OS.Driver.AcceptById(rid) end)
        SetQBtn(row.btn2, "Decline", "default", "Decline request.", function() OS.Driver.Decline(rid, "busy") end)
        SetQBtn(row.btn3, "Block", "danger", "Block rider locally.", function() OS.Driver.Decline(rid, "blocked"); OS.Block.Add(rawR, "rider", "", "queue_row") end)
      elseif stg == "accepted" then
        SetQBtn(row.btn1, "Invite", "primary", "Send party invite.", function() OS.Driver.OnInviteClicked(rid) end)
        SetQBtn(row.btn2, "Whisper", "default", "Open manual whisper.", function() if chat and chat.OpenWhisper then chat.OpenWhisper(rawR, dest) end end)
        SetQBtn(row.btn3, "Decline", "subtle", "Decline request.", function() OS.Driver.Decline(rid, "busy") end)
      elseif stg == "arrived" then
        if math.floor(OS.Num(e.price, 0)) > 0 then
          SetQBtn(row.btn1, "Paid", "primary", "Mark payment received (manual/crew).", function() OS.Driver.MarkPaid(rid) end)
          SetQBtn(row.btn2, "Trade", "default", "Open trade window.", function() OS.Driver.OpenTradeWith(rid) end)
        else
          SetQBtn(row.btn1, "Done", "primary", "Mark free summon complete.", function() OS.Driver.MarkDone(rid) end)
          SetQBtn(row.btn2, "Whisper", "default", "Open manual whisper.", function() if chat and chat.OpenWhisper then chat.OpenWhisper(rawR, dest) end end)
        end
        SetQBtn(row.btn3, "Kick", "danger", "Remove from group.", function() OS.Driver.KickRider(rid) end)
      else
        SetQBtn(row.btn1, "Done", "primary", "Mark summon complete.", function() OS.Driver.MarkDone(rid) end)
        SetQBtn(row.btn2, "Trade", "default", "Open trade window.", function() OS.Driver.OpenTradeWith(rid) end)
        SetQBtn(row.btn3, "Kick", "danger", "Remove from group.", function() OS.Driver.KickRider(rid) end)
      end
      row:Show()
    else row.reqId = nil; row:Hide() end
  end
  if hasMore then
    dr.moreLabel:SetText("Showing " .. (UI.queueScrollOffset + 1) .. "-" .. math.min(#q, UI.queueScrollOffset + visible) .. " of " .. #q .. " (scroll wheel)")
    dr.moreLabel:Show()
  else dr.moreLabel:Hide() end
  dr:Show()
end

local function RefreshMiniHud()
  local mh = UI.miniHud
  if not mh then return end
  OS.EnsureDB()
  local st = OS.Driver and OS.Driver.state or "closed"
  local sh = OS.Driver and OS.Driver.GetShift and OS.Driver.GetShift() or {}
  local wbOn = OS.db.driver and OS.db.driver.whisperBack and true or false
  local tmPrefix = (OS.IsTestMode and OS.IsTestMode()) and "|cfffbbf24[TEST] |r" or ""
  if st == "open" then mh.statusText:SetText(tmPrefix .. "|cff34d399AVAILABLE · " .. OS.Str(sh.dest, "") .. " · " .. OS.FormatMoney(sh.price) .. "|r")
  elseif st == "paused" then mh.statusText:SetText(tmPrefix .. "|cfffbbf24PAUSED" .. (OS.Driver.pauseReason and (" (" .. OS.Driver.pauseReason .. ")") or "") .. "|r")
  else mh.statusText:SetText(tmPrefix .. "|cff94a3b8UNAVAILABLE|r") end
  UpdateMiniReachBadge()
  mh.wbBtn.text:SetText("Whisper: " .. (wbOn and "ON" or "OFF"))
  Theme.ApplyButtonStyle(mh.wbBtn, wbOn and "primary" or "default")
  UpdateQrBtn(mh.qrBtn, "QR: ON", "QR: OFF")
  UpdateMiniAdButton()
  mh.pauseBtn.text:SetText(st == "paused" and "Resume" or "Pause")
  mh.shardsText:SetText("|cffc084fc" .. OS.ShardCount() .. " Shards|r · " .. tostring(sh.seats or 0) .. " Seats")
  if mh.stepBar and OS.StepBar and type(OS.StepBar.DriverStep) == "function" then
    local activeEntry = (UI.selectedReqId and FindQueueEntry(UI.selectedReqId)) or (OS.Driver and OS.Driver.queue and OS.Driver.queue[1]) or nil
    local step, caption = OS.StepBar.DriverStep(activeEntry, OS.Driver and OS.Driver.tradeState)
    SetStepBarStateCached(mh.stepBar, step, OS.StepBar.DRIVER_LABELS, (step >= 5) and "green" or "purple", caption)
  end
  RefreshQueueDrawer()
end

local function BuildMiniHud()
  if UI.miniHud or type(CreateFrame) ~= "function" then return UI.miniHud end
  local mh = CreateFrame("Frame", "OpenSummonMiniHud", UIParent, "BackdropTemplate")
  mh:SetSize(416, 214)
  mh:SetPoint("CENTER", UIParent, "CENTER", 260, -40)
  mh:SetFrameStrata("DIALOG")
  mh:SetMovable(true)
  mh:EnableMouse(true)
  if mh.SetClampedToScreen then mh:SetClampedToScreen(true) end
  PaintBox(mh, Theme.PALETTE.obsidian, Theme.PALETTE.stoneBorder)

  local sb = MakeCard(mh, 396, 30, 10, -10, Theme.PALETTE.inputBg, Theme.PALETTE.stoneBorder)
  mh.reachBtn = MakeBtn(sb, "Check", 74, 22, function() UI.ToggleReachModal() end, "default",
    function() return "Reachability: " .. (mh.lastReachSummary or "Checking") end,
    function() return mh.lastReachFix or "Open 6-check live reachability status." end)
  mh.reachBtn:SetPoint("RIGHT", sb, "RIGHT", -4, 0)
  mh.statusText = MakeClip(sb, "", "GameFontHighlight", 8, nil, mh.reachBtn, "LEFT", -6)

  mh.stepBar = (OS.StepBar and type(OS.StepBar.Create) == "function") and OS.StepBar.Create(mh, 396, 5, true) or nil
  if mh.stepBar then
    mh.stepBar:SetPoint("TOPLEFT", mh, "TOPLEFT", 10, -60)
  end

  -- Row 1: 144 + 6 + 98 + 6 + 142 = 396px exact
  mh.wbBtn = MakeBtn(mh, "Whisper: OFF", 144, 28, function()
    OS.EnsureDB()
    OS.db.driver.whisperBack = not (OS.db.driver.whisperBack and true or false)
    RefreshMiniHud(); if UI.frame and UI.frame:IsShown() then UI.RefreshDrive(); UI.RefreshSettings() end
  end, "default", "Whisper Back", "Opt-in auto-whisper for matching /Services demand (1x/player/hr, >=8s gap).")
  mh.wbBtn:SetPoint("TOPLEFT", mh, "TOPLEFT", 10, -100)

  mh.qrBtn = MakeBtn(mh, "QR: OFF", 98, 28, function()
    OS.EnsureDB()
    OS.Driver.SetAcceptQuickRides(not (OS.db.driver.acceptQuickRides == true))
    RefreshMiniHud(); if UI.frame and UI.frame:IsShown() then UI.RefreshDrive() end
  end, "subtle", "Quick Rides", QuickRideTipBody)
  if mh.qrBtn.SetMotionScriptsWhileDisabled then mh.qrBtn:SetMotionScriptsWhileDisabled(true) end
  mh.qrBtn:SetPoint("LEFT", mh.wbBtn, "RIGHT", 6, 0)

  mh.postAdBtn = MakeBtn(mh, "Post Ad", 142, 28, function()
    local c = OS.AdapterHost.Get("chat")
    if c and c.PostServicesAd then
      local ok, err, rem = c.PostServicesAd()
      if ok then OS.Print("Posted ad to /Services.")
      elseif err == "cooldown" and rem then OS.Print("Services cooldown: " .. WaitMMSS(rem))
      else OS.Print("Ad blocked: " .. OS.Str(err, "services_only")) end
      UpdateMiniAdButton()
    end
  end, "default", "Post /Services", "Post ad template to /Services only (cooldown enforced).")
  mh.postAdBtn:SetPoint("LEFT", mh.qrBtn, "RIGHT", 6, 0)

  -- Row 2: Pause/Resume | Shards · Seats | Stop Service
  mh.pauseBtn = MakeBtn(mh, "Pause", 100, 28, function()
    if OS.Driver.state == "paused" then OS.Driver.Resume() else OS.Driver.Pause("manual", true) end
  end, "default", "Pause / Resume", "Pause or resume taking new riders.")
  mh.pauseBtn:SetPoint("TOPLEFT", mh, "TOPLEFT", 10, -136)

  mh.stopBtn = MakeBtn(mh, "Stop Service", 124, 28, function()
    UI.forceMiniHud = false
    OS.Driver.Close()
  end, "danger", "Stop Service", "Close shift, decline queued riders, and hide Mini HUD.")
  mh.stopBtn:SetPoint("TOPRIGHT", mh, "TOPRIGHT", -10, -136)

  mh.shardsText = mh:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  mh.shardsText:SetPoint("LEFT", mh.pauseBtn, "RIGHT", 4, 0)
  mh.shardsText:SetPoint("RIGHT", mh.stopBtn, "LEFT", -4, 0)
  if mh.shardsText.SetJustifyH then mh.shardsText:SetJustifyH("CENTER") end

  -- Row 3: Grip | Setup (34 + 6 + 356 = 396px exact)
  mh.grip = MakeBtn(mh, "::", 34, 28, nil, "subtle", "Drag Mini HUD", "Drag to reposition (disabled in combat).")
  mh.grip:SetPoint("BOTTOMLEFT", mh, "BOTTOMLEFT", 10, 10)
  mh.grip:RegisterForDrag("LeftButton")
  mh.grip:SetScript("OnDragStart", function() if not OS.InCombat() then mh:StartMoving() end end)
  mh.grip:SetScript("OnDragStop", function() if not OS.InCombat() then mh:StopMovingOrSizing() end; RefreshQueueDrawer() end)

  mh.setupBtn = MakeBtn(mh, "Setup", 356, 28, function()
    UI.ShowTab("drive")
  end, "default", "Drive Setup", "Edit Destination, Price, Note, and Clicker Crew.")
  mh.setupBtn:SetPoint("LEFT", mh.grip, "RIGHT", 6, 0)

  -- Non-secure downward-hanging scrollable 2-line Queue Drawer
  local dr = CreateFrame("Frame", "OpenSummonQueueDrawer", mh, "BackdropTemplate")
  dr:SetSize(416, 62)
  dr:SetPoint("TOP", mh, "BOTTOM", 0, -4)
  dr:SetFrameStrata("DIALOG")
  if dr.EnableMouseWheel then
    dr:EnableMouseWheel(true)
    dr:SetScript("OnMouseWheel", function(_, d)
      UI.queueScrollOffset = math.max(0, UI.queueScrollOffset - (d or 0))
      RefreshQueueDrawer()
    end)
  end
  PaintBox(dr, Theme.PALETTE.obsidian, Theme.PALETTE.stoneBorder)
  dr.rows = {}
  for i = 1, MAX_QUEUE_ROWS do
    local row = CreateFrame("Button", nil, dr, "BackdropTemplate")
    row:SetSize(400, 46)
    row:SetPoint("TOPLEFT", dr, "TOPLEFT", 8, -6 - (i - 1) * 50)
    Theme.ApplyCard(row, false)
    row:SetScript("OnClick", function(self)
      if self.reqId then
        UI.selectedReqId = self.reqId
        if UI.castBtn then UI.SyncCastButton() else RefreshQueueDrawer() end
      end
    end)
    row.text = MakeClip(row, "", "GameFontHighlightSmall", 6, -4, nil, nil, -6)
    row.btn1 = MakeBtn(row, "Accept", 126, 20, function(self) if self.actionFn then self.actionFn() end end, "primary", "Action", "Contextual queue action.")
    row.btn1:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 6, 4)
    row.btn2 = MakeBtn(row, "Decline", 126, 20, function(self) if self.actionFn then self.actionFn() end end, "default", "Action", "Contextual queue action.")
    row.btn2:SetPoint("LEFT", row.btn1, "RIGHT", 5, 0)
    row.btn3 = MakeBtn(row, "Block", 126, 20, function(self) if self.actionFn then self.actionFn() end end, "subtle", "Action", "Contextual queue action.")
    row.btn3:SetPoint("LEFT", row.btn2, "RIGHT", 5, 0)
    row:Hide()
    dr.rows[i] = row
  end
  dr.moreLabel = dr:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  dr.moreLabel:SetPoint("BOTTOM", dr, "BOTTOM", 0, 4)
  dr.moreLabel:Hide()
  dr:Hide()
  mh.queueDrawer = dr

  mh:Hide()
  UI.miniHud = mh
  return mh
end

-- Permanently anchored 1-button Driver CTA above OpenSummonMiniHud ----------
function UI.SyncCastButton()
  if not UI.castBtn and not OS.InCombat() and type(BuildCastButton) == "function" then BuildCastButton() end
  local btn = UI.castBtn
  if not btn then return end
  local isOpen = (OS.Driver and OS.Driver.state ~= "closed") and true or false
  if not isOpen then UI.forceMiniHud = false end

  if UI.miniHud then SetShown(UI.miniHud, isOpen or UI.forceMiniHud); RefreshMiniHud() end
  local inCombat = OS.InCombat()
  SetShown(btn.combatLabel, inCombat and isOpen)
  if Theme.SetSummonButtonDim then Theme.SetSummonButtonDim(btn, inCombat) end
  if inCombat then
    if Theme.SetButtonAttention then Theme.SetButtonAttention(btn, false) end
    UI.castButtonDirty = true; return
  end
  local wasDirty = UI.castButtonDirty
  UI.castButtonDirty = false
  local plan = (OS.Driver and OS.Driver.NextButtonPlan) and OS.Driver.NextButtonPlan(UI.BuildSummonMacro, UI.selectedReqId)
    or { mode = "idle", title = "Unavailable", sub = "Start Summon Service in Drive", macro = "", reqId = nil }
  UI.lastDrivePlan, btn.boundReqId, btn.actionMode = plan, plan.reqId, plan.mode
  if btn.SetAttribute then
    local macroTxt = (OS.IsTestMode and OS.IsTestMode()) and "" or (plan.macro or "")
    if wasDirty or btn._osLastMacro ~= macroTxt then btn._osLastMacro = macroTxt; btn:SetAttribute("macrotext", macroTxt) end
  end
  local t, s = plan.title or "", plan.sub or ""
  if btn.text and btn._osLastTitle ~= t then btn._osLastTitle = t; btn.text:SetText(t) end
  if btn.sub and btn._osLastSub ~= s then btn._osLastSub = s; btn.sub:SetText(s) end
  local isQrAccept = (plan.mode == "invite" and plan.isQuickRide == true)
  if Theme.SetSummonButtonAccent then Theme.SetSummonButtonAccent(btn, isQrAccept and "gold" or "purple") end
  local needsAct = isOpen and not inCombat and (plan.mode == "invite" or plan.mode == "summon" or plan.mode == "thanks")
  if Theme.SetButtonAttention then Theme.SetButtonAttention(btn, needsAct, (plan.mode == "thanks") and "green" or (isQrAccept and "gold" or "purple")) end
  SetShown(btn, isOpen)
end

BuildCastButton = function()
  if UI.castBtn or type(CreateFrame) ~= "function" then return UI.castBtn end
  local mh = BuildMiniHud()
  if OS.InCombat() then UI.castButtonDirty = true; return nil end
  local btn = CreateFrame("Button", "OpenSummonCastButton", UIParent, "SecureActionButtonTemplate")
  btn:SetSize(416, 66)
  btn:SetPoint("BOTTOM", mh, "TOP", 0, 6)
  btn:SetFrameStrata("DIALOG")
  if mh.GetFrameLevel and btn.SetFrameLevel then btn:SetFrameLevel((mh:GetFrameLevel() or 1) + 4) end
  btn:RegisterForClicks("LeftButtonUp")
  if btn.SetAttribute then
    btn:SetAttribute("type", "macro")
    btn:SetAttribute("useOnKeyDown", false)
    btn:SetAttribute("macrotext", "")
    btn._osLastMacro = ""
  end
  btn.text = MakeLabel(btn, "Summon Portal", "GameFontNormalLarge", 0, 0, "CENTER")
  AttachTip(btn, function() return (UI.lastDrivePlan and UI.lastDrivePlan.title) or "Summon Portal" end,
    function() return (UI.lastDrivePlan and UI.lastDrivePlan.sub) or "Shown while driving (bindable in Key Bindings)." end)
  Theme.ApplySummonButton(btn)
  local cov = CreateFrame("Frame", nil, btn)
  cov:SetAllPoints(btn)
  local clbl = cov:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  clbl:SetPoint("BOTTOM", cov, "BOTTOM", 0, 4)
  clbl:SetText("|cfffbbf24Paused during combat|r")
  cov:Hide()
  btn.combatLabel = cov
  btn.boundReqId, btn.actionMode = nil, "idle"
  btn:SetScript("PostClick", function(self, _, down)
    if down == true or OS.InCombat() or OS.IsRestricted() then return end
    local reqId = self.boundReqId
    if not reqId or not FindQueueEntry(reqId) then return end
    if self.actionMode == "thanks" then OS.Driver.OnThanksClicked(reqId)
    elseif self.actionMode == "invite" then OS.Driver.OnInviteClicked(reqId)
    elseif self.actionMode == "summon" then OS.Driver.OnSummonClicked(reqId) end
  end)
  btn:Hide()
  UI.castBtn = btn
  return btn
end

-- Tiny Floating Rider Mini HUD (1 button + bespoke StepBar, replaces Main Window on book) --
local function BuildRiderHud()
  if UI.riderHud or type(CreateFrame) ~= "function" then return UI.riderHud end
  local rh = CreateFrame("Frame", "OpenSummonRiderHud", UIParent, "BackdropTemplate")
  rh:SetSize(420, 168)
  rh:SetPoint("CENTER", UIParent, "CENTER", 0, -140)
  rh:SetFrameStrata("DIALOG")
  rh:SetMovable(true)
  rh:EnableMouse(true)
  if rh.SetClampedToScreen then rh:SetClampedToScreen(true) end
  rh:RegisterForDrag("LeftButton")
  rh:SetScript("OnDragStart", function(self) self:StartMoving() end)
  rh:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
  PaintBox(rh, Theme.PALETTE.obsidian, Theme.PALETTE.stoneBorder)

  local ab = CreateFrame("Button", "OpenSummonRiderHudBtn", rh)
  ab:SetSize(400, 62)
  ab:SetPoint("TOPLEFT", rh, "TOPLEFT", 10, -10)
  ab:RegisterForDrag("LeftButton")
  ab:SetScript("OnDragStart", function() rh:StartMoving() end)
  ab:SetScript("OnDragStop", function() rh:StopMovingOrSizing() end)
  ab.text = MakeLabel(ab, "Waiting...", "GameFontNormalLarge", 0, 0, "CENTER")
  AttachTip(ab, function() return (UI.lastRiderHudPlan and UI.lastRiderHudPlan.title) or "Summon Status" end,
    function() return (UI.lastRiderHudPlan and UI.lastRiderHudPlan.sub) or "Follow the step shown on the button." end)
  Theme.ApplySummonButton(ab)
  ab:SetScript("OnClick", function() if OS.Rider and OS.Rider.active then RunRiderPlan() end end)
  rh.actionBtn = ab

  rh.cancelBtn = MakeBtn(rh, "X", 20, 20, function() if OS.Rider and OS.Rider.Cancel then OS.Rider.Cancel() end end, "danger", "Cancel Ride", "Cancel active summon request.")
  rh.cancelBtn:SetPoint("TOPRIGHT", rh, "TOPRIGHT", -10, -77); rh.cancelBtn:Hide()
  rh.infoText = MakeClip(rh, "", "GameFontHighlight", 12, -79, rh.cancelBtn, "LEFT", -8)
  rh.stepBar = (OS.StepBar and type(OS.StepBar.Create) == "function") and OS.StepBar.Create(rh, 400, 5, false) or nil
  if rh.stepBar then rh.stepBar:SetPoint("TOPLEFT", rh, "TOPLEFT", 10, -104) end
  rh:Hide(); UI.riderHud = rh; return rh
end

function UI.SyncRiderHud()
  if not UI.riderHud and type(CreateFrame) == "function" then BuildRiderHud() end
  local rh = UI.riderHud
  if not rh then return end
  local a = OS.Rider and OS.Rider.active
  if not a then
    if rh.actionBtn and Theme.SetButtonAttention then Theme.SetButtonAttention(rh.actionBtn, false) end
    rh:Hide(); return
  end
  local plan = (OS.Rider.NextButtonPlan and OS.Rider.NextButtonPlan(nil)) or { kind = "wait", title = "Requested", sub = "", enabled = false }
  UI.lastRiderHudPlan = plan
  if rh.actionBtn then
    if rh.actionBtn.text then rh.actionBtn.text:SetText(plan.title or "Summon") end
    if rh.actionBtn.sub then rh.actionBtn.sub:SetText(plan.sub or "") end
    if Theme.SetSummonButtonDim then Theme.SetSummonButtonDim(rh.actionBtn, not plan.enabled) end
  end
  local rank = (OS.Rider.STAGE_RANK and OS.Rider.STAGE_RANK[a.stage]) or 0
  SetShown(rh.cancelBtn, rank < ((OS.Rider.STAGE_RANK and OS.Rider.STAGE_RANK.arrived) or 8))
  local step, stepCap = 1, OS.Str(a.stage, a.status)
  if OS.StepBar and type(OS.StepBar.RiderStep) == "function" then step, stepCap = OS.StepBar.RiderStep(a, OS.Rider.pendingInviteFrom, OS.Rider.pendingSummon) end
  local hudCap = OS.Str(stepCap, ""):gsub(",%s*rate%s*&", " &"):gsub("rate%s*&%s*", "")
  if rh.infoText then rh.infoText:SetText((a.isQuickRide and "|cfffbbf24[QUICK]|r " or "|cff38bdf8[NORMAL]|r ") .. OS.Str(a.dest, "") .. " (" .. OS.FormatMoney(a.price) .. ") · " .. hudCap) end
  local accent = (step >= 5) and "green" or "purple"
  if rh.stepBar then SetStepBarStateCached(rh.stepBar, step, OS.StepBar.RIDER_LABELS, accent, nil); rh.stepBar:Show() end
  if rh.actionBtn and Theme.SetButtonAttention then Theme.SetButtonAttention(rh.actionBtn, plan.enabled and true or false, accent) end
  SetShown(rh, not (UI.frame and UI.frame:IsShown()))
end

-- Ride Tab (3-way List | Map | Quick Ride switcher + 1-button flow) ----------
local function BuildRideTab(p)
  -- 3 full-width top mode buttons (152 + 4 + 152 + 4 + 152 = 464px)
  p.modeListBtn = MakeBtn(p, "List", 152, 24, function() UI.SetRideMode("drivers") end, "default", "List", "Browse all active summon drivers.")
  p.modeListBtn:SetPoint("TOPLEFT", p, "TOPLEFT", 8, -6)
  p.modeMapBtn = MakeBtn(p, "Map", 152, 24, function() UI.SetRideMode("qb_map") end, "default", "Map", "View active summon hubs on the Azeroth map.")
  p.modeMapBtn:SetPoint("LEFT", p.modeListBtn, "RIGHT", 4, 0)
  p.modeQuickBtn = MakeBtn(p, "Quick Ride", 152, 24, function() UI.SetRideMode("qb_list") end, "default", "Quick Ride", "Fair-price Quick Ride hub list.")
  p.modeQuickBtn:SetPoint("LEFT", p.modeMapBtn, "RIGHT", 4, 0)

  -- First-login 3-choice landing screen (Concept A artwork buttons)
  local cw = CreateFrame("Frame", nil, p)
  cw:SetSize(464, 404)
  cw:SetPoint("TOPLEFT", p, "TOPLEFT", 8, -40)
  MakeLabel(cw, "|cfff8fafcChoose how to find a summon|r", "GameFontNormalLarge", 0, -10, "TOP")
  local choices = {
    { key = "list", title = "List", sub = "Browse every active driver and price", mode = "drivers", asset = Theme.ASSETS.card_list, accent = "purple", w = 396, h = 90, y = -42 },
    { key = "map", title = "Map", sub = "Pick a hub on the Azeroth map", mode = "qb_map", asset = Theme.ASSETS.card_map, accent = "purple", w = 396, h = 90, y = -144 },
    { key = "quick", title = "Quick Ride", sub = "Fair-price hubs · 50s - 2g", mode = "qb_list", asset = Theme.ASSETS.card_quickride, accent = "gold", w = 464, h = 126, y = -250 },
  }
  cw.btns = {}
  for i = 1, #choices do
    local ch = choices[i]
    local cb = CreateFrame("Button", nil, cw)
    cb:SetSize(ch.w, ch.h)
    cb:SetPoint("TOP", cw, "TOP", 0, ch.y)
    cb:SetScript("OnClick", function() UI.SetRideMode(ch.mode) end)
    AttachTip(cb, ch.title, ch.sub)
    Theme.ApplyChoiceCard(cb, ch.asset, ch.accent)
    cw.btns[ch.key] = cb
  end
  cw:Hide()
  p.chooseWrap = cw

  -- Single compact filter row (464x34 at TOPLEFT 8, -34, ends -68)
  local fc = MakeCard(p, 464, 34, 8, -34)
  p.filterCard = fc
  p.filterBox = MakeBox(fc, 206, 22)
  p.filterBox:SetPoint("TOPLEFT", fc, "TOPLEFT", 8, -6)
  p.filterHint = MakeLabel(p.filterBox, "|cff64748bWhere to?|r", "GameFontHighlightSmall", 8, -5)
  p.filterBox:SetScript("OnTextChanged", function(self)
    if (self:GetText() or "") ~= "" then p.filterHint:Hide() else p.filterHint:Show() end
    if p._suppressFilterChange then return end
    UI.driverScrollOffset = 0; UI.RefreshRide(true)
  end)
  p.filterBox:SetScript("OnEnterPressed", function(self) if self.ClearFocus then self:ClearFocus() end UI.RefreshRide(true) end)

  p.clearFilterBtn = MakeBtn(fc, "X", 22, 22, function()
    p._suppressFilterChange = true
    p.filterBox:SetText("")
    p._suppressFilterChange = false
    if p.filterHint then p.filterHint:Show() end
    UI.driverScrollOffset = 0; UI.RefreshRide(true)
  end, "subtle", "Clear Filter", "Reset destination search.")
  p.clearFilterBtn:SetPoint("LEFT", p.filterBox, "RIGHT", 2, 0)

  p.pingBtn = MakeBtn(fc, "Refresh", 78, 22, function()
    local sent, rem = OS.AdapterHost.PingAll()
    if sent > 0 then OS.Print("Refreshed active networks for drivers.")
    elseif rem and rem > 0 then OS.Print("Refresh cooldown: " .. rem .. "s.") end
    UI.RefreshRide(true)
  end, "default", "Refresh Networks", "Refresh active summon networks (20s cooldown).")
  p.pingBtn:SetPoint("LEFT", p.clearFilterBtn, "RIGHT", 6, 0)

  p.countLabel = MakeClip(fc, "", "GameFontDisableSmall", 328, nil, fc, "RIGHT", -8)
  if p.countLabel.SetJustifyH then p.countLabel:SetJustifyH("RIGHT") end

  -- Active ride banner (hidden when idle)
  local b = MakeCard(p, 464, 58, 8, -72, Theme.PALETTE.bannerBg, Theme.PALETTE.voidPurpleLight)
  b.actionBtn = MakeBtn(b, "Cancel", 58, 18, function() OS.Rider.Cancel() end, "danger", "Cancel Ride", "Cancel active summon request.")
  b.actionBtn:SetPoint("TOPRIGHT", b, "TOPRIGHT", -6, -4)
  b.actionBtn:Hide()
  b.text = MakeClip(b, "", "GameFontHighlightSmall", 10, -7, nil, nil, -10)
  b.stepBar = (OS.StepBar and type(OS.StepBar.Create) == "function") and OS.StepBar.Create(b, 444, 5, true) or nil
  if b.stepBar then
    b.stepBar:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 10, 2)
    b.stepBar:Hide()
  end
  b.starBtns = {}
  for s = 1, 5 do
    local sb = MakeBtn(b, s .. "*", 28, 18, function() OS.Rider.RateActive(s) end, "default", s .. " Star Rating", "Save rating locally & notify driver.")
    sb:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -6 - (5 - s) * 32, 8)
    sb:Hide()
    b.starBtns[s] = sb
  end
  b:Hide()
  p.banner = b

  local lf = CreateFrame("Frame", nil, p)
  lf:SetSize(464, 300)
  lf:SetPoint("TOPLEFT", p, "TOPLEFT", 8, -72)
  if lf.EnableMouseWheel then
    lf:EnableMouseWheel(true)
    lf:SetScript("OnMouseWheel", function(_, d) UI.driverScrollOffset = math.max(0, UI.driverScrollOffset - (d or 0)); UI.RefreshRide(true) end)
  end
  p.listFrame, p.rows = lf, {}
  p.driverScroll = Theme.CreateScrollbar(lf, 8, 297, function(off) UI.driverScrollOffset = off; UI.RefreshRide(true) end)
  p.driverScroll:SetPoint("TOPRIGHT", lf, "TOPRIGHT", 0, 0)

  for i = 1, MAX_DRIVER_ROWS do
    local row = CreateFrame("Button", nil, lf, "BackdropTemplate")
    row:SetSize(464, 27)
    row:SetPoint("TOPLEFT", lf, "TOPLEFT", 0, -(i - 1) * 30)
    Theme.ApplyCard(row, false)
    row._lastW, row._lastSel, row._lastRo, row._lastFav, row._lastLine = 464, false, false, false, ""
    row:SetScript("OnClick", function(self)
      local key = self.driverKey
      if not key or UI.selectedDriverKey == key then return end
      local prev = UI.selectedDriverKey; UI.selectedDriverKey = key
      for j = 1, MAX_DRIVER_ROWS do
        local r = p.rows[j]
        if r and r.driverKey then
          if r.driverKey == prev and r._lastSel ~= false then r._lastSel = false; Theme.ApplyCard(r, false)
          elseif r.driverKey == key and r._lastSel ~= true then r._lastSel = true; Theme.ApplyCard(r, true) end
        end
      end
    end)
    row.blockBtn = MakeBtn(row, "Block", 42, 20, function(self) if self.driver then OS.Block.Add(self.driver.name, "driver", "", "ride_row") end end, "subtle", "Block Driver", "Hide driver locally.")
    row.blockBtn:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    row.favBtn = MakeBtn(row, "Fav", 42, 20, function(self)
      if self.driver then
        OS.Rider.ToggleFav(self.driver.name)
        UI.RefreshRide(true)
      end
    end, "default", "Favorite", "Pin driver locally.")
    row.favBtn:SetPoint("RIGHT", row.blockBtn, "LEFT", -4, 0)
    row.actBtn = MakeBtn(row, "Book", 56, 20, function(self)
      local d = self.driver
      if not d then return end
      if d.readOnly then
        local c = OS.AdapterHost.Get("chat")
        if c and c.OpenWhisper then c.OpenWhisper(d.name, d.dest) end
      else
        local ok, err = OS.Rider.BookDriver(d)
        if not ok then OS.Print("Book failed: " .. OS.Str(err, "error")) end
      end
    end, "primary", "Book / Whisper", "Book driver or whisper [Chat] listing.")
    row.actBtn:SetPoint("RIGHT", row.favBtn, "LEFT", -4, 0)
    row.text = MakeClip(row, "", "GameFontHighlightSmall", 8, nil, row.actBtn, "LEFT", -6)
    row:Hide()
    p.rows[i] = row
  end

  p.emptyLabel = MakeClip(p, "No drivers heard yet. Click Refresh or open Quick Ride.", "GameFontDisableSmall", 16, -94, nil, nil, -16)
  p.moreLabel = MakeClip(p, "", "GameFontDisableSmall", 16, -380, nil, nil, -16)

  local rb = CreateFrame("Button", "OpenSummonRideActionBtn", p)
  rb:SetSize(436, 46)
  rb:SetPoint("TOPLEFT", p, "TOPLEFT", 22, -408)
  rb.text = MakeLabel(rb, "Quick Ride Summons", "GameFontNormalLarge", 0, 0, "CENTER")
  AttachTip(rb, function() return (UI.lastRidePlan and UI.lastRidePlan.title) or "Quick Ride Summons" end,
    function() return (UI.lastRidePlan and UI.lastRidePlan.sub) or "Select bookings with fair drivers." end)
  Theme.ApplySummonButton(rb)
  if rb.sub then rb.sub:SetText("Select bookings with fair drivers") end
  rb:SetScript("OnClick", function()
    if OS.Rider.active then RunRiderPlan(); return end
    if UI.rideMode == "qb_list" or UI.rideMode == "qb_map" then
      local loc = OS.QuickBookMenu and OS.QuickBookMenu.lastLoc
      if loc and loc.qrAvailable then OS.Rider.QuickRideLocation(loc.key, loc.qrPrice)
      elseif loc and loc.canBookNormal then OS.Rider.QuickBookLocation(loc.key, loc.normalBookPrice) end
      return
    end
    UI.SetRideMode("qb_list")
  end)
  p.rideActionBtn = rb
end

-- Drive Tab (Pure Setup Form: vertical list of horizontal rows) --------------
local function ClearDriveFocus(p)
  for _, box in ipairs({ p.destBox, p.priceBox, p.noteBox, p.crewBox }) do
    if box and type(box.ClearFocus) == "function" then pcall(box.ClearFocus, box) end
  end
end

local function BuildDriveTab(p)
  local sc = MakeCard(p, 464, 184, 8, -6)
  MakeLabel(sc, "|cffc084fcShift Setup|r", "GameFontNormalSmall", 10, -8)

  MakeLabel(sc, "Destination:", "GameFontHighlightSmall", 10, -35)
  p.destBox = MakeBox(sc, 224, 22)
  p.destBox:SetPoint("TOPLEFT", sc, "TOPLEFT", 100, -30)
  p.currentLocBtn = MakeBtn(sc, "Current Location", 122, 22, function()
    local cur = OS.Places.Current()
    if cur and cur ~= "" then
      p.destBox:SetText(cur)
      OS.Driver.UpdateShiftFields(cur, nil, nil)
    else
      OS.Print("Could not read your current zone.")
    end
  end, "default", "Use Current Location", "Fill Destination with your current WoW zone or subzone.")
  p.currentLocBtn:SetPoint("LEFT", p.destBox, "RIGHT", 6, 0)

  MakeLabel(sc, "Price:", "GameFontHighlightSmall", 10, -65)
  p.priceBox = MakeBox(sc, 102, 22)
  p.priceBox:SetPoint("TOPLEFT", sc, "TOPLEFT", 100, -60)
  MakeClip(sc, "e.g. 1g, 1g 50s, 0 = free", "GameFontDisableSmall", 210, -65, nil, nil, -10)

  MakeLabel(sc, "Note:", "GameFontHighlightSmall", 10, -95)
  p.noteBox = MakeBox(sc, 352, 22)
  p.noteBox:SetPoint("TOPLEFT", sc, "TOPLEFT", 100, -90)

  MakeLabel(sc, "Quick Rides:", "GameFontHighlightSmall", 10, -125)
  MakeClip(sc, "Quick Ride pool: 2g / 1.5g / 1g / 50s", "GameFontDisableSmall", 100, -125, nil, nil, -112)
  p.qrOptInBtn = MakeBtn(sc, "OFF", 96, 22, function()
    OS.EnsureDB()
    OS.Driver.SetAcceptQuickRides(not (OS.db.driver.acceptQuickRides == true))
    UI.RefreshDrive(); RefreshMiniHud()
  end, "subtle", "Quick Rides", QuickRideTipBody)
  if p.qrOptInBtn.SetMotionScriptsWhileDisabled then p.qrOptInBtn:SetMotionScriptsWhileDisabled(true) end
  p.qrOptInBtn:SetPoint("TOPRIGHT", sc, "TOPRIGHT", -10, -120)

  MakeLabel(sc, "Whisper back:", "GameFontHighlightSmall", 10, -155)
  MakeClip(sc, "Auto-reply once/hr to /Services demand", "GameFontDisableSmall", 100, -155, nil, nil, -112)
  p.wbSetupBtn = MakeBtn(sc, "OFF", 96, 22, function()
    OS.EnsureDB()
    OS.db.driver.whisperBack = not (OS.db.driver.whisperBack and true or false)
    UI.RefreshDrive(); UI.RefreshSettings(); RefreshMiniHud()
  end, "default", "Whisper Back", "Opt-in auto-whisper to matching /Services demand (1x/player/hr, >=8s gap).")
  p.wbSetupBtn:SetPoint("TOPRIGHT", sc, "TOPRIGHT", -10, -150)

  -- Auto-synced Clicker Crew card (vertical stack of full-width rows, zero manual toggle)
  local cc = MakeCard(p, 464, 140, 8, -198)
  MakeLabel(cc, "|cffc084fcClicker Crew|r", "GameFontNormalSmall", 10, -10)
  p.inviteCrewBtn = MakeBtn(cc, "Invite Crew", 96, 20, function()
    local n, err = OS.Driver.InviteCrew()
    if n and n > 0 then OS.Print("Invited " .. n .. " crew member(s).")
    elseif err then OS.Print("Invite Crew failed: " .. err) end
  end, "default", "Invite Crew", "Invite listed clicker crew to party/raid.")
  p.inviteCrewBtn:SetPoint("TOPRIGHT", cc, "TOPRIGHT", -10, -6)

  local function SubmitCrewAdd()
    local ok, err = OS.Driver.AddCrew(p.crewBox:GetText())
    if ok then p.crewBox:SetText("") else OS.Print("Crew add failed: " .. OS.Str(err, "error")) end
  end
  p.crewBox = MakeBox(cc, 386, 22)
  p.crewBox:SetPoint("TOPLEFT", cc, "TOPLEFT", 10, -32)
  p.crewBox:SetScript("OnEnterPressed", function(self) SubmitCrewAdd(); if self.ClearFocus then self:ClearFocus() end end)
  p.addCrewBtn = MakeBtn(cc, "Add", 52, 22, SubmitCrewAdd, "default", "Add Crew", "Add clicker character name (max 3).")
  p.addCrewBtn:SetPoint("LEFT", p.crewBox, "RIGHT", 6, 0)

  p.crewEmptyLabel = MakeClip(cc, "Add up to 3 clicker names (Friends/Guild for pre-invite online status).", "GameFontDisableSmall", 12, -74, nil, nil, -12)
  p.crewRows = {}
  for i = 1, MAX_CREW_ROWS do
    local row = MakeCard(cc, 444, 22, 10, -60 - (i - 1) * 26, Theme.PALETTE.cardSubBg, Theme.PALETTE.btnBorder)
    row.rmBtn = MakeBtn(row, "x", 20, 16, function(self) if self.crewName then OS.Driver.RemoveCrew(self.crewName) end end, "danger", "Remove Crew", "Remove clicker from list.")
    row.rmBtn:SetPoint("RIGHT", row, "RIGHT", -3, 0)
    row.statusBadge = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.statusBadge:SetPoint("RIGHT", row.rmBtn, "LEFT", -8, 0)
    row.text = MakeClip(row, "", "GameFontHighlightSmall", 8, nil, row.statusBadge, "LEFT", -8)
    row:Hide()
    p.crewRows[i] = row
  end

  MakeClip(p, "Free seats auto-calculate from group/raid size (change Seats Mode in Settings).", "GameFontDisableSmall", 14, -350, nil, nil, -14)

  -- Single primary bottom CTA: Start Summon Service / Return to Mini HUD
  local sb = CreateFrame("Button", nil, p)
  sb:SetSize(436, 46)
  sb:SetPoint("TOPLEFT", p, "TOPLEFT", 22, -402)
  sb.text = MakeLabel(sb, "Start Summon Service", "GameFontNormalLarge", 0, 0, "CENTER")
  AttachTip(sb, "Start / Return", "Open the Mini HUD as your only active shift window.")
  Theme.ApplySummonButton(sb)
  if sb.sub then sb.sub:SetText("Opens Mini HUD & Summon Portal") end
  sb:SetScript("OnClick", function()
    local rawDest = OS.Sanitize(p.destBox:GetText(), 40)
    local rawPrice = OS.Sanitize(p.priceBox:GetText(), 24)
    local note = OS.Sanitize(p.noteBox:GetText(), 48)
    if rawDest == "" then
      OS.Print("Enter a Destination or click Current Location first.")
      return
    end
    local parsedPrice = OS.ParseMoney(rawPrice)
    if rawPrice ~= "" and rawPrice ~= "0" and parsedPrice == 0 and not rawPrice:lower():find("free", 1, true) and not rawPrice:lower():find("ask", 1, true) then
      OS.Print("Invalid Price '" .. rawPrice .. "' — use e.g. 1g, 1g 50s, or 0 for free.")
      return
    end
    ClearDriveFocus(p)
    if OS.Driver.state == "closed" then
      OS.Driver.Open(rawDest, parsedPrice, nil, note)
    else
      OS.Driver.UpdateShiftFields(rawDest, parsedPrice, note)
    end
    UI.forceMiniHud = true
    if UI.frame then UI.frame:Hide() end
    UI.SyncCastButton()
  end)
  p.startServiceBtn = sb
end

-- Connection health & one-click fix helper ------------------------------------
local function GetConnectionHealth()
  if OS.AdapterHost and type(OS.AdapterHost.ConnectionHealth) == "function" then
    local ok, h = pcall(OS.AdapterHost.ConnectionHealth)
    if ok and type(h) == "table" then return h end
  end
  return { level = "loading", summary = "Checking networks...", rows = {}, primaryFix = nil }
end

local function RunFixAndRefresh(fix)
  if not fix then return end
  if OS.AdapterHost and type(OS.AdapterHost.RunFix) == "function" then
    OS.AdapterHost.RunFix(fix)
  end
  local h = UI.RefreshConnectionBadge()
  if UI.reachModal and UI.reachModal:IsShown() then UI.RefreshReachModal(h) end
  if UI.frame and UI.frame:IsShown() then UI.RefreshAll() end
end

-- Networks Tab ----------------------------------------------------------------
local function BuildNetworksTab(p)
  p.rows = {}
  for i = 1, MAX_NET_ROWS do
    local row = MakeCard(p, 464, 48, 8, -8 - (i - 1) * 53)
    row.toggleBtn = MakeBtn(row, "Toggle", 72, 24, function(self)
      if self.adapterId then OS.AdapterHost.SetEnabled(self.adapterId, not OS.AdapterHost.IsEnabled(self.adapterId)) end
    end, "default", "Toggle Adapter", "Enable or disable network adapter.")
    row.toggleBtn:SetPoint("RIGHT", row, "RIGHT", -10, 0)
    row.fixBtn = MakeBtn(row, "Fix", 54, 24, function(self)
      if self.fix then RunFixAndRefresh(self.fix) end
    end, "warn", "Fix Network", "Run one-click fix for this network.")
    row.fixBtn:SetPoint("RIGHT", row.toggleBtn, "LEFT", -6, 0)
    row.fixBtn:Hide()
    row.title = MakeClip(row, "", "GameFontNormal", 10, -8, nil, nil, -148)
    row.meta = MakeClip(row, "", "GameFontDisableSmall", 10, -27, nil, nil, -148)
    row:Hide()
    p.rows[i] = row
  end
end

-- Blocklist Sub-view ----------------------------------------------------------
local function BuildBlocklistTab(p)
  local fc = MakeCard(p, 464, 62, 8, -6)
  MakeLabel(fc, "Name:", "GameFontHighlightSmall", 8, -13)
  p.nameBox = MakeBox(fc, 156, 22)
  p.nameBox:SetPoint("TOPLEFT", fc, "TOPLEFT", 50, -8)

  MakeLabel(fc, "Role:", "GameFontHighlightSmall", 214, -13)
  p.roleBtn = MakeBtn(fc, "both", 68, 22, function()
    UI.blockRoleIdx = (UI.blockRoleIdx % #BLOCK_ROLES) + 1
    p.roleBtn.text:SetText(BLOCK_ROLES[UI.blockRoleIdx])
  end, "default", "Block Role", "Cycle both / driver / rider.")
  p.roleBtn:SetPoint("TOPLEFT", fc, "TOPLEFT", 248, -8)

  p.addBtn = MakeBtn(fc, "Add Block", 132, 22, function()
    local ok, err = OS.Block.Add(p.nameBox:GetText(), BLOCK_ROLES[UI.blockRoleIdx] or "both", p.noteBox:GetText(), "manual")
    if ok then p.nameBox:SetText(""); p.noteBox:SetText("") else OS.Print("Block failed: " .. OS.Str(err, "invalid")) end
  end, "primary", "Add Block", "Add player to local blocklist (silent drop).")
  p.addBtn:SetPoint("TOPLEFT", fc, "TOPLEFT", 324, -8)

  MakeLabel(fc, "Note:", "GameFontHighlightSmall", 8, -39)
  p.noteBox = MakeBox(fc, 266, 22)
  p.noteBox:SetPoint("TOPLEFT", fc, "TOPLEFT", 50, -34)

  p.clearLetDownBtn = MakeBtn(fc, "Clear Let-Downs", 132, 22, function()
    OS.Rider.ClearLetDown(); OS.Print("Cleared local let-down penalties."); UI.RefreshBlocklist()
  end, "subtle", "Clear Let-Downs", "Clear active 24h let-down penalties.")
  p.clearLetDownBtn:SetPoint("TOPLEFT", fc, "TOPLEFT", 324, -34)
  p.letDownLabel = MakeClip(p, "", "GameFontDisableSmall", 10, -76, nil, nil, -10)

  local lf = CreateFrame("Frame", nil, p)
  lf:SetSize(464, 290)
  lf:SetPoint("TOPLEFT", p, "TOPLEFT", 8, -96)
  if lf.EnableMouseWheel then
    lf:EnableMouseWheel(true)
    lf:SetScript("OnMouseWheel", function(_, d) UI.blockScrollOffset = math.max(0, UI.blockScrollOffset - (d or 0)); UI.RefreshBlocklist() end)
  end
  p.rows = {}
  for i = 1, MAX_BLOCK_ROWS do
    local row = MakeCard(lf, 464, 28, 0, -(i - 1) * 32)
    row.unblockBtn = MakeBtn(row, "Unblock", 66, 20, function(self) if self.entryName then OS.Block.Remove(self.entryName) end end, "default", "Unblock", "Remove from blocklist.")
    row.unblockBtn:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    row.text = MakeClip(row, "", "GameFontHighlightSmall", 8, nil, row.unblockBtn, "LEFT", -6)
    row:Hide()
    p.rows[i] = row
  end
  p.emptyLabel = MakeClip(p, "Blocklist is empty.", "GameFontDisableSmall", 16, -110, nil, nil, -16)
  p.moreLabel = MakeClip(p, "", "GameFontDisableSmall", 24, -418, nil, nil, -24)
end

-- Settings Sub-view -----------------------------------------------------------
local function BuildSettingsTab(p)
  local sc = MakeCard(p, 464, 452, 8, -4)
  MakeClip(sc, "OpenSummons Settings (saved locally per account):", "GameFontNormal", 12, -8, nil, nil, -12)
  local function AddToggle(y, lbl, tip, getFn, setFn)
    MakeClip(sc, lbl, "GameFontHighlightSmall", 12, y - 3, nil, nil, -108)
    local btn = MakeBtn(sc, "ON", 78, 18, function() setFn(not getFn()); UI.RefreshSettings() end, "default", lbl, tip)
    btn:SetPoint("TOPRIGHT", sc, "TOPRIGHT", -12, y)
    return btn
  end

  p.autoInviteBtn = AddToggle(-25, "Auto-Invite Riders", "Invite incoming riders automatically when Available.",
    function() return OS.db.driver.autoInvite ~= false end,
    function(v)
      if OS.Driver and OS.Driver.SetAutoInvite then OS.Driver.SetAutoInvite(v) else OS.db.driver.autoInvite = v end
      UI.RefreshDrive(); UI.SyncCastButton()
    end)
  p.whisperBackBtn = AddToggle(-44, "Whisper-Back /Services", "Reply once/hr to matching public requests (opt-in).",
    function() return OS.db.driver.whisperBack and true or false end,
    function(v) OS.db.driver.whisperBack = v; UI.RefreshDrive(); RefreshMiniHud() end)
  p.autoThankBtn = AddToggle(-63, "Auto-Thank Driver (Rider)", "Whisper thanks on Thank & Leave click.",
    function() return OS.db.rider.autoThank ~= false end, function(v) OS.db.rider.autoThank = v end)
  p.soundsBtn = AddToggle(-82, "Alert Sounds & Flash", "Sound & flash on request, invite, summon.",
    function() return OS.db.driver.sounds and true or false end, function(v) OS.db.driver.sounds = v end)
  p.autoPauseBtn = AddToggle(-101, "Auto-Pause Driver Shift", "Auto-pause on combat, death, shards, AFK, taxi, instance.",
    function() return OS.db.driver.autoPause and true or false end, function(v) OS.db.driver.autoPause = v; OS.Driver.EvaluateAutoPause() end)
  p.autoLeaveBtn = AddToggle(-120, "Auto-Leave Party on Cancel", "Leave group automatically when clicking Cancel.",
    function() return OS.db.rider.autoLeaveOnCancel and true or false end, function(v) OS.db.rider.autoLeaveOnCancel = v end)
  p.partyCalloutBtn = AddToggle(-139, "Party Callout in Macro", "Append /p callout trimmed first to <=255B.",
    function() return OS.db.driver.partyCallout and true or false end, function(v) OS.db.driver.partyCallout = v; UI.SyncCastButton() end)
  p.minimapBtn = AddToggle(-158, "Show Minimap Button", "Show/hide minimap icon (/os minimap).",
    function() return OS.db.ui.showMinimap ~= false end,
    function(v) if OS.MinimapButton then OS.MinimapButton.SetShown(v) else OS.db.ui.showMinimap = v end end)
  p.mapPinsBtn = AddToggle(-177, "Show World Map Pins", "Show OpenSummons logo pins on World Map (/os mappins).",
    function() return OS.db.ui.showMapPins ~= false end,
    function(v) OS.db.ui.showMapPins = v; if OS.WorldMapPins and OS.WorldMapPins.Refresh then OS.WorldMapPins.Refresh() end end)

  MakeClip(sc, "Realm Ruleset", "GameFontHighlightSmall", 12, -205, nil, nil, -108)
  p.rulesetBtn = MakeBtn(sc, "EU-PvE", 78, 20, function()
    OS.EnsureDB()
    local cur, nxt = OS.Str(OS.db.driver.ruleset, "EU-PvE"), RULESETS[1]
    for i = 1, #RULESETS do if RULESETS[i]:lower() == cur:lower() then nxt = RULESETS[(i % #RULESETS) + 1]; break end end
    OS.db.driver.ruleset = nxt
    if OS.Driver.IsBroadcasting() then OS.AdapterHost.BroadcastShift(OS.Driver.GetShift()) end
    UI.RefreshSettings()
  end, "default", "Realm Ruleset", "Cycle EU-PvE..US-HC ruleset code.")
  p.rulesetBtn:SetPoint("TOPRIGHT", sc, "TOPRIGHT", -12, -201)

  MakeClip(sc, "Seats Mode", "GameFontHighlightSmall", 12, -229, nil, nil, -168)
  p.seatsModeBtn = MakeBtn(sc, "Auto", 78, 20, function()
    OS.EnsureDB()
    local cur, nxt = OS.Str(OS.db.driver.seatsMode, "auto"):lower(), SEATS_MODES[1]
    for i = 1, #SEATS_MODES do if SEATS_MODES[i] == cur then nxt = SEATS_MODES[(i % #SEATS_MODES) + 1]; break end end
    OS.Driver.SetSeatsMode(nxt)
    UI.RefreshSettings()
  end, "default", "Seats Mode", "Auto detects party (5) / raid (40); Manual uses the count beside it.")
  p.seatsModeBtn:SetPoint("TOPRIGHT", sc, "TOPRIGHT", -62, -225)
  p.seatsBox = MakeBox(sc, 42, 20, function(self)
    local n = math.floor(OS.Num(self:GetText(), -1))
    if n >= 0 then OS.Driver.SetSeats(n) end
    UI.RefreshSettings()
  end)
  p.seatsBox:SetPoint("TOPRIGHT", sc, "TOPRIGHT", -12, -225)

  local function SaveShards() OS.EnsureDB(); OS.db.driver.minShards = math.max(0, math.floor(OS.Num(p.minShardsBox:GetText(), 1))); OS.Driver.EvaluateAutoPause() end
  local function SaveCd() OS.EnsureDB(); OS.db.driver.adCooldown = math.max(300, math.min(1800, math.floor(OS.Num(p.adCooldownBox:GetText(), 900)))) end
  local function SaveKw() OS.EnsureDB(); local kw = OS.Sanitize(p.kwBox:GetText(), 20); if kw ~= "" then OS.db.driver.whisperKeyword = kw end end
  local function SaveAd() OS.EnsureDB(); local s = OS.Sanitize(p.adTextBox:GetText(), 180); if s ~= "" then OS.db.driver.adText = s end end
  local function SaveParty() OS.EnsureDB(); OS.db.driver.partyText = OS.Sanitize(p.partyTextBox:GetText(), 160); UI.SyncCastButton() end

  MakeLabel(sc, "Min Shards:", "GameFontHighlightSmall", 12, -255)
  p.minShardsBox = MakeBox(sc, 38, 20, function() SaveShards(); UI.RefreshSettings() end)
  p.minShardsBox:SetPoint("TOPLEFT", sc, "TOPLEFT", 84, -251)

  MakeLabel(sc, "CD(s):", "GameFontHighlightSmall", 132, -255)
  p.adCooldownBox = MakeBox(sc, 52, 20, function() SaveCd(); UI.RefreshSettings() end)
  p.adCooldownBox:SetPoint("TOPLEFT", sc, "TOPLEFT", 170, -251)

  MakeLabel(sc, "Whisper word:", "GameFontHighlightSmall", 232, -255)
  p.kwBox = MakeBox(sc, 134, 20, function() SaveKw(); UI.RefreshSettings(); UI.SyncCastButton() end)
  p.kwBox:SetPoint("TOPRIGHT", sc, "TOPRIGHT", -12, -251)

  MakeClip(sc, "/Services Ad Template ({dest}, {price}):", "GameFontHighlightSmall", 12, -277, nil, nil, -12)
  p.adTextBox = MakeBox(sc, 440, 22, SaveAd)
  p.adTextBox:SetPoint("TOPLEFT", sc, "TOPLEFT", 12, -293)

  MakeClip(sc, "Party Callout Template ({rider}, {dest}, {price}):", "GameFontHighlightSmall", 12, -321, nil, nil, -12)
  p.partyTextBox = MakeBox(sc, 440, 22, SaveParty)
  p.partyTextBox:SetPoint("TOPLEFT", sc, "TOPLEFT", 12, -337)

  p.saveBtn = MakeBtn(sc, "Save Settings", 112, 24, function()
    SaveShards(); SaveCd(); SaveKw(); SaveAd(); SaveParty(); OS.Print("Settings saved."); UI.RefreshAll()
  end, "primary", "Save Settings", "Apply numeric and template settings.")
  p.saveBtn:SetPoint("TOPLEFT", sc, "TOPLEFT", 12, -367)
  p.historyLabel = MakeClip(sc, "", "GameFontNormalSmall", 136, -373, nil, nil, -12)

  MakeClip(sc, "Test Mode (UI Sandbox)", "GameFontHighlightSmall", 12, -404, nil, nil, -108)
  p.testModeBtn = MakeBtn(sc, "OFF", 78, 20, function()
    SetTestModeEnabled(not ((OS.IsTestMode and OS.IsTestMode()) and true or false))
    UI.RefreshAll()
  end, "subtle", "Test Mode (UI Sandbox)", "Seed local synthetic drivers to test UI without sending network traffic (/os testmode).")
  p.testModeBtn:SetPoint("TOPRIGHT", sc, "TOPRIGHT", -12, -399)

  MakeClip(sc, "Keybindings: ESC -> Key Bindings -> AddOns -> OpenSummons", "GameFontDisableSmall", 12, -429, nil, nil, -12)
end

-- Refresh routines ------------------------------------------------------------
local function UpdateNavStyles()
  if not UI.tabs then return end
  local cnt = (OS.Block and OS.Block.Count) and OS.Block.Count() or 0
  if UI.tabs.blocklist and UI.tabs.blocklist.text and UI._lastBlockCnt ~= cnt then
    UI._lastBlockCnt = cnt
    UI.tabs.blocklist.text:SetText("Blocklist (" .. cnt .. ")")
  end
  for id, btn in pairs(UI.tabs) do Theme.ApplyTab(btn, id == UI.activeTab) end
end

function UI.RefreshTestBadge() SetShown(UI.testBadge, OS.IsTestMode and OS.IsTestMode()) end

function UI.RefreshConnectionBadge(health)
  if not UI.connBtn then return health end
  local h = health or GetConnectionHealth()
  local lvl = h and h.level or "loading"
  local var, lbl = (lvl == "ok") and "success" or ((lvl == "error") and "danger" or "warn"),
    (lvl == "ok") and "OK" or ((lvl == "error") and "!" or "..")
  if UI.connBtn._osLastConnLbl ~= lbl then UI.connBtn._osLastConnLbl = lbl; UI.connBtn.text:SetText(lbl) end
  Theme.ApplyButtonStyle(UI.connBtn, var)
  UI.connBtn._osTipTitle = "Connection: " .. OS.Str(h and h.summary, lvl)
  UI.connBtn._osTipBody = (h and h.primaryFix and h.primaryFix.label) and ("Click to open diagnostics · Fix: " .. h.primaryFix.label) or "Click to open Connection & Fix diagnostics."
  return h
end

function UI.RefreshRide(force)
  local p = UI.panels and UI.panels.ride
  if not p then return end
  OS.EnsureDB()
  local pingRem = OS.AdapterHost.PingCooldownRemaining and OS.AdapterHost.PingCooldownRemaining() or 0
  local pingTxt = pingRem > 0 and ("Refresh " .. pingRem .. "s") or "Refresh"
  if p.pingBtn._osLastTxt ~= pingTxt then p.pingBtn._osLastTxt = pingTxt; p.pingBtn.text:SetText(pingTxt) end

  local a, mode = OS.Rider.active, UI.rideMode or "choose"
  if mode == "choose" and a then mode, UI.rideMode = "drivers", "drivers" end
  if p._lastMode ~= mode then
    p._lastMode = mode
    if p.modeListBtn then Theme.ApplyButtonStyle(p.modeListBtn, mode == "drivers" and "tabActive" or "default") end
    if p.modeMapBtn then Theme.ApplyButtonStyle(p.modeMapBtn, mode == "qb_map" and "tabActive" or "default") end
    if p.modeQuickBtn then Theme.ApplyButtonStyle(p.modeQuickBtn, mode == "qb_list" and "tabActive" or "default") end
  end

  if mode == "choose" then
    SetShown(p.chooseWrap, true); SetShown(p.filterCard, false); p.banner:Hide()
    p.listFrame:Hide(); p.emptyLabel:Hide(); p.moreLabel:Hide(); SetShown(p.rideActionBtn, false)
    if OS.QuickBookMenu and OS.QuickBookMenu.HideAll then OS.QuickBookMenu.HideAll() end
    return
  end
  SetShown(p.chooseWrap, false); SetShown(p.filterCard, true); SetShown(p.rideActionBtn, true)

  local listY = a and -134 or -72
  if a then
    local sr = OS.Rider.STAGE_RANK or {}
    local rank, price = sr[a.stage] or 0, math.floor(OS.Num(a.price, 0))
    local canRate, showCancel = (rank >= (sr.paid or 9)) or (a.stage == "arrived" and price <= 0), rank < (sr.arrived or 8)
    local step, stepCap = 1, OS.Str(a.stage, a.status)
    if OS.StepBar and type(OS.StepBar.RiderStep) == "function" then step, stepCap = OS.StepBar.RiderStep(a, OS.Rider.pendingInviteFrom, OS.Rider.pendingSummon) end
    local qInfo = (OS.Num(a.queuePos, 0) > 0 and (" Q#" .. math.floor(a.queuePos)) or "") .. (OS.Num(a.eta, 0) > 0 and (" ~" .. math.floor(a.eta) .. "s") or "")
    p.banner.text:ClearAllPoints()
    p.banner.text:SetPoint("TOPLEFT", p.banner, "TOPLEFT", 10, -7)
    p.banner.text:SetPoint("TOPRIGHT", p.banner, "TOPRIGHT", showCancel and -70 or -10, -7)
    p.banner.text:SetText((a.isQuickRide and "|cfffbbf24[QUICK]|r " or "|cff38bdf8[NORMAL]|r ") .. a.driver .. " -> " .. a.dest .. " (" .. OS.FormatMoney(a.price) .. ") · " .. stepCap .. qInfo)
    SetShown(p.banner.actionBtn, showCancel)
    if p.banner.stepBar then
      local sbW = canRate and 276 or 444
      if p.banner.stepBar._osLastLayoutW ~= sbW then p.banner.stepBar._osLastLayoutW = sbW; p.banner.stepBar:Layout(sbW) end
      SetStepBarStateCached(p.banner.stepBar, step, OS.StepBar.RIDER_LABELS, (step >= 5) and "green" or "purple", nil)
      p.banner.stepBar:Show()
    end
    for s = 1, 5 do
      local sb = p.banner.starBtns[s]
      if canRate then Theme.ApplyButtonStyle(sb, (a.stars and s <= a.stars) and "primary" or "default"); sb:Show() else sb:Hide() end
    end
    p.banner:Show()
  else
    p.banner.actionBtn:Hide()
    if p.banner.stepBar then SetStepBarStateCached(p.banner.stepBar, 0, OS.StepBar.RIDER_LABELS, "purple", nil); p.banner.stepBar:Hide() end
    for s = 1, 5 do p.banner.starBtns[s]:Hide() end
    p.banner:Hide()
  end

  if p._lastListY ~= listY then
    p._lastListY = listY
    if OS.QuickBookMenu and OS.QuickBookMenu.SetTopOffset then OS.QuickBookMenu.SetTopOffset(listY) end
    p.listFrame:ClearAllPoints(); p.listFrame:SetPoint("TOPLEFT", p, "TOPLEFT", 8, listY); p.listFrame:SetSize(464, a and 240 or 300)
    p.emptyLabel:ClearAllPoints(); p.emptyLabel:SetPoint("TOPLEFT", p, "TOPLEFT", 16, listY - 16); p.emptyLabel:SetPoint("TOPRIGHT", p, "TOPRIGHT", -16, listY - 16)
  end

  local fltTxt = p.filterBox and p.filterBox:GetText() or ""
  if mode == "qb_list" or mode == "qb_map" then
    p.listFrame:Hide(); p.emptyLabel:Hide(); p.moreLabel:Hide()
    local selLoc, meta = nil, nil
    if OS.QuickBookMenu and OS.QuickBookMenu.Refresh then selLoc, meta = OS.QuickBookMenu.Refresh(mode, fltTxt, 0, force) end
    p.countLabel:SetText((meta and meta.totalLocations or 0) .. " hubs · |cfffbbf24" .. (meta and meta.qrLocations or 0) .. " Quick|r")
    if p.rideActionBtn then
      local inCbt = OS.InCombat()
      if a then
        local rp = OS.Rider.NextButtonPlan(nil)
        SetRideCta(p.rideActionBtn, rp, rp.title or "Ride", rp.sub or "", not rp.enabled)
      elseif selLoc and selLoc.qrAvailable then
        local sub = "Quick Ride · " .. selLoc.qrCount .. " open"
        SetRideCta(p.rideActionBtn, { title = "Quick Ride: " .. selLoc.name, sub = sub, enabled = not inCbt },
          "Quick Ride: " .. OS.TruncUtf8(selLoc.name, 16) .. " (" .. OS.FormatMoney(selLoc.qrPrice) .. ")", sub, inCbt)
      elseif selLoc and selLoc.canBookNormal then
        local sub = "No Quick Ride available · normal list"
        SetRideCta(p.rideActionBtn, { title = "Book Normal: " .. selLoc.name, sub = sub, enabled = not inCbt },
          "Book Normal: " .. OS.TruncUtf8(selLoc.name, 14) .. " (" .. OS.FormatMoney(selLoc.normalBookPrice) .. ")", sub, inCbt)
      else
        SetRideCta(p.rideActionBtn, { title = "Select a location above", sub = "Gold = Quick Ride · Blue = Normal", enabled = false },
          "Select a location above", "Gold = Quick Ride · Blue = Normal", true)
      end
      if Theme.SetButtonAttention then Theme.SetButtonAttention(p.rideActionBtn, (a ~= nil and UI.lastRidePlan and UI.lastRidePlan.enabled) and true or false, "purple") end
    end
    return
  end

  if OS.QuickBookMenu and OS.QuickBookMenu.HideAll then OS.QuickBookMenu.HideAll() end
  p.listFrame:Show(); p.moreLabel:Show()
  local drivers, visRows = OS.AdapterHost.GetDrivers(fltTxt, false, 0), a and 8 or MAX_DRIVER_ROWS
  UI.driverScrollOffset = math.min(UI.driverScrollOffset, math.max(0, #drivers - visRows))
  local hasScroll = false
  if p.driverScroll then p.driverScroll:SetHeight(visRows * 30 - 3); hasScroll = p.driverScroll:Update(UI.driverScrollOffset, visRows, #drivers) end
  local rowW, favs = hasScroll and 452 or 464, (OS.db and OS.db.rider and OS.db.rider.favs) or {}
  SetShown(p.emptyLabel, #drivers == 0)
  p.countLabel:SetText(#drivers .. (#drivers == 1 and " driver" or " drivers"))

  for i = 1, MAX_DRIVER_ROWS do
    local row, d = p.rows[i], (i <= visRows) and drivers[UI.driverScrollOffset + i] or nil
    if d then
      if row._lastW ~= rowW then row._lastW = rowW; row:SetWidth(rowW) end
      local isSel = (d.key == UI.selectedDriverKey)
      if row._lastSel ~= isSel then row._lastSel = isSel; Theme.ApplyCard(row, isSel) end
      row.driverKey = d.key
      local isFav, isRo = favs[d.key] and true or false, d.readOnly and true or false
      local line = (isFav and "|cfffbbf24*|r " or "") .. d.name .. " - " .. d.dest .. "  " .. OS.FormatMoney(d.price) .. "  " .. StateColor(d.state)
        .. ((d.seats ~= nil and d.seats == 0) and " |cfffb7185FULL|r" or "") .. " Q:" .. d.queue .. " " .. SourceBadge(d)
      if row._lastLine ~= line then row._lastLine = line; row.text:SetText(line) end
      row.actBtn.driver, row.favBtn.driver, row.blockBtn.driver = d, d, d
      if row._lastRo ~= isRo then row._lastRo = isRo; row.actBtn.text:SetText(isRo and "Whisper" or "Book"); Theme.ApplyButtonStyle(row.actBtn, isRo and "default" or "primary") end
      if row._lastFav ~= isFav then row._lastFav = isFav; row.favBtn.text:SetText(isFav and "Unfav" or "Fav") end
      if not row:IsShown() then row:Show() end
    else row.driverKey = nil; if row:IsShown() then row:Hide() end end
  end
  p.moreLabel:SetText(#drivers > visRows and ("Showing " .. (UI.driverScrollOffset + 1) .. "-" .. math.min(#drivers, UI.driverScrollOffset + visRows) .. " of " .. #drivers) or "")

  if p.rideActionBtn then
    if a and OS.Rider.NextButtonPlan then
      local rp = OS.Rider.NextButtonPlan(nil)
      SetRideCta(p.rideActionBtn, rp, rp.title or "Quick Ride Summons", rp.sub or "", not rp.enabled)
    else
      SetRideCta(p.rideActionBtn, { title = "Quick Ride Summons", sub = "Select bookings with fair drivers", enabled = true },
        "Quick Ride Summons", "Select bookings with fair drivers", false)
    end
    if Theme.SetButtonAttention then Theme.SetButtonAttention(p.rideActionBtn, (a ~= nil and UI.lastRidePlan and UI.lastRidePlan.enabled) and true or false, "purple") end
  end
end

function UI.RefreshDrive()
  local p = UI.panels and UI.panels.drive
  if not p then return end
  OS.EnsureDB()
  if not HasFocusSafe(p.destBox) then p.destBox:SetText(OS.db.driver.dest or "Orgrimmar") end
  if not HasFocusSafe(p.priceBox) then local pr = math.floor(OS.Num(OS.db.driver.price, 0)); p.priceBox:SetText(pr > 0 and OS.FormatMoney(pr) or "0") end
  if not HasFocusSafe(p.noteBox) then p.noteBox:SetText(OS.db.driver.note or "") end
  UpdateQrBtn(p.qrOptInBtn, "ON", "OFF")
  if p.wbSetupBtn then
    local wbOn = OS.db.driver.whisperBack and true or false
    p.wbSetupBtn.text:SetText(wbOn and "ON" or "OFF"); Theme.ApplyButtonStyle(p.wbSetupBtn, wbOn and "primary" or "default")
  end
  local crew = OS.Driver.CrewList()
  SetShown(p.crewEmptyLabel, #crew == 0)
  for i = 1, MAX_CREW_ROWS do
    local row, c = p.crewRows[i], crew[i]
    if c then
      row.text:SetText(OS.TruncUtf8(c.name, 26))
      row.statusBadge:SetText((c.status == "group") and "|cff34d399In Group|r" or ((c.status == "online") and "|cff38bdf8Online|r" or "|cff94a3b8Offline|r"))
      row.rmBtn.crewName = c.name; row:Show()
    else row:Hide() end
  end
  if p.startServiceBtn then p.startServiceBtn.text:SetText(OS.Driver.state ~= "closed" and "Return to Mini HUD" or "Start Summon Service") end
  if UI.reachModal and UI.reachModal:IsShown() then UI.RefreshReachModal() end
  UI.SyncCastButton()
end

local function HealthColor(level)
  if level == "ok" then return "|cff34d399"
  elseif level == "error" then return "|cfffb7185"
  elseif level == "loading" then return "|cfffbbf24" end
  return "|cff94a3b8"
end

function UI.RefreshReachModal(health)
  local m = UI.reachModal
  if not m then return end
  local h = health or GetConnectionHealth()
  local rows = (h and type(h.rows) == "table") and h.rows or {}
  local visible = math.min(MAX_CONN_ROWS, #rows)

  if m.subText then
    m.subText:SetText(HealthColor(h and h.level) .. OS.Str(h and h.summary, "Checking connection...") .. "|r")
  end

  for i = 1, MAX_CONN_ROWS do
    local row, data = m.rows[i], rows[i]
    if row and data then
      row.lbl:SetText(OS.Str(data.label, ""))
      row.val:SetText(HealthColor(data.level) .. OS.Str(data.value, "") .. "|r")
      row.val:ClearAllPoints()
      if data.fix then
        row.fixBtn.fix = data.fix
        row.fixBtn._osTipTitle = OS.Str(data.fix.label, "Fix")
        row.fixBtn._osTipBody = "Run one-click fix for " .. OS.Str(data.label, "issue") .. "."
        row.fixBtn:Show()
        row.val:SetPoint("RIGHT", row.fixBtn, "LEFT", -6, 0)
      else
        row.fixBtn.fix = nil
        row.fixBtn:Hide()
        row.val:SetPoint("RIGHT", row, "RIGHT", -8, 0)
      end
      row:Show()
    elseif row then
      row.fixBtn.fix = nil
      row.fixBtn:Hide()
      row:Hide()
    end
  end

  local rowCount = math.max(1, visible)
  local fixY = -(56 + rowCount * 24)
  m.fixCard:ClearAllPoints()
  m.fixCard:SetPoint("TOPLEFT", m, "TOPLEFT", 14, fixY)

  local showFixCard = false
  if h and h.primaryFix then
    showFixCard = true
    m.primaryFixBtn.fix = h.primaryFix
    m.primaryFixBtn._osTipTitle = OS.Str(h.primaryFix.label, "Fix")
    m.primaryFixBtn._osTipBody = "Apply recommended one-click fix."
    m.primaryFixBtn:Show()
    m.fixText:ClearAllPoints()
    m.fixText:SetPoint("LEFT", m.fixCard, "LEFT", 10, 0)
    m.fixText:SetPoint("RIGHT", m.primaryFixBtn, "LEFT", -8, 0)
    m.fixText:SetText("Fix first: " .. OS.Str(h.primaryFix.label, h.summary))
  elseif h and h.level ~= "ok" and h.summary and h.summary ~= "" then
    showFixCard = true
    m.primaryFixBtn.fix = nil
    m.primaryFixBtn:Hide()
    m.fixText:ClearAllPoints()
    m.fixText:SetPoint("LEFT", m.fixCard, "LEFT", 10, 0)
    m.fixText:SetPoint("RIGHT", m.fixCard, "RIGHT", -10, 0)
    m.fixText:SetText(h.summary)
  else
    m.primaryFixBtn.fix = nil
    m.primaryFixBtn:Hide()
  end

  if showFixCard then
    local bd = (h.level == "error") and Theme.PALETTE.dangerBorder
      or ((h.level == "loading") and Theme.PALETTE.warnBorder or Theme.PALETTE.stoneBorder)
    PaintBox(m.fixCard, Theme.PALETTE.bannerBg, bd)
    m.fixCard:Show()
    m:SetSize(380, 148 + rowCount * 24)
  else
    m.fixCard:Hide()
    m:SetSize(380, 100 + rowCount * 24)
  end
end

function UI.ToggleReachModal()
  if not UI.reachModal then
    if type(CreateFrame) ~= "function" then return end
    local m = CreateFrame("Frame", "OpenSummonReachModal", UIParent, "BackdropTemplate")
    m:SetSize(380, 296)
    m:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    m:SetFrameStrata("FULLSCREEN_DIALOG")
    m:SetMovable(true); m:EnableMouse(true); m:RegisterForDrag("LeftButton")
    if m.SetClampedToScreen then m:SetClampedToScreen(true) end
    m:SetScript("OnDragStart", function(self) self:StartMoving() end)
    m:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    PaintBox(m, Theme.PALETTE.obsidian, Theme.PALETTE.voidPurpleLight)
    MakeLabel(m, "|cfff8fafcConnection & Diagnostics|r", "GameFontNormalLarge", 14, -12)
    m.subText = MakeClip(m, "|cff94a3b8Checking network status...|r", "GameFontDisableSmall", 14, -32, nil, nil, -14)
    m.rows = {}
    for i = 1, MAX_CONN_ROWS do
      local r = MakeCard(m, 352, 22, 14, -52 - (i - 1) * 24, Theme.PALETTE.cardBg, Theme.PALETTE.stoneBorder)
      r.fixBtn = MakeBtn(r, "Fix", 52, 18, function(self)
        if self.fix then RunFixAndRefresh(self.fix) end
      end, "warn", "Fix", "Run one-click fix.")
      r.fixBtn:SetPoint("RIGHT", r, "RIGHT", -4, 0)
      r.fixBtn:Hide()
      r.lbl = MakeClip(r, "", "GameFontHighlightSmall", 8, nil, nil, nil, -175)
      r.val = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      r.val:SetPoint("RIGHT", r, "RIGHT", -8, 0)
      r:Hide()
      m.rows[i] = r
    end
    m.fixCard = MakeCard(m, 352, 42, 14, -200, Theme.PALETTE.bannerBg, Theme.PALETTE.dangerBorder)
    m.primaryFixBtn = MakeBtn(m.fixCard, "Fix", 64, 22, function(self)
      if self.fix then RunFixAndRefresh(self.fix) end
    end, "warn", "Fix", "Run recommended one-click fix.")
    m.primaryFixBtn:SetPoint("RIGHT", m.fixCard, "RIGHT", -8, 0)
    m.primaryFixBtn:Hide()
    m.fixText = m.fixCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    m.fixText:SetPoint("LEFT", m.fixCard, "LEFT", 10, 0)
    m.fixText:SetPoint("RIGHT", m.fixCard, "RIGHT", -10, 0)
    if m.fixText.SetWordWrap then m.fixText:SetWordWrap(true) end
    if m.fixText.SetJustifyH then m.fixText:SetJustifyH("LEFT") end
    local chkBtn = MakeBtn(m, "Check again", 170, 26, function()
      if OS.Driver and OS.Driver.CheckReachabilityNow then OS.Driver.CheckReachabilityNow() end
      if OS.AdapterHost and OS.AdapterHost.PingAll then OS.AdapterHost.PingAll() end
      local h = UI.RefreshConnectionBadge()
      UI.RefreshReachModal(h)
    end, "primary", "Check Again", "Send a fresh beacon and ping now.")
    chkBtn:SetPoint("BOTTOMLEFT", m, "BOTTOMLEFT", 14, 12)
    local clsBtn = MakeBtn(m, "Close", 170, 26, function() m:Hide() end, "default", "Close", "Close diagnostics.")
    clsBtn:SetPoint("BOTTOMRIGHT", m, "BOTTOMRIGHT", -14, 12)
    m:Hide()
    UI.reachModal = m
  end
  if UI.reachModal:IsShown() then UI.reachModal:Hide()
  else local h = UI.RefreshConnectionBadge(); UI.RefreshReachModal(h); UI.reachModal:Show() end
end

local function FindAdapterFix(a, on, health)
  if not a or a.isStub then return nil end
  if not on then
    return { label = "Enable " .. OS.Str(a.label, a.id), kind = "enable_nets", target = a.id }
  end
  if type(a.NeedsManualJoin) == "function" and a.NeedsManualJoin() then
    local chName = type(a.ActiveChannelName) == "function" and a.ActiveChannelName() or a.id
    return { label = "Join /" .. OS.Str(chName, a.id), kind = "join", target = OS.Str(chName, a.id) }
  end
  if health and type(health.rows) == "table" then
    local idLow = OS.Str(a.id, ""):lower()
    local lblLow = OS.Str(a.label, ""):lower()
    for i = 1, #health.rows do
      local hr = health.rows[i]
      if hr and hr.fix and hr.level ~= "ok" then
        local rl = OS.Str(hr.label, ""):lower()
        local tgtLow = OS.Str(hr.fix.target, ""):lower()
        if (hr.adapterId and hr.adapterId == a.id)
          or (idLow ~= "" and (rl:find(idLow, 1, true) or tgtLow == idLow))
          or (idLow == "native" and (rl:find("opensummon", 1, true) or rl:find("opensum", 1, true)))
          or (lblLow ~= "" and rl:find(lblLow, 1, true)) then
          return hr.fix
        end
      end
    end
  end
  return nil
end

function UI.RefreshNetworks()
  local p = UI.panels and UI.panels.networks
  if not p then return end
  OS.EnsureDB()
  local stDB, list = OS.db.stats or {}, OS.AdapterHost.List()
  local health = GetConnectionHealth()
  for i = 1, MAX_NET_ROWS do
    local row, a = p.rows[i], list[i]
    if a then
      local on = OS.AdapterHost.IsEnabled(a.id)
      local st = type(a.Stats) == "function" and a:Stats() or {}
      row.title:SetText(a.label .. "  " .. (on and "|cff34d399ON|r" or "|cff94a3b8OFF|r"))
      if a.isStub then
        row.meta:SetText(a.stubNote or "Stub")
      elseif a.id == "chat" then
        row.meta:SetText("RX: " .. (st.rx or 0) .. "  Seen: " .. (st.seen or 0) .. "  Ads: " .. (stDB.chatAdsSeen or 0) .. "  /Services: " .. (stDB.servicesPosts or 0))
      elseif a.id == "wuber" then
        local chName = type(a.ActiveChannelName) == "function" and a.ActiveChannelName() or nil
        local manual = type(a.NeedsManualJoin) == "function" and a.NeedsManualJoin() or false
        local chStr = (chName and chName ~= "") and (manual and ("  |cfffbbf24Fix: /join " .. chName .. "|r") or ("  Ch: " .. chName)) or ""
        row.meta:SetText("RX:" .. (st.rx or 0) .. " TX:" .. (st.tx or 0) .. " Seen:" .. (st.seen or 0) .. chStr)
      else
        row.meta:SetText("RX: " .. (st.rx or 0) .. "  TX: " .. (st.tx or 0) .. "  Seen: " .. (st.seen or 0) .. "  Dropped: " .. (st.dropped or 0))
      end
      row.toggleBtn.adapterId = a.id
      row.toggleBtn.text:SetText(on and "Disable" or "Enable")
      local fix = FindAdapterFix(a, on, health)
      if fix then
        row.fixBtn.fix = fix
        row.fixBtn._osTipTitle = OS.Str(fix.label, "Fix Network")
        row.fixBtn._osTipBody = "Run one-click fix for " .. OS.Str(a.label, a.id) .. "."
        row.fixBtn:Show()
      else
        row.fixBtn.fix = nil
        row.fixBtn:Hide()
      end
      row:Show()
    else row:Hide() end
  end
end

function UI.RefreshBlocklist()
  local p = UI.panels and UI.panels.blocklist
  if not p then return end
  OS.EnsureDB()
  local entries = OS.Block.List()
  local maxOff = math.max(0, #entries - MAX_BLOCK_ROWS)
  if UI.blockScrollOffset > maxOff then UI.blockScrollOffset = maxOff end
  local nowE, ld = OS.Epoch(), {}
  for k, v in pairs(OS.db.rider.letDown or {}) do
    if v == true or (type(v) == "number" and (nowE - v) <= LETDOWN_TTL) then ld[#ld + 1] = k end
  end
  table.sort(ld)
  p.letDownLabel:SetText(#ld > 0 and ("Active let-downs (" .. #ld .. "): " .. table.concat(ld, ", ")) or "Active let-downs (24h local penalty): none.")
  if #entries == 0 then p.emptyLabel:Show() else p.emptyLabel:Hide() end
  for i = 1, MAX_BLOCK_ROWS do
    local row, e = p.rows[i], entries[UI.blockScrollOffset + i]
    if e then
      row.text:SetText(e.name .. " |cffa855f7[" .. e.role .. "]|r" .. ((e.note and e.note ~= "") and (" - " .. e.note) or ""))
      row.unblockBtn.entryName = e.name
      row:Show()
    else row:Hide() end
  end
  local rem = #entries - (UI.blockScrollOffset + MAX_BLOCK_ROWS)
  p.moreLabel:SetText(rem > 0 and ("+" .. rem .. " more blocked (scroll wheel)") or ("Total blocked: " .. #entries))
  UpdateNavStyles()
end

function UI.RefreshSettings()
  local p = UI.panels and UI.panels.settings
  if not p then return end
  OS.EnsureDB()
  local d, r, h = OS.db.driver, OS.db.rider, OS.db.history or {}
  local function Paint(btn, on) btn.text:SetText(on and "ON" or "OFF"); Theme.ApplyButtonStyle(btn, on and "primary" or "subtle") end
  Paint(p.autoInviteBtn, d.autoInvite ~= false)
  Paint(p.whisperBackBtn, d.whisperBack and true or false)
  Paint(p.autoThankBtn, r.autoThank ~= false)
  Paint(p.soundsBtn, d.sounds and true or false)
  Paint(p.autoPauseBtn, d.autoPause and true or false)
  Paint(p.autoLeaveBtn, r.autoLeaveOnCancel and true or false)
  Paint(p.partyCalloutBtn, d.partyCallout and true or false)
  Paint(p.minimapBtn, OS.db.ui.showMinimap ~= false)
  if p.mapPinsBtn then Paint(p.mapPinsBtn, OS.db.ui.showMapPins ~= false) end
  p.rulesetBtn.text:SetText(OS.Str(d.ruleset, "EU-PvE"))
  if p.seatsModeBtn then
    local mode = OS.Str(d.seatsMode, "auto"):lower()
    p.seatsModeBtn.text:SetText(mode:sub(1, 1):upper() .. mode:sub(2))
    if p.seatsBox and not HasFocusSafe(p.seatsBox) then p.seatsBox:SetText(tostring(math.floor(OS.Num(d.seats, 3)))) end
    if p.seatsBox and p.seatsBox.SetEnabled then p.seatsBox:SetEnabled(mode == "manual") end
  end
  if not HasFocusSafe(p.minShardsBox) then p.minShardsBox:SetText(tostring(math.floor(OS.Num(d.minShards, 1)))) end
  if not HasFocusSafe(p.adCooldownBox) then p.adCooldownBox:SetText(tostring(math.floor(OS.Num(d.adCooldown, 900)))) end
  if not HasFocusSafe(p.kwBox) then p.kwBox:SetText(OS.Str(d.whisperKeyword, "summon")) end
  if not HasFocusSafe(p.adTextBox) then p.adTextBox:SetText(OS.Str(d.adText, "")) end
  if not HasFocusSafe(p.partyTextBox) then p.partyTextBox:SetText(OS.Str(d.partyText, "")) end
  if p.testModeBtn then
    local tm = (OS.IsTestMode and OS.IsTestMode()) and true or false
    p.testModeBtn.text:SetText(tm and "ON" or "OFF")
    Theme.ApplyButtonStyle(p.testModeBtn, tm and "warn" or "subtle")
  end
  if p.historyLabel then
    p.historyLabel:SetText("Local history: " .. math.floor(OS.Num(h.rides, 0)) .. " rides | " .. math.floor(OS.Num(h.summons, 0)) .. " summons")
  end
end

function UI.RefreshAll()
  UpdateNavStyles(); UI.RefreshTestBadge(); UI.RefreshConnectionBadge(); UI.RefreshRide(); UI.RefreshDrive(); UI.RefreshNetworks(); UI.RefreshBlocklist(); UI.RefreshSettings()
end

local function RefreshActiveTab(target, force)
  if target == "ride" then UI.RefreshRide(force)
  elseif target == "drive" then UI.RefreshDrive()
  elseif target == "networks" then UI.RefreshNetworks()
  elseif target == "blocklist" then UI.RefreshBlocklist()
  elseif target == "settings" then UI.RefreshSettings() end
end

function UI.SetRideMode(mode)
  UI.rideMode = (mode == "qb_list" or mode == "qb_map" or mode == "choose") and mode or "drivers"
  UI.qbScrollOffset = 0
  if OS.QuickBookMenu then OS.QuickBookMenu.hovering, OS.QuickBookMenu.dirty = false, false end
  if UI.panels and UI.panels.ride then
    if UI.frame and UI.frame:IsShown() and UI.activeTab == "ride" then UI.RefreshRide(true) else UI.ShowTab("ride") end
  end
end

function UI.OpenDriversFiltered(dest, driverKey)
  if not UI.frame then UI.Create() end
  UI.rideMode, UI.selectedDriverKey = "drivers", driverKey
  local rp = UI.panels and UI.panels.ride
  if rp and rp.filterBox and dest ~= nil then
    local txt = OS.Str(dest, "")
    rp._suppressFilterChange = true; rp.filterBox:SetText(txt); rp._suppressFilterChange = false
    SetShown(rp.filterHint, txt == ""); UI.driverScrollOffset = 0
  end
  if UI.ShowTab then UI.ShowTab("ride") end
end

function UI.ShowTab(name)
  if not UI.frame then UI.Create() end
  if not UI.frame then return end
  local target = OS.Str(name, "ride"):lower()
  if not UI.panels[target] then target = "ride" end
  local wasShown = UI.frame:IsShown()
  UI.forceMiniHud = false
  UI.activeTab = target; OS.EnsureDB(); OS.db.ui.activeTab = target
  if target == "drive" and OS.Driver and OS.Driver.RequestCrewExternalRefresh then OS.Driver.RequestCrewExternalRefresh() end
  for k, p in pairs(UI.panels) do if k == target then p:Show() else p:Hide() end end
  UI.frame:Show(); UI.SyncRiderHud()
  UpdateNavStyles()
  if not wasShown then UI.RefreshTestBadge(); UI.RefreshConnectionBadge() end
  RefreshActiveTab(target, true)
end

function UI.Toggle()
  if not UI.frame then UI.Create() end
  if not UI.frame then return end
  if UI.frame:IsShown() then UI.frame:Hide(); UI.SyncCastButton(); UI.SyncRiderHud()
  else UI.ShowTab(OS.db and OS.db.ui and OS.db.ui.activeTab or "ride") end
end

local VALID_ANCHORS = {
  TOPLEFT = true, TOP = true, TOPRIGHT = true,
  LEFT = true, CENTER = true, RIGHT = true,
  BOTTOMLEFT = true, BOTTOM = true, BOTTOMRIGHT = true,
}

local function FiniteNum(v)
  if OS.OptNum then return OS.OptNum(v) end
  if OS.IsSecret(v) then return nil end
  local n = tonumber(v)
  if type(n) ~= "number" or n ~= n or n == math.huge or n == -math.huge then return nil end
  return n
end

local function ApplySavedWindowPos(f)
  if not f then return end
  local u = OS.db and OS.db.ui
  local pt = (type(u) == "table" and not OS.IsSecret(u.point) and type(u.point) == "string" and VALID_ANCHORS[u.point]) and u.point or "CENTER"
  local x = FiniteNum(type(u) == "table" and u.x or nil) or 0
  local y = FiniteNum(type(u) == "table" and u.y or nil) or 0
  if math.abs(x) > 4000 or math.abs(y) > 4000 then pt, x, y = "CENTER", 0, 0 end
  f:ClearAllPoints()
  f:SetPoint(pt, UIParent, pt, x, y)
end

local function SaveWindowPos(f)
  if not f or type(f.GetPoint) ~= "function" then return end
  local ok, pt, _, _, x, y = pcall(f.GetPoint, f, 1)
  if not ok or OS.IsSecret(pt) or type(pt) ~= "string" or not VALID_ANCHORS[pt] then return end
  local fx, fy = FiniteNum(x), FiniteNum(y)
  if not fx or not fy or math.abs(fx) > 4000 or math.abs(fy) > 4000 then return end
  OS.EnsureDB()
  OS.db.ui.point, OS.db.ui.x, OS.db.ui.y = pt, math.floor(fx + 0.5), math.floor(fy + 0.5)
end

function UI.Create()
  if UI.frame or type(CreateFrame) ~= "function" then return UI.frame end
  local f = CreateFrame("Frame", "OpenSummonMainFrame", UIParent, "BackdropTemplate")
  f:SetSize(520, 580)
  ApplySavedWindowPos(f)
  f:SetFrameStrata("DIALOG")
  f:SetMovable(true)
  f:EnableMouse(true)
  if f.SetClampedToScreen then f:SetClampedToScreen(true) end
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function(self) self:StartMoving() end)
  f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); SaveWindowPos(self) end)
  Theme.ApplyWindowChrome(f)
  Theme.ApplyHeader(f)

  local tbBadge = CreateFrame("Frame", nil, f, "BackdropTemplate")
  tbBadge:SetSize(48, 18)
  if f._osHeader and f._osHeader.title then
    tbBadge:SetPoint("LEFT", f._osHeader.title, "RIGHT", 8, 0)
  else
    tbBadge:SetPoint("TOPLEFT", f, "TOPLEFT", 240, -30)
  end
  PaintBox(tbBadge, Theme.PALETTE.warnBg, Theme.PALETTE.warnBorder)
  tbBadge.text = MakeLabel(tbBadge, "|cfffbbf24[TEST]|r", "GameFontHighlightSmall", 0, 0, "CENTER")
  tbBadge:Hide()
  UI.testBadge = tbBadge

  UI.connBtn = MakeBtn(f, "..", 24, 24, function() UI.ToggleReachModal() end, "warn", "Connection Status", "Click to open Connection & Fix diagnostics.")
  UI.connBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -74, -27)
  MakeBtn(f, "X", 24, 24, function() f:Hide(); UI.SyncCastButton(); UI.SyncRiderHud() end, "danger", "Close", "Hide OpenSummons."):SetPoint("TOPRIGHT", f, "TOPRIGHT", -44, -27)

  local strip = f:CreateTexture(nil, "BACKGROUND", nil, -3)
  Theme.SetSolid(strip, Theme.PALETTE.tabStripBg)
  strip:SetPoint("TOPLEFT", f, "TOPLEFT", 18, -61)
  strip:SetPoint("TOPRIGHT", f, "TOPRIGHT", -18, -61)
  strip:SetHeight(34)
  local sdiv = f:CreateTexture(nil, "BORDER", nil, 1)
  Theme.SetSolid(sdiv, Theme.PALETTE.divider)
  sdiv:SetPoint("TOPLEFT", f, "TOPLEFT", 18, -95)
  sdiv:SetPoint("TOPRIGHT", f, "TOPRIGHT", -18, -95)
  sdiv:SetHeight(1)

  UI.tabs, UI.panels = {}, {}
  local navDefs = {
    { "ride", "Ride", 26, 54, "Browse drivers and book summons." },
    { "drive", "Drive", 86, 58, "Run a Warlock shift, crew, and queue." },
    { "networks", "Networks", 150, 78, "Enable or disable summon networks." },
    { "blocklist", "Blocklist (0)", 322, 96, "Manage local blocklist and let-downs." },
    { "settings", "Settings", 424, 68, "Configure alerts, ruleset, and templates." },
  }
  for i = 1, #navDefs do
    local nd = navDefs[i]
    local tb = MakeBtn(f, nd[2], nd[4], 32, function() UI.ShowTab(nd[1]) end, "default", nd[2], nd[5])
    tb:SetPoint("TOPLEFT", f, "TOPLEFT", nd[3], -62)
    Theme.ApplyTab(tb, false)
    UI.tabs[nd[1]] = tb
    local pan = CreateFrame("Frame", nil, f)
    pan:SetSize(480, 462)
    pan:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -98)
    pan:Hide()
    UI.panels[nd[1]] = pan
  end

  BuildRideTab(UI.panels.ride)
  if OS.QuickBookMenu and OS.QuickBookMenu.Build then OS.QuickBookMenu.Build(UI.panels.ride) end
  BuildDriveTab(UI.panels.drive)
  BuildNetworksTab(UI.panels.networks)
  BuildBlocklistTab(UI.panels.blocklist)
  BuildSettingsTab(UI.panels.settings)

  f:Hide()
  UI.frame = f
  BuildCastButton()
  UI.SyncRiderHud()
  UpdateNavStyles()
  UI.RefreshTestBadge()
  UI.RefreshConnectionBadge()
  return f
end

local driversRefreshLastAt, driversRefreshPending = -1, false

local function DoDriversChangedRefresh()
  driversRefreshLastAt = OS.Now()
  local h = UI.RefreshConnectionBadge()
  if UI.reachModal and UI.reachModal:IsShown() then UI.RefreshReachModal(h) end
  if UI.frame and UI.frame:IsShown() and UI.activeTab == "ride" then UI.RefreshRide() end
end

OS.On("DRIVERS_CHANGED", function()
  local now = OS.Now()
  if driversRefreshLastAt < 0 or (now - driversRefreshLastAt) >= 0.05 then DoDriversChangedRefresh()
  elseif not driversRefreshPending then
    driversRefreshPending = true
    OS.After(0.05, function() driversRefreshPending = false; DoDriversChangedRefresh() end)
  end
end)
OS.On("DEMAND_CHANGED", function()
  if UI.frame and UI.frame:IsShown() and UI.activeTab == "ride" and (UI.rideMode == "qb_list" or UI.rideMode == "qb_map") then
    UI.RefreshRide()
  end
end)
OS.On("RIDER_CHANGED", function()
  local nowActive = (OS.Rider and OS.Rider.active ~= nil) and true or false
  if nowActive and not UI.hadActiveRide and UI.frame and UI.frame:IsShown() then UI.frame:Hide() end
  UI.hadActiveRide = nowActive; UI.SyncRiderHud()
  if UI.frame and UI.frame:IsShown() and UI.activeTab == "ride" then UI.RefreshRide() end
end)
OS.On("DRIVER_CHANGED", function()
  local h = UI.RefreshConnectionBadge()
  if UI.reachModal and UI.reachModal:IsShown() then UI.RefreshReachModal(h) end
  if UI.frame and UI.frame:IsShown() and UI.activeTab == "drive" then UI.RefreshDrive() else UI.SyncCastButton() end
end)
OS.On("NETWORKS_CHANGED", function()
  local h = UI.RefreshConnectionBadge()
  if UI.reachModal and UI.reachModal:IsShown() then UI.RefreshReachModal(h) end
  if UI.frame and UI.frame:IsShown() and UI.activeTab == "networks" then UI.RefreshNetworks() end
end)
OS.On("TESTMODE_CHANGED", function()
  UI.RefreshTestBadge(); UI.SyncCastButton(); UI.SyncRiderHud()
  if UI.frame and UI.frame:IsShown() then UI.RefreshAll() end
end)
OS.On("BLOCKLIST_CHANGED", function()
  UpdateNavStyles()
  if UI.frame and UI.frame:IsShown() then
    if UI.activeTab == "blocklist" then UI.RefreshBlocklist() elseif UI.activeTab == "ride" then UI.RefreshRide(true) end
  end
end)
OS.On("DB_READY", function()
  UI.hadActiveRide = (OS.Rider and OS.Rider.active ~= nil) and true or false
  if UI.frame then ApplySavedWindowPos(UI.frame) end
  UpdateNavStyles(); UI.RefreshTestBadge(); UI.RefreshConnectionBadge(); UI.SyncCastButton(); UI.SyncRiderHud()
  if UI.frame and UI.frame:IsShown() then UI.RefreshAll() end
end)
OS.RegisterEvent("PLAYER_REGEN_DISABLED", function()
  if UI.castBtn then
    UI.castButtonDirty = true
    if UI.castBtn.combatLabel and OS.Driver and OS.Driver.state ~= "closed" then UI.castBtn.combatLabel:Show() end
    if Theme.SetSummonButtonDim then Theme.SetSummonButtonDim(UI.castBtn, true) end
    if Theme.SetButtonAttention then Theme.SetButtonAttention(UI.castBtn, false) end
  end
  UI.SyncRiderHud()
  if UI.frame and UI.frame:IsShown() and UI.activeTab == "ride" then UI.RefreshRide(true) end
end)
OS.RegisterEvent("PLAYER_REGEN_ENABLED", function()
  if UI.castBtn then
    if UI.castBtn.combatLabel then UI.castBtn.combatLabel:Hide() end
    if Theme.SetSummonButtonDim then Theme.SetSummonButtonDim(UI.castBtn, false) end
    if UI.castButtonDirty then UI.castBtn._osLastMacro = nil end
  end
  if UI.castButtonDirty or (OS.Driver and OS.Driver.state ~= "closed") then UI.SyncCastButton() end
  UI.SyncRiderHud()
  if UI.frame and UI.frame:IsShown() and UI.activeTab == "ride" then UI.RefreshRide(true) end
end)
OS.RegisterEvent("PLAYER_MOUNT_DISPLAY_CHANGED", function() if OS.Driver and OS.Driver.state ~= "closed" then UI.SyncCastButton() end end)

OS.Every(1, function()
  if UI.miniHud and UI.miniHud:IsShown() then UpdateMiniAdButton() end
  if OS.Driver and OS.Driver.HasPendingQuickRide and OS.Driver.HasPendingQuickRide() and not OS.InCombat() then UI.SyncCastButton() end
  local now = OS.Now()
  if (now - UI.lastReachTick) >= 5 then
    UI.lastReachTick = now
    if UI.miniHud and UI.miniHud:IsShown() then UpdateMiniReachBadge() end
    local h = nil
    if UI.connBtn and UI.frame and UI.frame:IsShown() then h = UI.RefreshConnectionBadge() end
    if UI.reachModal and UI.reachModal:IsShown() then UI.RefreshReachModal(h) end
  end
  if UI.frame and UI.frame:IsShown() and UI.activeTab == "ride" and UI.panels and UI.panels.ride and UI.panels.ride.pingBtn then
    local pb = UI.panels.ride.pingBtn
    local rem = OS.AdapterHost.PingCooldownRemaining and OS.AdapterHost.PingCooldownRemaining() or 0
    local txt = rem > 0 and ("Refresh " .. rem .. "s") or "Refresh"
    if pb._osLastTxt ~= txt then pb._osLastTxt = txt; pb.text:SetText(txt) end
  end
end)

function UI.HandleSlash(raw)
  local cmd = OS.Str(raw, ""):lower():match("^%s*(.-)%s*$") or ""
  if cmd == "" or cmd == "show" or cmd == "toggle" then UI.Toggle()
  elseif cmd == "open" or cmd == "available" then
    local st = OS.Driver.Open()
    OS.Print(st == "open" and ("Now AVAILABLE (" .. OS.Driver.GetShift().dest .. ").") or ("Shift " .. st:upper() .. (OS.Driver.pauseReason and (" (" .. OS.Driver.pauseReason .. ")") or "") .. "."))
  elseif cmd == "pause" then
    if OS.Driver.state == "closed" then OS.Print("Shift is UNAVAILABLE. Start Summon Service first.")
    else OS.Driver.Pause("manual", true); OS.Print("Driver shift PAUSED.") end
  elseif cmd == "resume" then
    if OS.Driver.state == "closed" then OS.Print("Shift is UNAVAILABLE. Start Summon Service first.")
    else local st = OS.Driver.Resume(); OS.Print("Driver shift " .. st:upper() .. (OS.Driver.pauseReason and (" (" .. OS.Driver.pauseReason .. ")") or "") .. ".") end
  elseif cmd == "close" or cmd == "unavailable" then UI.forceMiniHud = false; OS.Driver.Close(); OS.Print("Now UNAVAILABLE.")
  elseif cmd == "mini" then
    if OS.Driver and OS.Driver.state ~= "closed" then UI.forceMiniHud = true; if UI.frame then UI.frame:Hide() end UI.SyncCastButton()
    else UI.ShowTab("drive") end
  elseif cmd == "qb" or cmd == "locations" then UI.SetRideMode("qb_list")
  elseif cmd == "map" then UI.SetRideMode("qb_map")
  elseif cmd == "reach" then UI.ToggleReachModal()
  elseif cmd == "testmode" then
    local nxt = not ((OS.IsTestMode and OS.IsTestMode()) and true or false)
    SetTestModeEnabled(nxt)
    OS.Print("Test Mode (UI Sandbox) " .. (nxt and "ON (synthetic drivers active)." or "OFF."))
    UI.RefreshAll()
  elseif cmd == "mappins" then
    OS.EnsureDB(); OS.db.ui.showMapPins = not (OS.db.ui.showMapPins ~= false)
    if OS.WorldMapPins and OS.WorldMapPins.Refresh then OS.WorldMapPins.Refresh() end
    if UI.frame and UI.frame:IsShown() then UI.RefreshSettings() end
    OS.Print("World Map pins " .. (OS.db.ui.showMapPins and "shown." or "hidden."))
  elseif cmd == "fairness" then
    OS.EnsureDB(); local st = OS.db.stats or {}
    OS.Print("Zero-VIP Guarantee: every driver sorts strictly by local prefs, availability, price, queue, and hourly TieHash (ignored VIP: "
      .. (st.ignoredVigFlags or 0) .. " flags / " .. (st.ignoredVigProofs or 0) .. " proofs). See FAIRNESS.md.")
  elseif cmd == "networks" or cmd == "drive" or cmd == "ride" then UI.ShowTab(cmd)
  elseif cmd == "blocklist" or cmd == "block" then UI.ShowTab("blocklist")
  elseif cmd == "settings" or cmd == "config" then UI.ShowTab("settings")
  elseif cmd == "minimap" then
    if OS.MinimapButton and OS.MinimapButton.Toggle then
      OS.Print("Minimap button " .. (OS.MinimapButton.Toggle() and "shown." or "hidden."))
      if UI.frame and UI.frame:IsShown() then UI.RefreshSettings() end
    end
  elseif cmd == "status" then
    OS.EnsureDB()
    local ds, drivers = OS.Driver.GetShift(), OS.AdapterHost.GetDrivers("")
    OS.Print("Shift=" .. OS.Driver.state .. " Dest=" .. ds.dest .. " Shards=" .. OS.ShardCount() .. " Drivers=" .. #drivers .. " IgnoredProofs=" .. (OS.db.stats.ignoredVigProofs or 0))
  else
    OS.Print("Commands: /os [toggle|ride|qb|map|drive|mini|reach|testmode|mappins|networks|blocklist|settings|minimap|fairness|available|pause|resume|unavailable|status]")
  end
end

UI.Helpers = {
  MakeLabel = MakeLabel, MakeClip = MakeClip, MakeCard = MakeCard,
  MakeBtn = MakeBtn, MakeBox = MakeBox, HasFocusSafe = HasFocusSafe,
}

_G.BINDING_HEADER_OPENSUMMON = "OpenSummons"
_G.BINDING_NAME_OPENSUMMON_TOGGLE = "Toggle OpenSummons Window"
if type(setglobal) == "function" then
  setglobal("BINDING_NAME_CLICK OpenSummonCastButton:LeftButton", "Driver Summon / Next Action")
end
_G.SLASH_OPENSUMMON1 = "/os"
_G.SLASH_OPENSUMMON2 = "/opensummon"
_G.SLASH_OPENSUMMON3 = "/opensummons"
if type(_G.SlashCmdList) ~= "table" then _G.SlashCmdList = {} end
_G.SlashCmdList["OPENSUMMON"] = UI.HandleSlash
OS.RegisterEvent("PLAYER_LOGIN", function() UI.Create() end)
