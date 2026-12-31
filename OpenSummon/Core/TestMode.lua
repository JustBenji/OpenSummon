local _,OS=...
local TM,type,pcall,pairs,tremove={},type,pcall,pairs,table.remove
OS.TestMode=TM
local Key,Str,San,Alt,Emit,Print=OS.Key,OS.Str,OS.Sanitize,OS.AltRealmlessKey,OS.Emit,OS.Print
local function IsFn(f)return type(f)=="function"end
local function IsTbl(t)return type(t)=="table"end
local SPECS={
 {adapterId="native",name="Testlock Alpha",dest="Orgrimmar",mapID=1454,x=0.452,y=0.638,price=15000,seats=3,queue=0,quickRide=true,driverClass="WARLOCK",driverLevel=60,note="[Test Mode] Valley of Strength"},
 {adapterId="native",name="Testlock Beta",dest="Orgrimmar",mapID=1454,x=0.458,y=0.642,price=15000,seats=2,queue=0,quickRide=true,driverClass="WARLOCK",driverLevel=60,note="[Test Mode] The Drag"},
 {adapterId="native",name="Testlock Gamma",dest="Orgrimmar",mapID=1454,x=0.446,y=0.632,price=15000,seats=4,queue=0,quickRide=true,driverClass="WARLOCK",driverLevel=60,note="[Test Mode] Orgrimmar Gates"},
 {adapterId="wuber",name="Testwub Frost",dest="Everlook",mapID=1452,x=0.610,y=0.380,price=20000,seats=3,queue=0,quickRide=false,note="[Test Mode] Wuber Everlook"},
 {adapterId="native",name="Testlock Spire",dest="Blackrock Spire",mapID=1428,x=0.290,y=0.380,price=10000,seats=2,queue=0,quickRide=false,note="[Test Mode] BRM Balcony"},
 {adapterId="native",name="Testlock Sands",dest="Gadgetzan",mapID=1446,x=0.515,y=0.280,price=15000,seats=3,queue=0,quickRide=false,note="[Test Mode] Tanaris Inn"},
 {adapterId="native",name="Testlock River",dest="Riverglades",mapID=947,x=0.565,y=0.335,price=20000,seats=3,queue=0,quickRide=false,note="[Test Mode] Riverglades Hub"},
 {adapterId="sumunion",name="Testunion Ember",dest="Gadgetzan",mapID=0,x=0,y=0,price=15000,queue=0,quickRide=false,note="[Test Mode] Summoners Union"},
}
local SKEYS={}
for i=1,#SPECS do SKEYS[SPECS[i].name:lower()]=true end
local tmrs,simId,trInv,trSum,drvOpen,pendRej={},nil,{},{},false,false
local function CancelTmrs()
 for i=1,#tmrs do local t=tmrs[i];if t and IsFn(t.Cancel)then pcall(t.Cancel)end end
 tmrs,trInv,trSum={},{},{}
