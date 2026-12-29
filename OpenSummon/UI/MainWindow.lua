-- OpenSummon: UI/MainWindow.lua
-- Clean, lean 480x520 four-tab UI (Ride, Drive, Networks, Fairness)
-- and /os, /opensummon slash commands.

local _, OS = ...
local UI = {}
OS.MainWindow = UI

local MAX_DRIVER_ROWS = 10
local MAX_QUEUE_ROWS = 5
local MAX_NET_ROWS = 6
local MAX_CREW_ROWS = 3

local COLOR_BG = { 0.07, 0.08, 0.11, 0.94 }
local COLOR_CARD = { 0.11, 0.13, 0.18, 0.92 }
local COLOR_BORDER = { 0.24, 0.29, 0.38, 0.90 }
local COLOR_ACCENT = { 0.22, 0.74, 0.97, 1.0 }

local function ApplyBackdrop(f, bg, border)
  if f and f.SetBackdrop then
    f:SetBackdrop({
      bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
      edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
      edgeSize = 10,
      insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    local c = bg or COLOR_CARD
    local b = border or COLOR_BORDER
    f:SetBackdropColor(c[1], c[2], c[3], c[4])
    f:SetBackdropBorderColor(b[1], b[2], b[3], b[4])
  end
end

local function MakeButton(parent, label, w, h, onClick)
  local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
  btn:SetSize(w, h)
  ApplyBackdrop(btn, { 0.14, 0.18, 0.25, 0.95 }, { 0.28, 0.36, 0.48, 0.95 })
  local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  fs:SetPoint("CENTER", 0, 0)
  fs:SetText(label)
  btn.text = fs
  btn:SetScript("OnClick", function(self, ...)
    if onClick then
      onClick(self, ...)
    end
  end)
  return btn
end

local function MakeEditBox(parent, w, h)
  local box = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
  box:SetSize(w, h)
  box:SetAutoFocus(false)
  if box.SetFontObject then
    box:SetFontObject("ChatFontNormal")
  end
  if box.SetTextInsets then
    box:SetTextInsets(6, 6, 2, 2)
  end
  ApplyBackdrop(box, { 0.05, 0.06, 0.08, 0.98 }, COLOR_BORDER)
  box:SetScript("OnEscapePressed", function(self)
    if self.ClearFocus then
      self:ClearFocus()
    end
  end)
  return box
end

local function MakeLabel(parent, text, fontObj, x, y, anchor)
  local fs = parent:CreateFontString(nil, "OVERLAY", fontObj or "GameFontHighlightSmall")
  fs:SetPoint(anchor or "TOPLEFT", parent, anchor or "TOPLEFT", x or 0, y or 0)
  fs:SetText(text or "")
  return fs
end

local function SourceBadge(d)
  local tags = {}
  local sources = d.sources or (d.adapterId and { d.adapterId }) or {}
  for i = 1, #sources do
    local id = sources[i]
    if id == "native" then
      tags[#tags + 1] = "OS"
    elseif id == "wuber" then
      tags[#tags + 1] = "W"
    elseif id == "chat" then
      tags[#tags + 1] = "Chat"
    else
      tags[#tags + 1] = id
    end
  end
  if #tags == 0 then
    return "[?]"
  end
  return "[" .. table.concat(tags, "+") .. "]"
end

local function StateColor(state)
  if state == "open" then
    return "|cff34d399open|r"
  elseif state == "busy" then
    return "|cfffbbf24busy|r"
  elseif state == "paused" then
    return "|cfffb7185paused|r"
  end
  return "|cff94a3b8" .. OS.Str(state, "?") .. "|r"
end

-- Build Tabs ------------------------------------------------------------------

local function BuildRideTab(panel)
  panel.filterBox = MakeEditBox(panel, 210, 24)
  panel.filterBox:SetPoint("TOPLEFT", panel, "TOPLEFT", 12, -10)
  panel.filterBox:SetScript("OnTextChanged", function()
    UI.RefreshRide()
  end)
  panel.filterBox:SetScript("OnEnterPressed", function(self)
    if self.ClearFocus then
      self:ClearFocus()
    end
    UI.RefreshRide()
  end)

  MakeButton(panel, "Ping", 56, 24, function()
    OS.AdapterHost.PingAll()
    OS.Print("Pinged all active networks for drivers.")
  end):SetPoint("LEFT", panel.filterBox, "RIGHT", 6, 0)

  MakeButton(panel, "Quick Book", 86, 24, function()
    local q = panel.filterBox:GetText()
    local ok, res = OS.Rider.QuickBook(q)
    if not ok then
      OS.Print("Quick Book failed: " .. OS.Str(res, "none"))
    end
  end):SetPoint("LEFT", panel.filterBox, "RIGHT", 68, 0)

  MakeButton(panel, "Watch", 60, 24, function()
    local q = panel.filterBox:GetText()
    if OS.Sanitize(q, 40) ~= "" then
      local on = OS.Rider.ToggleWatch(q)
      OS.Print((on and "Watching " or "Unwatched ") .. q)
    end
  end):SetPoint("LEFT", panel.filterBox, "RIGHT", 160, 0)

  -- Active ride banner
  local banner = CreateFrame("Frame", nil, panel, "BackdropTemplate")
  banner:SetSize(456, 42)
  banner:SetPoint("TOPLEFT", panel, "TOPLEFT", 12, -40)
  ApplyBackdrop(banner, { 0.08, 0.14, 0.22, 0.95 }, COLOR_ACCENT)
  banner.text = MakeLabel(banner, "No active ride.", "GameFontHighlightSmall", 10, -8)
  banner.cancelBtn = MakeButton(banner, "Cancel", 60, 22, function()
    OS.Rider.Cancel()
  end)
  banner.cancelBtn:SetPoint("RIGHT", banner, "RIGHT", -8, 0)
  banner.acceptInvBtn = MakeButton(banner, "Accept Inv", 76, 22, function()
    OS.Rider.AcceptPendingInvite()
  end)
  banner.acceptInvBtn:SetPoint("RIGHT", banner.cancelBtn, "LEFT", -6, 0)
  banner.acceptSumBtn = MakeButton(banner, "Accept Sum", 78, 22, function()
    OS.Rider.AcceptPendingSummon()
  end)
  banner.acceptSumBtn:SetPoint("RIGHT", banner.acceptInvBtn, "LEFT", -6, 0)
  panel.banner = banner

  -- Driver rows
  panel.rows = {}
  for i = 1, MAX_DRIVER_ROWS do
    local row = CreateFrame("Frame", nil, panel, "BackdropTemplate")
    row:SetSize(456, 28)
    row:SetPoint("TOPLEFT", panel, "TOPLEFT", 12, -88 - (i - 1) * 31)
    ApplyBackdrop(row, COLOR_CARD, COLOR_BORDER)
    row.text = MakeLabel(row, "", "GameFontHighlightSmall", 8, -8)

    row.hideBtn = MakeButton(row, "Hide", 40, 20, function(self)
      if self.driver then
        OS.Rider.ToggleHide(self.driver.name)
      end
    end)
    row.hideBtn:SetPoint("RIGHT", row, "RIGHT", -6, 0)

    row.favBtn = MakeButton(row, "Fav", 36, 20, function(self)
      if self.driver then
        OS.Rider.ToggleFav(self.driver.name)
      end
    end)
    row.favBtn:SetPoint("RIGHT", row.hideBtn, "LEFT", -4, 0)

    row.actBtn = MakeButton(row, "Book", 52, 20, function(self)
      local d = self.driver
      if not d then
        return
      end
      if d.readOnly then
        local chat = OS.AdapterHost.Get("chat")
        if chat and chat.OpenWhisper then
          chat.OpenWhisper(d.name, d.dest)
        end
      else
        local ok, err = OS.Rider.BookDriver(d)
        if not ok then
          OS.Print("Book failed: " .. OS.Str(err, "error"))
        end
      end
    end)
    row.actBtn:SetPoint("RIGHT", row.favBtn, "LEFT", -4, 0)

    row:Hide()
    panel.rows[i] = row
  end

  panel.emptyLabel = MakeLabel(panel, "No drivers heard yet. Click Ping or wait for beacons.", "GameFontDisableSmall", 18, -110)
  panel.gapsLabel = MakeLabel(panel, "", "GameFontNormalSmall", 12, -408)
end

local function BuildDriveTab(panel)
  MakeLabel(panel, "Destination:", "GameFontHighlightSmall", 12, -14)
  panel.destBox = MakeEditBox(panel, 170, 22)
  panel.destBox:SetPoint("TOPLEFT", panel, "TOPLEFT", 90, -10)

  MakeLabel(panel, "Price:", "GameFontHighlightSmall", 272, -14)
  panel.priceBox = MakeEditBox(panel, 70, 22)
  panel.priceBox:SetPoint("TOPLEFT", panel, "TOPLEFT", 312, -10)

  MakeButton(panel, "Open", 56, 24, function()
    local dest = panel.destBox:GetText()
    local price = OS.ParseMoney(panel.priceBox:GetText())
    OS.Driver.Open(dest, price > 0 and price or nil)
  end):SetPoint("TOPLEFT", panel, "TOPLEFT", 12, -40)

  MakeButton(panel, "Pause", 56, 24, function()
    OS.Driver.Pause("manual", true)
  end):SetPoint("TOPLEFT", panel, "TOPLEFT", 74, -40)

  MakeButton(panel, "Close", 56, 24, function()
    OS.Driver.Close()
  end):SetPoint("TOPLEFT", panel, "TOPLEFT", 136, -40)

  -- Hardware-event SecureActionButtonTemplate summon macro button.
  local summonBtn = CreateFrame("Button", "OpenSummonCastButton", panel, "SecureActionButtonTemplate,BackdropTemplate")
  summonBtn:SetSize(124, 24)
  summonBtn:SetPoint("TOPLEFT", panel, "TOPLEFT", 204, -40)
  ApplyBackdrop(summonBtn, { 0.16, 0.12, 0.28, 0.96 }, { 0.65, 0.45, 0.95, 0.95 })
  if summonBtn.SetAttribute then
    summonBtn:SetAttribute("type", "macro")
    summonBtn:SetAttribute("macrotext", "/cast Ritual of Summoning")
  end
  summonBtn.text = MakeLabel(summonBtn, "Summon (Macro)", "GameFontHighlightSmall", 0, 0, "CENTER")
  summonBtn:SetScript("PostClick", function()
    OS.Driver.OnSummonClicked()
  end)
  panel.summonBtn = summonBtn

  MakeButton(panel, "Post /Services", 98, 24, function()
    local chat = OS.AdapterHost.Get("chat")
    if chat and chat.PostServicesAd then
      local s = OS.Driver.GetShift()
      local ad = "WTS Summon to " .. s.dest .. " - " .. OS.FormatMoney(s.price) .. " (OpenSummon)"
      local ok, err = chat.PostServicesAd(ad)
      if ok then
        OS.Print("Posted ad to /Services.")
      else
        OS.Print("Ad blocked: " .. OS.Str(err, "services_only"))
      end
    end
  end):SetPoint("TOPLEFT", panel, "TOPLEFT", 336, -40)

  panel.statusLabel = MakeLabel(panel, "", "GameFontNormalSmall", 12, -72)

  -- 3-window clicker crew section
  MakeLabel(panel, "Clicker Crew (max 3):", "GameFontNormalSmall", 12, -98)
  panel.crewBox = MakeEditBox(panel, 160, 22)
  panel.crewBox:SetPoint("TOPLEFT", panel, "TOPLEFT", 148, -94)
  MakeButton(panel, "Add", 48, 22, function()
    local ok, err = OS.Driver.AddCrew(panel.crewBox:GetText())
    if ok then
      panel.crewBox:SetText("")
    else
      OS.Print("Crew add failed: " .. OS.Str(err, "error"))
    end
  end):SetPoint("LEFT", panel.crewBox, "RIGHT", 6, 0)

  panel.crewRows = {}
  for i = 1, MAX_CREW_ROWS do
    local row = CreateFrame("Frame", nil, panel, "BackdropTemplate")
    row:SetSize(456, 24)
    row:SetPoint("TOPLEFT", panel, "TOPLEFT", 12, -122 - (i - 1) * 26)
    ApplyBackdrop(row, COLOR_CARD, COLOR_BORDER)
    row.text = MakeLabel(row, "", "GameFontHighlightSmall", 8, -6)
    row.rmBtn = MakeButton(row, "X", 26, 18, function(self)
      if self.crewName then
        OS.Driver.RemoveCrew(self.crewName)
      end
    end)
    row.rmBtn:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    row.togBtn = MakeButton(row, "Toggle", 56, 18, function(self)
      if self.crewName then
        OS.Driver.ToggleMyWindow(self.crewName)
      end
    end)
    row.togBtn:SetPoint("RIGHT", row.rmBtn, "LEFT", -4, 0)
    row:Hide()
    panel.crewRows[i] = row
  end

  -- Unified queue section
  MakeLabel(panel, "Unified Queue:", "GameFontNormalSmall", 12, -210)
  panel.queueRows = {}
  for i = 1, MAX_QUEUE_ROWS do
    local row = CreateFrame("Frame", nil, panel, "BackdropTemplate")
    row:SetSize(456, 32)
    row:SetPoint("TOPLEFT", panel, "TOPLEFT", 12, -230 - (i - 1) * 35)
    ApplyBackdrop(row, COLOR_CARD, COLOR_BORDER)
    row.text = MakeLabel(row, "", "GameFontHighlightSmall", 8, -9)

    row.doneBtn = MakeButton(row, "Done", 44, 22, function(self)
      if self.reqId then
        OS.Driver.MarkDone(self.reqId)
      end
    end)
    row.doneBtn:SetPoint("RIGHT", row, "RIGHT", -6, 0)

    row.invBtn = MakeButton(row, "Inv", 36, 22, function(self)
      if self.reqId then
        OS.Driver.OnInviteClicked(self.reqId)
      end
    end)
    row.invBtn:SetPoint("RIGHT", row.doneBtn, "LEFT", -4, 0)

    row.decBtn = MakeButton(row, "No", 32, 22, function(self)
      if self.reqId then
        OS.Driver.Decline(self.reqId, "busy")
      end
    end)
    row.decBtn:SetPoint("RIGHT", row.invBtn, "LEFT", -4, 0)

    row.accBtn = MakeButton(row, "Acc", 36, 22, function(self)
      if self.reqId then
        OS.Driver.AcceptById(self.reqId)
      end
    end)
    row.accBtn:SetPoint("RIGHT", row.decBtn, "LEFT", -4, 0)

    row:Hide()
    panel.queueRows[i] = row
  end
end

local function BuildNetworksTab(panel)
  MakeLabel(panel, "Pluggable Networks (\"They are the app, we are the phone\"):", "GameFontNormalSmall", 12, -12)
  panel.rows = {}
  for i = 1, MAX_NET_ROWS do
    local row = CreateFrame("Frame", nil, panel, "BackdropTemplate")
    row:SetSize(456, 48)
    row:SetPoint("TOPLEFT", panel, "TOPLEFT", 12, -38 - (i - 1) * 54)
    ApplyBackdrop(row, COLOR_CARD, COLOR_BORDER)
    row.title = MakeLabel(row, "", "GameFontNormal", 10, -8)
    row.meta = MakeLabel(row, "", "GameFontDisableSmall", 10, -26)
    row.toggleBtn = MakeButton(row, "Toggle", 72, 24, function(self)
      if self.adapterId then
        local on = OS.AdapterHost.IsEnabled(self.adapterId)
        OS.AdapterHost.SetEnabled(self.adapterId, not on)
      end
    end)
    row.toggleBtn:SetPoint("RIGHT", row, "RIGHT", -10, 0)
    row:Hide()
    panel.rows[i] = row
  end
end

local function BuildFairnessTab(panel)
  local rules = {
    "Zero-VIP Guarantee: no hardcoded names, founders, or hidden tiers.",
    "1. Local let-down list (your clicks only) sorts last.",
    "2. Local favorites (your clicks only) sort first.",
    "3. Availability: open (free) > open (queued) > busy > paused.",
    "4. Lower price first (priced rows ahead of unpriced).",
    "5. Shorter queue length first.",
    "6. Hourly deterministic TieHash rotates equal ties evenly.",
    "7. Alphabetical canonical key as final tie-breaker.",
  }
  for i = 1, #rules do
    MakeLabel(panel, rules[i], "GameFontHighlightSmall", 14, -16 - (i - 1) * 20)
  end
  panel.statsLabel = MakeLabel(panel, "", "GameFontNormal", 14, -200)
  panel.noteLabel = MakeLabel(panel, "Wuber bridge discards fields 25/34 and VG packets automatically.", "GameFontDisableSmall", 14, -296)
end

-- Refresh routines ------------------------------------------------------------

function UI.RefreshRide()
  local p = UI.panels and UI.panels.ride
  if not p then
    return
  end
  local a = OS.Rider.active
  if a then
    p.banner.text:SetText("Active: " .. a.driver .. " -> " .. a.dest .. " (" .. OS.FormatMoney(a.price) .. ") [" .. OS.Str(a.stage, a.status) .. "]")
    p.banner.cancelBtn:Show()
    if OS.Rider.pendingInviteFrom then p.banner.acceptInvBtn:Show() else p.banner.acceptInvBtn:Hide() end
    if OS.Rider.pendingSummon then p.banner.acceptSumBtn:Show() else p.banner.acceptSumBtn:Hide() end
  else
    p.banner.text:SetText("No active ride. Pick a driver below or click Quick Book.")
    p.banner.cancelBtn:Hide()
    p.banner.acceptInvBtn:Hide()
    p.banner.acceptSumBtn:Hide()
  end

  local filter = p.filterBox and p.filterBox:GetText() or ""
  local drivers = OS.AdapterHost.GetDrivers(filter)
  local favs = (OS.db and OS.db.rider and OS.db.rider.favs) or {}

  if #drivers == 0 then
    p.emptyLabel:Show()
  else
    p.emptyLabel:Hide()
  end

  for i = 1, MAX_DRIVER_ROWS do
    local row = p.rows[i]
    local d = drivers[i]
    if d then
      local star = favs[d.key] and "* " or ""
      local line = star .. d.name .. "  " .. d.dest .. "  " .. OS.FormatMoney(d.price) .. "  " .. StateColor(d.state) .. " Q:" .. d.queue .. " " .. SourceBadge(d)
      row.text:SetText(line)
      row.actBtn.driver = d
      row.actBtn.text:SetText(d.readOnly and "Whisper" or "Book")
      row.favBtn.driver = d
      row.favBtn.text:SetText(favs[d.key] and "Unfav" or "Fav")
      row.hideBtn.driver = d
      row:Show()
    else
      row:Hide()
    end
  end

  local gaps = OS.Rider.DemandGaps()
  if #gaps > 0 then
    local parts = {}
    local limit = math.min(4, #gaps)
    for i = 1, limit do
      parts[i] = gaps[i].name .. " (" .. gaps[i].demand .. ")"
    end
    p.gapsLabel:SetText("Demand Gaps (0 open): " .. table.concat(parts, ", "))
  else
    p.gapsLabel:SetText("Demand Gaps: none right now.")
  end
end

function UI.RefreshDrive()
  local p = UI.panels and UI.panels.drive
  if not p then
    return
  end
  local s = OS.Driver.GetShift()
  local shards = OS.ShardCount()
  local reason = OS.Driver.pauseReason and (" [" .. OS.Driver.pauseReason .. "]") or ""
  p.statusLabel:SetText("State: " .. StateColor(OS.Driver.state) .. reason .. "  |  Shards: " .. shards .. "  |  Crew online: " .. OS.Driver.CrewOnlineCount() .. "/3  |  Price: " .. OS.FormatMoney(s.price))

  if p.destBox:GetText() == "" then
    p.destBox:SetText(s.dest or "Orgrimmar")
  end
  if p.priceBox:GetText() == "" then
    p.priceBox:SetText(OS.FormatMoney(s.price))
  end

  local crew = OS.Driver.CrewList()
  for i = 1, MAX_CREW_ROWS do
    local row = p.crewRows[i]
    local c = crew[i]
    if c then
      row.text:SetText(c.name .. "  [" .. (c.online and "|cff34d399online|r" or "|cff94a3b8off|r") .. "]")
      row.rmBtn.crewName = c.name
      row.togBtn.crewName = c.name
      row:Show()
    else
      row:Hide()
    end
  end

  local q = OS.Driver.queue
  for i = 1, MAX_QUEUE_ROWS do
    local row = p.queueRows[i]
    local e = q[i]
    if e then
      row.text:SetText("#" .. i .. " " .. e.rider .. " [" .. (e.adapterId or "?") .. "] " .. OS.FormatMoney(e.price) .. " - " .. OS.Str(e.stage, e.status))
      row.accBtn.reqId = e.id
      row.decBtn.reqId = e.id
      row.invBtn.reqId = e.id
      row.doneBtn.reqId = e.id
      row:Show()
    else
      row:Hide()
    end
  end
end

function UI.RefreshNetworks()
  local p = UI.panels and UI.panels.networks
  if not p then
    return
  end
  local list = OS.AdapterHost.List()
  for i = 1, MAX_NET_ROWS do
    local row = p.rows[i]
    local a = list[i]
    if a then
      local on = OS.AdapterHost.IsEnabled(a.id)
      local st = type(a.Stats) == "function" and a:Stats() or {}
      row.title:SetText(a.label .. "  " .. (on and "|cff34d399ON|r" or "|cff94a3b8OFF|r"))
      if a.isStub then
        row.meta:SetText(a.stubNote or "Stub")
      else
        row.meta:SetText("RX: " .. (st.rx or 0) .. "  TX: " .. (st.tx or 0) .. "  Seen: " .. (st.seen or 0) .. "  Dropped: " .. (st.dropped or 0))
      end
      row.toggleBtn.adapterId = a.id
      row.toggleBtn.text:SetText(on and "Disable" or "Enable")
      row:Show()
    else
      row:Hide()
    end
  end
end

function UI.RefreshFairness()
  local p = UI.panels and UI.panels.fairness
  if not p then
    return
  end
  OS.EnsureDB()
  local st = OS.db.stats or {}
  p.statsLabel:SetText(
    "Ignored VIP flags (f25): " .. (st.ignoredVigFlags or 0) .. "\n"
      .. "Ignored signed proofs (f34/VG): " .. (st.ignoredVigProofs or 0) .. "\n"
      .. "Public chat ads parsed: " .. (st.chatAdsSeen or 0) .. "\n"
      .. "/Services ads posted: " .. (st.servicesPosts or 0) .. "\n"
      .. "Current tie-rotation hour: " .. OS.CurrentHour()
  )
end

function UI.RefreshAll()
  UI.RefreshRide()
  UI.RefreshDrive()
  UI.RefreshNetworks()
  UI.RefreshFairness()
end

-- Main Frame Creation ---------------------------------------------------------

function UI.ShowTab(name)
  if not UI.frame then
    UI.Create()
  end
  if not UI.frame then
    return
  end
  local target = name or "ride"
  if not UI.panels[target] then
    target = "ride"
  end
  OS.EnsureDB()
  OS.db.ui.activeTab = target
  for k, p in pairs(UI.panels) do
    if k == target then
      p:Show()
    else
      p:Hide()
    end
  end
  UI.frame:Show()
  UI.RefreshAll()
end

function UI.Toggle()
  if not UI.frame then
    UI.Create()
  end
  if not UI.frame then
    return
  end
  if UI.frame:IsShown() then
    UI.frame:Hide()
  else
    UI.ShowTab(OS.db and OS.db.ui and OS.db.ui.activeTab or "ride")
  end
end

function UI.Create()
  if UI.frame or type(CreateFrame) ~= "function" then
    return UI.frame
  end
  local f = CreateFrame("Frame", "OpenSummonMainFrame", UIParent, "BackdropTemplate")
  f:SetSize(480, 520)
  f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  f:SetFrameStrata("DIALOG")
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function(self)
    self:StartMoving()
  end)
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
  end)
  ApplyBackdrop(f, COLOR_BG, COLOR_BORDER)

  MakeLabel(f, "|cff38bdf8OpenSummon|r  v" .. OS.VERSION .. "  |cff94a3b8(Zero-VIP)|r", "GameFontNormalLarge", 14, -12)
  MakeButton(f, "X", 24, 22, function()
    f:Hide()
  end):SetPoint("TOPRIGHT", f, "TOPRIGHT", -10, -10)

  local tabDefs = {
    { id = "ride", label = "Ride" },
    { id = "drive", label = "Drive" },
    { id = "networks", label = "Networks" },
    { id = "fairness", label = "Fairness" },
  }
  UI.tabs = {}
  UI.panels = {}
  for i = 1, #tabDefs do
    local td = tabDefs[i]
    local tb = MakeButton(f, td.label, 88, 24, function()
      UI.ShowTab(td.id)
    end)
    tb:SetPoint("TOPLEFT", f, "TOPLEFT", 12 + (i - 1) * 94, -40)
    UI.tabs[td.id] = tb

    local p = CreateFrame("Frame", nil, f)
    p:SetSize(480, 444)
    p:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -70)
    p:Hide()
    UI.panels[td.id] = p
  end

  BuildRideTab(UI.panels.ride)
  BuildDriveTab(UI.panels.drive)
  BuildNetworksTab(UI.panels.networks)
  BuildFairnessTab(UI.panels.fairness)

  f:Hide()
  UI.frame = f
  return f
end

-- Live UI refresh bindings.
OS.On("DRIVERS_CHANGED", function() if UI.frame and UI.frame:IsShown() then UI.RefreshRide() end end)
OS.On("DEMAND_CHANGED", function() if UI.frame and UI.frame:IsShown() then UI.RefreshRide() end end)
OS.On("RIDER_CHANGED", function() if UI.frame and UI.frame:IsShown() then UI.RefreshRide() end end)
OS.On("DRIVER_CHANGED", function() if UI.frame and UI.frame:IsShown() then UI.RefreshDrive() end end)
OS.On("NETWORKS_CHANGED", function() if UI.frame and UI.frame:IsShown() then UI.RefreshNetworks() end end)

-- Slash commands: /os and /opensummon
function UI.HandleSlash(raw)
  local cmd = OS.Str(raw, ""):lower():match("^%s*(.-)%s*$") or ""
  if cmd == "" or cmd == "show" or cmd == "toggle" then
    UI.Toggle()
  elseif cmd == "open" then
    OS.Driver.Open()
    OS.Print("Driver shift OPEN (" .. OS.Driver.GetShift().dest .. ").")
  elseif cmd == "pause" then
    OS.Driver.Pause("manual", true)
    OS.Print("Driver shift PAUSED.")
  elseif cmd == "close" then
    OS.Driver.Close()
    OS.Print("Driver shift CLOSED.")
  elseif cmd == "fairness" then
    UI.ShowTab("fairness")
  elseif cmd == "networks" then
    UI.ShowTab("networks")
  elseif cmd == "drive" then
    UI.ShowTab("drive")
  elseif cmd == "ride" then
    UI.ShowTab("ride")
  elseif cmd == "status" then
    local ds = OS.Driver.GetShift()
    local drivers = OS.AdapterHost.GetDrivers("")
    OS.Print("Shift=" .. OS.Driver.state .. " Dest=" .. ds.dest .. " Shards=" .. OS.ShardCount() .. " Drivers=" .. #drivers .. " IgnoredProofs=" .. (OS.db.stats.ignoredVigProofs or 0))
  else
    OS.Print("Commands: /os [toggle|ride|drive|networks|fairness|open|pause|close|status]")
  end
end

_G.SLASH_OPENSUMMON1 = "/os"
_G.SLASH_OPENSUMMON2 = "/opensummon"
if type(_G.SlashCmdList) ~= "table" then
  _G.SlashCmdList = {}
end
_G.SlashCmdList["OPENSUMMON"] = UI.HandleSlash

OS.RegisterEvent("PLAYER_LOGIN", function()
  UI.Create()
end)
