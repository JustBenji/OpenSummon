local _,OS=...
local st={rx=0,tx=0,dropped=0}
local Native={id="native",label="OpenSummon (OPENSUM)",prefix="OPENSUM",enabledDefault=true,readOnly=false,stats=st}
local floor,max,min,type,pcall,pairs,tostring=math.floor,math.max,math.min,type,pcall,pairs,tostring
local Str,Num,OptNum,San,Key,Clean,IsSec,Now,Fac,After,RegEv,Tm=OS.Str,OS.Num,OS.OptNum,OS.Sanitize,OS.Key,OS.CleanName,OS.IsSecret,OS.Now,OS.PlayerFaction,OS.After,OS.RegisterEvent,OS.IsTestMode
local host,QQ,BMAX=nil,15,500000
local lBc,pQR,lQP,wQA=-QQ,nil,{},{}
local eAt,oAt,gWQ,lFac=0,0,-999,""
local pJ,lDf,lSt,tLJ,tLS=false,false,false,nil,nil
local rRsn,rTil,cap=nil,0,false
local VS={open=true,busy=true,paused=true,offline=true}
local REF={WRONG_PASSWORD=600,CHANNEL_PASSWORD_REQUEST=600,CHANNEL_FULL=600,BANNED=600,THROTTLED=30,NOT_ALLOWED_IN_CHANNEL=600,MUTED=300,NO_CHAT_PERMISSION=300}
local function Fn(f)return type(f)=="function"end
local function On()return host and host.IsEnabled(Native.id)or false end
local function Bcast()return OS.Driver and OS.Driver.IsBroadcasting and OS.Driver.IsBroadcasting()or false end
local function Drp()st.dropped=st.dropped+1 end
local function ClrT(t)if t then t.Cancel()end return nil end
local function HideCh(cn)if Fn(OS.HideAddonChannel)then OS.HideAddonChannel(cn)end end
local function Blk(w,r)return OS.Block and OS.Block.IsBlocked(w,r or"any")or false end
local function ClnCh(s)return(Str(s,""):gsub("^%d+%.%s*",""):match("^%s*(.-)%s*$")or""):lower()end
local function ChN()local f=Fac();return f=="A"and"OpenSummonA"or(f=="H"and"OpenSummonH"or"")end
function Native.ResetReachProofs()eAt,oAt=0,0 end
local function ClrRef()rRsn,rTil,cap=nil,0,false end
Native.ClearRefusal=ClrRef
local function IsRef()
 if cap then return true,rRsn or"CHANNEL_FULL"end
 if rTil>0 then if Now()<rTil then return true,rRsn or"refused"end;rRsn,rTil=nil,0 end
 return false,nil
end
local function IsRid(id)return type(id)=="string"and#id==6 and id:find("^[A-Za-z]+$")~=nil end
local function ClrLJ()pJ,lDf,tLJ,tLS=false,false,ClrT(tLJ),ClrT(tLS)end
local function LoginRdy()
 if not Fn(GetChannelName)then return true end
 local o1,i1=pcall(GetChannelName,1);local o2,i2=pcall(GetChannelName,2)
 return o1 and not IsSec(i1)and type(i1)=="number"and i1>0 and o2 and not IsSec(i2)and type(i2)=="number"and i2>0
end
local function JoinBlk()if OS.IsRestricted()then return true end;local ii,it=OS.PlayerInInstance();return ii and(it=="pvp"or it=="arena")or false end
local TryJ
local function ChkFac(noR)
 local f=Fac()
 if lFac~=f then
  local pv=lFac;lFac=f
  if pv=="A"or pv=="H"then
   local oc=pv=="A"and"OpenSummonA"or"OpenSummonH"
   if not Tm()and Fn(OS.LeaveChan)and OS.GetChannelIdByName(oc)>0 then OS.LeaveChan(oc)end
   Native.ResetReachProofs();ClrRef();pQR=ClrT(pQR)
   if host and Fn(host.ClearAdapterSightings)then host.ClearAdapterSightings(Native.id)end
   if not noR and not Tm()and On()and(f=="A"or f=="H")then TryJ()end
   OS.Emit("NETWORKS_CHANGED")
  end
 end
