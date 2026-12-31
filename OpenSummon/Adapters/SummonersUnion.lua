local _,OS=...
local st={rx=0,tx=0,dropped=0}
local Su={id="sumunion",label="Summoners Union (SUMUNION)",prefix="SUMUNION",enabledDefault=true,readOnly=false,supportsQuickRide=false,stats=st}
local floor,max,type,pcall,pairs,ipairs,tostring,trem,tins=math.floor,math.max,type,pcall,pairs,ipairs,tostring,table.remove,table.insert
local Str,OptNum,Key,IsSec,Now,Fac,After,RegEv,Tm,Rs=OS.Str,OS.OptNum,OS.Key,OS.IsSecret,OS.Now,OS.PlayerFaction,OS.After,OS.RegisterEvent,OS.IsTestMode,OS.IsRestricted
local CH,CHL="SummonersUnion","summonersunion"
local REF={WRONG_PASSWORD=600,CHANNEL_PASSWORD_REQUEST=600,CHANNEL_FULL=600,BANNED=600,THROTTLED=30,NOT_ALLOWED_IN_CHANNEL=600,MUTED=300,NO_CHAT_PERMISSION=300,INVALID_NAME=600}
local host,lFac,lst,lPay,lAdv,lTx,lSentPay,lSentAt=nil,"",false,nil,-30,-10,nil,-999
local txW,wQ,pSl,pLv,tP,tA={},{},nil,false,nil,nil
local eAt,oAt,pJ,lDf,lSt,tLJ,tLS=0,0,false,false,false,nil,nil
local rRsn,rTil,cap,man,tsuC=nil,0,false,false,false
local reqW,lastReq,pendReq,okId,okTgt,rxRaw,rxAdv,rxReq,rxReqW,seenKeys={},{},{},{},{},{},{},{},{},{}
local function Fn(v)return type(v)=="function"end
local function Tbl(v)return type(v)=="table"end
local function IsS(v)return type(v)=="string"end
local function Safe(f,a)
 if not Fn(f)then return nil end
 local ok,v
 if a~=nil then ok,v=pcall(f,a)else ok,v=pcall(f)end
 return(ok and not IsSec(v))and v or nil
