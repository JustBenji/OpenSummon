local _, OS = ...
local Theme = {}
OS.UITheme = Theme
local floor, max, min, cos, type = math.floor, math.max, math.min, math.cos, type
local WHITE = "Interface\\Buttons\\WHITE8X8"
local MEDIA, IF, B = "Interface\\AddOns\\OpenSummon\\Media\\", "Interface\\", "Interface\\Buttons\\"
local TL, TR, BL, BR, CT, LT, RT = "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT", "CENTER", "LEFT", "RIGHT"
local BG, AW, OV, BD, FN = "BACKGROUND", "ARTWORK", "OVERLAY", "BORDER", "function"
local function MkS(bg, ed, es, i, ts) return { bgFile = bg, edgeFile = ed, tile = ts ~= nil, tileSize = ts, edgeSize = es, insets = { left = i, right = i, top = i, bottom = i } } end
local function STC(o, c) if o and o.SetTextColor and c then o:SetTextColor(c[1], c[2], c[3], c[4] or 1) end end
local function SVC(o, c, m) if o and o.SetVertexColor and c then m = m or 1; o:SetVertexColor(c[1] * m, c[2] * m, c[3] * m, c[4] or 1) end end
local function Sh(o, on) if o then if on then o:Show() else o:Hide() end end end
local function UV(t, x0, x1, y0, y1) if t.SetTexCoord then t:SetTexCoord(x0, x1, y0, y1) end end
local function Pt(o, a, r, b, x, y) o:ClearAllPoints(); o:SetPoint(a, r, b, x or 0, y or 0) end
local function MakeTex(p, l, s) return (p and type(p.CreateTexture) == FN) and p:CreateTexture(nil, l or AW, nil, s or 0) or nil end
local function FillRect(t, p, x0, y0, x1, y1) t:ClearAllPoints(); t:SetPoint(TL, p, TL, x0 or 0, y0 or 0); t:SetPoint(BR, p, BR, x1 or 0, y1 or 0) end
local ASSETS = { logo64 = MEDIA .. "logo64.tga", pin_drop = MEDIA .. "pin_drop.tga" }
Theme.ASSETS = ASSETS
local DF, MM, PD, OF, IC = IF .. "DialogFrame\\", IF .. "Minimap\\", IF .. "PaperDollInfoFrame\\", IF .. "OptionsFrame\\", IF .. "Icons\\"
local WOW = {
 dlgBd = DF .. "UI-DialogBox-Border", dlgGoldBd = DF .. "UI-DialogBox-Gold-Border", tipBd = IF .. "Tooltips\\UI-Tooltip-Border",
 chatBg = IF .. "ChatFrame\\ChatFrameBackground", hdrBg = PD .. "UI-GearManager-Title-Background",
 rockBg = IF .. "FrameGeneral\\UI-Background-Rock", btnUp = B .. "UI-Panel-Button-Up", btnDn = B .. "UI-Panel-Button-Down",
 btnDis = B .. "UI-Panel-Button-Disabled", btnHl = B .. "UI-Panel-Button-Highlight",
 tabAct = OF .. "UI-OptionsFrame-ActiveTab", tabIn = OF .. "UI-OptionsFrame-InActiveTab", tabHl = PD .. "UI-Character-Tab-Highlight",
 sliderBg = B .. "UI-SliderBar-Background", questHl = IF .. "QuestFrame\\UI-QuestTitleHighlight", slotBd = B .. "UI-ActionButton-Border",
 statusBar = IF .. "TargetingFrame\\UI-StatusBar", goldRing = IF .. "Common\\GoldRing",
 mmBg = MM .. "UI-Minimap-Background", mmRing = MM .. "MiniMap-TrackingBorder", mmHl = MM .. "UI-Minimap-ZoomButton-Highlight",
 iconList = IC .. "INV_Misc_Note_01", iconMap = IC .. "INV_Misc_Map_01", iconQuick = IC .. "INV_Misc_Coin_16",
}
Theme.WOW = WOW
function Theme.GetSkin() return "classic" end
function Theme.IsClassic() return true end
function Theme.GetSkinLabel() return "Classic WoW" end
local P = {
 obsidian = { 0.063, 0.071, 0.102, 0.98 }, cardBg = { 0.082, 0.094, 0.141, 0.96 }, cardSubBg = { 0.106, 0.122, 0.184, 0.96 },
 cardSelected = { 0.145, 0.106, 0.235, 0.98 }, inputBg = { 0.051, 0.059, 0.090, 0.98 }, tabStripBg = { 0.075, 0.086, 0.133, 0.96 },
 divider = { 0.145, 0.165, 0.247, 0.95 }, stoneBorder = { 0.165, 0.188, 0.275, 1 }, btnBg = { 0.110, 0.125, 0.184, 0.98 },
 btnBorder = { 0.200, 0.227, 0.325, 1 }, btnHover = { 0.165, 0.145, 0.260, 0.98 }, primaryBg = { 0.310, 0.145, 0.620, 0.98 },
 primaryBorder = { 0.659, 0.333, 0.969, 1 }, successBg = { 0.082, 0.208, 0.157, 0.98 }, successBorder = { 0.204, 0.827, 0.600, 1 },
 dangerBg = { 0.220, 0.086, 0.125, 0.98 }, dangerBorder = { 0.780, 0.240, 0.340, 1 }, warnBg = { 0.285, 0.165, 0.045, 0.98 },
 warnBorder = { 0.961, 0.620, 0.043, 1 }, goldBg = { 0.290, 0.210, 0.055, 0.98 }, goldBorder = { 0.984, 0.749, 0.141, 1 },
 blueBg = { 0.065, 0.180, 0.275, 0.98 }, blueBorder = { 0.220, 0.741, 0.973, 1 }, slateBorder = { 0.392, 0.455, 0.545, 1 },
 bannerBg = { 0.094, 0.082, 0.165, 0.98 }, voidPurple = { 0.486, 0.227, 0.929, 1 }, voidPurpleLight = { 0.659, 0.333, 0.969, 1 },
 runeLavender = { 0.753, 0.518, 0.988, 1 }, tabActiveText = { 0.973, 0.980, 0.988, 1 }, tabIdleText = { 0.620, 0.671, 0.780, 1 },
}
Theme.PALETTE = P
local CL_WIN = MkS(WOW.chatBg, WOW.dlgBd, 32, 11, 16); CL_WIN.insets = { left = 11, right = 12, top = 12, bottom = 11 }
local CL_CMP, CL_GOLD, CL_PAN = MkS(WOW.chatBg, WOW.dlgBd, 24, 7, 16), MkS(WOW.chatBg, WOW.dlgGoldBd, 24, 7, 16), MkS(WOW.chatBg, WOW.dlgBd, 18, 5, 16)
local CL_CARD, CL_PILL, CL_SCR = MkS(WOW.chatBg, WOW.tipBd, 10, 2, 16), MkS(WOW.chatBg, WOW.tipBd, 8, 2, 16), MkS(WOW.sliderBg, WOW.tipBd, 8, 2, 8)
local CL_W, CL_GD, CL_N, CL_GOLD_D = { 1, 1, 1, 1 }, { 1, 0.82, 0, 1 }, { 1, 0.98, 0.88, 1 }, { 0.95, 0.78, 0.25, 0.98 }
local CL_PBG, CL_GBG = { 0.08, 0.072, 0.062, 1 }, { 0.11, 0.085, 0.045, 1 }
local CL_SUB = { d = { 0.58, 0.58, 0.58, 0.9 }, g = { 0.996, 0.941, 0.541, 0.98 }, n = { 0.96, 0.90, 0.78, 0.96 } }
local CL_BG = { [P.obsidian] = CL_PBG, [P.cardBg] = { 0.045, 0.04, 0.035, 1 }, [P.cardSubBg] = { 0.068, 0.06, 0.052, 1 }, [P.cardSelected] = { 0.22, 0.16, 0.07, 1 }, [P.inputBg] = { 0.03, 0.028, 0.024, 1 }, [P.bannerBg] = { 0.11, 0.09, 0.06, 1 }, [P.warnBg] = { 0.24, 0.14, 0.04, 1 } }
local CL_BD = { [P.stoneBorder] = { 0.68, 0.62, 0.5, 0.92 }, [P.btnBorder] = { 0.62, 0.56, 0.45, 0.92 }, [P.voidPurple] = CL_GOLD_D, [P.voidPurpleLight] = CL_GOLD_D, [P.runeLavender] = { 1, 0.84, 0.3, 1 }, [P.goldBorder] = CL_GD, [P.dangerBorder] = { 0.88, 0.25, 0.25, 1 }, [P.warnBorder] = { 1, 0.68, 0.12, 1 }, [P.slateBorder] = { 0.58, 0.54, 0.46, 0.95 } }
local WB = {
 default = { WOW.btnUp, { 0.92, 0.88, 0.86, 1 }, CL_GD }, primary = { WOW.btnUp, CL_W, { 1, 0.86, 0.1, 1 } },
 danger = { WOW.btnUp, { 1, 0.72, 0.72, 1 }, { 1, 0.86, 0.65, 1 } }, gold = { WOW.btnDis, { 1, 0.82, 0.24, 1 }, CL_N },
 blue = { WOW.btnDis, { 0.36, 0.68, 1, 1 }, CL_W }, success = { WOW.btnDis, { 0.3, 0.86, 0.42, 1 }, CL_W },
 warn = { WOW.btnDis, { 1, 0.68, 0.2, 1 }, CL_W }, tabActive = { WOW.btnUp, CL_W, { 1, 0.92, 0.4, 1 } },
 subtle = { WOW.btnDis, { 0.78, 0.78, 0.78, 1 }, { 0.72, 0.72, 0.72, 1 } },
}
local function ClearBC(f) if f then f._osBackdropSpec, f._osBgR, f._osBgG, f._osBgB, f._osBgA, f._osBdR, f._osBdG, f._osBdB, f._osBdA = nil end end
local function SetBg(f, r, g, b, a) if f._osBgR ~= r or f._osBgG ~= g or f._osBgB ~= b or f._osBgA ~= a then f:SetBackdropColor(r, g, b, a); f._osBgR, f._osBgG, f._osBgB, f._osBgA = r, g, b, a end end
local function SetBd(f, r, g, b, a) if f._osBdR ~= r or f._osBdG ~= g or f._osBdB ~= b or f._osBdA ~= a then f:SetBackdropBorderColor(r, g, b, a); f._osBdR, f._osBdG, f._osBdB, f._osBdA = r, g, b, a end end
local function EnsureSpec(f, s) if f._osBackdropSpec ~= s then f:SetBackdrop(s); ClearBC(f); f._osBackdropSpec = s end end
local function ClBox(f, s, g) EnsureSpec(f, s); local c, b = g and CL_GBG or CL_PBG, g and CL_GD or CL_W; SetBg(f, c[1], c[2], c[3], 1); SetBd(f, b[1], b[2], b[3], 1) end
local function PaintBackdrop(f, bg, bd, kind)
 if not f or not f.SetBackdrop then return end
 f._osRawBg, f._osRawBd = bg, bd; if kind ~= nil then f._osBoxKind = kind end
 local rb, rd, k = bg or P.cardBg, bd or P.stoneBorder, f._osBoxKind
 EnsureSpec(f, k == "panel" and CL_PAN or (k == "pill" and CL_PILL or (k == "scroll" and CL_SCR or CL_CARD)))
 local c = k == "panel" and CL_PBG or (CL_BG[rb] or rb)
 local b = (k == "panel" and (bd == nil or bd == P.stoneBorder)) and CL_W or (CL_BD[rd] or rd)
 SetBg(f, c[1], c[2], c[3], 1); SetBd(f, b[1], b[2], b[3], b[4] or 1)
