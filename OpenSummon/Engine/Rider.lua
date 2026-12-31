local _,OS=...
local Rider={}
OS.Rider=Rider
local Host,Places,FS,Str,Num,San,FM,Tr=OS.AdapterHost,OS.Places,OS.FairSort,OS.Str,OS.Num,OS.Sanitize,OS.FormatMoney,OS.TruncUtf8
local Key,Clean,Full,IsSec,EnsureDB,RegEv=OS.Key,OS.CleanName,OS.FullName,OS.IsSecret,OS.EnsureDB,OS.RegisterEvent
local floor,max,min=math.floor,math.max,math.min
local ACTIVE_TTL,RESEND_DELAY,TIMEOUT_DELAY,QUEUE_TIMEOUT=600,8,40,150
local QUICKBOOK_MAX_TRIES,QR_TIMEOUT_DELAY,QR_MAX_TRIES,FREE_QR_SUMMON_TIMEOUT=3,6,5,90
local FREE_QR_COOLDOWN_TTL,CANCEL_TTL,MAX_CANCELS=600,180,16
local BOUNTY_MIN_COPPER,BOUNTY_MAX_COPPER,BOUNTY_DEFAULT_COPPER=5000,500000,10000
local BOUNTY_TTL,BOUNTY_RESEND_GAP,BOUNTY_MIN_GAP,BOUNTY_MAX_SENDS=1800,300,60,6
local SR={queued=1,accepted=2,invited=3,ingroup=4,summoning=5,portal=6,summon_accepted=7,arrived=8,paid=9,done=10}
Rider.STAGE_RANK=SR
Rider.active,Rider.pendingInviteFrom,Rider.pendingSummon,Rider.pendingSummonFrom=nil,nil,false,nil
local resendTmr,timeoutTmr,arrTmr,freeQrTmr,qb,pendFailover,pendFailoverTmr=nil,nil,nil,nil,nil,nil,nil
local defLeave,cancels=false,{}
local tr={open=false,partner=nil,isPeer=false,wOver=false,wStr=false,offered=0,closedAt=0}
local COURTYARDS={["aq20"]="aq",["aq40"]="aq",["molten core"]="brm",["blackwing lair"]="brm",["blackrock depths"]="brm",["blackrock spire"]="brm"}
local function RDb()return OS.db and OS.db.rider end
local function IsFn(f)return type(f)=="function"end
local function IsTbl(t)return type(t)=="table"end
local function IsStr(s)return type(s)=="string"end
local function Print(s)OS.Print(s)end
local function IsRes()return OS.IsRestricted()end
local function InCbt()return OS.InCombat()end
local function IsTM()return OS.IsTestMode()end
local function Now()return OS.Now()end
local function Epoch()return OS.Epoch()end
local function EmitR()OS.Emit("RIDER_CHANGED")end
local function EmitD()OS.Emit("DRIVERS_CHANGED")end
local function PosInt(v,cap)
 local n=max(0,floor(Num(v,0)))
 return(cap and n>cap)and cap or n
end
local function Rank(s)return SR[Str(s,""):lower()]or 0 end
local function BoolCall(fn,...)
 if not IsFn(fn)then return false end
 local ok,r=pcall(fn,...)
 return(ok and not IsSec(r)and r)and true or false
end
local function InGrp()return BoolCall(IsInGroup)end
local function InRaid()return BoolCall(IsInRaid)end
local function ZoneTxt()
 if IsFn(GetRealZoneText)then local ok,z=pcall(GetRealZoneText);if ok then return Str(z,"")end end
 return""
end
local function SubZoneTxt()
 if IsFn(GetSubZoneText)then local ok,z=pcall(GetSubZoneText);if ok then return Str(z,"")end end
 return""
end
local function GrpCount()
 local n=40
 if IsFn(GetNumGroupMembers)then
  local ok,c=pcall(GetNumGroupMembers)
  if ok and not IsSec(c)and type(c)=="number"and c>0 and c<=40 then n=floor(c)end
 end
 return n
end
local function StripDash(k)return(k:gsub("%-+$",""))end
local function KeyEq(k1,k2)
 if not k1 or not k2 or k1==""or k2==""then return false end
 if k1==k2 then return true end
 local a,b=StripDash(k1),StripDash(k2)
 if a==""or b==""then return false end
 if a==b then return true end
 if OS.PlayerRealm()==""or a:find(" ",1,true)or b:find(" ",1,true)then
  return a:gsub("%s+","-")==b:gsub("%s+","-")
 end
 return false
end
local function MatchUnit(pfx,cnt,key)
 for i=1,cnt do
  local tok=pfx..i
  local k=OS.UnitFullNameKey(tok)
  if k and KeyEq(k,key)then return tok end
 end
end
local function FindGrpUnit(key)
 if not key or key==""then return nil end
 if InRaid()then local t=MatchUnit("raid",GrpCount(),key);if t then return t end end
 return MatchUnit("party",4,key)
end
local function CharKey()
 local p,r=Key(OS.PlayerName()),OS.PlayerRealm():lower()
 return(p==""and"default"or p).."@"..r
end
local function SummonLeft()
 local fn=(IsTbl(C_SummonInfo)and C_SummonInfo.GetSummonConfirmTimeLeft)or GetSummonConfirmTimeLeft
 if not IsFn(fn)then return nil end
 local ok,t=pcall(fn)
 return(ok and not IsSec(t)and type(t)=="number")and t or nil
end
local function SummonWho()
 local fn=(IsTbl(C_SummonInfo)and C_SummonInfo.GetSummonConfirmSummoner)or GetSummonConfirmSummoner
 if not IsFn(fn)then return nil end
 local ok,nm=pcall(fn)
 return(ok and not IsSec(nm)and IsStr(nm)and nm~="")and Clean(nm)or nil
end
local function ClearSummon()Rider.pendingSummon,Rider.pendingSummonFrom=false,nil end
local function HydrateSummon()
 local a=Rider.active
 if not a or a.stage=="done"or a.arrivalSent or(Rank(a.stage)>=SR.summon_accepted and a.stage~="paid")then return false end
 local tl=SummonLeft()
 if tl and tl>0 then Rider.pendingSummon,Rider.pendingSummonFrom=true,SummonWho()or a.driver;return true end
 return false
end
local function ClearPending(clrTr)
 Rider.pendingInviteFrom=nil;ClearSummon()
 if clrTr then tr.isPeer,tr.offered=false,0 end
end
local function StopT(t)if t and IsFn(t.Cancel)then t.Cancel()end;return nil end
local function StopResend()resendTmr=StopT(resendTmr)end
local function StopArrTmr()arrTmr=StopT(arrTmr)end
local function StopFreeQrTmr()freeQrTmr=StopT(freeQrTmr)end
local function StopPendFailover()pendFailoverTmr=StopT(pendFailoverTmr);pendFailover=nil end
local function ClearTimers()StopResend();StopFreeQrTmr();timeoutTmr=StopT(timeoutTmr)end
local TryNextCand,ArmTimeout,ArmFreeQrTimeout,DropQbCache,CheckArrival,SaveAct,TryAutoLeave,PeerInGroup,PromoteIfPeerInGroup
local function MapGet(t,k)local v=t[k];if v~=nil then return v end;local a=OS.AltRealmlessKey(k);return a and t[a]or nil end
local function MapDel(t,k)
 local c=false
 if t[k]~=nil then t[k],c=nil,true end
 local a=OS.AltRealmlessKey(k);if a and t[a]~=nil then t[a],c=nil,true end;return c
end
local function CancelSuReq(t)local su=Host and Host.Get("sumunion");return(su and IsFn(su.CancelPendingReq)and su.CancelPendingReq(t))and true or false end
local function FreeCdMap(nowE)
 EnsureDB()
 local tbl=RDb().freeCooldown
 if not IsTbl(tbl)then tbl={};RDb().freeCooldown=tbl;return tbl,nil end
 local soon=nil
 for k,exp in pairs(tbl)do
  local e=PosInt(exp)
  if e<=nowE then tbl[k]=nil elseif not soon or e<soon then soon=e end
 end
 return tbl,soon
end
local function IsSu(a)return a~=nil and a.adapterId=="sumunion"end
local function FreeLbl(a)return(a and(a.isQuickRide or a.adapterId=="sumunion"or a.adapterId=="wyft"or a.gifted))and"Free"or nil end
Rider.PriceZeroLabel=FreeLbl
local function CanQr(d)
 if not d or d.quickRide~=true then return false end
 if d.adapterId=="native"then return true end
 if IsTbl(d.sources)then for i=1,#d.sources do if d.sources[i]=="native"then return true end end end
 return false
end
local function IsFreeQr(a)return a~=nil and a.isQuickRide==true and PosInt(a.price)==0 end
local function SetFreeCd(a)
 if not IsFreeQr(a)or not a.driverKey or a.driverKey==""then return end
 EnsureDB()
 if not IsTbl(RDb().freeCooldown)then RDb().freeCooldown={}end
 RDb().freeCooldown[a.driverKey]=Epoch()+FREE_QR_COOLDOWN_TTL
 DropQbCache()
