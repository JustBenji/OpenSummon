-- OpenSummon: UI/Theme.lua
-- Lightweight MerchantMaster-style Warlock Portal Stone skinning engine.
-- Mounts 7 RLE TGA textures from Media\ with flat obsidian/amethyst fallback
-- when CreateTexture is absent (headless tests). Zero external dependencies.

local _, OS = ...
local Theme = { hooks = {} }
OS.UITheme = Theme

local MEDIA = "Interface\\AddOns\\OpenSummon\\Media\\"

Theme.ASSETS = {
  corner = MEDIA .. "corner.tga",
  rail_h = MEDIA .. "rail_h.tga",
  rail_v = MEDIA .. "rail_v.tga",
  surface = MEDIA .. "surface.tga",
  header_bg = MEDIA .. "header_bg.tga",
  summon_btn = MEDIA .. "summon_btn.tga",
  logo64 = MEDIA .. "logo64.tga",
}

Theme.SKIN_ART = {
  corner = { 36, 36, -4 },    -- w, h, outward offset
  railH = { 256, 32, 12, 8 }, -- srcW, srcH, thickness, aspect
  railV = { 32, 256, 12, 8 },
  railInset = 28,
}

Theme.PALETTE = {
  obsidian = { 0.071, 0.078, 0.110, 0.96 },       -- #12141c
  cardBg = { 0.086, 0.098, 0.141, 0.94 },         -- #161924
  cardSelected = { 0.165, 0.120, 0.255, 0.96 },
  inputBg = { 0.055, 0.063, 0.090, 0.98 },
  voidPurple = { 0.486, 0.227, 0.929, 1.0 },      -- #7c3aed
  voidPurpleLight = { 0.659, 0.333, 0.969, 1.0 }, -- #a855f7
  runeLavender = { 0.753, 0.518, 0.988, 1.0 },    -- #c084fc
  stoneBorder = { 0.255, 0.230, 0.335, 0.95 },
  stoneOuter = { 0.045, 0.048, 0.070, 0.98 },
  stoneInner = { 0.486, 0.227, 0.929, 0.55 },
  btnBg = { 0.118, 0.130, 0.188, 0.95 },
  btnHover = { 0.185, 0.148, 0.285, 0.98 },
  tabActiveBg = { 0.210, 0.135, 0.365, 0.98 },
  ctaBg = { 0.180, 0.105, 0.315, 0.98 },
  dangerBg = { 0.240, 0.100, 0.145, 0.95 },
  dangerBorder = { 0.780, 0.280, 0.380, 0.95 },
  bannerBg = { 0.105, 0.095, 0.185, 0.96 },
}

local BACKDROP_SPEC = {
  bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
  edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
  edgeSize = 10,
  insets = { left = 2, right = 2, top = 2, bottom = 2 },
}

function Theme.GetAsset(key)
  return Theme.ASSETS[key]
end

local function PaintBackdrop(f, bg, bd)
  if not f or not f.SetBackdrop then return end
  f:SetBackdrop(BACKDROP_SPEC)
  local c, b = bg or Theme.PALETTE.cardBg, bd or Theme.PALETTE.stoneBorder
  f:SetBackdropColor(c[1], c[2], c[3], c[4] or 0.95)
  f:SetBackdropBorderColor(b[1], b[2], b[3], b[4] or 0.95)
end
Theme.PaintBackdrop = PaintBackdrop

local function MakeTex(parent, layer, sub)
  if not parent or type(parent.CreateTexture) ~= "function" then return nil end
  return parent:CreateTexture(nil, layer or "ARTWORK", nil, sub or 0)
end

local function SetSolid(tex, c)
  if not tex or not c then return end
  if type(tex.SetColorTexture) == "function" then
    tex:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
  elseif type(tex.SetTexture) == "function" then
    tex:SetTexture("Interface\\Buttons\\WHITE8X8")
    if type(tex.SetVertexColor) == "function" then tex:SetVertexColor(c[1], c[2], c[3], c[4] or 1) end
  end
end