end
local function On()return host and host.IsEnabled(Su.id)or false end
local function Bcast()return OS.Driver and Fn(OS.Driver.IsBroadcasting)and OS.Driver.IsBroadcasting()or false end
local function Drp()st.dropped=st.dropped+1 end
local function EN()OS.Emit("NETWORKS_CHANGED")end
local function ClrT(t)if t and Fn(t.Cancel)then t.Cancel()end return nil end
local function Trim(s)return s:match("^%s*(.-)%s*$")or""end
local function Cid()return OS.GetChannelIdByName(CH)end
local function Blk(w,r)return OS.Block and OS.Block.IsBlocked(w,r or"any")or false end
local function ClnCh(s)return Trim(Str(s,""):gsub("^%d+%.%s*","")):lower()end
local function RKey(s)local k=Key(s);return k~=""and(k:gsub("%s+","-"):gsub("%-$",""))or""end
local function ClnAsc(v,lim)
 local s=Str(v,"");if s==""then return""end
 s=Trim(s:gsub("\226\128[\152\153]","'"):gsub("\226\128[\147\148]","-"):gsub("[~|^]"," "):gsub("[^\32-\126]"," "):gsub("%s+"," "))
 return(lim and#s>lim)and Trim(s:sub(1,lim))or s
end
local function IsTSU()return Safe((Tbl(C_AddOns)and C_AddOns.IsAddOnLoaded)or IsAddOnLoaded,"TheSummonersUnion")==true end
local function LeaveSafe()if not Tm()and not IsTSU()and Fn(OS.LeaveChan)and Cid()>0 then OS.LeaveChan(CH)end end
local function HideCh()if Fn(OS.HideAddonChannel)then OS.HideAddonChannel(CH)end end
local function HidePw()if not OS.InCombat()and not Rs()then Safe(StaticPopup_Hide,"CHAT_CHANNEL_PASSWORD")end end
local function PruneW(a,w,now)
 local k={};for i=1,#a do local t=a[i];if now>=t and(now-t)<w then k[#k+1]=t end end;return k
end
local capNMap={}
local function ResetMap(t)capNMap[t]=nil;return{}end
local function PutCap(t,k,v,ttl,now)
 if t[k]==nil then
  local n=(capNMap[t]or 0)+1
  if n>=250 then
   local c,ok,ot=0,nil,nil
   for ek,ev in pairs(t)do
    local ts=Tbl(ev)and ev.ts or ev
    if type(ts)~="number"or now<ts or(now-ts)>=ttl then t[ek]=nil
    else c=c+1;if not ot or ts<ot then ot,ok=ts,ek end end
   end
   if c>=250 and ok then t[ok]=nil;c=c-1 end
   n=c+1
  end
  capNMap[t]=n
 end
 t[k]=v
end
local function WhTgt(t)
 local cl=OS.CleanName(t);if cl==""then return"",""end
 if cl:find("-",1,true)and Fn(OS.CompactTarget)then local ct=OS.CompactTarget(cl);if ct~=""then cl=ct end end
 return cl,RKey(t)
end
local function ClrLJ()pJ,lDf,tLJ,tLS=false,false,ClrT(tLJ),ClrT(tLS)end
local function ClrRef()rRsn,rTil,cap,man=nil,0,false,false end
Su.ClearRefusal,Su.ActiveChannelName=ClrRef,function()return CH end
function Su.ResetReachProofs()eAt,oAt=0,0 end
function Su.NeedsManualJoin()return man==true end
local function IsRef()
 if cap then return true,rRsn or"CHANNEL_FULL"end
 if rTil>0 then if Now()<rTil then return true,rRsn or"refused"end;rRsn,rTil=nil,0 end
 return false,nil
end
local function IsLoginChanReady()
 if not Fn(GetChannelName)then return true end
 local id1,id2=Safe(GetChannelName,1),Safe(GetChannelName,2)
 return type(id1)=="number"and id1>0 and type(id2)=="number"and id2>0
end
local TryJoin,SyncAdv,Drain,RstFac
local function FinLJ()if lDf then lDf,lSt,tLJ,tLS=false,true,ClrT(tLJ),ClrT(tLS);if TryJoin()>0 then EN()end end end
local function MarkCap(clmp)cap,rRsn,rTil=true,"CHANNEL_FULL",Now()+600;if clmp and Fn(OS.NoteChannelCapHit)then OS.NoteChannelCapHit()end;EN()end
TryJoin=function()
 if Tm()or not On()then ClrLJ();return 0,"disabled"end
 local f=Fac();if f~="A"and f~="H"then pJ=true;return 0,"no_faction"end
 RstFac()
 local c=Cid();if c>0 then ClrLJ();ClrRef();lSt=true;HideCh();return c end
 if man then return 0,"manual_join"end
 local rf,rs=IsRef();if rf then return 0,rs end
 if lDf or(not lSt and not IsLoginChanReady())then
  pJ,lDf=true,true
  if not tLJ then tLJ=After(8,function()tLJ=nil;FinLJ()end)end
  return 0,"login_deferred"
 end
 local inI,it=OS.PlayerInInstance()
 if Rs()or(inI and(it=="pvp"or it=="arena"))then pJ=true;return 0,"restricted"end
 local j,je=OS.JoinChan(CH)
 if j and j>0 then ClrLJ();ClrRef();lSt=true;HideCh();return j end
 if je=="channel_cap"then MarkCap(false);return 0,"channel_cap"end
 pJ=true;return 0
end
local function TxNow(m,d,tgt,now)
 if not IsS(m)or#m==0 or#m>255 or not(d=="CHANNEL"and(m=="1~S~off"or m:sub(1,7)=="1~S~on~")or(d=="WHISPER"and(m=="1~S~ok"or m:sub(1,8)=="1~S~req~")))then return false,"wire_blocked"end
 local ok,err=OS.SendAddonMsg(Su.prefix,m,d,tgt)
 if ok then lTx,txW[#txW+1],st.tx=now,now,st.tx+1 end
 return ok,err
end
local function TxLim()if IsTSU()then return 8,1.5 end;return 19,1.2 end
local function SchedP(d)if not tP then local _,gap=TxLim();tP=After(max(0.05,OS.Num(d,gap)),function()tP=nil;Drain()end)end end
local function EnqWh(k,m,tgt,rid)
 for i=1,#wQ do if wQ[i].k==k then wQ[i].m,wQ[i].t,wQ[i].tr,wQ[i].rid=m,tgt,0,rid;return true end end
 if#wQ>=12 then return false end
 wQ[#wQ+1]={k=k,m=m,t=tgt,tr=0,rid=rid};return true
end
function Su.CancelPendingOk(a,b)
 local tk=RKey(a==Su and b or a);if tk==""then return false end
 local key,hit="ok:"..tk,false
 for i=#wQ,1,-1 do
  if wQ[i].k==key then
   local r=wQ[i].rid;if r and r~=""then okId[r]=nil end
   trem(wQ,i);hit=true
  end
 end
 if hit then okTgt[tk]=nil end
 return hit
end
function Su.CancelPendingReq(a,b)
 local tk=RKey(a==Su and b or a);if tk==""then return false end
 local key,hit="req:"..tk,false
 for i=#wQ,1,-1 do if wQ[i].k==key then trem(wQ,i);hit=true end end
 pendReq[tk]=nil;if hit then lastReq[tk]=nil end;return hit
end
Drain=function()
 tP=ClrT(tP)
 if Tm()then wQ,pSl,pLv={},nil,false;return 0 end
 if not On()then wQ={}end
 if pSl and pSl.on and(not On()or not Bcast())then pSl=nil end
 if#wQ==0 and not pSl then if pLv then pLv=false;LeaveSafe()end;return 0 end
 if Rs()then SchedP(1);return 0 end
 local now,capN,gap=Now(),TxLim();txW=PruneW(txW,60,now)
 if#txW>=capN then SchedP(max(0.5,(txW[1]+60)-now));return 0 end
 if(now-lTx)<gap then SchedP(gap-(now-lTx));return 0 end
 local isW,it=#wQ>0,nil
 if isW then it=trem(wQ,1)else it,pSl=pSl,nil end
 local d,tgt=isW and"WHISPER"or"CHANNEL",isW and it.t or Cid()
 if not isW and tgt<=0 then pLv=false;return 0 end
 local ok,err=TxNow(it.m,d,tgt,now)
 if ok then
  if not isW and it.on then lst,lPay,lAdv,lSentPay,lSentAt=true,it.m,now,it.m,now end
  if#wQ>0 or pSl then SchedP(gap)elseif pLv and(isW or not it.on)then pLv=false;LeaveSafe()end
  return 1
 elseif err=="throttle"then
  lTx=now+2
  if it.tr<2 then it.tr=it.tr+1;if isW then tins(wQ,1,it)elseif not pSl then pSl=it end end
  if#wQ>0 or pSl then SchedP(2+gap)elseif pLv then pLv=false;LeaveSafe()end
 elseif err=="restricted"then if isW then tins(wQ,1,it)elseif not pSl then pSl=it end;SchedP(1)
 elseif isW and(#wQ>0 or pSl)then SchedP(0.05)
 elseif not isW and not it.on and pLv then pLv=false;LeaveSafe()end
 return 0
end
local function SendOffOnce(isLo,lv)
 tA=ClrT(tA);local po=pSl~=nil and not pSl.on
 if not lst then
  if not po then pSl=nil end
  if lv then if po and not isLo then if not IsTSU()then pLv=true end;local _,gap=TxLim();SchedP(gap)else pLv=false;LeaveSafe()end end
  return false,"not_listed"
 end
 local now=Now();lst,lPay,lAdv,pSl=false,nil,now,nil
 if Tm()then pLv=false;return true,"test_mode"end
 local c=Cid();if c<=0 then pLv=false;return false,"no_channel"end
 if isLo then
  local capN=TxLim();txW=PruneW(txW,60,now)
  if Rs()or#txW>=capN then return false,Rs()and"restricted"or"tx_cap"end
  local ok,err=TxNow("1~S~off","CHANNEL",c,now);return ok,ok and 1 or err
 end
 pSl={m="1~S~off",on=false,tr=0}
 if lv and not IsTSU()then pLv=true end
 return true,Drain()
end
RstFac=function()
 local f=Fac()
 if lFac~=f then
  local had=lFac~="";lFac=f
  if had then
   lst,lPay,lSentPay,lSentAt,pSl,wQ,pLv,tsuC,tA,tP=false,nil,nil,-999,nil,{},false,false,ClrT(tA),ClrT(tP)
   pendReq,seenKeys=ResetMap(pendReq),ResetMap(seenKeys)
   Su.ResetReachProofs()
   if host and Fn(host.ClearAdapterSightings)then host.ClearAdapterSightings(Su.id)end
  end
 end
end
function Su.ClearPending()wQ,pSl,pLv,tP,tA={},nil,false,ClrT(tP),ClrT(tA);ClrLJ()end
function Su:Init(h)host=h;OS.RegisterPrefix(Su.prefix)end
function Su:SetEnabled(on)
 if on then
  OS.RegisterPrefix(Su.prefix);if Fn(OS.CancelPendingLeave)then OS.CancelPendingLeave(CH)end
  pLv,tsuC=false,false;if pSl and not pSl.on then pSl=nil end;ClrRef();TryJoin()
  if Bcast()and Cid()>0 then SyncAdv()end
 else ClrLJ();wQ,tsuC,seenKeys={},false,ResetMap(seenKeys);Su.ResetReachProofs();SendOffOnce(false,true)end
end
local function ArmAdv(w)if not tA then tA=After(max(0.1,w),function()tA=nil;SyncAdv()end)end end
function Su:BroadcastShift(sh)
 if not On()then return false,"disabled"end
 if Tm()then return true,"test_mode"end
 RstFac();if tsuC then return false,"tsu_conflict"end
 if not Tbl(sh)then return false,"invalid"end
 local f,cls,lvl=Fac(),OS.PlayerClassAndLevel()
 local rp=sh.price
 local pr=(not IsSec(rp)and(type(rp)=="number"or(IsS(rp)and rp:find("^%d+$")~=nil)))and OptNum(rp)or nil
 local bst,sn=Str(sh.state,""):lower(),OptNum(sh.seats)
 local rsn=(f~="A"and f~="H")and"no_faction"
  or(cls~="WARLOCK"or lvl<20 or lvl>100)and"ineligible"
  or(pr==nil or pr~=floor(pr)or pr<0 or pr>99990000)and"price_out_of_range"
  or(bst~="open")and"not_open"or(sn~=nil and floor(sn)<=0)and"full"
  or(OS.InCombat()or Rs()or OS.PlayerIsAFK()or OS.PlayerInInstance()or Safe(IsInRaid))and"paused"or nil
 local z=rsn==nil and ClnAsc(sh.dest,48)or""
 if rsn==nil and z==""then z=ClnAsc(Safe(GetRealZoneText),48)end
 if rsn==nil and z==""then rsn="no_zone"end
 local now=Now()
 if rsn~=nil then
  tA=ClrT(tA);if pSl and pSl.on then pSl=nil end
  if not lst then return false,rsn end
  if bst~="offline"and Rs()then return false,rsn end
  if bst=="offline"or(now-lAdv)>=30 then SendOffOnce(false,false)else ArmAdv(30-(now-lAdv))end
  return false,rsn
 end
 local c,je=TryJoin();if c<=0 then return false,je or"no_channel"end
 local pay="1~S~on~"..tostring(floor(pr+0)).."~"..tostring(lvl).."~"..z.."~"..ClnAsc(sh.note,40)
 if lst and pay==lPay and(now-lAdv)<300 then tA=ClrT(tA);return true,0 end
 if not lst and pSl and pSl.on and pSl.m==pay then return true,0 end
 if(now-lAdv)<30 then ArmAdv(30-(now-lAdv));return true,0 end
 tA,pSl=ClrT(tA),{m=pay,on=true,tr=0};return true,Drain()
end
SyncAdv=function()if not Tm()and On()and Bcast()and OS.Driver and Fn(OS.Driver.GetShift)then Su:BroadcastShift(OS.Driver.GetShift())end end
function Su:CloseShift()
 for i=#wQ,1,-1 do local it=wQ[i];if it and it.k:sub(1,3)=="ok:"then if it.rid and it.rid~=""then okId[it.rid]=nil end;okTgt[it.k:sub(4)]=nil;trem(wQ,i)end end
 return SendOffOnce(false,false)
end
function Su:BroadcastBounty()return false,"unsupported"end
function Su:Ping()
 if Tm()then return false,"test_mode"end
 if not On()then return false,"disabled"end
 if not man and not Rs()then TryJoin()end
 return false,"passive"
end
function Su:SendRequest(target,req)
 if not On()then return false,"disabled"end
 if Tm()then return true,"test_mode"end
 if not Tbl(req)then return false,"invalid"end
 if req.isQuickRide then return false,"no_quickride"end
 local f=Fac();if f~="A"and f~="H"then return false,"no_faction"end
 local cl,tk=WhTgt(target);if cl==""or tk==""then return false,"target"end
 if OS.IsSelf(target)then return false,"self"end
 local now,prev=Now(),lastReq[tk]
 if prev and now>=prev.ts and(now-prev.ts)<120 then local same=req.id~=nil and prev.id==req.id;return same,same and"dedup_resend"or"cooldown"end
 reqW=PruneW(reqW,600,now);if#reqW>=5 then return false,"rate_limit"end
 local rz=(IsS(req.fromZone)and req.fromZone~="")and req.fromZone or Safe(GetRealZoneText)
 if not EnqWh("req:"..tk,"1~S~req~"..ClnAsc(rz,48),cl)then return false,"queue_full"end
 PutCap(lastReq,tk,{id=req.id,ts=now},120,now)
 PutCap(pendReq,tk,{id=req.id,price=OptNum(req.price),ts=now},600,now)
 reqW[#reqW+1]=now;return true,Drain()
end
function Su:SendAccept(target,reqId)
 if not On()then return false,"disabled"end
 if Tm()then return true,"test_mode"end
 if tsuC then return false,"tsu_conflict"end
 local cl,tk=WhTgt(target);if cl==""or tk==""then return false,"target"end
 local now,rid=Now(),Str(reqId,"")
 if(rid~=""and okId[rid]and now>=okId[rid]and(now-okId[rid])<300)or(okTgt[tk]and now>=okTgt[tk]and(now-okTgt[tk])<5)then return true,"dedup_ok"end
 if not EnqWh("ok:"..tk,"1~S~ok",cl,rid)then return false,"queue_full"end
 if rid~=""then PutCap(okId,rid,now,300,now)end
 PutCap(okTgt,tk,now,60,now);return true,Drain()
end
local function Noop()return true,"noop"end
Su.SendDecline,Su.SendCancel,Su.SendQueuePos,Su.SendStage,Su.SendLanded,Su.SendSummonAccepted=Noop,Noop,Noop,Noop,Noop,Noop
function Su:Stats()return{rx=st.rx,tx=st.tx,dropped=st.dropped,seen=host and host.GetSightingCount(Su.id)or 0,channel=CH}end
function Su.ReachFacts()
 local en,rf,rs=On(),IsRef()
 return{enabled=en,channel=CH,joined=en and Cid()>0,needsManualJoin=en and man,refusedReason=(en and rf)and rs or nil,refusedUntil=(en and rf)and rTil or 0,channelCapHit=en and cap,loginDeferred=en and lDf,loginSettled=lSt,tsuLoaded=IsTSU(),tsuConflict=en and tsuC,lastOwnEchoAt=eAt,lastOtherHeardAt=oAt}
end
local function TouchR(isS,now)
 local prev=isS and eAt or oAt
 local stale=prev<=0 or(now-prev)>(isS and 600 or 300)
 if stale or(now-prev)>=10 then if isS then eAt=now else oAt=now end end
 if stale then EN()end
end
local function HitRaw(sk,now)
 local e=rxRaw[sk]
 if e then
  if e.mu>0 then if now<e.mu then return true end;e.mu,e.st,e.n,e.ts=0,now,1,now;return false end
  if now<e.st or(now-e.st)>=60 then e.st,e.n,e.ts=now,1,now
  else e.n,e.ts=e.n+1,now;if e.n>60 then e.mu=now+300;return true end end
  return false
 end
 PutCap(rxRaw,sk,{st=now,n=1,mu=0,ts=now},300,now);return false
end
local function HitAdv(sk,isOn,now)
 local e=rxAdv[sk]
 if not e then PutCap(rxAdv,sk,{w={now},on=isOn and now or-999,off=isOn and-999 or now,ts=now},60,now);return true end
 local ps=isOn and e.on or e.off
 if ps>-900 and now>=ps and(now-ps)<5 then return false end
 e.w=PruneW(e.w,60,now);if#e.w>=4 then return false end
 e.w[#e.w+1],e.ts=now,now;if isOn then e.on=now else e.off=now end;return true
end
function Su.HandleMessage(msg,dist,snd,chN)
 if Tm()or not On()then return end
 if IsSec(msg)or IsSec(dist)or IsSec(snd)or not IsS(msg)then return Drp()end
 if#msg==0 or#msg>255 then if#msg>0 then Drp()end;return end
 local myF=Fac();if myF~="A"and myF~="H"then return Drp()end
 RstFac()
 local rawS=OS.FullName(snd);local who,sk=OS.CleanName(rawS),RKey(rawS)
 if who==""or sk==""then return Drp()end
 local ch,isCh=Str(dist,""):upper(),false
 if ch=="CHANNEL"then if chN==nil or IsSec(chN)or ClnCh(chN)~=CHL then return Drp()end;isCh=true end
 local now=Now()
 if OS.IsSelf(rawS)then
  if isCh then TouchR(true,now)end
  if IsTSU()then
   if msg:sub(1,7)=="1~S~on~"then
    if not(isCh and((lst and msg==lPay)or(lSentPay==msg and now>=lSentAt and(now-lSentAt)<=10)))then
     lst,lPay,tA=false,nil,ClrT(tA);if pSl and pSl.on then pSl=nil end;if not tsuC then tsuC=true;EN()end
    end
   elseif msg=="1~S~off"then
    if tsuC and not lst then tsuC=false;if isCh then SyncAdv()else ArmAdv(4)end;EN()
    elseif isCh and lst then lst,lPay=false,nil;ArmAdv(max(1,30-(now-lAdv)))end
   end
  end
  return
 end
 if msg:sub(1,4)~="1~S~"then return end
 if not isCh and ch~="WHISPER"then return end
 local blkA=Blk(rawS,"any")
 if blkA then
  if isCh and msg=="1~S~off"then seenKeys[who]=nil;host.RemoveDriver(Su.id,who);return end
  if Blk(rawS,"driver")and Blk(rawS,"rider")then return Drp()end
  if Blk(rawS,"rider")and ch=="WHISPER"and(msg=="1~S~req"or msg:sub(1,8)=="1~S~req~")then return Drp()end
  if Blk(rawS,"driver")and(msg=="1~S~ok"or msg:sub(1,7)=="1~S~on~")then return Drp()end
 end
 if HitRaw(sk,now)then return Drp()end
 local p=OS.Split(msg,"~");local v=p[3]
 if v=="on"then
  if not isCh then return Drp()end
  local rp,rl=p[4],p[5]
  if not IsS(rp)or#rp<1 or#rp>8 or not rp:find("^%d+$")or not IsS(rl)or#rl<2 or#rl>3 or not rl:find("^%d+$")then return Drp()end
  local pr,lv=OptNum(rp),OptNum(rl)
  if pr==nil or pr<0 or pr>99990000 or pr~=floor(pr)or lv==nil or lv<20 or lv>100 or lv~=floor(lv)then return Drp()end
  local z=ClnAsc(p[6],48);if z==""then return Drp()end
  if not blkA then TouchR(false,now)end
  if not HitAdv(sk,true,now)then return Drp()end
  st.rx=st.rx+1;PutCap(seenKeys,who,now,720,now)
  host.ReportDriver(Su.id,{name=who,rawName=rawS,dest=z,destWire=z,mapID=0,x=0,y=0,price=pr,state="open",seats=nil,queue=0,faction=myF,note=ClnAsc(p[7],40),quickRide=false,driverClass="WARLOCK",driverLevel=lv,readOnly=false})
 elseif v=="off"then
  if not isCh or msg~="1~S~off"then return Drp()end
  TouchR(false,now)
  if not HitAdv(sk,false,now)then return Drp()end
  st.rx=st.rx+1;seenKeys[who]=nil;host.RemoveDriver(Su.id,who)
 elseif v=="req"then
  if ch~="WHISPER"or tsuC or not Bcast()or OS.Driver.state~="open"then return Drp()end
  local cls,lv=OS.PlayerClassAndLevel()
  local dp=OptNum(Fn(OS.Driver.GetShift)and OS.Driver.GetShift().price or nil)
  if cls~="WARLOCK"or lv<20 or lv>100 or dp==nil or dp~=floor(dp)or dp<0 or dp>99990000 then return Drp()end
  local inQ,q=false,OS.Driver.queue
  if Tbl(q)then for i=1,#q do local e=q[i];if e and RKey(e.rawRider or e.rider or e.key)==sk then inQ=true;break end end end
  if rxReq[sk]and now>=rxReq[sk]and(now-rxReq[sk])<(inQ and 120 or 30)then return Drp()end
  rxReqW=PruneW(rxReqW,300,now);if#rxReqW>=6 then return Drp()end
  PutCap(rxReq,sk,now,300,now);rxReqW[#rxReqW+1]=now;st.rx=st.rx+1
  host.OnIncomingRequest(Su.id,{id=OS.NewId(),rider=who,rawRider=rawS,dest="",price=dp,note=ClnAsc(p[4],48),isQuickRide=false})
 elseif v=="ok"then
  if ch~="WHISPER"or msg~="1~S~ok"then return Drp()end
  local act=OS.Rider and OS.Rider.active
  if not Tbl(act)or act.adapterId~=Su.id or act.status~="requested"or act.isQuickRide or RKey(act.rawDriver or act.driver or act.driverKey)~=sk then return Drp()end
  local pr=pendReq[sk];pendReq[sk]=nil
  local fr=(Key(who)==act.driverKey)and who or(act.driver or who)
  st.rx=st.rx+1
  if pr and pr.id==act.id then host.OnRideEvent(Su.id,{kind="A",id=pr.id,from=fr,price=pr.price,eta=0})
  else host.OnRideEvent(Su.id,{kind="A",id=nil,from=fr,price=nil,eta=0})end
 else return Drp()end
end
RegEv("CHAT_MSG_ADDON",function(_,pfx,m,d,s,_,_,lid,chN)if not Tm()and Str(pfx,"")==Su.prefix then Su.HandleMessage(m,d,s,OS.ResolveAddonChan(lid,chN))end end)
local function RetryJ()
 if Tm()or not On()or man then return false end
 if lDf then if IsLoginChanReady()and not tLS then tLS=After(2,function()tLS=nil;FinLJ()end)end;return false end
 if pJ and TryJoin()>0 then EN();return true end
 return false
end
RegEv("CHANNEL_PASSWORD_REQUEST",function(_,chN)if not Tm()and On()and ClnCh(chN)==CHL then HidePw();rRsn,rTil="CHANNEL_PASSWORD_REQUEST",Now()+600;EN()end end)
RegEv("CHAT_MSG_CHANNEL_NOTICE",function(_,ntR,_,_,chS,_,_,_,_,chB)
 if Tm()or not On()then return end
 local nt=Str(ntR,""):upper();local rw=REF[nt]
 if not rw and nt~="YOU_JOINED"and nt~="YOU_CHANGED"and nt~="YOU_LEFT"then return end
 local cn=ClnCh(Str(chB,"")~=""and chB or chS)
 if nt=="YOU_LEFT"and cn~=CHL and cap and not man then ClrRef();pJ=true;if not RetryJ()then EN()end end
 if(nt=="YOU_JOINED"or nt=="YOU_CHANGED")and(lDf or pJ)and cn~=CHL then RetryJ()end
 if cn~=CHL then return end
 if rw then
  if nt=="WRONG_PASSWORD"or nt=="CHANNEL_PASSWORD_REQUEST"then HidePw()end
  if nt=="CHANNEL_FULL"then
   local cs=Fn(OS.GetChannelSlotStats)and OS.GetChannelSlotStats()or nil
   if cs and cs.full then MarkCap(true)else rRsn,rTil=nt,Now()+rw;EN()end
  else rRsn,rTil=nt,Now()+rw;if nt=="THROTTLED"then pJ=true end;EN()end
  return
 end
 if nt=="YOU_JOINED"or nt=="YOU_CHANGED"then ClrLJ();ClrRef();lSt=true;HideCh();if nt=="YOU_JOINED"then SyncAdv()end;EN()
 elseif nt=="YOU_LEFT"then
  if Fn(OS.WasRecentOwnLeave)and OS.WasRecentOwnLeave(CH,2)then
   if Cid()<=0 then lst,lPay,tA=false,nil,ClrT(tA);if pSl and pSl.on then pSl=nil end;Su.ResetReachProofs();TryJoin()end
   EN();return
  end
  ClrLJ();lst,lPay,tA=false,nil,ClrT(tA);if pSl and pSl.on then pSl=nil end;Su.ResetReachProofs();man=true;EN()
 end
end)
RegEv("CHANNEL_UI_UPDATE",function()
 if Tm()or not On()then return end
 if Cid()>0 then
  if lDf or pJ or man or rRsn or cap then ClrLJ();ClrRef();lSt=true;HideCh();SyncAdv();EN()end
 elseif lst or eAt>0 or oAt>0 then EN()end
end)
RegEv("CHAT_MSG_SYSTEM",function(_,msg)
 if Tm()or not On()or IsSec(msg)then return end
 local s=Str(msg,"");if s==""then return end
 if Fn(OS.IsChannelCapMessage)and OS.IsChannelCapMessage(s)and not man and Cid()<=0 then MarkCap(true);return end
 local miss=Fn(OS.MatchPlayerNotFound)and OS.MatchPlayerNotFound(s)or nil
 if miss and miss~=""and host then seenKeys[OS.CleanName(miss)]=nil;host.RemoveDriver(Su.id,miss)end
end)
OS.On("DRIVER_UNREACHABLE",function(m)if On()and host then seenKeys[OS.CleanName(m)]=nil;host.RemoveDriver(Su.id,m)end end)
local function OnRes()if not Tm()and not Rs()then RetryJ();SyncAdv();Drain()end end
local function OnWld()RstFac();RetryJ();SyncAdv()end
for _,ev in ipairs({"PLAYER_REGEN_ENABLED","ADDON_RESTRICTION_STATE_CHANGED"})do RegEv(ev,OnRes)end
for _,ev in ipairs({"ZONE_CHANGED_NEW_AREA","PLAYER_ENTERING_WORLD"})do RegEv(ev,OnWld)end
for _,ev in ipairs({"GROUP_ROSTER_UPDATE","PLAYER_REGEN_DISABLED","PLAYER_LEVEL_UP"})do RegEv(ev,SyncAdv)end
RegEv("PLAYER_FLAGS_CHANGED",function(_,u)if u==nil or(not IsSec(u)and u=="player")then SyncAdv()end end)
RegEv("PLAYER_LOGIN",function()if not Tm()and On()then TryJoin()end end)
RegEv("PLAYER_LOGOUT",function()
 if Tm()then return end
 if lst then SendOffOnce(true,false)
 elseif pSl and not pSl.on then
  pSl,pLv,tP=nil,false,ClrT(tP);local c,now,capN=Cid(),Now(),TxLim()
  if c>0 and not Rs()then txW=PruneW(txW,60,now);if#txW<capN then TxNow("1~S~off","CHANNEL",c,now)end end
 end
end)
OS.On("TESTMODE_CHANGED",function()if Tm()then Su.ClearPending()end end)
OS.Every(30,function()if not Tm()and On()and lst and Bcast()and(Now()-lAdv)>=300 then SyncAdv()end end)
OS.AdapterHost.Register(Su)