end
local function ClearFreeCd(a)
 if not a or not a.driverKey or a.driverKey==""then return end
 local t=OS.db and OS.db.rider and RDb().freeCooldown
 if IsTbl(t)and MapDel(t,a.driverKey)then DropQbCache()end
end
local function FreeExhausted(destOrKey)
 DropQbCache()
 local _,dk=Places.Normalize(destOrKey)
 if dk~=""then
  local list=Rider.GetQuickBookLocations()
  for i=1,#list do
   local loc=list[i]
   if loc.key==dk then
    if loc.qrAvailable and not loc.qrIsFree and loc.qrPrice and loc.qrPrice>0 then
     Print("Free Quick Ride unavailable — paid Quick Ride is "..FM(loc.qrPrice).." (click again to book)")
    end
    break
   end
  end
 end
 EmitD()
end
local function SendCancelRec(a)
 if not a or not a.id or not a.driverKey or IsSu(a)then return end
 local tgt=a.rawDriver or a.driver
 local ok=Host.SendCancel(a.adapterId,tgt,a.id)and true or false
 local now,cnt,oldId,oldTs=Now(),0,nil,nil
 for id,rc in pairs(cancels)do
  if(now-rc.ts)>CANCEL_TTL then cancels[id]=nil
  else cnt=cnt+1;if not oldTs or rc.ts<oldTs then oldId,oldTs=id,rc.ts end end
 end
 if cnt>=MAX_CANCELS and oldId and not cancels[a.id]then cancels[oldId]=nil end
 cancels[a.id]={id=a.id,adapterId=a.adapterId,target=tgt,driverKey=a.driverKey,sent=ok,retries=0,lastRetryAt=ok and now or 0,ts=now}
end
local function RetryCancel(rc,now)
 if Host.SendCancel(rc.adapterId,rc.target,rc.id)then rc.sent,rc.retries,rc.lastRetryAt=true,rc.retries+1,now end
end
local function FailActive(a,fo,wp,hs)
 local wf,dest=IsFreeQr(a),a.dest
 if IsSu(a)then CancelSuReq(a.rawDriver or a.driver)end
 SetFreeCd(a);ClearTimers();StopArrTmr();StopPendFailover()
 Rider.active=nil;ClearPending(true);SaveAct()
 if wp then TryAutoLeave(wp,hs)end
 EmitR()
 if fo and qb then
  if wp and(InGrp()or InRaid())then
   if not IsTM()and(OS.db and OS.db.rider and RDb().autoLeaveOnCancel)then
    pendFailover={wasFree=wf,dest=dest}
    pendFailoverTmr=OS.After(2,function()
     local pf=pendFailover;pendFailover,pendFailoverTmr=nil,nil
     if not pf or Rider.active or not qb then return end
     if not(InGrp()or InRaid())then TryNextCand()else qb=nil;if pf.wasFree then FreeExhausted(pf.dest)end end
    end)
   else qb=nil;if wf then FreeExhausted(dest)end end
  else TryNextCand()end
 else
  if not fo then qb=nil end
  if wf then FreeExhausted(dest)end
 end
end
local function CopyActive(a)
 local crew={}
 if IsTbl(a.crewKeys)then for k,v in pairs(a.crewKeys)do if v then crew[k]=true end end end
 return{
  id=a.id,driver=a.driver,rawDriver=a.rawDriver or a.driver,driverKey=a.driverKey,adapterId=a.adapterId,
  dest=a.dest,destMapID=PosInt(a.destMapID),price=a.price,requestedPrice=a.requestedPrice or a.price,maxPrice=a.maxPrice,
  priceVerified=a.priceVerified and true or false,paid=a.paid and true or false,status=a.status,stage=a.stage,
  queuePos=a.queuePos or 0,eta=a.eta or 0,epochTs=a.epochTs or Epoch(),acceptedAt=OS.OptNum(a.acceptedAt),
  expiresAt=Epoch()+ACTIVE_TTL,resent=a.resent and true or false,arrivalSent=a.arrivalSent and true or false,
  _arrivedLocal=a._arrivedLocal and true or nil,_needLanded=a._needLanded and true or nil,
  _needSummonAcc=a._needSummonAcc and true or nil,_testMode=a._testMode and true or nil,
  fromZone=a.fromZone or"",fromSubZone=a.fromSubZone or"",payee=a.payee,thanked=a.thanked and true or false,
  isQuickRide=a.isQuickRide and true or false,freePromised=a.freePromised and true or false,
  gifted=a.gifted and true or false,startedInGroup=a.startedInGroup and true or false,_recorded=a._recorded and true or false,crewKeys=crew,
 }
end
SaveAct=function()
 EnsureDB();if not IsTbl(RDb().activeByChar)then RDb().activeByChar={}end
 local ck=CharKey()
 if Rider.active then Rider.active.expiresAt=Epoch()+ACTIVE_TTL;RDb().activeByChar[ck]=CopyActive(Rider.active)else RDb().activeByChar[ck]=nil end
end
function Rider.RestoreActive()
 EnsureDB();if not IsTbl(RDb().activeByChar)then RDb().activeByChar={};return nil end
 local nowE=Epoch()
 for k,e in pairs(RDb().activeByChar)do if not IsTbl(e)or nowE>Num(e.expiresAt,0)or e.stage=="done"then RDb().activeByChar[k]=nil end end
 local sv=RDb().activeByChar[CharKey()]
 if IsTbl(sv)and sv.id and sv.driverKey then
  local lim=sv.isQuickRide and QR_TIMEOUT_DELAY or(PosInt(sv.queuePos)>0 and QUEUE_TIMEOUT or TIMEOUT_DELAY)
  local el,acc=max(0,nowE-Num(sv.epochTs,nowE)),(sv.priceVerified or Rank(sv.stage)>=SR.ingroup)
  if sv.status=="requested"and not acc and el>lim then RDb().activeByChar[CharKey()]=nil;return nil end
  local r=CopyActive(sv);r.expiresAt=Num(sv.expiresAt,nowE+ACTIVE_TTL)
  if r.status=="requested"and acc then r.status="accepted"end
  ClearTimers();Rider.active=r;PromoteIfPeerInGroup(r)
  if r.status=="requested"or(IsSu(r)and Rank(r.stage)<SR.ingroup and not PeerInGroup(r))then
   local accAt=IsSu(r)and r.status=="accepted"and OS.OptNum(r.acceptedAt)or nil
   local rem=IsSu(r)and r.status=="accepted"and(accAt and(65-max(0,nowE-accAt))or(65-el))or(lim-el)
   ArmTimeout(r.id,max(1,rem),r.isQuickRide)
  end
  HydrateSummon()
  if IsFreeQr(r)and r.status=="accepted"and not r.arrivalSent and Rank(r.stage)<SR.summon_accepted and not Rider.pendingSummon then
   ArmFreeQrTimeout(r.id,max(1,FREE_QR_SUMMON_TIMEOUT-max(0,nowE-(OS.OptNum(r.acceptedAt)or Num(r.epochTs,nowE)))))
  end
  EmitR();return Rider.active
 end
 return nil
end
local function QualifyDriverRealm(a,raw)
 local s=Full(raw)
 if s==""or s:find("-",1,true)then return s end
 local rlm=a and Full(a.rawDriver or""):match("^.-%-(.+)$")or nil
 return(rlm and rlm~="")and(s.."-"..rlm)or s
end
local function AddCrewKey(a,raw)
 if not a or not raw then return end
 local k=Key(QualifyDriverRealm(a,raw))
 if k==""or k==a.driverKey then return end
 if not IsTbl(a.crewKeys)then a.crewKeys={}end
 if a.crewKeys[k]then return end
 local n=0;for _ in pairs(a.crewKeys)do n=n+1 end
 if n<6 then a.crewKeys[k]=true end
end
local function IsPeer(a,nm)
 if not a then return false end
 local k=Key(nm)
 if k==""then return false end
 if KeyEq(k,a.driverKey)then return true end
 if IsTbl(a.crewKeys)then
  if a.crewKeys[k]then return true end
  for ck,on in pairs(a.crewKeys)do if on and KeyEq(k,ck)then return true end end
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
PeerInGroup=function(a)
 if not a or not(InGrp()or InRaid())then return false end
 if InRaid()and ScanPeers(a,"raid",GrpCount())then return true end
 return ScanPeers(a,"party",4)
end
local function DoLeaveParty()
 if IsTM()then
  if OS.TestMode and IsFn(OS.TestMode.SimulateLeave)then return OS.TestMode.SimulateLeave()end
  Print("[Test Mode] Simulated leaving party.");return true
 end
 if IsRes()then return false,"restricted"end
 if IsTbl(C_PartyInfo)and IsFn(C_PartyInfo.LeaveParty)then return pcall(C_PartyInfo.LeaveParty)and true or false
 elseif IsFn(LeaveParty)then return pcall(LeaveParty)and true or false end
 return false,"unavailable"
