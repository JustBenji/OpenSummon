local _,OS=...
local Theme={}
OS.UITheme=Theme
local y,c,r,an,f=math.floor,math.max,math.min,math.cos,type
local aj="Interface\\Buttons\\WHITE8X8"
local V,g,B="Interface\\AddOns\\OpenSummon\\Media\\","Interface\\","Interface\\Buttons\\"
local d,l,I,t,b,i,J="TOPLEFT","TOPRIGHT","BOTTOMLEFT","BOTTOMRIGHT","CENTER","LEFT","RIGHT"
local v,A,m,ao,j="BACKGROUND","ARTWORK","OVERLAY","BORDER","function"
local function k(b,c,d,i,a)return{bgFile=b,edgeFile=c,tile=a~=nil,tileSize=a,edgeSize=d,insets={left=i,right=i,top=i,bottom=i}}end
local function s(o,c)if o and o.SetTextColor and c then o:SetTextColor(c[1],c[2],c[3],c[4]or 1)end end
local function u(o,c,m)if o and o.SetVertexColor and c then m=m or 1;o:SetVertexColor(c[1]*m,c[2]*m,c[3]*m,c[4]or 1)end end
local function w(o,a)if o then if a then o:Show()else o:Hide()end end end
local function C(t,a,b,c,d)if t.SetTexCoord then t:SetTexCoord(a,b,c,d)end end
local function n(o,a,r,b,x,y)o:ClearAllPoints();o:SetPoint(a,r,b,x or 0,y or 0)end
local function e(p,l,s)return(p and f(p.CreateTexture)==j)and p:CreateTexture(nil,l or A,nil,s or 0)or nil end
local function E(a,p,b,c,e,f)a:ClearAllPoints();a:SetPoint(d,p,d,b or 0,c or 0);a:SetPoint(t,p,t,e or 0,f or 0)end
local H={logo64=V.."logo64.tga",pin_drop=V.."pin_drop.tga"}
Theme.ASSETS=H
local aa,K,ab,ac,L=g.."DialogFrame\\",g.."Minimap\\",g.."PaperDollInfoFrame\\",g.."OptionsFrame\\",g.."Icons\\"
local a={
dlgBd=aa.."UI-DialogBox-Border",dlgGoldBd=aa.."UI-DialogBox-Gold-Border",tipBd=g.."Tooltips\\UI-Tooltip-Border",
chatBg=g.."ChatFrame\\ChatFrameBackground",hdrBg=ab.."UI-GearManager-Title-Background",
rockBg=g.."FrameGeneral\\UI-Background-Rock",btnUp=B.."UI-Panel-Button-Up",btnDn=B.."UI-Panel-Button-Down",
btnDis=B.."UI-Panel-Button-Disabled",btnHl=B.."UI-Panel-Button-Highlight",
tabAct=ac.."UI-OptionsFrame-ActiveTab",tabIn=ac.."UI-OptionsFrame-InActiveTab",tabHl=ab.."UI-Character-Tab-Highlight",
sliderBg=B.."UI-SliderBar-Background",questHl=g.."QuestFrame\\UI-QuestTitleHighlight",slotBd=B.."UI-ActionButton-Border",
statusBar=g.."TargetingFrame\\UI-StatusBar",goldRing=g.."Common\\GoldRing",
mmBg=K.."UI-Minimap-Background",mmRing=K.."MiniMap-TrackingBorder",mmHl=K.."UI-Minimap-ZoomButton-Highlight",
iconList=L.."INV_Misc_Note_01",iconMap=L.."INV_Misc_Map_01",iconQuick=L.."INV_Misc_Coin_16",
}
Theme.WOW=a
function Theme.IsClassic()return true end
local P={
obsidian={0.063,0.071,0.102,0.98},cardBg={0.082,0.094,0.141,0.96},cardSubBg={0.106,0.122,0.184,0.96},
cardSelected={0.145,0.106,0.235,0.98},inputBg={0.051,0.059,0.090,0.98},
divider={0.145,0.165,0.247,0.95},stoneBorder={0.165,0.188,0.275,1},
btnBorder={0.200,0.227,0.325,1},dangerBorder={0.780,0.240,0.340,1},
warnBg={0.285,0.165,0.045,0.98},warnBorder={0.961,0.620,0.043,1},
goldBorder={0.984,0.749,0.141,1},slateBorder={0.392,0.455,0.545,1},
bannerBg={0.094,0.082,0.165,0.98},voidPurple={0.486,0.227,0.929,1},voidPurpleLight={0.659,0.333,0.969,1},
runeLavender={0.753,0.518,0.988,1},
}
Theme.PALETTE=P
local S=k(a.chatBg,a.dlgBd,32,11,16);S.insets={left=11,right=12,top=12,bottom=11}
local ag,ad,T=k(a.chatBg,a.dlgBd,24,7,16),k(a.chatBg,a.dlgGoldBd,24,7,16),k(a.chatBg,a.dlgBd,18,5,16)
local ae,af,ah=k(a.chatBg,a.tipBd,10,2,16),k(a.chatBg,a.tipBd,8,2,16),k(a.sliderBg,a.tipBd,8,2,8)
local h,z,am,N={1,1,1,1},{1,0.82,0,1},{1,0.98,0.88,1},{0.95,0.78,0.25,0.98}
local x,ai={0.08,0.072,0.062,1},{0.11,0.085,0.045,1}
local U={d={0.58,0.58,0.58,0.9},g={0.996,0.941,0.541,0.98},n={0.96,0.90,0.78,0.96}}
local ak={[P.obsidian]=x,[P.cardBg]={0.045,0.04,0.035,1},[P.cardSubBg]={0.068,0.06,0.052,1},[P.cardSelected]={0.22,0.16,0.07,1},[P.inputBg]={0.03,0.028,0.024,1},[P.bannerBg]={0.11,0.09,0.06,1},[P.warnBg]={0.24,0.14,0.04,1}}
local al={[P.stoneBorder]={0.68,0.62,0.5,0.92},[P.btnBorder]={0.62,0.56,0.45,0.92},[P.voidPurple]=N,[P.voidPurpleLight]=N,[P.runeLavender]={1,0.84,0.3,1},[P.goldBorder]=z,[P.dangerBorder]={0.88,0.25,0.25,1},[P.warnBorder]={1,0.68,0.12,1},[P.slateBorder]={0.58,0.54,0.46,0.95}}
local D={
default={a.btnUp,{0.92,0.88,0.86,1},z},primary={a.btnUp,h,{1,0.86,0.1,1}},
danger={a.btnUp,{1,0.72,0.72,1},{1,0.86,0.65,1}},gold={a.btnDis,{1,0.82,0.24,1},am},
blue={a.btnDis,{0.36,0.68,1,1},h},success={a.btnDis,{0.3,0.86,0.42,1},h},
warn={a.btnDis,{1,0.68,0.2,1},h},tabActive={a.btnUp,h,{1,0.92,0.4,1}},
subtle={a.btnDis,{0.78,0.78,0.78,1},{0.72,0.72,0.72,1}},
}
local function R(f)if f then f._osBackdropSpec,f._osBgR,f._osBgG,f._osBgB,f._osBgA,f._osBdR,f._osBdG,f._osBdB,f._osBdA=nil end end
local function W(f,r,g,b,a)if f._osBgR~=r or f._osBgG~=g or f._osBgB~=b or f._osBgA~=a then f:SetBackdropColor(r,g,b,a);f._osBgR,f._osBgG,f._osBgB,f._osBgA=r,g,b,a end end
local function X(f,r,g,b,a)if f._osBdR~=r or f._osBdG~=g or f._osBdB~=b or f._osBdA~=a then f:SetBackdropBorderColor(r,g,b,a);f._osBdR,f._osBdG,f._osBdB,f._osBdA=r,g,b,a end end
local function M(f,s)if f._osBackdropSpec~=s then f:SetBackdrop(s);R(f);f._osBackdropSpec=s end end
local function Y(f,s,g)M(f,s);local c,b=g and ai or x,g and z or h;W(f,c[1],c[2],c[3],1);X(f,b[1],b[2],b[3],1)end
local function o(a,m)if not a or f(a[m])~=j then return nil end;local b,v=pcall(a[m],a);return b and OS.OptNum(v)or nil end
local function q(f,i,a,d)
if not f or not f.SetBackdrop then return end
if d~=nil then f._osBoxKind=d end
local e,g,k=i or P.cardBg,a or P.stoneBorder,f._osBoxKind
M(f,k=="panel"and T or(k=="pill"and af or(k=="scroll"and ah or ae)))
local c=k=="panel"and x or(ak[e]or e)
local b=(k=="panel"and(a==nil or a==P.stoneBorder))and h or(al[g]or g)
W(f,c[1],c[2],c[3],1);X(f,b[1],b[2],b[3],b[4]or 1)
end
Theme.PaintBackdrop=q
function Theme.ApplyPanelFrame(f,a)q(f,P.obsidian,a or P.stoneBorder,"panel")end
local function F(t,c)
if not t or not c then return end
local r,g,b,a=c[1],c[2],c[3],c[4]or 1
if t._osSolidR==r and t._osSolidG==g and t._osSolidB==b and t._osSolidA==a then return end
t._osSolidR,t._osSolidG,t._osSolidB,t._osSolidA=r,g,b,a
if f(t.SetColorTexture)==j then t:SetColorTexture(r,g,b,a)
elseif f(t.SetTexture)==j then if not t._osSolidTexInit then t:SetTexture(aj);t._osSolidTexInit=true end;u(t,c)end
end
Theme.SetSolid=F
local function Z(a,f,g,h,b,i,c)
local L,M,R,H=e(a,v,0),e(a,v,0),e(a,v,0),e(a,m,2)
if not(L and M and R)then return nil end
L:SetPoint(d,a,d,0,0);L:SetPoint(I,a,I,0,0);L:SetWidth(f);C(L,0,g,0,b)
R:SetPoint(l,a,l,0,0);R:SetPoint(t,a,t,0,0);R:SetWidth(f);C(R,h,c or 1,0,b)
M:SetPoint(d,L,l,0,0);M:SetPoint(t,R,I,0,0);C(M,g,h,0,b)
if H then E(H,a,0,0,0,0);H:SetTexture(i);if c then C(H,0,c,0,b)end;if H.SetBlendMode then H:SetBlendMode("ADD")end;H:Hide()end
return{L=L,M=M,R=R,H=H}
end
local function O(b,d)
if b._osWowBtn then return b._osWowBtn end
b._osWowBtn=Z(b,r(d and 16 or 10,c(4,y((o(b,"GetWidth")or 64)*0.35))),0.09375,0.53125,0.6875,a.btnHl,0.625)
return b._osWowBtn
end
local function p(c,h,i,j)
local b=O(c,j);if not b then return end
local e=D[h]or D.default
local d=h=="subtle"or c._osDimmed==true or(c.IsEnabled and c:IsEnabled()==false)
local f=d and a.btnDis or(i and(e[1]==a.btnUp and a.btnDn or a.btnDis)or e[1])
local g,m=d and D.subtle[2]or e[2],(not d and i)and 0.85 or 1
b.L:SetTexture(f);u(b.L,g,m);b.L:Show()
b.M:SetTexture(f);u(b.M,g,m);b.M:Show()
b.R:SetTexture(f);u(b.R,g,m);b.R:Show()
if d then w(b.H,false)end
s(c.text,d and D.subtle[3]or e[3])
if c.text and c.text.SetShadowColor then c.text:SetShadowColor(0,0,0,0.95);c.text:SetShadowOffset(1,-1)end
end
function Theme.ApplyWindowChrome(a,b)
if not a then return nil end
b=f(b)=="table"and b or nil
local c={_panel=a,_compact=b and b.compact and true or false,_accent="purple"}
if not a.SetBackdrop then
local b=e(a,v,-8)
if b then F(b,x);E(b,a,6,-6,-6,6);a._osBgFill=b end
end
function c:Layout()
local g=self._accent=="gold"
if self._lastGold==g then return end
self._lastGold=g
if a.SetBackdrop then Y(a,self._compact and ag or S,g)end
end
c:Layout()
a._osChrome=c;return c
end
function Theme.SetWindowChromeAccent(b,d)
local a=b and b._osChrome;if not a then return end
local c=d=="gold"and"gold"or"purple"
if a._accent~=c or a._lastGold==nil then a._accent=c;if a.Layout then a:Layout()end end
end
function Theme.ApplyHeader(b)
if not b then return nil end
local f=e(b,v,-4);if f then f:SetTexture(a.hdrBg);f:SetPoint(d,b,d,18,-18);f:SetPoint(l,b,l,-18,-18);f:SetHeight(42)end
local g=e(b,ao,1);if g then F(g,{0.62,0.52,0.3,0.9});g:SetPoint(d,b,d,18,-60);g:SetPoint(l,b,l,-18,-60);g:SetHeight(1)end
local c=e(b,A,1);if c then c:SetTexture(H.logo64);c:SetSize(28,28);c:SetPoint(d,b,d,44,-25)end
local h=b:CreateFontString(nil,m,"GameFontNormalLarge")
if c then h:SetPoint(i,c,J,10,0)else h:SetPoint(d,b,d,44,-30)end
h:SetText("|cffffd100OpenSummons|r  |cffc8b896v"..OS.VERSION.."|r")
local j={bg=f,line=g,logo=c,title=h};b._osHeader=j;return j
end
function Theme.SetButtonHover(a,b)
if not a then return end
if a._osIsTab then if a._osWowTab then w(a._osWowTab.H,b and not a._osTabActive)end
elseif a._osCardTracked then if a._osClassicCard then w(a._osClassicCard.hl,b and not a._osDimmed)end
elseif a._osWowBtn and a._osWowBtn.H then
local c=b and not a._osDimmed and(not a.IsEnabled or a:IsEnabled())
if c then if a._osWowBtn.H.SetAlpha then a._osWowBtn.H:SetAlpha(1)end;a._osWowBtn.H:Show()
else a._osWowBtn.H:Hide()end
end
end
local function Q(a)
if f(a.IsVisible)==j then return a:IsVisible()and true or false end
return not a.IsShown or a:IsShown()
end
function Theme.AttachGlowHover(a)
if not a or a._osGlowReady then return a end
local d,h,i,m,l,e=false,false,false,0,false,0
local g=(f(CreateFrame)==j)and CreateFrame("Frame",nil,a)or a
a._osAnimDriver=g
local function c()
if a._osCardTracked then
if a._osClassicCard then w(a._osClassicCard.hl,d and not a._osDimmed)end
return
end
local c,e=a._osWowBtn,h and not a._osDimmed
if c and c.H then
if a._osDimmed then c.H:Hide()
elseif d then if c.H.SetAlpha then c.H:SetAlpha(1)end;c.H:Show()
elseif i then
local w=0.5-0.5*an(m*3.6)
if w<0.04 then c.H:Hide()
else if c.H.SetAlpha then c.H:SetAlpha(0.08+w*0.78)end;c.H:Show()end
else c.H:Hide()end
end
if a._osPressed~=e then
a._osPressed=e
p(a,a._osDimmed and"subtle"or(a._osAccent=="gold"and"gold"or"primary"),e,true)
if a.text then n(a.text,b,a,b,e and 1 or 0,6+(e and-1 or 0))end
if a.sub then n(a.sub,b,a,b,e and 1 or 0,-10+(e and-1 or 0))end
end
end
local function o()
if l then l,e=false,0;if g and g.SetScript then g:SetScript("OnUpdate",nil)end end
end
local function q(_,b)
if not i or a._osDimmed or not Q(a)then o();c();return end
e=e+((f(b)=="number"and b>0 and b<0.25)and b or 0.016)
if e<0.03 then return end
m,e=m+e,0
if not d then c()end
end
local function k()
if i and not a._osDimmed and not a._osCardTracked and Q(a)then
if not l then l,e=true,0.03;if g and g.SetScript then g:SetScript("OnUpdate",q)end end
else o()end
end
a._osSetAttention=function(d)
local b=d and true or false
if i==b then k();return end
i,a._osAttention=b,b
m=b and 0.45 or 0
c();k()
end
a._osSyncDim=function()if a._osDimmed then d,h=false,false end;c();k()end
c();a._osAttention,a._osGlowReady=false,true
if a.HookScript then
a:HookScript("OnShow",function()k();c()end)
a:HookScript("OnEnter",function()if not a._osDimmed then d=true;c()end end)
a:HookScript("OnLeave",function()d,h=false,false;c()end)
a:HookScript("OnMouseDown",function()if not a._osDimmed then h=true;c()end end)
a:HookScript("OnMouseUp",function()h=false;c()end)
a:HookScript("OnHide",function()d,h=false,false;o();c()end)
end
return a
end
function Theme.SetButtonAttention(b,a)if b and b._osSetAttention then b._osSetAttention(a)end end
function Theme.AttachButtonPress(a)
if not a or a._osPressReady or a._osIsTab or not a.HookScript then return end
a._osPressReady=true
local c=false
local function d()
if not c then return end
c,a._osPressed=false,false
if a.text then n(a.text,b,a,b,0,0)end
p(a,a._osVariant,false,false)
end
local function e()
a._osLastEn=(not a.IsEnabled or a:IsEnabled()~=false)and true or false
if c then c,a._osPressed=false,false;if a.text then n(a.text,b,a,b,0,0)end end
p(a,a._osVariant,false,false)
end
a:HookScript("OnEnter",function()Theme.SetButtonHover(a,true)end)
a:HookScript("OnMouseDown",function()
if a._osIsTab or(a.IsEnabled and a:IsEnabled()==false)then return end
c,a._osPressed=true,true
if a.text then n(a.text,b,a,b,1,-1)end
p(a,a._osVariant,true,false)
end)
a:HookScript("OnMouseUp",d)
a:HookScript("OnLeave",function()Theme.SetButtonHover(a,false);d()end)
a:HookScript("OnHide",function()Theme.SetButtonHover(a,false);d()end)
pcall(a.HookScript,a,"OnEnable",e)
pcall(a.HookScript,a,"OnDisable",e)
end
function Theme.CreateScrollbar(t,v,u,m)
local w,s=v or 8,c(30,u or 200)
local a=CreateFrame("Frame",nil,t,"BackdropTemplate");a:SetSize(w,s)
if a.EnableMouse then a:EnableMouse(true)end;if a.EnableMouseWheel then a:EnableMouseWheel(true)end
q(a,P.inputBg,P.stoneBorder,"scroll");a.offset,a.visible,a.total,a.maxOffset,a._trackH=0,1,1,0,s
local b=CreateFrame("Button",nil,a,"BackdropTemplate");b:SetSize(c(4,w-2),24);b:SetPoint("TOP",a,"TOP",0,0)
local function h(a)q(b,a and{0.82,0.66,0.28,1}or{0.58,0.45,0.2,1},{0.95,0.8,0.35,1},"pill")end
h(false)
local function i(d)
if f(GetCursorPosition)~=j then return nil end
local c,_,a=pcall(GetCursorPosition);if not c then return nil end
a=OS.OptNum(a)
local b=o(d,"GetEffectiveScale")or 1
return(a and b>0)and(a/b)or nil
end
local function l()
local d=c(24,y(a._trackH*(a.visible/c(1,a.total))))
local e=a.maxOffset>0 and y(c(1,a._trackH-d)*(a.offset/a.maxOffset))or 0
if a._lastTh~=d then a._lastTh=d;b:SetHeight(d)end
if a._lastTy~=e then a._lastTy=e;n(b,"TOP",a,"TOP",0,-e)end
end
local function k(n)local b=c(0,r(a.maxOffset,y(n+0.5)));if b~=a.offset then a.offset=b;l();if m then m(b)end end end
local p=a.SetHeight
function a:SetHeight(b)local a=c(24,b or 200);if self._trackH~=a then self._trackH=a;if p then p(self,a)end;if self.maxOffset>0 then l()end end end
function a:Update(o,a,b)
self.visible,self.total=c(1,a or 1),c(0,b or 0);self.maxOffset=c(0,self.total-self.visible);self.offset=c(0,r(self.maxOffset,o or 0))
if self.maxOffset<=0 then self:Hide();return false end;l();self:Show();return true
end
local e,d=nil,nil
local function g()if e or d~=nil then e,d=nil,nil;b:SetScript("OnUpdate",nil);h(false)end end
local function x()
if f(IsMouseButtonDown)==j then
local b,a=pcall(IsMouseButtonDown,"LeftButton")
if b and not OS.IsSecret(a)and not a then g();return end
end
local y=i(a);if not y or y==d or a.maxOffset<=0 then return end;d=y
local h=o(a,"GetTop");if h then k(c(0,r(1,((h-y)-e)/c(1,a._trackH-(o(b,"GetHeight")or 24))))*a.maxOffset)end
end
b:SetScript("OnEnter",function()h(true)end);b:SetScript("OnLeave",function()if not e then h(false)end end)
b:SetScript("OnMouseDown",function()local c,f=i(a),o(b,"GetTop");e,d=(c and f)and(f-c)or 0,nil;b:SetScript("OnUpdate",x)end)
b:SetScript("OnMouseUp",g);b:SetScript("OnHide",g);a:SetScript("OnHide",g)
a:SetScript("OnMouseDown",function()local y,b=i(a),o(a,"GetTop");if y and b and a.maxOffset>0 then k(c(0,r(1,(b-y)/c(1,a._trackH)))*a.maxOffset)end end)
a:SetScript("OnMouseWheel",function(_,d)k(a.offset-(d or 0))end);a:Hide();return a
end
local function G(a)
if not a then return end
local d,g=a._osDimmed and true or false,a._osAccent=="gold"
p(a,d and"subtle"or(g and"gold"or"primary"),a._osPressed,true)
s(a.sub,U[d and"d"or(g and"g"or"n")])
end
function Theme.ApplySummonButton(a)
if not a then return nil end
a._osVariant,a._osAccent="cta","purple"
if a.text then n(a.text,b,a,b,0,6);if a.text.SetFontObject then a.text:SetFontObject("GameFontNormalLarge")end;s(a.text,h)end
if not a.sub and a.CreateFontString then local c=a:CreateFontString(nil,m,"GameFontHighlightSmall");c:SetPoint(b,a,b,0,-10);s(c,U.n);c:SetText("");a.sub=c end
O(a,true);Theme.AttachGlowHover(a);G(a);return a._osWowBtn
end
function Theme.ApplyChoiceCard(g,l,n)
if not g then return nil end
g._osVariant,g._osCardTracked="cta",true
if f(CreateFrame)==j then
local k,j=n or{},l=="gold"
local c=CreateFrame("Frame",nil,g,"BackdropTemplate");c:SetAllPoints(g);if c.EnableMouse then c:EnableMouse(false)end
Y(c,j and ad or T,j)
local f=e(c,m,2);if f then f:SetTexture(a.questHl);if f.SetBlendMode then f:SetBlendMode("ADD")end;E(f,c,6,-6,-6,6);f:Hide();c.hl=f end
local d=e(c,A,1);if d then d:SetTexture(k.icon or a.iconList);d:SetSize(44,44);d:SetPoint(i,c,i,20,0)end
local h=e(c,m,1);if h and d then h:SetTexture(a.slotBd);if h.SetBlendMode then h:SetBlendMode("ADD")end;h:SetSize(72,72);h:SetPoint(b,d,b,0,0);u(h,j and{1,0.82,0.2,0.85}or{0.75,0.65,0.45,0.75})end
if c.CreateFontString then
local t,s=c:CreateFontString(nil,m,"GameFontNormalLarge"),c:CreateFontString(nil,m,"GameFontHighlight")
if d then t:SetPoint(i,d,J,16,10);s:SetPoint(i,d,J,16,-12)else t:SetPoint(i,c,i,20,10);s:SetPoint(i,c,i,20,-12)end
t:SetText((j and"|cfffef08a"or"|cffffd100")..(k.title or"").."|r");s:SetText("|cffe8dcc4"..(k.sub or"").."|r")
end
g._osClassicCard=c
end
Theme.AttachGlowHover(g);return g._osClassicCard
end
function Theme.SetSummonButtonAccent(a,c)
if not a then return end
local b=c=="gold"and"gold"or"purple"
if a._osAccent==b then return end
a._osAccent=b;G(a)
end
function Theme.SetSummonButtonDim(a,b)
if not a then return end
local d=b and true or false
if a._osDimmed==d and a._osDimAccent==a._osAccent then return end
a._osDimmed,a._osDimAccent=d,a._osAccent;G(a);if a._osSyncDim then a._osSyncDim()end
end
function Theme.ApplyMinimapLogo(a)
if not a then return nil end
local t=e(a,A,1);if t then t:SetTexture(H.logo64);t:SetSize(18,18);t:SetPoint(b,a,b,0,0);a._osLogoTex=t end;return t
end
function Theme.ApplyCard(f,a)q(f,a and P.cardSelected or P.cardBg,a and P.voidPurpleLight or P.stoneBorder)end
function Theme.ApplyButtonStyle(a,d,c)
if not a then return end
local v=d or"default"
local b=(not a.IsEnabled or a:IsEnabled()~=false)and true or false
if not c and a._osIsTab==false and a._osVariant==v and a._osLastEn==b then return end
a._osIsTab,a._osVariant,a._osLastEn=false,v,b
if a._osBackdropSpec~=nil and a.SetBackdrop then a:SetBackdrop(nil);R(a)end
p(a,v,a._osPressed,false)
Theme.AttachButtonPress(a)
end
function Theme.ApplyTab(b,f,e)
if not b then return end
local d=f and true or false
if not e and b._osIsTab==true and b._osTabActive==d then return end
b._osIsTab,b._osTabActive=true,d
local c=b._osWowTab or Z(b,12,0.15625,0.84375,1,a.tabHl);b._osWowTab=c
if c then local b=d and a.tabAct or a.tabIn;c.L:SetTexture(b);c.M:SetTexture(b);c.R:SetTexture(b);c.L:Show();c.M:Show();c.R:Show();if d then w(c.H,false)end end
s(b.text,d and h or z)
end
