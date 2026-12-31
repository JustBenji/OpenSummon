local _,OS=...
local type,pairs,ipairs,pcall,tostring,tonumber=type,pairs,ipairs,pcall,tostring,tonumber
local floor,max,min,tcat=math.floor,math.max,math.min,table.concat
local Str,Num,IsSec=OS.Str,OS.Num,OS.IsSecret
local Key,Clean,FullName,Now,Fac,After=OS.Key,OS.CleanName,OS.FullName,OS.Now,OS.PlayerFaction,OS.After
local CW={"Ride","Lift","Road","Trip","Fare","Route","Wheel","Lane","Mile","Path","Hop","Way"}
local REFS={
WRONG_PASSWORD=1,CHANNEL_PASSWORD_REQUEST=1,NOT_ALLOWED_IN_CHANNEL=1,
BANNED=1,CHANNEL_FULL=1,THROTTLED=1,INVALID_NAME=1,MUTED=1,NO_CHAT_PERMISSION=1,
}
local WSCAN={a=false,p={},x={},l={},s={},b={},t={}}
OS._wuberScan=WSCAN
local function ScT(lw)return(WSCAN.a and WSCAN.x[lw]~=nil)or(WSCAN.l[lw]~=nil and Now()<WSCAN.l[lw])end
local function IsFn(v)return type(v)=="function"end
local function IsTbl(v)return type(v)=="table"end
local function IsStr(v)return type(v)=="string"end
local function IsT()return OS.IsTestMode()end
local function CT(t)if t then t.Cancel()end return nil end
local function Ci(n)return OS.GetChannelIdByName(n)end
local function HdC(n)if n and n~=""then OS.HideAddonChannel(n)end end
local HdP,IsCB,ScCL=OS.HidePwd,OS.IsChanBlocked,OS.ScanChanList
local function StCP(n)return(n~=nil and not IsSec(n))and(Str(n,""):gsub("^%d+%.%s*",""):match("^%s*(.-)%s*$")or"")or""end
local function NtCh(cS,cB)
if IsSec(cB)and IsSec(cS)then return""end
local c=Str(cB,"");if c==""then c=StCP(cS)end
return c:match("^%s*(.-)%s*$")or""
end
function OS.CreateWuberCompatBridge(cfg)
local ceil,sort,trem,tins=math.ceil,table.sort,table.remove,table.insert
local OptN,San,Ep,PNm=OS.OptNum,OS.Sanitize,OS.Epoch,OS.PlayerName
local CWI={};for i=1,#CW do CWI[CW[i]:lower()]=i end
local JG,QQ,BM,OD0,STTL=4,15,500000,1793491200,180
local VST={open=true,busy=true,paused=true,offline=true}
local MP,UH=cfg.minPrice or 0,cfg.useHelper==true
local function IsBl(w,r)return OS.Block and OS.Block.IsBlocked(w,r)end
local function IsBc()
if not(OS.Driver and OS.Driver.IsBroadcasting and OS.Driver.IsBroadcasting())then return false end
if MP<=0 then return true end
local sh=OS.Driver.GetShift and OS.Driver.GetShift()
return IsTbl(sh)and floor(Num(sh.price,0))>=MP
end
local function EmN()OS.Emit("NETWORKS_CHANGED")end
local function SDsc(a,b)return a.ts>b.ts end
local function StDb()OS.EnsureDB();return OS.db.stats end
local function IncS(k)local d=StDb();d[k]=(d[k]or 0)+1 end
local function IncV(v,k)if v and v~=""and v~="0"then IncS(k)end end
local function SrvT()
local t=Ep()
if IsFn(GetServerTime)then
local ok,st=pcall(GetServerTime)
if ok and not IsSec(st)and type(st)=="number"and st>0 and st==st then t=st end
end
return floor(t)
end
local function SrvS()return max(1,SrvT()-OD0)end
local function OkId(id)return IsStr(id)and#id==6 and id:match("^[A-Za-z][A-Za-z][A-Za-z][A-Za-z][A-Za-z][A-Za-z]$")~=nil end
local function LkCI(t,k)
if not IsTbl(t)or not IsStr(k)or k==""then return nil end
if t[k]~=nil then return t[k]end
local up=k:upper();if t[up]~=nil then return t[up]end
local lw=k:lower()
for ek,v in pairs(t)do if IsStr(ek)and ek:lower()==lw then return v end end
return nil
end
local function Enc(kd,f)
local p,mx={kd,tostring(OS.PROTO)},(kd=="S")and 64 or 48
for i=1,#f do p[i+2]=San(f[i],mx)end
local m=tcat(p,"~")
if#m>250 and kd=="D"then
for _,ix in ipairs({25,17,3})do
if#m<=250 then break end
local c=p[ix]
if c and c~=""then local ex=#m-250;p[ix]=(ex>=#c)and""or OS.TruncUtf8(c,#c-ex);m=tcat(p,"~")end
end
end
return(#m>250)and OS.TruncUtf8(m,250)or m
end
local function Prc(v)local rp=IsStr(v)and(v:match("^%s*(.-)%s*$")or"")or"";return(rp~=""and rp:find("^%d+$")~=nil)and OptN(rp)or nil end
local CP,CL,LEG,ADN=cfg.chanPrefix,cfg.chanPrefix:lower(),cfg.legacyChan,cfg.addonName
local LK,KK,OK=cfg.liveDbKey,cfg.knownDbKey,cfg.orderDbKey
local RFK=cfg.refusedDbKey or(cfg.id.."RefusedChannels")
local PID,PRI=cfg.peerBridgeId,cfg.isPrimaryWhisperOwner==true
local B={id=cfg.id,label=cfg.label,prefix=cfg.prefix or"WUBER",enabledDefault=true,readOnly=false,stats={rx=0,tx=0,dropped=0}}
local H,ST=nil,B.stats
local S={
wIdx=1,wLim=48,ordN=0,nJn=0,sOrd=0,sJA=0,oEc=0,oAt=0,
lWd=-1,lWR=-15,lBc=-QQ,lSX=-999,gWQ=-999,lWr=0,vPr=0,mPr=0,
lDone=false,dwN=0,hdN=0,ofN=0,vcN=0,
nU=0,nD=-15,nB=false,nV=false,nPV=false,nSw=0,lA=0,lDu=0,lN=0,lOneAt=0,sLk=0,lLv=false,eA=0,eM=0,nC=0,lEnd=-999,rU=0,
skip={},hSkip={},skN={},pRf={},rec={},qPos={},vcs={},qPr={},ord={},dWire={},
heard={},gsp={},off={},wdDrv={},wdSent={},wdQ={},whQ={},
lAt={},cS={},cR={},
}
local M={}
local function Enb()return H and H.IsEnabled(B.id)end
local function IsLk()return S.lock and S.ch and Ci(S.ch)>0 end
local function Drp()ST.dropped=ST.dropped+1 end
local function IsWL()
local fn=(IsTbl(C_AddOns)and IsFn(C_AddOns.IsAddOnLoaded)and C_AddOns.IsAddOnLoaded)or(IsFn(IsAddOnLoaded)and IsAddOnLoaded)
if not fn then return false end
local ok,v=pcall(fn,ADN)
return(ok and not IsSec(v)and v)and true or false
end
B.IsConflictLoaded=IsWL
local function LvOld(o,nl)if o and o:lower()~=nl and not IsWL()then OS.LeaveChan(o)end end
function B.ResetReachProofs()S.oEc,S.oAt=0,0 end
local function NxOr()
local sd,sq=StDb(),SrvS()
local cp=sq+120
S.sOrd=min(cp,max(min(cp,S.sOrd),min(cp,floor(Num(sd[OK],0))),sq-1)+1)
sd[OK]=S.sOrd
return S.sOrd
end
local function AccO(sk,ro,isX)
local ord=OptN(ro);if ord==nil or ord<=0 then return true end
ord=floor(ord);local sq,nw=SrvS(),Now()
if ord>sq+86400 then return false end
local pv=S.ord[sk]
if pv and pv.ahead and(nw-pv.ts)>120 then S.ord[sk],pv,S.ordN=nil,nil,max(0,S.ordN-1)end
if pv then
if ord<pv.ord or(ord==pv.ord and pv.isX and not isX)then return false end
else
if S.ordN>=200 then
local kp,oK,oT=0,nil,nil
for k,v in pairs(S.ord)do
if(nw-v.ts)>(v.ahead and 120 or 900)then S.ord[k]=nil
else kp=kp+1;if not oT or v.ts<oT then oT,oK=v.ts,k end end
end
if kp>=200 and oK then S.ord[oK],kp=nil,kp-1 end
S.ordN=kp
end
S.ordN=S.ordN+1
end
S.ord[sk]={ord=ord,ts=nw,isX=isX and true or false,ahead=ord>(sq+120)};return true
end
local function IsSk(lw)local e=S.skip[lw];if not e then return false end;if Now()>e then S.skip[lw],S.hSkip[lw]=nil,nil;return false end;return true end
local function CRs()return OS.DetectRuleset()or""end
local function RsC(rs)return OS.RulesetCode(rs)or""end
B.RulesetCode=RsC
local function SlN(idx,fac)
if type(idx)~="number"or idx<1 or idx>400 then return nil end
local f=fac or Fac();if f~="A"and f~="H"then return nil end
local r=floor((idx-1)/12)+1;if r>34 then return nil end
return CP..CW[((idx-1)%12)+1]..f..(r==1 and""or tostring(r))
end
local function FnS(nm)
local f=Fac();if f~="A"and f~="H"then return nil end
local w,fc,suf=Str(nm,""):lower():match("^"..CL.."([a-z]+)([ha])(%d*)$")
local wi=(w and fc==f:lower())and CWI[w]or nil
local r=wi and((suf=="")and 1 or tonumber(suf))or nil
if not r or r<1 or r>34 or(suf~=""and r<2)then return nil end
local idx=(r-1)*12+wi
return(idx>=1 and idx<=400)and idx or nil
end
local function ExpL(s)if type(s)=="number"and s>S.wLim and s<=400 then S.wLim=min(400,ceil(s/12)*12)end end
local function FnJS(cS)
local bI,bN=nil,nil
ScCL(function(cid,nm,dis)
if not dis and type(cid)=="number"and cid>0 then
local ix=FnS(nm);local lw=nm and nm:lower()or""
if ix and(not cS or(not IsSk(lw)and not M.ir(lw)))and(not bI or ix<bI)then bI,bN=ix,SlN(ix)end
end
end)
if bI then ExpL(bI);return bI,bN end
for i=1,S.wLim do
local nm=SlN(i);local lw=nm and nm:lower()or""
if nm and(not cS or(not IsSk(lw)and not M.ir(lw)))and Ci(nm)>0 then return i,nm end
end
return nil,nil
end
local function ClrNx()
S.tNx,S.tNxC,S.tNC=CT(S.tNx),CT(S.tNxC),CT(S.tNC)
S.nx,S.nS,S.nP,S.nPS,S.nU,S.nB,S.nC,S.nV,S.nPV=nil,nil,nil,nil,0,false,0,false,false
end
local function LvOt(kL)
if IsWL()or not IsFn(OS.LeaveChan)then return false end
local lft=false
if S.ch and S.ch:lower()~=kL and Ci(S.ch)>0 and OS.LeaveChan(S.ch)then lft=true end
if S.nx and S.nx:lower()~=kL then if Ci(S.nx)>0 and OS.LeaveChan(S.nx)then lft=true end;ClrNx()end
ScCL(function(_,nm)if nm:lower()~=kL and FnS(nm)and not(B.id=="wuber"and WSCAN.a and WSCAN.x[nm:lower()])and OS.LeaveChan(nm)then lft=true end end)
return lft
end
local function StpT(all)
S.tWk,S.tEc,S.tPJ,S.tCf,S.tWp=CT(S.tWk),CT(S.tEc),CT(S.tPJ),CT(S.tCf),CT(S.tWp)
S.tNx,S.tNxC,S.tLook,S.tLE,S.tVE,S.tNC=CT(S.tNx),CT(S.tNxC),CT(S.tLook),CT(S.tLE),CT(S.tVE),CT(S.tNC)
if all then S.tQ,S.tWd,S.tLog=CT(S.tQ),CT(S.tWd),CT(S.tLog)end
end
local function MkCp()
S.cap=true
OS.NoteChannelCapHit()
StpT(false)
S.pJn,S.pLv,S.aCf,S.man=nil,nil,nil,(S.ch==nil)
EmN()
end
local TrJC,ArmE,AdvS,JnPg
local function MkCf()
StpT(false)
S.ch,S.slot,S.lock,S.pJn,S.pLv,S.aCf,S.man,S.wCf=nil,nil,false,nil,nil,nil,true,true
S.lC,S.lS,S.lF,S.lA,S.eM=nil,nil,nil,0,0
ClrNx();B.ResetReachProofs();EmN()
end
local function WubBlk()if not IsWL()then return false end;if not S.wCf then MkCf()else StpT(false)end;return true end
local function PutC(t,nk,k,v,ttl,isE,now)
if t[k]==nil then
local n=(S[nk]or 0)+1
if n>=250 then
local c,oK,oT=0,nil,nil
for ek,ev in pairs(t)do
local ts=nk=="dwN"and S.heard[ek]or(isE and ev or(IsTbl(ev)and ev.ts or ev))
if type(ts)~="number"or(isE and now>=ts)or(not isE and(now<ts or(now-ts)>ttl))then t[ek]=nil
else c=c+1;if not oT or ts<oT then oT,oK=ts,ek end end
end
if c>=250 and oK then t[oK],c=nil,c-1 end
n=c+1
end
S[nk]=n
end
t[k]=v
end
local function PrnM(now)
if(now-S.mPr)<60 and now>=S.mPr then return end
S.mPr=now;local oc,hc,vc,dc=0,0,0,0
for k,e in pairs(S.off)do if now>=e then S.off[k]=nil else oc=oc+1 end end
for k,t in pairs(S.wdDrv)do if(now-t)>=60 then S.wdDrv[k]=nil end end
for k,t in pairs(S.heard)do if(now-t)>3600 then S.heard[k]=nil else hc=hc+1 end end
for k,v in pairs(S.ord)do if(now-v.ts)>(v.ahead and 120 or 900)then S.ord[k],S.ordN=nil,max(0,S.ordN-1)end end
for k,v in pairs(S.vcs)do if(now-v.ts)>600 then S.vcs[k]=nil else vc=vc+1 end end
for k in pairs(S.dWire)do local ht=S.heard[k];if not ht or(now-ht)>900 then S.dWire[k]=nil else dc=dc+1 end end
S.ofN,S.hdN,S.vcN,S.dwN=oc,hc,vc,dc
end
local function RstW()
S.wIdx,S.wLim,S.wInit,S.wWrap,S.sJA,S.ordN,S.vcN=1,48,false,false,0,0,0
S.ch,S.slot,S.lastCh,S.pSl,S.vSlot,S.pJn,S.pLv,S.aCf=nil,nil,nil,nil,nil,nil,nil,nil
S.lock,S.man,S.wCf,S.rSav,S.rEx,S.silent,S.defW,S.pEcho,S.pWalk=false,false,IsWL(),false,false,false,false,false,false
S.nD,S.nSw,S.lC,S.lS,S.lF,S.lA,S.lDu,S.lN,S.lOneAt,S.sLk,S.lLv,S.eA,S.eM,S.rU=-15,0,nil,nil,nil,0,0,0,0,0,false,0,0,0
S.skip,S.hSkip,S.skN,S.pRf,S.rec,S.vcs,S.qPr,S.ord,S.lAt,S.cS,S.cR={},{},{},{},{},{},{},{},{},{},{}
ClrNx();StpT(false)
end
local function ChkF(noR)
local f=Fac()
if S.wFac~=f then
local had=(S.wFac~=nil and S.wFac~="");S.wFac=f
if had then
local oC,oN,oL=S.ch,S.nx,S.lC;RstW();B.ResetReachProofs()
S.bcast,S.cap,S.dWire,S.heard,S.gsp,S.off,S.wdDrv,S.wdQ,S.whd=false,false,{},{},{},{},{},{},false
S.dwN,S.hdN,S.ofN,S.vcN,S.lWr,S.vPr,S.mPr,S.tWd=0,0,0,0,0,0,0,CT(S.tWd)
if not IsT()and not IsWL()then
if oC then OS.LeaveChan(oC)end
if oN and oN~=oC then OS.LeaveChan(oN)end
if oL and oL~=oC and oL~=oN then OS.LeaveChan(oL)end
end
if H and IsFn(H.ClearAdapterSightings)then H.ClearAdapterSightings(B.id)end
EmN()
if not noR and not IsT()and Enb()and f~=""and not WubBlk()and not S.inLoad then JnPg()end
end
end
end
local function WKey()local f=Fac();if f~="A"and f~="H"then return nil end;local rs=CRs();return(rs~=""and rs or"auto").."|"..f end
local function RdHF()
if not UH then return nil,nil end
local rt=_G.WuberHelperData
if IsSec(rt)or not IsTbl(rt)then return nil,nil end
local f,rs=Fac(),CRs();if f==""or rs==""then return rt,nil end
local ch=not IsSec(rt.channels)and IsTbl(rt.channels)and rt.channels or nil
local byR=ch and LkCI(ch,rs)or nil
local byF=IsTbl(byR)and(byR[f]or byR[f=="A"and"Alliance"or"Horde"])or nil
return rt,IsTbl(byF)and byF or nil
end
local function RdHH()
local rt,byF=RdHF()
if not byF or IsSec(byF.live)then return nil,0 end
local lv=byF.live
local hn=IsTbl(lv)and(lv.channel or lv.name)or(IsStr(lv)and lv)or(type(lv)=="number"and SlN(floor(Num(lv,0))))or nil
local tsR=(IsTbl(lv)and(lv.made or lv.ts or lv.updatedAt))or byF.made or byF.ts or byF.updatedAt or(rt and(rt.made or rt.ts or rt.updatedAt))
local nowE,tsN=Ep(),tsR~=nil and Num(tsR,0)or 0
if tsR~=nil and not(tsN>0 and tsN<=(nowE+300)and(nowE-tsN)<=21600)then return nil,0 end
local idx=FnS(hn);local nm=idx and SlN(idx)or nil
local lw=nm and nm:lower()or""
if idx and nm and not IsSk(lw)and not M.ir(lw)and not OS.IsChannelDisabled(nm)then ExpL(idx);return idx,tsN end
return nil,0
end
function M.rf()
local wk=WKey();if not wk then return nil end
local sd,nw=StDb(),SrvT()
if not IsTbl(sd[RFK])then sd[RFK]={}end
if not IsTbl(sd[RFK][wk])then sd[RFK][wk]={}end
local t=sd[RFK][wk]
for k,ts in pairs(t)do if type(ts)~="number"or ts<=0 or ts>(nw+300)or(nw-ts)>21600 then t[k]=nil end end
return t
end
function M.rc(drv)
local t=M.rf();if not t then return false end
local nw,st,any=Now(),SrvT(),false
for lw,ts in pairs(t)do
local lf=21600-(st-ts)
if lf>0 and(drv or FnS(lw)~=1)then
any=true
if not S.rec[lw]then S.rec[lw]=true;local ex=nw+min(lf,1800);if not S.skip[lw]or S.skip[lw]<ex then S.skip[lw],S.hSkip[lw]=ex,"refused"end end
end
end
return any
end
function M.ir(lw)if lw==""then return false end;M.rc(IsBc());return IsSk(lw)and S.hSkip[lw]=="refused"end
function M.hk(lw)if lw==""then return false end;local t=M.rf();return t~=nil and t[lw]~=nil end
function M.sr(lw)local t=lw~=""and M.rf()or nil;if t then t[lw]=SrvT()end end
function M.cl(lw)if lw~=""then local t=M.rf();if t then t[lw]=nil end;S.pRf[lw],S.rec[lw]=nil,nil end end
function M.cp()
if not next(S.pRf)then return end
local cL=S.ch and S.ch:lower()or""
for lw in pairs(S.pRf)do if lw~=cL then M.sr(lw)end end
S.pRf={}
end
function M.lq()return S.inLoad or(S.lEnd>0 and(Now()-S.lEnd)<30)end
function M.sd(lw,ix)
local n=(S.skN[lw]or 0)+1;S.skN[lw]=n
if ix==1 or n==1 then return 1800 end
return n==2 and 7200 or 28800
end
function M.ls()
M.rc(IsBc())
for i=1,400 do
local n=SlN(i)
if n then local lw=n:lower();if not IsSk(lw)and not M.ir(lw)and not OS.IsChannelDisabled(n)then return i,n end end
end
return 1,SlN(1)
end
local function StSl()
M.rc(IsBc())
if IsBc()then return M.ls(),false end
if IsLk()and not IsSk(S.ch:lower())and not M.ir(S.ch:lower())then local ix=FnS(S.ch);if ix then ExpL(ix);return ix,false end end
local nowE,sIx,sTs,sFr,sMp=Ep(),nil,0,false,OS.db and OS.db.stats and OS.db.stats[LK]
local wk=WKey()
if IsTbl(sMp)and wk then
local e=sMp[wk]
local ix=FnS(IsTbl(e)and e.name or(IsStr(e)and e or nil))
local nm=ix and SlN(ix)or nil
local lw=nm and nm:lower()or""
if ix and nm and not IsSk(lw)and not M.ir(lw)and not OS.IsChannelDisabled(nm)then
local rt=IsTbl(e)and Num(e.ts,0)or 0
local ts=(rt>0 and rt<=(nowE+300))and rt or 0
if ts>0 and(nowE-ts)<=1800 then sIx,sTs,sFr=ix,ts,true end
end
end
local wIx,wTs=RdHH()
if wIx and wTs>sTs then ExpL(wIx);return wIx,false end
if sIx and sFr then ExpL(sIx);return sIx,true end
local jIx=FnJS(true);if jIx then return jIx,false end
if wIx then ExpL(wIx);return wIx,false end
return M.ls(),false
end
JnPg=function(wD)
if WubBlk()then return end
if IsCB()or S.lDef or S.inLoad or Fac()==""then S.defW=true;return end
local cid,_,fr=TrJC()
if cid>0 and IsBc()and not S.bcast then B:BroadcastShift(OS.Driver.GetShift())end
if cid>0 and not fr and not S.lock and S.pSl~=S.slot then S.pSl=S.slot;B:Ping()
elseif wD then B:WhisperDiscoveryRound(false)end
end
local function ArmP(cn,sIx,oldC)
if S.inLoad then S.pWalk=true;return end
if oldC and oldC:lower()~=cn:lower()then S.pLv=oldC end
S.pJn,S.man,S.tPJ=cn,false,CT(S.tPJ)
S.tPJ=After(JG,function()
S.tPJ=nil
if IsT()or S.lock or not Enb()or S.pJn~=cn then return end
if IsCB()or S.inLoad then S.defW=true;return end
if Ci(cn)>0 then return end
S.pJn,S.pLv,S.vSlot=nil,nil,nil
if not IsWL()and OS.IsChannelDisabled(cn)then OS.LeaveChan(cn)end
if S.cap then S.man=(S.ch==nil);EmN()
elseif S.ch==nil then AdvS(cn,sIx,false,false)
elseif not S.tEc and S.slot then ArmE(S.ch,S.slot)end
end)
end
local function FnWS()
if Fac()==""or S.cap then return false end
for ps=1,2 do
while S.wIdx<=S.wLim do local nm=SlN(S.wIdx);local lw=nm and nm:lower()or"";if nm and not IsSk(lw)and not M.ir(lw)and not OS.IsChannelDisabled(nm)then return true end;S.wIdx=S.wIdx+1 end
if ps==1 and not S.wWrap then S.wWrap,S.wIdx=true,1 else break end
end
local anyH=false
for i=1,S.wLim do local nm=SlN(i);local lw=nm and nm:lower()or"";if nm and((IsSk(lw)and S.hSkip[lw])or M.ir(lw))then anyH=true;break end end
S.tWp=CT(S.tWp)
if not anyH then
S.skip,S.hSkip,S.wWrap,S.wIdx,S.silent,S.man={},{},false,1,true,false
S.tWp=After(STTL,function()S.tWp=nil;S.silent,S.wWrap=false,false end)
return true
end
S.man=(S.ch==nil);EmN();B:WhisperDiscoveryRound(false)
S.tWp=After(STTL,function()
S.tWp=nil;if not IsT()and not S.lock and not S.cap and Enb()then S.wWrap,S.wIdx=false,1;JnPg(true)end
end)
return false
end
local function SchW(kp)
if S.inLoad then S.pWalk=true;return false end
if S.cap or S.lDef or Fac()==""or IsWL()then return false end
if kp and S.tWk then return true end
S.tWk=CT(S.tWk)
if IsT()or not FnWS()then return false end
local nw=Now();local d=(S.nJn>nw)and(S.nJn-nw)or JG
if S.nJn<=nw then S.nJn=nw+d end
S.tWk=After(d,function()S.tWk=nil;if not IsT()and Enb()and not S.lock and not S.cap and not S.inLoad and not WubBlk()then JnPg()end end)
return true
end
AdvS=function(cn,sIx,doL,skd)
S.tEc,S.tPJ,S.tCf,S.tVE,S.tNC=CT(S.tEc),CT(S.tPJ),CT(S.tCf),CT(S.tVE),CT(S.tNC)
S.pSl,S.pJn,S.aCf,S.rSav,S.rEx,S.silent,S.eM,S.nC=nil,nil,nil,false,false,false,0,0
if IsT()then S.tWk=CT(S.tWk);return end
local nw,lw,clr=Now(),Str(cn,""):lower(),false
local hk=(skd==true)and"refused"or((skd=="lock"or skd=="refused")and skd or nil)
if lw~=""then
local du
if hk=="lock"then du=M.sd(lw,sIx)
elseif hk=="refused"then S.pRf[lw]=true;du=M.sd(lw,sIx)
else du=IsBc()and M.sd(lw,sIx)or STTL end
S.skip[lw],S.hSkip[lw],S.qPr[lw]=nw+du,hk,nil
if S.ch and S.ch:lower()==lw then S.ch,S.slot,S.lock,clr=nil,nil,false,true;B.ResetReachProofs()end
if S.vSlot and sIx==S.vSlot then S.vSlot=nil end
if doL and not IsWL()then OS.LeaveChan(cn)end
end
if sIx and sIx>=S.wIdx then S.wIdx=sIx+1 elseif not sIx then S.wIdx=S.wIdx+1 end
S.nJn=max(S.nJn,nw+JG)
local ok=SchW(false)
if clr and ok then EmN()end
end
ArmE=function(cn,sIx)
if S.lock or IsT()or S.silent then return end
if S.inLoad then S.pEcho=true;return end
S.tEc=CT(S.tEc)
S.tEc=After(10,function()
S.tEc=nil
if IsT()or S.lock or not Enb()then return end
if IsCB()or S.inLoad then S.defW=true;return end
if M.lq()then S.tEc=After(max(1,(S.lEnd+30)-Now()+0.5),function()S.tEc=nil;ArmE(cn,sIx)end);return end
if S.ch and S.ch:lower()==cn:lower()then
if S.oEc>0 and S.oEc>=S.sJA and(IsBc()or S.rSav or S.rEx)then return end
AdvS(cn,sIx,not IsWL(),false)
end
end)
end
local function PstL(nm,ix)
local wk=WKey();if not wk then return end
local e,sd=Ep(),StDb();if not IsTbl(sd[LK])then sd[LK]={}end
sd[LK][wk],S.lWr={name=nm,slot=ix or 1,ts=e},e
end
local function LkLv(hint)
if IsWL()then return end
if S.lock and S.ch and not S.man and S.wFac==Fac()then local e=Ep();if e>=S.lWr and(e-S.lWr)<60 then return end end
ChkF(true)
local ch=StCP(hint)
local ix=(ch~="")and FnS(ch)or nil;if ch~=""and not ix then return end
local nm=ix and SlN(ix)or nil
if not nm and S.ch and Ci(S.ch)>0 then ix=S.slot or FnS(S.ch);if ix then nm=S.ch end end
if not nm then ix,nm=FnJS(false)end
if not nm or Ci(nm)<=0 or(IsLk()and S.ch:lower()~=nm:lower())then return end
ExpL(ix)
local nwE,chg=Ep(),(not S.lock)or(not S.ch)or(S.ch:lower()~=nm:lower())or(S.slot~=ix)or S.man
if not chg and(nwE-S.lWr)<60 and nwE>=S.lWr then return end
PstL(nm,ix)
if not chg then return end
S.ch,S.slot,S.lock,S.man,S.vSlot,S.rSav,S.rEx,S.silent,S.aCf,S.qPr=nm,ix,true,false,nil,false,false,false,nil,{}
if ix then S.wIdx=ix end
S.skip[nm:lower()],S.hSkip[nm:lower()],S.skN[nm:lower()]=nil,nil,nil;M.cl(nm:lower());M.cp()
S.tWk,S.tEc,S.tPJ,S.tCf,S.tWp=CT(S.tWk),CT(S.tEc),CT(S.tPJ),CT(S.tCf),CT(S.tWp)
if IsBc()and not S.lC and not S.nx and not S.nP and not S.tNx then S.tNx=After(max(0.1,S.nJn-Now()),function()S.tNx=nil;M.sn()end)end
EmN()
end
local function JnSl(sIx,isV)
if WubBlk()or S.lDef or Fac()==""then return 0,nil,false end
local nm,oldC=SlN(sIx),S.ch;if not nm then return 0,nil,false end
OS.CancelPendingLeave(nm)
ExpL(sIx);S.lastCh=nm
local cid,fr,je=Ci(nm),false,nil
if cid<=0 then
local nw=Now()
if(S.nJn-nw)>0.05 then
if isV and oldC and oldC:lower()~=nm:lower()then S.pLv=oldC end
if isV or not S.tWk then SchW(true)end
return 0,nil,false
end
local cp=Num(OS.channelCap,20)
if IsFn(OS.GetChannelSlotStats)then
local st=OS.GetChannelSlotStats()
if st and Num(st.count,0)>=cp then
local lo=LvOt(nm:lower());local s2=lo and OS.GetChannelSlotStats()or st
if not s2 or Num(s2.count,0)>=cp then
if lo then S.ch,S.slot=nil,nil;SchW(false);EmN()else MkCp()end
return 0,nil,false
end
end
elseif S.cap then return 0,nil,false end
S.tWk,S.nJn,fr=CT(S.tWk),nw+JG,true
cid,je=OS.JoinChan(nm);if je=="channel_cap"then MkCp();return 0,nil,false end
end
if cid>0 then
S.pJn,S.pLv,S.tPJ,S.lDone=nil,nil,CT(S.tPJ),true
if S.nx and S.nx:lower()==nm:lower()then ClrNx()end
local wSl=S.slot
if S.slot~=sIx then S.sJA=Now();if not fr and not S.slot then S.rEx=true end end
S.ch,S.slot,S.man=nm,sIx,false;if isV then S.vSlot,S.rSav,S.rEx=nil,false,false end
if sIx==1 and S.lOneAt==0 then S.lOneAt=Now()elseif sIx>1 then S.lOneAt=0;if IsBc()and(wSl==1 or S.lDu<=0)then S.lDu=M.dl(S.lN);M.sl()end end
HdC(nm);LvOld(oldC,nm:lower());ArmE(nm,sIx)
S.aCf,S.tCf=fr and nm or nil,CT(S.tCf)
if fr then
S.tCf=After(3,function()
S.tCf=nil;if IsT()or S.lock or not Enb()or S.aCf~=nm then return end
S.aCf=nil;if S.slot==sIx and Ci(nm)>0 and S.pSl~=sIx then S.pSl=sIx;B:Ping()end
end)
elseif isV and S.pSl~=sIx then S.pSl=sIx;B:Ping()end
EmN();return cid,nm,fr
end
ArmP(nm,sIx,isV and oldC or nil);return 0,nil,false
end
local function SwSl(sIx)
if IsT()or not Enb()or WubBlk()or type(sIx)~="number"or sIx<1 or sIx>400 then return false end
if IsCB()or S.lDef or S.cap or Fac()==""then S.defW=true;return false end
ChkF(true)
local nm=SlN(sIx);if not nm or IsSk(nm:lower())or M.ir(nm:lower())or OS.IsChannelDisabled(nm)or IsLk()then return false end
ExpL(sIx);S.lock,S.rSav,S.rEx,S.silent=false,false,false,false
S.wIdx,S.wInit,S.pSl,S.vSlot=sIx,true,nil,sIx
B.ResetReachProofs();StpT(false);JnSl(sIx,true);return true
end
function M.bv(ex,drv,lkd)
local nw,cnt,chOk,lat=Now(),{},{},{}
S.vPr=nw;M.rc(drv)
for k,v in pairs(S.vcs)do
local nm=SlN(v.slot);local lw=nm and nm:lower()or""
if(nw-v.ts)>600 or IsBl(k,"driver")then S.vcs[k]=nil
elseif nm and not IsSk(lw)and not M.ir(lw)and not OS.IsChannelDisabled(nm)then
cnt[v.slot]=(cnt[v.slot]or 0)+1;if v.viaCh then chOk[v.slot]=true end
if not lat[v.slot]or v.ts>lat[v.slot]then lat[v.slot]=v.ts end
end
end
local bS,bC,bT=nil,0,-1
for s,c in pairs(cnt)do
local ok=drv and(s~=ex and((chOk[s]and c>=2)or c>=3))or(not drv and((lkd and c>=3)or(not lkd and(chOk[s]or c>=3))))
if ok then ExpL(s);local t=lat[s]or 0;if c>bC or(c==bC and t>bT)then bS,bC,bT=s,c,t end end
end
return bS,bC,cnt
end
function M.rv(dk,rSl,ch,px)
if not dk or dk==""or IsBl(dk,"driver")then return false end
if ch~="CHANNEL"and px~=nil and px<MP then return false end
local sn=OptN(rSl);if sn==nil then return false end
sn=floor(sn);if sn<1 or sn>400 then return false end
local nw,isC,cur=Now(),(ch=="CHANNEL"),S.vcs[dk]
if isC then ExpL(sn)end
if cur then cur.viaCh=(cur.slot==sn)and(cur.viaCh or isC)or isC;cur.slot,cur.ts=sn,nw
else PutC(S.vcs,"vcN",dk,{slot=sn,ts=nw,viaCh=isC},600,false,nw)end
if IsBc()then
if S.ch and S.slot and Ci(S.ch)>0 and not S.lC and not S.pJn and S.nC==0 then M.sn()end
return false
end
local lkd=IsLk()
local bS,bC,cnt=M.bv(nil,false,lkd)
if lkd then
if bS and bS~=S.slot and bC>=3 and bC>(cnt[S.slot]or 0)*2 then S.lock=false;return SwSl(bS)end
return false
end
if not bS or(bS==S.slot and S.ch and Ci(S.ch)>0)then return false end
local bn=SlN(bS)
if bS==S.vSlot and(S.tWk or(S.pJn and bn and S.pJn:lower()==bn:lower()))then return false end
return SwSl(bS)
end
TrJC=function()
ChkF(true)
if IsT()or Fac()==""or WubBlk()then return 0,S.ch,false end
if IsCB()or S.lDef then S.defW=true;return 0,S.ch,false end
if not S.wInit then S.wIdx,S.rSav=StSl();S.wInit=true end
if not FnWS()then return 0,nil,false end
return JnSl(S.wIdx,S.vSlot==S.wIdx)
end
local function ActI()
ChkF(true)
if IsT()or Fac()==""or WubBlk()then return 0,S.ch end
if S.ch and not IsSk(S.ch:lower())and not M.ir(S.ch:lower())then local c=Ci(S.ch);if c>0 then return c,S.ch end end
if not S.wInit then local c,n=TrJC();return c,n end
local ix,nm=FnJS(true)
if ix and nm and Ci(nm)>0 then
S.ch,S.slot,S.wIdx,S.man,S.lock,S.sJA,S.rSav,S.rEx=nm,ix,ix,false,false,Now(),false,true
ArmE(nm,ix);return Ci(nm),nm
end
local c,n=TrJC();return c,n
end
function B.ResetWalk(stW)
local wl=IsWL();if wl then S.wCf=true end
if IsT()then return end
local dr=IsBc()
if not dr and S.lock then return end
S.cap=false;if not wl then S.wCf=false end
for k in pairs(S.skip)do if not S.hSkip[k]then S.skip[k]=nil end end
S.wWrap,S.silent,S.tWp=false,false,CT(S.tWp)
if dr then
M.rc(true)
S.lN,S.lDu,S.sLk,S.rU,S.nSw,S.lLv=0,0,0,0,0,false
S.lOneAt=(S.slot==1)and Now()or 0
local ls=M.ls()
local p1=(S.slot==1 and S.oEc>0 and(Now()-S.oEc)<=600 and S.ch and Ci(S.ch)>0)
if not p1 and(S.slot~=ls or not S.ch or Ci(S.ch)<=0)then
S.lock,S.wIdx,S.wInit,S.vSlot,S.pSl,S.rSav,S.rEx=false,ls,true,nil,nil,false,false
B.ResetReachProofs();StpT(false)
if stW~=false and not wl and Enb()and not S.lDef and not IsCB()and not S.inLoad and Fac()~=""then
local oC,ln=S.ch,SlN(ls);S.ch,S.slot=nil,nil
if oC and ln and oC:lower()~=ln:lower()and not IsWL()then OS.LeaveChan(oC)end
JnSl(ls,false)
end
end
return
end
if stW~=false and not wl and(not S.ch or Ci(S.ch)<=0)and Enb()and not S.lDef then S.wIdx=1;JnPg()end
end
function B.ActiveChannelName()
ChkF(true)
if S.ch and S.ch~=""then return S.ch end
if not S.wInit then local _,nm=FnJS(true);if nm then return nm end end
return S.lastCh or SlN(1)or""
end
function B.NeedsManualJoin()return S.man and true or false end
function B.ReachFacts()
local en=Enb()and true or false
local ch=en and B.ActiveChannelName()or(S.ch or"")
local conf=en and(S.wCf or IsWL())and true or false
local rf={
enabled=en,channel=ch,nextChannel=(en and S.nx)or"",nextVoice=(en and S.nx~=nil and S.nV)and true or false,joined=(en and ch~=""and Ci(ch)>0)and true or false,
locked=en and S.lock and true or false,needsManualJoin=en and S.man and true or false,
addonConflict=conf,channelCapHit=en and S.cap and true or false,loginDeferred=en and S.lDef and true or false,
loginSettled=S.lDone and true or false,lastOwnEchoAt=S.oEc,lastOtherHeardAt=S.oAt,
}
if B.id=="wuber"then rf.wuberConflict=conf elseif B.id=="wyft"then rf.wyftConflict=conf end
return rf
end
local function KDB()local d=StDb();if not IsTbl(d[KK])then d[KK]={}end;return d[KK]end
local function PrnK()
local kn,nwE,nw=KDB(),Ep(),Now();PrnM(nw)
local arr={}
for k,v in pairs(kn)do
if not IsTbl(v)or Str(v.rawName or v.name,"")==""or(nwE-Num(v.ts,0))>1209600 then kn[k]=nil
else arr[#arr+1]={key=k,ts=Num(v.ts,0)}end
end
if#arr>40 then sort(arr,SDsc);for i=41,#arr do kn[arr[i].key]=nil end end
return kn
end
local function RecK(who,rS,isW)
local raw=FullName(rS or who);local cl,k=Clean(raw),Key(raw)
if cl==""or k==""or k==Key(PNm())then return end
local nw=Now();PutC(S.heard,"hdN",k,nw,3600,false,nw);S.gsp[k]=nil;if isW then S.off[k]=nil end
local kn,nwE,rs,f,rm=KDB(),Ep(),CRs(),Fac(),OS.PlayerRealm()
local ex=kn[k]
if IsTbl(ex)then ex.name,ex.rawName,ex.realm,ex.ts,ex.ruleset,ex.faction=cl,raw,rm,nwE,rs,f
else kn[k]={name=cl,rawName=raw,realm=rm,ts=nwE,ruleset=rs,faction=f};PrnK()end
end
local function EnqG(rN,tsO)
local cl,k=Clean(rN),Key(rN)
if cl==""or k==""or k==Key(PNm())or IsBl(cl,"driver")then return false end
local nw=Now()
if(S.heard[k]and(nw-S.heard[k])<90)or(S.off[k]and nw<S.off[k])then return false end
local ts=tsO or nw
if S.gsp[k]then S.gsp[k].name,S.gsp[k].ts=cl,ts;return true end
local cn,oK,oT=0,nil,nil
for gk,v in pairs(S.gsp)do cn=cn+1;if not oT or v.ts<oT then oT,oK=v.ts,gk end end
if cn>=40 and oK then S.gsp[oK]=nil end
S.gsp[k]={name=cl,ts=ts};return true
end
local function ColP(tb)
if IsSec(tb)or not IsTbl(tb)then return 0 end
local rs,nw={},Now()
for _,v in pairs(tb)do
if IsStr(v)and not IsSec(v)and v:find("|",1,true)then
local p=OS.Split(v,"|");if p[1]and p[1]~=""and Str(p[2],""):lower()=="d"then rs[#rs+1]={name=p[1],heard=Num(p[3],0)}end
end
end
if#rs==0 then return 0 end
sort(rs,function(a,b)return a.heard>b.heard end)
local n=0;for i=1,min(40,#rs)do if EnqG(rs[i].name,nw-i*0.001)then n=n+1 end end
return n
end
local function ColD(tb)
if IsSec(tb)or not IsTbl(tb)then return end
local f,rs=Fac(),CRs();local fF=(f=="A")and"Alliance"or"Horde"
local byR=(rs~="")and LkCI(tb,rs)or nil
if IsTbl(byR)then tb=IsTbl(byR[f]or byR[fF])and(byR[f]or byR[fF])or byR
elseif IsTbl(tb[f]or tb[fF])then tb=tb[f]or tb[fF]end
if ColP(tb)>0 then return end
for k,v in pairs(tb)do
if not IsSec(v)then
local nm=(IsStr(v)and not v:find("|",1,true)and v)
or(IsTbl(v)and(v.name or v.driver or(IsStr(k)and k or nil)))
or((type(v)=="number"or type(v)=="boolean")and IsStr(k)and k)or nil
if nm and not IsSec(nm)then EnqG(nm)end
end
end
end
local function SdHl()
if not UH or S.whd then return end
local rt,byF=RdHF();if not rt then return end
local rs,f=CRs(),Fac()
if rs~=""and f~=""then
S.whd=true
local byR=LkCI(rt,rs)
local ft=IsTbl(byR)and(byR[f]or byR[f=="A"and"Alliance"or"Horde"])or nil
if IsTbl(ft)then ColP(ft)end
end
if byF and IsTbl(byF.drivers)then ColD(byF.drivers)end
if IsTbl(rt.drivers)then ColD(rt.drivers)end
end
function M.fn(nm,ix,wh,lv)
if lv and not IsWL()then OS.LeaveChan(nm)end
local lw=nm:lower();S.skip[lw],S.hSkip[lw],S.nSw=Now()+M.sd(lw,ix),wh or nil,0
ClrNx();S.tNx=After(JG,function()S.tNx=nil;M.sn()end);EmN()
end
local function OnIC(cN)
if IsT()or not Enb()or IsWL()or M.lq()then return end
local lw=Str(cN,""):lower()
if S.lC and lw==S.lC:lower()then M.el(false,"silent");return end
if S.nx and lw==S.nx:lower()then M.fn(S.nx,S.nS,"refused",true);return end
if not S.ch or(S.lock and Ci(S.ch)>0)then return end
if lw~=""and lw~=S.ch:lower()then return end
S.lock=false;AdvS(S.ch,S.slot,not IsWL(),false)
end
function M.ns(fi)
if type(fi)~="number"then return nil,nil end
for i=fi+1,400 do local n=SlN(i);local lw=n and n:lower()or"";if n and not IsSk(lw)and not M.ir(lw)and not OS.IsChannelDisabled(n)then return i,n end end
for i=1,fi-1 do local n=SlN(i);local lw=n and n:lower()or"";if n and not IsSk(lw)and not M.ir(lw)and not OS.IsChannelDisabled(n)then return i,n end end
return nil,nil
end
function M.so(cn,kd,f)
if IsT()then return true,"test_mode"end
if not Enb()then return false end
if WubBlk()then return false,B.id.."_conflict"end
local c=Ci(cn);if c<=0 then return false end
local ok,sn=OS.ChannelOutbox.Enqueue(B.prefix,kd,Enc(kd,f),"CHANNEL",c,cn,{adapterId=B.id,onInvalidChan=OnIC})
if ok then ST.tx=ST.tx+1 end
return ok,sn
end
local function ClF(d)
local f={};for i=1,25 do f[i]=""end
f[1],f[26]=San(d or"",32),tostring(NxOr())
return f
end
function M.lx(cn,sX,d)
if not cn or cn==""then return false end
local ok,sn=false,nil
if sX and not IsWL()then ok,sn=M.so(cn,"X",ClF(d))end
if not IsWL()and(not S.ch or cn:lower()~=S.ch:lower())then
if not sX or not ok or sn=="test_mode"or(type(sn)=="number"and sn>0)then OS.LeaveChan(cn)
else After(3,function()if not IsWL()and(not S.ch or cn:lower()~=S.ch:lower())and(not S.nx or cn:lower()~=S.nx:lower())then OS.LeaveChan(cn)end end)end
end
return ok
end
function M.sn()
if IsT()or not Enb()or WubBlk()or not IsBc()or IsCB()or S.inLoad or S.lDef or S.cap or S.pJn or S.lC or S.nC>0 or S.nP or(B.id=="wuber"and WSCAN.a)then return false end
if not S.ch or not S.slot or Ci(S.ch)<=0 then return false end
local nw=Now()
local bS,bC,cnt=M.bv(S.slot,true)
local ni,nn,isV=bS,bS and SlN(bS)or nil,bS~=nil
if S.nx and S.nV and Ci(S.nx)>0 and S.nS and S.nS~=S.slot then
local il=S.nx:lower()
if not IsSk(il)and not M.ir(il)and not OS.IsChannelDisabled(S.nx)then
if(nw-(S.nSw or 0))<60 or(bS and bS~=S.nS and(cnt[S.nS]or 0)>0 and bC<=(cnt[S.nS]or 0))then ni,nn,isV=S.nS,S.nx,true end
end
end
if not ni or not nn then ni,nn=M.ns(S.slot);isV=false end
if not ni or not nn then return false end
if S.nx and S.nx:lower()==nn:lower()and Ci(nn)>0 then
local wV=S.nV;S.nS,S.nV=ni,isV
if isV and not wV then S.nSw=nw;if not S.nB then M.sc()end end
return true
end
local cid=Ci(nn)
if cid<=0 and(S.nJn-nw)>0.05 then S.tNx=CT(S.tNx);S.tNx=After(S.nJn-nw,function()S.tNx=nil;M.sn()end);return false end
if S.nx and S.nx:lower()~=nn:lower()then
local sh=OS.Driver.GetShift()
local xS=M.lx(S.nx,S.nB,IsTbl(sh)and sh.dest or"");ClrNx()
if xS and IsTbl(sh)and floor(Num(sh.price,0))>=MP then M.so(S.ch,"D",B.BuildBeaconFields(sh))end
end
if cid<=0 then
if IsFn(OS.GetChannelSlotStats)then
local st=OS.GetChannelSlotStats()
if st and Num(st.count,0)>=Num(OS.channelCap,20)-2 then return false end
end
S.nJn=nw+JG;local c,je=OS.JoinChan(nn);if je=="channel_cap"then return false end;cid=c or Ci(nn)
end
if cid>0 then
S.nx,S.nS,S.nP,S.nPS,S.nU,S.nB,S.nV,S.nPV,S.tNx=nn,ni,nil,nil,0,false,isV,false,CT(S.tNx)
HdC(nn);if isV then S.nSw=nw;M.sc()end;EmN();return true
end
S.nP,S.nPS,S.nPV,S.tNx=nn,ni,isV,CT(S.tNx)
S.tNx=After(JG,function()
S.tNx=nil
if S.nP==nn and Ci(nn)<=0 then
local lw=nn:lower();S.skip[lw],S.hSkip[lw]=Now()+M.sd(lw,ni),"refused"
if not IsWL()then OS.LeaveChan(nn)end
S.nP,S.nPS,S.nPV,S.nSw=nil,nil,false,0
S.tNx=After(JG,function()S.tNx=nil;M.sn()end)
end
end)
return false
end
function M.sc(f)
if IsT()or not Enb()or WubBlk()or not IsBc()or not S.nx or(S.ch and S.nx:lower()==S.ch:lower())or Ci(S.nx)<=0 then return false end
if not f then
local sh=OS.Driver.GetShift();if not IsTbl(sh)or floor(Num(sh.price,0))<MP then return false end
f=B.BuildBeaconFields(sh)
end
local pv=f[27];f[27]=tostring(S.slot or"")
local ok,sn=M.so(S.nx,"D",f)
f[27]=pv
if ok then S.nB,S.nD=true,Now()end
return ok,sn
end
function M.ld(lc)
local sh=OS.Driver.GetShift()
if not IsTbl(sh)or floor(Num(sh.price,0))<MP then M.el(false,"silent");return false end
local f=B.BuildBeaconFields(sh);f[27]=""
return M.so(lc,"D",f)
end
function M.dl(n)return Now()+(n==0 and 90 or(n==1 and 180 or 300))*(0.9+math.random()*0.2)end
function M.sl(mn)
if IsT()or not Enb()or WubBlk()or not IsBc()or not S.slot or S.slot<=1 or S.lC or S.tLook then return end
local nw=Now()
if(S.lDu or 0)<=0 then S.lDu=M.dl(S.lN)end
local d=max(mn or 1,S.lDu-nw)
if S.lEnd>0 and(nw+d)<(S.lEnd+30)then d=(S.lEnd+30)-nw+0.5 end
S.tLook=After(d,function()S.tLook=nil;if not M.tl(false)then M.sl(15)end end)
end
function M.stL()
S.tLook=CT(S.tLook)
if IsT()or not Enb()or WubBlk()or not IsBc()or not S.slot or S.slot<=1 or S.lC then return end
local hk=false
for i=1,S.slot-1 do local n=SlN(i);if n and M.hk(n:lower())then hk=true;break end end
if not hk then M.sl();return end
S.tLook=After(3,function()
S.tLook=nil
if IsT()or not Enb()or WubBlk()or not IsBc()or not S.slot or S.slot<=1 or S.lC then return end
if S.oEc>0 and S.oEc>=S.sJA then
if not M.tl(true)then M.sl()end
elseif(S.sLk or 0)<4 then S.sLk=(S.sLk or 0)+1;M.stL()
else M.sl()end
end)
end
function M.el(ok,wh)
local lc,li,lf=S.lC,S.lS,S.lF;if not lc then return false end
S.tLook,S.tLE=CT(S.tLook),CT(S.tLE);S.lC,S.lS,S.lF,S.lA,S.lLv,S.nSw=nil,nil,nil,0,false,0
local nw,lw=Now(),lc:lower()
if ok and li and Ci(lc)>0 then
if li==1 then S.lOneAt=nw else S.lOneAt=0 end
S.skip[lw],S.hSkip[lw],S.skN[lw],S.qPr[lw]=nil,nil,nil,nil;M.cl(lw);M.cp()
S.ch,S.slot,S.lock,S.man,S.wIdx,S.oEc,S.eM,S.rU=lc,li,true,false,li,nw,0,0
PstL(lc,li)
if lf and lf:lower()~=lw and not IsWL()then OS.LeaveChan(lf)end
if IsBc()then
local sh=OS.Driver.GetShift()
if IsTbl(sh)and floor(Num(sh.price,0))>=MP then local f=B.BuildBeaconFields(sh);f[27]=tostring(li);M.so(lc,"D",f)end
end
S.tNx=CT(S.tNx);S.tNx=After(JG,function()S.tNx=nil;M.sn()end)
if li>1 then M.sl()end
EmN();return true
end
if wh~="cap"then
if wh=="refused"then S.pRf[lw]=true;if S.oEc>0 and S.oEc>=S.sJA then M.cp()end end
S.skip[lw],S.hSkip[lw]=nw+M.sd(lw,li),(wh=="lock"or wh=="refused")and wh or nil
end
if not IsWL()and(not S.ch or lw~=S.ch:lower())then OS.LeaveChan(lc)end
S.tNx=CT(S.tNx);S.tNx=After(JG,function()S.tNx=nil;M.sn()end)
if S.slot and S.slot>1 then M.sl()end
EmN();return false
end
function M.sp()
if not S.lC or not S.lS then return false end
if IsT()or not Enb()or WubBlk()or not IsBc()or IsCB()or S.inLoad then M.el(false,"cap");return false end
local lc=S.lC;local c=Ci(lc)
if c<=0 and OS.IsChannelDisabled(lc)and not S.lLv then
S.lLv=true
if not IsWL()then OS.LeaveChan(lc)end
S.tLook=CT(S.tLook);S.tLook=After(1,function()S.tLook=nil;M.sp()end)
return false
end
S.lLv=false
if c<=0 then
local nw=Now()
if(S.nJn-nw)>0.05 then S.tLook=CT(S.tLook);S.tLook=After(S.nJn-nw,function()S.tLook=nil;M.sp()end);return false end
S.nJn=nw+JG;local jc,je=OS.JoinChan(lc);if je=="channel_cap"then M.el(false,"cap");return false end;c=jc or Ci(lc)
end
S.tLE=CT(S.tLE)
if c>0 then HdC(lc);M.ld(lc);S.tLE=After(10,function()S.tLE=nil;if S.lC==lc then M.el(false,"silent")end end);return true end
S.tLE=After(JG,function()S.tLE=nil;if S.lC==lc and Ci(lc)<=0 then M.el(false,"silent")end end)
return false
end
function M.tl(isSt)
if IsT()or not Enb()or WubBlk()or not IsBc()or IsCB()or S.inLoad or S.lDef or S.cap or S.pJn or S.lC or(B.id=="wuber"and WSCAN.a)then return false end
if not isSt and M.lq()then return false end
if not S.slot or S.slot<=1 or not S.ch or Ci(S.ch)<=0 then return false end
local cd,ci,ot=nil,nil,nil
for i=1,S.slot-1 do
local nm=SlN(i)
if nm then
local lw=nm:lower()
if not(IsSk(lw)and S.hSkip[lw]=="lock")and(not isSt or M.hk(lw))then
local at=S.lAt[lw]or-1e9
if not ot or at<ot then cd,ci,ot=nm,i,at end
end
end
end
if not cd then return false end
local hNx=(S.nx and(not S.ch or S.nx:lower()~=S.ch:lower())and Ci(S.nx)>0)and true or false
if IsFn(OS.GetChannelSlotStats)then
local st=OS.GetChannelSlotStats()
if st and(Num(OS.channelCap,20)-2-Num(st.count,0)+(hNx and 1 or 0))<1 then return false end
end
local nw=Now()
if not isSt then S.lN=S.lN+1;S.lDu=M.dl(S.lN)end
S.lAt[cd:lower()],S.lC,S.lS,S.lF,S.lA,S.lLv,S.nSw=nw,cd,ci,S.ch,nw,false,0
if hNx or S.nP then
if S.nx and not IsWL()and(not S.ch or S.nx:lower()~=S.ch:lower())then OS.LeaveChan(S.nx)end
ClrNx();S.tLook=CT(S.tLook);S.tLook=After(1,function()S.tLook=nil;M.sp()end)
else M.sp()end
return true
end
function M.ae()
if IsT()or not Enb()or WubBlk()or not IsBc()or not S.ch or M.lq()or Now()<(S.rU or 0)then return end
S.eA=Now();S.tVE=CT(S.tVE);S.tVE=After(10,function()S.tVE=nil;M.ef()end)
end
function M.ef()
if IsT()or not Enb()or WubBlk()or not IsBc()or not S.ch or IsCB()or M.lq()or Now()<(S.rU or 0)then return end
if S.oEc>=S.eA and S.eA>0 then S.eM=0;return end
S.eM=(S.eM or 0)+1
if S.eM<2 then return end
if not(S.nx and(not S.ch or S.nx:lower()~=S.ch:lower())and Ci(S.nx)>0)then M.sn()end
if S.nx and(not S.ch or S.nx:lower()~=S.ch:lower())and Ci(S.nx)>0 then
local nw,nx=Now(),S.nx;S.nC=nw
local sh=OS.Driver.GetShift()
if IsTbl(sh)and floor(Num(sh.price,0))>=MP then local f=B.BuildBeaconFields(sh);f[27]=tostring(S.slot or"");M.so(nx,"D",f)end
S.tNC=CT(S.tNC);S.tNC=After(10,function()S.tNC=nil;if S.nC==nw then S.nC,S.eM,S.rU=0,0,Now()+120 end end)
else S.eM,S.rU=0,Now()+120 end
end
function M.ne()
local oC,oL,oS,nn,ni=S.ch,S.ch and S.ch:lower()or"",S.slot,S.nx,S.nS
S.tVE=CT(S.tVE);ClrNx();S.eM,S.rU,S.nSw=0,0,0
S.ch,S.slot,S.lock,S.man,S.wIdx,S.oEc=nn,ni,true,false,ni or S.wIdx,Now()
local nl=nn:lower();M.cl(nl);M.cp();S.skN[nl]=nil
PstL(nn,ni)
if oL~=""and oL~=nl then S.skip[oL],S.hSkip[oL],S.qPr[oL]=Now()+M.sd(oL,oS),nil,nil;if not IsWL()then OS.LeaveChan(oC)end end
if IsBc()then
local sh=OS.Driver.GetShift()
if IsTbl(sh)and floor(Num(sh.price,0))>=MP then local f=B.BuildBeaconFields(sh);f[27]=tostring(ni or"");M.so(nn,"D",f)end
end
if ni and ni==1 then S.lOneAt=Now()elseif ni and ni>1 then S.lOneAt=0;if oS==1 or(S.lDu or 0)<=0 then S.lDu=M.dl(S.lN)end;M.sl()end
S.tNx=After(JG,function()S.tNx=nil;M.sn()end);EmN()
end
function M.cr(rS,sk,now)
local sh=OS.Driver.GetShift();if not IsTbl(sh)or floor(Num(sh.price,0))<MP then return false end
local cs={};for i=1,#S.cS do if(now-S.cS[i])<60 then cs[#cs+1]=S.cS[i]end end;S.cS=cs
for k,ts in pairs(S.cR)do if(now-ts)>=30 then S.cR[k]=nil end end
if#S.cS>=6 or sk==""or(now-(S.cR[sk]or-999))<30 then return false end
local ok=B._sw(rS,"D",B.BuildBeaconFields(sh))
if ok then S.cR[sk],S.cS[#S.cS+1]=now,now;if OS.Driver.NoteRiderAsk then OS.Driver.NoteRiderAsk()end;return true end
return false
end
local function SCh(kd,f)
if IsT()then return true,"test_mode"end
if not Enb()then return false end
if WubBlk()then return false,B.id.."_conflict"end
local c,cn=ActI();if c<=0 then return false end
local ok,sn=OS.ChannelOutbox.Enqueue(B.prefix,kd,Enc(kd,f),"CHANNEL",c,cn,{adapterId=B.id,onInvalidChan=OnIC})
if ok then ST.tx=ST.tx+1 end
return ok,sn
end
local function SWh(tg,kd,f)
if IsT()then return true,"test_mode"end
if not Enb()then return false,"disabled"end
if WubBlk()then return false,B.id.."_conflict"end
local cl=Clean(tg);if cl==""then return false,"target"end
if cl:find("-",1,true)and IsFn(OS.CompactTarget)then local ct=OS.CompactTarget(cl);if ct~=""then cl=ct end end
local ok,er=OS.SendAddonMsg(B.prefix,Enc(kd,f),"WHISPER",cl)
if ok then ST.tx=ST.tx+1 end
return ok,er
end
B._sw=SWh
local function PrnW(nw)
local k={};for i=1,#S.wdSent do if(nw-S.wdSent[i])<60 then k[#k+1]=S.wdSent[i]end end
S.wdSent=k;return#k
end
local function DscE(k,nm,nw,sk)
return k~=""and k~=sk and not IsBl(nm,"driver")
and not(S.off[k]and nw<S.off[k])and not(S.heard[k]and(nw-S.heard[k])<90)
and not(S.wdDrv[k]and(nw-S.wdDrv[k])<60)
end
local function PumpWD()
S.tWd=nil
if IsT()or not Enb()then S.wdQ={};return end
if#S.wdQ==0 then return end
if IsCB()then S.tWd=After(2,PumpWD);return end
local nw=Now();if PrnW(nw)>=12 then S.wdQ={};return end
if(nw-S.lWd)<1 then S.tWd=After(1-(nw-S.lWd),PumpWD);return end
local sk=Key(PNm())
while#S.wdQ>0 do
local it=trem(S.wdQ,1);local k=it and it.key or""
if it and DscE(k,it.name,nw,sk)then
OS._suppressNotFoundUntil=max(Num(OS._suppressNotFoundUntil,0),nw+6)
local ok,er=SWh(it.name,"Q",{S.peers and"1"or"","","","","","",OS.VERSION})
if ok then
if it.isG then S.gsp[k]=nil end
S.lWd,S.wdDrv[k],S.wdSent[#S.wdSent+1]=nw,nw,nw
if#S.wdQ>0 and PrnW(nw)<12 then S.tWd=After(1,PumpWD)end
return
elseif er=="restricted"or er=="throttle"then tins(S.wdQ,1,it);S.tWd=After(2,PumpWD);return
elseif it.isG then S.gsp[k]=nil end
end
end
end
local function ResK(e,sk,cRs,cF,mRm)
local tn=Str(e.rawName,"")~=""and e.rawName or Str(e.name,"");if tn==""then return nil,nil end
local eRs,eRm=Str(e.ruleset,""):upper(),Str(e.realm,"")
if(cRs~=""and eRs~=""and eRs~=cRs)or Str(e.faction,"")~=cF then return nil,nil end
if not tn:find("-",1,true)and eRm~=""and mRm~=""and eRm:lower()~=mRm:lower()then return nil,nil end
local rk=Key(tn);return(rk~=""and rk~=sk)and tn or nil,rk
end
function B:WhisperDiscoveryRound(fr)
if IsT()then S.tWd,S.wdQ=CT(S.tWd),{};return 0,"test_mode"end
if not Enb()then return 0,"disabled"end
local nw=Now()
if not fr and(nw-S.lWR)<15 then return 0,"cooldown"end
if PrnW(nw)>=12 then return 0,"rate_limit"end
SdHl()
local sk,cRs,cF,mRm,qk=Key(PNm()),CRs():upper(),Fac(),OS.PlayerRealm(),{}
for i=1,#S.wdQ do if S.wdQ[i]and S.wdQ[i].key then qk[S.wdQ[i].key]=true end end
local kL,gL={},{}
for _,e in pairs(PrnK())do
local tn,rk=ResK(e,sk,cRs,cF,mRm)
if tn and not qk[rk]and DscE(rk,tn,nw,sk)then kL[#kL+1]={name=tn,key=rk,ts=Num(e.ts,0),isG=false}end
end
sort(kL,SDsc)
for k,e in pairs(S.gsp)do if not qk[k]and DscE(k,e.name,nw,sk)then gL[#gL+1]={name=e.name,key=k,ts=Num(e.ts,0),isG=true}end end
sort(gL,SDsc)
local ad=0
for _,sr in ipairs({gL,kL})do
for i=1,#sr do if not qk[sr[i].key]then qk[sr[i].key]=true;S.wdQ[#S.wdQ+1]=sr[i];ad=ad+1 end end
end
if#S.wdQ==0 then return 0 end
S.lWR=nw;if not S.tWd then PumpWD()end;return ad
end
local LgRd,StLg
function B:Init(h)H=h;OS.RegisterPrefix(B.prefix)end
function B:SetEnabled(on)
if on then
OS.RegisterPrefix(B.prefix);S.tLog=CT(S.tLog)
OS.CancelPendingLeave(CL.."*")
local pv=S.ch;RstW();ChkF(true);S.nJn,S.bcast,S.cap=0,false,false
if not IsT()then
if WubBlk()then S.lDef,S.lSet=false,false
else
if pv and Ci(pv)>0 then S.ch=pv end
if Fac()~=""and LgRd()then S.lDef,S.lSet,S.lDone=false,false,true;JnPg(true)
else S.lDef,S.lSet,S.lDone,S.tLog=true,false,false,After(8,StLg)end
end
end
else
local oC,oN,oL=S.ch,S.nx,S.lC;StpT(true)
S.wdQ,S.pJn,S.pLv,S.aCf,S.bcast,S.defW,S.lDef,S.lSet,S.lDone={},nil,nil,nil,false,false,false,false,false
B.ResetReachProofs();RstW()
if not IsT()and not IsWL()then
if oC then OS.LeaveChan(oC)end
if oN and oN~=oC then OS.LeaveChan(oN)end
if oL and oL~=oC and oL~=oN then OS.LeaveChan(oL)end
end
end
end
local function CrwC(sh)
if type(sh.onlineCrew)=="number"then return floor(sh.onlineCrew)end
if IsTbl(sh.onlineCrew)then return#sh.onlineCrew end
local dr,cr=OS.Driver,OS.db and OS.db.driver and OS.db.driver.crew
if not dr or not IsTbl(cr)then return 0 end
local n=0
for i=1,#cr do
local k=Key(cr[i])
if k~=""and((dr.crewOnline and dr.crewOnline[k])or(dr.rosterKeys and dr.rosterKeys[k]and dr.rosterKeys[k].online))then n=n+1 end
end
return n
end
function B.BuildBeaconFields(sh)
sh=IsTbl(sh)and sh or{}
local f={};for i=1,35 do f[i]=""end
local md,rs=floor(Num(sh.mapID,0)),RsC(sh.ruleset)
local sid,st=OS.ServerId()or nil,Str(sh.state,"open"):lower()
f[1]=San(sh.dest or"",32)
if md>0 then f[2],f[3],f[4]=tostring(md),tostring(floor(Num(sh.x,0)*1000+0.5)),tostring(floor(Num(sh.y,0)*1000+0.5))end
f[5],f[6],f[7],f[8]=tostring(max(0,floor(Num(sh.price,0)))),"",VST[st]and st or"paused",(CrwC(sh)>=2)and"0"or"1"
local sn=OptN(sh.seats);if sn~=nil then f[9]=tostring(max(0,floor(sn)))end
f[10],f[11],f[13]=Str(sh.faction,Fac()),OS.VERSION,tostring(max(0,floor(Num(sh.queue,0))))
f[14]=(S.oAt>0 and(Now()-S.oAt)<=180)and"1"or""
f[15],f[16],f[23]=San(sh.realm or OS.PlayerRealm(),32),"1",San(sh.note or"",48)
f[25],f[26],f[27]="",tostring(NxOr()),(S.slot and st~="paused"and Now()>=(S.rU or 0)and(S.lock or(S.oEc>0 and(Now()-S.oEc)<=600)))and tostring(S.slot)or""
f[29],f[32],f[34]=rs,(rs~=""and type(sid)=="number")and(rs..tostring(sid))or"",""
return f
end
function M.td(d,clQ)
S.tQ,S.tNx,S.tNxC,S.tLook,S.tLE,S.tVE,S.tNC=CT(S.tQ),CT(S.tNx),CT(S.tNxC),CT(S.tLook),CT(S.tLE),CT(S.tVE),CT(S.tNC)
if clQ then S.qPos={}end
local oN,oNB,oL=S.nx,S.nB,S.lC
S.bcast,S.eM,S.nSw,S.lN,S.lDu,S.sLk,S.lOneAt,S.lLv,S.rU=false,0,0,0,0,0,0,false,0
S.lC,S.lS,S.lF,S.lA=nil,nil,nil,0;ClrNx()
if IsT()then return true,"test_mode"end
if WubBlk()then return false,B.id.."_conflict"end
if oL and not IsWL()then OS.LeaveChan(oL)end
M.lx(oN,oNB,d)
return SCh("X",ClF(d))
end
function B:BroadcastShift(sh)
if not IsTbl(sh)then return false,"invalid"end
if IsT()then return true,"test_mode"end
if WubBlk()then return false,B.id.."_conflict"end
if floor(Num(sh.price,0))<MP then
if S.bcast then M.td(sh.dest,false)end
return false,"price_below_"..B.id.."_min"
end
local wB,f=S.bcast,B.BuildBeaconFields(sh)
local ok,sn=SCh("D",f)
if ok then
S.bcast=true
if sn=="test_mode"or(type(sn)=="number"and sn>0)then S.lBc=Now()end
if type(sn)=="number"and not IsWL()then M.ae()end
if S.nx and(not S.ch or S.nx:lower()~=S.ch:lower())and Ci(S.nx)>0 and(S.nV or(S.nU>0 and(Now()-S.nU)<=660))then M.sc(f)end
if not S.nx and not S.nP and not S.tNx and not S.lC then S.tNx=After(JG,function()S.tNx=nil;M.sn()end)
elseif S.nx and not S.nP and not S.tNx and not S.lC and S.nC==0 then M.sn()end
if S.slot and S.slot>1 then
S.lOneAt=0
if not wB then S.sLk=0;S.lDu=M.dl(0);M.stL()
elseif not S.lC then if(S.lDu or 0)<=0 then S.lDu=M.dl(0);M.sl()elseif Now()>=S.lDu then if not M.tl(false)then M.sl()end elseif not S.tLook then M.sl()end end
elseif S.slot==1 then
local nw=Now()
if S.lOneAt==0 then S.lOneAt=nw elseif(nw-S.lOneAt)>=1800 then S.lN=0 end
end
end
return ok,sn
end
function B:CloseShift(sh)return M.td(sh and sh.dest or"",true)end
function B:Ping()
if IsT()then return true,"test_mode"end
local ok,er=SCh("Q",{S.peers and"1"or"","","","","","",OS.VERSION,OS.NewId():sub(1,4)})
local q=self:WhisperDiscoveryRound(false)
return(ok or(type(q)=="number"and q>0))and true or false,er
end
function B:BroadcastBounty(pl,cp,mL)
if IsT()then return true,"test_mode"end
if not Enb()then return false,"disabled"end
local amt,fac,cP=min(BM,max(0,floor(Num(cp,0)))),Fac(),San(pl,32)
if cP==""then return false,"place"end
if fac==""then return false,"faction"end
local f={cP,tostring(amt),fac,tostring(max(1,min(60,floor(Num(mL,amt==0 and 1 or 30)))))}
local okC,erC=SCh("W",f)
local nw,sk,cRs,mRm,cd=Now(),Key(PNm()),CRs():upper(),OS.PlayerRealm(),{}
for _,e in pairs(PrnK())do
local tn,rk=ResK(e,sk,cRs,fac,mRm)
local hA=rk and S.heard[rk]or nil
if tn and hA and(nw-hA)<=330 and not IsBl(tn,"driver")and not(S.off[rk]and nw<S.off[rk])then
cd[#cd+1]={name=tn,rec=hA,ts=Num(e.ts,0)}
end
end
sort(cd,function(a,b)return a.rec~=b.rec and a.rec>b.rec or a.ts>b.ts end)
local ws=0;for i=1,min(6,#cd)do if SWh(cd[i].name,"W",f)then ws=ws+1 end end
local tot=((okC and type(erC)=="number")and erC or 0)+ws
return(okC or ws>0)and true or false,(okC or ws>0)and tot or(erC or"no_channel")
end
function B:SendRequest(tg,req)
local ds=(req.destWire and req.destWire~="")and req.destWire or nil
if not ds then
local c=S.dWire[Key(tg)]
if c and c~=""and req.dest and OS.Places and OS.Places.Normalize then
local _,ck=OS.Places.Normalize(c);local _,rk=OS.Places.Normalize(req.dest)
if ck~=""and ck==rk then ds=c end
end
end
return SWh(tg,"R",{req.id,San(ds or req.dest or"",32),req.price or 0,"0","0",OS.VERSION})
end
function B:SendAccept(tg,id,pr,eta)return SWh(tg,"A",{id,pr or 0,eta or 0})end
function B:SendDecline(tg,id,rs)if id then S.qPos[Str(id,"")]=nil end;return SWh(tg,"N",{id,rs or"busy"})end
function B:SendCancel(tg,id)if id then S.qPos[Str(id,"")]=nil end;return SWh(tg,"C",{id})end
function B:SendQueuePos(tg,id,pos,eta,fr)
local k,p=Str(id,""),floor(Num(pos,0))
if not fr and k~=""and S.qPos[k]==p then return true end
local ok,er=SWh(tg,"P",{id,p,floor(Num(eta,0))})
if ok and k~=""then
if S.qPos[k]==nil then local n=0;for _ in pairs(S.qPos)do n=n+1 end;if n>=50 then S.qPos={}end end
S.qPos[k]=p
end
return ok,er
end
function B:SendStage(tg,id,st,pay,cr)
st=Str(st,"invited"):lower()
if st=="ingroup"then return true,"skipped"end
if st=="done"and id then S.qPos[Str(id,"")]=nil end
if st=="portal"then st="waiting"end
local f={id,st}
if pay or(IsTbl(cr)and#cr>0)then
f[3]=San(pay or"",64)
if IsTbl(cr)then for i=1,min(6,#cr)do f[3+i]=San(cr[i],64)end end
end
return SWh(tg,"S",f)
end
function B:SendLanded(tg,id)return SWh(tg,"L",{id})end
function B:SendSummonAccepted(tg,id)return SWh(tg,"Y",{id})end
function B:Stats()return{rx=ST.rx,tx=ST.tx,dropped=ST.dropped,seen=H and H.GetSightingCount(B.id)or 0,channel=B.ActiveChannelName()}end
local function IngR(raw)
local eq,sn=0,0
for tk in Str(raw,""):gmatch("[^,;]+")do
if sn>=8 then break end
local nm=""
if tk:find("@",1,true)then
local pk=tk:match("^([^@]+)@")
if pk and#pk>=5 then
local b=pk:byte(1)
local hd=(b>=48 and b<=57)and b-48 or((b>=65 and b<=90)and b-55 or((b>=97 and b<=122)and b-61 or nil))
if hd and hd<=55 then
local nd,st=floor(hd/8),floor((hd%8)/2)
if st~=3 and#pk>=5+nd then nm=pk:sub(5+nd):match("^%s*(.-)%s*$")or""end
end
end
else nm=(tk:match("^([^|:]+)")or""):match("^%s*(.-)%s*$")or""end
if#nm>=2 and nm:match("%a")then sn=sn+1;if EnqG(nm)then eq=eq+1 end end
end
return eq
end
local function NtQP(ch,sk)
if S.lock then return false end
local lw=ch:lower();if lw==""or sk==""then return false end
local t=S.qPr[lw];if not t then t={};S.qPr[lw]=t end
t[sk]=true;local n=0;for _ in pairs(t)do n=n+1;if n>=2 then return true end end
return false
end
local function RpWQ(rS,who)
if OS.Driver.NoteRiderAsk then OS.Driver.NoteRiderAsk()end
local sh=OS.Driver.GetShift()
if floor(Num(sh.price,0))>=MP then
local wk,nT=Key(who),Now()
for k,ts in pairs(S.whQ)do if(nT-ts)>=60 then S.whQ[k]=nil end end
if wk~=""and(nT-(S.whQ[wk]or-999))>=10 and(nT-S.gWQ)>=2 then
if SWh(rS,"D",B.BuildBeaconFields(sh))then S.whQ[wk],S.gWQ=nT,nT end
end
end
end
local function HitO(ch,wN,act,nw)S.peers=true;if ch=="CHANNEL"and not wN and act then local st=(S.oAt<=0 or(nw-S.oAt)>300);S.oAt=nw;if st then EmN()end end end
function B._wd(sk)local t=sk~=""and S.wdDrv[sk];return t~=nil and(Now()-t)<60 end
local function OwnN(kd,id,sk)
local ot=H and PID and H.Get(PID)or nil
if kd=="R"or kd=="Q"then
if IsWL()or(ot and IsFn(ot.IsConflictLoaded)and ot.IsConflictLoaded())then return false end
end
if not ot or not H.IsEnabled(ot.id)then return true end
if kd=="A"or kd=="N"or kd=="P"or kd=="S"then
local act=OS.Rider and OS.Rider.active
return(act and act.adapterId==B.id)and true or((act and act.adapterId==ot.id)and false or PRI)
elseif kd=="C"or kd=="L"or kd=="Y"then
local q=OS.Driver and OS.Driver.queue
if IsTbl(q)then for i=1,#q do if q[i]and q[i].id==id then return q[i].adapterId==B.id end end end
return PRI
elseif kd=="R"or kd=="Q"then
if OS.Driver and OS.Driver.IsBroadcasting and OS.Driver.IsBroadcasting()then
local pr=floor(Num(OS.Driver.GetShift().price,0))
if MP>0 and pr<MP then return false end
if not PRI and pr<10000 then return true end
end
if kd=="R"then
local mL,oR=S.ch~=nil and Ci(S.ch)>0,IsFn(ot.ReachFacts)and ot.ReachFacts()or nil
local oL=oR and oR.joined
if mL~=oL then return mL and true or false end
end
return PRI
end
if PRI and ot and IsFn(ot._wd)and ot._wd(sk)and not B._wd(sk)then return false end
return(not PRI and B._wd(sk))or PRI
end
function B.HandleMessage(msg,dst,snd,cNm)
if not Enb()then return end
ChkF()
if IsSec(msg)then Drp();return end
msg=Str(msg,"");if msg==""or#msg>255 then if msg~=""then Drp()end;return end
local pt=OS.Split(msg,"~");local kd,pr=pt[1],Num(pt[2],0)
if not kd or pr~=OS.PROTO then Drp();return end
local rS=FullName(snd);local who,ch=Clean(rS),Str(dst,""):upper()
if who==""then Drp();return end
local iG=(ch=="GUILD"or ch=="PARTY"or ch=="RAID")
local okC=(kd=="D"or kd=="X"or kd=="W"or kd=="VG")and(ch=="CHANNEL"or ch=="WHISPER")
or(kd=="Q"and(ch=="CHANNEL"or ch=="WHISPER"or iG))or(kd=="K"and(ch=="WHISPER"or iG))or(ch=="WHISPER")
if not okC then Drp();return end
local iSf,sk=OS.IsSelf(rS),Key(rS)
if ch=="CHANNEL"and IsSec(cNm)then Drp();return end
local cCh=StCP(cNm);local cLw=cCh:lower();local iWN=(cLw==LEG)
if B.id=="wuber"and ch=="CHANNEL"and cLw~=""and WSCAN.a and WSCAN.x[cLw]and(not S.ch or cLw~=S.ch:lower())then return end
if ch=="CHANNEL"and cCh==""and not PRI and PID and H.IsEnabled(PID)then return end
if ch=="CHANNEL"and cCh~=""and not iWN and not FnS(cCh)then
if(CL=="wuber"and cLw:sub(1,4)=="wyft")or(CL=="wyft"and cLw:sub(1,5)=="wuber")then return end
Drp();return
end
if ch~="CHANNEL"and not OwnN(kd,pt[3],sk)then return end
if kd=="VG"then Drp();if iSf or not IsBl(rS,"any")then IncS("ignoredVigProofs")end;return end
local nw,f=Now(),{};PrnM(nw)
for i=3,#pt do f[i-2]=pt[i]end
local iNx=ch=="CHANNEL"and S.nx~=nil and cLw~=""and cLw==S.nx:lower()
local iLk=ch=="CHANNEL"and S.lC~=nil and cLw~=""and cLw==S.lC:lower()
local iAc=S.ch~=nil and((cCh==""and cNm==nil)or cLw==S.ch:lower())
if iSf and ch=="CHANNEL"and not iWN then
if kd=="D"and iLk then M.el(true);return end
if kd=="D"and iNx and S.nC>0 and(nw-S.nC)<=12 then M.ne();return end
if(kd=="D"or kd=="Q")and iAc then local st=(S.oEc<=0 or(nw-S.oEc)>600);S.oEc,S.eM,S.rU=nw,0,0;S.tVE=CT(S.tVE);M.cp();if st then EmN()end end
end
if iNx and not iSf and((kd=="D"and f[27]==tostring(S.nS))or kd=="Q")then
S.nU=nw
if IsBc()and not IsT()and not IsWL()and(nw-S.nD)>=15 and not S.tNxC then S.tNxC=After(2,function()S.tNxC=nil;M.sc()end)end
end
if ch=="WHISPER"and not iSf and sk~=""then S.off[sk]=nil;OS.ClearOtherRuleset(who)end
if kd=="D"then
if not iSf and IsBl(rS,"driver")then Drp();return end
local tg=Str(f[32],"")
if not iSf and tg~=""then OS.NoteServerClaim(sk,tg)end
local mC,rC=RsC(),Str(f[29],""):upper()
if rC==""and IsFn(OS.ParseRuleset)then local rr=OS.ParseRuleset(f[15]);if rr~=""then rC=RsC(rr)end end
local sS=tg~=""and OS.SameServerClaim(tg)
if not iSf and mC~=""and rC~=""and rC:match("^[A-J]$")and rC~=mC and not sS then OS.NoteOtherRuleset(who);Drp();return end
if not iSf and((mC~=""and rC==mC)or sS)then OS.ClearOtherRuleset(who)end
local mf,fc=Fac(),Str(f[10],""):upper():sub(1,1)
if(fc~="H"and fc~="A")or mf==""or fc~=mf then Drp();return end
local ds,px=San(f[1]or"",32),Prc(f[5])
if ds==""or px==nil or px<0 or px>999999999 or not AccO(sk,f[26],false)then Drp();return end
if not iSf then HitO(ch,iWN,iAc,nw)end
IncV(f[25],"ignoredVigFlags");IncV(f[34],"ignoredVigProofs");ST.rx=ST.rx+1
local rSt=Str(f[7],""):lower()
local st,sn=VST[rSt]and rSt or"paused",(f[9]and f[9]~="")and OptN(f[9])or nil
local md=(f[2]and f[2]~="")and floor(Num(f[2],0))or 0
local ah=(f[28]and f[28]~="")and max(0,floor(Num(f[28],0)))or 0
if st=="offline"then S.vcs[sk],S.dWire[sk]=nil,nil end
local ac=H.ReportDriver(B.id,{
name=who,rawName=rS,dest=ds,destWire=ds,mapID=md,
x=(md>0 and f[3]and f[3]~="")and(Num(f[3],0)/1000)or 0,
y=(md>0 and f[4]and f[4]~="")and(Num(f[4],0)/1000)or 0,
price=px,state=st,seats=sn and max(0,floor(sn))or nil,faction=fc,
queue=max(Num(f[13],0),ah),note=f[23]or"",readOnly=false,
})
if ac and st~="offline"and not iSf then
RecK(who,rS,ch=="WHISPER");PutC(S.dWire,"dwN",sk,ds,900,false,nw)
if f[35]and f[35]~=""and IngR(f[35])>0 then B:WhisperDiscoveryRound(false)end
local sw=(st=="open"and f[27]and f[27]~="")and M.rv(sk,f[27],ch,px)or false
if ch=="CHANNEL"and not iWN and not iNx and not iLk and not sw then LkLv(cCh)end
end
elseif kd=="X"then
if(not iSf and IsBl(rS,"driver"))or not AccO(sk,(f[26]and f[26]~="")and f[26]or f[2],true)then Drp();return end
if not iSf then HitO(ch,iWN,iAc,nw)end
ST.rx,S.vcs[sk],S.dWire[sk]=ST.rx+1,nil,nil
if iSf then
if not IsT()and not IsWL()and IsBc()and(nw-S.lSX)>=30 then S.lSX=nw;B:BroadcastShift(OS.Driver.GetShift())end
return
end
H.RemoveDriver(B.id,who)
elseif kd=="Q"then
if not iSf and IsBl(rS,"rider")then Drp();return end
if not iSf then HitO(ch,iWN,iAc,nw)end
ST.rx=ST.rx+1
if ch=="CHANNEL"and not iSf and not iWN and not iNx and not iLk and NtQP(cCh~=""and cCh or(S.ch or""),sk)then LkLv(cCh)end
IncV(f[3],"ignoredVigFlags")
if not IsT()and not IsWL()and IsBc()and not iSf then
local c8=IsStr(f[8])and f[8]:match("^(%w%w%w%w)2?$")or nil
local iRy=c8~=nil and#f[8]==5
if ch=="WHISPER"or iG then RpWQ(rS,who)
elseif c8 and not iRy and not iWN and M.cr(rS,sk,nw)then return
elseif not iNx and not iLk and(nw-S.lBc)>=QQ and not S.tQ then
S.tQ=After(0.5+math.random()*2.5,function()
S.tQ=nil;if not IsT()and not IsWL()and Enb()and IsBc()and(Now()-S.lBc)>=QQ then B:BroadcastShift(OS.Driver.GetShift())end
end)
end
end
elseif kd=="K"then
if iSf or IsBl(rS,"driver")then Drp();return end
S.peers,ST.rx=true,ST.rx+1;local eq=0
for i=1,min(8,#f)do
local rw=Str(f[i],""):match("^%s*(.-)%s*$")or""
if rw~=""then
local nm,aS=rw:match("^(.-):(%-?%d+%.?%d*)$");local ok=true
if nm then local am=Num(aS,10);if am<0 or am>=10 then ok=false else rw=nm end
elseif rw:find(":",1,true)then ok=false end
if ok and EnqG(rw)then eq=eq+1 end
end
end
if eq>0 then B:WhisperDiscoveryRound(false)end
elseif kd=="W"then
if not iSf and IsBl(rS,"rider")then Drp();return end
local pl,cp,fc=San(f[1]or"",32),OptN(f[2]),Str(f[3],""):upper():sub(1,1)
if pl==""or cp==nil or cp<0 or cp>BM or(fc~="H"and fc~="A")or fc~=Fac()then Drp();return end
if not iSf then HitO(ch,iWN,iAc,nw)end
ST.rx=ST.rx+1
elseif ch=="WHISPER"then
local id=f[1];if not OkId(id)then Drp();return end
local okK,ev=true,nil
if kd=="R"then
if IsWL()or(not iSf and IsBl(rS,"rider"))then Drp();return end
H.OnIncomingRequest(B.id,{id=id,rider=who,rawRider=rS,dest=f[2]or"",price=Num(f[3],0),version=f[6]or""})
elseif kd=="A"then
if not iSf and IsBl(rS,"driver")then Drp();return end
ev={price=Prc(f[2]),eta=Num(f[3],0)}
elseif kd=="N"then
if not iSf and IsBl(rS,"driver")then Drp();return end
local r=San(f[2]or"busy",32);ev={reason=r~=""and r or"busy"}
elseif kd=="C"then S.qPos[id],ev=nil,{}
elseif kd=="P"then ev={pos=Num(f[2],0),eta=Num(f[3],0)}
elseif kd=="S"then
if not iSf and IsBl(rS,"driver")then Drp();return end
local st=Str(f[2],""):lower();if st=="waiting"then st="portal"end
local fr=(st=="gift"and Str(f[3],""):lower()=="g")or nil
local rp,cr=(not fr and f[3])and Clean(f[3])or"",{}
for i=4,9 do if f[i]and f[i]~=""then local c=Clean(f[i]);if c~=""then cr[#cr+1]=c end end end
ev={stage=st,free=fr,payee=rp~=""and rp or nil,crew=#cr>0 and cr or nil}
elseif kd=="L"or kd=="Y"then ev={}
elseif kd=="T"then return
else okK=false;Drp()end
if ev then ev.kind,ev.id,ev.from=kd,id,who;H.OnRideEvent(B.id,ev)end
if okK then if not iSf then S.peers=true end;ST.rx=ST.rx+1 end
end
end
LgRd=function()
if Fac()==""then return false end
if not IsFn(GetChannelName)then return true end
local o1,i1=pcall(GetChannelName,1);local o2,i2=pcall(GetChannelName,2)
return(o1 and not IsSec(i1)and type(i1)=="number"and i1>0 and o2 and not IsSec(i2)and type(i2)=="number"and i2>0)or(FnJS(false)~=nil)
end
StLg=function()
S.tLog=CT(S.tLog)
if Fac()==""then S.lDef,S.lSet=true,false;return end
S.lDef,S.lSet,S.lDone=false,false,true
if not IsT()and Enb()and not WubBlk()then JnPg(true)end
end
local function ResD()
if IsT()or not Enb()then return end
ChkF()
if IsCB()or S.inLoad then return end
if#S.wdQ>0 and not S.tWd then PumpWD()end
if S.lDef then if LgRd()and not S.lSet then S.lSet,S.tLog=true,CT(S.tLog);S.tLog=After(2,StLg)end;return end
if not S.defW then return end
S.defW=false;if S.lock or S.cap or WubBlk()then return end
if S.ch and Ci(S.ch)>0 then if not S.tEc then ArmE(S.ch,S.slot)end else JnPg()end
end
local function FlSl(ix,doL,skd)
local nm=SlN(ix);if not nm then return end
if S.pJn and S.pJn:lower()==nm:lower()then S.pJn,S.tPJ=nil,CT(S.tPJ)end
AdvS(nm,ix,doL,skd)
end
local function OnCN(_,nT,_,_,cS,_,_,_,cIx,cB)
if IsT()or not Enb()then return end
if IsWL()then if not S.wCf then MkCf()end return end
local nt=Str(nT,""):upper()
if not REFS[nt]and nt~="YOU_LEFT"and nt~="YOU_JOINED"and nt~="YOU_CHANGED"then return end
if(nt=="YOU_JOINED"or nt=="YOU_CHANGED")and OptN(cIx)==0 then return end
if S.cap and nt=="YOU_LEFT"then S.cap=false;if not S.wCf then S.man=false end;EmN();if not S.ch and not S.lock and not S.lDef then SchW(false)end end
local cn=NtCh(cS,cB);ChkF()
local ix=(cn~="")and FnS(cn)or nil
if not ix then
if S.lDef and nt=="YOU_JOINED"and LgRd()and not S.lSet then S.lSet,S.tLog=true,CT(S.tLog);S.tLog=After(2,StLg)end
return
end
if S.lDef and nt=="YOU_JOINED"then S.tLog,S.lDef,S.lSet,S.lDone=CT(S.tLog),false,false,true end
local nm=SlN(ix);if not nm then return end
local lw=nm:lower();ExpL(ix)
if B.id=="wuber"and ScT(lw)and(not S.ch or lw~=S.ch:lower())then return end
local iLk=(S.lS~=nil and S.lS==ix)
local iNx=((S.nS~=nil and S.nS==ix)or(S.nPS~=nil and S.nPS==ix))
local wh=(nt=="WRONG_PASSWORD"or nt=="CHANNEL_PASSWORD_REQUEST"or nt=="BANNED")and"lock"or(nt=="NOT_ALLOWED_IN_CHANNEL"and"refused"or false)
if iLk then
if nt=="YOU_JOINED"or nt=="YOU_CHANGED"then
HdC(nm);M.ld(nm);S.tLE=CT(S.tLE);S.tLE=After(10,function()S.tLE=nil;if S.lC==nm then M.el(false,"silent")end end);return
end
if nt=="YOU_LEFT"and(M.lq()or OS.WasRecentOwnLeave(nm,2))then return end
if wh=="lock"then HdP()end
M.el(false,wh or"silent");return
end
if iNx then
if nt=="YOU_JOINED"or nt=="YOU_CHANGED"then
local wJ,isV=(S.nx~=nil and S.nx:lower()==lw),(S.nPV or S.nV)and true or false
HdC(nm);M.cl(lw);S.nx,S.nS,S.nP,S.nPS,S.nV,S.nPV,S.tNx=nm,ix,nil,nil,isV,false,CT(S.tNx)
if isV and not wJ then S.nSw=Now();if not S.nB then M.sc()end end
EmN();return
end
if nt=="YOU_LEFT"and(M.lq()or OS.WasRecentOwnLeave(nm,2))then return end
if wh=="lock"then HdP()end
if nt=="NOT_ALLOWED_IN_CHANNEL"then S.pRf[lw]=true;if S.oEc>0 and S.oEc>=S.sJA then M.cp()end end
M.fn(nm,ix,wh,nt~="YOU_LEFT");return
end
if nt=="YOU_JOINED"or nt=="YOU_CHANGED"then
S.cap=false;if WubBlk()then return end
if IsLk()and S.slot~=ix then return end
local pvC,wSl,kS=S.pLv or S.ch,S.slot,(S.rSav and S.pJn and S.pJn:lower()==lw and S.wIdx==ix)
S.pJn,S.pLv,S.aCf,S.tPJ,S.tCf=nil,nil,nil,CT(S.tPJ),CT(S.tCf)
if S.slot~=ix then S.sJA,S.rSav,S.rEx=Now(),kS and true or false,false end
S.ch,S.slot,S.wIdx,S.wInit,S.man,S.wCf,S.skip[lw],S.hSkip[lw],S.tWk=nm,ix,ix,true,false,false,nil,nil,CT(S.tWk)
M.cl(lw)
if S.vSlot==ix then S.vSlot=nil end
if ix==1 and S.lOneAt==0 then S.lOneAt=Now()elseif ix>1 then S.lOneAt=0;if IsBc()and(wSl==1 or(S.lDu or 0)<=0)then S.lDu=M.dl(S.lN);M.sl()end end
if nt=="YOU_JOINED"then HdC(nm);LvOld(pvC,lw)end
if not S.lock then ArmE(S.ch,ix);if S.pSl~=ix then S.pSl=ix;B:Ping()end end
if nt=="YOU_JOINED"and IsBc()then B:BroadcastShift(OS.Driver.GetShift())end
EmN();return
end
if nt=="YOU_LEFT"and((S.slot~=nil and ix~=S.slot)or(S.slot==nil and IsSk(lw))or M.lq())then return end
if nt=="YOU_LEFT"and OS.WasRecentOwnLeave(nm,2)then
if S.slot==ix and Ci(nm)<=0 then S.ch,S.slot,S.lock,S.pSl=nil,nil,false,nil;B.ResetReachProofs();S.wIdx,S.nJn=ix,0;JnPg();EmN()end
return
end
if wh=="lock"then HdP()end
FlSl(ix,nt~="YOU_LEFT",wh)
end
local function OnPw(_,ch)
if IsT()or not Enb()or IsWL()then return end
local i=FnS(StCP(ch));if not i then return end
local nm=SlN(i)
if B.id=="wuber"and nm and ScT(nm:lower())and(not S.ch or nm:lower()~=S.ch:lower())then return end
HdP()
if S.lS==i then M.el(false,"lock");return end
if S.nS==i or S.nPS==i then M.fn(nm,i,"lock",true);return end
FlSl(i,true,"lock")
end
local function OnCU(_,nT,tg,_,cS,_,_,_,_,cB)
if IsT()or not Enb()or IsWL()then return end
local nt=Str(nT,""):upper()
if nt~="PASSWORD_CHANGED"and nt~="PLAYER_KICKED"and nt~="PLAYER_BANNED"and nt~="BANNED"then return end
local ix=FnS(NtCh(cS,cB));if not ix then return end
local nm=SlN(ix)
if B.id=="wuber"and nm and ScT(nm:lower())and(not S.ch or nm:lower()~=S.ch:lower())then return end
local hit=false
if nt~="PASSWORD_CHANGED"then
if IsSec(tg)then return end
local t=Str(tg,"");hit=(t~=""and Key(t)==Key(PNm()))
else
HdP()
hit=(S.slot==ix or S.lS==ix or S.nS==ix or S.nPS==ix or(S.pJn and nm and S.pJn:lower()==nm:lower()))
end
if not hit then return end
if S.lS==ix then M.el(false,"lock");return end
if S.nS==ix or S.nPS==ix then M.fn(nm,ix,"lock",true);return end
FlSl(ix,nt=="PASSWORD_CHANGED","lock")
end
local function OnSy(_,msg)
if not H or IsSec(msg)or IsT()or not Enb()then return end
local s=Str(msg,"");if s==""then return end
if OS.IsChannelCapMessage(s)then MkCp();return end
local ms=OS.MatchPlayerNotFound(s)or nil;if not ms then return end
local k=Key(ms);if k==""then return end
local nw=Now();PrnM(nw);PutC(S.off,"ofN",k,nw+360,360,true,nw);S.gsp[k],S.dWire[k]=nil,nil
for i=#S.wdQ,1,-1 do if S.wdQ[i]and S.wdQ[i].key==k then trem(S.wdQ,i)end end
H.RemoveDriver(B.id,ms)
if not H.IsEnabled("native")and(PRI or not(PID and H.IsEnabled(PID)))then OS.Emit("DRIVER_UNREACHABLE",ms)end
end
OS.RegisterEvent("CHAT_MSG_ADDON",function(_,px,m,d,s,_,_,li,ch)if not IsT()and Str(px,"")==B.prefix then B.HandleMessage(m,d,s,OS.ResolveAddonChan(li,ch))end end)
OS.RegisterEvent("CHAT_MSG_CHANNEL_NOTICE",OnCN)
OS.RegisterEvent("CHAT_MSG_CHANNEL_NOTICE_USER",OnCU)
OS.RegisterEvent("CHANNEL_PASSWORD_REQUEST",OnPw)
OS.RegisterEvent("CHAT_MSG_SYSTEM",OnSy)
for _,ev in ipairs({"PLAYER_REGEN_ENABLED","ADDON_RESTRICTION_STATE_CHANGED","ZONE_CHANGED_NEW_AREA"})do OS.RegisterEvent(ev,ResD)end
OS.RegisterEvent("PLAYER_ENTERING_WORLD",function()S.lEnd=Now();ResD()end)
OS.RegisterEvent("LOADING_SCREEN_ENABLED",function()
S.inLoad,S.pEcho,S.pWalk=true,S.tEc~=nil,(S.tWk~=nil or S.tPJ~=nil)
S.pJn,S.nC,S.nP,S.nPS,S.nPV=nil,0,nil,nil,false
S.tEc,S.tWk,S.tPJ,S.tCf,S.tVE,S.tNC,S.tLook,S.tLE,S.tNx,S.tNxC=CT(S.tEc),CT(S.tWk),CT(S.tPJ),CT(S.tCf),CT(S.tVE),CT(S.tNC),CT(S.tLook),CT(S.tLE),CT(S.tNx),CT(S.tNxC)
end)
OS.RegisterEvent("LOADING_SCREEN_DISABLED",function()
S.inLoad,S.lEnd=false,Now();if IsT()or not Enb()then S.pEcho,S.pWalk=false,false;return end
if S.lC then M.el(false,"cap")end
local pe,pw=S.pEcho,S.pWalk;S.pEcho,S.pWalk=false,false
if not S.lock and not S.cap then if pe and S.ch and Ci(S.ch)>0 then ArmE(S.ch,S.slot)elseif pw then SchW(false)end end
if IsBc()and not S.lC then
if S.slot and S.slot>1 and not S.tLook then M.sl()end
if not S.nx and not S.nP and not S.tNx then S.tNx=After(JG,function()S.tNx=nil;M.sn()end)end
end
ResD()
end)
OS.RegisterEvent("PLAYER_LOGIN",function()
if IsT()or not(OS.AdapterHost and OS.AdapterHost.IsEnabled(B.id))then return end
ChkF(true);if WubBlk()then return end
if LgRd()then StLg()
else S.lDef,S.lSet,S.lDone,S.tLog=true,false,false,CT(S.tLog);S.tLog=After(8,StLg)end
end)
OS.AdapterHost.Register(B)
return B
end
local WS,PR=WSCAN,OS.Print
local function AT(s,f)local k=#WS.t+1;WS.t[k]=After(s,function()WS.t[k]=nil;if WS.a then f()end end)end
function OS.StopWuberScan(rn)
if not WS.a then PR("No Wuber scan.");return false end
for k,t in pairs(WS.t)do CT(t);WS.t[k]=nil end
local sc,rl,jn,an,tm,ln=OS.GetChannelSlotStats(),WS.r~=""and WS.r or"Auto",0,0,0,0
PR("Wuber 12-slot scan "..(rn or"complete (60s)").." ["..rl.." "..WS.f.."]:")
for i=1,12 do
local e=WS.s[i];if Ci(e.n)>0 then e.j=true elseif OS.IsChannelDisabled(e.n)then e.d=true end
if e.j then jn=jn+1 end;if e.mn>0 then an,tm=an+1,tm+e.mn end
local st=e.c and("CAP ("..sc.count.."/"..sc.cap..")")or(e.r and OS.RefusalText(e.r))or(e.d and not e.j and"Disabled slot")or(e.j and"OK"or"Not joined")
local ct=(e.j or e.mn>0 or e.on>0 or e.pn>0)and(" - "..e.mn.." "..rl.." drv"..(#e.sm>0 and(" ("..tcat(e.sm,", ")..")")or"")..(e.on>0 and(", "..e.on.." other-rs")or"")..(e.pn>0 and(", "..e.pn.." peers")or""))or""
PR("#"..i.." "..e.n..(e.p and" (active)"or"")..": "..st..ct)
end
for lw,nm in pairs(WS.x)do WS.l[lw]=Now()+5;if OS.LeaveChan(nm)then ln=ln+1 end end
WS.a,WS.x,WS.p,WS.b=false,{},{},{}
PR("Summary: "..jn.."/12 joined, "..an.." active ("..tm.." drv). Left "..ln.." temp.");return true
end
function OS.StartWuberScan()
local f,tm,cb=Fac(),IsT(),OS.InCombat()or IsCB()
if tm or cb or(f~="A"and f~="H")or WS.a then PR(tm and"Off Test Mode."or(WS.a and"Scan active."or"Blocked in combat/PvP."));return false,tm and"test_mode"or(WS.a and"running"or(cb and"restricted"or"no_faction"))end
OS.RegisterPrefix("WUBER");WS.a,WS.p,WS.x,WS.l,WS.s,WS.b,WS.t,WS.f,WS.r,WS.c=true,{},{},{},{},{},{},f,OS.DetectRuleset(),OS.RulesetCode()
local js=0;for i=1,12 do
local nm="Wuber"..CW[i]..f;local lw,e=nm:lower(),{n=nm,md={},mn=0,od={},on=0,pr={},pn=0,sm={}};WS.s[i],WS.b[lw]=e,e
if Ci(nm)>0 then WS.p[lw],e.p,e.j=true,true,true elseif OS.IsChannelDisabled(nm)then WS.p[lw],e.p,e.d=true,true,true
else js=js+1;local function DJ()if OS.GetChannelSlotStats().full then e.c=true;return end;WS.x[lw]=nm;local c,je=OS.JoinChan(nm);if je=="channel_cap"then e.c,WS.x[lw]=true,nil elseif c and c>0 then e.j=true;HdC(nm)end end;if js==1 then DJ()else AT((js-1)*0.25,DJ)end end
AT(3.5+(i-1)*0.25,function()local c=Ci(nm);if c>0 then e.j=true;OS.SendAddonMsg("WUBER","Q~1~1~~~~~~"..OS.VERSION.."~"..OS.NewId():sub(1,4),"CHANNEL",c)end end)
end
AT(60,function()OS.StopWuberScan("complete (60s)")end);PR("Scanning 12 Wuber slots (60s)... /os scanwuber stop");return true
end
OS.RegisterEvent("CHAT_MSG_ADDON",function(_,px,m,d,sn,_,_,li,cn)
local e=WS.a and px=="WUBER"and Str(d,""):upper()=="CHANNEL"and not IsSec(m)and WS.b[StCP(OS.ResolveAddonChan(li,cn)):lower()]
local s=e and Str(m,"")or"";if s==""or#s>255 then return end;local p=OS.Split(s,"~");if not p[1]or Num(p[2],0)~=OS.PROTO then return end
local rs=FullName(sn);local w,sk=Clean(rs),Key(rs);if w==""or sk==""then return end;if OS.IsSelf(rs)then e.j=true;return end
if p[1]=="D"then
if Str(p[12],""):upper():sub(1,1)~=WS.f then return end
local tg,rc=Str(p[34],""),Str(p[31],""):upper();if rc==""then local rr=OS.ParseRuleset(p[17]);rc=rr~=""and OS.RulesetCode(rr)or(tg:match("^[A-Ja-j]%d+$")and tg:sub(1,1):upper()or"")end
if WS.c~=""and rc~=""and rc:match("^[A-J]$")and rc~=WS.c and not(tg~=""and OS.SameServerClaim(tg))then if not e.od[sk]then e.od[sk],e.on=true,e.on+1 end
elseif not e.md[sk]then e.md[sk],e.mn=true,e.mn+1;if#e.sm<3 then e.sm[#e.sm+1]=w end end
elseif(p[1]=="Q"or p[1]=="X"or p[1]=="W")and not e.pr[sk]then e.pr[sk],e.pn=true,e.pn+1 end
end)
OS.RegisterEvent("CHAT_MSG_CHANNEL_NOTICE",function(_,nr,_,_,cS,_,_,_,_,cB)local e=WS.a and WS.b[NtCh(cS,cB):lower()];local nt=e and Str(nr,""):upper();if nt=="YOU_JOINED"or nt=="YOU_CHANGED"then e.j=true;HdC(e.n)elseif nt and REFS[nt]then e.r=nt;if nt=="WRONG_PASSWORD"or nt=="CHANNEL_PASSWORD_REQUEST"then HdP()end end end)
OS.RegisterEvent("CHANNEL_PASSWORD_REQUEST",function(_,ch)local e=WS.a and WS.b[StCP(ch):lower()];if e then e.r="CHANNEL_PASSWORD_REQUEST";HdP()end end)
OS.CreateWuberCompatBridge({
id="wuber",label="Wuber Bridge (WUBER)",prefix="WUBER",
chanPrefix="Wuber",legacyChan="wubernet",addonName="Wuber",
minPrice=10000,useHelper=true,
liveDbKey="wuberLiveChannel",knownDbKey="wuberKnownDrivers",orderDbKey="wuberOrderLast",
peerBridgeId="wyft",isPrimaryWhisperOwner=true,
})
