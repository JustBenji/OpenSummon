local _,a=...
local l={rx=0,tx=0,dropped=0}
local b={id="sumunion",label="Summoners Union (SUMUNION)",prefix="SUMUNION",enabledDefault=true,readOnly=false,supportsQuickRide=false,stats=l}
local T,as,M,aN,a0,aO,at,aP=math.floor,math.max,type,pcall,pairs,tostring,table.remove,table.insert
local y,U,aQ,F,o,ag,au,q,f,z=a.Str,a.OptNum,a.Key,a.IsSecret,a.Now,a.PlayerFaction,a.After,a.RegisterEvent,a.IsTestMode,a.IsRestricted
local r,ah,sD,sT,sF,sP,sJ,sG,sL,sR,sW,sO,sC,sN,sNF,F0,T0="SummonersUnion","summonersunion","disabled","test_mode","CHANNEL_FULL","CHANNEL_PASSWORD_REQUEST","YOU_JOINED","YOU_CHANGED","YOU_LEFT","restricted","WHISPER","1~S~off","CHANNEL","number","no_faction",false,true
local a1={WRONG_PASSWORD=600,CHANNEL_PASSWORD_REQUEST=600,CHANNEL_FULL=600,BANNED=600,THROTTLED=30,NOT_ALLOWED_IN_CHANNEL=600,MUTED=300,NO_CHAT_PERMISSION=300,INVALID_NAME=600}
local aD,m,A,av,aw,ai,p,d,h,aj,ak,w,B,N,D,V,x,t,i,G,aE,c,s,g,O,P,C="",F0,-30,-10,-999,0,{},{},F0,0,0,F0,F0,F0,0,F0,F0,F0
local al,aF,W,X,Y,aR,aS,ax,am,E,uo,pr,pq,pt={},{},{},{},{},{},{},{},{},{},{},{},{}
local function H(a)return M(a)=="function"end
local function Z(a)return M(a)=="table"end
local function aa(a)return M(a)=="string"end
local function ab(b,d)if not H(b)then return end local c,a if d~=nil then c,a=aN(b,d)else c,a=aN(b)end return c and not F(a)and a or nil end
local function j()return i and i.IsEnabled(b.id)or F0 end
local function an()return a.Driver and H(a.Driver.IsBroadcasting)and a.Driver.IsBroadcasting()or F0 end
local function e()l.dropped=l.dropped+1 end
local function n()a.Emit("NETWORKS_CHANGED")end
local function k(a)if a and H(a.Cancel)then a.Cancel()end end
local function aG(a)return a:match("^%s*(.-)%s*$")or""end
local function u()return a.GetChannelIdByName(r)end
local function ao(b,c)return a.Block and a.Block.IsBlocked(b,c or"any")or F0 end
local function aH(a)return aG(y(a,""):gsub("^%d+%.%s*","")):lower()end
local function ac(b)local a=aQ(b)return a~=""and(a:gsub("%s+","-"):gsub("%-$",""))or""end
local function Q(c,b)local a=y(c,"")if a==""then return""end a=aG(a:gsub("\226\128[\152\153]","'"):gsub("\226\128[\147\148]","-"):gsub("[~|^]"," "):gsub("[^\32-\126]"," "):gsub("%s+"," "))return b and#a>b and aG(a:sub(1,b))or a end
local function ad()return ab((Z(C_AddOns)and C_AddOns.IsAddOnLoaded)or IsAddOnLoaded,"TheSummonersUnion")==T0 end
local function ap()if not f()and not ad()and u()>0 then a.LeaveChan(r)end end
local function ay()a.HideAddonChannel(r)end
local aT=a.HidePwd
local function ae(c,e,d)local a={}for f=1,#c do local b=c[f]if d>=b and d-b<e then a[#a+1]=b end end return a end
local aI={}
local function aJ(a)aI[a]=nil return{}end
local function I(a,h,k,l,i)if a[h]==nil then local d=(aI[a]or 0)+1 if d>=250 then local b,e,f=0 for j,g in a0(a)do local c=Z(g)and g.ts or g if M(c)~=sN or i<c or i-c>=l then a[j]=nil else b=b+1 if not f or c<f then f,e=c,j end end end if b>=250 and e then a[e]=nil b=b-1 end d=b+1 end aI[a]=d end a[h]=k end
local function a6(m,k,t,n)local x=m[k]if x and t>=x and t-x<(n or 1800)then return 1 end m[k]=nil end
local function aU(c)local b=a.CleanName(c)if b==""then return"",""end if b:find("-",1,T0)and H(a.CompactTarget)then local d=a.CompactTarget(b)if d~=""then b=d end end return b,ac(c)end
local function J()w,B,O,P=F0,F0,k(O),k(P)end
local function R()D,V,x,C=0,F0,F0 end
local function rP()aj,ak=0,0 end
b.ClearRefusal,b.ActiveChannelName,b.ResetReachProofs=R,function()return r end,rP
function b.NeedsManualJoin()return x==T0 and u()<=0 end
local function aV()if V then return T0,C or sF end if D>0 then if o()<D then return T0,C or"refused"end D,C=0 end return F0 end
local function aW()return(a.AreServerChannelsReady and a.AreServerChannelsReady())or F0 end
local K,v,S,aq
local function aX()if B then B,N,O,P=F0,T0,k(O),k(P)if K()>0 then n()end end end
local function aK(b)V,C,D=T0,sF,o()+600 if b then a.NoteChannelCapHit()end n()end
K=function()
if f()or not j()then J()return 0,sD end
local c=ag()if c~="A"and c~="H"then w=T0 return 0,sNF end
aq()local d=u()if d>0 then J()R()N=T0 ay()return d end
if x then return 0,"manual_join"end
local g,h=aV()if g then return 0,h end
if B or(not N and not aW())then w,B=T0,T0 if not O then O=au(8,function()O=nil aX()end)end return 0,"login_deferred"end
local i,e=a.PlayerInInstance()if z()or(i and(e=="pvp"or e=="arena"))then w=T0 return 0,sR end
local b,k=a.JoinChan(r)if b and b>0 then J()R()N=T0 ay()return b end
if k=="channel_cap"then aK(F0)return 0,"channel_cap"end
w=T0 return 0
end
local function aL(c,d,g,e)
if not aa(c)or#c==0 or#c>255 or not(d=="CHANNEL"and(c=="1~S~off"or c:sub(1,7)=="1~S~on~")or(d=="WHISPER"and(c=="1~S~ok"or c:sub(1,8)=="1~S~req~")))then return false,"wire_blocked"end
local f,h=a.SendAddonMsg(b.prefix,c,d,g)
if f then av,p[#p+1],l.tx=e,e,l.tx+1 end
return f,h
end
local function ar()if ad()then return 8,1.5 end return 19,1.2 end
local function L(b)if not s then local _,c=ar()s=au(as(0.05,a.Num(b,c)),function()s=nil S()end)end end
local function aY(b,c,e,f)for a=1,#d do if d[a].k==b then d[a].m,d[a].t,d[a].tr,d[a].rid=c,e,0,f return T0 end end if#d>=12 then return F0 end d[#d+1]={k=b,m=c,t=e,tr=0,rid=f}return T0 end
function b.CancelPendingOk(g,h)local a=ac(g==b and h or g)if a==""then return F0 end local i,c="ok:"..a,F0 for e=#d,1,-1 do if d[e].k==i then local f=d[e].rid if f and f~=""then X[f]=nil end at(d,e)c=T0 end end if c then Y[a]=nil end return c end
function b.CancelPendingReq(e,g)local a=ac(e==b and g or e)if a==""then return F0 end local h,c="req:"..a,F0 for f=#d,1,-1 do if d[f].k==h then at(d,f)c=T0 end end W[a]=nil if c then aF[a]=nil end return c end
S=function()
s=k(s)if f()then d,h,c={},F0 return 0 end
if not j()then d={}end
if c and c.on and(not j()or not an())then c=nil end
if#d==0 and not c then if h then h=F0 ap()end return 0 end
if z()then L(1)return 0 end
local e,n,g=o(),ar()p=ae(p,60,e)if#p>=n then L(as(0.5,p[1]+60-e))return 0 end
if e-av<g then L(g-(e-av))return 0 end
local b,a=#d>0 if b then a=at(d,1)else a,c=c end
local q,i=b and sW or sC,b and a.t or u()if not b and i<=0 then h=F0 return 0 end
local r,l=aL(a.m,q,i,e)
if r then if not b and a.on then m,G,A,aE,aw,ai=T0,a.m,e,a.m,e,1 end if#d>0 or c then L(g)elseif h and(b or not a.on)then h=F0 ap()end return 1
elseif l=="throttle"then av=e+2 if a.tr<2 then a.tr=a.tr+1 if b then aP(d,1,a)elseif not c then c=a end end if#d>0 or c then L(2+g)elseif h then h=F0 ap()end
elseif l==sR then if b then aP(d,1,a)elseif not c then c=a end L(1)
elseif b and(#d>0 or c)then L(0.05)
elseif not b and not a.on and h then h=F0 ap()end
return 0
end
local function az(b,d)
g=k(g)local e=c~=nil and not c.on
if not m then if not e then c=nil end if d then if e and not b then if not ad()then h=T0 end local _,j=ar()L(j)else h=F0 ap()end end return F0,"not_listed"end
local a=o()m,A,G,c=F0,a
if f()then h=F0 return T0,sT end
local i=u()if i<=0 then h=F0 return F0,"no_channel"end
if b then local l=ar()p=ae(p,60,a)if z()or#p>=l then return F0,z()and sR or"tx_cap"end local j,n=aL(sO,sC,i,a)return j,j and 1 or n end
c={m=sO,on=F0,tr=0}if d and not ad()then h=T0 end return T0,S()
end
aq=function()local a=ag()if aD~=a then local e=aD~=""aD=a if e then m,aw,ai,d,h,t,pq,g,s,pt,G,aE,c=F0,-999,0,{},F0,F0,{},k(g),k(s),k(pt)W,E,uo,pr=aJ(W),aJ(E),aJ(uo),aJ(pr)rP()if i and H(i.ClearAdapterSightings)then i.ClearAdapterSightings(b.id)end end end end
function b.ClearPending()d,h,pq,s,g,pt,c={},F0,{},k(s),k(g),k(pt)J()end
function b:Init(c)i=c a.RegisterPrefix(b.prefix)end
function b:SetEnabled(e)if e then a.RegisterPrefix(b.prefix)a.CancelPendingLeave(r)h,t=F0,F0 if c and not c.on then c=nil end R()K()if an()and u()>0 then v()end else J()d,t,pq,pt,E,uo,pr={},F0,{},k(pt),aJ(E),aJ(uo),aJ(pr)rP()az(F0,T0)end end
local function aA(a)if not g then g=au(as(0.1,a),function()g=nil v()end)end end
function b:BroadcastShift(d)
if not j()then return F0,sD end
if f()then return T0,sT end
aq()if t then return F0,"tsu_conflict"end
if not Z(d)then return F0,"invalid"end
if d.warlockOpen==F0 then g=k(g)if c and c.on then c=nil end if m then az(F0,F0)end return F0,"warlock_disabled"end
local r,u,n=ag(),a.PlayerClassAndLevel()local h=d.price
local e=not F(h)and(M(h)==sN or aa(h)and h:find("^%d+$"))and U(h)or nil
local p,s=y(d.state,""):lower(),U(d.seats)
local b=(r~="A"and r~="H")and sNF or(u~="WARLOCK"or n<20 or n>100)and"ineligible"or(not e or e~=T(e)or e<0 or e>99990000)and"price_out_of_range"or p~="open"and"not_open"or(s~=nil and T(s)<=0)and"full"or(a.InCombat()or z()or a.PlayerIsAFK()or a.PlayerInInstance()or ab(IsInRaid))and"paused"
local l=not b and Q(d.dest,48)or""
if not b and l==""then l=Q(ab(GetRealZoneText),48)end
if not b and l==""then b="no_zone"end
local i=o()
if b then g=k(g)if c and c.on then c=nil end if not m then return F0,b end if p~="offline"and z()then return F0,b end if p=="offline"or i-A>=30 then az(F0,F0)else aA(30-i+A)end return F0,b end
local v,w=K()if v<=0 then return F0,w or"no_channel"end
local q="1~S~on~"..aO(T(e)).."~"..aO(n).."~"..l.."~"..Q(d.note,40)
if m and q==G and i-A<300 then g=k(g)return T0,0 end
if not m and c and c.on and c.m==q then return T0,0 end
if i-A<30 then aA(30-i+A)return T0,0 end
g,c=k(g),{m=q,on=T0,tr=0}return T0,S()
end
v=function()if not f()and j()and an()and a.Driver and H(a.Driver.GetShift)then local d=a.Driver.GetShift()if Z(d)and(d.warlockOpen~=F0 or m or(c and c.on))then b:BroadcastShift(d)end end end
function b:CloseShift()for b=#d,1,-1 do local a=d[b]if a and a.k:sub(1,3)=="ok:"then if a.rid and a.rid~=""then X[a.rid]=nil end Y[a.k:sub(4)]=nil at(d,b)end end return az(F0,F0)end
function b:BroadcastBounty()return F0,"unsupported"end
function b:Ping()if f()then return F0,sT end if not j()then return F0,sD end if not x and not z()then K()end return F0,"passive"end
function b:SendRequest(g,b)
if not j()then return F0,sD end
if f()then return T0,sT end
if not Z(b)then return F0,"invalid"end
if b.isQuickRide then return F0,"no_quickride"end
local h=ag()if h~="A"and h~="H"then return F0,sNF end
local i,d=aU(g)if i==""or d==""then return F0,"target"end
if a.IsSelf(g)then return F0,"self"end
local c,e=o(),aF[d]if e and c>=e.ts and c-e.ts<120 then local k=b.id~=nil and e.id==b.id return k,k and"dedup_resend"or"cooldown"end
al=ae(al,600,c)if#al>=5 then return F0,"rate_limit"end
local l=aa(b.fromZone)and b.fromZone~=""and b.fromZone or ab(GetRealZoneText)
if not aY("req:"..d,"1~S~req~"..Q(l,48),i)then return F0,"queue_full"end
I(aF,d,{id=b.id,ts=c},120,c)I(W,d,{id=b.id,price=U(b.price),ts=c},600,c)I(pr,d,c,1800,c)al[#al+1]=c return T0,S()
end
function b:SendAccept(e,g)
if not j()then return F0,sD end
if f()then return T0,sT end
if t then return F0,"tsu_conflict"end
local d,c=aU(e)if d==""or c==""then return F0,"target"end
local a,b=o(),y(g,"")if(b~=""and X[b]and a>=X[b]and a-X[b]<300)or(Y[c]and a>=Y[c]and a-Y[c]<5)then return T0,"dedup_ok"end
if not aY("ok:"..c,"1~S~ok",d,b)then return F0,"queue_full"end
if b~=""then I(X,b,a,300,a)end I(Y,c,a,60,a)return T0,S()
end
local function af()return T0,"noop"end
b.SendDecline,b.SendCancel,b.SendQueuePos,b.SendStage,b.SendLanded,b.SendSummonAccepted=af,af,af,af,af,af
function b:Stats()return{rx=l.rx,tx=l.tx,dropped=l.dropped,seen=i and i.GetSightingCount(b.id)or 0,channel=r}end
function b.ReachFacts()local a,b,d=j(),aV()local c=a and u()>0 return{enabled=a,channel=r,joined=c,needsManualJoin=a and x and not c,refusedReason=a and b and d or nil,refusedUntil=a and b and D or 0,channelCapHit=a and V,loginDeferred=a and B,loginSettled=N,tsuLoaded=ad(),tsuConflict=a and t,lastOwnEchoAt=aj,lastOtherHeardAt=ak}end
local function aM(b,a)local c=b and aj or ak local d=c<=0 or a-c>(b and 600 or 300)if d or a-c>=10 then if b then aj=a else ak=a end end if d then n()end end
local function a2(c,b)local a=aR[c]if a then if a.mu>0 then if b<a.mu then return T0 end a.mu,a.st,a.n,a.ts=0,b,1,b return F0 end if b<a.st or b-a.st>=60 then a.st,a.n,a.ts=b,1,b else a.n,a.ts=a.n+1,b if a.n>60 then a.mu=b+300 return T0 end end return F0 end I(aR,c,{st=b,n=1,mu=0,ts=b},300,b)return F0 end
local function aZ(e,c,a)local b=aS[e]if not b then I(aS,e,{w={a},on=c and a or-999,off=c and-999 or a,ts=a},60,a)return T0 end local d=c and b.on or b.off if d>-900 and a>=d and a-d<5 then return F0 end b.w=ae(b.w,60,a)if#b.w>=4 then return F0 end b.w[#b.w+1],b.ts=a,a if c then b.on=a else b.off=a end return T0 end
local function a8()pt=nil if not j()or f()or z()then return end local w=o()while#pq>0 do local x=at(pq,1)local k,t=x[1],x[2]if a6(E,k,w,720)and not W[k]and not a6(pr,k,w)and not a.IsOtherRuleset(t)then I(pr,k,w,1800,w)a.SendAddonMsg("OPENSUM","T~1~aaaaaa",sW,t)pt=#pq>0 and au(2,a8)or nil return end end end
local function a7(p,s,h)if f()or z()or(a.PlayerRealm()~=""and a.DetectRuleset()=="")or a6(pr,p,h)or#pq>=20 then return end for n=1,#pq do if pq[n][1]==p then return end end local t=aU(s)if t~=""then pq[#pq+1]={p,t}pt=pt or au(1,a8)end end
local function a9(c)local d=ac(c)if d==""then return end local w,t=E[d],o()E[d],W[d],aF[d]=nil i.RemoveDriver(b.id,c)if w or a6(pr,d,t)then I(uo,d,t,1800,t)if w and t>=w and t-w<=720 then a.NoteOtherRuleset(c)end end end
function b.HandleMessage(d,N,O,K)
if f()or not j()then return end
if F(d)or F(N)or F(O)or not aa(d)then return e()end
if#d==0 or#d>255 then if#d>0 then e()end return end
local L=ag()if L~="A"and L~="H"then return e()end
aq()
local s=a.FullName(O)local q,p=a.CleanName(s),ac(s)
if q==""or p==""then return e()end
local B=y(N,""):upper()local w=B=="CHANNEL"
if w and(not K or F(K)or aH(K)~=ah)then return e()end
local h=o()
if a.IsSelf(s)then
if w then aM(true,h)end
if ad()then
if d:sub(1,7)=="1~S~on~"then
if w and aE==d and ai>0 and h>=aw and h-aw<=10 then ai=ai-1
else m,G,g=false,nil,k(g)if c and c.on then c=nil end if not t then t=true n()end end
elseif d==sO then
if t and not m then t=false if w then v()else aA(4)end n()
elseif w and m then m,G=false,nil aA(as(1,30-h+A))end
end
end
return
end
if d:sub(1,4)~="1~S~"then return end
if not w and B~=sW then return end
local P=ao(s,"any")
if P then
if w and d==sO then E[p]=nil i.RemoveDriver(b.id,q)return end
if ao(s,"driver")and ao(s,"rider")then return e()end
if ao(s,"rider")and B==sW and(d=="1~S~req"or d:sub(1,8)=="1~S~req~")then return e()end
if ao(s,"driver")and(d=="1~S~ok"or d:sub(1,7)=="1~S~on~")then return e()end
end
if a2(p,h)then return e()end
local x=a.Split(d,"~")local J=x[3]
if B==sW and(J=="req"or d=="1~S~ok")then uo[p]=nil I(pr,p,h,1800,h)a.ClearOtherRuleset(s)end
if J=="on"then
if not w then return e()end
local C,D=x[4],x[5]
if not aa(C)or#C<1 or#C>8 or not C:find("^%d+$")or not aa(D)or#D<2 or#D>3 or not D:find("^%d+$")then return e()end
local u,z=U(C),U(D)
if not u or u<0 or u>99990000 or u~=T(u)or not z or z<20 or z>100 or z~=T(z)then return e()end
local M=Q(x[6],48)if M==""then return e()end
if not P then aM(false,h)end
if a.IsOtherRuleset(s)or a6(uo,p,h)then return end
if not aZ(p,true,h)then return e()end
l.rx=l.rx+1 I(E,p,h,720,h)
if a.NoteChanAct then a.NoteChanAct(b.id,r,"d",p)end
if i.ReportDriver(b.id,{name=q,rawName=s,dest=M,destWire=M,mapID=0,x=0,y=0,price=u,state="open",queue=0,faction=L,note=Q(x[7],40),quickRide=false,driverClass="WARLOCK",driverLevel=z,readOnly=false})then a7(p,s,h)end
elseif J=="off"then
if not w or d~=sO then return e()end
aM(false,h)
if not aZ(p,false,h)then return e()end
l.rx=l.rx+1 E[p]=nil i.RemoveDriver(b.id,q)
elseif J=="req"then
if B~=sW or t or not an()or a.Driver.state~="open"then return e()end
local R,D=a.PlayerClassAndLevel()
local sh=H(a.Driver.GetShift)and a.Driver.GetShift()or nil
if Z(sh)and sh.warlockOpen==false then return e()end
local u=U(Z(sh)and sh.price or nil)
if R~="WARLOCK"or D<20 or D>100 or not u or u~=T(u)or u<0 or u>99990000 then return e()end
local M,C=false,a.Driver.queue
if Z(C)then for S=1,#C do local z=C[S]if z and ac(z.rawRider or z.rider or z.key)==p then M=true break end end end
if ax[p]and h>=ax[p]and h-ax[p]<(M and 120 or 30)then return e()end
am=ae(am,300,h)if#am>=6 then return e()end
I(ax,p,h,300,h)am[#am+1]=h l.rx=l.rx+1
if a.NoteChanAct then a.NoteChanAct(b.id,r,"r",p)end
i.OnIncomingRequest(b.id,{id=a.NewId(),rider=q,rawRider=s,dest="",price=u,note=Q(x[4],48),isQuickRide=false})
elseif J=="ok"then
if B~=sW or d~="1~S~ok"then return e()end
local u=a.Rider and a.Rider.active
if not Z(u)or u.adapterId~=b.id or u.status~="requested"or u.isQuickRide or ac(u.rawDriver or u.driver or u.driverKey)~=p then return e()end
local z=W[p]W[p]=nil
local C=aQ(q)==u.driverKey and q or u.driver or q
l.rx=l.rx+1
if z and z.id==u.id then i.OnRideEvent(b.id,{kind="A",id=z.id,from=C,price=z.price,eta=0})
else i.OnRideEvent(b.id,{kind="A",from=C,eta=0})end
else return e()end
end
q("CHAT_MSG_ADDON",function(_,c,d,e,g,_,_,h,i)if not f()and y(c,"")==b.prefix then b.HandleMessage(d,e,g,a.ResolveAddonChan(h,i))end end)
local function aB()if f()or not j()or x then return F0 end if B then if aW()and not P then P=au(2,function()P=nil aX()end)end return F0 end if w and K()>0 then n()return T0 end return F0 end
q(sP,function(_,a)if not f()and j()and aH(a)==ah then aT()C,D=sP,o()+600 n()end end)
q("CHAT_MSG_CHANNEL_NOTICE",function(_,p,_,_,q,_,_,_,_,i)
if f()or not j()then return end
local d=y(p,""):upper()local e=a1[d]if not e and d~=sJ and d~=sG and d~=sL then return end
local h=aH(y(i,"")~=""and i or q)
if d==sL and h~=ah and V and not x then R()w=T0 if not aB()then n()end end
if(d==sJ or d==sG)and(B or w)and h~=ah then aB()end
if h~=ah then return end
if e then if d=="WRONG_PASSWORD"or d==sP then aT()end if d==sF then local l=a.GetChannelSlotStats()if l and l.full then aK(T0)else C,D=d,o()+e n()end else C,D=d,o()+e if d=="THROTTLED"then w=T0 end n()end return end
if d==sJ or d==sG then J()R()N=T0 ay()if d==sJ then v()end n()
elseif d==sL then local oL=a.WasRecentOwnLeave(r,2)if not oL then J()x=T0 end if not oL or u()<=0 then m,g,G=F0,k(g)if c and c.on then c=nil end rP()if oL then K()end end n()end
end)
q("CHANNEL_UI_UPDATE",function()if f()or not j()then return end if u()>0 then if B or w or x or C or V then J()R()N=T0 ay()v()n()end elseif m or aj>0 or ak>0 then n()end end)
q("CHAT_MSG_SYSTEM",function(_,e)if f()or not j()or F(e)then return end local d=y(e,"")if d==""then return end if a.IsChannelCapMessage(d)and not x and u()<=0 then aK(T0)return end local c=a.MatchPlayerNotFound(d)if c and i then a9(c)end end)
a.On("DRIVER_UNREACHABLE",function(c)if j()and i then a9(c)end end)
local function a3()if not f()and not z()then aB()v()S()if#pq>0 and not pt then pt=au(1,a8)end end end
local function a4()aq()aB()v()end
q("PLAYER_REGEN_ENABLED",a3)q("ADDON_RESTRICTION_STATE_CHANGED",a3)
q("ZONE_CHANGED_NEW_AREA",a4)q("PLAYER_ENTERING_WORLD",a4)
q("GROUP_ROSTER_UPDATE",v)q("PLAYER_REGEN_DISABLED",v)q("PLAYER_LEVEL_UP",v)
q("PLAYER_FLAGS_CHANGED",function(_,a)if a==nil or(not F(a)and a=="player")then v()end end)
q("PLAYER_LOGIN",function()if not f()and j()then K()end end)
q("PLAYER_LOGOUT",function()if f()then return end if m then az(T0,F0)elseif c and not c.on then h,s,c=F0,k(s)local a,b,d=u(),o(),ar()if a>0 and not z()then p=ae(p,60,b)if#p<d then aL(sO,sC,a,b)end end end end)
a.On("TESTMODE_CHANGED",function()if f()then b.ClearPending()end end)
a.Every(30,function()if not f()and j()and m and an()and o()-A>=300 then v()end end)
a.AdapterHost.Register(b)