end
Theme.PaintBackdrop = PaintBackdrop
function Theme.ApplyPanelFrame(f, bd) PaintBackdrop(f, P.obsidian, bd or P.stoneBorder, "panel") end
local function SetSolid(t, c)
 if not t or not c then return end
 local r, g, b, a = c[1], c[2], c[3], c[4] or 1
 if t._osSolidR == r and t._osSolidG == g and t._osSolidB == b and t._osSolidA == a then return end
 t._osSolidR, t._osSolidG, t._osSolidB, t._osSolidA = r, g, b, a
 if type(t.SetColorTexture) == FN then t:SetColorTexture(r, g, b, a)
 elseif type(t.SetTexture) == FN then if not t._osSolidTexInit then t:SetTexture(WHITE); t._osSolidTexInit = true end; SVC(t, c) end
end
Theme.SetSolid = SetSolid
local function Make3(btn, cw, u1, u2, v1, hlTex, hlR)
 local L, M, R, H = MakeTex(btn, BG, 0), MakeTex(btn, BG, 0), MakeTex(btn, BG, 0), MakeTex(btn, OV, 2)
 if not (L and M and R) then return nil end
 L:SetPoint(TL, btn, TL, 0, 0); L:SetPoint(BL, btn, BL, 0, 0); L:SetWidth(cw); UV(L, 0, u1, 0, v1)
 R:SetPoint(TR, btn, TR, 0, 0); R:SetPoint(BR, btn, BR, 0, 0); R:SetWidth(cw); UV(R, u2, hlR or 1, 0, v1)
 M:SetPoint(TL, L, TR, 0, 0); M:SetPoint(BR, R, BL, 0, 0); UV(M, u1, u2, 0, v1)
 if H then FillRect(H, btn, 0, 0, 0, 0); H:SetTexture(hlTex); if hlR then UV(H, 0, hlR, 0, v1) end; if H.SetBlendMode then H:SetBlendMode("ADD") end; H:Hide() end
 return { L = L, M = M, R = R, H = H }
