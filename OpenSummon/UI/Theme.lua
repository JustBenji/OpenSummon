local _, OS = ...
local Theme = {}
OS.UITheme = Theme
local floor, max, min, abs, sin = math.floor, math.max, math.min, math.abs, math.sin
local WHITE, STAR = "Interface\\Buttons\\WHITE8X8", "Interface\\Cooldown\\star4"
local GLOW_PURPLE, GLOW_GOLD, GLOW_GREEN = { 0.680, 0.360, 1.000 }, { 0.984, 0.749, 0.141 }, { 0.204, 0.827, 0.600 }
local MEDIA = "Interface\\AddOns\\OpenSummon\\Media\\"

local ASSETS = {
  corner = MEDIA .. "corner.tga", corner_gold = MEDIA .. "corner_gold.tga",
  rail_h = MEDIA .. "rail_h.tga", rail_h_gold = MEDIA .. "rail_h_gold.tga",
  rail_v = MEDIA .. "rail_v.tga", rail_v_gold = MEDIA .. "rail_v_gold.tga",
  surface = MEDIA .. "surface.tga", header_bg = MEDIA .. "header_bg.tga",
  summon_btn = MEDIA .. "summon_btn.tga", summon_btn_gold = MEDIA .. "summon_btn_gold.tga",
  logo64 = MEDIA .. "logo64.tga", mini_azeroth = MEDIA .. "mini_azeroth.tga",
  step_track = MEDIA .. "step_track.tga", step_fill = MEDIA .. "step_fill.tga", step_nodes = MEDIA .. "step_nodes.tga",
  card_list = MEDIA .. "card_list.tga", card_map = MEDIA .. "card_map.tga", card_quickride = MEDIA .. "card_quickride.tga",
}
Theme.ASSETS = ASSETS

Theme.SKIN_ART = { corner = { 44, 44, -4 }, railH = { 512, 32, 18, 25.12 }, railV = { 32, 512, 18, 28.45 }, railInset = 34 }
local COMPACT_SKIN_ART = { corner = { 30, 30, -3 }, railH = { 512, 32, 12, 25.12 }, railV = { 32, 512, 12, 28.45 }, railInset = 23 }

local P = {
  obsidian = { 0.063, 0.071, 0.102, 0.98 }, cardBg = { 0.082, 0.094, 0.141, 0.96 },
  cardSubBg = { 0.106, 0.122, 0.184, 0.96 }, cardSelected = { 0.145, 0.106, 0.235, 0.98 },
  inputBg = { 0.051, 0.059, 0.090, 0.98 }, tabStripBg = { 0.075, 0.086, 0.133, 0.96 },
  divider = { 0.145, 0.165, 0.247, 0.95 }, stoneBorder = { 0.165, 0.188, 0.275, 1.0 },
  btnBg = { 0.110, 0.125, 0.184, 0.98 }, btnBorder = { 0.200, 0.227, 0.325, 1.0 },
  btnHover = { 0.165, 0.145, 0.260, 0.98 }, primaryBg = { 0.310, 0.145, 0.620, 0.98 },
  primaryBorder = { 0.659, 0.333, 0.969, 1.0 }, successBg = { 0.082, 0.208, 0.157, 0.98 },
  successBorder = { 0.204, 0.827, 0.600, 1.0 }, dangerBg = { 0.220, 0.086, 0.125, 0.98 },
  dangerBorder = { 0.780, 0.240, 0.340, 1.0 }, warnBg = { 0.285, 0.165, 0.045, 0.98 },
  warnBorder = { 0.961, 0.620, 0.043, 1.0 }, goldBg = { 0.290, 0.210, 0.055, 0.98 },
  goldBorder = { 0.984, 0.749, 0.141, 1.0 }, blueBg = { 0.065, 0.180, 0.275, 0.98 },
  blueBorder = { 0.220, 0.741, 0.973, 1.0 }, slateBorder = { 0.392, 0.455, 0.545, 1.0 },
  bannerBg = { 0.094, 0.082, 0.165, 0.98 }, voidPurple = { 0.486, 0.227, 0.929, 1.0 },
  voidPurpleLight = { 0.659, 0.333, 0.969, 1.0 }, runeLavender = { 0.753, 0.518, 0.988, 1.0 },
  tabActiveText = { 0.973, 0.980, 0.988, 1.0 }, tabIdleText = { 0.620, 0.671, 0.780, 1.0 },
}
Theme.PALETTE = P

local FLAT_SPEC = { bgFile = WHITE, edgeFile = WHITE, edgeSize = 1, insets = { left = 1, right = 1, top = 1, bottom = 1 } }
local FILL_SPEC = { bgFile = WHITE, insets = { left = 6, right = 6, top = 6, bottom = 6 } }
local BTN_STYLES = {
  primary = { P.primaryBg, P.primaryBorder }, success = { P.successBg, P.successBorder },
  gold = { P.goldBg, P.goldBorder }, blue = { P.blueBg, P.blueBorder },
  danger = { P.dangerBg, P.dangerBorder }, warn = { P.warnBg, P.warnBorder },
  tabActive = { P.cardSelected, P.runeLavender }, subtle = { P.cardBg, P.stoneBorder },
}

