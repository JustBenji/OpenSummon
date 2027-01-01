local a,b=...local a={built=false,hovering=false,dirty=false,mapTiles={},officialMapLoaded=false,officialMapAttempted=false,lastPrefillFilter="",mapZoom=1,panX=0,panY=0,clusterPopOpen=false,_lastTileZoom=1,_lastClusters=nil}b.QuickBookMenu=a
local c,d,e,f,aa=math.floor,math.min,math.max,math.ceil,math.sqrt
local g,h,i,j,k=b.IsSecret,b.Num,b.Str,b.FormatMoney,b.TruncUtf8
local l,m,n=462,231,947
local o,p,q,r=.06,.94,.1,.88
local p,r=p-o,r-q
local s,t,ab,u,v=22,34,6,32,7
local w,x,y,z=6,1,3.5,.5
local A,B={.984,.749,.141,1.},{.22,.741,.973,1.}local C,D={.961,.62,.043,1.},{.58,.639,.722,1.}local ac,E={.05,.06,.09,.95},{.067,.078,.125,.96}local ad,F={.31,.145,.62,.96},{.88,.66,1.,1.}local G,H,I,J,K,L="TOPLEFT","TOPRIGHT","BOTTOMRIGHT","RIGHT","CENTER","BackdropTemplate"local M,N="GameFontDisableSmall","GameFontHighlightSmall"local ae,O,P,Q=512,{},0,nil
local function R()a._cache=nil end
if type(b.On)=="function"then
for c,a in ipairs{"DRIVERS_CHANGED","RIDER_CHANGED","BLOCKLIST_CHANGED","TESTMODE_CHANGED","DB_READY"}do b.On(a,R)end
end
local R,S
local function T(a,b)if a._t~=b then a._t=b;a:SetText(b)end end
local function af(a,d,b,c,e)T(a.text,d)local d=c~=nil and a._e~=c if d then a._e=c;if a.SetEnabled then a:SetEnabled(c)end end
if b and(a._v~=b or d)then a._v=b;e.ApplyButtonStyle(a,b,d)end
end
local function U(a)if b.MainWindow and b.MainWindow.RefreshRide then b.MainWindow.RefreshRide(a)end end
local function V(a)if b.MainWindow and b.MainWindow.OpenDriversFiltered then b.MainWindow.OpenDriversFiltered(a)end end
local function W(a)if a then b.MainWindow.selectedLocationKey=a.key;U(true)end end
local function X()return(b.Rider and b.Rider.GetRideBounty)and b.Rider.GetRideBounty()or nil end
local function ag()a.hovering=true end
local function Y()a.hovering=false
if a.dirty then a.dirty=false;U()end
end
local function Z()if not(a.listWrap and a.listWrap.IsMouseOver and a.listWrap:IsMouseOver())then Y()end
end
local function ah(b)local a=_G.GameTooltip
if a and type(a.IsOwned)=="function"then
local c,b=pcall(a.IsOwned,a,b)if c and not g(b)and b then a:Hide()end
end
end
local function Y(a)if a and a.qrAvailable then return A,"|cfffbbf24"end
if a and a.canBookNormal then return B,"|cff38bdf8"end
if a and a.normalWinTier==3 then return C,"|cfff59e0b"end
return D,"|cff94a3b8"end
local function A(a)return(a.qrAvailable or a.qrIsFree)and"Free"or nil end
local function ai(a,b)local a=c(h(a,0))if a<=0 then return b or"Ask"end
local b,c=c(a/10000),c(a%10000/100)if b>0 and c>0 then return b.."g"..c.."s"end
if b>0 then return b.."g"end
return c>0 and c.."s"or a.."c"end
local function B(a,b,c)if a<b then return b elseif a>c then return c end return a end
local function C(a)return not g(a)and type(a)=="number"and a>0 end
local function D(a,b)return type(a)=="number"and type(b)=="number"and a==a and b==b and a>=0 and a<=1 and b>=0 and b<=1 and not(a==0 and b==0)end
local function _(a,b)if P>=ae then O={}P=0 end
O[a]=b;P=P+1
end
local function P(a,b)if type(CreateVector2D)=="function"then
if not Q or type(Q.SetXY)~="function"then Q=CreateVector2D(a,b)else Q:SetXY(a,b)end
return Q
end
if not Q then Q={x=a,y=b,GetXY=function(a)return a.x,a.y end}else Q.x,Q.y=a,b end
return Q
end
function a.ProjectToCroppedAzeroth(a,b,d)if g(a)or g(b)or g(d)then return nil,nil end
local e=c(h(a,0))if e<=0 or not D(b,d)then return nil,nil end
local f,h,a=nil,nil,nil
if e==n then f,h=b,d
else
a=(e*1001+c(b*1000))*1001+c(d*1000)local c=O[a]if c~=nil then if c==false then return nil,nil end return c[1],c[2]end
local c=C_Map
if type(c)~="table"or type(c.GetWorldPosFromMapPos)~="function"or type(c.GetMapPosFromWorldPos)~="function"then return nil,nil end
local e,b,d=pcall(c.GetWorldPosFromMapPos,e,P(b,d))if not e or g(b)or g(d)then return nil,nil end
if not b or not d then _(a,false)return nil,nil end
local c,d,b=pcall(c.GetMapPosFromWorldPos,b,d,n)if not c or g(b)then return nil,nil end
if type(b)~="table"or type(b.GetXY)~="function"then _(a,false)return nil,nil end
local d,b,c=pcall(b.GetXY,b)if not d or g(b)or g(c)then return nil,nil end
if not D(b,c)then _(a,false)return nil,nil end
f,h=b,c
end
local b,c=(f-o)/p,(h-q)/r
if b<-.05 or b>1.05 or c<-.05 or c>1.05 then
if a then _(a,false)end
return nil,nil
end
b,c=B(b,.02,.98),B(c,.02,.98)if a then _(a,{b,c})end
return b,c
end
function a.ComputeClusters(b,a,c,g,f)local h,i,a,c,j=a or l,c or m,{},{},s*s
for d=1,#(b or{})do
local b=b[d]local d=g and g[b]~=nil and g[b]or b.ax
local e=f and f[b]~=nil and f[b]or b.ay
if d==nil or e==nil then c[#c+1]=b
else
local e,f,d=d*h,e*i,nil
for b=1,#a do
local a=a[b]local b,c=e-a.seedX,f-a.seedY
if b*b+c*c<=j then d=a;break end
end
if d then d.locations[#d.locations+1]=b
elseif#a<u then a[#a+1]={seedX=e,seedY=f,x=e,y=f,primary=b,locations={b}}else c[#c+1]=b end
end
end
for b=1,#a do
for c=b+1,#a do
local a,b=a[b],a[c]local e,f=b.x-a.x,b.y-a.y
local c=aa(e*e+f*f)if c>.01 and c<t then
local c,d,e=d(ab,(t-c)*.5),e/c,f/c
a.x,a.y,b.x,b.y=a.x-d*c,a.y-e*c,b.x+d*c,b.y+e*c
end
end
end
local b,f,d,g=28,28,18,27
for c=1,#a do
local a=a[c]a.x=B(a.x,b,e(b,h-f))a.y=B(a.y,d,e(d,i-g))end
return a,c
end
local function s(a,c)if not a or type(a[c])~="function"then return nil end;local a,c=pcall(a[c],a)return a and b.OptNum(c)or nil end
local function t(a,b,c)if a and a._e~=b then a._e=b;if a.SetEnabled then a:SetEnabled(b)end;if c and c.ApplyButtonStyle then c.ApplyButtonStyle(a,"default",true)end end end
local function D(d)if not a.canvas or not a.tileHost then return end
local c=B(a.mapZoom or 1,x,y)a.mapZoom,a.panX,a.panY=c,B(a.panX or 0,0,e(0,l*(c-1))),B(a.panY or 0,0,e(0,m*(c-1)))if not d and a._lastVpZ==c and a._lastVpX==a.panX and a._lastVpY==a.panY and a._lastVpOff==a.officialMapLoaded then return end
a._lastVpZ,a._lastVpX,a._lastVpY,a._lastVpOff=c,a.panX,a.panY,a.officialMapLoaded
a.tileHost:SetSize(l*c,m*c)a.tileHost:ClearAllPoints()a.tileHost:SetPoint(G,a.canvas,G,-a.panX,a.panY)if a._lastTileZoom~=c then
a._lastTileZoom=c
for b=1,#a.mapTiles do local b=a.mapTiles[b]if b and b._x0~=nil and b:IsShown()then b:ClearAllPoints()b:SetPoint(G,a.tileHost,G,b._x0*c,-b._y0*c)b:SetSize(b._w0*c,b._h0*c)end end
end
if a.fallbackLabels then local b=not a.officialMapLoaded and(c<=x+.01)for c=1,#a.fallbackLabels do R(a.fallbackLabels[c],b)end end
local b=b.UITheme
t(a.zoomInBtn,c<y-.01,b)t(a.zoomOutBtn,c>x+.01,b)if a.zoomResetBtn then local b=c>x+.01;T(a.zoomResetBtn.text,b and string.format("%.1fx",c)or"1x")R(a.zoomResetBtn,b)end
end
local function t()if type(GetCursorPosition)~="function"or not a.canvas then return nil,nil end
local e,c,d=pcall(GetCursorPosition)if not e then return nil,nil end
c,d=b.OptNum(c),b.OptNum(d)local a=s(a.canvas,"GetEffectiveScale")or 1
return(c and d and a>0)and(c/a)or nil,c and d and a>0 and(d/a)or nil
end
local function O()local c,d=t()if not c then return l*.5,m*.5 end
local a,b=s(a.canvas,"GetLeft"),s(a.canvas,"GetTop")return(a and b)and B(c-a,0,l)or l*.5,a and b and B(b-d,0,m)or m*.5
end
local function P()local b=b.MainWindow
local c=b and b.selectedLocationKey
if c and a._lastClusters then
for b=1,#a._lastClusters do
local b=a._lastClusters[b]for d=1,#b.locations do
if b.locations[d].key==c then
local a,b=b.x-(a.panX or 0),b.y-(a.panY or 0)if a>=0 and a<=l and b>=0 and b<=m then return a,b end
end
end
end
end
return l*.5,m*.5
end
function a.CloseClusterPicker()a.clusterPopOpen=false
if a.clusterPop then a.clusterPop:Hide()end
end
local Q
local function _()if not a.pins or not a.canvas then return end
local d,e=a.panX or 0,a.panY or 0
for b=1,u do
local b=a.pins[b]local c=b and b.cluster
if c then
local c,d=c.x-d,c.y-e
if c>=-28 and c<=l+28 and d>=-28 and d<=m+28 then
if b._lastX~=c or b._lastY~=d then
b._lastX,b._lastY=c,d
b:ClearAllPoints()b:SetPoint(K,a.canvas,G,c,-d)end
R(b,true)else
if Q then Q(b)end
R(b,false)end
end
end
end
function a.SetMapZoom(c,d,g)local f=B(a.mapZoom or 1,x,y)local c=B(h(c,1),x,y)if c<=x+.01 then c=x end
local b,d=b.OptNum(d),b.OptNum(g)if b and d then b,d=B(b,0,l),B(d,0,m)else b,d=P()end
local g=((a.panX or 0)+b)/f
local h=((a.panY or 0)+d)/f
a.mapZoom=c
if c<=x then
a.panX,a.panY=0,0
else
a.panX=B(g*c-b,0,e(0,l*(c-1)))a.panY=B(h*c-d,0,e(0,m*(c-1)))end
if c~=f then a.CloseClusterPicker()end
D()if a.mapWrap and a.mapWrap:IsShown()then U(true)end
end
function a.ZoomBy(b,c,d)a.SetMapZoom((a.mapZoom or 1)+h(b,0),c,d)end
function a.ResetMapZoom()a.SetMapZoom(1)end
function a.LoadOfficialMap()if not a.canvas then return false end
local i,c,b=false,0,C_Map
if type(b)=="table"and type(b.GetMapArtLayers)=="function"and type(b.GetMapArtLayerTextures)=="function"then
local j,h=pcall(b.GetMapArtLayers,n)if j and not g(h)and type(h)=="table"and not g(h[1])and type(h[1])=="table"then
local h=h[1]local h,s,j,k=h.layerWidth,h.layerHeight,h.tileWidth,h.tileHeight
if C(h)and C(s)and C(j)and C(k)then
local n,b=pcall(b.GetMapArtLayerTextures,n,1)if n and not g(b)and type(b)=="table"and#b>0 then
local f,n=f(h/j),f(s/k)if f>0 and n>0 and f*n<=64 then
local r,s,p,q,o=o*h,q*s,l/(p*h),m/(r*s),a.tileHost or a.canvas
for h=1,n do
for i=1,f do
local f=b[(h-1)*f+i]if not g(f)and(type(f)=="number"or type(f)=="string"and f~="")then
local g,h=((i-1)*j-r)*p,((h-1)*k-s)*q
local k,n=g+j*p,h+k*q
local d,e,i,j=e(0,g),e(0,h),d(l,k),d(m,n)if i>d+.01 and j>e+.01 then
c=c+1
local b=a.mapTiles[c]or o:CreateTexture(nil,"BACKGROUND",nil,0)a.mapTiles[c]=b
b:SetTexture(f)b:ClearAllPoints()b._x0,b._y0,b._w0,b._h0=d,e,i-d,j-e
b:SetPoint(G,o,G,d,-e)b:SetSize(b._w0,b._h0)if b.SetTexCoord then
local a,c=k-g,n-h
b:SetTexCoord((d-g)/a,(i-g)/a,(e-h)/c,(j-h)/c)end
b:Show()end
end
end
end
i=c>0 end
end
end
end
end
for b=c+1,#a.mapTiles do a.mapTiles[b]:Hide()end
a.officialMapLoaded=i
R(a.fallbackMapTex,not i)a._lastTileZoom=nil
D(true)return i
end
local function n(a)if not a then return end
if a.qrAvailable then
if b.InCombat()then b.Print"Finish combat before booking."return end
b.Rider.QuickRideLocation(a.key,a.qrPrice)elseif a.canBookNormal then
if b.InCombat()then b.Print"Finish combat before booking."return end
b.Rider.QuickBookLocation(a.key,a.normalBookPrice)elseif a.normalWinTier==3 then V(a.name)elseif a.normalWinTier==4 and a.normalTopDriver then
local b=b.AdapterHost and b.AdapterHost.Get"chat"if b and b.OpenWhisper then b.OpenWhisper(a.normalTopDriver.rawName or a.normalTopDriver.name,a.name)end
end
end
local function o(a)if a.qrAvailable then return"Book","gold",true end
if a.canBookNormal then return"Book","blue",true end
if a.normalWinTier==3 then return"View Busy","default",true end
if a.normalWinTier==4 then return"Whisper","default",true end
return"Paused","subtle",false
end
local function p(b,a,c,d)local e,f,g=o(a)b.loc=a
af(b,e,c and(a.qrAvailable or a.canBookNormal)and"subtle"or f,g,d)end
local function o(a)if a.qrAvailable then return"|cfffbbf24QR x"..a.qrCount.."|r"end
if a.canBookNormal then return"|cff38bdf8"..(a.freeCount>0 and a.freeCount.." open"or a.queuedCount.." q'd").."|r"end
if a.normalWinTier==3 then return"|cfff59e0b"..a.busyCount.." busy|r"end
if a.normalWinTier==4 then return"|cff94a3b8"..a.chatCount.." chat|r"end
return"|cff94a3b8"..a.pausedCount.." paused|r"end
local function q(a)if type(a)~="table"then return""end
local d=a.minsLeft
if type(d)~="number"or g(d)then
local b,c=b.Epoch(),h(a.expiresAt,0)d=e(1,f((c>0 and(c-b)or 1800-e(0,b-h(a.at,b)))/60))end
return"Requested "..k(i(a.place,"Destination"),22).." for "..j(h(a.copper,10000)).." ("..e(1,c(h(d,1))).."m left)"end
local function f(e,a,c)local b=_G.GameTooltip
if not b or not a then return end
b:SetOwner(e,"ANCHOR_TOP")if c and#c.locations>1 then
b:AddLine("Hub Cluster ("..#c.locations.." places)",.753,.518,.988)for a=1,d(6,#c.locations)do
local a=c.locations[a]local c=a.qrAvailable and"QR "..j(a.qrPrice,"Free").." x"..a.qrCount or a.canBookNormal and"Normal "..j(a.normalBookPrice)or"Unavailable"b:AddLine(a.name.." · "..c,.92,.94,.98)end
b:AddLine("Click to pick hub · Right-click for drivers",.659,.333,.969)else
b:AddLine(a.name,1,1,1)if a.qrAvailable then b:AddLine("Quick Ride: "..j(a.qrPrice,"Free").." ("..a.qrCount.." open)",.984,.749,.141)else b:AddLine("No Quick Ride available",.58,.639,.722)end
if a.normalTopDriver then b:AddLine("Normal list: "..j(a.normalBookPrice).." ("..a.openBookableCount.." open)",.22,.741,.973)end
local e=A(a)for c=1,d(4,#(a.drivers or{}))do
local c=a.drivers[c]b:AddLine("  "..i(c.name,"?").." · "..j(a.qrAvailable and a.qrPrice or c.price,e).." · Q:"..h(c.queue,0),.85,.88,.94)end
b:AddLine("Click to select · Right-click for drivers",.659,.333,.969)end
b:Show()end
local function r(f)local c,d,e=a.reqCard,a.reqDestBox,a.reqPriceBox
if not c then return end
local b=b.Sanitize(f,40)T(c.title,b~=""and"|cfff8fafcNo drivers for \""..k(b,22).."\"|r"or"|cfff8fafcNo active summon locations yet|r")if not S(d)then
if b~=""and b~=a.lastPrefillFilter then d:SetText(b)a.lastPrefillFilter=b
elseif(d:GetText()or"")==""then d:SetText(b~=""and b or"Orgrimmar")a.lastPrefillFilter=b
elseif b==""and a.lastPrefillFilter~=""then
if d:GetText()==a.lastPrefillFilter then d:SetText"Orgrimmar"end
a.lastPrefillFilter=""end
end
if not S(e)and(e:GetText()or"")==""then e:SetText"1g"end
local a=X()local b=a and 152 or 112
if a then T(c.bountyTxt,"|cffc084fc"..q(a).."|r")R(c.bountyBar,true)else R(c.bountyBar,false)end
if c._lastH~=b then c._lastH=b;c:SetHeight(b)end
R(c,true)end
local function C(a,c)local b,d=b.UITheme,a._baseSz or 22
local d,e=(d-4)*(1+c*.18),d+14+c*14
a.icon:SetSize(d,d)a.glow:SetSize(e,e)if a.glow.SetVertexColor then a.glow:SetVertexColor(.72,.42,1.,.14+c*.62)end
local c=c>.05 if a._hoverBdHi~=c then
a._hoverBdHi=c
local c=c and F or(a._pbgBorder or b and b.PALETTE.voidPurpleLight)a._lastPbgBd=c;if b and b.PaintBackdrop then b.PaintBackdrop(a.pbg,E,c)end
end
end
local function F(a,b)local b=(type(b)=="number"and b>0 and b<.25 and b or.016)/.12
if a._hoverGoal>a._hoverT then a._hoverT=d(1,a._hoverT+b)elseif a._hoverGoal<a._hoverT then a._hoverT=e(0,a._hoverT-b)end
C(a,a._hoverT)if a._hoverT==a._hoverGoal then a:SetScript("OnUpdate",nil)end
end
local function aa(c,d)if not c.cluster then return end
if d=="RightButton"then V(c.cluster.primary.name)return end
if#c.cluster.locations>1 then
a.clusterPopOpen=true
local b,a=b.MainWindow.selectedLocationKey,false
for d=1,#c.cluster.locations do
if c.cluster.locations[d].key==b then a=true;break end
end
if a then U(true)else W(c.cluster.primary)end
else
a.CloseClusterPicker()W(c.cluster.primary)end
end
local function ab(a)a._hoverGoal=1;if a.SetScript then a:SetScript("OnUpdate",F)end
if a.cluster then f(a,a.cluster.primary,a.cluster)end
end
local function P(a)a._hoverGoal=0;if a.SetScript then a:SetScript("OnUpdate",F)end
if _G.GameTooltip then _G.GameTooltip:Hide()end
end
Q=function(a)if a._hoverGoal~=0 or a._hoverT~=0 or a._hoverBdHi then
a._hoverGoal,a._hoverT=0,0
if a.SetScript then a:SetScript("OnUpdate",nil)end
C(a,0)end
ah(a)end
local function C(a)n(a.loc)end
local function n(a)if a.loc then V(a.loc.name)end end
local function F()a.CloseClusterPicker()b.MainWindow.SetRideMode"qb_list"end
local function ae(a,b)if not a.loc then return end
if b=="RightButton"then V(a.loc.name)else W(a.loc)end
end
local function aj(a)if a.hl then a.hl:Show()end
if a.loc then f(a,a.loc,nil)end
end
local function ak(a)if a.hl then a.hl:Hide()end
if _G.GameTooltip then _G.GameTooltip:Hide()end
end
local function al(a)if a.hl then a.hl:Hide()end
ah(a)end
local function am(a,b)if not a.loc then return end
if b=="RightButton"then V(a.loc.name)else W(a.loc)end
end
local function V(b)a.hovering=true;f(b,b.loc,nil)end
local function f()if _G.GameTooltip then _G.GameTooltip:Hide()end Z()end
local function W(a,b)a:SetPoint(G,b,G,0,0)a:SetPoint(I,b,I,0,0)end
function a.Build(o)if a.built or type(CreateFrame)~="function"then return end
local c,h,k=b.MainWindow and b.MainWindow.Helpers,b.UITheme,CreateFrame
if not c or not h then return end
local j=h.PALETTE
R,S,a.built=c.SetShown,c.HasFocusSafe,true
local d=k("Frame",nil,o)d:SetSize(464,262)d:SetPoint(G,o,G,8,-72)d:EnableMouse(true)if d.EnableMouseWheel then d:EnableMouseWheel(true)end
d:SetScript("OnEnter",ag)d:SetScript("OnLeave",Z)d:SetScript("OnHide",function()a.hovering,a.dirty=false,false end)d:SetScript("OnMouseWheel",function(c,a)b.MainWindow.qbScrollOffset=e(0,(b.MainWindow.qbScrollOffset or 0)-(a or 0))U(true)end)a.colHdrs={c.MakeLabel(d,"|cff94a3b8Destination|r",M,24,-1),c.MakeLabel(d,"|cff94a3b8Availability|r",M,184,-1),c.MakeLabel(d,"|cff94a3b8Fair Price|r",M,296,-1),c.MakeLabel(d,"|cff94a3b8Action|r",M,392,-1)}a.rows={}for e=1,v do
local b=k("Button",nil,d,L)b:SetSize(464,30)b:SetPoint(G,d,G,0,-16-(e-1)*33)b:RegisterForClicks("LeftButtonUp","RightButtonUp")h.ApplyCard(b,false)local d=b:CreateTexture(nil,"OVERLAY")d:SetSize(8,8)d:SetPoint("LEFT",b,"LEFT",9,0)b.dot=d
b.actBtn=c.MakeBtn(b,"Book",80,22,C,"default","Book","Quick Ride or normal booking.")b.actBtn:SetPoint(J,b,J,-5,0)if b.actBtn.HookScript then b.actBtn:HookScript("OnEnter",ag)b.actBtn:HookScript("OnLeave",Z)end
b.priceTxt=b:CreateFontString(nil,"OVERLAY","GameFontNormalSmall")b.priceTxt:SetPoint(J,b.actBtn,"LEFT",-10,0)b.availTxt=c.MakeClip(b,"",N,184,nil,nil,nil,-162)b.nameTxt=c.MakeClip(b,"","GameFontHighlight",24,nil,nil,nil,-284)b:SetScript("OnClick",am)b:SetScript("OnEnter",V)b:SetScript("OnLeave",f)b:SetScript("OnHide",ah)b:Hide()a.rows[e]=b
end
a.listScroll=h.CreateScrollbar(d,8,228,function(a)b.MainWindow.qbScrollOffset=a;U(true)end)a.listScroll:SetPoint(H,d,H,0,-16)if a.listScroll.HookScript then a.listScroll:HookScript("OnEnter",ag)a.listScroll:HookScript("OnLeave",Z)end
a.footerTxt=c.MakeClip(d,"",M,4,-248,nil,nil,-4)d:Hide()a.listWrap=d
local p=k("Frame",nil,o)p:SetSize(464,262)p:SetPoint(G,o,G,8,-72)local f=c.MakeCard(p,464,233,0,0,{.043,.051,.078,.98},j.stoneBorder)local d=k("Frame",nil,f)d:SetSize(l,m)d:SetPoint(G,f,G,1,-1)d:EnableMouse(true)if d.EnableMouseWheel then d:EnableMouseWheel(true)end
if d.SetClipsChildren then d:SetClipsChildren(true)end
local f=nil
local function q()if f then f=nil;d:SetScript("OnUpdate",nil)end
end
local function r()if not f then q()return end
if type(IsMouseButtonDown)=="function"then
local b,a=pcall(IsMouseButtonDown,"LeftButton")if b and not g(a)and not a then q()return end
end
local b,c=t()if not b or not c then return end
if b==f.lastX and c==f.lastY then return end
f.lastX,f.lastY=b,c
local d=a.mapZoom or 1
a.panX=B(f.panX-(b-f.x),0,e(0,l*(d-1)))a.panY=B(f.panY+(c-f.y),0,e(0,m*(d-1)))D()_()end
d:SetScript("OnMouseWheel",function(c,b)local c,d=O()a.ZoomBy((b or 0)>0 and z or-z,c,d)end)d:SetScript("OnMouseDown",function(c,b)if b~="LeftButton"then return end
if a.clusterPopOpen then a.CloseClusterPicker()end
if(a.mapZoom or 1)<=x+.01 then return end
local b,c=t()if not b or not c then return end
f={x=b,y=c,lastX=b,lastY=c,panX=a.panX or 0,panY=a.panY or 0}d:SetScript("OnUpdate",r)end)d:SetScript("OnMouseUp",q)d:SetScript("OnHide",q)a._stopMapDrag=q
local e=k("Frame",nil,d)e:SetSize(l,m)e:SetPoint(G,d,G,0,0)if e.SetClipsChildren then e:SetClipsChildren(true)end
a.tileHost=e
local f=e:CreateTexture(nil,"BACKGROUND",nil,-1)f:SetTexture(h.WOW.rockBg)W(f,e)a.fallbackMapTex=f
a.fallbackLabels={c.MakeLabel(d,"|cff64748bKalimdor|r",M,8,-6),c.MakeLabel(d,"|cff64748bEastern Kingdoms|r",M,362,-6)}local e={.02,.02,.05,.78}a.pins={}for l=1,u do
local b=k("Button",nil,d)b:SetSize(24,24)b:RegisterForClicks("LeftButtonUp","RightButtonUp")local d=k("Frame",nil,b,L)W(d,b)h.PaintBackdrop(d,ac,j.slateBorder,"pill")local c=d:CreateTexture(nil,"BACKGROUND",nil,-1)c:SetTexture"Interface\\Cooldown\\star4"if c.SetBlendMode then c:SetBlendMode"ADD"end
if c.SetVertexColor then c:SetVertexColor(.68,.36,1.,.14)end
c:SetSize(38,38)c:SetPoint(K,d,K,0,0)local g=d:CreateTexture(nil,"ARTWORK")g:SetTexture(h.ASSETS.logo64)g:SetSize(18,18)g:SetPoint(K,d,K,0,0)local f=b:CreateTexture(nil,"BACKGROUND",nil,-2)if h.SetSolid then h.SetSolid(f,e)end
local e=k("Frame",nil,b,L)e:SetSize(38,14)e:SetPoint("TOP",b,"BOTTOM",0,-1)h.PaintBackdrop(e,E,j.voidPurpleLight,"pill")f:SetPoint(G,e,G,1,-1)f:SetPoint(I,e,I,1,-2)local i=e:CreateFontString(nil,"OVERLAY",N)i:SetPoint(K,0,0)local f=k("Frame",nil,b,L)f:SetSize(15,12)f:SetPoint(H,b,H,5,4)h.PaintBackdrop(f,ad,j.runeLavender,"pill")local h=f:CreateFontString(nil,"OVERLAY",N)h:SetPoint(K,0,0)b.ring,b.icon,b.glow,b.pbg,b.ptxt,b.bbg,b.btxt=d,g,c,e,i,f,h
b._hoverGoal,b._hoverT,b._hoverBdHi=0,0,false
b:SetScript("OnClick",aa)b:SetScript("OnEnter",ab)b:SetScript("OnLeave",P)b:SetScript("OnHide",Q)b:Hide()a.pins[l]=b
end
local f=(s(d,"GetFrameLevel")or 1)+20
a.unmappedBtn=c.MakeBtn(d,"+0 other",66,18,F,"subtle","Other Locations","Open list view for hubs outside the map.")a.unmappedBtn:SetPoint(I,d,I,-6,6)if a.unmappedBtn.SetFrameLevel then a.unmappedBtn:SetFrameLevel(f)end
a.unmappedBtn:Hide()a.zoomInBtn=c.MakeBtn(d,"+",22,20,function()a.ZoomBy(z)end,"default","Zoom In","Zoom in on the map (or scroll wheel).")a.zoomInBtn:SetPoint(H,d,H,-6,-6)if a.zoomInBtn.SetFrameLevel then a.zoomInBtn:SetFrameLevel(f)end
a.zoomOutBtn=c.MakeBtn(d,"-",22,20,function()a.ZoomBy(-z)end,"default","Zoom Out","Zoom out on the map.")a.zoomOutBtn:SetPoint(J,a.zoomInBtn,"LEFT",-3,0)if a.zoomOutBtn.SetFrameLevel then a.zoomOutBtn:SetFrameLevel(f)end
a.zoomResetBtn=c.MakeBtn(d,"1x",36,20,a.ResetMapZoom,"subtle","Reset Zoom","Return to full Azeroth view (1x).")a.zoomResetBtn:SetPoint(J,a.zoomOutBtn,"LEFT",-3,0)if a.zoomResetBtn.SetFrameLevel then a.zoomResetBtn:SetFrameLevel(f)end
a.zoomResetBtn:Hide()local e=k("Frame",nil,d,L)e:SetSize(248,86)e:EnableMouse(true)if e.SetFrameLevel then e:SetFrameLevel(f+10)end
h.ApplyPanelFrame(e,j.voidPurpleLight)e.title=c.MakeClip(e,"Pick a destination","GameFontNormalSmall",10,-7,nil,nil,-28)e.closeBtn=c.MakeBtn(e,"X",18,18,a.CloseClusterPicker,"danger","Close","Close hub picker.")e.closeBtn:SetPoint(H,e,H,-6,-5)e.rows={}for d=1,w do
local a=k("Button",nil,e,L)a:SetSize(232,24)a:SetPoint(G,e,G,8,-26-(d-1)*25)a:RegisterForClicks("LeftButtonUp","RightButtonUp")h.ApplyCard(a,false)local b=a:CreateTexture(nil,"OVERLAY",nil,1)b:SetTexture(h.WOW.questHl)if b.SetBlendMode then b:SetBlendMode"ADD"end
b:SetPoint(G,a,G,2,-2)b:SetPoint(I,a,I,-2,2)b:Hide()a.hl=b
local b=a:CreateTexture(nil,"OVERLAY",nil,2)b:SetSize(6,6)b:SetPoint("LEFT",a,"LEFT",8,0)a.dot=b
a.priceTxt=a:CreateFontString(nil,"OVERLAY",N)a.priceTxt:SetPoint(J,a,J,-8,0)a.nameTxt=c.MakeClip(a,"",N,19,nil,a.priceTxt,"LEFT",-6)a:SetScript("OnClick",ae)a:SetScript("OnEnter",aj)a:SetScript("OnLeave",ak)a:SetScript("OnHide",al)a:Hide()e.rows[d]=a
end
e.moreBtn=c.MakeBtn(e,"View all in List",232,18,F,"subtle","View all in List","Open list view for all hubs in this cluster.")e.moreBtn:SetPoint(G,e,G,8,-26)e.moreBtn:Hide()e:Hide()a.clusterPop=e
local e=c.MakeCard(p,464,27,0,-235,j.bannerBg,j.stoneBorder)e.line1=c.MakeClip(e,"Select a hub pin on the map",N,8,-2,nil,nil,-148)e.line2=c.MakeClip(e,"",M,8,-14,nil,nil,-148)e.drvBtn=c.MakeBtn(e,"Drivers",52,21,n,"default","View Drivers","Open full driver list for this hub.")e.drvBtn:SetPoint(J,e,J,-90,0)e.actBtn=c.MakeBtn(e,"Select",80,21,C,"subtle","Book","Quick Ride or normal booking.")e.actBtn:SetPoint(J,e,J,-5,0)a.strip,a.canvas=e,d
D()p:Hide()a.mapWrap=p
local d=c.MakeCard(o,380,112,50,-184,j.obsidian,j.voidPurpleLight)h.ApplyPanelFrame(d,j.voidPurpleLight)if o.GetFrameLevel and d.SetFrameLevel then d:SetFrameLevel((s(o,"GetFrameLevel")or 1)+12)end
d.title=c.MakeClip(d,"|cfff8fafcNo active summon locations yet|r","GameFontNormal",12,-10,nil,nil,-12)c.MakeClip(d,"|cff94a3b8Broadcast a ride request bounty to Warlocks on your network:|r",M,12,-28,nil,nil,-12)c.MakeLabel(d,"Dest:",N,12,-52)local e=c.MakeBox(d,186,22)e:SetPoint(G,d,G,50,-47)e:SetText"Orgrimmar"a.reqDestBox=e
c.MakeLabel(d,"Price:",N,246,-52)local f=c.MakeBox(d,80,22)f:SetPoint(G,d,G,288,-47)f:SetText"1g"a.reqPriceBox=f
local function g()local a=b.Sanitize(e:GetText(),40)if a==""then a="Orgrimmar"end
local c=b.ParseMoney(b.Sanitize(f:GetText(),24))if c<=0 then c=10000 end
if e.ClearFocus then pcall(e.ClearFocus,e)end
if f.ClearFocus then pcall(f.ClearFocus,f)end
if b.Rider and b.Rider.RequestRideBounty then
local c,a=b.Rider.RequestRideBounty(a,c)if not c and a then b.Print("Request a Ride failed: "..i(a,"invalid"))end
end
U(true)end
local function h(a)if a.ClearFocus then a:ClearFocus()end g()end
e:SetScript("OnEnterPressed",h)f:SetScript("OnEnterPressed",h)a.reqSubmitBtn=c.MakeBtn(d,"Request a Ride",156,24,g,"primary","Request a Ride","Broadcast a ride bounty so nearby Warlocks can offer a summon.")a.reqSubmitBtn:SetPoint(G,d,G,12,-78)local e=c.MakeBtn(d,"Refresh",82,24,function()if b.AdapterHost and b.AdapterHost.PingAll then b.AdapterHost.PingAll()end
U(true)end,"default","Refresh Networks","Ping active networks for drivers (20s cooldown).")e:SetPoint("LEFT",a.reqSubmitBtn,J,8,0)local e=c.MakeCard(d,356,32,12,-110,j.bannerBg,j.voidPurpleLight)d.cancelBtn=c.MakeBtn(e,"Cancel",60,20,function()if b.Rider and b.Rider.CancelRideBounty then b.Rider.CancelRideBounty"cancel"end
U(true)end,"danger","Cancel Request","Cancel your active ride bounty request.")d.cancelBtn:SetPoint(J,e,J,-6,0)d.bountyTxt=c.MakeClip(e,"",N,8,nil,d.cancelBtn,"LEFT",-6)e:Hide()d.bountyBar=e;a.reqCancelBtn=d.cancelBtn;d:Hide()a.reqCard=d
end
function a.SetTopOffset(b)local b=h(b,-72)if a._lastTopY==b then return end
a._lastTopY=b
local c=a.listWrap and a.listWrap.GetParent and a.listWrap:GetParent()or nil
if not c then return end
if a.listWrap then a.listWrap:ClearAllPoints()a.listWrap:SetPoint(G,c,G,8,b)end
if a.mapWrap then a.mapWrap:ClearAllPoints()a.mapWrap:SetPoint(G,c,G,8,b)end
if a.reqCard then a.reqCard:ClearAllPoints()a.reqCard:SetPoint(G,c,G,50,b-56)end
end
function a.HideAll()a.hovering,a.dirty=false,false
a.CloseClusterPicker()if a._stopMapDrag then a._stopMapDrag()end
a.mapZoom,a.panX,a.panY=1,0,0
if a.tileHost then D()end
if a.listWrap then a.listWrap:Hide()end
if a.listScroll then a.listScroll:Hide()end
if a.mapWrap then a.mapWrap:Hide()end
if a.reqCard then a.reqCard:Hide()end
if a.pins then for b=1,#a.pins do Q(a.pins[b])end end
end
function a.Refresh(h,z,f)if not a.built then return nil,nil end
if h~="qb_list"and h~="qb_map"then a.HideAll()return nil,nil end
local s=a.listWrap
if a.hovering and s and type(s.IsMouseOver)=="function"and not s:IsMouseOver()then a.hovering=false end
if not f and h=="qb_list"and s and s:IsShown()and a.hovering and not(a.reqCard and a.reqCard:IsShown())then
a.dirty=true;return a.lastLoc,a.lastMeta
end
if f then a.dirty=false end
local g,F,t=b.UITheme,b.MainWindow,b.AdapterHost and b.AdapterHost.GetDriversVersion
local i=g.PALETTE
local J,H=type(t)=="function"and t()or nil,z or""local C=B(a.mapZoom or 1,x,y)local L=h=="qb_map"and c(C*100+.5)or 100
local I=type(b.Epoch)=="function"and b.Epoch()or 0
local M=type(b.CurrentHour)=="function"and b.CurrentHour()or 0
local N=type(b.PlayerFaction)=="function"and b.PlayerFaction()or""local O=type(b.Key)=="function"and type(b.PlayerName)=="function"and b.Key(b.PlayerName())or""local f,c,n,x,y=a._cache,nil,nil,nil,nil
if J~=nil and f and f.ver==J and f.mode==h and f.filter==H and f.zoomKey==L and f.hour==M and f.faction==N and f.selfKey==O and(not f.nextCdExp or I<f.nextCdExp)then
c,n,x,y=f.locs,f.meta,f.clusters,f.unmapped
else
c,n=b.Rider.GetQuickBookLocations{filter=z}if h=="qb_map"then
local d,e={},{}for b=1,#c do
local c=c[b]if type(c.drivers)=="table"then
for b=1,#c.drivers do
local b=c.drivers[b]if b and b.mapID and b.mapID>0 and b.x and b.y and(b.x~=0 or b.y~=0)then
local a,b=a.ProjectToCroppedAzeroth(b.mapID,b.x,b.y)if a and b then d[c],e[c]=a,b;break end
end
end
end
end
x,y=a.ComputeClusters(c,l*C,m*C,d,e)end
local b,d=nil,b.db and b.db.rider and b.db.rider.freeCooldown
if type(d)=="table"then
for c,a in pairs(d)do
if type(a)=="number"and a>I and(not b or a<b)then b=a end
end
end
local d=type(t)=="function"and t()or nil
a._cache=d~=nil and{ver=d,mode=h,filter=H,zoomKey=L,hour=M,faction=N,selfKey=O,nextCdExp=b,locs=c,meta=n,clusters=x,unmapped=y}or nil
end
if h=="qb_map"then a._lastClusters=x end
a.lastMeta=n
local t,f=F.selectedLocationKey,nil
for a=1,#c do if c[a].key==t then f=c[a]break end end
if not f and t then F.selectedLocationKey=nil end
a.lastLoc=f
local C=b.InCombat()if h=="qb_list"then
a.CloseClusterPicker()R(a.mapWrap,false)R(s,true)local d=d(F.qbScrollOffset or 0,e(0,#c-v))F.qbScrollOffset=d
local b=#c==0 if a.colHdrs and a._colHdrsShown~=not b then
a._colHdrsShown=not b
for c=1,#a.colHdrs do R(a.colHdrs[c],not b)end
end
if b then r(z)else R(a.reqCard,false)end
local e=a.listScroll and a.listScroll:Update(d,v,#c)and 452 or 464
for b=1,v do
local a,b=a.rows[b],c[d+b]if b then
if a._lastW~=e then a._lastW=e;a:SetWidth(e)end
local c,f,d=Y(b)d=b.key==t local d,e=d and i.cardSelected or i.cardBg,(d or b.qrAvailable)and c or i.stoneBorder
if a._lastBg~=d or a._lastBd~=e then a._lastBg,a._lastBd=d,e;g.PaintBackdrop(a,d,e)end
if a._lastLoc~=b or a._lastCombat~=C then
a.loc,a._lastLoc,a._lastCombat=b,b,C
if a._lastDot~=c then a._lastDot=c;g.SetSolid(a.dot,c)end
T(a.nameTxt,"|cfff8fafc"..k(b.name,22).."|r")T(a.availTxt,o(b))T(a.priceTxt,f..j(b.displayPrice,A(b)).."|r")p(a.actBtn,b,C,g)end
R(a,true)else a.loc,a._lastLoc=nil,nil;R(a,false)end
end
local c,d=#c-(d+v),X()local b=b and""or c>0 and"+"..c.." more (scroll wheel)"or d and"|cffc084fc"..q(d).."|r"or n.totalLocations.." active locations · "..n.qrLocations.." Quick Ride"T(a.footerTxt,b)elseif h=="qb_map"then
R(s,false)R(a.mapWrap,true)if not a.officialMapLoaded and not a.officialMapAttempted then a.officialMapAttempted=true;a.LoadOfficialMap()end
D()if#c==0 then r(z)else R(a.reqCard,false)end
local n,o=a.panX or 0,a.panY or 0
local h=nil
for b=1,u do
local b,c=a.pins[b],x[b]if c then
local k=false
for a=1,#c.locations do if c.locations[a].key==t then k=true;h=c;break end end
local h,j=c.x-n,c.y-o
local n=h>=-28 and h<=l+28 and j>=-28 and j<=m+28 local l=b._lastCluster==c b.cluster=c
if not(l and b._lastIsSel==k and b._lastX==h and b._lastY==j and b:IsShown()==n)then
b._lastCluster,b._lastIsSel=c,k
local m=c.primary
local p,o=Y(m)local f=k and 26 or 22
if b._baseSz~=f then
b._baseSz=f;b:SetSize(f,f)local a=b._hoverT or 0
local c=(f-4)*(1+a*.18)b.icon:SetSize(c,c)if a>0 then b.glow:SetSize(f+14+a*14,f+14+a*14)end
end
local f=k and i.runeLavender or p
if b._lastRingBd~=f then b._lastRingBd=f;g.PaintBackdrop(b.ring,ac,f)end
b._pbgBorder=f
if not b._hoverBdHi and b._lastPbgBd~=f then b._lastPbgBd=f;g.PaintBackdrop(b.pbg,E,f)end
if not l then
local f=ai(m.displayPrice,A(m))local a=o..f.."|r"if b._lastPriceTxt~=a then
b._lastPriceTxt=a;b.ptxt:SetText(a)b.pbg:SetWidth(e(30,d(58,#f*6+12)))end
local a=#c.locations
if b._lastClusterCount~=a then
b._lastClusterCount=a
if a>1 then b.btxt:SetText(tostring(a))end
R(b.bbg,a>1)end
end
if n then
if b._lastX~=h or b._lastY~=j then
if b._lastX~=nil and not l then Q(b)end
b._lastX,b._lastY=h,j;b:ClearAllPoints()b:SetPoint(K,a.canvas,G,h,-j)end
R(b,true)else
Q(b)R(b,false)end
end
else b.cluster,b._lastCluster,b._lastIsSel,b._lastX,b._lastY=nil,nil,nil,nil,nil;Q(b)R(b,false)end
end
local b=#y
if a._lastUnmappedCount~=b then
a._lastUnmappedCount=b
if b>0 then T(a.unmappedBtn.text,"+"..b.." other")end
R(a.unmappedBtn,b>0)end
local b=a.clusterPop
if b and a.clusterPopOpen and h and#h.locations>1 then
local c,d=#h.locations,d(w,#h.locations)local f=c>w
T(b.title,"|cffffd100Pick a destination ("..c..")|r")for a=1,w do
local a,b=b.rows[a],h.locations[a]if b then
local c,h=Y(b)local d=b.key==t local e=d and i.cardSelected or i.cardBg
local f=(d or b.qrAvailable)and c or i.stoneBorder
if a._lastBg~=e or a._lastBd~=f then a._lastBg,a._lastBd=e,f;g.PaintBackdrop(a,e,f)end
if a._lastDot~=c then a._lastDot=c;g.SetSolid(a.dot,c)end
a.loc=b
T(a.nameTxt,(d and"|cffffd100"or"|cfff8fafc")..b.name.."|r")local b=(b.qrAvailable and"QR "or"")..j(b.displayPrice,A(b))T(a.priceTxt,h..b.."|r")R(a,true)else a.loc=nil;R(a,false)end
end
if f then
T(b.moreBtn.text,"+"..c-w.." more in List")b.moreBtn:ClearAllPoints()b.moreBtn:SetPoint(G,b,G,8,-26-d*25)R(b.moreBtn,true)else R(b.moreBtn,false)end
local d=28+d*25+(f and 21 or 4)if b._lastH~=d then b._lastH=d;b:SetHeight(d)end
local c,f=h.x-n,h.y-o
local c=c>l*.5 and(c-264)or(c+18)c=B(c,6,e(6,l-254))local d=B(f-16,28,e(28,m-d-6))if b._lastX~=c or b._lastY~=d then
b._lastX,b._lastY=c,d
b:ClearAllPoints()b:SetPoint(G,a.canvas,G,c,-d)end
R(b,true)else
a.CloseClusterPicker()end
local a=a.strip
if f then
T(a.line1,f.name.." · "..j(f.displayPrice,A(f)))T(a.line2,f.qrAvailable and"|cfffbbf24Quick Ride · "..f.qrCount.." open|r"or"|cff38bdf8"..(f.canBookNormal and"Normal list"or"Unavailable for instant book").."|r")else
local b=X()T(a.line1,#c>0 and"Click a hub pin to select"or"No active locations yet")T(a.line2,b and"|cffc084fc"..q(b).."|r"or#c>0 and""or"Use Request a Ride above")end
a.drvBtn.loc=f
if f then p(a.actBtn,f,C,g)R(a.drvBtn,true)else a.actBtn.loc=nil;af(a.actBtn,"Select pin","subtle",false,g)R(a.drvBtn,false)end
end
return f,n
end