end
local function FinLJ()if lDf then lDf,lSt,tLJ,tLS=false,true,ClrT(tLJ),ClrT(tLS);if TryJ()>0 then OS.Emit("NETWORKS_CHANGED")end end end
local function ArmLF()lDf=true;if not tLJ then tLJ=After(8,function()tLJ=nil;FinLJ()end)end end
local function MarkCap()cap,rRsn,rTil=true,"CHANNEL_FULL",Now()+600;if Fn(OS.NoteChannelCapHit)then OS.NoteChannelCapHit()end;OS.Emit("NETWORKS_CHANGED")end
TryJ=function()
 if Tm()or not On()then ClrLJ();return 0,"disabled"end
 ChkFac(true);local cn=ChN();if cn==""then pJ=true;return 0,"no_faction"end
 if Fn(OS.CancelPendingLeave)then OS.CancelPendingLeave(cn)end
 local cid=OS.GetChannelIdByName(cn);if cid>0 then ClrLJ();ClrRef();lSt=true;return cid end
 local ref,rsn=IsRef();if ref then return 0,rsn end
 if lDf or(not lSt and not LoginRdy())then pJ=true;if not lDf then ArmLF()end;return 0,"login_deferred"end
 if JoinBlk()then pJ=true;return 0,"restricted"end
 local j,je=OS.JoinChan(cn)
 if j and j>0 then ClrLJ();ClrRef();lSt=true;HideCh(cn);return j end
 if je=="channel_cap"then MarkCap();return 0,"channel_cap"end
 pJ=true;return 0
end
local function Enc(kind,fields)
 local p={kind,tostring(OS.PROTO)};for i=1,#fields do p[i+2]=San(fields[i],64)end
 local msg=table.concat(p,"~")
 if#msg>250 and kind=="D"and p[13]and p[13]~=""then local ex,nL=#msg-250,#p[13];p[13]=(ex>=nL)and""or OS.TruncUtf8(p[13],nL-ex);msg=table.concat(p,"~")end
 return#msg>250 and OS.TruncUtf8(msg,250)or msg
end
local function SendCh(kind,fields)
 if not On()then return false end
 if Tm()then return true,"test_mode"end
 local cid,err=TryJ();if cid<=0 then return false,err end
 local ok,e=OS.ChannelOutbox.Enqueue(Native.prefix,kind,Enc(kind,fields),"CHANNEL",cid,ChN(),Native.id)
 if ok then st.tx=st.tx+1 end;return ok,e
end
local function SendWh(target,kind,fields)
 if not On()then return false,"disabled"end
 if Tm()then return true,"test_mode"end
 local c=Clean(target);if c==""then return false,"target"end
 if c:find("-",1,true)and Fn(OS.CompactTarget)then local ct=OS.CompactTarget(c);if ct~=""then c=ct end end
 local ok,err=OS.SendAddonMsg(Native.prefix,Enc(kind,fields),"WHISPER",c)
 if ok then st.tx=st.tx+1 end;return ok,err
end
function Native:Init(h)host=h;OS.RegisterPrefix(Native.prefix)end
function Native:SetEnabled(on)
 if on then
  OS.RegisterPrefix(Native.prefix);ClrRef();ChkFac(true)
  local cn=ChN();if Fn(OS.CancelPendingLeave)then OS.CancelPendingLeave(cn~=""and cn or"opensummon*")end
  if not Tm()and TryJ()>0 then self:Ping()end
 else
  ClrLJ();pQR=ClrT(pQR);Native.ResetReachProofs()
  local cn=ChN();if cn~=""and not Tm()and Fn(OS.LeaveChan)and OS.GetChannelIdByName(cn)>0 then OS.LeaveChan(cn)end
 end