local function ClearBackdropCache(f)
  if not f then return end
  f._osBackdropSpec = nil
  f._osBgR, f._osBgG, f._osBgB, f._osBgA = nil, nil, nil, nil
  f._osBdR, f._osBdG, f._osBdB, f._osBdA = nil, nil, nil, nil
end

local function SetBgColor(f, r, g, b, a)
  if f._osBgR == r and f._osBgG == g and f._osBgB == b and f._osBgA == a then return end
  f:SetBackdropColor(r, g, b, a)
  f._osBgR, f._osBgG, f._osBgB, f._osBgA = r, g, b, a
end

local function SetBdColor(f, r, g, b, a)
  if f._osBdR == r and f._osBdG == g and f._osBdB == b and f._osBdA == a then return end
  f:SetBackdropBorderColor(r, g, b, a)
  f._osBdR, f._osBdG, f._osBdB, f._osBdA = r, g, b, a
end

local function EnsureSpec(f, spec)
  if f._osBackdropSpec == spec then return end
  f:SetBackdrop(spec)
  ClearBackdropCache(f)
  f._osBackdropSpec = spec
end

local function PaintBackdrop(f, bg, bd)
  if not f or not f.SetBackdrop then return end
  EnsureSpec(f, FLAT_SPEC)
  local c, b = bg or P.cardBg, bd or P.stoneBorder
  SetBgColor(f, c[1], c[2], c[3], c[4] or 0.96)
  SetBdColor(f, b[1], b[2], b[3], b[4] or 1.0)
end
Theme.PaintBackdrop = PaintBackdrop

local function MakeTex(parent, layer, sub)
  if not parent or type(parent.CreateTexture) ~= "function" then return nil end
  return parent:CreateTexture(nil, layer or "ARTWORK", nil, sub or 0)
end

local function FillRect(tex, parent, ox0, oy0, ox1, oy1)
  tex:ClearAllPoints()
  tex:SetPoint("TOPLEFT", parent, "TOPLEFT", ox0 or 0, oy0 or 0)
  tex:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", ox1 or 0, oy1 or 0)
end

local function SetSolid(tex, c)
  if not tex or not c then return end
  local r, g, b, a = c[1], c[2], c[3], c[4] or 1
  if tex._osSolidR == r and tex._osSolidG == g and tex._osSolidB == b and tex._osSolidA == a then return end
  tex._osSolidR, tex._osSolidG, tex._osSolidB, tex._osSolidA = r, g, b, a
  if type(tex.SetColorTexture) == "function" then
    tex:SetColorTexture(r, g, b, a)
  elseif type(tex.SetTexture) == "function" then
    if not tex._osSolidTexInit then tex:SetTexture(WHITE); tex._osSolidTexInit = true end
    if type(tex.SetVertexColor) == "function" then tex:SetVertexColor(r, g, b, a) end
  end
end
Theme.SetSolid = SetSolid

local function PlaceCorner(pool, key, host, panel, artPath, sz, pt, ox, oy, u0, u1, v0, v1)
  local t = pool[key] or MakeTex(host, "OVERLAY", 3)
  if not t then return end
  pool[key] = t
  t:SetTexture(artPath); t:SetSize(sz, sz); t:ClearAllPoints(); t:SetPoint(pt, panel, pt, ox, oy)
  if t.SetTexCoord then t:SetTexCoord(u0, u1, v0, v1) end
  t:Show()
end

local function LayoutRailPool(host, panel, pool, span, tileLen, thick, artPath, isHoriz, flip, anchor, sx, sy, dx, dy)
  local count = 0
  if span > 1 and tileLen > 1 then
    local used = 0
    while used < span - 0.5 do
      count = count + 1
      local seg = min(tileLen, span - used)
      local frac = seg / tileLen
      local t = pool[count] or MakeTex(host, "OVERLAY", 1)
      if not t then return end
      pool[count] = t
      t:SetTexture(artPath); t:ClearAllPoints()
      t:SetPoint(anchor, panel, anchor, sx + dx * used, sy + dy * used)
      if isHoriz then
        t:SetSize(seg, thick)
        if t.SetTexCoord then t:SetTexCoord(0, frac, flip and 1 or 0, flip and 0 or 1) end
      else
        t:SetSize(thick, seg)
        if t.SetTexCoord then t:SetTexCoord(flip and 1 or 0, flip and 0 or 1, 0, frac) end
      end
      t:Show()
      used = used + seg
    end
  end
  for i = count + 1, #pool do pool[i]:Hide() end
end