local function PlaceCorner(pool, key, host, panel, artPath, sz, pt, ox, oy, u0, u1, v0, v1)
  local t = pool[key]
  if not t then
    t = MakeTex(host, "OVERLAY", 3)
    if not t then return end
    pool[key] = t
  end
  t:SetTexture(artPath)
  t:SetSize(sz, sz)
  t:ClearAllPoints()
  t:SetPoint(pt, panel, pt, ox, oy)
  if t.SetTexCoord then t:SetTexCoord(u0, u1, v0, v1) end
  t:Show()
end

local function LayoutRailPool(host, panel, pool, span, tileLen, thick, artPath, isHoriz, flip, anchor, sx, sy, dx, dy)
  local count = 0
  if span > 1 and tileLen > 1 then
    local used = 0
    while used < span - 0.5 do
      count = count + 1
      local seg = math.min(tileLen, span - used)
      local frac = seg / tileLen
      local t = pool[count]
      if not t then
        t = MakeTex(host, "OVERLAY", 1)
        if not t then return end
        pool[count] = t
      end
      t:SetTexture(artPath)
      t:ClearAllPoints()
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

local EDGE_DEFS = {
  { "top", "TOPLEFT", "TOPRIGHT", 2, -2, -2, -2, true },
  { "bottom", "BOTTOMLEFT", "BOTTOMRIGHT", 2, 2, -2, 2, true },
  { "left", "TOPLEFT", "BOTTOMLEFT", 2, -2, 2, 2, false },
  { "right", "TOPRIGHT", "BOTTOMRIGHT", -2, -2, -2, 2, false },
}