end
local function ShFields(sh)
 sh=type(sh)=="table"and sh or{}
 local mID,sx,sy=floor(Num(sh.mapID,0)),Num(sh.x,0),Num(sh.y,0)
 if mID<=0 and sh.mapID==nil and OS.Places and Fn(OS.Places.Coords)then mID,sx,sy=OS.Places.Coords()end
 local fM,fX,fY="","",""
 if mID>0 then fM,fX,fY=tostring(mID),tostring(floor(sx*1000+0.5)),tostring(floor(sy*1000+0.5))end
 local rs,sn,cls,lvl=Str(sh.state,"open"):lower(),OptNum(sh.seats),OS.PlayerClassAndLevel()
 local wl=cls=="WARLOCK"and lvl>=20
 local rm=San(sh.realm or OS.PlayerRealm(),32)
 if rm==""and Fn(OS.DetectRuleset)then rm=San(OS.DetectRuleset(),16)end
 local rc=Fn(OS.RulesetCode)and OS.RulesetCode()or""
 local sid=Fn(OS.ServerId)and OS.ServerId()or nil
 local tg=(sid and rc~="")and(rc..sid)or(sid and("@"..sid)or"")
 return{
  sh.dest or"",fM,fX,fY,max(0,floor(Num(sh.price,0))),VS[rs]and rs or"paused",
  sn~=nil and tostring(max(0,floor(sn)))or"",max(0,floor(Num(sh.queue,0))),
  sh.faction or Fac(),OS.VERSION,sh.note or"","",
  rm,(sh.quickRide==true and wl)and"1"or"",wl and("WL:"..lvl)or"",tg,
 }
end
function Native:BroadcastShift(sh)local ok,s=SendCh("D",ShFields(sh));if ok and(s=="test_mode"or(type(s)=="number"and s>0))then lBc=Now()end;return ok,s end
function Native:CloseShift(sh)pQR,lQP=ClrT(pQR),{};return SendCh("X",{sh and sh.dest or""})end
function Native:BroadcastBounty(place,copper,minsLeft)
 if not On()then return false,"disabled"end
 if Tm()then return true,"test_mode"end
 local fac,cp=Fac(),San(place,32)
 if fac~="A"and fac~="H"then return false,"no_faction"end
 if cp==""then return false,"invalid_place"end
 return SendCh("W",{cp,tostring(min(BMAX,max(0,floor(Num(copper,0))))),fac,tostring(max(1,min(60,floor(Num(minsLeft,30)))))})
end
function Native:Ping()local f=Fac();if f==""then return false,"no_faction"end;return SendCh("Q",{f,OS.VERSION})end
function Native:SendRequest(t,req)return SendWh(t,"R",{req.id,req.dest or"",req.price or 0,req.note or"",OS.VERSION,req.isQuickRide and"qr"or""})end
function Native:SendAccept(t,id,p,eta)return SendWh(t,"A",{id,p or 0,eta or 0})end
function Native:SendDecline(t,id,r)if id then lQP[Str(id,"")]=nil end;return SendWh(t,"N",{id,r or"busy"})end
function Native:SendCancel(t,id)if id then lQP[Str(id,"")]=nil end;return SendWh(t,"C",{id})end
function Native:SendQueuePos(t,reqId,pos,eta,force)
 local id,p=Str(reqId,""),floor(Num(pos,0))
 if not force and id~=""and lQP[id]==p then return true end
 local ok,err=SendWh(t,"P",{reqId,p,floor(Num(eta,0))})
 if ok and id~=""then if lQP[id]==nil then local n=0;for _ in pairs(lQP)do n=n+1 end;if n>=50 then lQP={}end end;lQP[id]=p end
 return ok,err