function Theme.ApplyWindowChrome(panel, opts)
  if not panel then return nil end
  opts = type(opts) == "table" and opts or nil
  local bg = P.obsidian
  if panel.SetBackdrop then
    EnsureSpec(panel, FILL_SPEC); SetBgColor(panel, bg[1], bg[2], bg[3], bg[4] or 0.98)
  else
    local bgTex = MakeTex(panel, "BACKGROUND", -8)
    if bgTex then SetSolid(bgTex, bg); FillRect(bgTex, panel, 6, -6, -6, 6); panel._osBgFill = bgTex end
  end
  local chrome = {
    corners = {}, pools = { top = {}, bottom = {}, left = {}, right = {} },
    _compact = opts and opts.compact and true or false, _accent = "purple",
  }
  if not (opts and opts.noSurface) then
    local surf = MakeTex(panel, "BACKGROUND", -7)
    if surf then
      surf:SetTexture(ASSETS.surface, "REPEAT", "REPEAT")
      if surf.SetHorizTile then surf:SetHorizTile(true) end
      if surf.SetVertTile then surf:SetVertTile(true) end
      local ins = (opts and opts.compact) and 10 or 16
      FillRect(surf, panel, ins, -ins, -ins, ins)
      if surf.SetAlpha then surf:SetAlpha(0.85) end
      chrome.surface = surf
    end
  end
  if type(CreateFrame) == "function" and type(panel.CreateTexture) == "function" then
    local host = CreateFrame("Frame", nil, panel)
    host:SetAllPoints(panel)
    if host.EnableMouse then host:EnableMouse(false) end
    if panel.GetFrameLevel and host.SetFrameLevel then host:SetFrameLevel((panel:GetFrameLevel() or 1) + 6) end
    function chrome:Layout()
      local w = (panel.GetWidth and panel:GetWidth()) or panel._w or 520
      local h = (panel.GetHeight and panel:GetHeight()) or panel._h or 580
      if w <= 0 or h <= 0 then return end
      local rw, rh, isGold = floor(w + 0.5), floor(h + 0.5), (self._accent == "gold")
      if self._lastW == rw and self._lastH == rh and self._lastGold == isGold then return end
      local ca = isGold and ASSETS.corner_gold or ASSETS.corner
      local rha = isGold and ASSETS.rail_h_gold or ASSETS.rail_h
      local rva = isGold and ASSETS.rail_v_gold or ASSETS.rail_v
      if self._lastW == rw and self._lastH == rh then
        self._lastGold = isGold
        for _, t in pairs(self.corners) do t:SetTexture(ca) end
        for i = 1, #self.pools.top do self.pools.top[i]:SetTexture(rha) end
        for i = 1, #self.pools.bottom do self.pools.bottom[i]:SetTexture(rha) end
        for i = 1, #self.pools.left do self.pools.left[i]:SetTexture(rva) end
        for i = 1, #self.pools.right do self.pools.right[i]:SetTexture(rva) end
        return
      end
      self._lastW, self._lastH, self._lastGold = rw, rh, isGold
      local art = self._compact and COMPACT_SKIN_ART or Theme.SKIN_ART
      local cs, off = art.corner[1], art.corner[3]
      PlaceCorner(self.corners, "tl", host, panel, ca, cs, "TOPLEFT", off, -off, 1, 0, 0, 1)
      PlaceCorner(self.corners, "tr", host, panel, ca, cs, "TOPRIGHT", -off, -off, 0, 1, 0, 1)
      PlaceCorner(self.corners, "bl", host, panel, ca, cs, "BOTTOMLEFT", off, off, 1, 0, 1, 0)
      PlaceCorner(self.corners, "br", host, panel, ca, cs, "BOTTOMRIGHT", -off, off, 0, 1, 1, 0)
      local inset, rhT, rvT = art.railInset, art.railH[3], art.railV[3]
      local tHW, tVH = rhT * art.railH[4], rvT * art.railV[4]
      local sX, sY = max(0, w - 2 * inset), max(0, h - 2 * inset)
      LayoutRailPool(host, panel, self.pools.top, sX, tHW, rhT, rha, true, false, "TOPLEFT", inset, 0, 1, 0)
      LayoutRailPool(host, panel, self.pools.bottom, sX, tHW, rhT, rha, true, true, "BOTTOMLEFT", inset, 0, 1, 0)
      LayoutRailPool(host, panel, self.pools.left, sY, tVH, rvT, rva, false, false, "TOPLEFT", 0, -inset, 0, -1)
      LayoutRailPool(host, panel, self.pools.right, sY, tVH, rvT, rva, false, true, "TOPRIGHT", 0, -inset, 0, -1)
    end
    chrome:Layout()
    if panel.HookScript then panel:HookScript("OnSizeChanged", function() chrome:Layout() end) end
  end
  panel._osChrome = chrome
  return chrome
end