end
TryAutoLeave=function(wasPeer,hadSummon)
 if IsTM()or not wasPeer or not(OS.db and OS.db.rider and RDb().autoLeaveOnCancel)or not(InGrp()or InRaid())then return end
 if hadSummon then
  if not InCbt()and not IsRes()then
   local cfn=(IsTbl(C_SummonInfo)and C_SummonInfo.CancelSummon)or CancelSummon
   if IsFn(cfn)then pcall(cfn)end
   if IsFn(StaticPopup_Hide)then pcall(StaticPopup_Hide,"CONFIRM_SUMMON")end
  end
  OS.After(0.2,function()
   if not Rider.active and(InGrp()or InRaid())then
    local ok,err=DoLeaveParty();if not ok and err=="restricted"then defLeave=true end
   end
  end)
  return
 end
 local ok,err=DoLeaveParty();if not ok and err=="restricted"then defLeave=true end
end
local function CancelActive(autoLeave)
 ClearTimers();StopArrTmr();StopPendFailover()
 local a=Rider.active
 if not a then return false end
 local wasPeer,hadSummon=autoLeave and PeerInGroup(a)or false,Rider.pendingSummon
 local wasFree=IsFreeQr(a)and not a.arrivalSent
 if wasFree then SetFreeCd(a)end
 if IsSu(a)then CancelSuReq(a.rawDriver or a.driver)end
 SendCancelRec(a);Rider.active=nil;ClearPending(true);SaveAct()
 if autoLeave then TryAutoLeave(wasPeer,hadSummon)end
 EmitR()
 if autoLeave and wasFree then EmitD()end
 return true
end
ArmTimeout=function(reqId,delay,isQr)
 if timeoutTmr and IsFn(timeoutTmr.Cancel)then timeoutTmr.Cancel()end
 timeoutTmr=OS.After(delay,function()
  local a=Rider.active
  if not a or a.id~=reqId then return end
  if a.status~="requested"and not(IsSu(a)and Rank(a.stage)<SR.ingroup and not PeerInGroup(a))then return end
  Print(isQr and(a.driver.." did not accept Quick Ride in time.")or(a.driver.." did not reply within "..floor(delay).."s."))
  SendCancelRec(a);FailActive(a,true)
 end)
end
ArmFreeQrTimeout=function(reqId,delay)
 StopFreeQrTmr()
 freeQrTmr=OS.After(delay or FREE_QR_SUMMON_TIMEOUT,function()
  freeQrTmr=nil
  local a=Rider.active
  if not a or a.id~=reqId or not IsFreeQr(a)or a.arrivalSent or Rank(a.stage)>=SR.summon_accepted or Rider.pendingSummon then return end
  Print(a.driver.." did not summon within 90s.")
  local wp,hs=PeerInGroup(a),Rider.pendingSummon
  SendCancelRec(a);FailActive(a,true,wp,hs)
 end)
end
PromoteIfPeerInGroup=function(a)
 if not a then return false end
 local rk=Rank(a.stage)
 if(a.status=="requested"or rk<SR.ingroup or Rider.pendingInviteFrom~=nil)and PeerInGroup(a)then
  if a.status=="requested"and a.startedInGroup then return false end
  local ch,drop=false,not IsFreeQr(a)and(IsSu(a)or a.priceVerified)
  if a.status=="requested"then
   ClearTimers();if IsFreeQr(a)then ArmFreeQrTimeout(a.id)elseif drop then qb=nil end
   a.status,a.acceptedAt,ch="accepted",a.acceptedAt or Epoch(),true
   if IsSu(a)then a.priceVerified=true;if not IsFreeQr(a)then qb=nil end end
  elseif drop then ClearTimers();qb=nil end
  if Rider.pendingInviteFrom~=nil then Rider.pendingInviteFrom,ch=nil,true end
  if a.stage~="failed"and rk<SR.ingroup then a.stage,ch="ingroup",true;if not IsFreeQr(a)and(IsSu(a)or a.priceVerified)then qb=nil end end
  if ch then SaveAct()end;return ch
 end
 return false
end
local function ArmTimers(reqId,ref,req)
 ClearTimers()
 local isQr=(req and req.isQuickRide)and true or false
 if not isQr and not IsSu(ref)then
  resendTmr=OS.After(RESEND_DELAY,function()
   local a=Rider.active
   if not a or a.id~=reqId or a.status~="requested"or a.resent or IsSu(a)then return end
   a.resent=true;SaveAct();Host.SendRequest(ref,req)
  end)
 end
 ArmTimeout(reqId,isQr and QR_TIMEOUT_DELAY or TIMEOUT_DELAY,isQr)
end
function Rider.BookDriver(driver,internalFallback,opts)
 if not IsTbl(driver)or not driver.name then return false,"invalid"end
 opts=IsTbl(opts)and opts or{}
 if driver.readOnly then Print(driver.name.." is a [Chat] listing. Use Whisper to contact manually.");return false,"readonly"end
 if driver.state=="paused"then return false,"paused"end
 local raw=Full(driver.rawName or driver.name)
 local dk,sk=Key(raw),Key(OS.PlayerName())
 if dk==""or(sk~=""and dk==sk)or OS.IsSelf(raw)then Print("You cannot book yourself.");return false,"self"end
 if OS.Block and OS.Block.IsBlocked(raw,"driver")then Print(Clean(raw).." is on your blocklist.");return false,"blocked"end
 if OS.PlayerIsDead()then Print("Cannot book a summon while dead or ghost.");return false,"dead"end
 if InCbt()or IsRes()then Print("Cannot book a summon while in combat or restricted.");return false,"combat"end
 local inGrp=InGrp()or InRaid()
 local startedInGrp=inGrp and(FindGrpUnit(dk)~=nil)
 if inGrp and not startedInGrp then Print("Leave your current group before booking a summon with another driver.");return false,"in_group"end
 local isQr=opts.isQuickRide and true or false
 local reqP=PosInt((isQr and opts.overridePrice~=nil)and opts.overridePrice or driver.price)
 if IsFn(Host.CanSendRequest)and not Host.CanSendRequest(driver,isQr)then return false,"no_adapter"end
 if not internalFallback then qb=nil;StopPendFailover()end
 defLeave=false
 if Rider.active then
  if Rank(Rider.active.stage)<SR.arrived then CancelActive(false)
  else ClearTimers();StopArrTmr();StopPendFailover();Rider.active=nil;ClearPending(true);SaveAct()end
 end
 local fz,fsz=ZoneTxt(),SubZoneTxt()
 local req={id=OS.NewId(),dest=driver.dest or"",price=reqP,isQuickRide=isQr,fromZone=fz}
 local ok,adId,sendErr=Host.SendRequest(driver,req)
 if not ok then
  if sendErr=="cooldown"then Print("Please wait before messaging "..Clean(raw).." again.")
  elseif sendErr=="rate_limit"then Print("Summoners Union request limit reached (5 per 10m). Try again shortly.")end
  return false,sendErr or"send_failed"
 end
 local nowE=Epoch()
 local freePromised=(driver.quickRide==true and reqP==0)and true or false
 Rider.active={
  id=req.id,driver=Clean(raw),rawDriver=raw,driverKey=dk,
  adapterId=adId or driver.adapterId or"native",dest=req.dest,destMapID=PosInt(driver.mapID),
  price=req.price,requestedPrice=req.price,maxPrice=opts.maxAcceptedPrice~=nil and PosInt(opts.maxAcceptedPrice)or nil,
  priceVerified=false,paid=false,isQuickRide=isQr,freePromised=freePromised,gifted=false,
  startedInGroup=startedInGrp,_testMode=IsTM()and true or nil,
  status="requested",stage="queued",queuePos=0,eta=0,epochTs=nowE,expiresAt=nowE+ACTIVE_TTL,
  resent=false,arrivalSent=false,fromZone=fz,fromSubZone=fsz,crewKeys={},
 }
 EnsureDB()
 if Rider.GetRideBounty()then Rider.CancelRideBounty("booked")end
 SaveAct()
 ArmTimers(req.id,{name=raw,rawName=raw,adapterId=Rider.active.adapterId,sources=driver.sources},req)
 EmitR()
 if IsTM()and OS.TestMode and IsFn(OS.TestMode.OnRiderBook)then pcall(OS.TestMode.OnRiderBook,driver,req.dest,req.price,isQr)end
 return true,Rider.active
end
local function StartSeqBook(cands,opts)
 opts=IsTbl(opts)and opts or{}
 local maxT,maxP,isQr,pool=opts.maxTries or QUICKBOOK_MAX_TRIES,opts.maxAcceptedPrice,opts.isQuickRide and true or false,{}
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
  local ok,res=Rider.BookDriver(pool[i],true,opts)
  if ok then qb.tries=qb.tries+1;return true,res end
  if res=="dead"or res=="combat"or res=="in_group"then qb=nil;return false,res end
 end
 qb=nil;if opts.isFreeQr then FreeExhausted(opts.exactDestKey)end
 return false,"send_failed"