end
function Native:SendStage(t,id,stage,payee,crew)
 local s,f=Str(stage,"invited"):lower(),{id,nil};f[2]=s
 if s=="done"and id then lQP[Str(id,"")]=nil end
 if payee or(type(crew)=="table"and#crew>0)then
  f[3]=San(payee or"",64);if type(crew)=="table"then for i=1,min(6,#crew)do f[3+i]=San(crew[i],64)end end
 end
 return SendWh(t,"S",f)
end
function Native:SendLanded(t,id)return SendWh(t,"L",{id})end
function Native:SendSummonAccepted(t,id)return SendWh(t,"Y",{id})end
function Native:Stats()return{rx=st.rx,tx=st.tx,dropped=st.dropped,seen=host and host.GetSightingCount(Native.id)or 0}end
function Native.ReachFacts()
 local cn,ref,rsn=ChN(),IsRef()
 return{enabled=On(),channel=cn,joined=(cn~=""and OS.GetChannelIdByName(cn)>0)and true or false,lastOwnEchoAt=eAt,lastOtherHeardAt=oAt,refusedReason=ref and rsn or nil,refusedUntil=ref and rTil or 0,channelCapHit=cap and true or false,loginDeferred=lDf and true or false,loginSettled=lSt and true or false}
end
local function TouchR(isS)
 local now=Now()
 local stale=isS and(eAt<=0 or(now-eAt)>600)or(not isS and(oAt<=0 or(now-oAt)>300))
 if isS then eAt=now else oAt=now end;if stale then OS.Emit("NETWORKS_CHANGED")end
end
local function EmitR(ev)st.rx=st.rx+1;host.OnRideEvent(Native.id,ev)end
local function Prc(s)local r=type(s)=="string"and(s:match("^%s*(.-)%s*$")or"")or"";return(r~=""and r:find("^%d+$")~=nil)and OptNum(r)or nil end
function Native.HandleMessage(message,dist,sender,chanName)
 if not On()then return end
 ChkFac();if IsSec(message)then Drp();return end
 local msg=Str(message,"");if msg==""or#msg>255 then if msg~=""then Drp()end;return end
 local p=OS.Split(msg,"~");local kind,proto=p[1],Num(p[2],0)
 if not kind or proto~=OS.PROTO then Drp();return end
 local rawS=OS.FullName(sender);local who,ch=Clean(rawS),Str(dist,""):upper()
 if who==""then Drp();return end
 local isB=(kind=="D"or kind=="X"or kind=="Q"or kind=="W")
 if(isB and ch~="CHANNEL"and ch~="WHISPER")or(not isB and ch~="WHISPER")then Drp();return end
 local myF=Fac()
 if ch=="CHANNEL"then
  if chanName==nil or IsSec(chanName)then Drp();return end
  local cs,exp=ClnCh(chanName),ChN():lower();if cs==""or exp==""or cs~=exp then Drp();return end
 end
 local isS=OS.IsSelf(rawS)
 if ch=="WHISPER"and not isS and Fn(OS.ClearOtherRuleset)then OS.ClearOtherRuleset(who)end
 if kind=="D"then
  local fac=Str(p[11],""):upper():sub(1,1)
  if(fac~="H"and fac~="A")or myF==""or fac~=myF then Drp();return end
  local dest,price=San(p[3]or"",64),Prc(p[7])
  if dest==""or price==nil or price<0 or price>999999999 then Drp();return end
  local rxTag=Str(p[18],"")
  if not isS then
   if rxTag~=""and Fn(OS.NoteServerClaim)then OS.NoteServerClaim(Key(rawS),rxTag)end
   local myC=Fn(OS.RulesetCode)and OS.RulesetCode()or""
   local rxRs=Fn(OS.ParseRuleset)and OS.ParseRuleset(p[15])or""
   local rxC=(rxRs~=""and Fn(OS.RulesetCode))and OS.RulesetCode(rxRs)or""
   if rxC==""and rxTag:match("^[A-Ja-j]%d+$")then rxC=rxTag:sub(1,1):upper()end
   local sameS=rxTag~=""and Fn(OS.SameServerClaim)and OS.SameServerClaim(rxTag)
   if myC~=""and rxC~=""and rxC~=myC and not sameS then if Fn(OS.NoteOtherRuleset)then OS.NoteOtherRuleset(who)end;Drp();return end
   if(myC~=""and rxC==myC)or sameS then if Fn(OS.ClearOtherRuleset)then OS.ClearOtherRuleset(who)end end
  end
  if ch=="CHANNEL"and(isS or not Blk(rawS,"driver"))then TouchR(isS)end
  st.rx=st.rx+1
  local mID=(p[4]and p[4]~="")and floor(Num(p[4],0))or 0
  local x=(mID>0 and p[5]and p[5]~="")and(Num(p[5],0)/1000)or 0
  local y=(mID>0 and p[6]and p[6]~="")and(Num(p[6],0)/1000)or 0
  local rs,sn=Str(p[8],""):lower(),(p[9]and p[9]~="")and OptNum(p[9])or nil
  local ls=type(p[17])=="string"and p[17]:match("^WL:(%d+)$")or nil
  local wl=ls and floor(Num(ls,0))or nil;if wl and wl<=0 then wl=nil end
  host.ReportDriver(Native.id,{
   name=who,rawName=rawS,dest=dest,destWire=dest,mapID=mID,x=x,y=y,price=price,
   state=VS[rs]and rs or"paused",seats=sn~=nil and max(0,floor(sn))or nil,queue=Num(p[10],0),faction=fac,note=p[13]or"",
   quickRide=(rs=="open"and p[16]=="1"and wl~=nil and wl>=20),driverClass=wl and"WARLOCK"or"",driverLevel=wl or 0,readOnly=false,
  })
 elseif kind=="X"then st.rx=st.rx+1;host.RemoveDriver(Native.id,who)
 elseif kind=="W"then
  local fac=Str(p[5],""):upper():sub(1,1)
  if(fac~="H"and fac~="A")or myF==""or fac~=myF then Drp();return end
  local pl,rc=San(p[3]or"",32),OptNum(p[4])
  if pl==""or rc==nil or rc<0 or rc>BMAX or(not isS and Blk(rawS,"rider"))then Drp();return end
  if ch=="CHANNEL"then TouchR(isS)end;if isS then return end;st.rx=st.rx+1
 elseif kind=="Q"then
  local qf=Str(p[3],""):upper():sub(1,1)
  if(qf~=""and(myF==""or qf~=myF))or(not isS and Blk(rawS,"rider"))then Drp();return end
  if ch=="CHANNEL"then TouchR(isS)end;st.rx=st.rx+1
  if Tm()or not Bcast()or isS then return end
  if ch=="WHISPER"then
   if OS.Driver.NoteRiderAsk then OS.Driver.NoteRiderAsk()end
   local wk,nowT=Key(who),Now()
   for k,ts in pairs(wQA)do if(nowT-ts)>=60 then wQA[k]=nil end end
   if wk~=""and(nowT-(wQA[wk]or-999))>=10 and(nowT-gWQ)>=2 then
    if SendWh(rawS,"D",ShFields(OS.Driver.GetShift()))then wQA[wk],gWQ=nowT,nowT end
   end
  elseif(Now()-lBc)>=QQ and not pQR then
   pQR=After(0.5+math.random()*2.5,function()pQR=nil;if On()and Bcast()and(Now()-lBc)>=QQ then Native:BroadcastShift(OS.Driver.GetShift())end end)
  end
 elseif ch=="WHISPER"then
  local id=p[3];if not IsRid(id)then Drp();return end
  if kind=="R"then st.rx=st.rx+1;host.OnIncomingRequest(Native.id,{id=id,rider=who,rawRider=rawS,dest=p[4]or"",price=Num(p[5],0),note=p[6]or"",version=p[7]or"",isQuickRide=(p[8]=="qr")})
  elseif kind=="A"then EmitR({kind="A",id=id,from=who,price=Prc(p[4]),eta=Num(p[5],0)})
  elseif kind=="N"then local r=San(p[4]or"",32);EmitR({kind="N",id=id,from=who,reason=r~=""and r or"busy"})
  elseif kind=="C"then lQP[id]=nil;EmitR({kind="C",id=id,from=who})
  elseif kind=="P"then EmitR({kind="P",id=id,from=who,pos=Num(p[4],0),eta=Num(p[5],0)})
  elseif kind=="S"then
   local p5,crew=p[5]and Clean(p[5])or"",{}
   for i=6,11 do if p[i]and p[i]~=""then local cn=Clean(p[i]);if cn~=""then crew[#crew+1]=cn end end end
   EmitR({kind="S",id=id,from=who,stage=p[4]or"",payee=p5~=""and p5 or nil,crew=#crew>0 and crew or nil})
  elseif kind=="L"or kind=="Y"then EmitR({kind=kind,id=id,from=who})
  elseif kind=="T"then return
  else Drp()end
 end
end
RegEv("CHAT_MSG_ADDON",function(_,pfx,msg,dist,snd,_,_,lid,chN)if not Tm()and Str(pfx,"")==Native.prefix then Native.HandleMessage(msg,dist,snd,OS.ResolveAddonChan(lid,chN))end end)
local function RetryJ()
 if Tm()or not On()then return end
 ChkFac()
 if lDf then if LoginRdy()and not tLS then tLS=After(2,function()tLS=nil;FinLJ()end)end;return end
 if pJ and TryJ()>0 then OS.Emit("NETWORKS_CHANGED")end
end
local function HidePw()if not OS.InCombat()and Fn(StaticPopup_Hide)then pcall(StaticPopup_Hide,"CHAT_CHANNEL_PASSWORD")end end
RegEv("CHANNEL_PASSWORD_REQUEST",function(_,chN)
 if Tm()or not On()then return end
 local exp=ChN():lower();if exp==""or ClnCh(chN)~=exp then return end
 HidePw();rRsn,rTil="CHANNEL_PASSWORD_REQUEST",Now()+600;OS.Emit("NETWORKS_CHANGED")
end)
RegEv("CHAT_MSG_CHANNEL_NOTICE",function(_,ntR,_,_,chS,_,_,_,_,chB)
 if Tm()or not On()then return end
 local nt=Str(ntR,""):upper();local rw=REF[nt]
 if not rw and nt~="YOU_JOINED"and nt~="YOU_CHANGED"and nt~="YOU_LEFT"then return end
 local cn,exp=ClnCh(Str(chB,"")~=""and chB or chS),ChN():lower()
 if nt=="YOU_LEFT"and cap then ClrRef();pJ=true;RetryJ()end
 if(nt=="YOU_JOINED"or nt=="YOU_CHANGED")and(lDf or pJ)and cn~=exp then RetryJ()end
 if exp==""or cn~=exp then return end
 if rw then
  if nt=="WRONG_PASSWORD"or nt=="CHANNEL_PASSWORD_REQUEST"then HidePw()end
  local cs=Fn(OS.GetChannelSlotStats)and OS.GetChannelSlotStats()or nil
  if nt=="CHANNEL_FULL"and cs and cs.full then MarkCap()else rRsn,rTil=nt,Now()+rw;if nt=="THROTTLED"then pJ=true end;OS.Emit("NETWORKS_CHANGED")end
  return
 end
 if nt=="YOU_JOINED"or nt=="YOU_CHANGED"then
  ClrLJ();ClrRef();lSt=true;HideCh(ChN());if nt=="YOU_JOINED"then Native:Ping();if Bcast()then Native:BroadcastShift(OS.Driver.GetShift())end end
 elseif nt=="YOU_LEFT"then
  if Fn(OS.WasRecentOwnLeave)and OS.WasRecentOwnLeave(cn,2)then
   if OS.GetChannelIdByName(ChN())<=0 then Native.ResetReachProofs();TryJ()end
   OS.Emit("NETWORKS_CHANGED");return
  end
  Native.ResetReachProofs()
 end
 OS.Emit("NETWORKS_CHANGED")
end)
RegEv("CHAT_MSG_SYSTEM",function(_,msg)
 if not host or Tm()or not On()or IsSec(msg)then return end
 local s=Str(msg,"");if s==""then return end
 if Fn(OS.IsChannelCapMessage)and OS.IsChannelCapMessage(s)then
  local cn=ChN();if cn==""or OS.GetChannelIdByName(cn)<=0 then MarkCap()elseif Fn(OS.NoteChannelCapHit)then OS.NoteChannelCapHit();OS.Emit("NETWORKS_CHANGED")end;return
 end
 local miss=Fn(OS.MatchPlayerNotFound)and OS.MatchPlayerNotFound(s)or nil
 if miss then host.RemoveDriver(Native.id,miss);OS.Emit("DRIVER_UNREACHABLE",miss)end
end)
for _,ev in ipairs({"PLAYER_REGEN_ENABLED","ZONE_CHANGED_NEW_AREA","PLAYER_ENTERING_WORLD","ADDON_RESTRICTION_STATE_CHANGED"})do RegEv(ev,RetryJ)end
RegEv("PLAYER_LOGIN",function()
 if Tm()or not On()then return end
 ChkFac(true);local cn=ChN();if cn==""then pJ=true;return end
 if OS.GetChannelIdByName(cn)>0 then lSt=true;HideCh(cn);if not JoinBlk()then Native:Ping()end
 elseif LoginRdy()then lSt=true;TryJ()
 else pJ=true;ArmLF()end
end)
OS.AdapterHost.Register(Native)