function Theme.SetWindowChromeAccent(panel, accent)
  local chrome = panel and panel._osChrome
  if not chrome then return end
  local nextAccent = (accent == "gold") and "gold" or "purple"
  if chrome._accent == nextAccent and chrome._lastW ~= nil then return end
  chrome._accent = nextAccent
  if chrome.Layout then chrome:Layout() end
end

function Theme.ApplyHeader(frame)
  if not frame then return nil end
  local bg = MakeTex(frame, "BACKGROUND", -4)
  if bg then
    bg:SetTexture(ASSETS.header_bg)
    bg:SetPoint("TOPLEFT", frame, "TOPLEFT", 18, -18)
    bg:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -18, -18)
    bg:SetHeight(42)
  end
  local line = MakeTex(frame, "BORDER", 1)
  if line then
    SetSolid(line, P.stoneBorder)
    line:SetPoint("TOPLEFT", frame, "TOPLEFT", 18, -60)
    line:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -18, -60)
    line:SetHeight(1)
  end
  local logo = MakeTex(frame, "ARTWORK", 1)
  if logo then logo:SetTexture(ASSETS.logo64); logo:SetSize(28, 28); logo:SetPoint("TOPLEFT", frame, "TOPLEFT", 44, -25) end
  local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  if logo then title:SetPoint("LEFT", logo, "RIGHT", 10, 0) else title:SetPoint("TOPLEFT", frame, "TOPLEFT", 44, -30) end
  title:SetText("|cfff8fafcOpenSummons|r  |cff94a3b8v" .. OS.VERSION .. "|r")
  local hdr = { title = title }
  frame._osHeader = hdr
  return hdr
end

