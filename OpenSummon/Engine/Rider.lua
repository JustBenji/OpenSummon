local _,OS=...
local _a={}
OS.Rider=_a
local _t,_m,FS,Str,Num,San,FM,Tr=OS.AdapterHost,OS.Places,OS.FairSort,OS.Str,OS.Num,OS.Sanitize,OS.FormatMoney,OS.TruncUtf8
local Key,_ao,_aE,_P,_k,_B=OS.Key,OS.CleanName,OS.FullName,OS.IsSecret,OS.EnsureDB,OS.RegisterEvent
local floor,max,min=math.floor,math.max,math.min
local _O,_aw,_W,_X=600,8,40,150
local _E,_L,_ax,_w=3,6,5,90
local _U,_ac,_az=600,180,16
local _af,_ag,_R=5000,500000,10000
local _N,_ae,_J,_ai=1800,300,60,6
local SR={queued=1,accepted=2,invited=3,ingroup=4,summoning=5,portal=6,summon_accepted=7,arrived=8,paid=9,done=10}
_a.STAGE_RANK=SR
_a.active,_a.pendingInviteFrom,_a.pendingSummon,_a.pendingSummonFrom=nil,nil,false,nil
local _ah,_x,_av,_V,qb,_v,_u=nil,nil,nil,nil,nil,nil,nil
local _S,_z=false,{}
local tr={open=false,partner=nil,isPeer=false,wOver=false,wStr=false,offered=0,closedAt=0}
local _ap={["aq20"]="aq",["aq40"]="aq",["molten core"]="brm",["blackwing lair"]="brm",["blackrock depths"]="brm",["blackrock spire"]="brm"}
local function RDb()return OS.db and OS.db.rider end
local function _j(f)return type(f)=="function"end
local function _i(t)return type(t)=="table"end
local function _aj(s)return type(s)=="string"end
local function _b(s)OS.Print(s)end
local function _T()return OS.IsRestricted()end
local function _at()return OS.InCombat()end
local function _Q()return OS.IsTestMode()end
local function Now()return OS.Now()end
local function _H()return OS.Epoch()end
local function _l()OS.Emit("RIDER_CHANGED")end
local function _Z()OS.Emit("DRIVERS_CHANGED")end
local function _g(v,cap)
local n=max(0,floor(Num(v,0)))
return(cap and n>cap)and cap or n
end
local function _s(s)return SR[Str(s,""):lower()]or 0 end
local function _aB(fn,...)
if not _j(fn)then return false end
local ok,r=pcall(fn,...)
return(ok and not _P(r)and r)and true or false
end
local function _F()return _aB(IsInGroup)end
local function _r()return _aB(IsInRaid)end
local function _aD()
if _j(GetRealZoneText)then local ok,z=pcall(GetRealZoneText);if ok then return Str(z,"")end end
return""
end
local function _am()
if _j(GetSubZoneText)then local ok,z=pcall(GetSubZoneText);if ok then return Str(z,"")end end
return""
end
local function _aA()
local n=40
if _j(GetNumGroupMembers)then
local ok,c=pcall(GetNumGroupMembers)
if ok and not _P(c)and type(c)=="number"and c>0 and c<=40 then n=floor(c)end
end
return n
end
local function _ar(k)return(k:gsub("%-+$",""))end
local function _an(k1,k2)
if not k1 or not k2 or k1==""or k2==""then return false end
if k1==k2 then return true end
local a,b=_ar(k1),_ar(k2)
if a==""or b==""then return false end
if a==b then return true end
if OS.PlayerRealm()==""or a:find(" ",1,true)or b:find(" ",1,true)then
return a:gsub("%s+","-")==b:gsub("%s+","-")
end
return false
end
local function _as(pfx,cnt,key)
for i=1,cnt do
local tok=pfx..i
local k=OS.UnitFullNameKey(tok)
if k and _an(k,key)then return tok end
end
end
local function _C(key)
if not key or key==""then return nil end
if _r()then local t=_as("raid",_aA(),key);if t then return t end end
return _as("party",4,key)
end
local function _ad()
local p,r=Key(OS.PlayerName()),OS.PlayerRealm():lower()
return(p==""and"default"or p).."@"..r
end
local function _al()
local fn=(_i(C_SummonInfo)and C_SummonInfo.GetSummonConfirmTimeLeft)or GetSummonConfirmTimeLeft
if not _j(fn)then return nil end
local ok,t=pcall(fn)
return(ok and not _P(t)and type(t)=="number")and t or nil
end
local function _aq()
local fn=(_i(C_SummonInfo)and C_SummonInfo.GetSummonConfirmSummoner)or GetSummonConfirmSummoner
if not _j(fn)then return nil end
local ok,nm=pcall(fn)
return(ok and not _P(nm)and _aj(nm)and nm~="")and _ao(nm)or nil
end
local function _p()_a.pendingSummon,_a.pendingSummonFrom=false,nil end
local function _Y()
local a=_a.active
if not a or a.stage=="done"or a.arrivalSent or(_s(a.stage)>=SR.summon_accepted and a.stage~="paid")then return false end
local tl=_al()
if tl and tl>0 then _a.pendingSummon,_a.pendingSummonFrom=true,_aq()or a.driver;return true end
return false
end
local function _q(clrTr)
_a.pendingInviteFrom=nil;_p()
if clrTr then tr.isPeer,tr.offered=false,0 end
end
local function _ay(t)if t and _j(t.Cancel)then t.Cancel()end;return nil end
local function _aa()_ah=_ay(_ah)end
local function _n()_av=_ay(_av)end
local function _A()_V=_ay(_V)end
local function _e()_u=_ay(_u);_v=nil end
local function _f()_aa();_A();_x=_ay(_x)end
local _K,_y,_o,_D,_I,_d,_M,_c,_h
local function _ab(t,k)local v=t[k];if v~=nil then return v end;local a=OS.AltRealmlessKey(k);return a and t[a]or nil end
local function _aC(t,k)
local c=false
if t[k]~=nil then t[k],c=nil,true end
local a=OS.AltRealmlessKey(k);if a and t[a]~=nil then t[a],c=nil,true end;return c
end
local function _ak(t)local su=_t and _t.Get("sumunion");return(su and _j(su.CancelPendingReq)and su.CancelPendingReq(t))and true or false end
local function _au(nowE)
_k()
local tbl=RDb().freeCooldown
if not _i(tbl)then tbl={};RDb().freeCooldown=tbl;return tbl,nil end
local soon=nil
for k,exp in pairs(tbl)do
local e=_g(exp)
if e<=nowE then tbl[k]=nil elseif not soon or e<soon then soon=e end
end
return tbl,soon
end
local function IsSu(a)return a~=nil and a.adapterId=="sumunion"end
local function FreeLbl(a)return(a and(a.isQuickRide or a.adapterId=="sumunion"or a.adapterId=="wyft"or a.gifted))and"Free"or nil end
_a.PriceZeroLabel=FreeLbl
local function CanQr(d)
if not d or d.quickRide~=true then return false end
if d.adapterId=="native"then return true end
if _i(d.sources)then for i=1,#d.sources do if d.sources[i]=="native"then return true end end end
return false
end
local function IsFreeQr(a)return a~=nil and a.isQuickRide==true and _g(a.price)==0 end
local function SetFreeCd(a)
if not IsFreeQr(a)or not a.driverKey or a.driverKey==""then return end
_k()
if not _i(RDb().freeCooldown)then RDb().freeCooldown={}end
RDb().freeCooldown[a.driverKey]=_H()+_U
_D()
end
local function ClearFreeCd(a)
if not a or not a.driverKey or a.driverKey==""then return end
local t=OS.db and OS.db.rider and RDb().freeCooldown
if _i(t)and _aC(t,a.driverKey)then _D()end
end
local function FreeExhausted(destOrKey)
_D()
local _,dk=_m.Normalize(destOrKey)
if dk~=""then
local list=_a.GetQuickBookLocations()
for i=1,#list do
local loc=list[i]
if loc.key==dk then
if loc.qrAvailable and not loc.qrIsFree and loc.qrPrice and loc.qrPrice>0 then
_b("Free Quick Ride unavailable — paid Quick Ride is "..FM(loc.qrPrice).." (click again to book)")
end
break
end
end
end
_Z()
end
local function SendCancelRec(a)
if not a or not a.id or not a.driverKey or IsSu(a)then return end
local tgt=a.rawDriver or a.driver
local ok=_t.SendCancel(a.adapterId,tgt,a.id)and true or false
local now,cnt,oldId,oldTs=Now(),0,nil,nil
for id,rc in pairs(_z)do
if(now-rc.ts)>_ac then _z[id]=nil
else cnt=cnt+1;if not oldTs or rc.ts<oldTs then oldId,oldTs=id,rc.ts end end
end
if cnt>=_az and oldId and not _z[a.id]then _z[oldId]=nil end
_z[a.id]={id=a.id,adapterId=a.adapterId,target=tgt,driverKey=a.driverKey,sent=ok,retries=0,lastRetryAt=ok and now or 0,ts=now}
end
local function RetryCancel(rc,now)
if _t.SendCancel(rc.adapterId,rc.target,rc.id)then rc.sent,rc.retries,rc.lastRetryAt=true,rc.retries+1,now end
end
local function FailActive(a,fo,wp,hs)
local wf,dest=IsFreeQr(a),a.dest
if IsSu(a)then _ak(a.rawDriver or a.driver)end
SetFreeCd(a);_f();_n();_e()
_a.active=nil;_q(true);_d()
if wp then _M(wp,hs)end
_l()
if fo and qb then
if wp and(_F()or _r())then
if not _Q()and(OS.db and OS.db.rider and RDb().autoLeaveOnCancel)then
_v={wasFree=wf,dest=dest}
_u=OS.After(2,function()
local pf=_v;_v,_u=nil,nil
if not pf or _a.active or not qb then return end
if not(_F()or _r())then _K()else qb=nil;if pf.wasFree then FreeExhausted(pf.dest)end end
end)
else qb=nil;if wf then FreeExhausted(dest)end end
else _K()end
else
if not fo then qb=nil end
if wf then FreeExhausted(dest)end
end
end
local function CopyActive(a)
local crew={}
if _i(a.crewKeys)then for k,v in pairs(a.crewKeys)do if v then crew[k]=true end end end
return{
id=a.id,driver=a.driver,rawDriver=a.rawDriver or a.driver,driverKey=a.driverKey,adapterId=a.adapterId,
dest=a.dest,destMapID=_g(a.destMapID),price=a.price,requestedPrice=a.requestedPrice or a.price,maxPrice=a.maxPrice,
priceVerified=a.priceVerified and true or false,paid=a.paid and true or false,status=a.status,stage=a.stage,
queuePos=a.queuePos or 0,eta=a.eta or 0,epochTs=a.epochTs or _H(),acceptedAt=OS.OptNum(a.acceptedAt),
expiresAt=_H()+_O,resent=a.resent and true or false,arrivalSent=a.arrivalSent and true or false,
_arrivedLocal=a._arrivedLocal and true or nil,_needLanded=a._needLanded and true or nil,
_needSummonAcc=a._needSummonAcc and true or nil,_testMode=a._testMode and true or nil,
fromZone=a.fromZone or"",fromSubZone=a.fromSubZone or"",payee=a.payee,thanked=a.thanked and true or false,
isQuickRide=a.isQuickRide and true or false,freePromised=a.freePromised and true or false,
gifted=a.gifted and true or false,startedInGroup=a.startedInGroup and true or false,_recorded=a._recorded and true or false,crewKeys=crew,
}
end
_d=function()
_k();if not _i(RDb().activeByChar)then RDb().activeByChar={}end
local ck=_ad()
if _a.active then _a.active.expiresAt=_H()+_O;RDb().activeByChar[ck]=CopyActive(_a.active)else RDb().activeByChar[ck]=nil end
end
function _a.RestoreActive()
_k();if not _i(RDb().activeByChar)then RDb().activeByChar={};return nil end
local nowE=_H()
for k,e in pairs(RDb().activeByChar)do if not _i(e)or nowE>Num(e.expiresAt,0)or e.stage=="done"then RDb().activeByChar[k]=nil end end
local sv=RDb().activeByChar[_ad()]
if _i(sv)and sv.id and sv.driverKey then
local lim=sv.isQuickRide and _L or(_g(sv.queuePos)>0 and _X or _W)
local el,acc=max(0,nowE-Num(sv.epochTs,nowE)),(sv.priceVerified or _s(sv.stage)>=SR.ingroup)
if sv.status=="requested"and not acc and el>lim then RDb().activeByChar[_ad()]=nil;return nil end
local r=CopyActive(sv);r.expiresAt=Num(sv.expiresAt,nowE+_O)
if r.status=="requested"and acc then r.status="accepted"end
_f();_a.active=r;_h(r)
if r.status=="requested"or(IsSu(r)and _s(r.stage)<SR.ingroup and not _c(r))then
local accAt=IsSu(r)and r.status=="accepted"and OS.OptNum(r.acceptedAt)or nil
local rem=IsSu(r)and r.status=="accepted"and(accAt and(65-max(0,nowE-accAt))or(65-el))or(lim-el)
_y(r.id,max(1,rem),r.isQuickRide)
end
_Y()
if IsFreeQr(r)and r.status=="accepted"and not r.arrivalSent and _s(r.stage)<SR.summon_accepted and not _a.pendingSummon then
_o(r.id,max(1,_w-max(0,nowE-(OS.OptNum(r.acceptedAt)or Num(r.epochTs,nowE)))))
end
_l();return _a.active
end
return nil
end
local function QualifyDriverRealm(a,raw)
local s=_aE(raw)
if s==""or s:find("-",1,true)then return s end
local rlm=a and _aE(a.rawDriver or""):match("^.-%-(.+)$")or nil
return(rlm and rlm~="")and(s.."-"..rlm)or s
end
local function AddCrewKey(a,raw)
if not a or not raw then return end
local k=Key(QualifyDriverRealm(a,raw))
if k==""or k==a.driverKey then return end
if not _i(a.crewKeys)then a.crewKeys={}end
if a.crewKeys[k]then return end
local n=0;for _ in pairs(a.crewKeys)do n=n+1 end
if n<6 then a.crewKeys[k]=true end
end
local function IsPeer(a,nm)
if not a then return false end
local k=Key(nm)
if k==""then return false end
if _an(k,a.driverKey)then return true end
if _i(a.crewKeys)then
if a.crewKeys[k]then return true end
for ck,on in pairs(a.crewKeys)do if on and _an(k,ck)then return true end end
end
return false
end
local function ScanPeers(a,pfx,cnt)
for i=1,cnt do
local _,full=OS.UnitFullNameKey(pfx..i)
if full and IsPeer(a,full)then return true end
end
return false
end
_c=function(a)
if not a or not(_F()or _r())then return false end
if _r()and ScanPeers(a,"raid",_aA())then return true end
return ScanPeers(a,"party",4)
end
local function DoLeaveParty()
if _Q()then
if OS.TestMode and _j(OS.TestMode.SimulateLeave)then return OS.TestMode.SimulateLeave()end
_b("[Test Mode] Simulated leaving party.");return true
end
if _T()then return false,"restricted"end
if _i(C_PartyInfo)and _j(C_PartyInfo.LeaveParty)then return pcall(C_PartyInfo.LeaveParty)and true or false
elseif _j(LeaveParty)then return pcall(LeaveParty)and true or false end
return false,"unavailable"
end
_M=function(wasPeer,hadSummon)
if _Q()or not wasPeer or not(OS.db and OS.db.rider and RDb().autoLeaveOnCancel)or not(_F()or _r())then return end
if hadSummon then
if not _at()and not _T()then
local cfn=(_i(C_SummonInfo)and C_SummonInfo.CancelSummon)or CancelSummon
if _j(cfn)then pcall(cfn)end
if _j(StaticPopup_Hide)then pcall(StaticPopup_Hide,"CONFIRM_SUMMON")end
end
OS.After(0.2,function()
if not _a.active and(_F()or _r())then
local ok,err=DoLeaveParty();if not ok and err=="restricted"then _S=true end
end
end)
return
end
local ok,err=DoLeaveParty();if not ok and err=="restricted"then _S=true end
end
local function CancelActive(autoLeave)
_f();_n();_e()
local a=_a.active
if not a then return false end
local wasPeer,hadSummon=autoLeave and _c(a)or false,_a.pendingSummon
local wasFree=IsFreeQr(a)and not a.arrivalSent
if wasFree then SetFreeCd(a)end
if IsSu(a)then _ak(a.rawDriver or a.driver)end
SendCancelRec(a);_a.active=nil;_q(true);_d()
if autoLeave then _M(wasPeer,hadSummon)end
_l()
if autoLeave and wasFree then _Z()end
return true
end
_y=function(reqId,delay,isQr)
if _x and _j(_x.Cancel)then _x.Cancel()end
_x=OS.After(delay,function()
local a=_a.active
if not a or a.id~=reqId then return end
if a.status~="requested"and not(IsSu(a)and _s(a.stage)<SR.ingroup and not _c(a))then return end
_b(isQr and(a.driver.." did not accept Quick Ride in time.")or(a.driver.." did not reply within "..floor(delay).."s."))
SendCancelRec(a);FailActive(a,true)
end)
end
_o=function(reqId,delay)
_A()
_V=OS.After(delay or _w,function()
_V=nil
local a=_a.active
if not a or a.id~=reqId or not IsFreeQr(a)or a.arrivalSent or _s(a.stage)>=SR.summon_accepted or _a.pendingSummon then return end
_b(a.driver.." did not summon within 90s.")
local wp,hs=_c(a),_a.pendingSummon
SendCancelRec(a);FailActive(a,true,wp,hs)
end)
end
_h=function(a)
if not a then return false end
local rk=_s(a.stage)
if(a.status=="requested"or rk<SR.ingroup or _a.pendingInviteFrom~=nil)and _c(a)then
if a.status=="requested"and a.startedInGroup then return false end
local ch,drop=false,not IsFreeQr(a)and(IsSu(a)or a.priceVerified)
if a.status=="requested"then
_f();if IsFreeQr(a)then _o(a.id)elseif drop then qb=nil end
a.status,a.acceptedAt,ch="accepted",a.acceptedAt or _H(),true
if IsSu(a)then a.priceVerified=true;if not IsFreeQr(a)then qb=nil end end
elseif drop then _f();qb=nil end
if _a.pendingInviteFrom~=nil then _a.pendingInviteFrom,ch=nil,true end
if a.stage~="failed"and rk<SR.ingroup then a.stage,ch="ingroup",true;if not IsFreeQr(a)and(IsSu(a)or a.priceVerified)then qb=nil end end
if ch then _d()end;return ch
end
return false
end
local function ArmTimers(reqId,ref,req)
_f()
local isQr=(req and req.isQuickRide)and true or false
if not isQr and not IsSu(ref)then
_ah=OS.After(_aw,function()
local a=_a.active
if not a or a.id~=reqId or a.status~="requested"or a.resent or IsSu(a)then return end
a.resent=true;_d();_t.SendRequest(ref,req)
end)
end
_y(reqId,isQr and _L or _W,isQr)
end
function _a.BookDriver(driver,internalFallback,opts)
if not _i(driver)or not driver.name then return false,"invalid"end
opts=_i(opts)and opts or{}
if driver.readOnly then _b(driver.name.." is a [Chat] listing. Use Whisper to contact manually.");return false,"readonly"end
if driver.state=="paused"then return false,"paused"end
local raw=_aE(driver.rawName or driver.name)
local dk,sk=Key(raw),Key(OS.PlayerName())
if dk==""or(sk~=""and dk==sk)or OS.IsSelf(raw)then _b("You cannot book yourself.");return false,"self"end
if OS.Block and OS.Block.IsBlocked(raw,"driver")then _b(_ao(raw).." is on your blocklist.");return false,"blocked"end
if OS.PlayerIsDead()then _b("Cannot book a summon while dead or ghost.");return false,"dead"end
if _at()or _T()then _b("Cannot book a summon while in combat or restricted.");return false,"combat"end
local inGrp=_F()or _r()
local startedInGrp=inGrp and(_C(dk)~=nil)
if inGrp and not startedInGrp then _b("Leave your current group before booking a summon with another driver.");return false,"in_group"end
local isQr=opts.isQuickRide and true or false
local reqP=_g((isQr and opts.overridePrice~=nil)and opts.overridePrice or driver.price)
if _j(_t.CanSendRequest)and not _t.CanSendRequest(driver,isQr)then return false,"no_adapter"end
if not internalFallback then qb=nil;_e()end
_S=false
if _a.active then
if _s(_a.active.stage)<SR.arrived then CancelActive(false)
else _f();_n();_e();_a.active=nil;_q(true);_d()end
end
local fz,fsz=_aD(),_am()
local req={id=OS.NewId(),dest=driver.dest or"",price=reqP,isQuickRide=isQr,fromZone=fz}
local ok,adId,sendErr=_t.SendRequest(driver,req)
if not ok then
if sendErr=="cooldown"then _b("Please wait before messaging ".._ao(raw).." again.")
elseif sendErr=="rate_limit"then _b("Summoners Union request limit reached (5 per 10m). Try again shortly.")end
return false,sendErr or"send_failed"
end
local nowE=_H()
local freePromised=(driver.quickRide==true and reqP==0)and true or false
_a.active={
id=req.id,driver=_ao(raw),rawDriver=raw,driverKey=dk,
adapterId=adId or driver.adapterId or"native",dest=req.dest,destMapID=_g(driver.mapID),
price=req.price,requestedPrice=req.price,maxPrice=opts.maxAcceptedPrice~=nil and _g(opts.maxAcceptedPrice)or nil,
priceVerified=false,paid=false,isQuickRide=isQr,freePromised=freePromised,gifted=false,
startedInGroup=startedInGrp,_testMode=_Q()and true or nil,
status="requested",stage="queued",queuePos=0,eta=0,epochTs=nowE,expiresAt=nowE+_O,
resent=false,arrivalSent=false,fromZone=fz,fromSubZone=fsz,crewKeys={},
}
_k()
if _a.GetRideBounty()then _a.CancelRideBounty("booked")end
_d()
ArmTimers(req.id,{name=raw,rawName=raw,adapterId=_a.active.adapterId,sources=driver.sources},req)
_l()
if _Q()and OS.TestMode and _j(OS.TestMode.OnRiderBook)then pcall(OS.TestMode.OnRiderBook,driver,req.dest,req.price,isQr)end
return true,_a.active
end
local function StartSeqBook(cands,opts)
opts=_i(opts)and opts or{}
local maxT,maxP,isQr,pool=opts.maxTries or _E,opts.maxAcceptedPrice,opts.isQuickRide and true or false,{}
for i=1,#cands do
local c=cands[i]
local cp=isQr and Num(opts.overridePrice,c.price)or Num(c.price,0)
if maxP==nil or(cp<=maxP and(isQr or maxP==0 or cp>0))then pool[#pool+1]=c end
end
if#pool==0 then qb=nil;return false,"none"end
qb={cands=pool,idx=0,tries=0,maxT=maxT,opts=opts,destKey=opts.exactDestKey,maxP=maxP}
for i=1,#pool do
if qb.tries>=maxT then break end
qb.idx=i
local ok,res=_a.BookDriver(pool[i],true,opts)
if ok then qb.tries=qb.tries+1;return true,res end
if res=="dead"or res=="combat"or res=="in_group"then qb=nil;return false,res end
end
qb=nil;if opts.isFreeQr then FreeExhausted(opts.exactDestKey)end
return false,"send_failed"
end
_K=function()
if not qb or not _i(qb.cands)then return false end
local opts,maxP,dk,maxT=qb.opts or{},qb.maxP,qb.destKey,qb.maxT or _E
if(qb.tries or 0)>=maxT then qb=nil;if opts.isFreeQr then FreeExhausted(dk)end;return false,"exhausted"end
local liveList,liveByKey=_t.GetDrivers("",false),{}
for i=1,#liveList do local d=liveList[i];if d then local k=Key(d.key or d.name);if k~=""then liveByKey[k]=d end end end
local nowE=_H()
local freeCd=opts.isFreeQr and _au(nowE)or nil
while qb.idx<#qb.cands and(qb.tries or 0)<maxT do
qb.idx=qb.idx+1
local c=qb.cands[qb.idx]
local ck=Key(c.key or c.name)
local lv=_ab(liveByKey,ck)
if lv and not lv.readOnly and lv.state=="open"and(lv.seats==nil or Num(lv.seats,1)>0)then
local lp=_g(lv.price)
local qrOk=(not opts.isQuickRide)or(CanQr(lv)and Num(lv.queue,0)==0 and((opts.isFreeQr and lp==0 and((freeCd and _ab(freeCd,ck))or 0)<=nowE)or(not opts.isFreeQr and lp>0)))
local cp=opts.isQuickRide and Num(opts.overridePrice,lp)or lp
local lk=lv.destKey;if not lk or lk==""then _,lk=_m.Normalize(lv.dest)end
if qrOk and(not dk or lk==dk)and(maxP==nil or(cp<=maxP and(opts.isQuickRide or maxP==0 or cp>0)))then
local ok,res=_a.BookDriver(lv,true,opts)
if ok then qb.tries=(qb.tries or 0)+1;_b("Trying next driver: "..lv.name..".");return true,res end
if res=="dead"or res=="combat"or res=="in_group"then qb=nil;return false,res end
end
end
end
qb=nil;if opts.isFreeQr then FreeExhausted(dk)end
return false,"exhausted"
end
local qbCache={entries={},count=0}
local function ResetQbCache(v,h,sk,fac,ldE,cdE)
qbCache.ver,qbCache.hour,qbCache.selfKey,qbCache.faction,qbCache.nextLdExp,qbCache.nextFreeCdExp=v,h,sk,fac,ldE,cdE
qbCache.entries,qbCache.count={},0
end
_D=function()ResetQbCache(nil,nil,nil,nil,nil,nil)end
for _,ev in ipairs({"DRIVERS_CHANGED","BLOCKLIST_CHANGED","TESTMODE_CHANGED","DB_READY"})do OS.On(ev,_D)end
local function Shuffle(arr)for i=#arr,2,-1 do local j=math.random(1,i);arr[i],arr[j]=arr[j],arr[i]end end
function _a.GetQuickBookLocations(opts)
_k()
opts=_i(opts)and opts or{}
local sk,fac=Key(OS.PlayerName()),OS.PlayerFaction()
local flt=Str(opts.filter,""):lower():match("^%s*(.-)%s*$")or""
local nowE,hour=_H(),OS.CurrentHour()
local ver=_j(_t.GetDriversVersion)and _t.GetDriversVersion()or nil
if ver~=nil then
if qbCache.ver~=ver or qbCache.hour~=hour or qbCache.selfKey~=sk or qbCache.faction~=fac
or(qbCache.nextLdExp~=nil and nowE>=qbCache.nextLdExp)
or(qbCache.nextFreeCdExp~=nil and nowE>=qbCache.nextFreeCdExp)then
ResetQbCache(ver,hour,sk,fac,nil,nil)
end
local hit=qbCache.entries[flt];if hit then return hit.list,hit.meta end
end
local raw=_t.GetDrivers("",false)
local ld,isLd,nextLd=(OS.db.rider and RDb().letDown)or{},FS.IsLetDownActive,nil
for _,ts in pairs(ld)do
if type(ts)=="number"and isLd(ts,nowE)then local e=floor(ts)+86401;if not nextLd or e<nextLd then nextLd=e end end
end
local freeCd,nextCd=_au(nowE)
local buckets,keys={},{}
for i=1,#raw do
local d=raw[i]
if sk==""or d.key~=sk then
local dk,dn=d.destKey,d.dest
if not dk or dk==""then dn,dk=_m.Normalize(d.dest)end
if dk and dk~=""then
local b=buckets[dk]
if not b then
local p=_m.ByKey(dk)
local ax,ay=_m.MiniMapPos(p or dk)
b={key=dk,name=(p and p.name)or dn or dk,zone=(p and p.zone)or"",ax=ax,ay=ay,freeQr={},paidQr={},paidP={},norm={{},{},{},{},{}}}
buckets[dk],keys[#keys+1]=b,dk
end
local seatsOk=(d.seats==nil)or(Num(d.seats,1)>0)
if CanQr(d)and not d.readOnly and d.state=="open"and seatsOk and d.queue==0 then
local dp=_g(d.price)
if dp==0 then if(_ab(freeCd,d.key)or 0)<=nowE then b.freeQr[#b.freeQr+1]=d end
else b.paidQr[#b.paidQr+1]=d;b.paidP[#b.paidP+1]=dp end
end
local t=d.readOnly and 4 or(d.state=="open"and seatsOk and(d.queue==0 and 1 or 2))or(((d.state=="open"and not seatsOk)or d.state=="busy")and 3)or 5
local nt=b.norm[t];nt[#nt+1]=d
end
end
end
local list,qrHubs={},0
for i=1,#keys do
local b=buckets[keys[i]]
local qrD,qrN,qrP,qrFree,qrAv,paidP={},0,nil,false,false,nil
if#b.freeQr>0 then
qrD,qrN,qrP,qrFree,qrAv=b.freeQr,#b.freeQr,0,true,true
if#b.paidQr>0 then paidP=FS.QuickRidePrice(#b.paidQr,b.paidP)end
elseif#b.paidQr>0 then
qrD,qrN=b.paidQr,#b.paidQr
qrP=FS.QuickRidePrice(qrN,b.paidP);qrAv=(qrP~=nil)
end
if qrN>1 then
local lm,hm={},{}
for j=1,qrN do local dk=qrD[j].key;lm[dk]=isLd(_ab(ld,dk),nowE);hm[dk]=FS.TieHash(dk,b.key,hour)end
table.sort(qrD,function(x,y)
local lx,ly=lm[x.key],lm[y.key];if lx~=ly then return not lx end
local hx,hy=hm[x.key],hm[y.key];if hx~=hy then return hx<hy end
return x.key<y.key
end)
end
local nTier,nWin=nil,nil
for t=1,5 do if#b.norm[t]>0 then nTier,nWin=t,b.norm[t];break end end
if qrAv or nWin then
if flt==""or b.name:lower():find(flt,1,true)or b.key:lower():find(flt,1,true)or b.zone:lower():find(flt,1,true)then
local nTop=nWin and nWin[1]or nil
local nBP,openB,minQ=nTop and nTop.price or 0,#b.norm[1]+#b.norm[2],0
if openB>0 then
minQ=999
for t=1,2 do for j=1,#b.norm[t]do local qv=Num(b.norm[t][j].queue,0);if qv<minQ then minQ=qv end end end
end
local wl,allP=qrAv and qrD or nWin,true
for j=1,#wl do if not isLd(_ab(ld,wl[j].key),nowE)then allP=false;break end end
if qrAv then qrHubs=qrHubs+1 end
list[#list+1]={
key=b.key,name=b.name,ax=b.ax,ay=b.ay,availTier=qrAv and 1 or(nTier+1),
qrAvailable=qrAv,qrCount=qrN,qrPrice=qrP,qrIsFree=qrFree,paidQrPrice=paidP,qrDrivers=qrD,
normalWinTier=nTier,normalTopDriver=nTop,normalBookPrice=nBP,
freeCount=qrAv and qrN or#b.norm[1],queuedCount=#b.norm[2],busyCount=#b.norm[3],chatCount=#b.norm[4],pausedCount=#b.norm[5],
openBookableCount=openB,minQueue=minQ,displayPrice=qrAv and qrP or nBP,
allPenalized=allP,canBookNormal=(nTier==1 or nTier==2),drivers=wl,
}
end
end
end
local sorted,meta=FS.SortLocations(list),{totalLocations=#list,qrLocations=qrHubs}
if ver~=nil then
local pv=_t.GetDriversVersion()
if pv~=nil then
if qbCache.ver~=pv or qbCache.hour~=hour or qbCache.selfKey~=sk or qbCache.faction~=fac or qbCache.count>=16 then
ResetQbCache(pv,hour,sk,fac,nextLd,nextCd)
else qbCache.nextLdExp,qbCache.nextFreeCdExp=nextLd,nextCd end
qbCache.entries[flt],qbCache.count={list=sorted,meta=meta},qbCache.count+1
end
end
return sorted,meta
end
function _a.QuickRideLocation(destKey,shownQrPrice)
local list,loc=_a.GetQuickBookLocations(),nil
for i=1,#list do if list[i].key==destKey then loc=list[i];break end end
if not loc or not loc.qrAvailable then
_b("No Quick Ride available for "..Str(destKey,"location")..".");_Z();return false,"no_quickride"
end
if shownQrPrice~=nil and loc.qrPrice>shownQrPrice then
_b("Quick Ride price changed to "..FM(loc.qrPrice,"Free").." — click again to confirm.")
_Z();return false,"price_changed",loc.qrPrice
end
_k()
local ld,isLd,nowE=(OS.db.rider and RDb().letDown)or{},FS.IsLetDownActive,_H()
local cln,pen,src,pool={},{},loc.qrDrivers or{},{}
for i=1,#src do local d=src[i];if isLd(_ab(ld,d.key),nowE)then pen[#pen+1]=d else cln[#cln+1]=d end end
Shuffle(cln);Shuffle(pen)
for i=1,#cln do pool[#pool+1]=cln[i]end
for i=1,#pen do pool[#pool+1]=pen[i]end
return StartSeqBook(pool,{exactDestKey=destKey,overridePrice=loc.qrPrice,maxAcceptedPrice=loc.qrPrice,isQuickRide=true,isFreeQr=loc.qrIsFree,maxTries=_ax})
end
function _a.QuickBookLocation(destKey,shownPrice)
_k()
local raw,sk,cands,qC=_t.GetDrivers("",false),Key(OS.PlayerName()),{},{}
for i=1,#raw do
local d=raw[i]
local dk=d.destKey;if not dk or dk==""then _,dk=_m.Normalize(d.dest)end
if dk==destKey and not d.readOnly and d.state=="open"and(d.seats==nil or Num(d.seats,1)>0)and d.key~=sk then
if Num(d.queue,0)==0 then cands[#cands+1]=d else qC[#qC+1]=d end
end
end
for i=1,#qC do cands[#cands+1]=qC[i]end
if#cands==0 then _Z();return false,"none"end
local top=cands[1]
if shownPrice~=nil and top.price>shownPrice then
_b("Price changed to "..FM(top.price).." — click again to confirm.")
_Z();return false,"price_changed",top.price
end
return StartSeqBook(cands,{exactDestKey=destKey,maxAcceptedPrice=top.price,isQuickRide=false})
end
function _a.Cancel()qb=nil;_e();return CancelActive(true)end
function _a.EndRide()
local a=_a.active
if not a then return false end
if a._needLanded and not a.arrivalSent and not IsSu(a)and not _T()then
if _t.SendLanded(a.adapterId,a.rawDriver or a.driver,a.id)then a.arrivalSent,a._needLanded=true,nil end
end
if _s(a.stage)<SR.arrived or(IsFreeQr(a)and not a.arrivalSent and not a._arrivedLocal)then return _a.Cancel()end
qb=nil;_e();_f();_n();_a.active=nil;_q(true);_d();_l()
return true
end
function _a.OpenTradeWithDriver()
local a=_a.active
if not a then return false,"no_active"end
if _Q()then
if OS.TestMode and _j(OS.TestMode.SimulateTrade)then return OS.TestMode.SimulateTrade(a.rawDriver or a.driver)end
_b("[Test Mode] Simulated opening trade with "..Str(a.driver,"driver").." ("..FM(a.price,FreeLbl(a))..").");return true
end
if _at()or _T()then _b("Cannot open trade during combat.");return false,"combat"end
local u=(a.payee and a.payee~="")and _C(Key(a.payee))or _C(a.driverKey)
if not u and _i(a.crewKeys)then for k,on in pairs(a.crewKeys)do if on then u=_C(k);if u then break end end end end
if not u then _b(a.driver.." is not in your party or raid.");return false,"not_in_group"end
if _j(CheckInteractDistance)then
local ok,near=pcall(CheckInteractDistance,u,2)
if not ok or _P(near)or not near then _b(a.driver.." is too far away to trade.");return false,"out_of_range"end
end
if not _j(InitiateTrade)then return false,"unavailable"end
if not pcall(InitiateTrade,u)then return false,"trade_failed"end
return true
end
function _a.AcceptPendingInvite()
if not _a.pendingInviteFrom then return false,"no_invite"end
if _Q()then
if OS.TestMode and _j(OS.TestMode.SimulateAccept)then OS.TestMode.SimulateAccept()
else _b("[Test Mode] Simulated accepting invite from "..Str(_a.pendingInviteFrom,"driver")..".")end
_a.pendingInviteFrom=nil;_l();return true
end
if _T()then return false,"restricted"end
local fn=(_i(C_PartyInfo)and _j(C_PartyInfo.AcceptGroup)and C_PartyInfo.AcceptGroup)or(_j(AcceptGroup)and AcceptGroup)or nil
if not fn then return false,"unavailable"end
if not pcall(fn)then return false,"failed"end
if _a.active then _a.active._acceptSentAt=Now()end
if _j(StaticPopup_FindVisible)then
for _,w in ipairs({"PARTY_INVITE","PARTY_INVITE_XREALM"})do
local ok,dlg=pcall(StaticPopup_FindVisible,w)
if ok and _i(dlg)then dlg.inviteAccepted=1 end
end
end
if _j(StaticPopup_Hide)then pcall(StaticPopup_Hide,"PARTY_INVITE");pcall(StaticPopup_Hide,"PARTY_INVITE_XREALM")end
_a.pendingInviteFrom=nil
if _a.active and _s(_a.active.stage)<SR.invited then _a.active.stage="invited";_d()end
_l();return true
end
local function OnSummonOk()
local a=_a.active
if not a or not _a.pendingSummon or _T()or OS.PlayerIsDead()then return end
_p();_A();qb=nil
a.fromMapID,a.fromX,a.fromY=_m.Coords()
if IsSu(a)or _t.SendSummonAccepted(a.adapterId,a.rawDriver or a.driver,a.id)then a._needSummonAcc=nil else a._needSummonAcc=true end
if _s(a.stage)<SR.summon_accepted then a.stage=a.paid and"paid"or"summon_accepted"end
_d();_n()
local rid=a.id
_av=OS.After(3,function()
_av=nil
local c=_a.active
if not c or c.id~=rid or c.arrivalSent or _s(c.stage)<SR.summon_accepted then return end
local mv,cm,cx,cy=false,_m.Coords()
if cm>0 and c.fromMapID and c.fromMapID>0 then
local dx,dy=cx-Num(c.fromX,0),cy-Num(c.fromY,0)
if cm~=c.fromMapID or(dx*dx+dy*dy)>=0.0004 then mv=true end
end
if not mv and _j(CheckInteractDistance)then
local u=_C(c.driverKey)
if u then local ok,nr=pcall(CheckInteractDistance,u,2);if ok and not _P(nr)and nr then mv=true end end
end
if mv then _I("INTRA_SUBZONE")end
end)
_l()
end
local function OnAcceptGrp()
local a=_a.active
if a then a._acceptSentAt=Now()end
end
local function OnDeclineGrp()
if not _a.pendingInviteFrom then return end
_a.pendingInviteFrom=nil
local a=_a.active
if a and IsSu(a)and not _F()and not _r()and not _c(a)then
_b(a.driver.."'s invite was declined.");FailActive(a,true);return
end
_l()
end
if _j(hooksecurefunc)then
if _i(C_SummonInfo)and _j(C_SummonInfo.ConfirmSummon)then pcall(hooksecurefunc,C_SummonInfo,"ConfirmSummon",OnSummonOk)end
if _j(ConfirmSummon)then pcall(hooksecurefunc,"ConfirmSummon",OnSummonOk)end
if _i(C_PartyInfo)and _j(C_PartyInfo.AcceptGroup)then pcall(hooksecurefunc,C_PartyInfo,"AcceptGroup",OnAcceptGrp)end
if _j(AcceptGroup)then pcall(hooksecurefunc,"AcceptGroup",OnAcceptGrp)end
if _i(C_PartyInfo)and _j(C_PartyInfo.DeclineGroup)then pcall(hooksecurefunc,C_PartyInfo,"DeclineGroup",OnDeclineGrp)end
if _j(DeclineGroup)then pcall(hooksecurefunc,"DeclineGroup",OnDeclineGrp)end
end
function _a.AcceptPendingSummon()
if not _a.pendingSummon then return false,"no_summon"end
if _Q()then
if OS.TestMode and _j(OS.TestMode.SimulateSummon)then OS.TestMode.SimulateSummon()
else _b("[Test Mode] Simulated accepting summon to "..Str(_a.active and _a.active.dest,"destination")..".")end
_p();if _a.active then _d()end;_l();return true
end
if _T()then return false,"restricted"end
if OS.PlayerIsDead()then return false,"dead"end
local tl=_al()
if tl~=nil and tl<=0 then _p();_l();return false,"expired"end
local fn=(_i(C_SummonInfo)and C_SummonInfo.ConfirmSummon)or ConfirmSummon
if not _j(fn)then return false,"unavailable"end
if not pcall(fn)then return false,"failed"end
if _j(StaticPopup_Hide)then pcall(StaticPopup_Hide,"CONFIRM_SUMMON")end
OnSummonOk();return true
end
function _a.ToggleFav(name)
local k=Key(name);if k==""then return false end
_k()
local t=RDb().favs;if not _i(t)then t={};RDb().favs=t end
if _ab(t,k)then _aC(t,k);_Z();return false end
t[k]=true;_Z();return true
end
function _a.ClearLetDown(name)
_k()
local t=RDb().letDown;if not _i(t)then return false end
if name==nil then RDb().letDown={};_Z();return true end
local k=Key(name);if k~=""and _aC(t,k)then _Z();return true end
return false
end
OS.On("DB_READY",function()_a.RestoreActive()end)
OS.On("DRIVER_UNREACHABLE",function(rawName)
local a=_a.active
if not a or a.status~="requested"then return end
local k=Key(rawName);if k==""or not _an(k,a.driverKey)then return end
_b(a.driver.." is offline or unreachable.");FailActive(a,true)
end)
local function FlushPendingRiderMsgs()
if _T()then return end
local now=Now()
for id,rc in pairs(_z)do
if(now-rc.ts)>_ac then _z[id]=nil elseif not rc.sent and rc.retries<3 then RetryCancel(rc,now)end
end
if _S then
if _a.active or not(_F()or _r())or DoLeaveParty()then _S=false end
end
local a=_a.active
if a and not IsSu(a)then
if a._needSummonAcc and not a.arrivalSent and not a._needLanded and _t.SendSummonAccepted(a.adapterId,a.rawDriver or a.driver,a.id)then a._needSummonAcc=nil;_d()end
if a._needLanded and not a.arrivalSent and _t.SendLanded(a.adapterId,a.rawDriver or a.driver,a.id)then a.arrivalSent,a._needLanded=true,nil;_d();_l()end
end
end
_B("PLAYER_REGEN_ENABLED",FlushPendingRiderMsgs)
_B("ADDON_RESTRICTION_STATE_CHANGED",function()FlushPendingRiderMsgs();if _a.active then _l()end end)
OS.Every(5,FlushPendingRiderMsgs)
OS.On("BLOCKLIST_CHANGED",function()
local a=_a.active
if a and _s(a.stage)<SR.arrived and OS.Block and OS.Block.IsBlocked(a.rawDriver or a.driver,"driver")then
_b("Cancelled ride with blocked driver "..a.driver..".");_a.Cancel()
end
end)
_B("CHAT_MSG_SYSTEM",function(_,msg)
local a=_a.active
if not a or a.status~="requested"then return end
local who=OS.MatchPlayerNotFound(msg)
if who and _an(Key(who),a.driverKey)then _b(a.driver.." is offline or unreachable.");FailActive(a,true)end
end)
for _,ev in ipairs({"PLAYER_DEAD","PLAYER_ALIVE","PLAYER_UNGHOST"})do
_B(ev,function(e)if e=="PLAYER_DEAD"then _p()end;if _a.active then _l()end end)
end
OS.On("RIDE_EVENT",function(evt)
if not _i(evt)then return end
if evt.from and OS.Block and OS.Block.IsBlocked(evt.from,"driver")then return end
local a=_a.active
local suA=a and IsSu(a)and a.status=="requested"and evt.adapterId=="sumunion"and evt.kind=="A"and evt.id==nil
if not a or(not suA and evt.id~=a.id)then
if(evt.kind=="A"or evt.kind=="P"or evt.kind=="S")and evt.id and _z[evt.id]then
local rc,now=_z[evt.id],Now()
if(now-rc.ts)>_ac then _z[evt.id]=nil
elseif _an(Key(evt.from),rc.driverKey)and rc.retries<3 and(now-rc.lastRetryAt)>=5 then RetryCancel(rc,now)end
end
return
end
local fk=Key(evt.from)
if fk==""or not _an(fk,a.driverKey)then return end
if evt.kind=="A"then
if a.priceVerified or a.status=="done"or _s(a.stage)>=SR.ingroup then return end
local rawP=OS.OptNum(evt.price)
local rp=_g(a.requestedPrice~=nil and a.requestedPrice or a.price)
if a.isQuickRide and rp>0 and(rawP==nil or rawP<0)then return end
local ap=(rawP and rawP>=0)and min(999999999,floor(rawP))or 0
local cap=(a.maxPrice~=nil)and _g(a.maxPrice)or rp
local overFree=(a.freePromised and ap>0)
local isFr=a.isQuickRide or IsSu(a)or a.adapterId=="wyft";if overFree or((cap>0 or isFr)and ap>cap)or(cap==0 and not isFr and ap>500000)then
_b("Warning: "..a.driver.." quoted "..FM(ap).." (higher than allowed). Request cancelled.")
local wp,hs=_c(a),_a.pendingSummon
SendCancelRec(a)
if not _at()and _j(StaticPopup_Hide)then pcall(StaticPopup_Hide,"PARTY_INVITE");pcall(StaticPopup_Hide,"PARTY_INVITE_XREALM")end
FailActive(a,true,wp,hs);return
end
local suWait=IsSu(a)and not _c(a)
if suWait then _aa();_y(a.id,65,false)else _f()end
a.status="accepted";a.priceVerified=true;a.acceptedAt=a.acceptedAt or _H()
if _s(a.stage)<SR.accepted then a.stage=(IsSu(a)and _a.pendingInviteFrom)and"invited"or"accepted"end
if a.startedInGroup and _c(a)and _s(a.stage)<SR.ingroup then a.stage="ingroup"end
if IsSu(a)then a.price=rp
elseif ap>0 or((a.isQuickRide or evt.free or(rawP~=nil and rawP==0))and ap==0)then a.price=ap end
if IsFreeQr(a)then _o(a.id)elseif not suWait then qb=nil end
a.eta=_g(evt.eta,3600);_d()
_b(a.driver.." accepted your ride ("..FM(a.price,FreeLbl(a))..").")
elseif evt.kind=="N"then
local reason=San(evt.reason,32);if reason==""then reason="busy"end
local rk=_s(a.stage)
if reason=="kicked"then if rk>=SR.arrived then return end
elseif rk>=SR.summoning then return end
local wasReq=(a.status=="requested")
if wasReq and reason=="closed"and _j(_t.List)then
local ads=_t.List()
for i=1,#ads do local ad=ads[i];if ad and _t.IsEnabled(ad.id)and not ad.readOnly then _t.RemoveDriver(ad.id,a.rawDriver or a.driver)end end
end
_b(a.driver.." declined: "..reason..".")
FailActive(a,wasReq and reason~="kicked",_c(a),_a.pendingSummon);return
elseif evt.kind=="C"then
if _s(a.stage)>=SR.arrived then return end
_b(a.driver.." cancelled the ride.");OS.PlayAlert("cancel")
FailActive(a,a.status=="requested",_c(a),_a.pendingSummon);return
elseif evt.kind=="P"then
if a.status=="requested"then _aa();if not a.isQuickRide then _y(a.id,_X,false)end end
a.queuePos,a.eta=_g(evt.pos,99),_g(evt.eta,3600);_d()
elseif evt.kind=="S"then
local ns=Str(evt.stage,""):lower()
if ns=="gift"or evt.free then
a.price=0
if ns=="gift"then a.gifted=true;_d();_b(a.driver.." gifted your ride (Free)!");_l();return end
end
if evt.payee and evt.payee~=""and evt.payee~="g"then
local qp=QualifyDriverRealm(a,evt.payee)
a.payee=_ao(qp);AddCrewKey(a,qp)
end
if _i(evt.crew)then for i=1,#evt.crew do AddCrewKey(a,evt.crew[i])end
elseif _aj(evt.crew)and evt.crew~=""then AddCrewKey(a,evt.crew)end
if ns=="done"then
if _s(a.stage)<SR.accepted then return end
_f();_n();qb=nil
if _s(a.stage)>=SR.arrived and not a._recorded and OS.RecordRide then a._recorded=true;OS.RecordRide()end
a.stage,a.status="done","done";_q(true)
_b("Summon completed with "..a.driver.." — click Finish.");_d()
elseif ns=="failed"then
if a.stage=="done"or a.arrivalSent or(_s(a.stage)>=SR.arrived and a.stage~="paid")then return end
a.stage="failed";_n();_p();_d();_b("Summon failed with "..a.driver..".")
elseif ns~=""then
if ns=="arrived"and IsFreeQr(a)and not a.arrivalSent then return end
local nr=_s(ns)
if nr>0 then
if nr>=SR.accepted then
if a.status=="requested"and(a.priceVerified or nr>=SR.ingroup)then
_f();a.status="accepted";a.acceptedAt=a.acceptedAt or _H()
if IsFreeQr(a)then _o(a.id)elseif IsSu(a)or a.priceVerified then qb=nil end
end
if nr>=SR.ingroup and not IsFreeQr(a)and(IsSu(a)or a.priceVerified)then qb=nil end
end
local cr=_s(a.stage)
if nr>=cr or cr==0 or((ns=="summoning"or ns=="portal")and cr<SR.summon_accepted)then
a.stage=(a.paid and(ns=="summon_accepted"or ns=="arrived"))and"paid"or ns
end
_d()
end
end
end
_l()
end)
_B("PARTY_INVITE_REQUEST",function(_,sender)
if _P(sender)then return end
if OS.Block and OS.Block.IsBlocked(sender,"driver")then return end
local cln,a=_ao(sender),_a.active
if a and a.stage~="done"and IsPeer(a,sender)then
if IsSu(a)and _s(a.stage)<SR.ingroup then _y(a.id,65,false)end
_a.pendingInviteFrom=cln;OS.PlayAlert("invite");_k()
if(OS.db.rider and RDb().autoAcceptInvite~=false)and not _F()and not _r()and not _at()and not _T()and not OS.PlayerIsDead()
and _a.AcceptPendingInvite()then _b("Auto-accepted invite from "..cln..".");return end
_b("Invite received from "..cln..". Click Accept Invite in OpenSummons.");_l()
end
end)
_B("PARTY_INVITE_CANCEL",function()
local hadInv,a=_a.pendingInviteFrom~=nil,_a.active
if hadInv then _a.pendingInviteFrom=nil end
if a and IsSu(a)and not _F()and not _r()and not _c(a)and(hadInv or a.stage=="invited")then
local now=Now()
if a._acceptSentAt and now>=a._acceptSentAt and(now-a._acceptSentAt)<=2 then
local rid=a.id
OS.After(1,function()
local c=_a.active
if not c or c.id~=rid or not IsSu(c)then return end
if _F()or _r()or _c(c)or _s(c.stage)>=SR.ingroup then return end
_b(c.driver.."'s invite was closed.");FailActive(c,true)
end)
if hadInv then _l()end
return
end
_b(a.driver.."'s invite was closed.");FailActive(a,true);return
end
if hadInv then _l()end
end)
_B("GROUP_ROSTER_UPDATE",function()
if not _a.active and _v and not _F()and not _r()then
_e()
if qb then _K()end
return
end
local a=_a.active
if a then
if _h(a)then _l();return end
local rk=_s(a.stage)
if(rk>=SR.ingroup or a.stage=="failed")and rk<SR.summon_accepted and not _F()and not _r()then SendCancelRec(a);FailActive(a,false);return end
end
if _a.pendingInviteFrom and(_F()or _r())then _a.pendingInviteFrom=nil;_l()end
end)
_B("UNIT_NAME_UPDATE",function(_,u)
local a=_a.active
if not a or _P(u)or not _aj(u)then return end
if(u:match("^party%d+$")or u:match("^raid%d+$"))and _h(a)then _l()end
end)
_B("CONFIRM_SUMMON",function()
local a=_a.active
if not a or a.stage=="done"or a.arrivalSent or(_s(a.stage)>=SR.arrived and a.stage~="paid")then return end
_a.pendingSummon,_a.pendingSummonFrom=true,_aq()or a.driver
OS.PlayAlert("summon")
_b("Summon ready from ".._a.pendingSummonFrom.."! Click Accept Summon to port to "..a.dest..".")
_l()
end)
_B("CANCEL_SUMMON",function()
if not _a.pendingSummon then return end
_p()
if _a.active and _a.active.stage=="portal"then _a.active.stage="ingroup";_d()end
_l()
end)
local function NormZone(s)
local t=Str(s,""):gsub("\226\128\153","'"):lower():gsub("['`]",""):gsub("[%c%p]"," "):gsub("%s+"," "):match("^%s*(.-)%s*$")or""
return(t:gsub("^the%s+",""))
end
_I=function(ev)
local a=_a.active
if not a or a.arrivalSent or a._needLanded or _s(a.stage)<SR.summon_accepted then return end
local cz,csz,zn,dest=_aD(),_am(),_m.Current(),Str(a.dest,"")
if dest==""then return end
local ok=(zn~=""and(_m.GoesTo(zn,dest)or _m.GoesTo(dest,zn)))
or(csz~=""and(_m.GoesTo(csz,dest)or _m.GoesTo(dest,csz)))
if not ok then
local dp,sm=_m.Match(dest),csz~=""and _m.Match(csz)or nil
local dc,sc=dp and _ap[dp.key]or nil,sm and _ap[sm.key]or nil
local sameC=(dc~=nil and dc==sc)
local clash=(sm~=nil and dp~=nil and sm.key~=dp.key and not sameC)
if sameC then ok=true
elseif not clash then
if cz~=""then
if _m.GoesTo(cz,dest)or _m.GoesTo(dest,cz)then ok=true
elseif dp and(dp.kind=="dungeon"or dp.kind=="raid")then
local nz=NormZone(cz)
if(dp._zoneStrip~=""and nz==dp._zoneStrip)or(dc=="brm"and(nz=="blackrock mountain"or nz=="searing gorge"))then ok=true end
end
end
if not ok and a.destMapID and a.destMapID>0 then local cm=_m.Coords();if cm>0 and cm==a.destMapID then ok=true end end
end
end
if not ok then return end
if ev~="PLAYER_ENTERING_WORLD"and ev~="INTRA_SUBZONE"and a.fromZone and a.fromZone~=""and cz==a.fromZone and csz==(a.fromSubZone or"")then return end
local firstArr=_s(a.stage)<SR.arrived
_n();_A();_p();qb=nil;ClearFreeCd(a)
a._arrivedLocal=true
if a.paid and _s(a.stage)<SR.paid then a.stage="paid"elseif firstArr then a.stage="arrived"end
if(_g(a.price)<=0 or a.stage=="paid")and not a._recorded and OS.RecordRide then a._recorded=true;OS.RecordRide()end
if IsSu(a)or _t.SendLanded(a.adapterId,a.rawDriver or a.driver,a.id)then a.arrivalSent,a._needLanded=true,nil else a.arrivalSent,a._needLanded=false,true end
_d()
if firstArr then
OS.PlayAlert("arrived")
if _g(a.price)<=0 then
_b("Arrived at "..a.dest.."! "..(FreeLbl(a)and"Free ride — click Thank & Leave when ready."or"Click Thank & Leave when ready."))
else
_b("Arrived at "..a.dest.."! Remember to pay "..FM(a.price).." manually via trade.")
end
end
_l()
end
for _,ev in ipairs({"ZONE_CHANGED_NEW_AREA","ZONE_CHANGED","ZONE_CHANGED_INDOORS"})do _B(ev,_I)end
_B("PLAYER_ENTERING_WORLD",function()
local a=_a.active
if a and _h(a)then _l()end
_I("PLAYER_ENTERING_WORLD")
local w=_a.pendingSummon;if _Y()and not w then _l()end
if _a.active then
local rid=_a.active.id
OS.After(2.5,function()
local c=_a.active
if c and c.id==rid and not _F()and not _r()then
local rk=_s(c.stage)
if(rk>=SR.ingroup or c.stage=="failed")and rk<SR.summon_accepted then SendCancelRec(c);FailActive(c,false)end
end
end)
end
end)
local function ResetTrade()tr.open,tr.partner,tr.isPeer,tr.wOver,tr.wStr,tr.offered,tr.closedAt=false,nil,false,false,false,0,0 end
local function IsUnkNpc(nm)
if not nm or nm==""then return true end
local u=OS.Plain(_G.UNKNOWNOBJECT)
return(_aj(u)and u~=""and nm==u)or nm=="Unknown"
end
local function ResolveTrade()
local a=_a.active
if not a or not tr.open or tr.partner~=nil then return end
local _,full=OS.UnitFullNameKey("NPC")
if IsUnkNpc(full)then
full=nil
local tf=_G.TradeFrameRecipientNameText
if _i(tf)and _j(tf.GetText)then
local ok,txt=pcall(tf.GetText,tf)
local cl=(ok and not _P(txt)and _aj(txt))and txt:gsub("%s*%(%*%)$","")or nil
if cl and not IsUnkNpc(cl)then full=cl end
end
end
if not full then return end
local cln,key=_ao(full),Key(full)
if key==""then return end
local peer=IsPeer(a,full)
tr.partner,tr.isPeer=cln,peer
if not peer then
if not tr.wStr then tr.wStr=true;_b("Warning: Trading "..cln..", who is NOT your driver ("..a.driver..") or listed crew!")end
else
_b("Trade opened with "..cln..". Agreed price: "..FM(a.price,FreeLbl(a))..((FreeLbl(a)and _g(a.price)==0)and"."or" (pay manually)."))
end
end
local function ReadTradeMoney()
if not _j(GetPlayerTradeMoney)then return nil end
local ok,c=pcall(GetPlayerTradeMoney)
return(ok and not _P(c))and _g(c)or nil
end
local function CheckOverpay()
if not tr.open or not _a.active then return end
ResolveTrade()
if not tr.isPeer then return end
local c=ReadTradeMoney();if c~=nil then tr.offered=c end
if tr.wOver or c==nil then return end
local p=_g(_a.active.price,999999999)
if p>0 and c>=p*3 then
tr.wOver=true
_b("Warning: You are offering "..FM(c).." — 3x or more above the agreed "..FM(p).."!")
end
end
_B("TRADE_SHOW",function()ResetTrade();if _a.active then tr.open=true;ResolveTrade()end end)
for _,ev in ipairs({"TRADE_MONEY_CHANGED","PLAYER_TRADE_MONEY","TRADE_ACCEPT_UPDATE","TRADE_TARGET_ITEM_CHANGED"})do _B(ev,CheckOverpay)end
_B("TRADE_CLOSED",function()if tr.open then local c=ReadTradeMoney();if c and c>0 then tr.offered=c end end;tr.open,tr.closedAt=false,Now()end)
_B("TRADE_REQUEST_CANCEL",ResetTrade)
_B("UI_INFO_MESSAGE",function(_,a1,a2)
local cm=OS.Plain(_G.ERR_TRADE_COMPLETE);if not _aj(cm)or cm==""then cm="Trade complete."end
local txt=(_aj(a2)and not _P(a2))and a2 or((_aj(a1)and not _P(a1))and a1 or nil)
if txt~=cm or not _a.active then return end
if tr.open then ResolveTrade();local c=ReadTradeMoney();if c~=nil then tr.offered=c end end
if not tr.isPeer or not(tr.open or(tr.closedAt>0 and(Now()-tr.closedAt)<=5))then return end
local a=_a.active
local due,off,prt=_g(a.price,999999999),_g(tr.offered),tr.partner or a.driver
tr.isPeer,tr.offered,tr.closedAt=false,0,0
if due<=0 or off>=due then
a.paid=true
if _s(a.stage)>=SR.summon_accepted then
if _s(a.stage)<SR.paid then
a.stage="paid"
if not a._recorded and OS.RecordRide then a._recorded=true;OS.RecordRide()end
_d();_b("Payment trade completed with "..prt..".");_l()
end
else _d();_l()end
end
end)
function _a.ThankAndLeave()
local a=_a.active
if not a then return false end
_k()
if RDb().autoThank~=false and not a.thanked then
local chat=_t.Get("chat")
if chat and chat.SendWhisperSafe then
local t=San(RDb().thanksText,180)
local msg=OS.FormatTemplate(t~=""and t or OS.DEFAULTS.rider.thanksText,{driver=a.driver,dest=a.dest,price=FreeLbl(a)and FM(a.price,"Free")or a.price},180)
if msg==""then msg=OS.DEFAULTS.rider.thanksText end
if msg~=""and chat.SendWhisperSafe(a.rawDriver or a.driver,msg)then a.thanked=true end
end
end
if _Q()then DoLeaveParty()
elseif _F()or _r()then
local ok,err=DoLeaveParty()
if not ok and err=="restricted"then _b("Finish combat before leaving party.");_d();_l();return false,"restricted"end
end
if _s(a.stage)>=SR.arrived and not a._recorded and OS.RecordRide then a._recorded=true;OS.RecordRide()end
_a.EndRide();return true
end
local function HasOpenDriver(pk)return _j(_t.HasOpenDriverFor)and _t.HasOpenDriverFor(pk)and true or false end
function _a.GetRideBounty()
_k()
local b=OS.db.rider and RDb().bounty
if not _i(b)or Str(b.place,"")==""then return nil end
if(b.charKey and b.charKey~=_ad())or(b.faction and b.faction~=OS.PlayerFaction())then return nil end
local nowE,at=_H(),floor(Num(b.at,0))
local el=max(0,nowE-at)
if at<=0 or el>=_N then RDb().bounty=nil;OS.Emit("DEMAND_CHANGED");return nil end
b.minsLeft=max(1,math.ceil((_N-el)/60))
return b
end
function _a.CancelRideBounty(reason)
_k()
local b=_a.GetRideBounty()
if not b then
local rb=OS.db.rider and RDb().bounty
if rb~=nil and(not _i(rb)or Str(rb.place,"")=="")then RDb().bounty=nil end
return false
end
local place,ps=San(b.place,32),_g(b.sends)
if ps>0 and not _Q()and not b._testMode then
local pl=_g(b.lastAt);if pl>_g(RDb().lastBountySentAt)then RDb().lastBountySentAt=pl end
end
RDb().bounty=nil
if ps>0 then
if _Q()then _b("[Test Mode] Cancelled ride request for "..place..".")
elseif _j(_t.BroadcastBounty)then _t.BroadcastBounty(place,0,1)end
end
if reason=="driver_available"then _b("An open driver is now available for "..place.." — ride request cancelled.")end
OS.Emit("DEMAND_CHANGED");return true
end
function _a.RequestRideBounty(place,copper)
if OS.PlayerIsDead()then _b("Cannot request a ride while dead or ghost.");return false,"dead"end
_k()
local p=(_j(_m.Match)and _m.Match(place))or(_j(_m.ByKey)and _m.ByKey(place))or nil
if not p then _b("Choose a known destination to request a ride.");return false,"invalid_place"end
local pname,pkey=San(p.name,32),p.key
if pname==""then return false,"invalid_place"end
if not _Q()and HasOpenDriver(pkey)then _b("An open driver is already available for "..pname..".");return false,"driver_available"end
local rc,amt=OS.OptNum(copper),_R
if rc~=nil and rc>0 then amt=max(_af,min(_ag,floor(rc)))end
local nowE,prev=_H(),_a.GetRideBounty()
local lastAt=(prev and Num(prev.sends,0)>0)and _g(prev.lastAt)or 0
if not _Q()then local pl=_g(RDb().lastBountySentAt);if pl>lastAt then lastAt=pl end end
if lastAt>0 then
local gap=nowE-lastAt
if gap>=0 and gap<_J then
local w=_J-gap;_b("Please wait "..w.."s before sending another ride request.");return false,"cooldown",w
end
end
if prev and Num(prev.sends,0)>0 and prev.placeKey~=pkey and not _Q()and _j(_t.BroadcastBounty)then _t.BroadcastBounty(prev.place,0,1)end
local ml=floor(_N/60)
local b={place=pname,placeKey=pkey,copper=amt,at=nowE,sends=0,lastAt=0,minsLeft=ml,charKey=_ad(),faction=OS.PlayerFaction(),_testMode=_Q()or nil}
RDb().bounty=b
if _Q()then
b.sends,b.lastAt=1,nowE
_b("[Test Mode] Ride request saved locally: "..pname.." for "..FM(amt)..".")
elseif _j(_t.BroadcastBounty)then
local sent=_t.BroadcastBounty(pname,amt,ml)
if sent and sent>0 then b.sends,b.lastAt,RDb().lastBountySentAt=1,nowE,nowE end
_b("Requested a ride to "..pname.." ("..FM(amt)..").")
end
OS.Emit("DEMAND_CHANGED");return true,b
end
OS.On("DRIVERS_CHANGED",function()
if _Q()or not(OS.db and OS.db.rider and RDb().bounty)then return end
local b=_a.GetRideBounty()
if b and HasOpenDriver(b.placeKey or b.place)then _a.CancelRideBounty("driver_available")end
end)
function _a.ResetTestState()
_f();_n();_e();qb=nil;_q(true);_a.active=nil
end
OS.Every(30,function()
local a=_a.active
if a and _H()>Num(a.expiresAt,0)then _f();_n();qb=nil;_q(true);_a.active=nil;_d();_l()end
end)
OS.Every(60,function()
if _Q()or OS.PlayerIsDead()then return end
local b=_a.GetRideBounty();if not b then return end
if HasOpenDriver(b.placeKey or b.place)then _a.CancelRideBounty("driver_available");return end
local s=_g(b.sends);if s>=_ai then return end
local nowE=_H()
if(nowE-_g(b.lastAt))>=((s==0)and _J or _ae)and _j(_t.BroadcastBounty)then
local ml=max(1,math.ceil((_N-max(0,nowE-floor(Num(b.at,nowE))))/60))
local sent=_t.BroadcastBounty(b.place,b.copper,ml)
if sent and sent>0 then b.sends,b.lastAt,b.minsLeft,RDb().lastBountySentAt=s+1,nowE,ml,nowE;OS.Emit("DEMAND_CHANGED")end
end
end)
function _a.NextButtonPlan()
local okBtn,a=not(_at()or _T()or OS.PlayerIsDead()),_a.active
if a then
local rk,p=_s(a.stage),floor(Num(a.price,0))
if _a.pendingSummon then return{kind="summon",title="Accept Summon to "..Tr(a.dest,22),sub="Click to teleport now",enabled=okBtn}end
if _a.pendingInviteFrom then return{kind="invite",title="Accept Invite from "..Tr(a.driver,22),sub="Click to join summoning group",enabled=okBtn}end
if a.stage=="arrived"and p>0 then
local py=(a.payee and a.payee~="")and a.payee or a.driver
return{kind="trade",title="Open Trade with "..Tr(py,18).." ("..FM(a.price)..")",sub="Click to open trade & pay manually",enabled=okBtn}
end
if rk>=SR.paid or(a.stage=="arrived"and p<=0)then
return{kind="thanks",title=a.thanked and"Finish Ride"or("Thank "..Tr(a.driver,18).." & Leave"),sub="Click to thank & leave group",enabled=okBtn}
end
if a.stage=="summon_accepted"then return{kind="wait",title="Teleporting to "..Tr(a.dest,22),sub="Arriving shortly",enabled=false}end
if a.stage=="failed"then return{kind="wait",title="Summon failed - waiting retry",sub=Str(a.driver,"Driver").." will retry or cancel",enabled=false}end
if a.stage=="ingroup"or rk>=SR.summoning then return{kind="wait",title="In group - waiting for portal...",sub=Str(a.driver,"Driver").." is preparing your summon",enabled=false}end
local qTxt=Num(a.queuePos,0)>0 and("Q#"..floor(a.queuePos).." - ")or""
return{kind="wait",title="Waiting for "..Tr(a.driver,20).."'s invite...",sub=qTxt.."waiting for invite",enabled=false}
end
return{kind="quickride_menu",title="Quick Ride Summons",sub="Select bookings with fair drivers",enabled=okBtn}
end