-- 3-piece Warlock Portal Stone chrome: surface + 2px/1px rim + mirrored corners + tiled rails.
function Theme.ApplyWindowChrome(panel, opts)
  if not panel then return nil end
  local pal = Theme.PALETTE
  PaintBackdrop(panel, (opts and opts.bg) or pal.obsidian, (opts and opts.border) or pal.stoneBorder)
  if panel._osChrome then
    if panel._osChrome.Layout then panel._osChrome:Layout() end
    return panel._osChrome
  end

  local chrome = {
    assets = { surface = Theme.ASSETS.surface, corner = Theme.ASSETS.corner, rail_h = Theme.ASSETS.rail_h, rail_v = Theme.ASSETS.rail_v },
    corners = {},
    pools = { top = {}, bottom = {}, left = {}, right = {} },
    outer = {},
    inner = {},
    _lastSig = nil,
  }

  local surf = MakeTex(panel, "BACKGROUND", -7)
  if surf then
    surf:SetTexture(Theme.ASSETS.surface, "REPEAT", "REPEAT")
    if surf.SetHorizTile then surf:SetHorizTile(true) end
    if surf.SetVertTile then surf:SetVertTile(true) end
    surf:SetPoint("TOPLEFT", panel, "TOPLEFT", 2, -2)
    surf:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -2, 2)
    if surf.SetAlpha then surf:SetAlpha(0.55) end
    chrome.surface = surf
  end

  if type(CreateFrame) == "function" and type(panel.CreateTexture) == "function" then
    local host = CreateFrame("Frame", nil, panel)
    host:SetAllPoints(panel)
    if host.EnableMouse then host:EnableMouse(false) end
    if panel.GetFrameLevel and host.SetFrameLevel then host:SetFrameLevel((panel:GetFrameLevel() or 1) + 6) end
    chrome.host = host

    for i = 1, #EDGE_DEFS do
      local k = EDGE_DEFS[i][1]
      chrome.outer[k] = MakeTex(host, "OVERLAY", 0)
      chrome.inner[k] = MakeTex(host, "OVERLAY", 0)
      SetSolid(chrome.outer[k], pal.stoneOuter)
      SetSolid(chrome.inner[k], pal.stoneInner)
    end

    function chrome:Layout()
      local w = (panel.GetWidth and panel:GetWidth()) or panel._w or 480
      local h = (panel.GetHeight and panel:GetHeight()) or panel._h or 520
      if w <= 0 or h <= 0 then return end
      local sig = math.floor(w + 0.5) .. "x" .. math.floor(h + 0.5)
      if self._lastSig == sig then return end
      self._lastSig = sig

      for i = 1, #EDGE_DEFS do
        local d = EDGE_DEFS[i]
        local eo, ei = self.outer[d[1]], self.inner[d[1]]
        if eo and ei then
          eo:ClearAllPoints(); eo:SetPoint(d[2], panel, d[2], 0, 0); eo:SetPoint(d[3], panel, d[3], 0, 0)
          ei:ClearAllPoints(); ei:SetPoint(d[2], panel, d[2], d[4], d[5]); ei:SetPoint(d[3], panel, d[3], d[6], d[7])
          if d[8] then eo:SetHeight(2); ei:SetHeight(1) else eo:SetWidth(2); ei:SetWidth(1) end
        end
      end

      local art = Theme.SKIN_ART
      local cs, off = art.corner[1], art.corner[3]
      local ca = Theme.ASSETS.corner
      PlaceCorner(self.corners, "tl", host, panel, ca, cs, "TOPLEFT", off, -off, 0, 1, 0, 1)
      PlaceCorner(self.corners, "tr", host, panel, ca, cs, "TOPRIGHT", -off, -off, 1, 0, 0, 1)
      PlaceCorner(self.corners, "bl", host, panel, ca, cs, "BOTTOMLEFT", off, off, 0, 1, 1, 0)
      PlaceCorner(self.corners, "br", host, panel, ca, cs, "BOTTOMRIGHT", -off, off, 1, 0, 1, 0)

      local inset = art.railInset
      local rhThick, rvThick = art.railH[3], art.railV[3]
      local tileHW, tileVH = rhThick * art.railH[4], rvThick * art.railV[4]
      local spanX, spanY = math.max(0, w - 2 * inset), math.max(0, h - 2 * inset)
      LayoutRailPool(host, panel, self.pools.top, spanX, tileHW, rhThick, Theme.ASSETS.rail_h, true, false, "TOPLEFT", inset, 0, 1, 0)
      LayoutRailPool(host, panel, self.pools.bottom, spanX, tileHW, rhThick, Theme.ASSETS.rail_h, true, true, "BOTTOMLEFT", inset, 0, 1, 0)
      LayoutRailPool(host, panel, self.pools.left, spanY, tileVH, rvThick, Theme.ASSETS.rail_v, false, false, "TOPLEFT", 0, -inset, 0, -1)
      LayoutRailPool(host, panel, self.pools.right, spanY, tileVH, rvThick, Theme.ASSETS.rail_v, false, true, "TOPRIGHT", 0, -inset, 0, -1)
    end

    chrome:Layout()
    if panel.HookScript then
      panel:HookScript("OnSizeChanged", function() chrome:Layout() end)
    end
  end

  panel._osChrome = chrome
  if type(Theme.hooks.ApplyWindowChrome) == "function" then pcall(Theme.hooks.ApplyWindowChrome, panel, Theme, opts) end
  return chrome
end

-- Header bar: header_bg.tga + logo64.tga (24x24) + title.
function Theme.ApplyHeader(frame)
  if not frame then return nil end
  local hdr = { assets = { header_bg = Theme.ASSETS.header_bg, logo64 = Theme.ASSETS.logo64 } }
  local bg = MakeTex(frame, "BACKGROUND", -4)
  if bg then
    bg:SetTexture(Theme.ASSETS.header_bg)
    bg:SetPoint("TOPLEFT", frame, "TOPLEFT", 4, -4)
    bg:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -4, -4)
    bg:SetHeight(34)
    hdr.bg = bg
  end
  local logo = MakeTex(frame, "ARTWORK", 1)
  if logo then
    logo:SetTexture(Theme.ASSETS.logo64)
    logo:SetSize(24, 24)
    logo:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -8)
    hdr.logo = logo
  end
  local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  if logo then
    title:SetPoint("LEFT", logo, "RIGHT", 8, 0)
  else
    title:SetPoint("TOPLEFT", frame, "TOPLEFT", 14, -12)
  end
  title:SetText("|cffc084fcOpenSummons|r  |cff94a3b8v" .. OS.VERSION .. "|r")
  hdr.title = title
  frame._osHeader = hdr
  return hdr