function Theme.AttachGlowHover(btn, opts)
  if not btn or btn._osGlowReady then return btn end
  opts = type(opts) == "table" and opts or {}
  local isGold = (opts.accent == "gold")
  local glowAccent, glowCol = isGold and "gold" or "purple", isGold and GLOW_GOLD or GLOW_PURPLE
  local glow = MakeTex(btn, "BACKGROUND", -1)
  if glow then
    glow:SetTexture(STAR)
    if glow.SetBlendMode then glow:SetBlendMode("ADD") end
    if glow.SetVertexColor then glow:SetVertexColor(glowCol[1], glowCol[2], glowCol[3], 0.08) end
    glow:SetPoint("CENTER", btn, "CENTER", 0, 0)
    btn._osHoverGlow = glow
  end
  local animDriver = btn
  if (opts.secure or (type(btn.IsProtected) == "function" and btn:IsProtected())) and type(CreateFrame) == "function" then
    animDriver = CreateFrame("Frame", nil, btn)
    btn._osAnimDriver = animDriver
  end
  local function SetAnimUpdate(fn)
    if animDriver.SetScript then animDriver:SetScript("OnUpdate", fn) end
  end
  local s, v, target, hovered, pressed, attn, attnT, attnAcc = 0, 0, 0, false, false, false, 0, 0
  local lastVal, lastGw, lastGh, sheenShown = nil, nil, nil, nil
  local sheen = MakeTex(btn, "OVERLAY", 2)
  if sheen then
    sheen:SetTexture(STAR)
    if sheen.SetBlendMode then sheen:SetBlendMode("ADD") end
    if sheen.SetVertexColor then sheen:SetVertexColor(1, 1, 1, 0.28) end
    sheen:SetSize(72, 72); sheen:Hide()
  end
  local function ApplyGlowColor(val, breath)
    if glow and glow.SetVertexColor then
      local hi = max(0, min(1.15, val))
      local baseA = attn and (0.22 + (breath or 0) * 0.46) or 0.08
      glow:SetVertexColor(glowCol[1], glowCol[2], glowCol[3], btn._osDimmed and 0.04 or min(0.85, baseA + hi * 0.56))
    end
  end
  local function ApplyFrame(val, breath, sheenU)
    local bVal, valChanged, tex = breath or 0, (val ~= lastVal), btn._osSummonTex
    if tex and valChanged then
      local pad = val * 3.6
      FillRect(tex, btn, -pad, pad, pad, -pad)
      if tex.SetVertexColor and not btn._osDimmed then
        local c = (val < 0) and (1 + val * 0.175) or 1
        tex:SetVertexColor(c, c, c, 1)
      end
    end
    local bw = (btn.GetWidth and btn:GetWidth()) or 300
    if bw <= 0 then bw = 300 end
    if glow then
      local gpad = 6 + max(0, min(1.15, val)) * 10 + bVal * 10
      local bh = (btn.GetHeight and btn:GetHeight()) or 56
      if bh <= 0 then bh = 56 end
      local gw, gh = bw + gpad * 2, bh + gpad * 2
      if gw ~= lastGw or gh ~= lastGh then lastGw, lastGh = gw, gh; glow:SetSize(gw, gh) end
      ApplyGlowColor(val, bVal)
    end
    if sheen then
      if attn and not btn._osDimmed and sheenU then
        sheen:SetPoint("CENTER", btn, "LEFT", sheenU * bw, 0)
        if not sheenShown then sheen:Show(); sheenShown = true end
      elseif sheenShown ~= false then
        sheen:Hide(); sheenShown = false
      end
    end
    if valChanged then
      if btn.text then btn.text:ClearAllPoints(); btn.text:SetPoint("CENTER", btn, "CENTER", 0, 6 + val * 1.4) end
      if btn.sub then btn.sub:ClearAllPoints(); btn.sub:SetPoint("CENTER", btn, "CENTER", 0, -10 + val * 0.7) end
    end
    lastVal = val
  end
  local function StepSpring(_, elapsed)
    local dt = (type(elapsed) == "number" and elapsed > 0 and elapsed < 0.25) and elapsed or 0.016
    local runAttn = attn and not btn._osDimmed and not hovered and not pressed
    if abs(target - s) < 0.002 and abs(v) < 0.01 then
      s, v = target, 0
      if not runAttn then SetAnimUpdate(nil); btn._osHoverLevel = s; ApplyFrame(s, 0, nil); return end
      attnAcc = attnAcc + dt
      if attnAcc < 0.033 then return end
      attnT = attnT + attnAcc; attnAcc = 0
      local cyc = attnT % 2.4
      btn._osHoverLevel = s
      ApplyFrame(s, 0.5 + 0.5 * sin(attnT * 3.49), (cyc <= 1.2) and (cyc / 1.2) or nil)
      return
    end
    local rem, k, c = dt, 1444, 54.7
    if target <= 0 then k, c = 1936, 82.7 end
    while rem > 0 do
      local h = rem > 0.016 and 0.016 or rem
      rem = rem - h; v = v + ((target - s) * k - v * c) * h; s = s + v * h
    end
    local breath, sheenU = 0, nil
    if runAttn then
      attnT = attnT + dt; breath = 0.5 + 0.5 * sin(attnT * 3.49)
      local cyc = attnT % 2.4
      if cyc <= 1.2 then sheenU = cyc / 1.2 end
    end
    if abs(target - s) < 0.002 and abs(v) < 0.01 then s, v = target, 0; if not runAttn then SetAnimUpdate(nil) end end
    btn._osHoverLevel = s
    ApplyFrame(s, breath, sheenU)
  end
  local function SetTarget(t) target = t; SetAnimUpdate(StepSpring) end
  btn._osSetGlowAccent = function(accent)
    local nextAcc = (accent == "gold") and "gold" or "purple"
    if glowAccent == nextAcc then return end
    glowAccent, glowCol = nextAcc, (nextAcc == "gold") and GLOW_GOLD or GLOW_PURPLE
    ApplyGlowColor(s, 0)
  end
  btn._osSetAttention = function(active, accent)
    local on = active and true or false
    local nextAcc = accent ~= nil and ((accent == "gold" or accent == "green") and accent or "purple") or glowAccent
    if attn == on and glowAccent == nextAcc then return end
    if accent ~= nil then
      glowAccent = nextAcc
      glowCol = (nextAcc == "gold") and GLOW_GOLD or ((nextAcc == "green") and GLOW_GREEN or GLOW_PURPLE)
    end
    local wasOn = attn
    attn, btn._osAttention = on, on
    ApplyGlowColor(s, 0)
    if on and not hovered and not pressed and not btn._osDimmed then
      if not wasOn then attnT = 0; v = v + 14 end
      attnAcc = 0.033; SetAnimUpdate(StepSpring)
    elseif not on then
      if sheen and sheenShown ~= false then sheen:Hide(); sheenShown = false end
      if abs(target - s) < 0.002 and abs(v) < 0.01 then SetAnimUpdate(nil); ApplyFrame(s, 0, nil) end
    end
  end
  btn._osSyncDim = function()
    lastVal, lastGw, lastGh = nil, nil, nil
    if btn._osDimmed then
      hovered, pressed, target = false, false, 0
      if sheen and sheenShown ~= false then sheen:Hide(); sheenShown = false end
      ApplyGlowColor(s, 0)
      if abs(s) >= 0.002 or abs(v) >= 0.01 then SetAnimUpdate(StepSpring)
      else s, v = 0, 0; SetAnimUpdate(nil); ApplyFrame(0, 0, nil) end
    else
      ApplyGlowColor(s, 0)
      if attn and not hovered and not pressed then attnAcc = 0.033; SetAnimUpdate(StepSpring) end
    end
  end
  ApplyFrame(0, 0, nil)
  btn._osHoverLevel, btn._osAttention = 0, false
  btn._osAnimStyle, btn._osAttentionStyle, btn._osGlowReady = "apple_spring", "apple_breathe_sheen", true
  if btn.HookScript then
    btn:HookScript("OnEnter", function() if btn._osDimmed then return end; hovered = true; if not pressed then SetTarget(1) end end)
    btn:HookScript("OnLeave", function() if not hovered and not pressed and target == 0 then return end; hovered, pressed = false, false; SetTarget(0) end)
    btn:HookScript("OnMouseDown", function() if btn._osDimmed then return end; pressed = true; SetTarget(-0.80) end)
    btn:HookScript("OnMouseUp", function() if not pressed and not hovered and target == 0 then return end; pressed = false; SetTarget((hovered and not btn._osDimmed) and 1 or 0) end)
    btn:HookScript("OnShow", function() if attn and not btn._osDimmed and not hovered and not pressed then attnAcc = 0.033; SetAnimUpdate(StepSpring) end end)
    btn:HookScript("OnHide", function()
      hovered, pressed, s, v, target, attnT, attnAcc = false, false, 0, 0, 0, 0, 0
      lastVal, lastGw, lastGh, sheenShown, btn._osHoverLevel = nil, nil, nil, nil, 0
      if sheen then sheen:Hide(); sheenShown = false end
      SetAnimUpdate(nil); ApplyFrame(0, 0, nil)
    end)
  end
  return btn