end
local function EnsureWB(btn, isCta)
 if btn._osWowBtn then return btn._osWowBtn end
 btn._osWowBtn = Make3(btn, min(isCta and 16 or 10, max(4, floor(((btn.GetWidth and btn:GetWidth()) or 64) * 0.35))), 0.09375, 0.53125, 0.6875, WOW.btnHl, 0.625)
 return btn._osWowBtn
end
local function PaintWB(btn, var, pr, isCta)
 local wb = EnsureWB(btn, isCta); if not wb then return end
 local st = WB[var] or WB.default
 local dis = var == "subtle" or btn._osDimmed == true or (btn.IsEnabled and btn:IsEnabled() == false)
 local tx = dis and WOW.btnDis or (pr and (st[1] == WOW.btnUp and WOW.btnDn or WOW.btnDis) or st[1])
 local bc, m = dis and WB.subtle[2] or st[2], (not dis and pr) and 0.85 or 1
 wb.L:SetTexture(tx); SVC(wb.L, bc, m); wb.L:Show()
 wb.M:SetTexture(tx); SVC(wb.M, bc, m); wb.M:Show()
 wb.R:SetTexture(tx); SVC(wb.R, bc, m); wb.R:Show()
 if dis then Sh(wb.H, false) end
 STC(btn.text, dis and WB.subtle[3] or st[3])
 if btn.text and btn.text.SetShadowColor then btn.text:SetShadowColor(0, 0, 0, 0.95); btn.text:SetShadowOffset(1, -1) end