end
TryNextCand=function()
 if not qb or not IsTbl(qb.cands)then return false end
 local opts,maxP,dk,maxT=qb.opts or{},qb.maxP,qb.destKey,qb.maxT or QUICKBOOK_MAX_TRIES
 if(qb.tries or 0)>=maxT then qb=nil;if opts.isFreeQr then FreeExhausted(dk)end;return false,"exhausted"end
 local liveList,liveByKey=Host.GetDrivers("",false),{}
 for i=1,#liveList do local d=liveList[i];if d then local k=Key(d.key or d.name);if k~=""then liveByKey[k]=d end end end
 local nowE=Epoch()
 local freeCd=opts.isFreeQr and FreeCdMap(nowE)or nil
 while qb.idx<#qb.cands and(qb.tries or 0)<maxT do
  qb.idx=qb.idx+1
  local c=qb.cands[qb.idx]
  local ck=Key(c.key or c.name)
  local lv=MapGet(liveByKey,ck)
  if lv and not lv.readOnly and lv.state=="open"and(lv.seats==nil or Num(lv.seats,1)>0)then
   local lp=PosInt(lv.price)
   local qrOk=(not opts.isQuickRide)or(CanQr(lv)and Num(lv.queue,0)==0 and((opts.isFreeQr and lp==0 and((freeCd and MapGet(freeCd,ck))or 0)<=nowE)or(not opts.isFreeQr and lp>0)))
   local cp=opts.isQuickRide and Num(opts.overridePrice,lp)or lp
   local lk=lv.destKey;if not lk or lk==""then _,lk=Places.Normalize(lv.dest)end
   if qrOk and(not dk or lk==dk)and(maxP==nil or(cp<=maxP and(opts.isQuickRide or maxP==0 or cp>0)))then
    local ok,res=Rider.BookDriver(lv,true,opts)
    if ok then qb.tries=(qb.tries or 0)+1;Print("Trying next driver: "..lv.name..".");return true,res end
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
DropQbCache=function()ResetQbCache(nil,nil,nil,nil,nil,nil)end
for _,ev in ipairs({"DRIVERS_CHANGED","BLOCKLIST_CHANGED","TESTMODE_CHANGED","DB_READY"})do OS.On(ev,DropQbCache)end
local function Shuffle(arr)for i=#arr,2,-1 do local j=math.random(1,i);arr[i],arr[j]=arr[j],arr[i]end end
function Rider.GetQuickBookLocations(opts)
 EnsureDB()
 opts=IsTbl(opts)and opts or{}
 local sk,fac=Key(OS.PlayerName()),OS.PlayerFaction()
 local flt=Str(opts.filter,""):lower():match("^%s*(.-)%s*$")or""
 local nowE,hour=Epoch(),OS.CurrentHour()
 local ver=IsFn(Host.GetDriversVersion)and Host.GetDriversVersion()or nil
 if ver~=nil then
  if qbCache.ver~=ver or qbCache.hour~=hour or qbCache.selfKey~=sk or qbCache.faction~=fac
   or(qbCache.nextLdExp~=nil and nowE>=qbCache.nextLdExp)
   or(qbCache.nextFreeCdExp~=nil and nowE>=qbCache.nextFreeCdExp)then
   ResetQbCache(ver,hour,sk,fac,nil,nil)
  end
  local hit=qbCache.entries[flt];if hit then return hit.list,hit.meta end
 end
 local raw=Host.GetDrivers("",false)
 local ld,isLd,nextLd=(OS.db.rider and RDb().letDown)or{},FS.IsLetDownActive,nil
 for _,ts in pairs(ld)do
  if type(ts)=="number"and isLd(ts,nowE)then local e=floor(ts)+86401;if not nextLd or e<nextLd then nextLd=e end end
 end
 local freeCd,nextCd=FreeCdMap(nowE)
 local buckets,keys={},{}
 for i=1,#raw do
  local d=raw[i]
  if sk==""or d.key~=sk then
   local dk,dn=d.destKey,d.dest
   if not dk or dk==""then dn,dk=Places.Normalize(d.dest)end
   if dk and dk~=""then
    local b=buckets[dk]
    if not b then
     local p=Places.ByKey(dk)
     local ax,ay=Places.MiniMapPos(p or dk)
     b={key=dk,name=(p and p.name)or dn or dk,zone=(p and p.zone)or"",ax=ax,ay=ay,freeQr={},paidQr={},paidP={},norm={{},{},{},{},{}}}
     buckets[dk],keys[#keys+1]=b,dk
    end
    local seatsOk=(d.seats==nil)or(Num(d.seats,1)>0)
    if CanQr(d)and not d.readOnly and d.state=="open"and seatsOk and d.queue==0 then
     local dp=PosInt(d.price)
     if dp==0 then if(MapGet(freeCd,d.key)or 0)<=nowE then b.freeQr[#b.freeQr+1]=d end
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
   for j=1,qrN do local dk=qrD[j].key;lm[dk]=isLd(MapGet(ld,dk),nowE);hm[dk]=FS.TieHash(dk,b.key,hour)end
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
    for j=1,#wl do if not isLd(MapGet(ld,wl[j].key),nowE)then allP=false;break end end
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
  local pv=Host.GetDriversVersion()
  if pv~=nil then
   if qbCache.ver~=pv or qbCache.hour~=hour or qbCache.selfKey~=sk or qbCache.faction~=fac or qbCache.count>=16 then
    ResetQbCache(pv,hour,sk,fac,nextLd,nextCd)
   else qbCache.nextLdExp,qbCache.nextFreeCdExp=nextLd,nextCd end
   qbCache.entries[flt],qbCache.count={list=sorted,meta=meta},qbCache.count+1
  end
 end
 return sorted,meta
end
function Rider.QuickRideLocation(destKey,shownQrPrice)
 local list,loc=Rider.GetQuickBookLocations(),nil
 for i=1,#list do if list[i].key==destKey then loc=list[i];break end end
 if not loc or not loc.qrAvailable then
  Print("No Quick Ride available for "..Str(destKey,"location")..".");EmitD();return false,"no_quickride"
 end
 if shownQrPrice~=nil and loc.qrPrice>shownQrPrice then
  Print("Quick Ride price changed to "..FM(loc.qrPrice,"Free").." — click again to confirm.")
  EmitD();return false,"price_changed",loc.qrPrice
 end
 EnsureDB()
 local ld,isLd,nowE=(OS.db.rider and RDb().letDown)or{},FS.IsLetDownActive,Epoch()
 local cln,pen,src,pool={},{},loc.qrDrivers or{},{}
 for i=1,#src do local d=src[i];if isLd(MapGet(ld,d.key),nowE)then pen[#pen+1]=d else cln[#cln+1]=d end end
 Shuffle(cln);Shuffle(pen)
 for i=1,#cln do pool[#pool+1]=cln[i]end
 for i=1,#pen do pool[#pool+1]=pen[i]end
 return StartSeqBook(pool,{exactDestKey=destKey,overridePrice=loc.qrPrice,maxAcceptedPrice=loc.qrPrice,isQuickRide=true,isFreeQr=loc.qrIsFree,maxTries=QR_MAX_TRIES})
end
function Rider.QuickBookLocation(destKey,shownPrice)
 EnsureDB()
 local raw,sk,cands,qC=Host.GetDrivers("",false),Key(OS.PlayerName()),{},{}
 for i=1,#raw do
  local d=raw[i]
  local dk=d.destKey;if not dk or dk==""then _,dk=Places.Normalize(d.dest)end
  if dk==destKey and not d.readOnly and d.state=="open"and(d.seats==nil or Num(d.seats,1)>0)and d.key~=sk then
   if Num(d.queue,0)==0 then cands[#cands+1]=d else qC[#qC+1]=d end
  end
 end
 for i=1,#qC do cands[#cands+1]=qC[i]end
 if#cands==0 then EmitD();return false,"none"end
 local top=cands[1]
 if shownPrice~=nil and top.price>shownPrice then
  Print("Price changed to "..FM(top.price).." — click again to confirm.")
  EmitD();return false,"price_changed",top.price
 end
 return StartSeqBook(cands,{exactDestKey=destKey,maxAcceptedPrice=top.price,isQuickRide=false})
end
function Rider.Cancel()qb=nil;StopPendFailover();return CancelActive(true)end
function Rider.EndRide()
 local a=Rider.active
 if not a then return false end
 if a._needLanded and not a.arrivalSent and not IsSu(a)and not IsRes()then
  if Host.SendLanded(a.adapterId,a.rawDriver or a.driver,a.id)then a.arrivalSent,a._needLanded=true,nil end
 end
 if Rank(a.stage)<SR.arrived or(IsFreeQr(a)and not a.arrivalSent and not a._arrivedLocal)then return Rider.Cancel()end
 qb=nil;StopPendFailover();ClearTimers();StopArrTmr();Rider.active=nil;ClearPending(true);SaveAct();EmitR()
 return true
end
function Rider.OpenTradeWithDriver()
 local a=Rider.active
 if not a then return false,"no_active"end
 if IsTM()then
  if OS.TestMode and IsFn(OS.TestMode.SimulateTrade)then return OS.TestMode.SimulateTrade(a.rawDriver or a.driver)end
  Print("[Test Mode] Simulated opening trade with "..Str(a.driver,"driver").." ("..FM(a.price,FreeLbl(a))..").");return true
 end
 if InCbt()or IsRes()then Print("Cannot open trade during combat.");return false,"combat"end
 local u=(a.payee and a.payee~="")and FindGrpUnit(Key(a.payee))or FindGrpUnit(a.driverKey)
 if not u and IsTbl(a.crewKeys)then for k,on in pairs(a.crewKeys)do if on then u=FindGrpUnit(k);if u then break end end end end
 if not u then Print(a.driver.." is not in your party or raid.");return false,"not_in_group"end
 if IsFn(CheckInteractDistance)then
  local ok,near=pcall(CheckInteractDistance,u,2)
  if not ok or IsSec(near)or not near then Print(a.driver.." is too far away to trade.");return false,"out_of_range"end
 end
 if not IsFn(InitiateTrade)then return false,"unavailable"end
 if not pcall(InitiateTrade,u)then return false,"trade_failed"end
 return true
end
function Rider.AcceptPendingInvite()
 if not Rider.pendingInviteFrom then return false,"no_invite"end
 if IsTM()then
  if OS.TestMode and IsFn(OS.TestMode.SimulateAccept)then OS.TestMode.SimulateAccept()
  else Print("[Test Mode] Simulated accepting invite from "..Str(Rider.pendingInviteFrom,"driver")..".")end
  Rider.pendingInviteFrom=nil;EmitR();return true
 end
 if IsRes()then return false,"restricted"end
 local fn=(IsTbl(C_PartyInfo)and IsFn(C_PartyInfo.AcceptGroup)and C_PartyInfo.AcceptGroup)or(IsFn(AcceptGroup)and AcceptGroup)or nil
 if not fn then return false,"unavailable"end
 if not pcall(fn)then return false,"failed"end
 if Rider.active then Rider.active._acceptSentAt=Now()end
 if IsFn(StaticPopup_FindVisible)then
  for _,w in ipairs({"PARTY_INVITE","PARTY_INVITE_XREALM"})do
   local ok,dlg=pcall(StaticPopup_FindVisible,w)
   if ok and IsTbl(dlg)then dlg.inviteAccepted=1 end
  end
 end
 if IsFn(StaticPopup_Hide)then pcall(StaticPopup_Hide,"PARTY_INVITE");pcall(StaticPopup_Hide,"PARTY_INVITE_XREALM")end
 Rider.pendingInviteFrom=nil
 if Rider.active and Rank(Rider.active.stage)<SR.invited then Rider.active.stage="invited";SaveAct()end
 EmitR();return true
end
local function OnSummonOk()
 local a=Rider.active
 if not a or not Rider.pendingSummon or IsRes()or OS.PlayerIsDead()then return end
 ClearSummon();StopFreeQrTmr();qb=nil
 a.fromMapID,a.fromX,a.fromY=Places.Coords()
 if IsSu(a)or Host.SendSummonAccepted(a.adapterId,a.rawDriver or a.driver,a.id)then a._needSummonAcc=nil else a._needSummonAcc=true end
 if Rank(a.stage)<SR.summon_accepted then a.stage=a.paid and"paid"or"summon_accepted"end
 SaveAct();StopArrTmr()
 local rid=a.id
 arrTmr=OS.After(3,function()
  arrTmr=nil
  local c=Rider.active
  if not c or c.id~=rid or c.arrivalSent or Rank(c.stage)<SR.summon_accepted then return end
  local mv,cm,cx,cy=false,Places.Coords()
  if cm>0 and c.fromMapID and c.fromMapID>0 then
   local dx,dy=cx-Num(c.fromX,0),cy-Num(c.fromY,0)
   if cm~=c.fromMapID or(dx*dx+dy*dy)>=0.0004 then mv=true end
  end
  if not mv and IsFn(CheckInteractDistance)then
   local u=FindGrpUnit(c.driverKey)
   if u then local ok,nr=pcall(CheckInteractDistance,u,2);if ok and not IsSec(nr)and nr then mv=true end end
  end
  if mv then CheckArrival("INTRA_SUBZONE")end
 end)
 EmitR()
end
local function OnAcceptGrp()
 local a=Rider.active
 if a then a._acceptSentAt=Now()end
end
local function OnDeclineGrp()
 if not Rider.pendingInviteFrom then return end
 Rider.pendingInviteFrom=nil
 local a=Rider.active
 if a and IsSu(a)and not InGrp()and not InRaid()and not PeerInGroup(a)then
  Print(a.driver.."'s invite was declined.");FailActive(a,true);return
 end
 EmitR()
end
if IsFn(hooksecurefunc)then
 if IsTbl(C_SummonInfo)and IsFn(C_SummonInfo.ConfirmSummon)then pcall(hooksecurefunc,C_SummonInfo,"ConfirmSummon",OnSummonOk)end
 if IsFn(ConfirmSummon)then pcall(hooksecurefunc,"ConfirmSummon",OnSummonOk)end
 if IsTbl(C_PartyInfo)and IsFn(C_PartyInfo.AcceptGroup)then pcall(hooksecurefunc,C_PartyInfo,"AcceptGroup",OnAcceptGrp)end
 if IsFn(AcceptGroup)then pcall(hooksecurefunc,"AcceptGroup",OnAcceptGrp)end
 if IsTbl(C_PartyInfo)and IsFn(C_PartyInfo.DeclineGroup)then pcall(hooksecurefunc,C_PartyInfo,"DeclineGroup",OnDeclineGrp)end
 if IsFn(DeclineGroup)then pcall(hooksecurefunc,"DeclineGroup",OnDeclineGrp)end
end
function Rider.AcceptPendingSummon()
 if not Rider.pendingSummon then return false,"no_summon"end
 if IsTM()then
  if OS.TestMode and IsFn(OS.TestMode.SimulateSummon)then OS.TestMode.SimulateSummon()
  else Print("[Test Mode] Simulated accepting summon to "..Str(Rider.active and Rider.active.dest,"destination")..".")end
  ClearSummon();if Rider.active then SaveAct()end;EmitR();return true
 end
 if IsRes()then return false,"restricted"end
 if OS.PlayerIsDead()then return false,"dead"end
 local tl=SummonLeft()
 if tl~=nil and tl<=0 then ClearSummon();EmitR();return false,"expired"end
 local fn=(IsTbl(C_SummonInfo)and C_SummonInfo.ConfirmSummon)or ConfirmSummon
 if not IsFn(fn)then return false,"unavailable"end
 if not pcall(fn)then return false,"failed"end
 if IsFn(StaticPopup_Hide)then pcall(StaticPopup_Hide,"CONFIRM_SUMMON")end
 OnSummonOk();return true
end
function Rider.ToggleFav(name)
 local k=Key(name);if k==""then return false end
 EnsureDB()
 local t=RDb().favs;if not IsTbl(t)then t={};RDb().favs=t end
 if MapGet(t,k)then MapDel(t,k);EmitD();return false end
 t[k]=true;EmitD();return true
end
function Rider.ClearLetDown(name)
 EnsureDB()
 local t=RDb().letDown;if not IsTbl(t)then return false end
 if name==nil then RDb().letDown={};EmitD();return true end
 local k=Key(name);if k~=""and MapDel(t,k)then EmitD();return true end
 return false
end
OS.On("DB_READY",function()Rider.RestoreActive()end)
OS.On("DRIVER_UNREACHABLE",function(rawName)
 local a=Rider.active
 if not a or a.status~="requested"then return end
 local k=Key(rawName);if k==""or not KeyEq(k,a.driverKey)then return end
 Print(a.driver.." is offline or unreachable.");FailActive(a,true)
end)
local function FlushPendingRiderMsgs()
 if IsRes()then return end
 local now=Now()
 for id,rc in pairs(cancels)do
  if(now-rc.ts)>CANCEL_TTL then cancels[id]=nil elseif not rc.sent and rc.retries<3 then RetryCancel(rc,now)end
 end
 if defLeave then
  if Rider.active or not(InGrp()or InRaid())or DoLeaveParty()then defLeave=false end
 end
 local a=Rider.active
 if a and not IsSu(a)then
  if a._needSummonAcc and not a.arrivalSent and not a._needLanded and Host.SendSummonAccepted(a.adapterId,a.rawDriver or a.driver,a.id)then a._needSummonAcc=nil;SaveAct()end
  if a._needLanded and not a.arrivalSent and Host.SendLanded(a.adapterId,a.rawDriver or a.driver,a.id)then a.arrivalSent,a._needLanded=true,nil;SaveAct();EmitR()end
 end
end
RegEv("PLAYER_REGEN_ENABLED",FlushPendingRiderMsgs)
RegEv("ADDON_RESTRICTION_STATE_CHANGED",function()FlushPendingRiderMsgs();if Rider.active then EmitR()end end)
OS.Every(5,FlushPendingRiderMsgs)
OS.On("BLOCKLIST_CHANGED",function()
 local a=Rider.active
 if a and Rank(a.stage)<SR.arrived and OS.Block and OS.Block.IsBlocked(a.rawDriver or a.driver,"driver")then
  Print("Cancelled ride with blocked driver "..a.driver..".");Rider.Cancel()
 end
end)
RegEv("CHAT_MSG_SYSTEM",function(_,msg)
 local a=Rider.active
 if not a or a.status~="requested"then return end
 local who=OS.MatchPlayerNotFound(msg)
 if who and KeyEq(Key(who),a.driverKey)then Print(a.driver.." is offline or unreachable.");FailActive(a,true)end
end)
for _,ev in ipairs({"PLAYER_DEAD","PLAYER_ALIVE","PLAYER_UNGHOST"})do
 RegEv(ev,function(e)if e=="PLAYER_DEAD"then ClearSummon()end;if Rider.active then EmitR()end end)
end
OS.On("RIDE_EVENT",function(evt)
 if not IsTbl(evt)then return end
 if evt.from and OS.Block and OS.Block.IsBlocked(evt.from,"driver")then return end
 local a=Rider.active
 local suA=a and IsSu(a)and a.status=="requested"and evt.adapterId=="sumunion"and evt.kind=="A"and evt.id==nil
 if not a or(not suA and evt.id~=a.id)then
  if(evt.kind=="A"or evt.kind=="P"or evt.kind=="S")and evt.id and cancels[evt.id]then
   local rc,now=cancels[evt.id],Now()
   if(now-rc.ts)>CANCEL_TTL then cancels[evt.id]=nil
   elseif KeyEq(Key(evt.from),rc.driverKey)and rc.retries<3 and(now-rc.lastRetryAt)>=5 then RetryCancel(rc,now)end
  end
  return
 end
 local fk=Key(evt.from)
 if fk==""or not KeyEq(fk,a.driverKey)then return end
 if evt.kind=="A"then
  if a.priceVerified or a.status=="done"or Rank(a.stage)>=SR.ingroup then return end
  local rawP=OS.OptNum(evt.price)
  local rp=PosInt(a.requestedPrice~=nil and a.requestedPrice or a.price)
  if a.isQuickRide and rp>0 and(rawP==nil or rawP<0)then return end
  local ap=(rawP and rawP>=0)and min(999999999,floor(rawP))or 0
  local cap=(a.maxPrice~=nil)and PosInt(a.maxPrice)or rp
  local overFree=(a.freePromised and ap>0)
  if overFree or((cap>0 or a.isQuickRide or IsSu(a))and ap>cap)or(cap==0 and not a.isQuickRide and not IsSu(a)and ap>500000)then
   Print("Warning: "..a.driver.." quoted "..FM(ap).." (higher than allowed). Request cancelled.")
   local wp,hs=PeerInGroup(a),Rider.pendingSummon
   SendCancelRec(a)
   if not InCbt()and IsFn(StaticPopup_Hide)then pcall(StaticPopup_Hide,"PARTY_INVITE");pcall(StaticPopup_Hide,"PARTY_INVITE_XREALM")end
   FailActive(a,true,wp,hs);return
  end
  local suWait=IsSu(a)and not PeerInGroup(a)
  if suWait then StopResend();ArmTimeout(a.id,65,false)else ClearTimers()end
  a.status="accepted";a.priceVerified=true;a.acceptedAt=a.acceptedAt or Epoch()
  if Rank(a.stage)<SR.accepted then a.stage=(IsSu(a)and Rider.pendingInviteFrom)and"invited"or"accepted"end
  if a.startedInGroup and PeerInGroup(a)and Rank(a.stage)<SR.ingroup then a.stage="ingroup"end
  if IsSu(a)then a.price=rp
  elseif ap>0 or((a.isQuickRide or evt.free or(rawP~=nil and rawP==0))and ap==0)then a.price=ap end
  if IsFreeQr(a)then ArmFreeQrTimeout(a.id)elseif not suWait then qb=nil end
  a.eta=PosInt(evt.eta,3600);SaveAct()
  Print(a.driver.." accepted your ride ("..FM(a.price,FreeLbl(a))..").")
 elseif evt.kind=="N"then
  local reason=San(evt.reason,32);if reason==""then reason="busy"end
  local rk=Rank(a.stage)
  if reason=="kicked"then if rk>=SR.arrived then return end
  elseif rk>=SR.summoning then return end
  local wasReq=(a.status=="requested")
  if wasReq and reason=="closed"and IsFn(Host.List)then
   local ads=Host.List()
   for i=1,#ads do local ad=ads[i];if ad and Host.IsEnabled(ad.id)and not ad.readOnly then Host.RemoveDriver(ad.id,a.rawDriver or a.driver)end end
  end
  Print(a.driver.." declined: "..reason..".")
  FailActive(a,wasReq and reason~="kicked",PeerInGroup(a),Rider.pendingSummon);return
 elseif evt.kind=="C"then
  if Rank(a.stage)>=SR.arrived then return end
  Print(a.driver.." cancelled the ride.");OS.PlayAlert("cancel")
  FailActive(a,a.status=="requested",PeerInGroup(a),Rider.pendingSummon);return
 elseif evt.kind=="P"then
  if a.status=="requested"then StopResend();if not a.isQuickRide then ArmTimeout(a.id,QUEUE_TIMEOUT,false)end end
  a.queuePos,a.eta=PosInt(evt.pos,99),PosInt(evt.eta,3600);SaveAct()
 elseif evt.kind=="S"then
  local ns=Str(evt.stage,""):lower()
  if ns=="gift"or evt.free then
   a.price=0
   if ns=="gift"then a.gifted=true;SaveAct();Print(a.driver.." gifted your ride (Free)!");EmitR();return end
  end
  if evt.payee and evt.payee~=""and evt.payee~="g"then
   local qp=QualifyDriverRealm(a,evt.payee)
   a.payee=Clean(qp);AddCrewKey(a,qp)
  end
  if IsTbl(evt.crew)then for i=1,#evt.crew do AddCrewKey(a,evt.crew[i])end
  elseif IsStr(evt.crew)and evt.crew~=""then AddCrewKey(a,evt.crew)end
  if ns=="done"then
   if Rank(a.stage)<SR.accepted then return end
   ClearTimers();StopArrTmr();qb=nil
   if Rank(a.stage)>=SR.arrived and not a._recorded and OS.RecordRide then a._recorded=true;OS.RecordRide()end
   a.stage,a.status="done","done";ClearPending(true)
   Print("Summon completed with "..a.driver.." — click Finish.");SaveAct()
  elseif ns=="failed"then
   if a.stage=="done"or a.arrivalSent or(Rank(a.stage)>=SR.arrived and a.stage~="paid")then return end
   a.stage="failed";StopArrTmr();ClearSummon();SaveAct();Print("Summon failed with "..a.driver..".")
  elseif ns~=""then
   if ns=="arrived"and IsFreeQr(a)and not a.arrivalSent then return end
   local nr=Rank(ns)
   if nr>0 then
    if nr>=SR.accepted then
     if a.status=="requested"and(a.priceVerified or nr>=SR.ingroup)then
      ClearTimers();a.status="accepted";a.acceptedAt=a.acceptedAt or Epoch()
      if IsFreeQr(a)then ArmFreeQrTimeout(a.id)elseif IsSu(a)or a.priceVerified then qb=nil end
     end
     if nr>=SR.ingroup and not IsFreeQr(a)and(IsSu(a)or a.priceVerified)then qb=nil end
    end
    local cr=Rank(a.stage)
    if nr>=cr or cr==0 or((ns=="summoning"or ns=="portal")and cr<SR.summon_accepted)then
     a.stage=(a.paid and(ns=="summon_accepted"or ns=="arrived"))and"paid"or ns
    end
    SaveAct()
   end
  end
 end
 EmitR()
end)
RegEv("PARTY_INVITE_REQUEST",function(_,sender)
 if IsSec(sender)then return end
 if OS.Block and OS.Block.IsBlocked(sender,"driver")then return end
 local cln,a=Clean(sender),Rider.active
 if a and a.stage~="done"and IsPeer(a,sender)then
  if IsSu(a)and Rank(a.stage)<SR.ingroup then ArmTimeout(a.id,65,false)end
  Rider.pendingInviteFrom=cln;OS.PlayAlert("invite");EnsureDB()
  if(OS.db.rider and RDb().autoAcceptInvite~=false)and not InGrp()and not InRaid()and not InCbt()and not IsRes()and not OS.PlayerIsDead()
   and Rider.AcceptPendingInvite()then Print("Auto-accepted invite from "..cln..".");return end
  Print("Invite received from "..cln..". Click Accept Invite in OpenSummon.");EmitR()
 end
end)
RegEv("PARTY_INVITE_CANCEL",function()
 local hadInv,a=Rider.pendingInviteFrom~=nil,Rider.active
 if hadInv then Rider.pendingInviteFrom=nil end
 if a and IsSu(a)and not InGrp()and not InRaid()and not PeerInGroup(a)and(hadInv or a.stage=="invited")then
  local now=Now()
  if a._acceptSentAt and now>=a._acceptSentAt and(now-a._acceptSentAt)<=2 then
   local rid=a.id
   OS.After(1,function()
    local c=Rider.active
    if not c or c.id~=rid or not IsSu(c)then return end
    if InGrp()or InRaid()or PeerInGroup(c)or Rank(c.stage)>=SR.ingroup then return end
    Print(c.driver.."'s invite was closed.");FailActive(c,true)
   end)
   if hadInv then EmitR()end
   return
  end
  Print(a.driver.."'s invite was closed.");FailActive(a,true);return
 end
 if hadInv then EmitR()end
end)
RegEv("GROUP_ROSTER_UPDATE",function()
 if not Rider.active and pendFailover and not InGrp()and not InRaid()then
  StopPendFailover()
  if qb then TryNextCand()end
  return
 end
 local a=Rider.active
 if a then
  if PromoteIfPeerInGroup(a)then EmitR();return end
  local rk=Rank(a.stage)
  if(rk>=SR.ingroup or a.stage=="failed")and rk<SR.summon_accepted and not InGrp()and not InRaid()then SendCancelRec(a);FailActive(a,false);return end
 end
 if Rider.pendingInviteFrom and(InGrp()or InRaid())then Rider.pendingInviteFrom=nil;EmitR()end
end)
RegEv("UNIT_NAME_UPDATE",function(_,u)
 local a=Rider.active
 if not a or IsSec(u)or not IsStr(u)then return end
 if(u:match("^party%d+$")or u:match("^raid%d+$"))and PromoteIfPeerInGroup(a)then EmitR()end
end)
RegEv("CONFIRM_SUMMON",function()
 local a=Rider.active
 if not a or a.stage=="done"or a.arrivalSent or(Rank(a.stage)>=SR.arrived and a.stage~="paid")then return end
 Rider.pendingSummon,Rider.pendingSummonFrom=true,SummonWho()or a.driver
 OS.PlayAlert("summon")
 Print("Summon ready from "..Rider.pendingSummonFrom.."! Click Accept Summon to port to "..a.dest..".")
 EmitR()
end)
RegEv("CANCEL_SUMMON",function()
 if not Rider.pendingSummon then return end
 ClearSummon()
 if Rider.active and Rider.active.stage=="portal"then Rider.active.stage="ingroup";SaveAct()end
 EmitR()
end)
local function NormZone(s)
 local t=Str(s,""):gsub("\226\128\153","'"):lower():gsub("['`]",""):gsub("[%c%p]"," "):gsub("%s+"," "):match("^%s*(.-)%s*$")or""
 return(t:gsub("^the%s+",""))
end
CheckArrival=function(ev)
 local a=Rider.active
 if not a or a.arrivalSent or a._needLanded or Rank(a.stage)<SR.summon_accepted then return end
 local cz,csz,zn,dest=ZoneTxt(),SubZoneTxt(),Places.Current(),Str(a.dest,"")
 if dest==""then return end
 local ok=(zn~=""and(Places.GoesTo(zn,dest)or Places.GoesTo(dest,zn)))
  or(csz~=""and(Places.GoesTo(csz,dest)or Places.GoesTo(dest,csz)))
 if not ok then
  local dp,sm=Places.Match(dest),csz~=""and Places.Match(csz)or nil
  local dc,sc=dp and COURTYARDS[dp.key]or nil,sm and COURTYARDS[sm.key]or nil
  local sameC=(dc~=nil and dc==sc)
  local clash=(sm~=nil and dp~=nil and sm.key~=dp.key and not sameC)
  if sameC then ok=true
  elseif not clash then
   if cz~=""then
    if Places.GoesTo(cz,dest)or Places.GoesTo(dest,cz)then ok=true
    elseif dp and(dp.kind=="dungeon"or dp.kind=="raid")then
     local nz=NormZone(cz)
     if(dp._zoneStrip~=""and nz==dp._zoneStrip)or(dc=="brm"and(nz=="blackrock mountain"or nz=="searing gorge"))then ok=true end
    end
   end
   if not ok and a.destMapID and a.destMapID>0 then local cm=Places.Coords();if cm>0 and cm==a.destMapID then ok=true end end
  end
 end
 if not ok then return end
 if ev~="PLAYER_ENTERING_WORLD"and ev~="INTRA_SUBZONE"and a.fromZone and a.fromZone~=""and cz==a.fromZone and csz==(a.fromSubZone or"")then return end
 local firstArr=Rank(a.stage)<SR.arrived
 StopArrTmr();StopFreeQrTmr();ClearSummon();qb=nil;ClearFreeCd(a)
 a._arrivedLocal=true
 if a.paid and Rank(a.stage)<SR.paid then a.stage="paid"elseif firstArr then a.stage="arrived"end
 if(PosInt(a.price)<=0 or a.stage=="paid")and not a._recorded and OS.RecordRide then a._recorded=true;OS.RecordRide()end
 if IsSu(a)or Host.SendLanded(a.adapterId,a.rawDriver or a.driver,a.id)then a.arrivalSent,a._needLanded=true,nil else a.arrivalSent,a._needLanded=false,true end
 SaveAct()
 if firstArr then
  OS.PlayAlert("arrived")
  if PosInt(a.price)<=0 then
   Print("Arrived at "..a.dest.."! "..(FreeLbl(a)and"Free ride — click Thank & Leave when ready."or"Click Thank & Leave when ready."))
  else
   Print("Arrived at "..a.dest.."! Remember to pay "..FM(a.price).." manually via trade.")
  end
 end
 EmitR()
end
for _,ev in ipairs({"ZONE_CHANGED_NEW_AREA","ZONE_CHANGED","ZONE_CHANGED_INDOORS"})do RegEv(ev,CheckArrival)end
RegEv("PLAYER_ENTERING_WORLD",function()
 local a=Rider.active
 if a and PromoteIfPeerInGroup(a)then EmitR()end
 CheckArrival("PLAYER_ENTERING_WORLD")
 local w=Rider.pendingSummon;if HydrateSummon()and not w then EmitR()end
 if Rider.active then
  local rid=Rider.active.id
  OS.After(2.5,function()
   local c=Rider.active
   if c and c.id==rid and not InGrp()and not InRaid()then
    local rk=Rank(c.stage)
    if(rk>=SR.ingroup or c.stage=="failed")and rk<SR.summon_accepted then SendCancelRec(c);FailActive(c,false)end
   end
  end)
 end
end)
local function ResetTrade()tr.open,tr.partner,tr.isPeer,tr.wOver,tr.wStr,tr.offered,tr.closedAt=false,nil,false,false,false,0,0 end
local function IsUnkNpc(nm)
 if not nm or nm==""then return true end
 local u=OS.Plain(_G.UNKNOWNOBJECT)
 return(IsStr(u)and u~=""and nm==u)or nm=="Unknown"
end
local function ResolveTrade()
 local a=Rider.active
 if not a or not tr.open or tr.partner~=nil then return end
 local _,full=OS.UnitFullNameKey("NPC")
 if IsUnkNpc(full)then
  full=nil
  local tf=_G.TradeFrameRecipientNameText
  if IsTbl(tf)and IsFn(tf.GetText)then
   local ok,txt=pcall(tf.GetText,tf)
   local cl=(ok and not IsSec(txt)and IsStr(txt))and txt:gsub("%s*%(%*%)$","")or nil
   if cl and not IsUnkNpc(cl)then full=cl end
  end
 end
 if not full then return end
 local cln,key=Clean(full),Key(full)
 if key==""then return end
 local peer=IsPeer(a,full)
 tr.partner,tr.isPeer=cln,peer
 if not peer then
  if not tr.wStr then tr.wStr=true;Print("Warning: Trading "..cln..", who is NOT your driver ("..a.driver..") or listed crew!")end
 else
  Print("Trade opened with "..cln..". Agreed price: "..FM(a.price,FreeLbl(a))..((FreeLbl(a)and PosInt(a.price)==0)and"."or" (pay manually)."))
 end
end
local function ReadTradeMoney()
 if not IsFn(GetPlayerTradeMoney)then return nil end
 local ok,c=pcall(GetPlayerTradeMoney)
 return(ok and not IsSec(c))and PosInt(c)or nil
end
local function CheckOverpay()
 if not tr.open or not Rider.active then return end
 ResolveTrade()
 if not tr.isPeer then return end
 local c=ReadTradeMoney();if c~=nil then tr.offered=c end
 if tr.wOver or c==nil then return end
 local p=PosInt(Rider.active.price,999999999)
 if p>0 and c>=p*3 then
  tr.wOver=true
  Print("Warning: You are offering "..FM(c).." — 3x or more above the agreed "..FM(p).."!")
 end
end
RegEv("TRADE_SHOW",function()ResetTrade();if Rider.active then tr.open=true;ResolveTrade()end end)
for _,ev in ipairs({"TRADE_MONEY_CHANGED","PLAYER_TRADE_MONEY","TRADE_ACCEPT_UPDATE","TRADE_TARGET_ITEM_CHANGED"})do RegEv(ev,CheckOverpay)end
RegEv("TRADE_CLOSED",function()if tr.open then local c=ReadTradeMoney();if c and c>0 then tr.offered=c end end;tr.open,tr.closedAt=false,Now()end)
RegEv("TRADE_REQUEST_CANCEL",ResetTrade)
RegEv("UI_INFO_MESSAGE",function(_,a1,a2)
 local cm=OS.Plain(_G.ERR_TRADE_COMPLETE);if not IsStr(cm)or cm==""then cm="Trade complete."end
 local txt=(IsStr(a2)and not IsSec(a2))and a2 or((IsStr(a1)and not IsSec(a1))and a1 or nil)
 if txt~=cm or not Rider.active then return end
 if tr.open then ResolveTrade();local c=ReadTradeMoney();if c~=nil then tr.offered=c end end
 if not tr.isPeer or not(tr.open or(tr.closedAt>0 and(Now()-tr.closedAt)<=5))then return end
 local a=Rider.active
 local due,off,prt=PosInt(a.price,999999999),PosInt(tr.offered),tr.partner or a.driver
 tr.isPeer,tr.offered,tr.closedAt=false,0,0
 if due<=0 or off>=due then
  a.paid=true
  if Rank(a.stage)>=SR.summon_accepted then
   if Rank(a.stage)<SR.paid then
    a.stage="paid"
    if not a._recorded and OS.RecordRide then a._recorded=true;OS.RecordRide()end
    SaveAct();Print("Payment trade completed with "..prt..".");EmitR()
   end
  else SaveAct();EmitR()end
 end
end)
function Rider.ThankAndLeave()
 local a=Rider.active
 if not a then return false end
 EnsureDB()
 if RDb().autoThank~=false and not a.thanked then
  local chat=Host.Get("chat")
  if chat and chat.SendWhisperSafe then
   local msg=OS.FormatTemplate(Str(RDb().thanksText,"Thanks for the summon!"),{driver=a.driver,dest=a.dest,price=FreeLbl(a)and FM(a.price,"Free")or a.price},180)
   if msg~=""and chat.SendWhisperSafe(a.rawDriver or a.driver,msg)then a.thanked=true end
  end
 end
 if IsTM()then DoLeaveParty()
 elseif InGrp()or InRaid()then
  local ok,err=DoLeaveParty()
  if not ok and err=="restricted"then Print("Finish combat before leaving party.");SaveAct();EmitR();return false,"restricted"end
 end
 if Rank(a.stage)>=SR.arrived and not a._recorded and OS.RecordRide then a._recorded=true;OS.RecordRide()end
 Rider.EndRide();return true
end
local function HasOpenDriver(pk)return IsFn(Host.HasOpenDriverFor)and Host.HasOpenDriverFor(pk)and true or false end
function Rider.GetRideBounty()
 EnsureDB()
 local b=OS.db.rider and RDb().bounty
 if not IsTbl(b)or Str(b.place,"")==""then return nil end
 if(b.charKey and b.charKey~=CharKey())or(b.faction and b.faction~=OS.PlayerFaction())then return nil end
 local nowE,at=Epoch(),floor(Num(b.at,0))
 local el=max(0,nowE-at)
 if at<=0 or el>=BOUNTY_TTL then RDb().bounty=nil;OS.Emit("DEMAND_CHANGED");return nil end
 b.minsLeft=max(1,math.ceil((BOUNTY_TTL-el)/60))
 return b
end
function Rider.CancelRideBounty(reason)
 EnsureDB()
 local b=Rider.GetRideBounty()
 if not b then
  local rb=OS.db.rider and RDb().bounty
  if rb~=nil and(not IsTbl(rb)or Str(rb.place,"")=="")then RDb().bounty=nil end
  return false
 end
 local place,ps=San(b.place,32),PosInt(b.sends)
 if ps>0 and not IsTM()and not b._testMode then
  local pl=PosInt(b.lastAt);if pl>PosInt(RDb().lastBountySentAt)then RDb().lastBountySentAt=pl end
 end
 RDb().bounty=nil
 if ps>0 then
  if IsTM()then Print("[Test Mode] Cancelled ride request for "..place..".")
  elseif IsFn(Host.BroadcastBounty)then Host.BroadcastBounty(place,0,1)end
 end
 if reason=="driver_available"then Print("An open driver is now available for "..place.." — ride request cancelled.")end
 OS.Emit("DEMAND_CHANGED");return true
end
function Rider.RequestRideBounty(place,copper)
 if OS.PlayerIsDead()then Print("Cannot request a ride while dead or ghost.");return false,"dead"end
 EnsureDB()
 local p=(IsFn(Places.Match)and Places.Match(place))or(IsFn(Places.ByKey)and Places.ByKey(place))or nil
 if not p then Print("Choose a known destination to request a ride.");return false,"invalid_place"end
 local pname,pkey=San(p.name,32),p.key
 if pname==""then return false,"invalid_place"end
 if not IsTM()and HasOpenDriver(pkey)then Print("An open driver is already available for "..pname..".");return false,"driver_available"end
 local rc,amt=OS.OptNum(copper),BOUNTY_DEFAULT_COPPER
 if rc~=nil and rc>0 then amt=max(BOUNTY_MIN_COPPER,min(BOUNTY_MAX_COPPER,floor(rc)))end
 local nowE,prev=Epoch(),Rider.GetRideBounty()
 local lastAt=(prev and Num(prev.sends,0)>0)and PosInt(prev.lastAt)or 0
 if not IsTM()then local pl=PosInt(RDb().lastBountySentAt);if pl>lastAt then lastAt=pl end end
 if lastAt>0 then
  local gap=nowE-lastAt
  if gap>=0 and gap<BOUNTY_MIN_GAP then
   local w=BOUNTY_MIN_GAP-gap;Print("Please wait "..w.."s before sending another ride request.");return false,"cooldown",w
  end
 end
 if prev and Num(prev.sends,0)>0 and prev.placeKey~=pkey and not IsTM()and IsFn(Host.BroadcastBounty)then Host.BroadcastBounty(prev.place,0,1)end
 local ml=floor(BOUNTY_TTL/60)
 local b={place=pname,placeKey=pkey,copper=amt,at=nowE,sends=0,lastAt=0,minsLeft=ml,charKey=CharKey(),faction=OS.PlayerFaction(),_testMode=IsTM()or nil}
 RDb().bounty=b
 if IsTM()then
  b.sends,b.lastAt=1,nowE
  Print("[Test Mode] Ride request saved locally: "..pname.." for "..FM(amt)..".")
 elseif IsFn(Host.BroadcastBounty)then
  local sent=Host.BroadcastBounty(pname,amt,ml)
  if sent and sent>0 then b.sends,b.lastAt,RDb().lastBountySentAt=1,nowE,nowE end
  Print("Requested a ride to "..pname.." ("..FM(amt)..").")
 end
 OS.Emit("DEMAND_CHANGED");return true,b
end
OS.On("DRIVERS_CHANGED",function()
 if IsTM()or not(OS.db and OS.db.rider and RDb().bounty)then return end
 local b=Rider.GetRideBounty()
 if b and HasOpenDriver(b.placeKey or b.place)then Rider.CancelRideBounty("driver_available")end
end)
function Rider.ResetTestState()
 ClearTimers();StopArrTmr();StopPendFailover();qb=nil;ClearPending(true);Rider.active=nil
end
OS.Every(30,function()
 local a=Rider.active
 if a and Epoch()>Num(a.expiresAt,0)then ClearTimers();StopArrTmr();qb=nil;ClearPending(true);Rider.active=nil;SaveAct();EmitR()end
end)
OS.Every(60,function()
 if IsTM()or OS.PlayerIsDead()then return end
 local b=Rider.GetRideBounty();if not b then return end
 if HasOpenDriver(b.placeKey or b.place)then Rider.CancelRideBounty("driver_available");return end
 local s=PosInt(b.sends);if s>=BOUNTY_MAX_SENDS then return end
 local nowE=Epoch()
 if(nowE-PosInt(b.lastAt))>=((s==0)and BOUNTY_MIN_GAP or BOUNTY_RESEND_GAP)and IsFn(Host.BroadcastBounty)then
  local ml=max(1,math.ceil((BOUNTY_TTL-max(0,nowE-floor(Num(b.at,nowE))))/60))
  local sent=Host.BroadcastBounty(b.place,b.copper,ml)
  if sent and sent>0 then b.sends,b.lastAt,b.minsLeft,RDb().lastBountySentAt=s+1,nowE,ml,nowE;OS.Emit("DEMAND_CHANGED")end
 end
end)
function Rider.NextButtonPlan()
 local okBtn,a=not(InCbt()or IsRes()or OS.PlayerIsDead()),Rider.active
 if a then
  local rk,p=Rank(a.stage),floor(Num(a.price,0))
  if Rider.pendingSummon then return{kind="summon",title="Accept Summon to "..Tr(a.dest,22),sub="Click to teleport now",enabled=okBtn}end
  if Rider.pendingInviteFrom then return{kind="invite",title="Accept Invite from "..Tr(a.driver,22),sub="Click to join summoning group",enabled=okBtn}end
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