end

function Theme.SetButtonAttention(btn, active, accent)
  if btn and btn._osSetAttention then btn._osSetAttention(active, accent) end
end

function Theme.AttachButtonPress(btn)
  if not btn or btn._osPressReady or btn._osIsTab or btn._osSummonTex or not btn.HookScript then return end
  btn._osPressReady = true
  local shade = MakeTex(btn, "OVERLAY", 2)
  if shade then
    SetSolid(shade, { 0, 0, 0, 0.45 })
    shade:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -1); shade:SetPoint("TOPRIGHT", btn, "TOPRIGHT", -1, -1)
    shade:SetHeight(2); shade:Hide()
    btn._osPressShade = shade
  end
  local pressed = false
  local function Restore()
    if not pressed then return end
    pressed = false
    if btn.text then btn.text:ClearAllPoints(); btn.text:SetPoint("CENTER", btn, "CENTER", 0, 0) end
    if btn._osPressShade then btn._osPressShade:Hide() end
    if btn._osTopSpec and not btn._osIsTab then btn._osTopSpec:Show() end
    local bg = btn._osBg
    if bg and btn.SetBackdropColor then SetBgColor(btn, bg[1], bg[2], bg[3], bg[4] or 0.96) end
  end
  btn:HookScript("OnMouseDown", function()
    if btn._osIsTab then return end
    pressed = true
    if btn.text then btn.text:ClearAllPoints(); btn.text:SetPoint("CENTER", btn, "CENTER", 0, -1) end
    if btn._osPressShade then btn._osPressShade:Show() end
    if btn._osTopSpec then btn._osTopSpec:Hide() end
    local bg = btn._osBg
    if bg and btn.SetBackdropColor then SetBgColor(btn, bg[1] * 0.76, bg[2] * 0.76, bg[3] * 0.76, bg[4] or 0.98) end
  end)
  btn:HookScript("OnMouseUp", Restore)
  btn:HookScript("OnLeave", Restore)
  btn:HookScript("OnHide", Restore)
end