end
function Theme.ApplyWindowChrome(panel, opts)
 if not panel then return nil end
 opts = type(opts) == "table" and opts or nil
 local ch = { _panel = panel, _compact = opts and opts.compact and true or false, _accent = "purple" }
 if not panel.SetBackdrop then
  local b = MakeTex(panel, BG, -8)
  if b then SetSolid(b, CL_PBG); FillRect(b, panel, 6, -6, -6, 6); panel._osBgFill = b end
 end
 function ch:Layout()
  local g = self._accent == "gold"
  if self._lastGold == g then return end
  self._lastGold = g
  if panel.SetBackdrop then ClBox(panel, self._compact and CL_CMP or CL_WIN, g) end
 end
 ch:Layout()
 panel._osChrome = ch; return ch
end
function Theme.SetWindowChromeAccent(panel, accent)
 local ch = panel and panel._osChrome; if not ch then return end
 local na = accent == "gold" and "gold" or "purple"
 if ch._accent ~= na or ch._lastGold == nil then ch._accent = na; if ch.Layout then ch:Layout() end end
end
function Theme.ApplyHeader(frame)
 if not frame then return nil end
 local bg = MakeTex(frame, BG, -4); if bg then bg:SetTexture(WOW.hdrBg); bg:SetPoint(TL, frame, TL, 18, -18); bg:SetPoint(TR, frame, TR, -18, -18); bg:SetHeight(42) end
 local ln = MakeTex(frame, BD, 1); if ln then SetSolid(ln, { 0.62, 0.52, 0.3, 0.9 }); ln:SetPoint(TL, frame, TL, 18, -60); ln:SetPoint(TR, frame, TR, -18, -60); ln:SetHeight(1) end
 local lg = MakeTex(frame, AW, 1); if lg then lg:SetTexture(ASSETS.logo64); lg:SetSize(28, 28); lg:SetPoint(TL, frame, TL, 44, -25) end
 local tt = frame:CreateFontString(nil, OV, "GameFontNormalLarge")
 if lg then tt:SetPoint(LT, lg, RT, 10, 0) else tt:SetPoint(TL, frame, TL, 44, -30) end
 tt:SetText("|cffffd100OpenSummons|r  |cffc8b896v" .. OS.VERSION .. "|r")
 local h = { bg = bg, line = ln, logo = lg, title = tt }; frame._osHeader = h; return h
