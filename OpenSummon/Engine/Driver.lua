local _,OS=...
local D={}
OS.Driver=D
local floor,max,min,ceil=math.floor,math.max,math.min,math.ceil
local _ca,tconcat=table.remove,table.concat
local type,pcall,pairs,ipairs,tostring,_dq,next=type,pcall,pairs,ipairs,tostring,tonumber,next
local Host,Places,Str,Num,San,FM,Tr=OS.AdapterHost,OS.Places,OS.Str,OS.Num,OS.Sanitize,OS.FormatMoney,OS.TruncUtf8
local Key,Clean,Full,IsSec,EnsureDB,RegEv=OS.Key,OS.CleanName,OS.FullName,OS.IsSecret,OS.EnsureDB,OS.RegisterEvent
local function IsFn(f)return type(f)=="function"end
local function IsTbl(t)return type(t)=="table"end
local function IsStr(s)return type(s)=="string"end
local function Print(s)OS.Print(s)end
local function IsRes()return OS.IsRestricted()end
local function InCbt()return OS.InCombat()end
local function IsTM()return OS.IsTestMode()end
local function Now()return OS.Now()end
local _dj,_cb,_au=60,5,698
D.state,D.pauseReason,D.manualPause,D.manualPauseReason,D.autoPausedReason="closed",nil,false,nil,nil
D.queue,D.crewOnline,D.crewStatus,D.rosterKeys,D.pendingInvites={},{},{},{},{}
D.pendingSummonReqId,D.pendingSummonAt,D.castingReqId,D.lastSummonCastAt,D.lastSummonCastStage,D.lastSummonFailAt,D.lastRiderAskAt=nil,0,nil,0,nil,0,0
local _ap,_bt,_bm,_bk,_ag,_az=nil,nil,nil,false,nil,false
local _ar,_ac,_aa,_am,_cc
local function DrvDb()return(OS.db and OS.db.driver)or{}end
local function Floor0(v,fb)return max(0,floor(Num(v,fb or 0)))end
local function _em(id)return id and id~="whisper"end
local function _bj(id)return _em(id)and id~="sumunion"end
local function _do(e)return(e.isQuickRide or e.adapterId=="sumunion"or e.adapterId=="wyft")and"Free"or nil end
local _el={native="[|cff38bdf8OS|r]",wuber="[|cffa855f7W|r]",wyft="[|cff2dd4bfWY|r]",sumunion="[|cff34d399U|r]",whisper="[|cff94a3b8Whisp|r]"}
local function KeyEq(a,b)
if not a or not b or a==""or b==""then return false end
if a==b then return true end
local ak=OS.AltRealmlessKey(a);if ak and ak==b then return true end
local bk=OS.AltRealmlessKey(b);return bk~=nil and bk==a
end
local function _ah(r,k)
if not r or not k or k==""then return nil end
local v=r[k];if v~=nil then return v end
local ak=OS.AltRealmlessKey(k);return ak and r[ak]or nil
end
local function _dp(k)
if not k or k==""then return false end
local ak,chg=OS.AltRealmlessKey(k),false
if D.pendingInvites[k]~=nil then D.pendingInvites[k],chg=nil,true end
if ak and D.pendingInvites[ak]~=nil then D.pendingInvites[ak],chg=nil,true end
if _ag and KeyEq(_ag,k)then _ag=nil end
return chg
end
local function _bb(t)local su=Host and Host.Get("sumunion");return(su and IsFn(su.CancelPendingOk)and su.CancelPendingOk(t))and true or false end
local function _ad()OS.Emit("DRIVER_CHANGED")end
local function _ct()D.tradeState={open=false,reqId=nil,offered=0,closedAt=0,printed=false}end
_ct()
local function _an(fn,...)
if not IsFn(fn)then return false end
local ok,res=pcall(fn,...)
return(ok and not IsSec(res)and res)and true or false
end
local function _at()return _an(IsInRaid)end
local function _ax()return _an(IsInGroup)end
local function _ba()
if IsFn(GetNumGroupMembers)then
local ok,n=pcall(GetNumGroupMembers)
if ok and not IsSec(n)and type(n)=="number"and n>=0 then return floor(n)end
end
return 0
end
local function _bl(unit)return(not IsFn(UnitIsConnected))or _an(UnitIsConnected,unit)end
local function _dx(unit)
if not unit or not _an(UnitIsVisible,unit)then return false end
if IsTbl(C_Map)and IsFn(C_Map.GetBestMapForUnit)then
local ok1,m1=pcall(C_Map.GetBestMapForUnit,"player")
local ok2,m2=pcall(C_Map.GetBestMapForUnit,unit)
local a=(ok1 and not IsSec(m1)and type(m1)=="number"and m1>0)and m1 or nil
local b=(ok2 and not IsSec(m2)and type(m2)=="number"and m2>0)and m2 or nil
if a and b and a~=b then return false end
end
return true
end
local _bu,_bs
local function _af(reqGroup)
if not(_ax()or _at())then return not reqGroup end
return _an(UnitIsGroupLeader,"player")or _an(UnitIsGroupAssistant,"player")
end
local function _cw(target)
local t=OS.CompactTarget(target)
if t==""then return false end
if IsTM()then Print("[Test Mode] Simulated invite to "..Clean(t)..".");return true end
local fn=(IsTbl(C_PartyInfo)and IsFn(C_PartyInfo.InviteUnit))and C_PartyInfo.InviteUnit or(IsFn(InviteUnit)and InviteUnit or nil)
if not fn then return false end
local ok,r=pcall(fn,t)
return ok and not IsSec(r)and r~=false
end
local function _co(prefix,count,targetKey)
for i=1,count do
local tok=prefix..i
local k=OS.UnitFullNameKey(tok)
if k and KeyEq(k,targetKey)then return tok end
end
return nil
end
function D.FindUnitToken(nameOrKey)
local tk=Key(nameOrKey)
if tk==""then return nil end
if _at()then
local n=_ba()
local tok=_co("raid",(n<=0 or n>40)and 40 or n,tk)
if tok then return tok end
end
return _co("party",4,tk)
end
local function _bx()
local now,n,rev=Now(),0,false
for key,exp in pairs(D.pendingInvites)do
if _ah(D.rosterKeys,key)then D.pendingInvites[key]=nil;if _ag and KeyEq(_ag,key)then _ag=nil end
elseif now>=exp then
D.pendingInvites[key]=nil;if _ag and KeyEq(_ag,key)then _ag=nil end
for i=1,#D.queue do
local e=D.queue[i]
if KeyEq(e.key,key)and e.stage=="invited"then e.stage="accepted";rev=true end
end
else n=n+1 end
end
return n,rev
end
local function _bw()
if D.state~="closed"then return true end
local mw=OS.MainWindow
return(mw and mw.activeTab=="drive"and mw.frame and IsFn(mw.frame.IsShown)and mw.frame:IsShown())and true or false
end
local function _bq()return D.state=="closed"and#D.queue==0 and next(D.pendingInvites)==nil and not _bw()end
function D.ScanRoster(noEmit)
_az=false
local prevR,r,inR,inG=D.rosterKeys,{},_at(),_ax()
if inR then
for i=1,min(_ba(),40)do
local tok,nm,on="raid"..i,nil,true
if IsFn(GetRaidRosterInfo)then
local ok,rn,_,_,_,_,_,_,ro=pcall(GetRaidRosterInfo,i)
if ok and not IsSec(rn)and IsStr(rn)and rn~=""then
nm=rn;if not IsSec(ro)and ro~=nil then on=ro and true or false else on=_bl(tok)end
end
end
if not nm then local _,f=OS.UnitFullNameKey(tok);if f then nm,on=f,_bl(tok)end end
if nm then local k=Key(nm);if k~=""then r[k]={unit=tok,name=Clean(nm),online=on}end end
end
elseif inG then
local sn=OS.PlayerName();local sk=Key(sn)
if sk~=""then r[sk]={unit="player",name=sn,online=true}end
for i=1,4 do
local tok="party"..i;local k,f=OS.UnitFullNameKey(tok)
if k and k~=""and f then r[k]={unit=tok,name=Clean(f),online=_bl(tok)}end
end
end
D.rosterKeys=r
local now,_,chg=Now(),_bx()
local ev,hasOff=false,false
for i=#D.queue,1,-1 do
local e=D.queue[i]
local pm,cm,ps=_ah(prevR,e.key),_ah(r,e.key),e.stage
if(pm and pm.unit)~=(cm and cm.unit)or(pm and pm.online)~=(cm and cm.online)then chg=true end
if cm and e.status=="accepted"and(ps=="invited"or ps=="accepted")then e.stage,e.qrExpiresAt="joined",nil
elseif not e._testMode and not cm and ps=="joined"then e.stage="accepted"end
if e.stage~=ps then chg=true end
if not e._testMode and cm and not cm.online and e.stage~="arrived"and e.stage~="paid"then
e.offlineSince=e.offlineSince or now
if now>=e.offlineSince and(now-e.offlineSince)>=60 then _ar(e);_ca(D.queue,i);ev,chg=true,true else hasOff=true end
else e.offlineSince=nil end
end
if hasOff and not _bk then
_bk=true;OS.After(60,function()_bk=false;if#D.queue>0 then D.ScanRoster()end end)
end
local ns,ci=D.ComputeSeats(),_af(false)
if ns~=_bt or ci~=_bm then _bt,_bm,chg=ns,ci,true end
local crewC=IsTbl(DrvDb().crew)and(D.SyncCrewStatuses(false,true,_bw())and true or false)or false
if ev then _ac();D.EvaluateAutoPause();_aa()end
if#D.queue>0 and not IsTM()and _bu then _bu(true)end
if not noEmit and(crewC or(chg and(D.state~="closed"or#D.queue>0 or ev)))then _ad()end
return r
end
local _dc,_dg,_dt,extAt=5,0,false,-1
local extOn,extChk={},{}
local function _bz()extAt,extOn,extChk=-1,{},{}end
function D.RequestCrewExternalRefresh()
if IsTM()then return false end
EnsureDB();if _az then D.ScanRoster(true)end
local crew=DrvDb().crew;if not IsTbl(crew)or#crew==0 then return false end
local need=false
for i=1,#crew do local k=Key(crew[i]);if k~=""and not _ah(D.rosterKeys,k)then need=true;break end end
if not need then return false end
D.SyncCrewStatuses(false,true,true)
local now=Now();if _dg>0 and(now-_dg)<60 then return false end;_dg=now
if IsTbl(C_FriendList)and IsFn(C_FriendList.ShowFriends)then pcall(C_FriendList.ShowFriends)end
if _an(IsInGuild)then
local g=(IsTbl(C_GuildInfo)and IsFn(C_GuildInfo.GuildRoster))and C_GuildInfo.GuildRoster or(IsFn(GuildRoster)and GuildRoster or nil)
if g then pcall(g)end
end
return true
end
local function _dw(miss)
local found,rem={},0
for _ in pairs(miss)do rem=rem+1 end;if rem==0 then return found end
if IsTbl(C_FriendList)and IsFn(C_FriendList.GetFriendInfo)then
for k,cn in pairs(miss)do
if not found[k]then
local ok,inf=pcall(C_FriendList.GetFriendInfo,cn)
if ok and not IsSec(inf)and IsTbl(inf)and not IsSec(inf.connected)and inf.connected==true then found[k],rem=true,rem-1 end
end
end
end
if rem>0 and _an(IsInGuild)and IsFn(GetNumGuildMembers)and IsFn(GetGuildRosterInfo)then
local okN,tot=pcall(GetNumGuildMembers)
if okN and not IsSec(tot)and type(tot)=="number"and tot>0 then
for i=1,min(floor(tot),1000)do
local okR,gn,_,_,_,_,_,_,_,go=pcall(GetGuildRosterInfo,i)
if okR and not IsSec(go)and go==true and not IsSec(gn)and IsStr(gn)and gn~=""then
local gk=Key(gn);if miss[gk]and not found[gk]then found[gk],rem=true,rem-1;if rem<=0 then break end end
end
end
end
end
return found
end
function D.SyncCrewStatuses(emit,useC,allowE)
EnsureDB()
local crew=DrvDb().crew;if not IsTbl(crew)or#crew==0 then return false end
local scanE,miss,hasM=(allowE~=false),{},false
if scanE then for i=1,#crew do local k=Key(crew[i]);if k~=""and not _ah(D.rosterKeys,k)then miss[k],hasM=Clean(crew[i]),true end end end
local eo={}
if hasM then
local now=Now()
local okC=useC and extAt>=0 and now>=extAt and(now-extAt)<_dc
if okC then for k in pairs(miss)do if not extChk[k]then okC=false;break end end end
if okC then eo=extOn else eo=_dw(miss);extAt,extOn,extChk=now,eo,{};for k in pairs(miss)do extChk[k]=true end end
end
local chg=false
for i=1,#crew do
local k=Key(crew[i])
if k~=""then
local m=_ah(D.rosterKeys,k)
local nxt=m and(m.online and"group"or"offline")or(not scanE and((D.crewStatus[k]=="online")and"online"or"offline")or(eo[k]and"online"or"offline"))
local on=(nxt=="group"or nxt=="online")
if D.crewStatus[k]~=nxt or D.crewOnline[k]~=on then D.crewStatus[k],D.crewOnline[k],chg=nxt,on,true end
end
end
if chg and emit then _ad()end;return chg
end
function D.ComputeSeats()
local d=DrvDb()
local mode,inR,inG=Str(d.seatsMode,"auto"):lower(),_at(),_ax()
local pend,rev=_bx();if rev then OS.After(0,_ad)end
local cap,mem=(inR or(mode=="raid"and not inG))and 40 or 5,1
if inR or inG then
local n=_ba()
if n>0 then mem=n else local c=0;for _ in pairs(D.rosterKeys)do c=c+1 end;mem=max(1,c)end
end
if mode=="manual"then return max(0,min(Floor0(d.seats,3),cap-mem))end
return max(0,cap-mem-pend)
end
local _ao,_cz,_dv,_du=-1,0,0,0
local function _db()
local now=Now()
if _ao>=0 and(now-_ao)<0.5 and now>=_ao then return _cz,_dv,_du end
local mapID,x,y=Places.Coords()
_cz,_dv,_du,_ao=mapID or 0,x or 0,y or 0,now
return _cz,_dv,_du
end
local function _by(d)
d=d or DrvDb()
local active=0
for i=1,#D.queue do
local st=D.queue[i].status
if st=="pending"or st=="accepted"then active=active+1 end
end
local seats,state=D.ComputeSeats(),D.state=="closed"and"offline"or D.state
local qr=(d.acceptQuickRides==true and d.autoInvite~=false and OS.IsQuickRideEligible()
and D.state=="open"and active==0 and seats>0
and not InCbt()and not IsRes()and not OS.PlayerIsAFK()
and not OS.PlayerIsDead()and not OS.PlayerInInstance()and not OS.PlayerOnTaxi()
and _af(false))and true or false
return state,qr,active,seats
end
local function _dk(d,state,qr,active,seats)
d=d or DrvDb()
local mapID,x,y=_db()
return{
name=OS.PlayerName(),dest=San(d.dest or"Orgrimmar",40),
mapID=mapID,x=x,y=y,price=Floor0(d.price,0),
seats=seats,queue=active,state=state,faction=OS.PlayerFaction(),
note=San(d.note or"",48),realm=OS.PlayerRealm(),quickRide=qr,
}
end
function D.GetShift()
local d=DrvDb()
local state,qr,active,seats=_by(d)
return _dk(d,state,qr,active,seats)
end
function D.IsBroadcasting()return D.state~="closed"end
local _al=nil
local function _ed(st,qr,ac,se)
if Host and IsFn(Host.IsEnabled)and not Host.IsEnabled("native")and not Host.IsEnabled("wuber")and not Host.IsEnabled("wyft")then return tostring(st).."|"..tostring((se or 0)>0)end
return tostring(st).."|"..tostring(qr).."|"..tostring(ac).."|"..tostring(se)
end
local function _ae(sh)
local shift=sh or D.GetShift()
_al=_ed(shift.state,shift.quickRide,shift.queue,shift.seats)
Host.BroadcastShift(shift)
return shift
end
_aa=function()
if not D.IsBroadcasting()then _al=nil;return false end
local d=DrvDb()
local st,qr,ac,se=_by(d)
local sig=_ed(st,qr,ac,se)
if sig==_al then return false end
_al=sig
Host.BroadcastShift(_dk(d,st,qr,ac,se))
return true
end
function D.SetAutoInvite(on)
EnsureDB()
local want=on and true or false
DrvDb().autoInvite=want
if not want and DrvDb().acceptQuickRides==true then
DrvDb().acceptQuickRides=false
Print("Quick Ride turned off (Auto-Invite is off).")
if D.IsBroadcasting()then _ae()end
else _aa()end
_ad();return true
end
function D.SetAcceptQuickRides(on)
EnsureDB()
local want=on and true or false
if want and not OS.IsQuickRideEligible()then DrvDb().acceptQuickRides=false;_ad();return false,"not_eligible"end
if want and DrvDb().autoInvite==false then
DrvDb().acceptQuickRides=false
Print("Auto-invite must be enabled to turn on Quick Ride.")
_ad();return false,"auto_invite_off"
end
DrvDb().acceptQuickRides=want
if D.IsBroadcasting()then _ae()end
_ad();return true
end
local function _bh()
if not OS.AdapterHost then return end
for _,id in ipairs({"wuber","wyft","native","sumunion"})do
local a=Host.Get(id)
if a and IsFn(a.ResetReachProofs)then a.ResetReachProofs()end
end
end
function D.NoteRiderAsk()if D.IsBroadcasting()then D.lastRiderAskAt=Now()end end
local _ai,_ci=60,200
local _aj={}
local function _aw(t,ttl,now)
now=now or Now()
local n=0
for k,ts in pairs(t)do
if type(ts)~="number"or now<ts or(now-ts)>=ttl then t[k]=nil else n=n+1 end
end
if n>_ci then
for k in pairs(t)do
t[k]=nil;n=n-1;if n<=_ci then break end
end
end
end
local _cm,_as,_ab={},{},{}
function D.HasPendingDeclines()return#_ab>0 end
local function _cu()
if#_ab==0 or IsRes()then return end
local now,q,rem=Now(),_ab,{}
_ab={}
for i=1,#q do
local d=q[i]
if now>=d[5]and(now-d[5])<30 and not Host.SendDecline(d[1],d[2],d[3],d[4])then rem[#rem+1]=d end
end
for i=1,#rem do if#_ab<25 then _ab[#_ab+1]=rem[i]end end
end
local function _ak(adapterId,target,id,reason,throttled)
if not _bj(adapterId)then return false end
local now=Now()
if throttled then
local sk=Key(target)
if sk~=""and _cm[sk]and now>=_cm[sk]and(now-_cm[sk])<5 then return false,"throttled"end
local j=1
for i=1,#_as do if now>=_as[i]and(now-_as[i])<10 then _as[j]=_as[i];j=j+1 end end
for i=j,#_as do _as[i]=nil end
if#_as>=10 then return false,"throttled"end
if sk~=""then _cm[sk]=now;_aw(_cm,5,now)end
_as[#_as+1]=now
end
local sent,err=Host.SendDecline(adapterId,target,id,reason)
if not sent and(err=="restricted"or err=="throttle")and reason~="timeout"then
local j=1
for i=1,#_ab do local d=_ab[i];if now>=d[5]and(now-d[5])<30 then _ab[j]=d;j=j+1 end end
for i=j,#_ab do _ab[i]=nil end
for i=1,#_ab do if _ab[i][3]==id then return sent,err end end
if#_ab>=25 then _ca(_ab,1)end
_ab[#_ab+1]={adapterId,target,id,reason,now}
end
return sent,err
end
local function _bp()if D.IsBroadcasting()then _ae()end;_ad()end
function D.Open(dest,price,seats,note)
EnsureDB()
local d=OS.db.driver
if dest and San(dest,40)~=""then d.dest=Places.Normalize(dest)end
if price~=nil then d.price=Floor0(price,d.price)end
if seats~=nil then d.seats=min(39,Floor0(seats,d.seats))end
if note~=nil then d.note=San(note,48)end
D.manualPause,D.manualPauseReason,D.autoPausedReason,D.pauseReason=false,nil,nil,nil
D.lastRiderAskAt,D.lastSummonCastAt,D.lastSummonCastStage,D.lastSummonFailAt,_ao,_ap,_bt,_bm=0,0,nil,0,-1,nil,nil,nil
_bh()
D.state="open"
for _,id in ipairs({"wuber","wyft"})do local a=OS.AdapterHost and Host.Get(id);if a and IsFn(a.ResetWalk)then a.ResetWalk()end end
D.ScanRoster(true)
if not D.EvaluateAutoPause()then _ae()end
if IsTM()and OS.TestMode and IsFn(OS.TestMode.OnDriverOpen)then OS.TestMode.OnDriverOpen()end
_ad();return D.state
end
function D.Pause(reason)
if D.state=="closed"then return D.state end
D.state,D.manualPause,D.manualPauseReason="paused",true,reason or"manual"
D.pauseReason=D.manualPauseReason
_ae();_ad();return D.state
end
function D.Resume()
if D.state=="closed"then return D.state end
D.manualPause,D.manualPauseReason,D.pauseReason,_ap,D.state=false,nil,nil,nil,"open"
if not D.EvaluateAutoPause()then _ae()end
_ad();return D.state
end
function D.Close()
if D.state=="closed"then return D.state end
local shift=D.GetShift()
for i=1,#D.queue do
local e=D.queue[i]
if e then
if e.adapterId=="sumunion"then _bb(e.rawRider or e.rider or e.key)end
_ak(e.adapterId,e.rawRider or e.rider,e.id,"closed")
end
end
D.queue,D.pendingInvites={},{}
D.pendingSummonReqId,D.pendingSummonAt,D.castingReqId,D.lastSummonCastAt,D.lastSummonCastStage,D.lastRiderAskAt,D.lastSummonFailAt=nil,0,nil,0,nil,0,0
_bh();_ct()
D.state,D.pauseReason,D.manualPause,D.manualPauseReason,D.autoPausedReason="closed",nil,false,nil,nil
_al,_ao,_ap,_bt,_bm,_ag=nil,-1,nil,nil,nil,nil
_aw(_aj,_ai)
Host.CloseShift(shift);_ad();return D.state
end
function D.SetPrice(price)EnsureDB();local d,p=DrvDb(),Floor0(price,0);if d.price~=p then d.price=p;_bp()else _ad()end end
function D.SetSeats(seats)EnsureDB();DrvDb().seats=min(39,Floor0(seats,3));_aa();_ad()end
function D.SetSeatsMode(mode)
EnsureDB()
local m=Str(mode,"auto"):lower()
DrvDb().seatsMode=(m=="auto"or m=="raid"or m=="manual")and m or"auto"
_aa();_ad()
end
function D.UpdateShiftFields(dest,price,note)
EnsureDB()
local d,changed=OS.db.driver,false
if dest~=nil then
local nd=San(dest,40)
if nd~=""then local norm=Places.Normalize(nd);if norm~=""and d.dest~=norm then d.dest,changed=norm,true end end
end
if price~=nil then local np=Floor0(price,0);if d.price~=np then d.price,changed=np,true end end
if note~=nil then local nn=San(note,48);if(d.note or"")~=nn then d.note,changed=nn,true end end
if changed then _bp()end
return changed
end
function D.EvaluateAutoPause()
if D.state=="closed"then return false end
local _ef,_eh=IsRes()
local d=DrvDb()
if not d.autoPause then
D.autoPausedReason=nil
if D.manualPause then D.state,D.pauseReason="paused",D.manualPauseReason or"manual";return true end
if D.state=="paused"then D.state,D.pauseReason="open",nil;_ae();_ad()end
return false
end
local minShards,_dr=Floor0(d.minShards,1),0
for i=1,#D.queue do
local st=D.queue[i].stage
if st=="invited"or st=="joined"or st=="summoning"then _dr=_dr+1 end
end
local shards=OS.ShardCount()
_ap=shards
local reason=nil
if OS.PlayerIsDead()then reason="dead"
elseif _ef and not(_eh=="combat"and d.holdInCombat)then reason=_eh or"combat"
elseif OS.PlayerInInstance()then reason="instance"
elseif OS.PlayerOnTaxi()then reason="taxi"
elseif OS.PlayerIsAFK()then reason="afk"
elseif(shards-_dr)<max(1,minShards)then reason="shards"end
D.autoPausedReason=reason
local pr=D.manualPause and(D.manualPauseReason or"manual")or reason
if pr then
if D.state~="paused"or D.pauseReason~=pr then D.state,D.pauseReason="paused",pr;_ae();_ad()end
return true
elseif D.state=="paused"then
D.state,D.pauseReason="open",nil;_ae();_ad()
end
return false
end
function D.CrewList()
EnsureDB()
if _az then D.ScanRoster(true)end
local crew,out=DrvDb().crew,{}
for i=1,#crew do
local nm=crew[i]
local k=Key(nm)
local st=D.crewStatus[k]or(D.crewOnline[k]and"online"or"offline")
out[i]={name=nm,status=st}
end
return out
end
function D.AddCrew(name)
EnsureDB()
local clean,key,crew=Clean(name),Key(name),DrvDb().crew
if key==""then return false,"empty"end
if key==Key(OS.PlayerName())or OS.IsSelf(name)then return false,"self"end
for i=1,#crew do if KeyEq(Key(crew[i]),key)then return false,"duplicate"end end
if#crew>=3 then return false,"max"end
crew[#crew+1]=clean
_bz();D.SyncCrewStatuses(false,true,true);_ad();return true
end
function D.RemoveCrew(name)
EnsureDB()
local key,crew=Key(name),DrvDb().crew
for i=#crew,1,-1 do
if KeyEq(Key(crew[i]),key)then
_ca(crew,i);D.crewOnline[key],D.crewStatus[key]=nil,nil
_bz();_ad();return true
end
end
return false
end
function D.InviteCrew()
if IsRes()then return 0,"restricted"end
if not _af(false)then Print("Only the party/raid leader or assistant can invite crew.");return 0,"not_leader"end
EnsureDB()
if _az then D.ScanRoster(true)end
local crew,selfKey,cnt=DrvDb().crew or{},Key(OS.PlayerName()),0
for i=1,#crew do
if D.ComputeSeats()<=0 then break end
local nm,k=crew[i],Key(crew[i])
if k~=""and k~=selfKey and not OS.IsSelf(nm)and not _ah(D.rosterKeys,k)and not _ah(D.pendingInvites,k)and _cw(nm)then
D.pendingInvites[k],_ag=Now()+_dj,k;cnt=cnt+1
end
end
if cnt>0 then _aa();_ad()end
return cnt
end
_am=function(reqId)
for i=1,#D.queue do if D.queue[i].id==reqId then return D.queue[i],i end end
return nil,nil
end
local function _bc(reqId)
if reqId~=nil then return _am(reqId)end
return D.queue[1]
end
_ac=function(keepAlive)
local pos,now=0,Now()
for i=1,#D.queue do
local e=D.queue[i]
if(e.status=="pending"or e.status=="accepted")and(e.stage=="queued"or e.stage=="accepted")then
pos=pos+1
if _bj(e.adapterId)and not(e.isQuickRide and e.stage=="queued")and(not keepAlive or e._lastPPos~=pos or(now-(e._lastPAt or 0))>=60)then
if Host.SendQueuePos(e.adapterId,e.rawRider or e.rider,e.id,pos,pos*45,keepAlive and true or false)then e._lastPPos,e._lastPAt=pos,now end
end
end
end
end
local function _cn(nm)
local s,r=Full(nm),OS.PlayerRealm()
return(s~=""and not s:find("-",1,true)and r~=""and r~="Unknown")and(s.."-"..r)or s
end
_cc=function()
local names,crew={},DrvDb().crew or{}
for i=1,#crew do names[i]=_cn(crew[i])end
return names
end
local function SendStage(e,st)
return(not _bj(e.adapterId))or Host.SendStage(e.adapterId,e.rawRider or e.rider,e.id,st,_cn(OS.PlayerName()),_cc())
end
_bs=function(e)
if not e or e.status~="accepted"or e.stage=="arrived"or e.stage=="paid"then return false end
e.stage=e.paid and"paid"or"arrived"
SendStage(e,e.stage)
if not e.paid then OS.PlayAlert("arrived")end
return true
end
_bu=function(noEmit)
if IsTM()or#D.queue==0 then return false end
local changed=false
for i=1,#D.queue do
local e=D.queue[i]
local st=e and e.stage
if e and e.status=="accepted"and(st=="portal"or st=="summon_accepted"or(st=="summoning"and D.castingReqId~=e.id))then
local m=_ah(D.rosterKeys,e.key)
local unit=(m and m.unit)or D.FindUnitToken(e.rawRider or e.rider)
if unit and _dx(unit)and _bs(e)then changed=true end
end
end
if changed and not noEmit then _ad()end
return changed
end
_ar=function(e)
if not e then return end
e.qrExpiresAt=nil
if e.adapterId=="sumunion"then _bb(e.rawRider or e.rider or e.key)end
if e.key then _dp(e.key)end
if D.pendingSummonReqId==e.id then D.pendingSummonReqId,D.pendingSummonAt=nil,0 end
if D.castingReqId==e.id then D.castingReqId=nil end
if D.tradeState and D.tradeState.reqId==e.id then D.tradeState.reqId=nil end
end
function D.EvictAdapterQueue(adapterId)
if not IsStr(adapterId)or adapterId==""or#D.queue==0 then return 0 end
local id,_dn=adapterId:lower(),0
for i=#D.queue,1,-1 do
local e=D.queue[i]
if e and e.adapterId==id and e.stage~="arrived"and e.stage~="paid"then
_ak(e.adapterId,e.rawRider or e.rider,e.id,"closed",false)
_ar(e);_ca(D.queue,i);_dn=_dn+1
end
end
if _dn>0 then _ac();D.EvaluateAutoPause();_aa();_ad()end
return _dn
end
local function _br(e,idx)
_ar(e);_ca(D.queue,idx)
_aw(_aj,_ai)
_ac();D.EvaluateAutoPause();_aa();_ad()
end
function D.AcceptById(reqId,fromInvite)
local e=_am(reqId)
if not e then return false,"no_entry"end
if not IsTM()and(InCbt()or IsRes())then return false,"restricted"end
if not _ah(D.rosterKeys,e.key)then
if not _af(false)then return false,"not_leader"end
if(D.ComputeSeats()+(_ah(D.pendingInvites,e.key)and 1 or 0))<=0 then return false,"full"end
end
local _ee=(e.status=="pending")
local fp=Floor0(e.isQuickRide and e.price or(DrvDb().price or e.price),e.price)
if _bj(e.adapterId)then
local sent,err=Host.SendAccept(e.adapterId,e.rawRider or e.rider,e.id,fp,45)
if not sent then return false,err or"send_failed"end
end
for i=#_ab,1,-1 do if _ab[i][3]==e.id then _ca(_ab,i)end end
e.price,e.qrExpiresAt,e.status,e.stage=fp,nil,"accepted","accepted"
_ac()
local autoInv=false
if _ee and not fromInvite and not InCbt()and not IsRes()
and(_ah(D.rosterKeys,e.key)or(_af(false)and D.ComputeSeats()>0))then
autoInv=D.OnInviteClicked(e.id)and true or false
end
if not autoInv and not fromInvite then _aa();_ad()end
return true
end
function D.Decline(reqId,reason)
local e,idx=_am(reqId)
if not e then return false end
_ak(e.adapterId,e.rawRider or e.rider,e.id,reason or"busy",false)
_br(e,idx);return true
end
local function _de()
local ps=_al
D.EvaluateAutoPause()
if D.IsBroadcasting()and _al==ps then _aa()end
_ad();return true
end
local function _eb(e,t)if e.adapterId=="sumunion"and not e._suOkSent and Host.SendAccept(e.adapterId,t,e.id,e.price,45)then e._suOkSent=true end end
function D.OnInviteClicked(reqId)
local e=_bc(reqId)
if not e then return false,"no_entry"end
if IsRes()then return false,"restricted"end
local _ej=_ah(D.rosterKeys,e.key)and true or false
if not _ej then
if not _af(false)then Print("Only the party/raid leader or assistant can invite riders.");return false,"not_leader"end
if(D.ComputeSeats()+(_ah(D.pendingInvites,e.key)and 1 or 0))<=0 then Print("No open group seats available.");return false,"full"end
end
local didAcc=false
if e.status=="pending"then
local ok,err=D.AcceptById(e.id,true)
if not ok then return false,err end
didAcc=true
end
e.qrExpiresAt=nil
local target=e.rawRider or e.rider
if _ej then
_dp(e.key);e.stage="joined"
_eb(e,target)
SendStage(e,"ingroup")
return _de()
end
if not _cw(target)then
if didAcc then _aa();_ad()end
return false,"invite_failed"
end
local now=Now()
if e.isQuickRide then _aj[e.key]=now;_aw(_aj,_ai,now)end
D.pendingInvites[e.key],e.stage,_ag=now+_dj,"invited",e.key
_eb(e,target)
SendStage(e,"invited")
return _de()
end
function D.KickRider(reqId)
local e=_bc(reqId)
if not e then return false,"no_entry"end
if IsRes()then return false,"restricted"end
if not IsTM()and not _af(true)then Print("Only the party/raid leader or assistant can remove riders.");return false,"not_leader"end
local rawT=e.rawRider or e.rider
local target,kicked=OS.CompactTarget(rawT),false
if IsTM()then Print("[Test Mode] Simulated kick for "..Clean(rawT)..".");kicked=true
else
local ufn=IsFn(UninviteUnit)and UninviteUnit or(IsTbl(C_PartyInfo)and IsFn(C_PartyInfo.UninviteUnit)and C_PartyInfo.UninviteUnit or nil)
if ufn then kicked=pcall(ufn,target)and true or false end
end
if not kicked then return false,"kick_failed"end
local now=Now()
_aj[e.key]=now
_aw(_aj,_ai,now)
D.Decline(e.id,"kicked");return true
end
function D.OpenTradeWith(reqId)
local e=_bc(reqId)
if not e then return false,"no_entry"end
if InCbt()or IsRes()then Print("Cannot open trade during combat.");return false,"combat"end
if IsTM()then
if OS.TestMode and IsFn(OS.TestMode.SimulateTrade)then return OS.TestMode.SimulateTrade(e.id)end
Print("[Test Mode] Simulated trade with "..Clean(e.rider)..".");return true
end
local unit=D.FindUnitToken(e.rawRider or e.rider)
if not unit then Print(e.rider.." is not in your party or raid.");return false,"not_in_group"end
if IsFn(CheckInteractDistance)and not _an(CheckInteractDistance,unit,2)then
Print(e.rider.." is too far away to trade.");return false,"out_of_range"
end
if not IsFn(InitiateTrade)then return false,"unavailable"end
if not pcall(InitiateTrade,unit)then return false,"trade_failed"end
return true
end
local function _bg(e,nextStage)
if not e then return false,"no_entry"end
local st=nextStage or"summoning"
local sent,err=SendStage(e,st)
if not sent then return false,err or"send_failed"end
e.stage,D.castingReqId,D.pendingSummonReqId,D.pendingSummonAt=st,e.id,nil,0
if st=="portal"then D.EvaluateAutoPause()end
_ad();return true
end
function D.OnSummonClicked(reqId)
local e=_bc(reqId)
if not e then return false,"no_entry"end
if IsRes()then return false,"restricted"end
if D.castingReqId==e.id then return true,"casting"end
local now=Now()
if D.lastSummonFailAt>0 and now>=D.lastSummonFailAt and(now-D.lastSummonFailAt)<=0.25 then
D.lastSummonFailAt=0;return false,"cast_failed"
end
if D.lastSummonCastAt>0 and(now-D.lastSummonCastAt)<=1 then
local st=D.lastSummonCastStage or"summoning"
D.lastSummonCastAt,D.lastSummonCastStage=0,nil
return _bg(e,st)
end
D.pendingSummonReqId,D.pendingSummonAt=e.id,now
_ad();return true,"pending_cast"
end
function D.MarkPaid(reqId)
local e=_bc(reqId)
if not e then return false,"no_entry"end
e.paid,e.stage=true,"paid"
SendStage(e,"paid");_ad();return true
end
function D.MarkDone(reqId)
local e,idx=_am(reqId)
if not e then return false end
if _bj(e.adapterId)then Host.SendStage(e.adapterId,e.rawRider or e.rider,e.id,"done")end
if(e.stage=="arrived"or e.stage=="paid"or e.stage=="summon_accepted")and OS.RecordSummon then OS.RecordSummon()end
_br(e,idx);return true
end
function D.OnThanksClicked(reqId)
local e=_bc(reqId)
if not e then return false,"no_entry"end
return D.MarkDone(e.id)
end
function D.ReachabilityStatus()
if IsTM()then return{level="ok",summary="Test Mode"}end
local now,d=Now(),DrvDb()
local function RF(id)local a=Host.Get(id);return(a and IsFn(a.ReachFacts))and a.ReachFacts()or{enabled=false}end
local wf,yf,nf,sf=RF("wuber"),RF("wyft"),RF("native"),RF("sumunion")
local pr,seats=floor(Num(d.price,0)),D.ComputeSeats()
local priceOk=(not wf.enabled)or(pr==0 and d.acceptQuickRides==true)or(pr>=10000)
local isA=OS.PlayerFaction()=="A"
local echoAt=max(wf.enabled and Num(wf.lastOwnEchoAt,0)or 0,yf.enabled and Num(yf.lastOwnEchoAt,0)or 0,nf.enabled and Num(nf.lastOwnEchoAt,0)or 0,sf.enabled and Num(sf.lastOwnEchoAt,0)or 0)
local _ei=max(wf.enabled and Num(wf.lastOtherHeardAt,0)or 0,yf.enabled and Num(yf.lastOtherHeardAt,0)or 0,nf.enabled and Num(nf.lastOtherHeardAt,0)or 0,sf.enabled and Num(sf.lastOtherHeardAt,0)or 0)
local _ek,_ea,_dy=echoAt>0 and(now-echoAt)or nil,_ei>0 and(now-_ei)or nil,D.lastRiderAskAt>0 and(now-D.lastRiderAskAt)or nil
local _dz=(nf.enabled and nf.joined)or(wf.enabled and wf.joined and wf.locked)or(yf.enabled and yf.joined and yf.locked)or(sf.enabled and sf.joined)
local netLvl=_dz and"warn"or"bad"
local function CJ(f,nm,fb)if f.needsManualJoin then return netLvl,"Not on "..nm,"Type /join "..Str(f.channel,fb)end;return"check","Joining "..nm.."...","Joining "..Str(f.channel,fb)end
local level,summary,fixText="check","Checking...",nil
if D.state~="open"then
local p=D.state=="paused"
level,summary=p and"warn"or"bad",p and"Paused"or"Unavailable"
fixText=p and("Paused"..(D.pauseReason and(" ("..D.pauseReason..")")or"")..". Click Resume when ready.")or"Click Start Summon Service in Drive."
elseif not wf.enabled and not yf.enabled and not nf.enabled and not sf.enabled then level,summary,fixText="bad","No networks","Enable Wuber, Wyft, OPENSUM, or Union."
elseif(wf.enabled and wf.channelCapHit)or(yf.enabled and yf.channelCapHit)or(nf.enabled and nf.channelCapHit)or(sf.enabled and sf.channelCapHit)then level,summary,fixText="bad","Channels full","Leave an unused channel (/leave <name>)."
elseif seats<=0 then level,summary,fixText="bad","Group full","Free a seat or change Seats Mode in Settings."
elseif(_ax()or _at())and not _af(false)then level,summary,fixText="warn","Not leader","Ask party leader for lead or assist."
elseif wf.enabled and not wf.wuberConflict and not priceOk then level,summary,fixText="bad","Price < 1g","Raise price to 1g+ for Wuber visibility."
elseif(wf.enabled and wf.loginDeferred)or(yf.enabled and yf.loginDeferred)or(nf.enabled and nf.loginDeferred)or(sf.enabled and sf.loginDeferred)then level,summary,fixText="check","Joining...","Waiting for default chat channels."
elseif wf.enabled and wf.wuberConflict then level,summary,fixText=netLvl,"Wuber conflict","Disable Wuber addon in AddOns and /reload."
elseif wf.enabled and(wf.needsManualJoin or not wf.joined)then level,summary,fixText=CJ(wf,"Wuber",isA and"WuberRideA"or"WuberRideH")
elseif yf.enabled and yf.wyftConflict then level,summary,fixText=netLvl,"Wyft conflict","Disable Wyft addon in AddOns and /reload."
elseif yf.enabled and(yf.needsManualJoin or not yf.joined)then level,summary,fixText=CJ(yf,"Wyft",isA and"WyftRideA"or"WyftRideH")
elseif nf.enabled and not nf.joined then level,summary,fixText=netLvl,"Not on channel","Type /join "..Str(nf.channel,isA and"OpenSummonA"or"OpenSummonH")
elseif sf.enabled and sf.tsuConflict then level,summary,fixText="warn","TSU active","Disable TSU summons (/su summons off) or turn off Union."
elseif sf.enabled and not sf.joined then level,summary,fixText=(_dz or sf.tsuLoaded)and"warn"or"bad","Not on Union","Type /join "..Str(sf.channel~=""and sf.channel or nil,"SummonersUnion")
elseif(_ek and _ek<=600)and((_ea and _ea<=300)or(_dy and _dy<=900))then level,summary="ok","Visible"
else level,summary,fixText="check","Checking","Waiting for channel echo & peer proof. Click Check again."end
return{level=level,summary=summary,fixText=fixText}
end
function D.CheckReachabilityNow()
if D.IsBroadcasting()then _ae()end
Host.PingAll(true);_ad();return D.ReachabilityStatus()
end
local function Plan(m,t,s,mc,id,qr)return{mode=m,title=t,sub=s,macro=mc or"",reqId=id,isQuickRide=qr}end
function D.NextButtonPlan(macroBuilder,selectedReqId)
if D.state=="closed"then return Plan("idle","Unavailable","Start Summon Service in Drive")end
if InCbt()or IsRes()then return Plan("wait",InCbt()and"Paused during combat"or"Paused (restricted)","Actions resume when combat ends")end
EnsureDB()
local dCfg=DrvDb()
local kw=San(dCfg.whisperKeyword or"summon",20)
if kw==""then kw="summon"end
local shiftDest,shiftPrice=San(dCfg.dest or"Orgrimmar",40),Floor0(dCfg.price,0)
local _dm=(not IsTM()and IsFn(macroBuilder))and macroBuilder or function()return""end
local q,paidE,_cl,_dh,_df,_bv,_be,_cr,_cq,_cy=D.queue
local function _ec(e)
local st,m=Str(e.stage,e.status),_ah(D.rosterKeys,e.key)
if st=="paid"and not paidE then paidE=e
elseif st=="joined"or(m and e.status=="accepted"and(st=="invited"or st=="accepted"))then
if(not m)or(m.online~=false and not _an(UnitIsDeadOrGhost,m.unit))then
if not _cl then _cl=e end
elseif not _dh then _dh=e end
elseif st=="summoning"and not _df then _df=e
elseif(st=="portal"or st=="summon_accepted")and not _bv then _bv=e
elseif st=="arrived"and not _be then _be=e
elseif e.isQuickRide and st=="queued"and e.qrExpiresAt~=nil and not _cr then _cr=e
elseif st=="invited"and not _cq then _cq=e
elseif(st=="queued"or st=="accepted"or e.status=="pending")and not _cy then _cy=e end
end
if selectedReqId then local sel=_am(selectedReqId);if sel then _ec(sel)end end
for i=1,#q do _ec(q[i])end
_cl=_cl or _dh
local function _cj(e)
local tgt,uninv,_eg=OS.CompactTarget(e.rawRider or e.rider,true),"","/stopmacro [combat]\n"
if dCfg.autoKickAfterThanks~=false and(_ax()or _at())and _af(true)and D.FindUnitToken(e.rawRider or e.rider)and tgt~=""then
uninv="/uninvite "..tgt
end
local wPfx=(tgt~="")and("/w "..tgt.." ")or""
local avail=max(0,255-#_eg-((uninv~=""and(#uninv+1)or 0)+#wPfx))
local t=San(dCfg.thanksText,180)
local thanks=(wPfx~=""and avail>0)and OS.FormatTemplate(t~=""and t or OS.DEFAULTS.driver.thanksText,{
rider=e.rider,driver=OS.PlayerName(),dest=shiftDest,price=_do(e)and FM(e.price,"Free")or(e.price or 0),
},avail)or""
if thanks==""and wPfx~=""and avail>0 then thanks=Tr(OS.DEFAULTS.driver.thanksText,avail)end
local lines={}
if thanks~=""then lines[#lines+1]=wPfx..thanks end
if uninv~=""then lines[#lines+1]=uninv end
local r=(#lines>0)and(_eg..tconcat(lines,"\n"))or"";return#r>255 and Tr(r,255)or r
end
if paidE then
return Plan("thanks","Thank "..Tr(paidE.rider,20).." & Finish","Click: whispers thanks & finishes ride",_cj(paidE),paidE.id)
end
if D.tradeState and D.tradeState.open and D.tradeState.reqId then
local te=_am(D.tradeState.reqId)
if te then return Plan("wait",Tr(te.rider,18).." is trading","Offered "..FM(D.tradeState.offered,"0c").." / "..FM(te.price,"0c").." - click Trade in game window","",te.id)end
end
if _cl then return Plan("summon","Summon: "..Tr(_cl.rider,22),"Click: dismounts, targets & casts Ritual of Summoning",_dm(_cl),_cl.id)end
if _df then return Plan("wait","Summoning "..Tr(_df.rider,22),"Your crew clicks the portal","",_df.id)end
if _bv then
if _bv.adapterId=="whisper"then return Plan("summon","Re-summon or wait: "..Tr(_bv.rider,16),"Whisper rider has no addon; click Done after trade",_dm(_bv),_bv.id)end
local isP=(_bv.stage=="portal")
return Plan(isP and"summon"or"wait","Summon sent to "..Tr(_bv.rider,20),"Waiting for rider to accept summon",isP and _dm(_bv)or"",_bv.id)
end
if _be then
if floor(Num(_be.price,0))<=0 then
local lbl=_do(_be)and"Finish free ride: "or"Finish ride: "
return Plan("thanks",lbl..Tr(_be.rider,16),"Click to finish ride",_cj(_be),_be.id)
end
return Plan("wait","Waiting for "..Tr(_be.rider,18).."'s "..FM(_be.price),"Rider will trade you (or click Paid in row)","",_be.id)
end
local function QrPlan(e)
local sfx=e.qrExpiresAt and(" ("..max(1,ceil(e.qrExpiresAt-Now())).."s)")or""
return Plan("invite","Accept Quick Ride: "..Tr(e.rider,16)..sfx,"Quick Ride · "..FM(e.price,"Free").." · Click to auto-invite","",e.id,true)
end
if _cr then return QrPlan(_cr)end
if _cq then return Plan("summon","Invited "..Tr(_cq.rider,22),"Waiting to join group (click once joined to summon)",_dm(_cq),_cq.id)end
if D.state=="paused"then return Plan("wait","Paused"..(D.pauseReason and(" ("..D.pauseReason..")")or""),"No new invites - click Resume")end
if _cy then
if _cy.isQuickRide then return QrPlan(_cy)end
return Plan("invite","Invite "..Tr(_cy.rider,20),"Click to invite rider into group","",_cy.id,false)
end
return Plan("idle","Available - waiting for riders",FM(shiftPrice,dCfg.acceptQuickRides and"Free"or nil).." to "..shiftDest.." - whisper word: "..kw)
end
function D.HasPendingQuickRide()
for i=1,#D.queue do
local e=D.queue[i]
if e and e.isQuickRide and e.stage=="queued"and e.qrExpiresAt~=nil then return true end
end
return false
end
local function _ay(req)
local rawRider=Full(req.rawRider or req.rider)
local rk=Key(rawRider)
if rk==""or rk==Key(OS.PlayerName())or OS.IsSelf(rawRider)then return false end
if OS.Block and OS.Block.IsBlocked(rawRider,"rider")then return false end
local function Reject(why)_ak(req.adapterId,rawRider,req.id,why,true);return false end
if D.state=="closed"then return Reject("closed")end
D.EvaluateAutoPause()
if D.state=="paused"then return Reject(D.pauseReason or"busy")end
if _am(req.id)then return false end
EnsureDB()
local isSu=(req.adapterId=="sumunion")
local d,now=DrvDb(),Now()
local shiftDest=San(d.dest or"",40)
local _dd=isSu and""or San(req.dest or"",40)
if not isSu and _dd~=""and not Places.GoesTo(d.dest or"",_dd)then return Reject("closed")end
local isQr=(not isSu)and(req.isQuickRide and true or false)or false
local _cp=min(999999999,Floor0(isQr and req.price or d.price,0))
for i=1,#D.queue do
local ex=D.queue[i]
if KeyEq(ex.key,rk)then
if ex.stage=="paid"and not _ah(D.rosterKeys,rk)then
if OS.RecordSummon then OS.RecordSummon()end
_ar(ex);_ca(D.queue,i);break
elseif _em(req.adapterId)and ex.adapterId=="whisper"then
if isQr or ex.stage=="arrived"or ex.stage=="paid"or IsRes()then return Reject("busy")end
if isSu and((ex.status=="pending"and d.autoInvite==false)or(not _ah(D.rosterKeys,rk)and ex.stage~="invited"and ex.stage~="joined"and ex.stage~="summoning"and ex.stage~="portal"))then return Reject("busy")end
local newP=Floor0(d.price,_cp)
if not Host.SendAccept(req.adapterId,rawRider,req.id,newP,45)then return false end
local oid=ex.id
ex.id,ex.adapterId,ex.rawRider,ex.isQuickRide,ex.price=req.id,req.adapterId,rawRider,false,newP
if isSu then ex._suOkSent=true end
if _dd~=""then ex.dest=_dd end
if D.pendingSummonReqId==oid then D.pendingSummonReqId=ex.id end
if D.castingReqId==oid then D.castingReqId=ex.id end
if D.tradeState and D.tradeState.reqId==oid then D.tradeState.reqId=ex.id end
if ex.status=="pending"and d.autoInvite~=false then ex.status,ex.stage="accepted","accepted"end
local st=ex.stage
if st=="invited"or st=="summoning"or st=="portal"or st=="paid"then SendStage(ex,st)
elseif st=="joined"then SendStage(ex,"ingroup")
elseif st=="queued"or st=="accepted"then _ac()end
_ad();return true
end
return Reject("busy")
end
end
local invAt=_ah(_aj,rk)
local _ds=invAt and(now-invAt)<_ai
if isQr then
if not(d.acceptQuickRides==true and d.autoInvite~=false and OS.IsQuickRideEligible())then return Reject("no_quickride")end
local shiftPrice=Floor0(d.price,0)
local priceOk=(shiftPrice==0)and(_cp==0)or(shiftPrice>0 and _cp>=1000 and _cp<=20000 and(_cp%1000)==0)
if not priceOk then return Reject("price")end
if#D.queue>0 or InCbt()or IsRes()or OS.PlayerIsAFK()or OS.PlayerIsDead()
or OS.PlayerInInstance()or OS.PlayerOnTaxi()
or not _af(false)or D.ComputeSeats()<=0 or _ds then return Reject("busy")end
elseif#D.queue>=25 then return Reject("full")end
local e={
id=req.id,rider=Clean(rawRider),rawRider=rawRider,key=rk,
adapterId=req.adapterId,dest=(_dd~=""and _dd or shiftDest),price=_cp,
isQuickRide=isQr,qrExpiresAt=isQr and(now+_cb)or nil,
status="pending",stage="queued",
}
D.queue[#D.queue+1]=e
D.lastRiderAskAt=now
if isQr then
if D.IsBroadcasting()then _ae()end
_ad();OS.PlayAlert("request")
Print("New |cfffbbf24[QUICK]|r"..(_el[e.adapterId]or"").." from "..e.rider.." ("..FM(e.price,"Free")..") — click Accept within 5s!")
local _eo=e.id
OS.After(_cb,function()
local cur,idx=_am(_eo)
if not cur or cur.stage~="queued"then return end
cur.qrExpiresAt=nil;_ca(D.queue,idx)
_ak(cur.adapterId,cur.rawRider or cur.rider,cur.id,"timeout",false)
if not cur._qrRestricted and not InCbt()and not IsRes()then
EnsureDB();DrvDb().acceptQuickRides=false
Print("Quick Ride turned off (not accepted within 5s). Your normal shift is still open.")
end
_ac()
if D.IsBroadcasting()then _ae()end
_ad()
end)
return true
end
OS.PlayAlert("request")
Print("New |cff38bdf8[NORM]|r"..(_el[e.adapterId]or"").." from "..e.rider.." ("..FM(e.price,_do(e))..")")
local autoInv=false
if not _ds and d.autoInvite~=false and not InCbt()and not IsRes()
and not OS.PlayerInInstance()and not OS.PlayerOnTaxi()and not OS.PlayerIsDead()and not D.HasPendingQuickRide()
and(_ah(D.rosterKeys,rk)or(_af(false)and D.ComputeSeats()>0))then
_aj[rk]=now
_aw(_aj,_ai,now)
autoInv=D.OnInviteClicked(e.id)and true or false
end
if not autoInv and e.status=="pending"then
if _bj(req.adapterId)then _ac()end
_aa();_ad()
end
return true
end
OS.On("RIDE_REQUEST",function(req)
if IsTbl(req)and req.id and req.rider then _ay(req)end
end)
OS.On("BLOCKLIST_CHANGED",function()
if not OS.Block then return end
local changed=false
for i=#D.queue,1,-1 do
local e=D.queue[i]
if e and e.stage~="arrived"and e.stage~="paid"and OS.Block.IsBlocked(e.rawRider or e.rider,"rider")then
_ar(e);_ca(D.queue,i);changed=true
end
end
if changed then _ac();_aa();_ad()end
end)
local _bo={" thanks "," thx "," thank "," cancel "," how much "," wts "," nvm "}
RegEv("CHAT_MSG_WHISPER",function(_,text,sender)
if IsTM()or D.state~="open"or IsSec(text)or IsSec(sender)then return end
EnsureDB()
local dCfg=DrvDb()
local rawKw=Str(dCfg.whisperKeyword or"summon","summon"):lower():match("^%s*(.-)%s*$")or""
if rawKw==""then return end
local kw=rawKw:gsub("[%c%p]"," "):gsub("%s+"," "):match("^%s*(.-)%s*$")or""
local rawS=Full(sender)
if rawS==""or Key(rawS)==Key(OS.PlayerName())or OS.IsSelf(rawS)then return end
local rl=Str(text,""):lower()
if rl:find("?",1,true)then return end
if kw==""then
if(rl:match("^%s*(.-)%s*$")or"")~=rawKw then return end
else
local clean=rl:gsub("[%c%p]"," "):gsub("%s+"," "):match("^%s*(.-)%s*$")or""
if clean==""then return end
local pad=" "..clean.." "
if not pad:find(" "..kw.." ",1,true)then return end
for i=1,#_bo do if pad:find(_bo[i],1,true)then return end end
end
_ay({
id=OS.NewId(),rider=Clean(rawS),rawRider=rawS,adapterId="whisper",
dest=San(dCfg.dest or"Orgrimmar",40),price=Floor0(dCfg.price,0),
})
end)
OS.On("RIDE_EVENT",function(evt)
if not IsTbl(evt)or not evt.id then return end
local e,idx=_am(evt.id)
if not e then return end
local fk=Key(evt.from)
if fk==""or not KeyEq(fk,e.key)then return end
if evt.kind=="C"then
local st=e.stage
if st=="arrived"or st=="paid"then return end
if st=="invited"or st=="joined"or st=="summoning"or st=="portal"or st=="summon_accepted"then
Print(e.rider.." cancelled while "..st.."!");OS.PlayAlert("cancel")
end
_br(e,idx)
elseif evt.kind=="Y"then
if e.status=="accepted"and e.stage~="summon_accepted"and e.stage~="arrived"and e.stage~="paid"then
e.stage=e.paid and"paid"or"summon_accepted"
if e.stage=="paid"then SendStage(e,"paid")end
_ad()
end
elseif evt.kind=="L"then
if e.status=="accepted"and e.stage~="paid"then
e.stage=e.paid and"paid"or"arrived"
if e.stage=="paid"then SendStage(e,"paid")end
_ad()
end
end
end)
local _aq=nil
local function _da()
if _aq~=nil then return _aq end
local fn=(IsTbl(C_Spell)and IsFn(C_Spell.GetSpellName))and C_Spell.GetSpellName or(IsFn(GetSpellInfo)and GetSpellInfo or nil)
if fn then
local ok,nm=pcall(fn,_au)
if ok and not IsSec(nm)and IsStr(nm)and nm~=""then _aq=nm:lower();return _aq end
end
return nil
end
local function _bi(v)
if not IsStr(v)or IsSec(v)or v==""then return false end
local lv,loc=v:lower(),_da()
return(loc and lv==loc)or lv:find("ritual of summoning",1,true)~=nil
end
local function _bf(a2,a3)
if a2==nil and a3==nil then return true end
if not IsSec(a3)then
if type(a3)=="number"then return a3==_au end
if a3~=nil and _dq(a3)==_au then return true end
end
if not IsSec(a2)then
if type(a2)=="number"then return a2==_au end
if a2~=nil and _dq(a2)==_au then return true end
end
return _bi(a2)or _bi(a3)
end
local function _ce(ev,unit,a2,a3)
if IsSec(unit)or unit~="player"or not _bf(a2,a3)then return end
D.lastSummonFailAt=0
local now,st=Now(),(ev=="UNIT_SPELLCAST_CHANNEL_START")and"portal"or"summoning"
if D.pendingSummonReqId and(now-D.pendingSummonAt)<=10 then
local e=_am(D.pendingSummonReqId)
if e then _bg(e,st);return end
end
if ev=="UNIT_SPELLCAST_CHANNEL_START"and D.castingReqId then
local e=_am(D.castingReqId)
if e and e.stage=="summoning"then _bg(e,"portal");return end
end
D.lastSummonCastAt,D.lastSummonCastStage=now,st
end
local function _cf(ev,unit,a2,a3)
if IsSec(unit)or unit~="player"or not _bf(a2,a3)then return end
local _en=(D.pendingSummonReqId~=nil or D.castingReqId~=nil)
if ev=="UNIT_SPELLCAST_FAILED"then
D.lastSummonFailAt=_en and 0 or Now()
if not D.castingReqId then D.lastSummonCastAt,D.lastSummonCastStage=0,nil end
end
local changed=false
if D.pendingSummonReqId then D.pendingSummonReqId,D.pendingSummonAt,changed=nil,0,true end
if ev=="UNIT_SPELLCAST_INTERRUPTED"and D.castingReqId then
local e=_am(D.castingReqId)
D.castingReqId=nil
if e and(e.stage=="summoning"or e.stage=="portal")then
e.stage=D.FindUnitToken(e.rawRider or e.rider)and"joined"or"accepted"
SendStage(e,"failed")
Print("Summon failed or interrupted for "..e.rider..".");changed=true
end
end
if changed then _ad()end
end
RegEv("UNIT_SPELLCAST_START",_ce)
RegEv("UNIT_SPELLCAST_CHANNEL_START",_ce)
RegEv("UNIT_SPELLCAST_FAILED",_cf)
RegEv("UNIT_SPELLCAST_INTERRUPTED",_cf)
RegEv("UNIT_SPELLCAST_CHANNEL_STOP",function(_,unit,a2,a3)
if not IsSec(unit)and unit=="player"and D.castingReqId and _bf(a2,a3)then
local e=_am(D.castingReqId)
D.castingReqId=nil
if e and e.stage=="summoning"then
e.stage=D.FindUnitToken(e.rawRider or e.rider)and"joined"or"accepted"
_ad()
end
end
end)
local function _bn()
if InCbt()or IsRes()then
for i=1,#D.queue do local e=D.queue[i];if e.isQuickRide and e.qrExpiresAt then e._qrRestricted=true end end
end
D.EvaluateAutoPause();_aa()
end
function D.OnCombatExit()_cu();D.EvaluateAutoPause();_aa()end
local function _av(rawName)
local k,chg=Key(rawName),false
if k==""then return false end
if _dp(k)then chg=true end
for i=#D.queue,1,-1 do
local e=D.queue[i]
if KeyEq(e.key,k)and not _ah(D.rosterKeys,e.key)and e.stage~="arrived"and e.stage~="paid"then _ar(e);_ca(D.queue,i);chg=true end
end
if chg then _ac();D.EvaluateAutoPause();_aa();_ad()end
return chg
end
OS.On("DRIVER_UNREACHABLE",_av)
RegEv("ADDON_RESTRICTION_STATE_CHANGED",function()if IsRes()then _bn()else D.OnCombatExit()end end)
RegEv("PLAYER_LOGOUT",function()
if IsTM()then return end
for i=1,#D.queue do
local e=D.queue[i]
if e then
if e.adapterId=="sumunion"then _bb(e.rawRider or e.rider or e.key)end
_ak(e.adapterId,e.rawRider or e.rider,e.id,"closed")
end
end
if D.IsBroadcasting()then Host.CloseShift(D.GetShift())end
if OS.ChannelOutbox and IsFn(OS.ChannelOutbox.FlushCloseNow)then OS.ChannelOutbox.FlushCloseNow()end
end)
OS.Every(1,function()if#D.queue>0 and not IsTM()then _bu()end end)
OS.Every(30,function()if#D.queue>0 and not IsRes()then _ac(true)end end)
local function _di(ev)
if D.state=="closed"then return end
local shards,prev=OS.ShardCount(),_ap
if prev~=nil and shards==prev and(ev~="BAG_UPDATE_DELAYED"or D.pauseReason~="shards")then return end
_ap=shards
local oldSt,oldR=D.state,D.pauseReason
D.EvaluateAutoPause()
if prev~=shards and D.state==oldSt and D.pauseReason==oldR then _ad()end
end
RegEv("BAG_UPDATE",_di)
RegEv("BAG_UPDATE_DELAYED",_di)
for _,ev in ipairs({"PLAYER_CONTROL_LOST","PLAYER_CONTROL_GAINED"})do RegEv(ev,D.EvaluateAutoPause)end
for _,ev in ipairs({"PLAYER_REGEN_DISABLED","PLAYER_DEAD","PLAYER_ALIVE","PLAYER_UNGHOST"})do RegEv(ev,_bn)end
RegEv("PLAYER_FLAGS_CHANGED",function(_,u)if u==nil or(not IsSec(u)and u=="player")then _bn()end end)
RegEv("ZONE_CHANGED_NEW_AREA",function()_ao=-1;_bn()end)
RegEv("PLAYER_ENTERING_WORLD",function()
_ao=-1;_bz()
if _bq()then _az=true else D.ScanRoster()end
if _bw()then D.RequestCrewExternalRefresh()end
_bn()
end)
local function _cg()
if _bq()then _az=true;return end
D.ScanRoster();_aa()
end
RegEv("GROUP_ROSTER_UPDATE",_cg)
RegEv("PARTY_LEADER_CHANGED",_cg)
local _cx
local function SysPat(v,fb)
local s=OS.Plain(v)
if not IsStr(s)or s==""then s=fb end
return"^"..s:gsub("%%[1-9]?%$?s","\1"):gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])","%%%1"):gsub("\1","(.+)").."$"
end
RegEv("CHAT_MSG_SYSTEM",function(_,msg)
if IsSec(msg)or not IsStr(msg)or msg==""or(#D.queue==0 and next(D.pendingInvites)==nil)then return end
if not _cx then
local function P(v,fb)local s=OS.Plain(v);return(IsStr(s)and s~="")and s or fb end
_cx={
P(_G.ERR_GROUP_FULL,"Your party is full."),
SysPat(_G.ERR_ALREADY_IN_GROUP_S,"%s is already in a group."),
SysPat(_G.ERR_DECLINE_GROUP_S,"%s declines your group invitation."),
P(_G.ERR_PLAYER_WRONG_FACTION,"Target is unfriendly."),
P(_G.ERR_WRONG_FACTION,"You cannot invite players from the opposing faction."),
}
end
local changed=false
if msg==_cx[1]then
_ag=nil
for i=1,#D.queue do
local e=D.queue[i]
if e.stage=="invited"and not _ah(D.rosterKeys,e.key)then
if e.adapterId=="sumunion"and _bb(e.rawRider or e.key)then e._suOkSent=nil end
e.stage="accepted";changed=true
end
end
for k in pairs(D.pendingInvites)do _bb(k);D.pendingInvites[k]=nil;changed=true end
elseif msg==_cx[4]or msg==_cx[5]then
local k,best=(_ag and _ah(D.pendingInvites,_ag)~=nil)and _ag or nil,-1
if not k then for pk,exp in pairs(D.pendingInvites)do if type(exp)=="number"and exp>best then k,best=pk,exp end end end
_ag=nil
if k then _bb(k);_av(k)end
return
else
local nf=OS.MatchPlayerNotFound(msg)
if nf then _bb(nf);_av(nf);return end
local who=msg:match(_cx[2])
local dec=not who and msg:match(_cx[3])or nil
local k=Key(who or dec or"")
if k~=""then
local okC=_bb(who or dec)
if _dp(k)then changed=true end
for i=#D.queue,1,-1 do
local e=D.queue[i]
if KeyEq(e.key,k)and e.stage=="invited"then
if dec then D.Decline(e.id,"declined");return end
if okC then e._suOkSent=nil end
e.stage="accepted";changed=true
end
end
end
end
if changed then _aa();_ad()end
end)
local function _bd()
_bz()
if not _bw()then return end
EnsureDB();local crew=DrvDb().crew
if not IsTbl(crew)or#crew==0 or _dt then return end
_dt=true;OS.After(1,function()_dt=false;if _bw()then D.SyncCrewStatuses(true,false,true)end end)
end
RegEv("FRIENDLIST_UPDATE",_bd)
RegEv("GUILD_ROSTER_UPDATE",_bd)
local function _ch(_,u)
if IsSec(u)or not IsStr(u)then return end
if(u:match("^party%d+$")or u:match("^raid%d+$"))and(_ax()or _at())then
if _bq()then _az=true;return end
D.ScanRoster();_aa()
end
end
RegEv("UNIT_CONNECTION",_ch)
RegEv("UNIT_NAME_UPDATE",_ch)
local function _cs(fn)
if not IsFn(fn)then return 0 end
local ok,c=pcall(fn)
return(ok and not IsSec(c))and Floor0(c,0)or 0
end
local function _cd()
if D.tradeState.reqId then return _am(D.tradeState.reqId)end
local unk,_,_dl=OS.Plain(_G.UNKNOWNOBJECT),OS.UnitFullNameKey("NPC")
local npcRaw,_cv=nil,false
if _dl and _dl~="Unknown"and _dl~=unk then npcRaw=_dl
elseif TradeFrameRecipientNameText and IsFn(TradeFrameRecipientNameText.GetText)then
local ok,txt=pcall(TradeFrameRecipientNameText.GetText,TradeFrameRecipientNameText)
local p=ok and OS.Plain(txt)or nil
if IsStr(p)and p~=""and p~="Unknown"and p~=unk then
local stripped,n=p:gsub("%s*%(%*%)$","")
npcRaw,_cv=stripped,(n>0)
end
end
if not npcRaw then return nil end
local nk,nc,m=Key(npcRaw),Clean(npcRaw):lower(),nil
if _cv then
for i=1,#D.queue do
local e=D.queue[i]
local b1,b2=e.rider:match("^([^%-]+)%-"),e.key:match("^(.-)%-[^%-]+$")
if(b1 and b1:lower()==nc)or b2==nc then m=e;break end
end
else
for i=1,#D.queue do
local e=D.queue[i]
if KeyEq(e.key,nk)then m=e;break end
end
end
if m then
D.tradeState.reqId=m.id
local mst=m.stage
if mst=="portal"or mst=="summon_accepted"or(mst=="summoning"and D.castingReqId~=m.id)then _bs(m)end
if not D.tradeState.printed then
D.tradeState.printed=true
Print("Trade opened with "..m.rider..". Verify "..FM(m.price,_do(m)).." manually before clicking Trade.")
end
return m
elseif not D.tradeState.printed and#D.queue>0 then
D.tradeState.printed=true
local d=DrvDb()
Print("Trade opened with "..Clean(npcRaw)..". Verify "..FM(d.price or 0,d.acceptQuickRides and"Free"or nil).." manually before clicking Trade.")
end
return nil
end
local function _ck()
if not D.tradeState.open then return end
if not D.tradeState.reqId then _cd()end
D.tradeState.offered=max(0,_cs(GetTargetTradeMoney)-_cs(GetPlayerTradeMoney))
if D.tradeState.reqId then _ad()end
end
RegEv("TRADE_SHOW",function()
_ct()
if#D.queue==0 then return end
if IsFn(UnitName)then
local ok,rn,rr=pcall(UnitName,"NPC")
if ok and(IsSec(rn)or IsSec(rr))then return end
end
D.tradeState.open=true
if _cd()then _ad()end
end)
for _,ev in ipairs({"TRADE_MONEY_CHANGED","PLAYER_TRADE_MONEY","TRADE_ACCEPT_UPDATE","TRADE_TARGET_ITEM_CHANGED"})do
RegEv(ev,_ck)
end
RegEv("TRADE_CLOSED",function()
if D.tradeState.open then D.tradeState.open,D.tradeState.closedAt=false,Now();_ad()end
end)
RegEv("TRADE_REQUEST_CANCEL",function()_ct();_ad()end)
RegEv("UI_INFO_MESSAGE",function(_,a1,a2)
local cm=OS.Plain(_G.ERR_TRADE_COMPLETE)
if not IsStr(cm)or cm==""then cm="Trade complete."end
local mt=(IsStr(a2)and not IsSec(a2))and a2 or((IsStr(a1)and not IsSec(a1))and a1 or nil)
if mt~=cm then return end
local ts=D.tradeState
if ts.open and not ts.reqId then _cd()end
if not ts.reqId then return end
if not ts.open and ts.closedAt and(Now()-ts.closedAt)>5 then ts.reqId=nil;return end
if ts.open and IsFn(GetTargetTradeMoney)then ts.offered=max(0,_cs(GetTargetTradeMoney)-_cs(GetPlayerTradeMoney))end
local e=_am(ts.reqId)
ts.open,ts.reqId=false,nil
if not e then return end
local offered,due,st=floor(Num(ts.offered,0)),floor(Num(e.price,0)),Str(e.stage,e.status)
if due>0 and offered<due then
Print("Warning: "..e.rider.." traded "..FM(offered,"0c").." (short of "..FM(due).."). Click Paid manually if accepted.")
elseif due>0 and(st=="joined"or st=="summoning"or st=="invited"or st=="accepted")then
e.paid=true;Print("Pre-payment received from "..e.rider.." — summon when ready.")
elseif(due>0 and offered>=due and(st=="portal"or st=="summon_accepted"or st=="arrived"or st=="paid"))or(due==0 and st=="arrived")then
e.paid,e.stage=true,"paid";SendStage(e,"paid")
Print("Payment received from "..e.rider.." — click Thank & Finish!")
end
_ad()
end)
