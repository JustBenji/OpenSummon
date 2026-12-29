-- OpenSummon: UI/MainWindow.lua (520x580 Concept A + 1-Button Ride/Drive + Floating Mini-HUD)
local _, OS = ...
local UI = {
  activeTab = "ride",
  driverScrollOffset = 0,
  blockScrollOffset = 0,
  queueScrollOffset = 0,
  openOnly = false,
  selectedReqId = nil,
  selectedDriverKey = nil,
  blockRoleIdx = 1,
  castButtonDirty = false,
  forceMiniHud = false,
  lastReachTick = 0,
}
OS.MainWindow = UI

local MAX_DRIVER_ROWS, MAX_QUEUE_ROWS, MAX_NET_ROWS, MAX_CREW_ROWS, MAX_BLOCK_ROWS = 8, 3, 6, 3, 9
local SUMMON_SPELL_ID, LETDOWN_TTL = 698, 86400
local RULESETS = { "EU-PvE", "EU-PvP", "EU-RP", "EU-RP-PvP", "EU-HC", "US-PvE", "US-PvP", "US-RP", "US-RP-PvP", "US-HC" }
local BLOCK_ROLES = { "both", "driver", "rider" }
local SEATS_MODES = { "auto", "raid", "manual" }
local Theme = OS.UITheme
local PaintBox = Theme.PaintBackdrop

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
  w:SetScript("OnEnter", function(self)
    if self._osIsTab then
      if self.text and self.text.SetTextColor and not self._osTabActive then self.text:SetTextColor(0.90, 0.92, 0.98, 1) end
      if self._osTabGlow and not self._osTabActive then self._osTabGlow:Show() end
    elseif self._osSummonTex and self._osSummonTex.SetVertexColor and not OS.InCombat() then
      self._osSummonTex:SetVertexColor(1.0, 0.94, 1.0, 1)
    elseif self._osBg and self.SetBackdropColor then
      local hv = Theme.PALETTE.btnHover
      self:SetBackdropColor(hv[1], hv[2], hv[3], hv[4])
    end
    if not self._osIsTab and self._osBg and self.SetBackdropBorderColor then
      local bd = (self._osVariant == "primary" or self._osVariant == "cta") and Theme.PALETTE.runeLavender or Theme.PALETTE.voidPurpleLight
      self:SetBackdropBorderColor(bd[1], bd[2], bd[3], bd[4])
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
    if self._osIsTab then
      local tc = self._osTabActive and Theme.PALETTE.tabActiveText or Theme.PALETTE.tabIdleText
      if self.text and self.text.SetTextColor then self.text:SetTextColor(tc[1], tc[2], tc[3], tc[4]) end
      if self._osTabGlow and not self._osTabActive then self._osTabGlow:Hide() end
    elseif self._osSummonTex and Theme.SetSummonButtonDim then
      Theme.SetSummonButtonDim(self, OS.InCombat())
    elseif self._osBg and self.SetBackdropColor then
      local bg = self._osBg
      self:SetBackdropColor(bg[1], bg[2], bg[3], bg[4] or 0.96)
    end
    if not self._osIsTab and self._osBg and self.SetBackdropBorderColor then
      local bd = self._osBorder or Theme.PALETTE.btnBorder
      self:SetBackdropBorderColor(bd[1], bd[2], bd[3], bd[4] or 1.0)
    end
    if GameTooltip then GameTooltip:Hide() end
  end)
end

local function MakeBtn(parent, label, w, h, onClick, variant, tipTitle, tipBody)
  local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
  btn:SetSize(w, h)
  Theme.ApplyButtonStyle(btn, variant or "default")
  local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  fs:SetPoint("CENTER", 0, 0)
  fs:SetText(label)
  btn.text = fs
  btn:SetScript("OnClick", function(self, ...) if onClick then onClick(self, ...) end end)
  AttachTip(btn, tipTitle or label, tipBody)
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
  elseif st == "paused" then return "|cfffb7185paused|r"
  elseif st == "closed" then return "|cff94a3b8unavailable|r" end
  return "|cff94a3b8" .. OS.Str(st, "?") .. "|r"
end

local function WaitMMSS(secs)
  local s = math.max(0, math.floor(OS.Num(secs, 0)))
  return string.format("Wait %02d:%02d", math.floor(s / 60), s % 60)
end

local function SummonSpellName()
  if type(C_Spell) == "table" and type(C_Spell.GetSpellName) == "function" then
    local ok, nm = pcall(C_Spell.GetSpellName, SUMMON_SPELL_ID)
    if ok and not OS.IsSecret(nm) and type(nm) == "string" and nm ~= "" then return nm end
  end
  if type(GetSpellInfo) == "function" then
    local ok, nm = pcall(GetSpellInfo, SUMMON_SPELL_ID)
    if ok and not OS.IsSecret(nm) and type(nm) == "string" and nm ~= "" then return nm end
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