end
function Theme.SetButtonHover(btn, hov)
 if not btn then return end
 if btn._osIsTab then if btn._osWowTab then Sh(btn._osWowTab.H, hov and not btn._osTabActive) end
 elseif btn._osCardTracked then if btn._osClassicCard then Sh(btn._osClassicCard.hl, hov and not btn._osDimmed) end
 elseif btn._osWowBtn and btn._osWowBtn.H then
  local on = hov and not btn._osDimmed and (not btn.IsEnabled or btn:IsEnabled())
  if on then if btn._osWowBtn.H.SetAlpha then btn._osWowBtn.H:SetAlpha(1) end; btn._osWowBtn.H:Show()
  else btn._osWowBtn.H:Hide() end
 end
end
local function IsBtnVis(f)
 if type(f.IsVisible) == FN then return f:IsVisible() and true or false end
 return not f.IsShown or f:IsShown()
end
function Theme.AttachGlowHover(btn, opts)
 if not btn or btn._osGlowReady then return btn end
 local hov, pr, attn, pulseT, pulsing, acc = false, false, false, 0, false, 0
 local drv = (type(CreateFrame) == FN) and CreateFrame("Frame", nil, btn) or btn
 btn._osAnimDriver = drv
 local function Paint()
  if btn._osCardTracked then
   if btn._osClassicCard then Sh(btn._osClassicCard.hl, hov and not btn._osDimmed) end
   return
  end
  local wb, pd = btn._osWowBtn, pr and not btn._osDimmed
  if wb and wb.H then
   if btn._osDimmed then wb.H:Hide()
   elseif hov then if wb.H.SetAlpha then wb.H:SetAlpha(1) end; wb.H:Show()
   elseif attn then
    local w = 0.5 - 0.5 * cos(pulseT * 3.6)
    if w < 0.04 then wb.H:Hide()
    else if wb.H.SetAlpha then wb.H:SetAlpha(0.08 + w * 0.78) end; wb.H:Show() end
   else wb.H:Hide() end
  end
  if btn._osPressed ~= pd then btn._osPressed = pd; PaintWB(btn, btn._osDimmed and "subtle" or (btn._osAccent == "gold" and "gold" or "primary"), pd, true) end
  if btn.text then Pt(btn.text, CT, btn, CT, pd and 1 or 0, 6 + (pd and -1 or 0)) end
  if btn.sub then Pt(btn.sub, CT, btn, CT, pd and 1 or 0, -10 + (pd and -1 or 0)) end
 end
 local function StopPulse()
  if pulsing then pulsing, acc = false, 0; if drv and drv.SetScript then drv:SetScript("OnUpdate", nil) end end
 end
 local function StepPulse(_, el)
  if not attn or btn._osDimmed or not IsBtnVis(btn) then StopPulse(); Paint(); return end
  acc = acc + ((type(el) == "number" and el > 0 and el < 0.25) and el or 0.016)
  if acc < 0.03 then return end
  pulseT, acc = pulseT + acc, 0
  if not hov then Paint() end
 end
 local function SyncPulse()
  if attn and not btn._osDimmed and not btn._osCardTracked and IsBtnVis(btn) then
   if not pulsing then pulsing, acc = true, 0.03; if drv and drv.SetScript then drv:SetScript("OnUpdate", StepPulse) end end
  else StopPulse() end
 end
 btn._osSetAttention = function(act)
  local on = act and true or false
  if attn == on then SyncPulse(); return end
  attn, btn._osAttention = on, on
  pulseT = on and 0.45 or 0
  Paint(); SyncPulse()
 end
 btn._osSyncDim = function() if btn._osDimmed then hov, pr = false, false end; Paint(); SyncPulse() end
 Paint(); btn._osHoverLevel, btn._osAttention, btn._osGlowReady = 0, false, true
 if btn.HookScript then
  btn:HookScript("OnShow", function() SyncPulse(); Paint() end)
  btn:HookScript("OnEnter", function() if not btn._osDimmed then hov = true; btn._osHoverLevel = 1; Paint() end end)
  btn:HookScript("OnLeave", function() hov, pr, btn._osHoverLevel = false, false, 0; Paint() end)
  btn:HookScript("OnMouseDown", function() if not btn._osDimmed then pr = true; Paint() end end)
  btn:HookScript("OnMouseUp", function() pr = false; Paint() end)
  btn:HookScript("OnHide", function() hov, pr, btn._osHoverLevel = false, false, 0; StopPulse(); Paint() end)
 end
 return btn