function Theme.CreateScrollbar(parent, width, height, onChange)
  local w, h = width or 8, max(30, height or 200)
  local sb = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  sb:SetSize(w, h)
  if sb.EnableMouse then sb:EnableMouse(true) end
  if sb.EnableMouseWheel then sb:EnableMouseWheel(true) end
  PaintBackdrop(sb, P.inputBg, P.stoneBorder)
  sb.offset, sb.visible, sb.total, sb.maxOffset, sb._trackH = 0, 1, 1, 0, h
  local thumb = CreateFrame("Button", nil, sb, "BackdropTemplate")
  thumb:SetSize(max(4, w - 2), 24); thumb:SetPoint("TOP", sb, "TOP", 0, 0)
  PaintBackdrop(thumb, P.voidPurpleLight, P.runeLavender)
  local function CursorY(f)
    if type(GetCursorPosition) ~= "function" then return nil end
    local _, cy = GetCursorPosition()
    local sc = (f and type(f.GetEffectiveScale) == "function") and f:GetEffectiveScale() or 1
    return (type(cy) == "number" and sc and sc > 0) and (cy / sc) or nil
  end
  local function ApplyThumb()
    local th = max(24, floor(sb._trackH * (sb.visible / max(1, sb.total))))
    local ty = (sb.maxOffset > 0) and floor(max(1, sb._trackH - th) * (sb.offset / sb.maxOffset)) or 0
    if sb._lastTh ~= th then sb._lastTh = th; thumb:SetHeight(th) end
    if sb._lastTy ~= ty then sb._lastTy = ty; thumb:ClearAllPoints(); thumb:SetPoint("TOP", sb, "TOP", 0, -ty) end
  end
  local function SetOffset(nextOff)
    local clamped = max(0, min(sb.maxOffset, floor(nextOff + 0.5)))
    if clamped == sb.offset then return end
    sb.offset = clamped; ApplyThumb()
    if onChange then onChange(clamped) end
  end
  local origSetH = sb.SetHeight
  function sb:SetHeight(nh)
    local ch = max(24, nh or 200)
    if self._trackH == ch then return end
    self._trackH = ch
    if origSetH then origSetH(self, ch) end
    if self.maxOffset > 0 then ApplyThumb() end
  end
  function sb:Update(offset, visible, total)
    self.visible, self.total = max(1, visible or 1), max(0, total or 0)
    self.maxOffset = max(0, self.total - self.visible)
    self.offset = max(0, min(self.maxOffset, offset or 0))
    if self.maxOffset <= 0 then self:Hide(); return false end
    ApplyThumb(); self:Show(); return true
  end
  local dragGrab, lastDragY = nil, nil
  local function StopDrag()
    if not dragGrab and lastDragY == nil then return end
    dragGrab, lastDragY = nil, nil
    thumb:SetScript("OnUpdate", nil)
    PaintBackdrop(thumb, P.voidPurpleLight, P.runeLavender)
  end
  local function StepDrag()
    if type(IsMouseButtonDown) == "function" and not IsMouseButtonDown("LeftButton") then StopDrag(); return end
    local y = CursorY(sb)
    if not y or y == lastDragY or sb.maxOffset <= 0 then return end
    lastDragY = y
    local stop = (type(sb.GetTop) == "function") and sb:GetTop() or nil
    if not stop then return end
    SetOffset(max(0, min(1, ((stop - y) - dragGrab) / max(1, sb._trackH - (thumb:GetHeight() or 24)))) * sb.maxOffset)
  end
  thumb:SetScript("OnEnter", function() PaintBackdrop(thumb, P.runeLavender, P.runeLavender) end)
  thumb:SetScript("OnLeave", function() if not dragGrab then PaintBackdrop(thumb, P.voidPurpleLight, P.runeLavender) end end)
  thumb:SetScript("OnMouseDown", function()
    local cy, ttop = CursorY(sb), (type(thumb.GetTop) == "function") and thumb:GetTop() or nil
    dragGrab, lastDragY = (cy and ttop) and (ttop - cy) or 0, nil
    thumb:SetScript("OnUpdate", StepDrag)
  end)
  thumb:SetScript("OnMouseUp", StopDrag)
  thumb:SetScript("OnHide", StopDrag)
  sb:SetScript("OnHide", StopDrag)
  sb:SetScript("OnMouseDown", function()
    local y, stop = CursorY(sb), (type(sb.GetTop) == "function") and sb:GetTop() or nil
    if not y or not stop or sb.maxOffset <= 0 then return end
    SetOffset(max(0, min(1, (stop - y) / max(1, sb._trackH))) * sb.maxOffset)
  end)
  sb:SetScript("OnMouseWheel", function(_, d) SetOffset(sb.offset - (d or 0)) end)
  sb:Hide()
  return sb
end

function Theme.ApplySummonButton(btn, opts)
  if not btn then return nil end
  btn._osVariant, btn._osBg, btn._osBorder, btn._osAccent, btn._osSummonAsset = "cta", nil, nil, "purple", ASSETS.summon_btn
  local tex = MakeTex(btn, "BACKGROUND", 0)
  if tex then tex:SetTexture(ASSETS.summon_btn); FillRect(tex, btn, 0, 0, 0, 0); btn._osSummonTex = tex end
  if btn.text then
    btn.text:ClearAllPoints(); btn.text:SetPoint("CENTER", btn, "CENTER", 0, 6)
    if btn.text.SetFontObject then btn.text:SetFontObject("GameFontNormalLarge") end
    if btn.text.SetTextColor then btn.text:SetTextColor(1, 1, 1, 1) end
  end
  if not btn.sub and btn.CreateFontString then
    local sub = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    sub:SetPoint("CENTER", btn, "CENTER", 0, -10)
    if sub.SetTextColor then sub:SetTextColor(0.886, 0.831, 0.980, 0.95) end
    sub:SetText(""); btn.sub = sub
  end
  Theme.AttachGlowHover(btn, opts)
  return tex
end

function Theme.ApplyChoiceCard(btn, assetPath, accent)
  if not btn then return nil end
  btn._osVariant, btn._osBg, btn._osBorder, btn._osCardAsset = "cta", nil, nil, assetPath
  local tex = MakeTex(btn, "BACKGROUND", 0)
  if tex then tex:SetTexture(assetPath); FillRect(tex, btn, 0, 0, 0, 0); btn._osSummonTex = tex end
  Theme.AttachGlowHover(btn, { accent = accent })
  return tex
end

