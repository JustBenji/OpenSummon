local _,OS=...
local Host={}
OS.AdapterHost=Host
local floor,max,min,ceil,type,pcall,pairs,tostring,concat=math.floor,math.max,math.min,math.ceil,type,pcall,pairs,tostring,table.concat
local Str,Num,OptNum,Key,San,IsSec=OS.Str,OS.Num,OS.OptNum,OS.Key,OS.Sanitize,OS.IsSecret
local function IsFn(f)return type(f)=="function"end
local function IsBlk(k)return OS.Block and OS.Block.IsBlocked(k,"driver")or false end
local function SafeBool(fn,arg)
 if not IsFn(fn)then return false end
 local ok,v
 if arg~=nil then ok,v=pcall(fn,arg)else ok,v=pcall(fn)end
 return(ok and not IsSec(v)and v)and true or false
end
local function SentNow(ok,res,d)return ok and res and(d==nil or d=="test_mode"or(type(d)=="number"and d>0))end
local adapters,order,rawSightings,rCnt={},{},{},{}
local STRUCTURED_TTL,WUBER_TTL,SUMUNION_TTL,CHAT_TTL,PING_GAP,BEACON_BASE,BEACON_JITTER,PRUNE_THROTTLE=180,660,720,120,20,60,10,2
local ADAPTER_RANK={native=4,wuber=3,wyft=2,sumunion=1}
local function AdapterRank(id)return ADAPTER_RANK[id]or 0 end
local function TtlFor(id,a)
 a=a or adapters[id]
 if a and a.readOnly then return CHAT_TTL end
 return(id=="wuber"or id=="wyft")and WUBER_TTL or(id=="sumunion"and SUMUNION_TTL or STRUCTURED_TTL)
end
local function ChanReady(idx)
 if not IsFn(GetChannelName)then return true end
 local ok,id=pcall(GetChannelName,idx)
 return ok and not IsSec(id)and type(id)=="number"and id>0
end
local MAX_SIGHTINGS,BOUNTY_MAX,WUBER_MIN_PRICE=250,500000,10000
local nextBeaconAt,lastPing,dirtyBroadcast,dirtyCloseShift,dirtyAdapterClose,closingAdapterId=0,-PING_GAP,false,nil,{},nil
local lastPruneAt,pruning,deferredEmitPending,driversVersion,inSelfEmit=-PRUNE_THROTTLE,false,false,0,false
local driverCache,filteredCache,mergedCache=nil,nil,nil
function Host.GetDriversVersion()return driversVersion end
local function BumpDriversVersion()driversVersion=driversVersion+1;driverCache,filteredCache,mergedCache=nil,nil,nil end
local function EmitDriversChanged()local p=inSelfEmit;inSelfEmit=true;OS.Emit("DRIVERS_CHANGED");inSelfEmit=p end
local function DropFromBucket(id,k)
 local b=rawSightings[id]
 if not b or k==""then return false end
 local alt,rem=OS.AltRealmlessKey(k),false
 if b[k]~=nil then b[k]=nil;rCnt[id]=max(0,(rCnt[id]or 1)-1);rem=true end
 if alt and b[alt]~=nil then b[alt]=nil;rCnt[id]=max(0,(rCnt[id]or 1)-1);rem=true end
 if rem then BumpDriversVersion();EmitDriversChanged()end
 return rem
end
local function ScheduleDriversEmit()
 if deferredEmitPending then return end
 deferredEmitPending=true
 OS.After(0,function()deferredEmitPending=false;EmitDriversChanged()end)
end
local function ScheduleNextBeacon(now)nextBeaconAt=(now or OS.Now())+BEACON_BASE+math.random(-BEACON_JITTER,BEACON_JITTER)end
local function NormalizeSeats(v)local n=OptNum(v);return n~=nil and min(39,max(0,floor(n)))or nil end
local function NextLetDownExpiry(letDown,nowEpoch)
 if type(letDown)~="table"then return nil end
 local soonest=nil
 for _,v in pairs(letDown)do
  local ts=OptNum(v)
  if ts and ts>0 then local exp=ts+86401;if exp>nowEpoch and(not soonest or exp<soonest)then soonest=exp end end
 end
 return soonest