end
function Theme.SetButtonAttention(b, a) if b and b._osSetAttention then b._osSetAttention(a) end end
function Theme.AttachButtonPress(btn)
 if not btn or btn._osPressReady or btn._osIsTab or not btn.HookScript then return end
 btn._osPressReady = true
 local pr = false
 local function Rest()
  if not pr then return end
  pr, btn._osPressed = false, false
  if btn.text then Pt(btn.text, CT, btn, CT, 0, 0) end
  PaintWB(btn, btn._osVariant, false, false)
 end
 btn:HookScript("OnEnter", function() Theme.SetButtonHover(btn, true) end)
 btn:HookScript("OnMouseDown", function()
  if btn._osIsTab then return end
  pr, btn._osPressed = true, true
  if btn.text then Pt(btn.text, CT, btn, CT, 1, -1) end
  PaintWB(btn, btn._osVariant, true, false)
 end)
 btn:HookScript("OnMouseUp", Rest)
 btn:HookScript("OnLeave", function() Theme.SetButtonHover(btn, false); Rest() end)
 btn:HookScript("OnHide", function() Theme.SetButtonHover(btn, false); Rest() end)
end
function Theme.CreateScrollbar(parent, width, height, onChange)
 local w, h = width or 8, max(30, height or 200)
 local sb = CreateFrame("Frame", nil, parent, "BackdropTemplate"); sb:SetSize(w, h)
 if sb.EnableMouse then sb:EnableMouse(true) end; if sb.EnableMouseWheel then sb:EnableMouseWheel(true) end
 PaintBackdrop(sb, P.inputBg, P.stoneBorder, "scroll"); sb.offset, sb.visible, sb.total, sb.maxOffset, sb._trackH = 0, 1, 1, 0, h
 local th = CreateFrame("Button", nil, sb, "BackdropTemplate"); th:SetSize(max(4, w - 2), 24); th:SetPoint("TOP", sb, "TOP", 0, 0)
 local function PTh(hov) PaintBackdrop(th, hov and { 0.82, 0.66, 0.28, 1 } or { 0.58, 0.45, 0.2, 1 }, { 0.95, 0.8, 0.35, 1 }, "pill") end
 PTh(false)
 local function CurY(f)
  if type(GetCursorPosition) ~= FN then return nil end
  local _, cy = GetCursorPosition(); local sc = (f and type(f.GetEffectiveScale) == FN) and f:GetEffectiveScale() or 1
  return (type(cy) == "number" and sc and sc > 0) and (cy / sc) or nil
 end
 local function ATh()
  local thH = max(24, floor(sb._trackH * (sb.visible / max(1, sb.total))))
  local ty = sb.maxOffset > 0 and floor(max(1, sb._trackH - thH) * (sb.offset / sb.maxOffset)) or 0
  if sb._lastTh ~= thH then sb._lastTh = thH; th:SetHeight(thH) end
  if sb._lastTy ~= ty then sb._lastTy = ty; Pt(th, "TOP", sb, "TOP", 0, -ty) end
 end
 local function SetO(n) local c = max(0, min(sb.maxOffset, floor(n + 0.5))); if c ~= sb.offset then sb.offset = c; ATh(); if onChange then onChange(c) end end end
 local oSH = sb.SetHeight
 function sb:SetHeight(nh) local ch = max(24, nh or 200); if self._trackH ~= ch then self._trackH = ch; if oSH then oSH(self, ch) end; if self.maxOffset > 0 then ATh() end end end
 function sb:Update(o, vis, tot)
  self.visible, self.total = max(1, vis or 1), max(0, tot or 0); self.maxOffset = max(0, self.total - self.visible); self.offset = max(0, min(self.maxOffset, o or 0))
  if self.maxOffset <= 0 then self:Hide(); return false end; ATh(); self:Show(); return true
 end
 local dg, lDY = nil, nil
 local function StopD() if dg or lDY ~= nil then dg, lDY = nil, nil; th:SetScript("OnUpdate", nil); PTh(false) end end
 local function StepD()
  if type(IsMouseButtonDown) == FN and not IsMouseButtonDown("LeftButton") then StopD(); return end
  local y = CurY(sb); if not y or y == lDY or sb.maxOffset <= 0 then return end; lDY = y
  local st = type(sb.GetTop) == FN and sb:GetTop() or nil; if st then SetO(max(0, min(1, ((st - y) - dg) / max(1, sb._trackH - (th:GetHeight() or 24)))) * sb.maxOffset) end
 end
 th:SetScript("OnEnter", function() PTh(true) end); th:SetScript("OnLeave", function() if not dg then PTh(false) end end)
 th:SetScript("OnMouseDown", function() local cy, tt = CurY(sb), type(th.GetTop) == FN and th:GetTop() or nil; dg, lDY = (cy and tt) and (tt - cy) or 0, nil; th:SetScript("OnUpdate", StepD) end)
 th:SetScript("OnMouseUp", StopD); th:SetScript("OnHide", StopD); sb:SetScript("OnHide", StopD)
 sb:SetScript("OnMouseDown", function() local y, st = CurY(sb), type(sb.GetTop) == FN and sb:GetTop() or nil; if y and st and sb.maxOffset > 0 then SetO(max(0, min(1, (st - y) / max(1, sb._trackH))) * sb.maxOffset) end end)
 sb:SetScript("OnMouseWheel", function(_, d) SetO(sb.offset - (d or 0)) end); sb:Hide(); return sb