end

-- Prominent Concept-B Summon Portal CTA button (visual-only, combat-safe).
function Theme.ApplySummonButton(btn)
  if not btn then return nil end
  PaintBackdrop(btn, Theme.PALETTE.ctaBg, Theme.PALETTE.voidPurpleLight)
  btn._osVariant = "cta"
  btn._osBg, btn._osBorder = Theme.PALETTE.ctaBg, Theme.PALETTE.voidPurpleLight
  btn._osSummonAsset = Theme.ASSETS.summon_btn

  local tex = MakeTex(btn, "BACKGROUND", 0)
  if tex then
    tex:SetTexture(Theme.ASSETS.summon_btn)
    tex:SetPoint("TOPLEFT", btn, "TOPLEFT", 2, -2)
    tex:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -2, 2)
    btn._osSummonTex = tex
  end
  if btn.text then
    if btn.text.SetFontObject then btn.text:SetFontObject("GameFontNormalLarge") end
    if btn.text.SetTextColor then btn.text:SetTextColor(1, 1, 1, 1) end
  end
  return tex
end

function Theme.SetSummonButtonDim(btn, dimmed)
  if not btn then return end
  if btn._osSummonTex and btn._osSummonTex.SetVertexColor then
    if dimmed then btn._osSummonTex:SetVertexColor(0.55, 0.50, 0.65, 1)
    else btn._osSummonTex:SetVertexColor(1, 1, 1, 1) end
  end
  if btn.text and btn.text.SetTextColor then
    if dimmed then btn.text:SetTextColor(0.68, 0.68, 0.74, 1)
    else btn.text:SetTextColor(1, 1, 1, 1) end
  end
end

-- Circular logo64.tga emblem + alert ring inside OpenSummonMinimapButton.
function Theme.ApplyMinimapLogo(btn)
  if not btn then return nil end
  btn._osLogoAsset = Theme.ASSETS.logo64
  local tex = MakeTex(btn, "ARTWORK", 1)
  if tex then
    tex:SetTexture(Theme.ASSETS.logo64)
    tex:SetPoint("TOPLEFT", btn, "TOPLEFT", 2, -2)
    tex:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -2, 2)
    btn._osLogoTex = tex
    if btn.label then btn.label:Hide() end
  end
  local ring = MakeTex(btn, "OVERLAY", 2)
  if ring then
    SetSolid(ring, Theme.PALETTE.runeLavender)
    ring:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, 0)
    ring:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 0, 0)
    ring:Hide()
    btn._osAlertRing = ring
  end
  if type(Theme.hooks.ApplyMinimapStyle) == "function" then pcall(Theme.hooks.ApplyMinimapStyle, btn, Theme) end
  return tex
end
Theme.ApplyMinimapStyle = Theme.ApplyMinimapLogo

function Theme.ApplyCard(frame, selected)
  local p = Theme.PALETTE
  PaintBackdrop(frame, selected and p.cardSelected or p.cardBg, selected and p.voidPurpleLight or p.stoneBorder)
end

function Theme.ApplyActionButton(btn, variant)
  if not btn then return end
  local p, v = Theme.PALETTE, variant or "default"
  local bg, bd = p.btnBg, p.stoneBorder
  if v == "primary" or v == "cta" then bg, bd = p.ctaBg, p.voidPurpleLight
  elseif v == "tabActive" then bg, bd = p.tabActiveBg, p.runeLavender
  elseif v == "danger" then bg, bd = p.dangerBg, p.dangerBorder
  elseif v == "subtle" then bg, bd = p.cardBg, p.stoneBorder end
  btn._osVariant, btn._osBg, btn._osBorder = v, bg, bd
  PaintBackdrop(btn, bg, bd)
  if type(Theme.hooks.ApplyButtonStyle) == "function" then pcall(Theme.hooks.ApplyButtonStyle, btn, v, Theme) end
end
Theme.ApplyButtonStyle = Theme.ApplyActionButton

function Theme.ApplyTab(btn, active)
  Theme.ApplyActionButton(btn, active and "tabActive" or "default")
end