function Theme.SetSummonButtonAccent(btn, accent)
  if not btn then return end
  local isGold = (accent == "gold")
  local na, asset = isGold and "gold" or "purple", isGold and ASSETS.summon_btn_gold or ASSETS.summon_btn
  if btn._osAccent == na and btn._osSummonAsset == asset then return end
  btn._osAccent, btn._osSummonAsset = na, asset
  if btn._osSummonTex and btn._osSummonTex.SetTexture then btn._osSummonTex:SetTexture(asset) end
  if btn._osSetGlowAccent then btn._osSetGlowAccent(na) end
  if not btn._osDimmed and btn.sub and btn.sub.SetTextColor then
    if isGold then btn.sub:SetTextColor(0.996, 0.941, 0.541, 0.96) else btn.sub:SetTextColor(0.886, 0.831, 0.980, 0.95) end
  end
end

function Theme.SetSummonButtonDim(btn, dimmed)
  if not btn then return end
  local d = dimmed and true or false
  if btn._osDimmed == d and btn._osDimAccent == btn._osAccent then return end
  btn._osDimmed, btn._osDimAccent = d, btn._osAccent
  if btn._osSummonTex and btn._osSummonTex.SetVertexColor then
    if d then btn._osSummonTex:SetVertexColor(0.52, 0.46, 0.62, 1) else btn._osSummonTex:SetVertexColor(1, 1, 1, 1) end
  end
  if btn.text and btn.text.SetTextColor then
    if d then btn.text:SetTextColor(0.68, 0.68, 0.74, 1) else btn.text:SetTextColor(1, 1, 1, 1) end
  end
  if btn.sub and btn.sub.SetTextColor then
    if d then btn.sub:SetTextColor(0.55, 0.55, 0.62, 0.85)
    elseif btn._osAccent == "gold" then btn.sub:SetTextColor(0.996, 0.941, 0.541, 0.96)
    else btn.sub:SetTextColor(0.886, 0.831, 0.980, 0.95) end
  end
  if btn._osSyncDim then btn._osSyncDim() end
end

function Theme.ApplyMinimapLogo(btn)
  if not btn then return nil end
  local tex = MakeTex(btn, "ARTWORK", 1)
  if tex then tex:SetTexture(ASSETS.logo64); FillRect(tex, btn, 0, 0, 0, 0); btn._osLogoTex = tex end
  return tex
end

function Theme.ApplyCard(frame, selected)
  PaintBackdrop(frame, selected and P.cardSelected or P.cardBg, selected and P.voidPurpleLight or P.stoneBorder)
end

function Theme.ApplyButtonStyle(btn, variant)
  if not btn then return end
  local v = variant or "default"
  if btn._osIsTab == false and btn._osVariant == v and btn._osBackdropSpec == FLAT_SPEC then return end
  local st = BTN_STYLES[v]
  local bg, bd = st and st[1] or P.btnBg, st and st[2] or P.btnBorder
  btn._osIsTab, btn._osVariant, btn._osBg, btn._osBorder = false, v, bg, bd
  PaintBackdrop(btn, bg, bd)
  if not btn._osTopSpec then
    local sp = MakeTex(btn, "OVERLAY", 1)
    if sp then
      SetSolid(sp, { 1, 1, 1, 0.06 })
      sp:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -1); sp:SetPoint("TOPRIGHT", btn, "TOPRIGHT", -1, -1)
      sp:SetHeight(1); btn._osTopSpec = sp
    end
  end
  Theme.AttachButtonPress(btn)
end

function Theme.ApplyTab(btn, active)
  if not btn then return end
  local isAct = active and true or false
  if btn._osIsTab == true and btn._osTabActive == isAct then return end
  if (not btn._osIsTab or btn._osBackdropSpec ~= nil) and btn.SetBackdrop then btn:SetBackdrop(nil); ClearBackdropCache(btn) end
  btn._osIsTab, btn._osTabActive, btn._osBg, btn._osBorder = true, isAct, nil, nil
  if btn._osTopSpec then btn._osTopSpec:Hide() end
  if btn._osPressShade then btn._osPressShade:Hide() end
  if not btn._osTabGlow then
    local gl = MakeTex(btn, "BACKGROUND", 0)
    if gl then SetSolid(gl, { 0.659, 0.333, 0.969, 0.10 }); FillRect(gl, btn, 0, 0, 0, 0); btn._osTabGlow = gl end
  end
  if not btn._osTabBar then
    local bar = MakeTex(btn, "OVERLAY", 2)
    if bar then
      SetSolid(bar, P.voidPurpleLight)
      bar:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 4, 0); bar:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -4, 0)
      bar:SetHeight(2); btn._osTabBar = bar
    end
  end
  if btn._osTabGlow then if isAct then btn._osTabGlow:Show() else btn._osTabGlow:Hide() end end
  if btn._osTabBar then if isAct then btn._osTabBar:Show() else btn._osTabBar:Hide() end end
  local tc = isAct and P.tabActiveText or P.tabIdleText
  if btn.text and btn.text.SetTextColor then btn.text:SetTextColor(tc[1], tc[2], tc[3], tc[4]) end
end