end
local function SyncCta(btn)
 if not btn then return end
 local d, g = btn._osDimmed and true or false, btn._osAccent == "gold"
 PaintWB(btn, d and "subtle" or (g and "gold" or "primary"), btn._osPressed, true)
 STC(btn.sub, CL_SUB[d and "d" or (g and "g" or "n")])
end
function Theme.ApplySummonButton(btn, opts)
 if not btn then return nil end
 btn._osVariant, btn._osAccent, btn._osCtaTracked = "cta", "purple", true
 if btn.text then Pt(btn.text, CT, btn, CT, 0, 6); if btn.text.SetFontObject then btn.text:SetFontObject("GameFontNormalLarge") end; STC(btn.text, CL_W) end
 if not btn.sub and btn.CreateFontString then local s = btn:CreateFontString(nil, OV, "GameFontHighlightSmall"); s:SetPoint(CT, btn, CT, 0, -10); STC(s, CL_SUB.n); s:SetText(""); btn.sub = s end
 EnsureWB(btn, true); Theme.AttachGlowHover(btn, opts); SyncCta(btn); return btn._osWowBtn
end
function Theme.ApplyChoiceCard(btn, _, accent, meta)
 if not btn then return nil end
 btn._osVariant, btn._osCardAccent, btn._osCardMeta, btn._osCardTracked = "cta", accent, meta, true
 if type(CreateFrame) == FN then
  local m, g = meta or {}, accent == "gold"
  local cc = CreateFrame("Frame", nil, btn, "BackdropTemplate"); cc:SetAllPoints(btn); if cc.EnableMouse then cc:EnableMouse(false) end
  ClBox(cc, g and CL_GOLD or CL_PAN, g)
  local hl = MakeTex(cc, OV, 2); if hl then hl:SetTexture(WOW.questHl); if hl.SetBlendMode then hl:SetBlendMode("ADD") end; FillRect(hl, cc, 6, -6, -6, 6); hl:Hide(); cc.hl = hl end
  local ic = MakeTex(cc, AW, 1); if ic then ic:SetTexture(m.icon or WOW.iconList); ic:SetSize(44, 44); ic:SetPoint(LT, cc, LT, 20, 0) end
  local ib = MakeTex(cc, OV, 1); if ib and ic then ib:SetTexture(WOW.slotBd); if ib.SetBlendMode then ib:SetBlendMode("ADD") end; ib:SetSize(72, 72); ib:SetPoint(CT, ic, CT, 0, 0); SVC(ib, g and { 1, 0.82, 0.2, 0.85 } or { 0.75, 0.65, 0.45, 0.75 }) end
  if cc.CreateFontString then
   local t, s = cc:CreateFontString(nil, OV, "GameFontNormalLarge"), cc:CreateFontString(nil, OV, "GameFontHighlight")
   if ic then t:SetPoint(LT, ic, RT, 16, 10); s:SetPoint(LT, ic, RT, 16, -12) else t:SetPoint(LT, cc, LT, 20, 10); s:SetPoint(LT, cc, LT, 20, -12) end
   t:SetText((g and "|cfffef08a" or "|cffffd100") .. (m.title or "") .. "|r"); s:SetText("|cffe8dcc4" .. (m.sub or "") .. "|r")
  end
  btn._osClassicCard = cc
 end
 Theme.AttachGlowHover(btn, { accent = accent }); return btn._osClassicCard