local function FindSelectedDriver()
  if not UI.selectedDriverKey then return nil end
  local raw = OS.AdapterHost.GetDrivers("", false, 0)
  for i = 1, #raw do if raw[i].key == UI.selectedDriverKey then return raw[i] end end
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
  lines[#lines + 1] = "/cast " .. OS.Sanitize(SummonSpellName(), 48)
  local base = table.concat(lines, "\n")
  if entry and OS.db and OS.db.driver and OS.db.driver.partyCallout then
    local tpl = OS.Str(OS.db.driver.partyText, "")
    if tpl ~= "" then
      local sh = OS.Driver and OS.Driver.GetShift and OS.Driver.GetShift() or {}
      local msg = OS.FormatTemplate(tpl, {
        rider = entry.rider, driver = OS.PlayerName(),
        dest = sh.dest or OS.db.driver.dest or "", price = entry.price or sh.price or 0,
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
  mh.postAdBtn.text:SetText(cd > 0 and WaitMMSS(cd) or "Post Ad")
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
    if type(left) == "number" and (left + 320) > (screenW - 332) then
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
  if not mh:IsShown() or #q == 0 then
    UI.queueScrollOffset = 0
    dr:Hide()
    return
  end
  local chat = OS.AdapterHost.Get("chat")
  local maxOff = math.max(0, #q - MAX_QUEUE_ROWS)
  if UI.queueScrollOffset > maxOff then UI.queueScrollOffset = maxOff end
  if UI.queueScrollOffset < 0 then UI.queueScrollOffset = 0 end
  local visible = math.min(MAX_QUEUE_ROWS, #q)
  local hasMore = (#q > MAX_QUEUE_ROWS)
  local drawerH = 12 + visible * 48 + (hasMore and 16 or 0)
  dr:SetSize(320, drawerH)
  PositionQueueDrawer(mh, drawerH)

  for i = 1, MAX_QUEUE_ROWS do
    local row = dr.rows[i]
    local qIdx = UI.queueScrollOffset + i
    local e = q[qIdx]
    if e then
      Theme.ApplyCard(row, e.id == UI.selectedReqId)
      if e.isQuickRide and row.SetBackdropBorderColor then
        row:SetBackdropBorderColor(Theme.PALETTE.goldBorder[1], Theme.PALETTE.goldBorder[2], Theme.PALETTE.goldBorder[3], 1)
      elseif row.SetBackdropBorderColor and e.id ~= UI.selectedReqId then
        row:SetBackdropBorderColor(Theme.PALETTE.blueBorder[1], Theme.PALETTE.blueBorder[2], Theme.PALETTE.blueBorder[3], 0.7)
      end
      row.reqId = e.id
      local stg, rid, rawR, dest = OS.Str(e.stage, e.status), e.id, e.rawRider or e.rider, e.dest
      local qTag = e.isQuickRide and "|cfffbbf24[QUICK]|r " or "|cff38bdf8[NORM]|r "
      row.text:SetText("#" .. qIdx .. " " .. qTag .. OS.TruncUtf8(e.rider, 16) .. " · " .. OS.FormatMoney(e.price) .. " · " .. stg)
      if stg == "queued" or e.status == "pending" then
        SetQBtn(row.btn1, "Accept", "primary", "Accept request.", function() OS.Driver.AcceptById(rid) end)
        SetQBtn(row.btn2, "Decline", "default", "Decline request.", function() OS.Driver.Decline(rid, "busy") end)
        SetQBtn(row.btn3, "Block", "danger", "Block rider locally.", function() OS.Block.Add(rawR, "rider", "", "queue_row"); OS.Driver.Decline(rid, "blocked") end)
      elseif stg == "accepted" then
        SetQBtn(row.btn1, "Invite", "primary", "Send party invite.", function() OS.Driver.OnInviteClicked(rid) end)
        SetQBtn(row.btn2, "Whisper", "default", "Open manual whisper.", function() if chat and chat.OpenWhisper then chat.OpenWhisper(rawR, dest) end end)
        SetQBtn(row.btn3, "Decline", "subtle", "Decline request.", function() OS.Driver.Decline(rid, "busy") end)
      elseif stg == "arrived" then
        SetQBtn(row.btn1, "Paid", "primary", "Mark payment received (manual/crew).", function() OS.Driver.MarkPaid(rid) end)
        SetQBtn(row.btn2, "Done", "default", "Mark summon complete.", function() OS.Driver.MarkDone(rid) end)
        SetQBtn(row.btn3, "Kick", "danger", "Remove from group.", function() OS.Driver.KickRider(rid) end)
      else
        SetQBtn(row.btn1, "Done", "primary", "Mark summon complete.", function() OS.Driver.MarkDone(rid) end)
        SetQBtn(row.btn2, "Trade", "default", "Open trade window.", function() OS.Driver.OpenTradeWith(rid) end)
        SetQBtn(row.btn3, "Kick", "danger", "Remove from group.", function() OS.Driver.KickRider(rid) end)
      end
      row:Show()
    else
      row.reqId = nil
      row:Hide()
    end
  end

  if hasMore then
    local lastIdx = math.min(#q, UI.queueScrollOffset + visible)
    dr.moreLabel:SetText("Showing " .. (UI.queueScrollOffset + 1) .. "-" .. lastIdx .. " of " .. #q .. " (scroll wheel)")
    dr.moreLabel:Show()
  else
    dr.moreLabel:Hide()
  end
  dr:Show()
end

local function RefreshMiniHud()
  local mh = UI.miniHud
  if not mh then return end
  OS.EnsureDB()
  local st = OS.Driver and OS.Driver.state or "closed"
  local sh = OS.Driver and OS.Driver.GetShift and OS.Driver.GetShift() or {}
  local wbOn = OS.db.driver and OS.db.driver.whisperBack and true or false
  local qrElig = OS.IsQuickRideEligible()
  local qrOn = qrElig and OS.db.driver and OS.db.driver.acceptQuickRides == true
  if st == "open" then
    mh.statusText:SetText("|cff34d399AVAILABLE · " .. OS.Str(sh.dest, "") .. " · " .. OS.FormatMoney(sh.price) .. "|r")
  elseif st == "paused" then
    mh.statusText:SetText("|cfffbbf24PAUSED" .. (OS.Driver.pauseReason and (" (" .. OS.Driver.pauseReason .. ")") or "") .. "|r")
  else
    mh.statusText:SetText("|cff94a3b8UNAVAILABLE|r")
  end
  UpdateMiniReachBadge()
  mh.wbBtn.text:SetText("Whisper: " .. (wbOn and "ON" or "OFF"))
  Theme.ApplyButtonStyle(mh.wbBtn, wbOn and "primary" or "default")
  if mh.qrBtn.SetEnabled then mh.qrBtn:SetEnabled(qrElig) end
  mh.qrBtn.text:SetText(qrElig and (qrOn and "QR: ON" or "QR: OFF") or "QR: 20+")
  Theme.ApplyButtonStyle(mh.qrBtn, qrOn and "gold" or "subtle")
  UpdateMiniAdButton()
  mh.pauseBtn.text:SetText(st == "paused" and "Resume" or "Pause")
  mh.shardsText:SetText("|cffc084fc" .. OS.ShardCount() .. " Shards|r · " .. tostring(sh.seats or 0) .. " Seats")
  RefreshQueueDrawer()
end

local function BuildMiniHud()
  if UI.miniHud or type(CreateFrame) ~= "function" then return UI.miniHud end
  local mh = CreateFrame("Frame", "OpenSummonMiniHud", UIParent, "BackdropTemplate")
  mh:SetSize(320, 148)
  mh:SetPoint("CENTER", UIParent, "CENTER", 260, -40)
  mh:SetFrameStrata("DIALOG")
  mh:SetMovable(true)
  mh:EnableMouse(true)
  if mh.SetClampedToScreen then mh:SetClampedToScreen(true) end
  PaintBox(mh, Theme.PALETTE.obsidian, Theme.PALETTE.stoneBorder)

  local sb = MakeCard(mh, 300, 26, 10, -10, Theme.PALETTE.inputBg, Theme.PALETTE.stoneBorder)
  mh.reachBtn = MakeBtn(sb, "Check", 62, 18, function() UI.ToggleReachModal() end, "default",
    function() return "Reachability: " .. (mh.lastReachSummary or "Checking") end,
    function() return mh.lastReachFix or "Open 6-check live reachability status." end)
  mh.reachBtn:SetPoint("RIGHT", sb, "RIGHT", -4, 0)
  mh.statusText = MakeClip(sb, "", "GameFontHighlightSmall", 8, nil, mh.reachBtn, "LEFT", -6)

  -- Row 1: 112 + 4 + 74 + 4 + 106 = 300px exact
  mh.wbBtn = MakeBtn(mh, "Whisper: OFF", 112, 24, function()
    OS.EnsureDB()
    OS.db.driver.whisperBack = not (OS.db.driver.whisperBack and true or false)
    RefreshMiniHud(); if UI.frame and UI.frame:IsShown() then UI.RefreshDrive(); UI.RefreshSettings() end
  end, "default", "Whisper Back", "Opt-in auto-whisper for matching /Services demand (1x/player/hr, >=8s gap).")
  mh.wbBtn:SetPoint("TOPLEFT", mh, "TOPLEFT", 10, -44)

  mh.qrBtn = MakeBtn(mh, "QR: OFF", 74, 24, function()
    OS.EnsureDB()
    OS.Driver.SetAcceptQuickRides(not (OS.db.driver.acceptQuickRides == true))
    RefreshMiniHud(); if UI.frame and UI.frame:IsShown() then UI.RefreshDrive() end
  end, "subtle", "Quick Rides (Golden)", "Opt in (lvl 20+ Warlocks only) to Golden Quick Ride pool (2g/1.5g/1g/50s).")
  mh.qrBtn:SetPoint("LEFT", mh.wbBtn, "RIGHT", 4, 0)

  mh.postAdBtn = MakeBtn(mh, "Post Ad", 106, 24, function()
    local c = OS.AdapterHost.Get("chat")
    if c and c.PostServicesAd then
      local ok, err, rem = c.PostServicesAd()
      if ok then OS.Print("Posted ad to /Services.")
      elseif err == "cooldown" and rem then OS.Print("Services cooldown: " .. WaitMMSS(rem))
      else OS.Print("Ad blocked: " .. OS.Str(err, "services_only")) end
      UpdateMiniAdButton()
    end
  end, "default", "Post /Services", "Post ad template to /Services only (cooldown enforced).")
  mh.postAdBtn:SetPoint("LEFT", mh.qrBtn, "RIGHT", 4, 0)

  -- Row 2: Pause/Resume | Shards · Seats | Stop Service
  mh.pauseBtn = MakeBtn(mh, "Pause", 76, 24, function()
    if OS.Driver.state == "paused" then OS.Driver.Resume() else OS.Driver.Pause("manual", true) end
  end, "default", "Pause / Resume", "Pause or resume taking new riders.")
  mh.pauseBtn:SetPoint("TOPLEFT", mh, "TOPLEFT", 10, -76)

  mh.stopBtn = MakeBtn(mh, "Stop Service", 96, 24, function()
    UI.forceMiniHud = false
    OS.Driver.Close()
  end, "danger", "Stop Service", "Close shift, decline queued riders, and hide Mini HUD.")
  mh.stopBtn:SetPoint("TOPRIGHT", mh, "TOPRIGHT", -10, -76)

  mh.shardsText = mh:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  mh.shardsText:SetPoint("LEFT", mh.pauseBtn, "RIGHT", 4, 0)
  mh.shardsText:SetPoint("RIGHT", mh.stopBtn, "LEFT", -4, 0)
  if mh.shardsText.SetJustifyH then mh.shardsText:SetJustifyH("CENTER") end

  -- Row 3: Grip | Setup
  mh.grip = MakeBtn(mh, "::", 28, 24, nil, "subtle", "Drag Mini HUD", "Drag to reposition (disabled in combat).")
  mh.grip:SetPoint("BOTTOMLEFT", mh, "BOTTOMLEFT", 10, 10)
  mh.grip:RegisterForDrag("LeftButton")
  mh.grip:SetScript("OnDragStart", function() if not OS.InCombat() then mh:StartMoving() end end)
  mh.grip:SetScript("OnDragStop", function() mh:StopMovingOrSizing(); RefreshQueueDrawer() end)

  mh.setupBtn = MakeBtn(mh, "Setup", 266, 24, function()
    UI.ShowTab("drive")
  end, "default", "Drive Setup", "Edit Destination, Price, Note, and Clicker Crew.")
  mh.setupBtn:SetPoint("LEFT", mh.grip, "RIGHT", 6, 0)

  -- Non-secure downward-hanging scrollable 2-line Queue Drawer
  local dr = CreateFrame("Frame", "OpenSummonQueueDrawer", mh, "BackdropTemplate")
  dr:SetSize(320, 60)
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
    row:SetSize(304, 44)
    row:SetPoint("TOPLEFT", dr, "TOPLEFT", 8, -6 - (i - 1) * 48)
    Theme.ApplyCard(row, false)
    row:SetScript("OnClick", function(self)
      if self.reqId then UI.selectedReqId = self.reqId; RefreshQueueDrawer(); UI.SyncCastButton() end
    end)
    row.text = MakeClip(row, "", "GameFontHighlightSmall", 6, -4, nil, nil, -6)
    row.btn1 = MakeBtn(row, "Accept", 94, 18, function(self) if self.actionFn then self.actionFn() end end, "primary", "Action", "Contextual queue action.")
    row.btn1:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 6, 4)
    row.btn2 = MakeBtn(row, "Decline", 94, 18, function(self) if self.actionFn then self.actionFn() end end, "default", "Action", "Contextual queue action.")
    row.btn2:SetPoint("LEFT", row.btn1, "RIGHT", 5, 0)
    row.btn3 = MakeBtn(row, "Block", 94, 18, function(self) if self.actionFn then self.actionFn() end end, "subtle", "Action", "Contextual queue action.")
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
  local btn = UI.castBtn
  if not btn then return end
  local isOpen = (OS.Driver and OS.Driver.state ~= "closed") and true or false
  if not isOpen then UI.forceMiniHud = false end

  -- Always refresh non-secure Mini HUD & Queue Drawer even during combat.
  if UI.miniHud then
    if isOpen or UI.forceMiniHud then UI.miniHud:Show() else UI.miniHud:Hide() end
    RefreshMiniHud()
  end

  local inCombat = OS.InCombat()
  if btn.combatLabel then
    if inCombat and isOpen then btn.combatLabel:Show() else btn.combatLabel:Hide() end
  end
  if Theme.SetSummonButtonDim then Theme.SetSummonButtonDim(btn, inCombat) end
  if inCombat then UI.castButtonDirty = true; return end
  UI.castButtonDirty = false

  local plan = (OS.Driver and OS.Driver.NextButtonPlan) and OS.Driver.NextButtonPlan(UI.BuildSummonMacro, UI.selectedReqId)
    or { mode = "idle", title = "Unavailable", sub = "Start Summon Service in Drive", macro = "", reqId = nil }
  UI.lastDrivePlan = plan
  btn.boundReqId = plan.reqId
  btn.actionMode = plan.mode
  if btn.SetAttribute then
    btn:SetAttribute("type", "macro")
    btn:SetAttribute("useOnKeyDown", false)
    btn:SetAttribute("macrotext", plan.macro or "")
  end
  if btn.text then btn.text:SetText(plan.title or "") end
  if btn.sub then btn.sub:SetText(plan.sub or "") end
  if isOpen then btn:Show() else btn:Hide() end
end

local function BuildCastButton(mainFrame)
  if UI.castBtn or type(CreateFrame) ~= "function" then return UI.castBtn end
  local mh = BuildMiniHud()
  local btn = CreateFrame("Button", "OpenSummonCastButton", UIParent, "SecureActionButtonTemplate,BackdropTemplate")
  btn:SetSize(320, 56)
  btn:SetPoint("BOTTOM", mh, "TOP", 0, 6)
  btn:SetFrameStrata("DIALOG")
  if mh.GetFrameLevel and btn.SetFrameLevel then btn:SetFrameLevel((mh:GetFrameLevel() or 1) + 4) end
  btn:RegisterForClicks("LeftButtonUp")
  if btn.SetAttribute then
    btn:SetAttribute("type", "macro")
    btn:SetAttribute("useOnKeyDown", false)
    btn:SetAttribute("macrotext", "")
  end
  btn.text = MakeLabel(btn, "Summon Portal", "GameFontNormalLarge", 0, 0, "CENTER")
  Theme.ApplySummonButton(btn)
  local cov = CreateFrame("Frame", nil, btn)
  cov:SetAllPoints(btn)
  local clbl = cov:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  clbl:SetPoint("BOTTOM", cov, "BOTTOM", 0, 4)
  clbl:SetText("|cfffbbf24Paused during combat|r")
  cov:Hide()
  btn.combatLabel = cov
  btn.boundReqId, btn.actionMode = nil, "idle"
  AttachTip(btn, function() return (UI.lastDrivePlan and UI.lastDrivePlan.title) or "Summon Portal" end,
    function() return (UI.lastDrivePlan and UI.lastDrivePlan.sub) or "Shown while driving (bindable in Key Bindings)." end)
  btn:SetScript("PostClick", function(self, _, down)
    if down == true then return end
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

-- Ride Tab (1-button Ride flow + inline 5-star rating) -------------------------
local function BuildRideTab(p)
  local fc = MakeCard(p, 464, 66, 8, -6)
  p.filterBox = MakeBox(fc, 168, 22)
  p.filterBox:SetPoint("TOPLEFT", fc, "TOPLEFT", 8, -8)
  p.filterHint = MakeLabel(p.filterBox, "|cff64748bWhere to?|r", "GameFontHighlightSmall", 8, -5)
  p.filterBox:SetScript("OnTextChanged", function(self)
    if (self:GetText() or "") ~= "" then p.filterHint:Hide() else p.filterHint:Show() end
    UI.driverScrollOffset = 0; UI.RefreshRide()
  end)
  p.filterBox:SetScript("OnEnterPressed", function(self) if self.ClearFocus then self:ClearFocus() end UI.RefreshRide() end)

  p.clearFilterBtn = MakeBtn(fc, "X", 22, 22, function()
    p.filterBox:SetText(""); UI.driverScrollOffset = 0; UI.RefreshRide()
  end, "subtle", "Clear Filter", "Reset destination search.")
  p.clearFilterBtn:SetPoint("LEFT", p.filterBox, "RIGHT", 2, 0)

  MakeLabel(fc, "Max:", "GameFontHighlightSmall", 208, -13)
  p.maxPriceBox = MakeBox(fc, 62, 22, function(self)
    OS.EnsureDB(); OS.db.rider.maxPrice = OS.ParseMoney(self:GetText())
    UI.driverScrollOffset = 0; UI.RefreshRide()
  end)
  p.maxPriceBox:SetPoint("TOPLEFT", fc, "TOPLEFT", 238, -8)

  p.openOnlyBtn = MakeBtn(fc, "Open now", 78, 22, function()
    UI.openOnly = not UI.openOnly; UI.driverScrollOffset = 0; UI.RefreshRide()
  end, "default", "Open Now", "Show only available drivers with seats.")
  p.openOnlyBtn:SetPoint("TOPLEFT", fc, "TOPLEFT", 306, -8)

  p.pingBtn = MakeBtn(fc, "Ping", 68, 22, function()
    local sent, rem = OS.AdapterHost.PingAll()
    if sent > 0 then OS.Print("Pinged active networks for drivers.")
    elseif rem and rem > 0 then OS.Print("Ping cooldown: " .. rem .. "s.") end
    UI.RefreshRide()
  end, "default", "Ping Networks", "Request beacons (20s cooldown).")
  p.pingBtn:SetPoint("TOPLEFT", fc, "TOPLEFT", 388, -8)

  p.quickBookBtn = MakeBtn(fc, "Quick Ride", 102, 24, function()
    if UI.rideMode == "qb_list" then UI.SetRideMode("qb_map")
    elseif UI.rideMode == "qb_map" then UI.SetRideMode("qb_list")
    else UI.SetRideMode("qb_list") end
  end, "gold", "Quick Ride Pool", "Open Golden Quick Ride & Locations menu (2g/1.5g/1g/50s).")
  p.quickBookBtn:SetPoint("TOPLEFT", fc, "TOPLEFT", 8, -36)

  p.watchBtn = MakeBtn(fc, "Map", 48, 24, function()
    if UI.rideMode == "qb_list" or UI.rideMode == "qb_map" then UI.SetRideMode("drivers")
    else UI.SetRideMode("qb_map") end
  end, "default", "Mini-Azeroth Map", "Toggle Mini-Azeroth map or return to driver list.")
  p.watchBtn:SetPoint("LEFT", p.quickBookBtn, "RIGHT", 4, 0)
  p.countLabel = MakeClip(fc, "", "GameFontDisableSmall", 170, -42, nil, nil, -8)

  local b = MakeCard(p, 464, 46, 8, -78, Theme.PALETTE.bannerBg, Theme.PALETTE.voidPurpleLight)
  b.text = MakeClip(b, "No active ride.", "GameFontHighlightSmall", 10, -7, nil, nil, -10)
  b.actionBtn = MakeBtn(b, "Cancel", 66, 20, function()
    local a = OS.Rider.active
    if a and OS.Rider.STAGE_RANK and (OS.Rider.STAGE_RANK[a.stage] or 0) >= OS.Rider.STAGE_RANK.arrived then OS.Rider.EndRide()
    else OS.Rider.Cancel() end
  end, "danger", "Cancel / Finish", "Cancel request or dismiss completed ride.")
  b.leaveBtn = MakeBtn(b, "Leave Party", 76, 20, function() OS.Rider.LeavePartyClicked() end, "subtle", "Leave Party", "Leave summoning group.")
  b.tradeBtn = MakeBtn(b, "Trade", 50, 20, function() OS.Rider.OpenTradeWithDriver() end, "default", "Trade", "Open trade with driver (manual pay).")
  b.acceptSumBtn = MakeBtn(b, "Accept Summon", 96, 20, function() OS.Rider.AcceptPendingSummon() end, "primary", "Accept Summon", "Accept pending summon dialog.")
  b.acceptInvBtn = MakeBtn(b, "Accept Invite", 88, 20, function() OS.Rider.AcceptPendingInvite() end, "primary", "Accept Invite", "Accept pending party invite.")
  b.starBtns = {}
  for s = 1, 5 do
    local sb = MakeBtn(b, s .. "*", 28, 18, function() OS.Rider.RateActive(s) end, "default", s .. " Star Rating", "Save rating locally & notify driver.")
    sb:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 8 + (s - 1) * 32, 4)
    sb:Hide()
    b.starBtns[s] = sb
  end
  p.banner = b

  local lf = CreateFrame("Frame", nil, p)
  lf:SetSize(464, 240)
  lf:SetPoint("TOPLEFT", p, "TOPLEFT", 8, -132)
  if lf.EnableMouseWheel then
    lf:EnableMouseWheel(true)
    lf:SetScript("OnMouseWheel", function(_, d) UI.driverScrollOffset = math.max(0, UI.driverScrollOffset - (d or 0)); UI.RefreshRide() end)
  end
  p.listFrame, p.rows = lf, {}

  for i = 1, MAX_DRIVER_ROWS do
    local row = CreateFrame("Button", nil, lf, "BackdropTemplate")
    row:SetSize(464, 27)
    row:SetPoint("TOPLEFT", lf, "TOPLEFT", 0, -(i - 1) * 30)
    Theme.ApplyCard(row, false)
    row:SetScript("OnClick", function(self)
      if self.driverKey then UI.selectedDriverKey = self.driverKey; UI.RefreshRide() end
    end)
    row.blockBtn = MakeBtn(row, "Block", 42, 20, function(self) if self.driver then OS.Block.Add(self.driver.name, "driver", "", "ride_row") end end, "subtle", "Block Driver", "Hide driver locally.")
    row.blockBtn:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    row.favBtn = MakeBtn(row, "Fav", 42, 20, function(self) if self.driver then OS.Rider.ToggleFav(self.driver.name) end end, "default", "Favorite", "Pin driver locally.")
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

  p.emptyLabel = MakeClip(p, "No drivers heard yet. Click Ping or wait for beacons.", "GameFontDisableSmall", 16, -142, nil, nil, -16)
  p.moreLabel = MakeClip(p, "", "GameFontDisableSmall", 16, -374, nil, nil, -16)
  p.gapsLabel = MakeClip(p, "", "GameFontNormalSmall", 16, -390, nil, nil, -16)

  local rb = CreateFrame("Button", "OpenSummonRideActionBtn", p, "BackdropTemplate")
  rb:SetSize(436, 46)
  rb:SetPoint("TOPLEFT", p, "TOPLEFT", 22, -412)
  rb.text = MakeLabel(rb, "Quick Book Summon", "GameFontNormalLarge", 0, 0, "CENTER")
  Theme.ApplySummonButton(rb)
  rb:SetScript("OnClick", function()
    if OS.Rider.active then
      local plan = OS.Rider.NextButtonPlan(nil)
      if plan.kind == "summon" then OS.Rider.AcceptPendingSummon()
      elseif plan.kind == "invite" then OS.Rider.AcceptPendingInvite()
      elseif plan.kind == "trade" then OS.Rider.OpenTradeWithDriver()
      elseif plan.kind == "thanks" then OS.Rider.ThankAndLeave() end
      return
    end
    if UI.rideMode == "qb_list" or UI.rideMode == "qb_map" then
      local loc = OS.QuickBookMenu and OS.QuickBookMenu.lastLoc
      if loc and loc.qrAvailable then OS.Rider.QuickRideLocation(loc.key, loc.qrPrice)
      elseif loc and loc.canBookNormal then OS.Rider.QuickBookLocation(loc.key, loc.normalBookPrice)
      else UI.SetRideMode("qb_list") end
      return
    end
    local sel = FindSelectedDriver()
    local plan = OS.Rider.NextButtonPlan(sel)
    if plan.kind == "book" and sel then
      local ok, err = OS.Rider.BookDriver(sel)
      if not ok then OS.Print("Book failed: " .. OS.Str(err, "error")) end
    elseif (p.filterBox:GetText() or "") ~= "" then
      local ok, res = OS.Rider.QuickBook(p.filterBox:GetText())
      if not ok then OS.Print("Quick Book failed: " .. OS.Str(res, "none")) end
    else
      UI.SetRideMode("qb_list")
    end
  end)
  AttachTip(rb, function() return (UI.lastRidePlan and UI.lastRidePlan.title) or "Ride Action" end,
    function() return (UI.lastRidePlan and UI.lastRidePlan.sub) or "One-button ride flow." end)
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
  MakeClip(sc, "e.g. 1g, 1g 50s, 0 = free (50s+ for Wuber)", "GameFontDisableSmall", 210, -65, nil, nil, -10)

  MakeLabel(sc, "Note:", "GameFontHighlightSmall", 10, -95)
  p.noteBox = MakeBox(sc, 352, 22)
  p.noteBox:SetPoint("TOPLEFT", sc, "TOPLEFT", 100, -90)

  MakeLabel(sc, "Quick Rides:", "GameFontHighlightSmall", 10, -125)
  MakeClip(sc, "Golden pool: 2g / 1.5g / 1g / 50s", "GameFontDisableSmall", 100, -125, nil, nil, -112)
  p.qrOptInBtn = MakeBtn(sc, "OFF", 96, 22, function()
    OS.EnsureDB()
    OS.Driver.SetAcceptQuickRides(not (OS.db.driver.acceptQuickRides == true))
    UI.RefreshDrive(); RefreshMiniHud()
  end, "subtle", "Quick Rides (Golden)", "Opt in (lvl 20+ Warlocks only) to Golden Quick Ride pool (2g/1.5g/1g/50s).")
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
  MakeLabel(cc, "|cffc084fcClicker Crew|r  |cff94a3b8(auto-synced, max 3)|r", "GameFontNormalSmall", 10, -10)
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
  local sb = MakeBtn(p, "Start Summon Service", 436, 46, function()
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
  end, "primary", "Start / Return", "Open the Mini HUD as your only active shift window.")
  sb:SetPoint("TOPLEFT", p, "TOPLEFT", 22, -402)
  p.startServiceBtn = sb
end

-- Networks Tab ----------------------------------------------------------------
local function BuildNetworksTab(p)
  MakeClip(p, "Pluggable Networks (\"They are the app, we are the phone\"):", "GameFontNormalSmall", 10, -10, nil, nil, -10)
  p.rows = {}
  for i = 1, MAX_NET_ROWS do
    local row = MakeCard(p, 464, 48, 8, -30 - (i - 1) * 53)
    row.toggleBtn = MakeBtn(row, "Toggle", 72, 24, function(self)
      if self.adapterId then OS.AdapterHost.SetEnabled(self.adapterId, not OS.AdapterHost.IsEnabled(self.adapterId)) end
    end, "default", "Toggle Adapter", "Enable or disable network adapter.")
    row.toggleBtn:SetPoint("RIGHT", row, "RIGHT", -10, 0)
    row.title = MakeClip(row, "", "GameFontNormal", 10, -8, nil, nil, -92)
    row.meta = MakeClip(row, "", "GameFontDisableSmall", 10, -27, nil, nil, -92)
    row:Hide()
    p.rows[i] = row
  end
  local ft = MakeCard(p, 436, 56, 22, -388, Theme.PALETTE.bannerBg, Theme.PALETTE.voidPurple)
  p.fairnessFooter = MakeClip(ft, "", "GameFontHighlightSmall", 10, -10, nil, nil, -10)
  p.fairnessMeta = MakeClip(ft, "", "GameFontDisableSmall", 10, -30, nil, nil, -10)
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
  local sc = MakeCard(p, 464, 434, 8, -8)
  MakeClip(sc, "OpenSummons Settings (saved locally per account):", "GameFontNormal", 12, -10, nil, nil, -12)
  local function AddToggle(y, lbl, tip, getFn, setFn)
    MakeClip(sc, lbl, "GameFontHighlightSmall", 12, y - 5, nil, nil, -108)
    local btn = MakeBtn(sc, "ON", 78, 20, function() setFn(not getFn()); UI.RefreshAll() end, "default", lbl, tip)
    btn:SetPoint("TOPRIGHT", sc, "TOPRIGHT", -12, y)
    return btn
  end

  p.autoInviteBtn = AddToggle(-30, "Auto-Invite Riders", "Invite incoming riders automatically when Available.",
    function() return OS.db.driver.autoInvite ~= false end, function(v) OS.db.driver.autoInvite = v end)
  p.whisperBackBtn = AddToggle(-51, "Whisper-Back /Services", "Reply once/hr to matching public requests (opt-in).",
    function() return OS.db.driver.whisperBack and true or false end, function(v) OS.db.driver.whisperBack = v end)
  p.autoThankBtn = AddToggle(-72, "Auto-Thank Driver (Rider)", "Whisper thanks on Thank & Leave click.",
    function() return OS.db.rider.autoThank ~= false end, function(v) OS.db.rider.autoThank = v end)
  p.soundsBtn = AddToggle(-93, "Alert Sounds & Flash", "Sound & flash on request, invite, summon.",
    function() return OS.db.driver.sounds and true or false end, function(v) OS.db.driver.sounds = v end)
  p.autoPauseBtn = AddToggle(-114, "Auto-Pause Driver Shift", "Auto-pause on combat, death, shards, AFK, taxi, instance.",
    function() return OS.db.driver.autoPause and true or false end, function(v) OS.db.driver.autoPause = v; OS.Driver.EvaluateAutoPause() end)
  p.autoLeaveBtn = AddToggle(-135, "Auto-Leave Party on Cancel", "Leave group automatically when clicking Cancel.",
    function() return OS.db.rider.autoLeaveOnCancel and true or false end, function(v) OS.db.rider.autoLeaveOnCancel = v end)
  p.partyCalloutBtn = AddToggle(-156, "Party Callout in Macro", "Append /p callout trimmed first to <=255B.",
    function() return OS.db.driver.partyCallout and true or false end, function(v) OS.db.driver.partyCallout = v; UI.SyncCastButton() end)
  p.minimapBtn = AddToggle(-177, "Show Minimap Button", "Show/hide minimap icon (/os minimap).",
    function() return OS.db.ui.showMinimap ~= false end,
    function(v) if OS.MinimapButton then OS.MinimapButton.SetShown(v) else OS.db.ui.showMinimap = v end end)
  p.mapPinsBtn = AddToggle(-198, "Show World Map Pins", "Show OpenSummons logo pins on World Map (/os mappins).",
    function() return OS.db.ui.showMapPins ~= false end,
    function(v) OS.db.ui.showMapPins = v; if OS.WorldMapPins and OS.WorldMapPins.Refresh then OS.WorldMapPins.Refresh() end end)

  MakeClip(sc, "Realm Ruleset (Wuber f29)", "GameFontHighlightSmall", 12, -226, nil, nil, -108)
  p.rulesetBtn = MakeBtn(sc, "EU-PvE", 78, 20, function()
    OS.EnsureDB()
    local cur, nxt = OS.Str(OS.db.driver.ruleset, "EU-PvE"), RULESETS[1]
    for i = 1, #RULESETS do if RULESETS[i]:lower() == cur:lower() then nxt = RULESETS[(i % #RULESETS) + 1]; break end end
    OS.db.driver.ruleset = nxt
    if OS.Driver.IsBroadcasting() then OS.AdapterHost.BroadcastShift(OS.Driver.GetShift()) end
    UI.RefreshSettings()
  end, "default", "Realm Ruleset", "Cycle EU-PvE..US-HC ruleset code.")
  p.rulesetBtn:SetPoint("TOPRIGHT", sc, "TOPRIGHT", -12, -221)

  MakeClip(sc, "Seats Mode (Auto / Raid / Manual)", "GameFontHighlightSmall", 12, -249, nil, nil, -168)
  p.seatsModeBtn = MakeBtn(sc, "Auto", 78, 20, function()
    OS.EnsureDB()
    local cur, nxt = OS.Str(OS.db.driver.seatsMode, "auto"):lower(), SEATS_MODES[1]
    for i = 1, #SEATS_MODES do if SEATS_MODES[i] == cur then nxt = SEATS_MODES[(i % #SEATS_MODES) + 1]; break end end
    OS.Driver.SetSeatsMode(nxt)
    UI.RefreshSettings()
  end, "default", "Seats Mode", "Auto detects party (5) / raid (40); Manual uses the count beside it.")
  p.seatsModeBtn:SetPoint("TOPRIGHT", sc, "TOPRIGHT", -62, -244)
  p.seatsBox = MakeBox(sc, 42, 20, function(self)
    local n = math.floor(OS.Num(self:GetText(), -1))
    if n >= 0 then OS.Driver.SetSeats(n) end
    UI.RefreshSettings()
  end)
  p.seatsBox:SetPoint("TOPRIGHT", sc, "TOPRIGHT", -12, -244)

  local function SaveShards() OS.EnsureDB(); OS.db.driver.minShards = math.max(0, math.floor(OS.Num(p.minShardsBox:GetText(), 1))); OS.Driver.EvaluateAutoPause() end
  local function SaveCd() OS.EnsureDB(); OS.db.driver.adCooldown = math.max(300, math.min(1800, math.floor(OS.Num(p.adCooldownBox:GetText(), 900)))) end
  local function SaveKw() OS.EnsureDB(); local kw = OS.Sanitize(p.kwBox:GetText(), 20); if kw ~= "" then OS.db.driver.whisperKeyword = kw end end
  local function SaveAd() OS.EnsureDB(); local s = OS.Sanitize(p.adTextBox:GetText(), 180); if s ~= "" then OS.db.driver.adText = s end end
  local function SaveParty() OS.EnsureDB(); OS.db.driver.partyText = OS.Sanitize(p.partyTextBox:GetText(), 160); UI.SyncCastButton() end

  MakeLabel(sc, "Min Shards:", "GameFontHighlightSmall", 12, -275)
  p.minShardsBox = MakeBox(sc, 38, 20, function() SaveShards(); UI.RefreshSettings() end)
  p.minShardsBox:SetPoint("TOPLEFT", sc, "TOPLEFT", 84, -270)

  MakeLabel(sc, "CD(s):", "GameFontHighlightSmall", 132, -275)
  p.adCooldownBox = MakeBox(sc, 52, 20, function() SaveCd(); UI.RefreshSettings() end)
  p.adCooldownBox:SetPoint("TOPLEFT", sc, "TOPLEFT", 170, -270)

  MakeLabel(sc, "Whisper word:", "GameFontHighlightSmall", 232, -275)
  p.kwBox = MakeBox(sc, 134, 20, function() SaveKw(); UI.RefreshSettings(); UI.SyncCastButton() end)
  p.kwBox:SetPoint("TOPRIGHT", sc, "TOPRIGHT", -12, -270)

  MakeClip(sc, "/Services Ad Template ({dest}, {price}):", "GameFontHighlightSmall", 12, -298, nil, nil, -12)
  p.adTextBox = MakeBox(sc, 440, 22, SaveAd)
  p.adTextBox:SetPoint("TOPLEFT", sc, "TOPLEFT", 12, -316)

  MakeClip(sc, "Party Callout Template ({rider}, {dest}, {price}):", "GameFontHighlightSmall", 12, -346, nil, nil, -12)
  p.partyTextBox = MakeBox(sc, 440, 22, SaveParty)
  p.partyTextBox:SetPoint("TOPLEFT", sc, "TOPLEFT", 12, -364)

  p.saveBtn = MakeBtn(sc, "Save Settings", 112, 24, function()
    SaveShards(); SaveCd(); SaveKw(); SaveAd(); SaveParty(); OS.Print("Settings saved."); UI.RefreshAll()
  end, "primary", "Save Settings", "Apply numeric and template settings.")
  p.saveBtn:SetPoint("TOPLEFT", sc, "TOPLEFT", 12, -394)
  p.historyLabel = MakeClip(sc, "", "GameFontNormalSmall", 136, -400, nil, nil, -12)
  MakeClip(sc, "Keybindings: ESC -> Key Bindings -> AddOns -> OpenSummons", "GameFontDisableSmall", 12, -420, nil, nil, -12)
end

-- Refresh routines ------------------------------------------------------------
local function UpdateNavStyles()
  if not UI.tabs then return end
  local cnt = (OS.Block and OS.Block.Count) and OS.Block.Count() or 0
  if UI.tabs.blocklist and UI.tabs.blocklist.text then UI.tabs.blocklist.text:SetText("Blocklist (" .. cnt .. ")") end
  for id, btn in pairs(UI.tabs) do Theme.ApplyTab(btn, id == UI.activeTab) end
end

function UI.RefreshRide()
  local p = UI.panels and UI.panels.ride
  if not p then return end
  OS.EnsureDB()
  if not HasFocusSafe(p.maxPriceBox) then
    local mp = math.floor(OS.Num(OS.db.rider.maxPrice, 0))
    p.maxPriceBox:SetText(mp > 0 and OS.FormatMoney(mp) or "")
  end
  Theme.ApplyButtonStyle(p.openOnlyBtn, UI.openOnly and "tabActive" or "default")
  local pingRem = OS.AdapterHost.PingCooldownRemaining and OS.AdapterHost.PingCooldownRemaining() or 0
  p.pingBtn.text:SetText(pingRem > 0 and ("Ping " .. pingRem .. "s") or "Ping")

  local a = OS.Rider.active
  if a then
    local rank = (OS.Rider.STAGE_RANK and OS.Rider.STAGE_RANK[a.stage]) or 0
    local paidRank = (OS.Rider.STAGE_RANK and OS.Rider.STAGE_RANK.paid) or 8
    local arrRank = (OS.Rider.STAGE_RANK and OS.Rider.STAGE_RANK.arrived) or 7
    local invRank = (OS.Rider.STAGE_RANK and OS.Rider.STAGE_RANK.invited) or 3
    local qInfo = (OS.Num(a.queuePos, 0) > 0 and (" Q#" .. math.floor(a.queuePos)) or "")
      .. (OS.Num(a.eta, 0) > 0 and (" ~" .. math.floor(a.eta) .. "s") or "")
    local modeTag = a.isQuickRide and "|cfffbbf24[QUICK]|r " or "|cff38bdf8[NORMAL]|r "
    p.banner.text:SetText(modeTag .. a.driver .. " -> " .. a.dest .. " (" .. OS.FormatMoney(a.price) .. ") [" .. OS.Str(a.stage, a.status) .. "]" .. qInfo)
    p.banner.actionBtn.text:SetText(rank >= arrRank and "Finish" or "Cancel")
    local btns = {
      { p.banner.actionBtn, true },
      { p.banner.leaveBtn, rank >= invRank },
      { p.banner.tradeBtn, rank >= invRank and rank < paidRank },
      { p.banner.acceptSumBtn, OS.Rider.pendingSummon and true or false },
      { p.banner.acceptInvBtn, OS.Rider.pendingInviteFrom ~= nil },
    }
    local prev = nil
    for i = 1, #btns do
      local b, show = btns[i][1], btns[i][2]
      if show then
        b:ClearAllPoints()
        if not prev then b:SetPoint("BOTTOMRIGHT", p.banner, "BOTTOMRIGHT", -6, 4)
        else b:SetPoint("RIGHT", prev, "LEFT", -4, 0) end
        b:Show(); prev = b
      else b:Hide() end
    end
    for s = 1, 5 do
      local sb = p.banner.starBtns[s]
      if rank >= paidRank then
        Theme.ApplyButtonStyle(sb, (a.stars and s <= a.stars) and "primary" or "default")
        sb:Show()
      else sb:Hide() end
    end
  else
    p.banner.text:SetText("No active ride. Select a driver below or click Quick Book.")
    p.banner.actionBtn:Hide(); p.banner.leaveBtn:Hide(); p.banner.tradeBtn:Hide()
    p.banner.acceptSumBtn:Hide(); p.banner.acceptInvBtn:Hide()
    for s = 1, 5 do p.banner.starBtns[s]:Hide() end
  end

  local mode = UI.rideMode or "drivers"
  local fltTxt = p.filterBox and p.filterBox:GetText() or ""
  local maxCap = math.floor(OS.Num(OS.db.rider.maxPrice, 0))
  if mode == "qb_list" or mode == "qb_map" then
    p.quickBookBtn.text:SetText(mode == "qb_list" and "Show on map" or "Show as list")
    Theme.ApplyButtonStyle(p.quickBookBtn, "tabActive")
    p.watchBtn.text:SetText("List")
    p.listFrame:Hide(); p.emptyLabel:Hide(); p.moreLabel:Hide(); p.gapsLabel:Hide()
    local selLoc, meta = nil, nil
    if OS.QuickBookMenu and OS.QuickBookMenu.Refresh then
      selLoc, meta = OS.QuickBookMenu.Refresh(mode, fltTxt, maxCap)
    end
    local qrCnt = meta and meta.qrLocations or 0
    local totCnt = meta and meta.totalLocations or 0
    p.countLabel:SetText(totCnt .. " hubs · |cfffbbf24" .. qrCnt .. " Quick|r")
    if p.rideActionBtn then
      if OS.Rider.active then
        local rp = OS.Rider.NextButtonPlan(nil)
        UI.lastRidePlan = rp
        p.rideActionBtn.text:SetText(rp.title or "Ride")
        if p.rideActionBtn.sub then p.rideActionBtn.sub:SetText(rp.sub or "") end
        if Theme.SetSummonButtonDim then Theme.SetSummonButtonDim(p.rideActionBtn, not rp.enabled) end
      elseif selLoc and selLoc.qrAvailable then
        p.rideActionBtn.text:SetText("Quick Ride: " .. OS.TruncUtf8(selLoc.name, 16) .. " (" .. OS.FormatMoney(selLoc.qrPrice) .. ")")
        if p.rideActionBtn.sub then p.rideActionBtn.sub:SetText("Golden pool · " .. selLoc.qrCount .. " lvl 20+ Warlocks") end
        if Theme.SetSummonButtonDim then Theme.SetSummonButtonDim(p.rideActionBtn, OS.InCombat()) end
      elseif selLoc and selLoc.canBookNormal then
        p.rideActionBtn.text:SetText("Book Normal: " .. OS.TruncUtf8(selLoc.name, 14) .. " (" .. OS.FormatMoney(selLoc.normalBookPrice) .. ")")
        if p.rideActionBtn.sub then p.rideActionBtn.sub:SetText("No Quick Ride available · normal list") end
        if Theme.SetSummonButtonDim then Theme.SetSummonButtonDim(p.rideActionBtn, OS.InCombat()) end
      else
        p.rideActionBtn.text:SetText("Select a location above")
        if p.rideActionBtn.sub then p.rideActionBtn.sub:SetText("Gold = Quick Ride · Blue = Normal") end
        if Theme.SetSummonButtonDim then Theme.SetSummonButtonDim(p.rideActionBtn, true) end
      end
    end
    return
  end

  if OS.QuickBookMenu and OS.QuickBookMenu.HideAll then OS.QuickBookMenu.HideAll() end
  p.quickBookBtn.text:SetText("Quick Ride")
  Theme.ApplyButtonStyle(p.quickBookBtn, "gold")
  p.watchBtn.text:SetText("Map")
  p.listFrame:Show(); p.moreLabel:Show(); p.gapsLabel:Show()

  local raw = OS.AdapterHost.GetDrivers(fltTxt, false, maxCap)
  local drivers = {}
  for i = 1, #raw do
    local d = raw[i]
    if not UI.openOnly or (d.state == "open" and (d.seats == nil or OS.Num(d.seats, 1) > 0)) then drivers[#drivers + 1] = d end
  end

  local maxOff = math.max(0, #drivers - MAX_DRIVER_ROWS)
  if UI.driverScrollOffset > maxOff then UI.driverScrollOffset = maxOff end
  local favs = (OS.db and OS.db.rider and OS.db.rider.favs) or {}
  if #drivers == 0 then p.emptyLabel:Show() else p.emptyLabel:Hide() end
  p.countLabel:SetText(#drivers .. (#drivers == 1 and " driver" or " drivers") .. " (Zero-VIP sort)")

  local selDriver = nil
  for i = 1, MAX_DRIVER_ROWS do
    local row, d = p.rows[i], drivers[UI.driverScrollOffset + i]
    if d then
      local isSel = (d.key == UI.selectedDriverKey)
      if isSel then selDriver = d end
      Theme.ApplyCard(row, isSel)
      row.driverKey = d.key
      local star = favs[d.key] and "|cfffbbf24*|r " or ""
      local full = (d.seats ~= nil and d.seats == 0) and " |cfffb7185FULL|r" or ""
      row.text:SetText(star .. d.name .. " - " .. d.dest .. "  " .. OS.FormatMoney(d.price) .. "  " .. StateColor(d.state) .. full .. " Q:" .. d.queue .. " " .. SourceBadge(d))
      row.actBtn.driver = d
      row.actBtn.text:SetText(d.readOnly and "Whisper" or "Book")
      Theme.ApplyButtonStyle(row.actBtn, d.readOnly and "default" or "primary")
      row.favBtn.driver = d
      row.favBtn.text:SetText(favs[d.key] and "Unfav" or "Fav")
      row.blockBtn.driver = d
      row:Show()
    else row.driverKey = nil; row:Hide() end
  end

  local rem = #drivers - (UI.driverScrollOffset + MAX_DRIVER_ROWS)
  if rem > 0 then p.moreLabel:SetText("+" .. rem .. " more (scroll wheel)")
  elseif UI.driverScrollOffset > 0 then p.moreLabel:SetText("Bottom (" .. #drivers .. " total)")
  else p.moreLabel:SetText("") end

  local gaps = OS.Rider.DemandGaps()
  if #gaps > 0 then
    local parts = {}
    for i = 1, math.min(4, #gaps) do parts[i] = gaps[i].name .. " (" .. gaps[i].demand .. ")" end
    p.gapsLabel:SetText("|cff38bdf8Demand Gaps (0 open):|r " .. table.concat(parts, ", "))
  else
    p.gapsLabel:SetText("Demand Gaps: none right now.")
  end

  if p.rideActionBtn and OS.Rider.NextButtonPlan then
    local rp = OS.Rider.NextButtonPlan(selDriver or FindSelectedDriver())
    UI.lastRidePlan = rp
    p.rideActionBtn.text:SetText(rp.title or "Quick Book Summon")
    if p.rideActionBtn.sub then p.rideActionBtn.sub:SetText(rp.sub or "") end
    if Theme.SetSummonButtonDim then Theme.SetSummonButtonDim(p.rideActionBtn, not rp.enabled) end
  end
end

function UI.RefreshDrive()
  local p = UI.panels and UI.panels.drive
  if not p then return end
  OS.EnsureDB()

  if not HasFocusSafe(p.destBox) then p.destBox:SetText(OS.db.driver.dest or "Orgrimmar") end
  if not HasFocusSafe(p.priceBox) then
    local pr = math.floor(OS.Num(OS.db.driver.price, 0))
    p.priceBox:SetText(pr > 0 and OS.FormatMoney(pr) or "0")
  end
  if not HasFocusSafe(p.noteBox) then p.noteBox:SetText(OS.db.driver.note or "") end

  local qrElig = OS.IsQuickRideEligible()
  local qrOn = qrElig and OS.db.driver.acceptQuickRides == true
  if p.qrOptInBtn then
    if p.qrOptInBtn.SetEnabled then p.qrOptInBtn:SetEnabled(qrElig) end
    p.qrOptInBtn.text:SetText(qrElig and (qrOn and "ON" or "OFF") or "Lvl 20+ WL")
    Theme.ApplyButtonStyle(p.qrOptInBtn, qrOn and "gold" or "subtle")
  end
  if p.wbSetupBtn then
    local wbOn = OS.db.driver.whisperBack and true or false
    p.wbSetupBtn.text:SetText(wbOn and "ON" or "OFF")
    Theme.ApplyButtonStyle(p.wbSetupBtn, wbOn and "primary" or "default")
  end

  local crew = OS.Driver.CrewList()
  if #crew == 0 then p.crewEmptyLabel:Show() else p.crewEmptyLabel:Hide() end
  for i = 1, MAX_CREW_ROWS do
    local row, c = p.crewRows[i], crew[i]
    if c then
      local badge = (c.status == "group") and "|cff34d399In Group|r" or ((c.status == "online") and "|cff38bdf8Online|r" or "|cff94a3b8Offline|r")
      row.text:SetText(OS.TruncUtf8(c.name, 26))
      row.statusBadge:SetText(badge)
      row.rmBtn.crewName = c.name
      row:Show()
    else row:Hide() end
  end

  if p.startServiceBtn then
    local isOpen = (OS.Driver.state ~= "closed")
    p.startServiceBtn.text:SetText(isOpen and "Return to Mini HUD" or "Start Summon Service")
  end
  if UI.reachModal and UI.reachModal:IsShown() then UI.RefreshReachModal() end
  UI.SyncCastButton()
end

function UI.RefreshReachModal()
  local m = UI.reachModal
  if not m or not OS.Driver or not OS.Driver.ReachabilityStatus then return end
  local rs = OS.Driver.ReachabilityStatus()
  for i = 1, 6 do
    local row, data = m.rows[i], rs.rows[i]
    if row and data then
      local col = data.level == "ok" and "|cff34d399" or (data.level == "bad" and "|cfffb7185" or (data.level == "warn" and "|cfffbbf24" or "|cff94a3b8"))
      row.lbl:SetText(data.label)
      row.val:SetText(col .. data.value .. "|r")
    end
  end
  if rs.fixText and rs.fixText ~= "" then
    m.fixText:SetText("Fix first: " .. rs.fixText)
    if rs.level == "bad" then m.fixCard:SetBackdropBorderColor(Theme.PALETTE.dangerBorder[1], Theme.PALETTE.dangerBorder[2], Theme.PALETTE.dangerBorder[3], 1)
    else m.fixCard:SetBackdropBorderColor(Theme.PALETTE.stoneBorder[1], Theme.PALETTE.stoneBorder[2], Theme.PALETTE.stoneBorder[3], 1) end
    m.fixCard:Show()
  else
    m.fixCard:Hide()
  end
end

function UI.ToggleReachModal()
  if not UI.reachModal then
    if type(CreateFrame) ~= "function" then return end
    local m = CreateFrame("Frame", "OpenSummonReachModal", UIParent, "BackdropTemplate")
    m:SetSize(340, 290)
    m:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    m:SetFrameStrata("FULLSCREEN_DIALOG")
    m:SetMovable(true); m:EnableMouse(true); m:RegisterForDrag("LeftButton")
    m:SetScript("OnDragStart", function(self) self:StartMoving() end)
    m:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    PaintBox(m, Theme.PALETTE.obsidian, Theme.PALETTE.voidPurpleLight)
    MakeLabel(m, "|cfff8fafcCan riders see you?|r", "GameFontNormalLarge", 14, -12)
    MakeLabel(m, "|cff94a3b8Green only with echo + peer/rider proof.|r", "GameFontDisableSmall", 14, -32)
    m.rows = {}
    for i = 1, 6 do
      local r = MakeCard(m, 312, 22, 14, -54 - (i - 1) * 24, Theme.PALETTE.cardBg, Theme.PALETTE.stoneBorder)
      r.lbl = MakeClip(r, "", "GameFontHighlightSmall", 8, nil, nil, nil, -140)
      r.val = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      r.val:SetPoint("RIGHT", r, "RIGHT", -8, 0)
      m.rows[i] = r
    end
    m.fixCard = MakeCard(m, 312, 38, 14, -204, Theme.PALETTE.bannerBg, Theme.PALETTE.dangerBorder)
    m.fixText = m.fixCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    m.fixText:SetPoint("LEFT", m.fixCard, "LEFT", 10, 0)
    m.fixText:SetPoint("RIGHT", m.fixCard, "RIGHT", -10, 0)
    if m.fixText.SetWordWrap then m.fixText:SetWordWrap(true) end
    if m.fixText.SetJustifyH then m.fixText:SetJustifyH("LEFT") end
    local chkBtn = MakeBtn(m, "Check again", 148, 26, function()
      OS.Driver.CheckReachabilityNow(); UI.RefreshReachModal()
    end, "primary", "Check Again", "Send a fresh beacon and ping now.")
    chkBtn:SetPoint("BOTTOMLEFT", m, "BOTTOMLEFT", 14, 12)
    local clsBtn = MakeBtn(m, "Close", 148, 26, function() m:Hide() end, "default", "Close", "Close checklist.")
    clsBtn:SetPoint("BOTTOMRIGHT", m, "BOTTOMRIGHT", -14, 12)
    m:Hide()
    UI.reachModal = m
  end
  if UI.reachModal:IsShown() then UI.reachModal:Hide()
  else UI.RefreshReachModal(); UI.reachModal:Show() end
end

function UI.RefreshNetworks()
  local p = UI.panels and UI.panels.networks
  if not p then return end
  OS.EnsureDB()
  local stDB, list = OS.db.stats or {}, OS.AdapterHost.List()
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
      row:Show()
    else row:Hide() end
  end
  p.fairnessFooter:SetText("Ignored VIP: " .. (stDB.ignoredVigFlags or 0) .. " flags / " .. (stDB.ignoredVigProofs or 0) .. " proofs | Tie hour: " .. OS.CurrentHour())
  p.fairnessMeta:SetText("Zero-VIP fair sort | Silent blocklist drops: " .. (stDB.blockedDrops or 0) .. " | /os fairness")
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
  if p.historyLabel then
    p.historyLabel:SetText("Local history: " .. math.floor(OS.Num(h.rides, 0)) .. " rides | " .. math.floor(OS.Num(h.summons, 0)) .. " summons")
  end
end

function UI.RefreshAll()
  UpdateNavStyles(); UI.RefreshRide(); UI.RefreshDrive(); UI.RefreshNetworks(); UI.RefreshBlocklist(); UI.RefreshSettings()
end

function UI.SetRideMode(mode)
  UI.rideMode = (mode == "qb_list" or mode == "qb_map") and mode or "drivers"
  UI.qbScrollOffset = 0
  if UI.panels and UI.panels.ride then UI.ShowTab("ride") end
end

function UI.OpenDriversFiltered(dest, driverKey)
  UI.rideMode = "drivers"
  UI.selectedDriverKey = driverKey
  if UI.ShowTab then UI.ShowTab("ride") end
  local rp = UI.panels and UI.panels.ride
  if rp and rp.filterBox and dest ~= nil then rp.filterBox:SetText(OS.Str(dest, "")) end
  UI.RefreshRide()
end

function UI.ShowTab(name)
  if not UI.frame then UI.Create() end
  if not UI.frame then return end
  local target = OS.Str(name, "ride"):lower()
  if not UI.panels[target] then target = "ride" end
  UI.forceMiniHud = false
  UI.activeTab = target; OS.EnsureDB(); OS.db.ui.activeTab = target
  if target == "drive" and OS.Driver and OS.Driver.RequestCrewExternalRefresh then OS.Driver.RequestCrewExternalRefresh() end
  for k, p in pairs(UI.panels) do if k == target then p:Show() else p:Hide() end end
  UI.frame:Show(); UI.RefreshAll()
end

function UI.Toggle()
  if not UI.frame then UI.Create() end
  if not UI.frame then return end
  if UI.frame:IsShown() then UI.frame:Hide(); UI.SyncCastButton()
  else UI.ShowTab(OS.db and OS.db.ui and OS.db.ui.activeTab or "ride") end
end

function UI.Create()
  if UI.frame or type(CreateFrame) ~= "function" then return UI.frame end
  local f = CreateFrame("Frame", "OpenSummonMainFrame", UIParent, "BackdropTemplate")
  f:SetSize(520, 580)
  f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  f:SetFrameStrata("DIALOG")
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function(self) self:StartMoving() end)
  f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
  Theme.ApplyWindowChrome(f)
  Theme.ApplyHeader(f)
  MakeBtn(f, "X", 24, 24, function() f:Hide(); UI.SyncCastButton() end, "danger", "Close", "Hide OpenSummons."):SetPoint("TOPRIGHT", f, "TOPRIGHT", -44, -27)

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
    { "networks", "Networks", 150, 78, "Toggle adapters and Zero-VIP counters." },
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
  BuildCastButton(f)
  UpdateNavStyles()
  return f
end

OS.On("DRIVERS_CHANGED", function() if UI.frame and UI.frame:IsShown() then UI.RefreshRide() end end)
OS.On("DEMAND_CHANGED", function() if UI.frame and UI.frame:IsShown() then UI.RefreshRide() end end)
OS.On("RIDER_CHANGED", function() if UI.frame and UI.frame:IsShown() then UI.RefreshRide() end end)
OS.On("DRIVER_CHANGED", function() UI.SyncCastButton(); if UI.frame and UI.frame:IsShown() then UI.RefreshDrive() end end)
OS.On("NETWORKS_CHANGED", function() if UI.frame and UI.frame:IsShown() then UI.RefreshNetworks() end end)
OS.On("BLOCKLIST_CHANGED", function()
  UpdateNavStyles()
  if UI.frame and UI.frame:IsShown() then UI.RefreshBlocklist(); UI.RefreshRide() end
end)
OS.On("DB_READY", function()
  UpdateNavStyles(); UI.SyncCastButton()
  if UI.frame and UI.frame:IsShown() then UI.RefreshAll() end
end)
OS.RegisterEvent("PLAYER_REGEN_DISABLED", function()
  if UI.castBtn then
    UI.castButtonDirty = true
    if UI.castBtn.combatLabel and OS.Driver and OS.Driver.state ~= "closed" then UI.castBtn.combatLabel:Show() end
    if Theme.SetSummonButtonDim then Theme.SetSummonButtonDim(UI.castBtn, true) end
  end
end)
OS.RegisterEvent("PLAYER_REGEN_ENABLED", function()
  if UI.castBtn then
    if UI.castBtn.combatLabel then UI.castBtn.combatLabel:Hide() end
    if Theme.SetSummonButtonDim then Theme.SetSummonButtonDim(UI.castBtn, false) end
  end
  if UI.castButtonDirty or (OS.Driver and OS.Driver.state ~= "closed") then UI.SyncCastButton() end
end)
OS.RegisterEvent("PLAYER_MOUNT_DISPLAY_CHANGED", function() if OS.Driver and OS.Driver.state ~= "closed" then UI.SyncCastButton() end end)

OS.Every(1, function()
  if UI.miniHud and UI.miniHud:IsShown() then
    UpdateMiniAdButton()
    local now = OS.Now()
    if (now - UI.lastReachTick) >= 5 then
      UI.lastReachTick = now
      UpdateMiniReachBadge()
    end
  end
  if UI.frame and UI.frame:IsShown() and UI.activeTab == "ride" and UI.panels and UI.panels.ride and UI.panels.ride.pingBtn then
    local rem = OS.AdapterHost.PingCooldownRemaining and OS.AdapterHost.PingCooldownRemaining() or 0
    UI.panels.ride.pingBtn.text:SetText(rem > 0 and ("Ping " .. rem .. "s") or "Ping")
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
    OS.Print("Commands: /os [toggle|ride|qb|map|drive|mini|reach|mappins|networks|blocklist|settings|minimap|fairness|available|pause|resume|unavailable|status]")
  end
end

UI.Helpers = {
  MakeLabel = MakeLabel, MakeClip = MakeClip, MakeCard = MakeCard,
  AttachTip = AttachTip, MakeBtn = MakeBtn, MakeBox = MakeBox,
  StateColor = StateColor, SourceBadge = SourceBadge,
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