end
local function Step(d,fn)
 if#tmrs>=32 then
  local k={}
  for i=1,#tmrs do local ft=tmrs[i];if ft and not ft.fired and not ft.cancelled then k[#k+1]=ft end end
  tmrs=k
 end
 local t=OS.After(d,fn);if t then tmrs[#tmrs+1]=t end;return t
end
local function Rank(s)return(OS.Rider and IsTbl(OS.Rider.STAGE_RANK))and(OS.Rider.STAGE_RANK[Str(s,""):lower()]or 0)or 0 end
local function ClrOB()
 if OS.ChannelOutbox and IsFn(OS.ChannelOutbox.Clear)then OS.ChannelOutbox.Clear()end
 local su=OS.AdapterHost and IsFn(OS.AdapterHost.Get)and OS.AdapterHost.Get("sumunion")
 if su and IsFn(su.ClearPending)then pcall(su.ClearPending,su)end
end
local function DelKey(t,k)t[k]=nil;local a=Alt(k);if a then t[a]=nil end end
local function PurgeSyn(t)
 if not IsTbl(t)then return end
 for k in pairs(SKEYS)do DelKey(t,k)end
 local tr=Key("Test Rider");if tr~=""then DelKey(t,tr)end
end
local function EmptyTS()return{open=false,reqId=nil,offered=0,closedAt=0,printed=false}end
local function Wipe()
 CancelTmrs();ClrOB();simId=nil
 local H,R,D,db=OS.AdapterHost,OS.Rider,OS.Driver,OS.db
 if H then
  if IsFn(H.ClearCombatDeferred)then H.ClearCombatDeferred()end
  if IsFn(H.RemoveDriver)then for i=1,#SPECS do H.RemoveDriver(SPECS[i].adapterId,SPECS[i].name)end end
 end
 if db then
  if IsTbl(db.rider)then PurgeSyn(db.rider.favs);PurgeSyn(db.rider.letDown);PurgeSyn(db.rider.freeCooldown)end
  PurgeSyn(db.blocklist)
 end
 if R then
  local a=R.active
  if a and(a._testMode or SKEYS[Key(a.driverKey or a.driver)])then
   if IsFn(R.ResetTestState)then R.ResetTestState()
   else R.active,R.pendingInviteFrom,R.pendingSummon,R.pendingSummonFrom=nil,nil,false,nil end
  end
  if db and db.rider and IsTbl(db.rider.activeByChar)then
   for ck,sv in pairs(db.rider.activeByChar)do
    if IsTbl(sv)and(sv._testMode or SKEYS[Key(sv.driverKey or sv.driver)])then db.rider.activeByChar[ck]=nil end
   end
  end
 end
 if db and db.rider and IsTbl(db.rider.bounty)and db.rider.bounty._testMode then db.rider.bounty=nil;Emit("DEMAND_CHANGED")end
 if D and IsTbl(D.queue)then
  local tr=Key("Test Rider")
  for i=#D.queue,1,-1 do
   local e=D.queue[i]
   if e and(e._testMode or e.key==tr)then
    if D.pendingSummonReqId==e.id then D.pendingSummonReqId,D.pendingSummonAt=nil,0 end
    if D.castingReqId==e.id then D.castingReqId=nil end
    if IsTbl(D.tradeState)and D.tradeState.reqId==e.id then D.tradeState=EmptyTS()end
    D.pendingInvites[e.key]=nil;tremove(D.queue,i)
   end
  end
 end
 if drvOpen and D then
  drvOpen=false
  D.state,D.pauseReason,D.manualPause,D.manualPauseReason,D.autoPausedReason="closed",nil,false,nil,nil
  D.tradeState,D.pendingSummonReqId,D.pendingSummonAt,D.castingReqId=EmptyTS(),nil,0,nil
 end
 Emit("DRIVERS_CHANGED");Emit("RIDER_CHANGED");Emit("DRIVER_CHANGED");Emit("NETWORKS_CHANGED")
end
local function Seed()
 if not OS.IsTestMode()or not OS.AdapterHost or not IsFn(OS.AdapterHost.ReportDriver)then return 0 end
 local fac,n=OS.PlayerFaction(),0
 for i=1,#SPECS do
  local s=SPECS[i]
  if OS.AdapterHost.ReportDriver(s.adapterId,{
   name=s.name,rawName=s.name,dest=s.dest,mapID=s.mapID,x=s.x,y=s.y,price=s.price,state="open",seats=s.seats,
   queue=s.queue,faction=fac,note=s.note,quickRide=s.quickRide,driverClass=s.driverClass,driverLevel=s.driverLevel,readOnly=false,ts=OS.Now(),
  })then n=n+1 end
 end
 return n
end
local function RejoinLive()
 if OS.IsTestMode()or OS.InCombat()or OS.IsRestricted()then return false end
 pendRej=false
 local H=OS.AdapterHost;if not(H and IsFn(H.List))then return false end
 local list,rej=H.List(),false
 for i=1,#list do
  local a=list[i]
  if a and not a.readOnly and H.IsEnabled(a.id)and IsFn(a.SetEnabled)and IsFn(a.ReachFacts)then
   local rf=a.ReachFacts()
   if IsTbl(rf)and rf.joined==false and not rf.needsManualJoin then pcall(a.SetEnabled,a,true);rej=true end
  end
 end
 if rej then Emit("NETWORKS_CHANGED")end;return rej
end
function TM.HasPendingRejoin()return pendRej end
function TM.FlushPendingRejoin()return pendRej and RejoinLive()or false end
function TM.SetEnabled(on)
 OS.EnsureDB();if not IsTbl(OS.db.ui)then OS.db.ui={}end
 local en=on and true or false
 if en then
  pendRej,OS.db.ui.testMode=false,true;CancelTmrs();ClrOB()
  Print("[Test Mode] Sandbox enabled ("..Seed().." synthetic drivers seeded; zero live traffic).")
  Emit("NETWORKS_CHANGED");Emit("DRIVERS_CHANGED");Emit("RIDER_CHANGED");Emit("DRIVER_CHANGED")
 else
  Wipe();OS.db.ui.testMode=false
  if OS.InCombat()or OS.IsRestricted()then pendRej=true else RejoinLive()end
  Print("[Test Mode] Sandbox disabled (synthetic drivers and state cleared).")
 end
 Emit("TESTMODE_CHANGED");return en
end
function TM.OnRiderBook(drv,dest,price)
 if not OS.IsTestMode()or not OS.Rider or not OS.Rider.active then return false end
 local a,t=OS.Rider.active,IsTbl(drv)
 local raw=t and OS.FullName(drv.rawName or drv.name)or OS.FullName(drv)
 if raw==""then raw="Testlock Alpha"end
 local cln,aid=OS.CleanName(raw),(t and drv.adapterId)or a.adapterId or"native"
 local rD=San(dest or(t and drv.dest)or a.dest or"Orgrimmar",40)
 local rP=math.max(0,math.floor(OS.Num(price~=nil and price or(t and drv.price or 15000),15000)))
 a._testMode=true
 local rid=a.id;if simId==rid then return true end
 CancelTmrs();simId=rid
 local function Cur()return OS.IsTestMode()and OS.Rider and OS.Rider.active and OS.Rider.active.id==rid end
 Step(0.5,function()if Cur()then OS.AdapterHost.OnRideEvent(aid,{kind="A",id=rid,from=raw,price=rP,eta=30})end end)
 Step(1.5,function()
  if not Cur()then return end
  OS.AdapterHost.OnRideEvent(aid,{kind="S",id=rid,from=raw,stage="invited",payee=cln})
  if Cur()and Rank(OS.Rider.active.stage)<Rank("ingroup")then
   OS.Rider.pendingInviteFrom=cln;Print("[Test Mode] Party invite received from "..cln.." (simulated).");Emit("RIDER_CHANGED")
  end
 end)
 Step(4.0,function()if Cur()and Rank(OS.Rider.active.stage)<Rank("ingroup")then OS.Rider.pendingInviteFrom=nil;OS.AdapterHost.OnRideEvent(aid,{kind="S",id=rid,from=raw,stage="ingroup"})end end)
 Step(5.5,function()if Cur()and Rank(OS.Rider.active.stage)<Rank("summoning")then OS.AdapterHost.OnRideEvent(aid,{kind="S",id=rid,from=raw,stage="summoning"})end end)
 Step(7.0,function()
  if Cur()and Rank(OS.Rider.active.stage)<Rank("portal")then
   OS.AdapterHost.OnRideEvent(aid,{kind="S",id=rid,from=raw,stage="portal"})
   if Cur()then OS.Rider.pendingSummon,OS.Rider.pendingSummonFrom=true,cln;Print("[Test Mode] Summon portal ready from "..cln.." (simulated).");Emit("RIDER_CHANGED")end
  end
 end)
 Step(10.0,function()
  if not Cur()then return end
  local act=OS.Rider.active
  if Rank(act.stage)<Rank("arrived")then
   OS.Rider.pendingSummon,OS.Rider.pendingSummonFrom,act.stage,act.arrivalSent=false,nil,"arrived",true
   Print("[Test Mode] Arrived at "..rD.." (simulated).");Emit("RIDER_CHANGED")
  end
 end)
 return true
end
function TM.OnDriverOpen()
 local D=OS.Driver
 if not OS.IsTestMode()or not D or not IsTbl(D.queue)then return false end
 drvOpen=true
 local rk=Key("Test Rider")
 for i=1,#D.queue do if D.queue[i].key==rk then return false end end
 local sh=D.GetShift and D.GetShift()or{}
 local dest=San(sh.dest or(OS.db and OS.db.driver and OS.db.driver.dest)or"Orgrimmar",40)
 D.queue[#D.queue+1]={id=OS.NewId(),rider="Test Rider",rawRider="Test Rider",key=rk,adapterId="native",dest=dest,price=15000,isQuickRide=true,status="pending",stage="queued",ts=OS.Now(),_testMode=true}
 D.lastRiderAskAt=OS.Now()
 Print("[Test Mode] Added synthetic rider: Test Rider (Quick Ride · 1g 50s).")
 Emit("DRIVER_CHANGED");return true
end
function TM.SimulateAccept()
 Print("[Test Mode] Accepted group invite (simulated).")
 if OS.Rider and OS.Rider.active then
  OS.Rider.pendingInviteFrom=nil
  if Rank(OS.Rider.active.stage)<Rank("ingroup")then OS.Rider.active.stage="ingroup"end
  Emit("RIDER_CHANGED")
 end
 return true
end
function TM.SimulateSummon()
 Print("[Test Mode] Accepted summon portal (simulated).")
 if OS.Rider then
  OS.Rider.pendingSummon,OS.Rider.pendingSummonFrom=false,nil
  if OS.Rider.active then
   local a=OS.Rider.active
   if Rank(a.stage)<Rank("summon_accepted")then a.stage="summon_accepted"end
   local rid=a.id;Emit("RIDER_CHANGED")
   Step(1.0,function()
    if OS.IsTestMode()and OS.Rider and OS.Rider.active and OS.Rider.active.id==rid then
     local act=OS.Rider.active
     if Rank(act.stage)<Rank("arrived")then act.stage,act.arrivalSent="arrived",true;Print("[Test Mode] Arrived at "..Str(act.dest,"destination").." (simulated).");Emit("RIDER_CHANGED")end
    end
   end)
  else Emit("RIDER_CHANGED")end
 end
 return true
end
function TM.SimulateTrade(tgt)
 Print("[Test Mode] Simulated trade completed.")
 if OS.Rider and OS.Rider.active then
  local a=OS.Rider.active
  if(tgt==nil or Key(tgt)==a.driverKey)and Rank(a.stage)<Rank("paid")then a.stage="paid";Emit("RIDER_CHANGED")end
 end
 if OS.Driver and IsTbl(OS.Driver.queue)and tgt~=nil then
  for i=1,#OS.Driver.queue do local e=OS.Driver.queue[i];if e.id==tgt or e.key==Key(tgt)then e.stage="paid";Emit("DRIVER_CHANGED");break end end
 end
 return true
end
function TM.SimulateLeave()
 Print("[Test Mode] Left group (simulated).")
 if OS.Rider then OS.Rider.pendingInviteFrom,OS.Rider.pendingSummon,OS.Rider.pendingSummonFrom=nil,false,nil;Emit("RIDER_CHANGED")end
 return true
end
OS.On("DRIVER_CHANGED",function()
 local D=OS.Driver
 if not OS.IsTestMode()or not D or not IsTbl(D.queue)then return end
 for i=1,#D.queue do
  local e=D.queue[i]
  if e and e._testMode then
   local eid=e.id
   if e.stage=="invited"and not trInv[eid]then
    trInv[eid]=true
    Step(1.2,function()
     trInv[eid]=nil;if not OS.IsTestMode()or not OS.Driver then return end
     for j=1,#OS.Driver.queue do local q=OS.Driver.queue[j];if q.id==eid and q.stage=="invited"then q.stage="joined";Print("[Test Mode] "..q.rider.." joined group (simulated).");Emit("DRIVER_CHANGED");break end end
    end)
   end
   if D.pendingSummonReqId==eid and not trSum[eid]then
    trSum[eid]=true
    Step(0.3,function()if not OS.IsTestMode()or not OS.Driver then return end;for j=1,#OS.Driver.queue do local q=OS.Driver.queue[j];if q.id==eid and(q.stage=="joined"or q.stage=="invited")then q.stage="summoning";Emit("DRIVER_CHANGED");break end end end)
    Step(0.7,function()if not OS.IsTestMode()or not OS.Driver then return end;for j=1,#OS.Driver.queue do local q=OS.Driver.queue[j];if q.id==eid and q.stage=="summoning"then q.stage="portal";Emit("DRIVER_CHANGED");break end end end)
    Step(1.2,function()
     trSum[eid]=nil;if not OS.IsTestMode()or not OS.Driver then return end
     for j=1,#OS.Driver.queue do
      local q=OS.Driver.queue[j]
      if q.id==eid and(q.stage=="joined"or q.stage=="invited"or q.stage=="summoning"or q.stage=="portal")then
       q.stage="arrived";if OS.Driver.pendingSummonReqId==eid then OS.Driver.pendingSummonReqId=nil end
       Print("[Test Mode] "..q.rider.." arrived via simulated summon.");Emit("DRIVER_CHANGED");break
      end
     end
    end)
   end
  end
 end
end)
OS.On("DB_READY",function()if OS.IsTestMode()then Seed()end end)
OS.RegisterEvent("PLAYER_LOGIN",function()OS.EnsureDB();if OS.IsTestMode()then Seed()end end)
OS.Every(60,function()if OS.IsTestMode()then Seed()end end)