end
function Theme.SetSummonButtonAccent(btn, accent)
 if not btn then return end
 local na = accent == "gold" and "gold" or "purple"
 if btn._osAccent == na then return end
 btn._osAccent = na; SyncCta(btn)
end
function Theme.SetSummonButtonDim(btn, dimmed)
 if not btn then return end
 local d = dimmed and true or false
 if btn._osDimmed == d and btn._osDimAccent == btn._osAccent then return end
 btn._osDimmed, btn._osDimAccent = d, btn._osAccent; SyncCta(btn); if btn._osSyncDim then btn._osSyncDim() end
end
function Theme.ApplyMinimapLogo(btn)
 if not btn then return nil end
 local t = MakeTex(btn, AW, 1); if t then t:SetTexture(ASSETS.logo64); t:SetSize(18, 18); t:SetPoint(CT, btn, CT, 0, 0); btn._osLogoTex = t end; return t
end
function Theme.ApplyCard(f, sel) PaintBackdrop(f, sel and P.cardSelected or P.cardBg, sel and P.voidPurpleLight or P.stoneBorder) end
function Theme.ApplyButtonStyle(btn, var, force)
 if not btn then return end
 local v = var or "default"
 if not force and btn._osIsTab == false and btn._osVariant == v then return end
 btn._osIsTab, btn._osVariant = false, v
 if btn._osBackdropSpec ~= nil and btn.SetBackdrop then btn:SetBackdrop(nil); ClearBC(btn) end
 PaintWB(btn, v, btn._osPressed, false)
 Theme.AttachButtonPress(btn)
end
function Theme.ApplyTab(btn, act, force)
 if not btn then return end
 local isA = act and true or false
 if not force and btn._osIsTab == true and btn._osTabActive == isA then return end
 btn._osIsTab, btn._osTabActive = true, isA
 local wt = btn._osWowTab or Make3(btn, 12, 0.15625, 0.84375, 1, WOW.tabHl); btn._osWowTab = wt
 if wt then local tx = isA and WOW.tabAct or WOW.tabIn; wt.L:SetTexture(tx); wt.M:SetTexture(tx); wt.R:SetTexture(tx); wt.L:Show(); wt.M:Show(); wt.R:Show(); if isA then Sh(wt.H, false) end end
 STC(btn.text, isA and CL_W or CL_GD)
end