end
function Host.Register(adapter)
 if type(adapter)~="table"or type(adapter.id)~="string"or adapter.id==""then return false end
 local id=adapter.id:lower()
 if not adapters[id]then order[#order+1]=id end
 adapters[id],rawSightings[id],rCnt[id]=adapter,rawSightings[id]or{},rCnt[id]or 0
 if OS.db and OS.db.adapters and OS.db.adapters[id]==nil then OS.db.adapters[id]=adapter.enabledDefault and true or false end
 if IsFn(adapter.Init)then pcall(adapter.Init,adapter,Host)end
 BumpDriversVersion()
 return true
end
function Host.Get(id)return type(id)=="string"and(adapters[id]or adapters[id:lower()])or nil end
function Host.List()local out={};for i=1,#order do out[i]=adapters[order[i]]end;return out end
function Host.IsEnabled(id)
 local a=type(id)=="string"and(adapters[id]or adapters[id:lower()])or nil
 if not a then return false end
 if closingAdapterId==a.id then return true end
 local dbA=OS.db and OS.db.adapters
 if dbA and dbA[a.id]~=nil then return dbA[a.id]and true or false end
 return a.enabledDefault and true or false
end
function Host.SetEnabled(id,on)
 local a=Host.Get(id);if not a then return false end
 local en,wasOn=on and true or false,Host.IsEnabled(a.id)
 if en then dirtyAdapterClose[a.id]=nil end
 if not en and not wasOn then if OS.db and OS.db.adapters then OS.db.adapters[a.id]=false end;return true end
 if not en then
  if OS.ChannelOutbox and IsFn(OS.ChannelOutbox.PurgeAdapter)then OS.ChannelOutbox.PurgeAdapter(a.id)end
  if wasOn and not a.readOnly and OS.Driver and IsFn(OS.Driver.EvictAdapterQueue)then pcall(OS.Driver.EvictAdapterQueue,a.id)end
  if wasOn and not a.readOnly and not OS.IsTestMode()and not(a.id=="sumunion"and IsFn(a.SetEnabled))
   and OS.Driver and IsFn(OS.Driver.IsBroadcasting)and OS.Driver.IsBroadcasting()and IsFn(a.CloseShift)then
   local sh=OS.Driver.GetShift()
   if OS.IsRestricted()then dirtyAdapterClose[a.id]=sh else pcall(a.CloseShift,a,sh)end
  end
 end
 if OS.db and OS.db.adapters then OS.db.adapters[a.id]=en end
 if not en then rawSightings[a.id],rCnt[a.id]={},0 end
 if IsFn(a.SetEnabled)then pcall(a.SetEnabled,a,en)end
 BumpDriversVersion();OS.Emit("NETWORKS_CHANGED");EmitDriversChanged();return true
end
function Host.ReportDriver(adapterId,s)
 local a=Host.Get(adapterId);if not a or not Host.IsEnabled(a.id)or type(s)~="table"then return false end
 local rawName=OS.FullName(s.rawName or s.name)
 local hasDash=rawName:find("-",1,true)~=nil
 local name,key,selfKey=hasDash and OS.CleanName(rawName)or rawName,Key(rawName),Key(OS.PlayerName())
 if key==""or(selfKey~=""and key==selfKey)or(hasDash and IsFn(OS.IsSelf)and OS.IsSelf(rawName))then return false end
 if IsFn(OS.IsOtherRuleset)and OS.IsOtherRuleset(rawName)then return false end
 local fR=s.faction
 local faction=(type(fR)=="string"and not IsSec(fR)and(fR=="H"or fR=="A"))and fR or Str(fR,""):upper():sub(1,1)
 if(faction~="H"and faction~="A")or faction~=OS.PlayerFaction()then return false end
 local destDisplay,destKey=OS.Places.Normalize(s.dest or"");if destDisplay==""then return false end
 local dwR=s.destWire~=nil and s.destWire or s.dest
 local destWire=(not IsSec(dwR)and dwR==destDisplay and#destDisplay<=32)and destDisplay or San(dwR or"",32)
 local sR=s.state
 local state=(type(sR)=="string"and not IsSec(sR)and(sR=="open"or sR=="busy"or sR=="paused"or sR=="offline"))and sR or Str(sR,"open"):lower()
 if state~="open"and state~="busy"and state~="paused"and state~="offline"then state="open"end
 local bucket=rawSightings[a.id];if not bucket then bucket={};rawSightings[a.id],rCnt[a.id]=bucket,0 end
 if state=="offline"then DropFromBucket(a.id,key);return true end
 local now=OS.Now();local ts=min(Num(s.ts,now),now)
 local mID,x,y=floor(Num(s.mapID,0)),Num(s.x,0),Num(s.y,0)
 if not(mID>0 and mID<=100000 and x>=0 and x<=1 and y>=0 and y<=1 and not(x==0 and y==0))then mID,x,y=0,0,0 end
 local price,seats,queue,note=min(999999999,max(0,floor(Num(s.price,0)))),NormalizeSeats(s.seats),min(99,max(0,floor(Num(s.queue,0)))),San(s.note,64)
 if a.id=="sumunion"and s.driverLevel~=nil and floor(Num(s.driverLevel,0))<20 then return false end
 local isWL=(a.id=="native"and Str(s.driverClass,"")=="WARLOCK")
 local dLvl=isWL and min(80,max(0,floor(Num(s.driverLevel,0))))or 0
 local qr,ro,alt,prev=(isWL and s.quickRide==true and dLvl>=20)and true or false,(s.readOnly or a.readOnly)and true or false,OS.AltRealmlessKey(key),bucket[key]
 if prev and prev.name==name and prev.rawName==rawName and prev.dest==destDisplay and prev.destKey==destKey
  and prev.destWire==destWire and prev.mapID==mID and prev.x==x and prev.y==y and prev.price==price
  and prev.state==state and prev.seats==seats and prev.queue==queue and prev.faction==faction
  and prev.note==note and prev.quickRide==qr and prev.driverLevel==dLvl and prev.readOnly==ro then
  local prevTs,skip=Num(prev.ts,0),true
  if ts<prevTs then skip=false else
   for oid,ob in pairs(rawSightings)do
    local o=(oid~=a.id and Host.IsEnabled(oid))and(ob[key]or(alt and ob[alt]))or nil
    if o then
     if ro then if not o.readOnly then if o.note==""and note~=""then skip=false;break end elseif prevTs<=Num(o.ts,0)then skip=false;break end
     elseif not o.readOnly then
      local ots=Num(o.ts,0)
      if ts>prevTs and prevTs<=ots and(ts>ots or(ts==ots and AdapterRank(a.id)>AdapterRank(oid)))then skip=false;break end
     end
    end
   end
  end
  prev.ts=ts;if skip then return true end
  BumpDriversVersion();if not IsBlk(key)then EmitDriversChanged()end;return true
 end
 if prev==nil then
  if alt and bucket[alt]~=nil then bucket[alt]=nil;rCnt[a.id]=max(0,(rCnt[a.id]or 1)-1)end
  local cnt=rCnt[a.id]or 0
  if cnt>=MAX_SIGHTINGS then
   local ok,ot;for ek,ev in pairs(bucket)do local ets=ev.ts or 0;if not ot or ets<ot then ot,ok=ets,ek end end
   if ok then bucket[ok]=nil;cnt=cnt-1 end
  end
  rCnt[a.id]=cnt+1
 end
 bucket[key]={
  adapterId=a.id,key=key,name=name,rawName=rawName,dest=destDisplay,destKey=destKey,destWire=destWire,
  mapID=mID,x=x,y=y,price=price,state=state,seats=seats,queue=queue,faction=faction,
  note=note,quickRide=qr,driverLevel=dLvl,readOnly=ro,ts=ts,
 }
 BumpDriversVersion();if not IsBlk(key)then EmitDriversChanged()end;return true
end
function Host.RemoveDriver(adapterId,name)
 local a=Host.Get(adapterId)
 if a then DropFromBucket(a.id,Key(name))end
end
function Host.Prune(silent)
 if pruning then return end
 pruning=true
 local now,removed=OS.Now(),false
 lastPruneAt=now
 for id,bucket in pairs(rawSightings)do
  local ttl=TtlFor(id,adapters[id])
  for k,s in pairs(bucket)do if now-Num(s.ts,0)>ttl then bucket[k]=nil;rCnt[id]=max(0,(rCnt[id]or 1)-1);removed=true end end
 end
 if removed then BumpDriversVersion()end
 pruning=false
 if removed then if silent then ScheduleDriversEmit()else EmitDriversChanged()end end
end
local function PruneIfDue(now)if not pruning and((now-lastPruneAt)>=PRUNE_THROTTLE or now<lastPruneAt)then Host.Prune(true)end end
function Host.ClearAdapterSightings(id)
 id=type(id)=="string"and id:lower()or nil
 local b=id and rawSightings[id]or nil;if not b then return false end
 local had=next(b)~=nil;rawSightings[id],rCnt[id]={},0
 if had then BumpDriversVersion();EmitDriversChanged()end;return had
end
function Host.ClearSightings()for id in pairs(rawSightings)do rawSightings[id],rCnt[id]={},0 end;BumpDriversVersion();EmitDriversChanged()end
function Host.GetSightingCount(id)
 local b=type(id)=="string"and(rawSightings[id]or rawSightings[id:lower()])or nil;if not b then return 0 end
 local mf,n=OS.PlayerFaction(),0
 for k,s in pairs(b)do if s and s.faction==mf and not IsBlk(k)then n=n+1 end end;return n
end
function Host.HasStructuredDriver(key)
 local k=Key(key);if k==""or IsBlk(k)then return false end
 local alt,now,mf=OS.AltRealmlessKey(k),OS.Now(),OS.PlayerFaction()
 for id,b in pairs(rawSightings)do
  local a=adapters[id]
  if a and not a.readOnly and Host.IsEnabled(id)then
   local s=b[k]or(alt and b[alt])
   if s and s.faction==mf and(now-Num(s.ts,0))<=TtlFor(id,a)then return true end
  end
 end
 return false
end
function Host.HasOpenDriverFor(placeOrKey)
 local _,tk=OS.Places.Normalize(placeOrKey);if tk==""then return false end
 local now,sk,mf=OS.Now(),Key(OS.PlayerName()),OS.PlayerFaction()
 for id,bucket in pairs(rawSightings)do
  local a=adapters[id]
  if a and not a.readOnly and Host.IsEnabled(id)then
   local ttl=TtlFor(id,a)
   for k,s in pairs(bucket)do
    local sts=Num(s.ts,0)
    if now-sts<=ttl and not s.readOnly and s.state=="open"and(s.seats==nil or Num(s.seats,1)>0)
     and k~=sk and not(IsFn(OS.IsSelf)and OS.IsSelf(s.rawName or k))and s.faction==mf and not IsBlk(k)then
     local dk=s.destKey;if not dk or dk==""then _,dk=OS.Places.Normalize(s.dest)end
     if dk==tk or OS.Places.GoesTo(s.dest,placeOrKey)then
      local sh,alt=false,OS.AltRealmlessKey(k)
      for oid,ob in pairs(rawSightings)do
       local oa=oid~=id and adapters[oid]or nil
       local o=(oa and not oa.readOnly and Host.IsEnabled(oid))and(ob[k]or(alt and ob[alt]))or nil
       if o and o.faction==mf then
        local ots=Num(o.ts,0)
        if now-ots<=TtlFor(oid,oa)then
         local sf=false
         if s.seats==nil and o.seats~=nil and Num(o.seats,1)<=0 then local odk=o.destKey;if not odk or odk==""then _,odk=OS.Places.Normalize(o.dest)end;sf=(odk==dk)end
         if ots>sts or(ots==sts and AdapterRank(oid)>AdapterRank(id))or sf then sh=true;break end
        end
       end
      end
      if not sh then return true end
     end
    end
   end
  end
 end
 return false
end
local function GetMerged(fac)
 if mergedCache and mergedCache.version==driversVersion and mergedCache.faction==fac then return mergedCache.list end
 local act={};for id,b in pairs(rawSightings)do if Host.IsEnabled(id)then act[id]=b end end
 local m=OS.FairSort.Merge(act,fac);mergedCache={version=driversVersion,faction=fac,list=m};return m
end
local function ShouldRep(e,c)
 local er,cr=e.readOnly and true or false,c.readOnly and true or false;if er~=cr then return er end
 local et,ct=Num(e.ts,0),Num(c.ts,0);if ct~=et then return ct>et end
 local ep,cp=AdapterRank(e.adapterId),AdapterRank(c.adapterId);if cp~=ep then return cp>ep end
 return Str(c.adapterId,"")<Str(e.adapterId,"")
end
function Host.CountOpenDrivers()
 PruneIfDue(OS.Now())
 local fac=OS.PlayerFaction()
 if mergedCache and mergedCache.version==driversVersion and mergedCache.faction==fac then
  local m,n=mergedCache.list,0;for i=1,#m do local d=m[i];if d.state=="open"and not IsBlk(d.key)then n=n+1 end end;return n
 end
 local nf,best=(type(fac)=="string"and fac~=""),{}
 for i=1,#order do
  local id=order[i]
  if Host.IsEnabled(id)and rawSightings[id]then
   for k,s in pairs(rawSightings[id])do
    if s and(not nf or s.faction==fac)and s.state~="offline"then
     local sk,ex=k,best[k]
     if not ex then local alt=OS.AltRealmlessKey(k);if alt and best[alt]then sk,ex=alt,best[alt]end end
     if not ex then best[k]=s elseif ShouldRep(ex,s)then if sk~=k then best[sk]=nil end;best[k]=s end
    end
   end
  end
 end
 local n=0;for k,d in pairs(best)do if d.state=="open"and not IsBlk(k)then n=n+1 end end;return n
end
function Host.GetDrivers(destFilter,includeHidden)
 PruneIfDue(OS.Now())
 local wanted,incHidden=Str(destFilter,""),includeHidden and true or false
 local faction,hour,nowE=OS.PlayerFaction(),OS.CurrentHour(),OS.Epoch()
 local isBase=(wanted==""and not incHidden)
 local hit=isBase and driverCache or filteredCache
 if hit and hit.version==driversVersion and hit.faction==faction and hit.hour==hour
  and(isBase or(hit.wanted==wanted and hit.incHidden==incHidden))
  and(hit.nextLetDownExp==nil or nowE<hit.nextLetDownExp)then return hit.list end
 local merged,_,wKey=GetMerged(faction),"",""
 if wanted~=""then _,wKey=OS.Places.Normalize(wanted)end
 local filtered={}
 for i=1,#merged do
  local d=merged[i]
  if(incHidden or not IsBlk(d.key))and(wanted==""or(wKey~=""and d.destKey==wKey)or OS.Places.GoesTo(d.dest,wanted))then
   filtered[#filtered+1]=d
  end
 end
 local ctx={
  favs=(OS.db and OS.db.rider and OS.db.rider.favs)or{},
  letDown=(OS.db and OS.db.rider and OS.db.rider.letDown)or{},
  hour=hour,epoch=nowE,dest=wanted,
 }
 local sorted=OS.FairSort.Sort(filtered,ctx)
 local entry={version=driversVersion,faction=faction,hour=hour,nextLetDownExp=NextLetDownExpiry(ctx.letDown,nowE),list=sorted}
 if isBase then driverCache=entry else entry.wanted,entry.incHidden=wanted,incHidden;filteredCache=entry end
 return sorted
end
function Host.BroadcastShift(shift)
 if OS.IsTestMode()then return 0 end
 ScheduleNextBeacon(OS.Now())
 if OS.ChannelOutbox and IsFn(OS.ChannelOutbox.DropShiftBeacons)then OS.ChannelOutbox.DropShiftBeacons()end
 if OS.IsRestricted()then dirtyBroadcast,dirtyCloseShift=true,nil;return 0 end
 dirtyBroadcast,dirtyCloseShift=false,nil
 local sent=0
 for i=1,#order do
  local a=adapters[order[i]]
  if a and Host.IsEnabled(a.id)and not a.readOnly and IsFn(a.BroadcastShift)and SentNow(pcall(a.BroadcastShift,a,shift))then sent=sent+1 end
 end
 return sent
end
function Host.CloseShift(shift)
 if OS.IsTestMode()then return end
 if OS.ChannelOutbox and IsFn(OS.ChannelOutbox.DropShiftBeacons)then OS.ChannelOutbox.DropShiftBeacons()end
 dirtyBroadcast=false
 if OS.IsRestricted()then dirtyCloseShift=shift or{};return end
 dirtyCloseShift=nil
 for i=1,#order do
  local a=adapters[order[i]]
  if a and Host.IsEnabled(a.id)and not a.readOnly and IsFn(a.CloseShift)then pcall(a.CloseShift,a,shift)end
 end
end
function Host.ClearCombatDeferred()dirtyBroadcast,dirtyCloseShift,dirtyAdapterClose=false,nil,{}end
function Host.HasCombatDeferred()
 return dirtyCloseShift~=nil or dirtyBroadcast==true or next(dirtyAdapterClose)~=nil
  or(OS.Driver and IsFn(OS.Driver.HasPendingDeclines)and OS.Driver.HasPendingDeclines()or false)
end
function Host.BroadcastBounty(place,copper,minsLeft)
 local cp=San(place,32)
 if cp==""then return 0,"invalid_place"end
 local c,mins,sent=min(BOUNTY_MAX,max(0,floor(Num(copper,0)))),max(1,min(60,floor(Num(minsLeft,30)))),0
 for i=1,#order do
  local a=adapters[order[i]]
  if a and Host.IsEnabled(a.id)and not a.readOnly and IsFn(a.BroadcastBounty)and SentNow(pcall(a.BroadcastBounty,a,cp,c,mins))then sent=sent+1 end
 end
 return sent
end
local function MkFix(l,k,t)return{label=l,kind=k,target=t}end
local function AgeTxt(sec)sec=max(1,floor(Num(sec,0)));return sec<60 and(sec.."s")or(sec<3600 and(floor(sec/60).."m")or(floor(sec/3600).."h"))end
function Host.ConnectionHealth()
 local now,tm=OS.Now(),OS.IsTestMode()
 PruneIfDue(now)
 local na,wb,wy,su=Host.Get("native"),Host.Get("wuber"),Host.Get("wyft"),Host.Get("sumunion")
 local naOn,wbOn,wyOn,suOn=Host.IsEnabled("native"),Host.IsEnabled("wuber"),Host.IsEnabled("wyft"),Host.IsEnabled("sumunion")
 local fac=OS.PlayerFaction()
 local defN,defW,defY,defS=fac=="A"and"OpenSummonA"or"OpenSummonH",fac=="A"and"WuberRideA"or"WuberRideH",fac=="A"and"WyftRideA"or"WyftRideH","SummonersUnion"
 local function RF(a,on,dC)return(a and IsFn(a.ReachFacts))and a.ReachFacts()or{enabled=on,channel=dC,joined=false,locked=false,needsManualJoin=false,lastOwnEchoAt=0,lastOtherHeardAt=0}end
 local nf,wf,yf,sf=RF(na,naOn,defN),RF(wb,wbOn,defW),RF(wy,wyOn,defY),RF(su,suOn,defS)
 local nC,wC,yC,sC=Str(nf.channel,"")~=""and nf.channel or defN,Str(wf.channel,"")~=""and wf.channel or defW,Str(yf.channel,"")~=""and yf.channel or defY,Str(sf.channel,"")~=""and sf.channel or defS
 local anyOn=naOn or wbOn or wyOn or suOn
 local seen,merged=0,GetMerged(fac)
 for i=1,#merged do local d=merged[i];if not d.readOnly and not IsBlk(d.key)then seen=seen+1 end end
 local drv=OS.Driver and IsFn(OS.Driver.IsBroadcasting)and OS.Driver.IsBroadcasting()or false
 local hasProof=false
 local rows={}
 local function Row(l,v,lv,fx,aid)rows[#rows+1]={label=l,value=v,level=lv,fix=fx,adapterId=aid}end
 if not anyOn then Row("Networks","All OFF","error",MkFix("Enable","enable_nets","all"))
 else
  local nets={}
  if naOn then nets[#nets+1]="OPENSUM"end
  if wbOn then nets[#nets+1]="Wuber"end
  if wyOn then nets[#nets+1]="Wyft"end
  if suOn then nets[#nets+1]="Union"end
  Row("Networks",#nets==1 and(nets[1].." only")or concat(nets," + "),"ok")
 end
 local cs=IsFn(OS.GetChannelSlotStats)and OS.GetChannelSlotStats()or nil
 local capHit=(naOn and nf.channelCapHit)or(wbOn and wf.channelCapHit)or(wyOn and yf.channelCapHit)or(suOn and sf.channelCapHit)
  or(cs and cs.count and cs.cap and cs.count>=cs.cap and((naOn and not nf.joined)or(wbOn and not wf.joined)or(wyOn and not yf.joined)or(suOn and not sf.joined)))
 if not tm and capHit then
  Row("Channels full",(cs and cs.count and cs.cap)and(cs.count.."/"..cs.cap.." (leave a channel)")or"Limit reached (leave a channel)","error")
 end
 local nL,sL,pL="OpenSummon ch","Union channel","Peers & drivers"
 if not naOn then Row(nL,"Disabled",anyOn and"ok"or"error",MkFix("Enable","enable_nets","native"),"native")
 elseif tm then Row(nL,nC.." (test)","ok",nil,"native")
 elseif nf.joined then Row(nL,nC,"ok",nil,"native")
 elseif nf.loginDeferred then Row(nL,"Joining "..nC.."...","loading",MkFix("Join","join",nC),"native")
 else Row(nL,nf.refusedReason and("Refused ("..Str(nf.refusedReason,"")..")")or("Not on "..nC),"error",MkFix("Join","join",nC),"native")end
 local function CompatRow(lbl,id,on,ch,rf,cTxt)
  if not on then Row(lbl,"Disabled",anyOn and"ok"or"error",MkFix("Enable","enable_nets",id),id)
  elseif tm then Row(lbl,ch.." (test)","ok",nil,id)
  elseif rf.joined and rf.locked then Row(lbl,ch.." (live)","ok",nil,id)
  elseif rf.addonConflict or rf.wuberConflict or rf.wyftConflict then Row(lbl,cTxt,"error",nil,id)
  elseif rf.needsManualJoin then Row(lbl,"Join "..ch,"error",MkFix("Join","join",ch),id)
  elseif rf.joined then Row(lbl,ch.." (checking)","loading",nil,id)
  else Row(lbl,"Joining "..ch.."...","loading",MkFix("Join","join",ch),id)end
 end
 CompatRow("Wuber channel","wuber",wbOn,wC,wf,"Disable Wuber addon & /reload")
 if wy then CompatRow("Wyft channel","wyft",wyOn,yC,yf,"Disable Wyft addon & /reload")end
 if su then
  if not suOn then Row(sL,"Disabled",anyOn and"ok"or"error",MkFix("Enable","enable_nets","sumunion"),"sumunion")
  elseif tm then Row(sL,sC.." (test)","ok",nil,"sumunion")
  elseif sf.tsuConflict then Row(sL,"TSU active (/su summons off)","loading",nil,"sumunion")
  elseif sf.joined then Row(sL,sC,"ok",nil,"sumunion")
  elseif sf.loginDeferred then Row(sL,"Joining "..sC.."...","loading",MkFix("Join","join",sC),"sumunion")
  elseif sf.needsManualJoin then Row(sL,"Join "..sC,sf.tsuLoaded and"loading"or"error",MkFix("Join","join",sC),"sumunion")
  else Row(sL,sf.refusedReason and("Refused ("..Str(sf.refusedReason,"")..")")or("Not on "..sC),sf.tsuLoaded and"loading"or"error",MkFix("Join","join",sC),"sumunion")end
 end
 local eAt=max(naOn and Num(nf.lastOwnEchoAt,0)or 0,wbOn and Num(wf.lastOwnEchoAt,0)or 0,wyOn and Num(yf.lastOwnEchoAt,0)or 0,suOn and Num(sf.lastOwnEchoAt,0)or 0)
 local oAt=max(naOn and Num(nf.lastOtherHeardAt,0)or 0,wbOn and Num(wf.lastOtherHeardAt,0)or 0,wyOn and Num(yf.lastOtherHeardAt,0)or 0,suOn and Num(sf.lastOtherHeardAt,0)or 0)
 local eFr,oFr=eAt>0 and(now-eAt)<=600,oAt>0 and(now-oAt)<=300
 local rFr=drv and OS.Driver and Num(OS.Driver.lastRiderAskAt,0)>0 and(now-Num(OS.Driver.lastRiderAskAt,0))<=900
 if tm then Row(pL,seen..(seen==1 and" test driver"or" test drivers"),"ok")
 elseif not anyOn then Row(pL,"Networks off","error",MkFix("Enable","enable_nets","all"))
 elseif seen>0 or oFr or rFr then
  Row(pL,seen>0 and(seen..(seen==1 and" driver seen"or" drivers seen"))or(oFr and("Peers "..floor(now-oAt).."s ago")or"Rider heard"),"ok")
 elseif(wbOn and wf.needsManualJoin)or(wyOn and yf.needsManualJoin)or(suOn and sf.needsManualJoin and not sf.tsuLoaded)then
  local jL,mj=(naOn and nf.joined)or(wbOn and wf.joined)or(wyOn and yf.joined)or(suOn and sf.joined)
  if not jL then
   mj=(wbOn and wf.needsManualJoin and wC)or(wyOn and yf.needsManualJoin and yC)or sC
   Row(pL,"Manual join needed","error",MkFix("Join","join",mj))
  else Row(pL,eFr and"Echo ok, listening..."or"Waiting for peers...","loading")end
 else Row(pL,eFr and"Echo ok, listening..."or"Waiting for peers...","loading")end
 if drv then
  local dCfg=(OS.db and OS.db.driver)or{}
  local price=max(0,floor(Num(dCfg.price,0)))
  local seats=(OS.Driver and IsFn(OS.Driver.ComputeSeats))and OS.Driver.ComputeSeats()or floor(Num(dCfg.seats,0))
  if OS.Driver.state=="paused"then
   Row("Listed for riders","Paused"..(OS.Driver.pauseReason and(" ("..OS.Driver.pauseReason..")")or""),"loading",MkFix("Resume","resume_shift","resume"))
  else Row("Listed for riders","Open","ok")end
  if seats<=0 then Row("Seats riders see","0 (Group full)","error",MkFix("Settings","open_settings","settings"))
  else Row("Seats riders see",tostring(seats).." open","ok")end
  if wbOn then
   if price==0 and dCfg.acceptQuickRides==true then Row("Shift price","Free Quick Ride (OPENSUM)","ok")
   elseif price<WUBER_MIN_PRICE then Row("Wuber min price",OS.FormatMoney(price).." (< 1g)","error",MkFix("Set 1g","price1g","10000"))
   else Row("Shift price",OS.FormatMoney(price).." (ok)","ok")end
  end
  local function FreshCh(f,w)
   local l={{wbOn,wf[f],wC},{wyOn,yf[f],yC},{naOn,nf[f],nC},{suOn,sf[f],sC}}
   for i=1,#l do local t=Num(l[i][2],0);if l[i][1]and t>0 and(now-t)<=w then return l[i][3],t end end
  end
  local ec=tm and(wbOn and wC or(wyOn and yC or(naOn and nC or sC)))or FreshCh("lastOwnEchoAt",600)
  Row("Your messages",tm and("on "..ec.." (test)")or(ec and("on "..ec)or"no answer"),ec and"ok"or"loading")
  local oc,ot=nil,0
  if not tm then oc,ot=FreshCh("lastOtherHeardAt",300)end
  local om=max(wbOn and Num(wf.lastOtherHeardAt,0)or 0,wyOn and Num(yf.lastOtherHeardAt,0)or 0,naOn and Num(nf.lastOtherHeardAt,0)or 0,suOn and Num(sf.lastOtherHeardAt,0)or 0)
  Row("Other peers on ch",tm and"active (test)"or(oc and(AgeTxt(now-ot).." ago, "..oc)or(om>0 and(AgeTxt(now-om).." ago")or"not yet this shift")),(tm or oc)and"ok"or"loading")
  local rAt=OS.Driver and Num(OS.Driver.lastRiderAskAt,0)or 0
  if tm then Row("A rider asked you","active (test)","ok")
  elseif rAt>0 then Row("A rider asked you",AgeTxt(now-rAt).." ago",(now-rAt)<=900 and"ok"or"loading")
  else Row("A rider asked you","not yet this shift","loading")end
  hasProof=tm or(eFr and(oFr or rFr))
  if not tm and(SafeBool(IsInGroup)or SafeBool(IsInRaid))
   and not(SafeBool(UnitIsGroupLeader,"player")or SafeBool(UnitIsGroupAssistant,"player"))then
   Row("Not party leader","Cannot invite riders","loading")
  end
 end
 local level,pFix,summary,firstE,firstL,nonNetE,netE="ok",nil,tm and"Test Mode (sandbox)"or"Connected",nil,nil,false,0
 for i=1,#rows do
  local r=rows[i]
  if r.level=="error"then
   if not firstE then firstE=r end
   if r.adapterId then netE=netE+1 else nonNetE=true end
   if not pFix and r.fix then pFix=r.fix end
  elseif r.level=="loading"and not firstL and not(hasProof and(r.label=="Other peers on ch"or r.label=="A rider asked you"))then firstL=r end
 end
 if firstE then
  local peerLive=not nonNetE and netE>0 and((naOn and nf.joined)or(wbOn and wf.joined and wf.locked)or(wyOn and yf.joined and yf.locked)or(suOn and sf.joined))
  level,summary=peerLive and"loading"or"error",firstE.label..": "..firstE.value
 elseif firstL then
  level,summary="loading",firstL.label..": "..firstL.value
  for i=1,#rows do if rows[i].level=="loading"and rows[i].fix then pFix=rows[i].fix;break end end
 end
 return{level=level,summary=summary,rows=rows,primaryFix=pFix}
end
function Host.RunFix(fix)
 if type(fix)~="table"or type(fix.kind)~="string"then return false,"invalid_fix"end
 local kind,target,tm=fix.kind:lower(),Str(fix.target,""),OS.IsTestMode()
 if kind=="join"then
  local ch=San(target,48)
  if ch==""then return false,"invalid_target"end
  local inI,it=false,nil
  if IsFn(OS.PlayerInInstance)then inI,it=OS.PlayerInInstance()end
  if OS.InCombat()or OS.IsRestricted()then OS.Print("Cannot join channel during combat. Type /join "..ch.." after combat.");return false,"combat"end
  if tm then OS.Print("[Test Mode] Simulated /join "..ch..".");return true,"test_mode"end
  if inI and(it=="pvp"or it=="arena")then OS.Print("Cannot join channel in PvP or Arena. Type /join "..ch.." after leaving.");OS.Emit("NETWORKS_CHANGED");return false,"restricted"end
  local na,wb,wy,su=Host.Get("native"),Host.Get("wuber"),Host.Get("wyft"),Host.Get("sumunion")
  local nf=(na and IsFn(na.ReachFacts))and na.ReachFacts()or nil
  local wf=(wb and IsFn(wb.ReachFacts))and wb.ReachFacts()or nil
  local yf=(wy and IsFn(wy.ReachFacts))and wy.ReachFacts()or nil
  local sf=(su and IsFn(su.ReachFacts))and su.ReachFacts()or nil
  local loginDone=(nf and nf.loginSettled)or(wf and wf.loginSettled)or(yf and yf.loginSettled)or(sf and sf.loginSettled)
  if(nf and nf.loginDeferred)or(wf and wf.loginDeferred)or(yf and yf.loginDeferred)or(sf and sf.loginDeferred)
   or(not loginDone and not(ChanReady(1)and ChanReady(2)))then
   OS.Print("Waiting for default chat channels to load before joining "..ch..".");return false,"login_deferred"
  end
  if OS.GetChannelIdByName(ch)>0 then
   if IsFn(OS.HideAddonChannel)then OS.HideAddonChannel(ch)end
   OS.Print("Already on channel "..ch..".");OS.Emit("NETWORKS_CHANGED");Host.PingAll(true);return true
  end
  local chLow=ch:lower()
  local wasDis=IsFn(OS.IsChannelDisabled)and OS.IsChannelDisabled(ch)
  local function ClrAdRef()
   if chLow:sub(1,10)=="opensummon"and na and IsFn(na.ClearRefusal)then pcall(na.ClearRefusal)end
   if chLow=="summonersunion"and su and IsFn(su.ClearRefusal)then pcall(su.ClearRefusal)end
  end
  local function CheckJoinDiag()
   if OS.GetChannelIdByName(ch)>0 then
    if IsFn(OS.HideAddonChannel)then OS.HideAddonChannel(ch)end
    OS.Print("Joined channel "..ch..".");OS.Emit("NETWORKS_CHANGED");Host.PingAll(true);return
   end
   if not OS.InCombat()and not OS.IsRestricted()then
    local ad=(chLow=="summonersunion"and su)or(chLow:sub(1,10)=="opensummon"and na)or(chLow:sub(1,5)=="wuber"and wb)or(chLow:sub(1,4)=="wyft"and wy)or nil
    local rf=(ad and IsFn(ad.ReachFacts))and ad.ReachFacts()or nil
    local c2=IsFn(OS.GetChannelSlotStats)and OS.GetChannelSlotStats()or nil
    local dis=IsFn(OS.IsChannelDisabled)and OS.IsChannelDisabled(ch)
    if(rf and rf.channelCapHit)or(c2 and c2.full)then
     OS.Print("Cannot join "..ch..": chat channel limit reached ("..(c2 and c2.count or"?").."/"..(c2 and c2.cap or"?").."). Leave an unused channel (/leave <name>) and click Fix again.")
    elseif rf and(rf.refusedReason=="WRONG_PASSWORD"or rf.refusedReason=="CHANNEL_PASSWORD_REQUEST")then
     OS.Print("Cannot join "..ch..": channel is password-protected on this realm.")
    elseif rf and rf.refusedReason then
     OS.Print("Cannot join "..ch..": server refused ("..Str(rf.refusedReason,"")..").")
    elseif dis then
     OS.Print("Channel "..ch.." is disabled in your chat list ("..(c2 and c2.count or"?").." channels active). Type /leave "..ch..", wait a moment, then /join "..ch..".")
    else
     OS.Print("Could not auto-join "..ch.." ("..(c2 and c2.count or"?").." channels active). Type /join "..ch.." in chat (check /chatlist if at WoW's channel limit).")
     if IsFn(ChatFrame_OpenChat)then pcall(ChatFrame_OpenChat,"/join "..ch)end
    end
    OS.Emit("NETWORKS_CHANGED")
   end
  end
  if wasDis and not(chLow=="summonersunion"and sf and sf.tsuLoaded)and IsFn(OS.LeaveChan)then
   ClrAdRef();OS.LeaveChan(ch)
   OS.Print("Clearing disabled slot for "..ch.." and retrying...")
   OS.After(0.6,function()if not OS.InCombat()and not OS.IsRestricted()then OS.JoinChan(ch)end end)
   OS.After(2.1,CheckJoinDiag);OS.Emit("NETWORKS_CHANGED");return false,"manual_join"
  end
  local cs=IsFn(OS.GetChannelSlotStats)and OS.GetChannelSlotStats()or nil
  if not wasDis and cs and cs.full then
   OS.Print("Chat channel slots are full. Leave an unused channel (/leave <name>) first.");OS.Emit("NETWORKS_CHANGED");return false,"channel_cap"
  end
  ClrAdRef()
  local cid,jerr=OS.JoinChan(ch)
  if jerr=="channel_cap"then OS.Print("Chat channel slots are full. Leave an unused channel (/leave <name>) first.");OS.Emit("NETWORKS_CHANGED");return false,"channel_cap"end
  if jerr=="restricted"then OS.Print("Cannot join channel while restricted. Type /join "..ch.." later.");OS.Emit("NETWORKS_CHANGED");return false,"restricted"end
  if chLow:sub(1,5)=="wuber"and wb and IsFn(wb.ResetWalk)and(cid and cid>0 or chLow==(OS.PlayerFaction()=="A"and"wuberridea"or"wuberrideh"))then pcall(wb.ResetWalk,false)end
  if chLow:sub(1,4)=="wyft"and wy and IsFn(wy.ResetWalk)and(cid and cid>0 or chLow==(OS.PlayerFaction()=="A"and"wyftridea"or"wyftrideh"))then pcall(wy.ResetWalk,false)end
  if cid and cid>0 then
   if IsFn(OS.HideAddonChannel)then OS.HideAddonChannel(ch)end
   OS.Print("Joined channel "..ch..".");OS.Emit("NETWORKS_CHANGED");Host.PingAll(true);return true
  end
  OS.After(1.5,CheckJoinDiag)
  OS.Emit("NETWORKS_CHANGED")
  return false,"manual_join"
 elseif kind=="enable_nets"then
  if not tm and(OS.InCombat()or OS.IsRestricted())then OS.Print("Cannot enable networks during combat.");return false,"combat"end
  local tgt=target:lower()
  if tgt==""or tgt=="all"then
   Host.SetEnabled("native",true);Host.SetEnabled("wuber",true);Host.SetEnabled("wyft",true);Host.SetEnabled("sumunion",true)
   OS.Print(tm and"[Test Mode] Enabled network adapters."or"Enabled OPENSUM, Wuber, Wyft, and Summoners Union networks.")
   return true,tm and"test_mode"or nil
  end
  local a=Host.Get(tgt)
  if not a or a.isStub then return false,"invalid_target"end
  Host.SetEnabled(a.id,true)
  OS.Print((tm and"[Test Mode] Enabled "or"Enabled ")..Str(a.label,a.id)..".")
  return true,tm and"test_mode"or nil
 elseif kind=="price1g"then
  if OS.Driver and IsFn(OS.Driver.SetPrice)then
   OS.Driver.SetPrice(WUBER_MIN_PRICE)
   OS.Print(tm and"[Test Mode] Set shift price to 1g (Wuber minimum)."or"Shift price set to 1g (minimum for Wuber visibility).")
   return true,tm and"test_mode"or nil
  end
  return false,"unavailable"
 elseif kind=="resume_shift"then
  if OS.Driver and IsFn(OS.Driver.Resume)then OS.Driver.Resume();return true,tm and"test_mode"or nil end
  return false,"unavailable"
 elseif kind=="open_settings"then
  if OS.MainWindow and IsFn(OS.MainWindow.ShowTab)then
   OS.MainWindow.ShowTab("settings")
   if tm then OS.Print("[Test Mode] Opened settings tab.");return true,"test_mode"end
   return true
  end
  if tm then OS.Print("[Test Mode] Simulated opening settings tab.");return true,"test_mode"end
  return false,"unavailable"
 end
 return false,"unknown_fix"
end
function Host.PingCooldownRemaining()local r=PING_GAP-(OS.Now()-lastPing);return r<=0 and 0 or ceil(r)end
function Host.PingAll(force)
 local now=OS.Now()
 if not force and(now-lastPing)<PING_GAP then return 0,ceil(PING_GAP-(now-lastPing))end
 local sent=0
 for i=1,#order do
  local a=adapters[order[i]]
  if a and Host.IsEnabled(a.id)and not a.readOnly and IsFn(a.Ping)and SentNow(pcall(a.Ping,a))then sent=sent+1 end
 end
 if sent>0 then lastPing=now end
 return sent,0
end
local function UsableAdapter(id,isQr)
 if type(id)~="string"or id==""then return nil end
 local low=id:lower()
 if low=="whisper"or low=="chat"or(isQr and low~="native")then return nil end
 local a=Host.Get(low)
 return(a and Host.IsEnabled(a.id)and not a.readOnly)and a or nil
end
local function PickSendAdapter(adapterId,sources,isQuickRide)
 if adapterId=="whisper"or adapterId=="chat"then return nil end
 local isQr=isQuickRide and true or false
 local winner=UsableAdapter(adapterId,isQr)
 if winner then return winner end
 if type(sources)=="table"and#sources>0 then
  local best,bestR=nil,-1
  for i=1,#sources do
   local sa=UsableAdapter(sources[i],isQr)
   if sa then
    local r=AdapterRank(sa.id)
    if r>bestR then best,bestR=sa,r end
   end
  end
  return best
 end
 return adapterId==nil and UsableAdapter("native",isQr)or nil
end
local function SendCall(aid,m,...)
 local a=PickSendAdapter(aid)
 if a and IsFn(a[m])then
  local ok,res,err=pcall(a[m],a,...)
  if not ok then return false,res end
  return res and true or false,err
 end
 return false,"no_adapter"
end
function Host.CanSendRequest(driver,isQuickRide)
 if type(driver)~="table"then return false end
 local a=PickSendAdapter(driver.adapterId,driver.sources,isQuickRide and true or false)
 return(a and not a.readOnly and IsFn(a.SendRequest))and true or false
end
function Host.SendRequest(driver,req)
 if type(driver)~="table"then return false,nil,"invalid_driver"end
 local a=PickSendAdapter(driver.adapterId,driver.sources,type(req)=="table"and req.isQuickRide==true)
 if not a or a.readOnly or not IsFn(a.SendRequest)then return false,nil,"no_adapter"end
 local sr=req
 if type(req)=="table"and req.destWire==nil and type(driver.destWire)=="string"and driver.destWire~=""then
  sr={id=req.id,dest=req.dest,destWire=driver.destWire,fromZone=req.fromZone,price=req.price,note=req.note,isQuickRide=req.isQuickRide}
 end
 local ok,res,err=pcall(a.SendRequest,a,driver.rawName or driver.name,sr)
 if not ok then return false,a.id,res end
 return res and true or false,a.id,err
end
function Host.SendAccept(a,t,i,p,e)return SendCall(a,"SendAccept",t,i,p,e)end
function Host.SendDecline(a,t,i,r)return SendCall(a,"SendDecline",t,i,r)end
function Host.SendCancel(a,t,i)return SendCall(a,"SendCancel",t,i)end
function Host.SendQueuePos(a,t,i,p,e,f)return SendCall(a,"SendQueuePos",t,i,p,e,f)end
function Host.SendStage(a,t,i,s,py,cr)return SendCall(a,"SendStage",t,i,s,py,cr)end
function Host.SendLanded(a,t,i)return SendCall(a,"SendLanded",t,i)end
function Host.SendSummonAccepted(a,t,i)return SendCall(a,"SendSummonAccepted",t,i)end
function Host.OnIncomingRequest(aid,req)if type(req)=="table"then req.adapterId=aid;OS.Emit("RIDE_REQUEST",req)end end
function Host.OnRideEvent(aid,evt)if type(evt)=="table"then evt.adapterId=aid;OS.Emit("RIDE_EVENT",evt)end end
function Host.FlushCombatDeferred()
 if OS.IsRestricted()then return end
 if next(dirtyAdapterClose)~=nil then
  local dc=dirtyAdapterClose;dirtyAdapterClose={}
  for aid,sh in pairs(dc)do
   local a=not Host.IsEnabled(aid)and adapters[aid]or nil
   if a and not a.readOnly and IsFn(a.CloseShift)then
    local ch=(IsFn(a.ActiveChannelName)and a.ActiveChannelName())or(IsFn(a.ReachFacts)and a.ReachFacts().channel)
    if OS.IsTestMode()or(type(ch)=="string"and ch~=""and OS.GetChannelIdByName(ch)>0)then
     closingAdapterId=aid;pcall(a.CloseShift,a,sh);closingAdapterId=nil
    end
   end
  end
 end
 if dirtyCloseShift then local sh=dirtyCloseShift;dirtyCloseShift=nil;Host.CloseShift(sh)
 elseif dirtyBroadcast then
  dirtyBroadcast=false
  if OS.Driver and OS.Driver.IsBroadcasting and OS.Driver.IsBroadcasting()then Host.BroadcastShift(OS.Driver.GetShift())end
 end
end
OS.On("BLOCKLIST_CHANGED",BumpDriversVersion)
OS.On("TESTMODE_CHANGED",BumpDriversVersion)
OS.On("DB_READY",BumpDriversVersion)
OS.On("DRIVERS_CHANGED",function()if not inSelfEmit then BumpDriversVersion()end end)
OS.Every(5,function()
 Host.Prune()
 if Host.HasCombatDeferred()and not OS.IsRestricted()then
  if OS.Driver and IsFn(OS.Driver.OnCombatExit)then OS.Driver.OnCombatExit()end
  Host.FlushCombatDeferred()
 end
 if OS.Driver and OS.Driver.IsBroadcasting and OS.Driver.IsBroadcasting()then
  local now=OS.Now()
  if nextBeaconAt<=0 then ScheduleNextBeacon(now)
  elseif now>=nextBeaconAt then Host.BroadcastShift(OS.Driver.GetShift())end
 end
end)
