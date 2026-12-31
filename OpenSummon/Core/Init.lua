local addonName,OS=...
if type(OS)~="table"then OS={}end
_G.OpenSummon=OS
local type,pcall,pairs,tostring,tonumber,next,select=type,pcall,pairs,tostring,tonumber,next,select
local floor,max,min,huge=math.floor,math.max,math.min,math.huge
local tconcat,tremove,sbyte,schar=table.concat,table.remove,string.byte,string.char
local function IsFn(v)return type(v)=="function"end
local function IsTbl(v)return type(v)=="table"end
local function IsStr(v)return type(v)=="string"end
local function IsNum(v)return type(v)=="number"end
local function Trim(s)return s:match("^%s*(.-)%s*$")or""end
OS.NAME,OS.DISPLAY_NAME,OS.PROTO,OS.SOUL_SHARD_ID=addonName or"OpenSummon","OpenSummons",1,6265
OS.VERSION="0.4.2"
local function IsSecret(v)
 if v==nil then return false end
 local fn=issecretvalue
 return type(fn)=="function"and fn(v)and true or false
end
local function NS(v)return not IsSecret(v)end
OS.IsSecret=IsSecret
function OS.Plain(v,fb)if IsSecret(v)then return fb end;return v end
local function Str(v,fb)
 if IsSecret(v)then return fb or""end
 local t=type(v)
 if t=="string"then return v end
 if t=="number"or t=="boolean"then return tostring(v)end
 return fb or""
end
OS.Str=Str
local function OptNum(v)
 if v==nil or IsSecret(v)then return nil end
 local n=type(v)=="number"and v or tonumber(v)
 if n==nil or n~=n or n==huge or n==-huge then return nil end
 return n
end
OS.OptNum=OptNum
local function Num(v,fb)local n=OptNum(v);if n==nil then return fb or 0 end;return n end
OS.Num=Num
function OS.TruncUtf8(s,maxBytes)
 local str,lim=Str(s,""),floor(Num(maxBytes,0))
 if lim<=0 then return""end
 if#str<=lim then return str end
 local cut,nb=lim,sbyte(str,lim+1)
 if nb and nb>=128 and nb<=191 then
  while cut>0 do
   local b=sbyte(str,cut)
   cut=cut-1
   if not b or b<128 or b>191 then break end
  end
 end
 return cut<=0 and""or str:sub(1,cut)
end
function OS.Sanitize(v,maxLen)
 if v==nil or IsSecret(v)then return""end
 if v==""then return""end
 local s=Str(v,"")
 if s==""then return""end
 if sbyte(s,1)==32 or sbyte(s,#s)==32 or s:find("  ",1,true)or s:find("[%c~|]")then
  s=Trim(s:gsub("[%c~|]"," "):gsub("%s+"," "))
 end
 if maxLen and#s>maxLen then s=Trim(OS.TruncUtf8(s,maxLen))end
 return s
end
local function CleanFull(s)
 if s==""or not s:find("[%c~|%s]")then return s end
 return Trim(s:gsub("[%c~|]"," "):gsub("%s+"," "))
end
function OS.FullName(name)return CleanFull(Str(name,""))end
local function FoldLower(s)
 local low=s:lower()
 if not low:find("[\195\208]")then return low end
 return(low:gsub("([\195\208])([\128-\191])",function(a,b)
  local b1,b2=sbyte(a),sbyte(b)
  if b1==195 then if b2>=128 and b2<=158 and b2~=151 then return"\195"..schar(b2+32)end
  elseif b2==129 then return"\209\145"
  elseif b2>=144 and b2<=159 then return"\208"..schar(b2+32)
  elseif b2>=160 and b2<=175 then return"\209"..schar(b2-32)end
 end))
end
local function RawRealmVal(fn)
 if not IsFn(fn)then return""end
 local ok,r=pcall(fn)
 return(ok and NS(r)and IsStr(r)and r~="")and r or""
end
local function SplitDash(s)
 local d=s:find("-",1,true)
 if not d then return nil end
 return Trim(s:sub(1,d-1)),Trim(s:sub(d+1))
end
local cRR,cRC=nil,nil
local function GetOwnRealmComp()
 local own=OS.PlayerRealm()
 if own==""or own=="Unknown"then return nil end
 if own~=cRR then cRR,cRC=own,FoldLower(own):gsub("[%s'%-]+","")end
 return cRC~=""and cRC or nil
end
local function StripOwnRealm(full)
 if not full:find("-",1,true)then return full,false end
 local w,st=full,false
 local tail=Trim(w:gsub("%-[Cc][Aa][Mm][Ww][Oo][Ww][%w%s_%-]*$",""))
 if tail~=""and tail~=w then w,st=tail,true end
 local tr=Trim(w:gsub("%s*%-+$",""))
 if tr~=""and tr~=w then w,st=tr,true end
 local un=Trim(w:gsub("%s*%-[Uu][Nn][Kk][Nn][Oo][Ww][Nn]$",""))
 if un~=""and un~=w then w,st=un,true end
 local tw=w:match("^(%S+ [^%s%-]+)%-.+$")
 if tw then return tw,true end
 local b,t=w:match("^(.-)%-([^%-]+)$")
 if b and t then
  b,t=Trim(b),Trim(t)
  if b~=""and t:find("%d")then
   local tl=t:lower()
   if tl:find("realm%d")or tl:find("^eu%d")or tl:find("^us%d")then return b,true end
  end
 end
 local oc=GetOwnRealmComp()
 if oc then
  local pos=1
  while true do
   local d=w:find("-",pos,true)
   if not d then break end
   local b,r=Trim(w:sub(1,d-1)),Trim(w:sub(d+1))
   if b~=""and r~=""and FoldLower(r):gsub("[%s'%-]+","")==oc then return b,true end
   pos=d+1
  end
 else
  local hw=w:match("^([^%s%-]+%-[^%s%-]+)%-.+$")
  if hw then return hw,true end
 end
 return w,st
end
function OS.AltRealmlessKey(k)
 if not IsStr(k)or k==""then return nil end
 if k:find(" ",1,true)then return(k:gsub("%s+","-"))end
 if k:find("-",1,true)and GetOwnRealmComp()==nil then return(k:gsub("%-"," "))end
 return nil
end
function OS.CleanName(name)
 local full=OS.FullName(name)
 if full==""then return""end
 return(StripOwnRealm(full))
end
function OS.Key(name)
 local s=Str(name,"")
 if s==""then return""end
 if not s:find("[%c~|%s%-\195\208]")then return s:lower()end
 local full=CleanFull(s)
 if full==""then return""end
 local low=FoldLower((StripOwnRealm(full)))
 local b,r=SplitDash(low)
 if b then
  r=r:gsub("[%s'%-]+","")
  if b~=""and r~=""then return b.."-"..r end
  if b~=""then return b end
 end
 return low
end
function OS.IsSelf(name)
 local pk=OS.Key(OS.PlayerName())
 if pk==""then return false end
 local k=OS.Key(name)
 if k==""then return false end
 if k==pk then return true end
 if not IsStr(name)or not name:find("-",1,true)then return false end
 if pk:find(" ",1,true)then
  local pd=pk:gsub("%s+","-")
  if k==pd then return true end
  local raw=FoldLower(OS.CleanName(name))
  return raw==pd or raw:sub(1,#pk+1)==(pk.."-")or raw:sub(1,#pd+1)==(pd.."-")
 end
 return false
end
function OS.CompactTarget(name,forSlash)
 local s=OS.CleanName(name)
 if s==""then return""end
 local b,r=SplitDash(s)
 if b then
  r=r:gsub("[%s'%-]+","")
  if b~=""and r~=""then return(forSlash and(b:gsub("%s+","-"))or b).."-"..r end
  s=b~=""and b or s
 end
 return forSlash and(s:gsub("%s+","-"))or s
end
function OS.UnitFullNameKey(unit)
 if not IsFn(UnitName)then return nil,nil end
 local ok,nm,r=pcall(UnitName,unit)
 if not ok or IsSecret(nm)or not IsStr(nm)or nm==""then return nil,nil end
 local full=nm
 if NS(r)and IsStr(r)and r~=""then
  full=nm..(GetOwnRealmComp()==nil and" "or"-")..r
 elseif IsSecret(r)then return nil,nil end
 local k=OS.Key(full)
 return k~=""and k or nil,full
end
function OS.Split(str,delim)
 local out,s={},Str(str,"")
 if s==""then return out end
 local sep,st,i=delim or"~",1,1
 while true do
  local p=s:find(sep,st,true)
  if not p then out[i]=s:sub(st);break end
  out[i],st,i=s:sub(st,p-1),p+#sep,i+1
 end
 return out
end
local idC,ID_A=0,"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"
function OS.NewId()
 idC=idC+1
 local seed,ch=floor((OS.Now()*1000)%2147483647)+idC*7919,{}
 for i=1,6 do
  seed=(seed*1103515245+12345)%2147483647
  local p=(seed%#ID_A)+1
  ch[i]=ID_A:sub(p,p)
 end
 return tconcat(ch)
end
function OS.Now()
 if IsFn(GetTime)then local ok,t=pcall(GetTime);if ok and NS(t)and IsNum(t)then return t end end
 return IsFn(time)and time()or 0
end
function OS.Epoch()
 if IsFn(time)then local ok,t=pcall(time);if ok and NS(t)and IsNum(t)then return t end end
 return floor(OS.Now())
end
function OS.CurrentHour()return floor(OS.Epoch()/3600)end
function OS.FormatMoney(copper,zLbl)
 local c=floor(Num(copper,0))
 if c<=0 then return zLbl or"Ask"end
 local g,s,cp=floor(c/10000),floor((c%10000)/100),c%100
 if g>0 then return s>0 and(g.."g "..s.."s")or(g.."g")end
 if s>0 then return cp>0 and(s.."s "..cp.."c")or(s.."s")end
 return cp.."c"
end
function OS.ParseMoney(text)
 local s=Trim(Str(text,""):lower())
 if s==""or s=="ask"or s=="free"or s=="0"or s:sub(1,1)=="-"then return 0 end
 local prev
 repeat prev=s;s=s:gsub("(%d),(%d%d%d)(%D)","%1%2%3"):gsub("(%d),(%d%d%d)$","%1%2")until s==prev
 s=s:gsub(",",".")
 local tot,hit=0,false
 local function Add(pat,m)
  local x=s:match(pat)
  if not x then return end
  local v=OptNum(x)
  if v and v>0 then tot=tot+min(999999999,floor(v*m+(m>1 and 0.5 or 0)))end
  hit=true
 end
 Add("(%d+%.?%d*)%s*g",10000);Add("(%d+%.?%d*)%s*s",100);Add("(%d+)%s*c",1)
 if not hit and s:find("^%d+%.?%d*$")then local pl=OptNum(s);if pl and pl>0 then tot=min(999999999,floor(pl*10000+0.5))end end
 if tot~=tot or tot==huge or tot==-huge then return 0 end
 return max(0,min(999999999,tot))
end
local TPL_K={rider=true,driver=true,dest=true,price=true}
function OS.FormatTemplate(tpl,vars,maxB)
 local raw,v=Str(tpl,""):gsub("[%c|]"," "),IsTbl(vars)and vars or{}
 local out=raw:gsub("{(%a+)}",function(k)
  if not TPL_K[k]then return"{"..k.."}"end
  local val=v[k]
  if val==nil then return""end
  if k=="price"and IsNum(val)then return OS.FormatMoney(val)end
  return Trim(Str(val,""):gsub("[%c|]"," "):gsub("%s+"," "))
 end)
 out=Trim(out:gsub("[%c|]"," "):gsub("%s+"," "))
 return(maxB and maxB>0)and OS.TruncUtf8(out,maxB)or out
end
local R_DEF={{"Combat",0,"combat"},{"Encounter",1,"encounter"},{"ChallengeMode",2,"challenge"},{"PvPMatch",3,"pvp"},{"Map",4,"map"}}
local R_RSN={[0]="combat","encounter","challenge","pvp","map"}
local function SafeFlag(fn,arg)
 if not IsFn(fn)then return false end
 local ok,v
 if arg~=nil then ok,v=pcall(fn,arg)else ok,v=pcall(fn)end
 return(ok and NS(v)and v)and true or false
end
function OS.InCombat()return SafeFlag(InCombatLockdown)or SafeFlag(UnitAffectingCombat,"player")end
function OS.PlayerClassAndLevel()
 local cls,lvl="",0
 if IsFn(UnitClass)then local ok,_,c=pcall(UnitClass,"player");if ok and NS(c)and IsStr(c)then cls=c:upper()end end
 if IsFn(UnitLevel)then local ok,l=pcall(UnitLevel,"player");if ok and NS(l)and IsNum(l)and l==l then lvl=max(0,floor(l))end end
 return cls,lvl
end
function OS.IsQuickRideEligible()local c,l=OS.PlayerClassAndLevel();return c=="WARLOCK"and l>=20 end
local cRE,cRL=nil,nil
local function GetRestrList(et)
 if cRL~=nil and cRE==et then return cRL end
 local list,chk={},{}
 for i=1,#R_DEF do
  local d=R_DEF[i]
  local c=OptNum(et and et[d[1]]or nil)or d[2]
  chk[c],list[#list+1]=true,{code=c,reason=d[3]}
 end
 if et then
  for nm,rc in pairs(et)do
   local c=OptNum(rc)
   if c~=nil and not chk[c]then chk[c],list[#list+1]=true,{code=c,reason=R_RSN[c]or tostring(nm):lower()}end
  end
 end
 cRE,cRL=et,list
 return list
end
function OS.IsRestricted()
 if OS.InCombat()then return true,"combat"end
 if IsTbl(C_ChatInfo)and SafeFlag(C_ChatInfo.InChatMessagingLockdown)then return true,"lockdown"end
 if IsTbl(C_RestrictedActions)and IsFn(C_RestrictedActions.IsAddOnRestrictionActive)then
  local et=(IsTbl(Enum)and NS(Enum)and IsTbl(Enum.AddOnRestrictionType)and NS(Enum.AddOnRestrictionType))and Enum.AddOnRestrictionType or nil
  local list=GetRestrList(et)
  for i=1,#list do
   local ok,act=pcall(C_RestrictedActions.IsAddOnRestrictionActive,list[i].code)
   if ok and NS(act)and act then return true,list[i].reason end
  end
 end
 return false,nil
end
function OS.PlayerName()
 if IsFn(UnitName)then
  local ok,n,r=pcall(UnitName,"player")
  if ok and NS(n)and IsStr(n)and n~=""then
   local full=n
   if NS(r)and IsStr(r)and r~=""and GetOwnRealmComp()==nil then
    full=n.." "..r
   end
   local cl=OS.CleanName(full)
   if cl~=""then return cl end
  end
 end
 return"Unknown"
end
function OS.PlayerFaction()
 if IsFn(UnitFactionGroup)then
  local ok,g=pcall(UnitFactionGroup,"player")
  if ok and NS(g)then if g=="Horde"or g=="H"then return"H"elseif g=="Alliance"or g=="A"then return"A"end end
 end
 return""
end
local lRR,lCR=nil,""
function OS.PlayerRealm()
 local r=RawRealmVal(GetNormalizedRealmName)
 if r==""then r=RawRealmVal(GetRealmName)end
 if r==""then return""end
 if r~=lRR then lRR,lCR=r,OS.Sanitize(r)end
 return lCR
end
function OS.ServerId()
 if IsFn(UnitGUID)then
  local ok,raw=pcall(UnitGUID,"player")
  if ok and NS(raw)then
   local g=OS.Plain(raw,nil)
   if IsStr(g)then local id=tonumber(g:match("^Player%-(%d+)%-")or"");if id and id>0 and id<10000000 then return id end end
  end
 end
 return nil
end
local RS_TO_C={
["EU-PVE"]="A",["EU-PVP"]="B",["EU-RP"]="C",["EU-RP-PVP"]="D",["EU-RPPVP"]="D",["EU-HC"]="E",
["US-PVE"]="F",["US-PVP"]="G",["US-RP"]="H",["US-RP-PVP"]="I",["US-RPPVP"]="I",["US-HC"]="J",
}
local C_TO_RS={A="EU-PvE",B="EU-PvP",C="EU-RP",D="EU-RP-PvP",E="EU-HC",F="US-PvE",G="US-PvP",H="US-RP",I="US-RP-PvP",J="US-HC"}
local SRV_RS={}
for c,ids in pairs({
A={6841,6855,6937,6939,6941,6945,6947,6949},
B={6842,6856,6938,6940,6942,6946,6948,6950},
D={6943,6951},
F={6794,6796,6797,6921,6923,6925,6929,6931,6933},
G={6798,6800,6801,6922,6924,6926,6930,6932,6934},
H={6928,7055},
I={6927,6935},
})do for i=1,#ids do SRV_RS[ids[i]]=c end end
local R_TOK={rppvp="RP-PVP",hardcore="HC",hc="HC",pvp="PVP",pve="PVE",normal="PVE",rp="RP"}
function OS.RulesetFromCode(c)return C_TO_RS[Str(c,""):upper()]or""end
function OS.ParseRuleset(raw)
local s=Trim(Str(raw,""));if s==""then return""end
local up=s:upper()
if C_TO_RS[up]then return C_TO_RS[up]end
local dc=RS_TO_C[up];if dc then return C_TO_RS[dc]end
local lw=s:lower():gsub("roleplay","rp"):gsub("rp[%s%-]+pvp","rppvp")
local rg,rl=nil,nil
for tok in lw:gmatch("[%w%-]+")do
local t=tok:gsub("^%-+",""):gsub("%-+$","")
if not rg then rg=t:match("^(eu)%d*$")or t:match("^(us)%d*$")end
if R_TOK[t]then rl=R_TOK[t]end
end
if not(rg and rl)and not lw:find("%s")then
rg=rg or(lw:find("eu%d")and"eu"or(lw:find("us%d")and"us"or nil))
for _,k in ipairs({"rppvp","hardcore","normal","pve","pvp","rp","hc"})do
if lw:sub(-#k)==k then rl=rl or R_TOK[k];break end
end
end
local code=(rg and rl)and RS_TO_C[rg:upper().."-"..rl]or nil
return code and C_TO_RS[code]or""
end
function OS.DetectRuleset()
local sv=OS.db and OS.db.driver and Trim(Str(OS.db.driver.ruleset,""))or""
if sv~=""then local p=OS.ParseRuleset(sv);return p~=""and p or sv end
local rm=OS.ParseRuleset(OS.PlayerRealm());if rm~=""then return rm end
local sid=OS.ServerId()
if sid then
local wh=_G.WuberHelperData
if IsTbl(wh)and NS(wh)and IsTbl(wh.servers)and NS(wh.servers)then
local rs=OS.ParseRuleset(wh.servers[sid]or wh.servers[tostring(sid)])
if rs~=""then return rs end
end
if SRV_RS[sid]then return C_TO_RS[SRV_RS[sid]]end
local lr=OS.db and OS.db.stats and OS.db.stats.learnedRuleset
if IsTbl(lr)then local rs=OS.ParseRuleset(lr[sid]or lr[tostring(sid)]);if rs~=""then return rs end end
end
return""
end
function OS.RulesetCode(rs)
local raw=Trim(Str(rs,""));if raw==""then raw=OS.DetectRuleset()end
if raw==""then return""end
local p=OS.ParseRuleset(raw)
return RS_TO_C[(p~=""and p or raw):upper()]or""
end
function OS.SameServerClaim(tag)
local id=tonumber(Str(tag,""):upper():match("^[A-J@](%d+)$")or"")
local sid=OS.ServerId()
return(id~=nil and sid~=nil and id==sid)and true or false
end
local rsClaims,rsClaimN,rsClaimSid={},0,nil
function OS.NoteServerClaim(sk,tag)
local sid=OS.ServerId();if not sid or not IsStr(sk)or sk==""then return false end
local c,id=Str(tag,""):upper():match("^([A-J])(%d+)$")
if not c or tonumber(id)~=sid or not C_TO_RS[c]then return false end
if rsClaimSid~=sid then rsClaims,rsClaimN,rsClaimSid={},0,sid end
if rsClaims[sk]==nil then if rsClaimN>=64 then return false end;rsClaimN=rsClaimN+1 end
rsClaims[sk]=c
local cnt,top,topN,sec={},nil,0,0
for _,v in pairs(rsClaims)do cnt[v]=(cnt[v]or 0)+1 end
for v,n in pairs(cnt)do
if n>topN or(n==topN and top and v<top)then if top then sec=max(sec,topN)end;top,topN=v,n else sec=max(sec,n)end
end
if not top or topN<3 or topN<=2*sec then return false end
OS.EnsureDB();local st=OS.db.stats;if not IsTbl(st.learnedRuleset)then st.learnedRuleset={}end
local rs=C_TO_RS[top];if st.learnedRuleset[sid]==rs then return false end
st.learnedRuleset[sid]=rs
if IsFn(OS.Emit)then OS.Emit("NETWORKS_CHANGED");OS.Emit("DRIVERS_CHANGED")end
return true
end
local otherRs,otherRsN={},0
function OS.NoteOtherRuleset(nm)
local k=OS.Key(nm);if k==""then return end
local nw=OS.Now()
if otherRs[k]==nil then
if otherRsN>=250 then
local c,oK,oT=0,nil,nil
for ek,ts in pairs(otherRs)do if(nw-ts)>=600 or nw<ts then otherRs[ek]=nil else c=c+1;if not oT or ts<oT then oT,oK=ts,ek end end end
if c>=250 and oK then otherRs[oK],c=nil,c-1 end
otherRsN=c
end
otherRsN=otherRsN+1
end
otherRs[k]=nw
local h=OS.AdapterHost
if h and IsFn(h.RemoveDriver)then for _,id in ipairs({"native","wuber","wyft","sumunion"})do h.RemoveDriver(id,nm)end end
end
function OS.IsOtherRuleset(nm)
local k=OS.Key(nm);local ts=k~=""and otherRs[k]or nil
if not ts then return false end
local nw=OS.Now();if nw<ts or(nw-ts)>=600 then otherRs[k],otherRsN=nil,max(0,otherRsN-1);return false end
return true
end
function OS.ClearOtherRuleset(nm)
if nm==nil then otherRs,otherRsN={},0;return end
local k=OS.Key(nm);if k~=""and otherRs[k]~=nil then otherRs[k],otherRsN=nil,max(0,otherRsN-1)end
end
function OS.PlayerIsDead()return SafeFlag(UnitIsDeadOrGhost,"player")end
function OS.PlayerInInstance()
 if IsFn(IsInInstance)then local ok,v,t=pcall(IsInInstance);if ok and NS(v)and v then return true,Str(t,"instance")end end
 return false,nil
end
function OS.PlayerOnTaxi()return SafeFlag(UnitOnTaxi,"player")end
function OS.PlayerIsAFK()return SafeFlag(UnitIsAFK,"player")end
local function TryIC(fn)if IsFn(fn)then local ok,n=pcall(fn,OS.SOUL_SHARD_ID);if ok and NS(n)then return Num(n,0)end end end
function OS.ShardCount()return TryIC(GetItemCount)or(IsTbl(C_Item)and TryIC(C_Item.GetItemCount))or 0 end
local SOUNDS={request={"TELL_MESSAGE",3081},invite={"IG_PLAYER_INVITE",880},summon={"READY_CHECK",8960},arrived={"IG_QUEST_LIST_COMPLETE",878},cancel={"IG_QUEST_LIST_CLOSE",876}}
function OS.PlayAlert(kind)
 if not(OS.db and OS.db.driver and OS.db.driver.sounds)then return false end
 local e=SOUNDS[Str(kind,""):lower()]or SOUNDS.request
 local id=(IsTbl(SOUNDKIT)and IsNum(SOUNDKIT[e[1]]))and SOUNDKIT[e[1]]or e[2]
 if IsFn(PlaySound)then pcall(PlaySound,id,"Master")end
 if IsFn(FlashClientIcon)then pcall(FlashClientIcon)end
 return true
end
function OS.RegisterPrefix(pfx)
 local fn=(IsTbl(C_ChatInfo)and IsFn(C_ChatInfo.RegisterAddonMessagePrefix)and C_ChatInfo.RegisterAddonMessagePrefix)or(IsFn(RegisterAddonMessagePrefix)and RegisterAddonMessagePrefix)
 if fn then pcall(fn,pfx);return true end
 return false
end
local function IsThr(res)
 if not IsNum(res)then return false end
 local e=IsTbl(Enum)and Enum.SendAddonMessageResult or nil
 if IsTbl(e)and((e.AddonMessageThrottle~=nil and res==e.AddonMessageThrottle)or(e.ChannelThrottle~=nil and res==e.ChannelThrottle))then return true end
 return res==3 or res==8
end
local function EvalSend(ok,res)
 if not ok then return false,"error"end
 if IsSecret(res)then return false,"secret"end
 local e=IsTbl(Enum)and Enum.SendAddonMessageResult or nil
 if res==nil or res==true or res==((IsTbl(e)and IsNum(e.Success))and e.Success or 0)then return true,nil end
 if IsThr(res)then return false,"throttle"end
 if res==((IsTbl(e)and IsNum(e.AddOnMessageLockdown))and e.AddOnMessageLockdown or 11)then return false,"restricted"end
 if res==((IsTbl(e)and IsNum(e.InvalidChannel))and e.InvalidChannel or 7)then return false,"invalid_channel"end
 return false,res==false and"failed"or tostring(res)
end
function OS.IsTestMode()return(OS.db and OS.db.ui and OS.db.ui.testMode==true)and true or false end
function OS.SendAddonMsg(pfx,msg,ct,tgt)
 local p=Str(msg,"")
 if#p==0 or#p>255 then return false,"length"end
 if OS.IsTestMode()then return true,"test_mode"end
 if OS.IsRestricted()then return false,"restricted"end
 local fn=(IsTbl(C_ChatInfo)and IsFn(C_ChatInfo.SendAddonMessage)and C_ChatInfo.SendAddonMessage)or(IsFn(SendAddonMessage)and SendAddonMessage)
 if fn then return EvalSend(pcall(fn,pfx,p,ct,tgt))end
 return false,"unavailable"
end
local function PackChanList()return{GetChannelList()}end
local function ReadChanList()
 if not IsFn(GetChannelList)then return nil,3 end
 local ok,l=pcall(PackChanList)
 if not ok or not IsTbl(l)then return nil,3 end
 return l,(#l>=3 and(IsSecret(l[3])or type(l[3])=="boolean"))and 3 or 2
end
local disC,disAt={},-99
local function InvalDis()disAt=-99 end
local function FillDis(l,st,t)
 if l and st==3 then
  for i=1,#l-2,3 do local id,d=l[i],l[i+2];if NS(id)and IsNum(id)and NS(d)and d==true then t[id]=true end end
 end
 return t
end
local function IsChDis(id)
 local now=OS.Now()
 if now<disAt or(now-disAt)>=2 then disC,disAt={},now;local l,st=ReadChanList();FillDis(l,st,disC)end
 return disC[id]==true
end
OS.channelCap=20
function OS.GetChannelSlotStats()
 local list,step=ReadChanList()
 local cnt,dis=0,0
 if list then
  for i=1,#list,step do
   local id=list[i]
   if IsSecret(id)or(IsNum(id)and id>0)then
    cnt=cnt+1
    if step==3 and NS(list[i+2])and list[i+2]==true then dis=dis+1 end
   end
  end
 end
 local cap=max(1,floor(Num(OS.channelCap,20)))
 if cnt>cap then cap=cnt;OS.channelCap=cnt end
 return{count=cnt,disabled=dis,cap=cap,free=max(0,cap-cnt),full=cnt>=cap}
end
function OS.NoteChannelCapHit()OS.channelCap=max(1,OS.GetChannelSlotStats().count);return OS.channelCap end
local function NormCh(ch)return Trim(Str(ch,""):gsub("^%d+%.%s*","")):lower()end
local function FindChanRaw(ch)
 local tgt=NormCh(ch);if tgt==""then return 0,nil,false end
 if IsFn(GetChannelName)then
  local ok,id,nm=pcall(GetChannelName,ch)
  if ok and(IsSecret(id)or IsSecret(nm))then return 0,nil,false end
  if ok and IsNum(id)and id>0 then return id,Str(nm,ch),IsChDis(id)end
 end
 local list,step=ReadChanList()
 if list then
  for i=1,#list,step do
   local id,nm,d=list[i],list[i+1],(step==3 and list[i+2]or false)
   if NS(id)and NS(nm)and IsNum(id)and id>0 and IsStr(nm)and NormCh(nm)==tgt then return id,nm,(NS(d)and d==true)end
  end
 end
 if IsFn(GetChannelName)then
  for i=1,20 do
   local ok,id,nm=pcall(GetChannelName,i)
   if ok and NS(id)and NS(nm)and IsNum(id)and id>0 and IsStr(nm)and NormCh(nm)==tgt then return id,nm,IsChDis(id)end
  end
 end
 return 0,nil,false
end
function OS.GetChannelIdByName(ch)
 local id,nm,dis=FindChanRaw(ch)
 if id>0 and not dis then return id,nm end
 return 0,nil
end
function OS.IsChannelDisabled(ch)
 local id,_,dis=FindChanRaw(ch)
 return id>0 and dis==true
end
function OS.ResolveAddonChan(lid,ch)
 if ch~=nil and not IsSecret(ch)and IsStr(ch)then
  local tc=Trim(ch)
  if tc~=""then return tc end
 end
 local id=OptNum(lid)
 if id and id>0 and IsFn(GetChannelName)then
  local ok,_,nm=pcall(GetChannelName,floor(id))
  if ok and NS(nm)and IsStr(nm)then
   local tn=Trim(nm)
   if tn~=""then return tn end
  end
 end
 return ch
end
local function ChanBase(raw)local s=Str(raw,""):gsub("^%d+%.%s*","");return FoldLower(Trim(s:match("^(.-)%s*%-%s*")or s))end
local SB={}
for _,k in pairs({
 "services","trade (services)","handel (dienste)","handel (dienstleistungen)","dienste","dienstleistungen",
 "commerce (services)","comercio (servicios)","servicios","comércio (serviços)","serviços",
 "торговля (услуги)","Торговля (услуги)","Торговля (Услуги)","услуги","Услуги",
})do SB[k]=true end
OS.SERVICES_BASES=SB
local function BaseMatch(b,ndl)return b==ndl or(ndl=="services"and SB[b]==true)end
function OS.GetChannelIdBySubstr(sub)
 local ndl=FoldLower(Trim(Str(sub,"")));if ndl==""then return 0,nil end
 local list,step=ReadChanList();local dis=FillDis(list,step,{})
 if IsFn(GetChannelName)then
  for i=1,20 do
   local ok,id,nm=pcall(GetChannelName,i)
   if ok and NS(id)and NS(nm)and IsNum(id)and id>0 and IsStr(nm)and BaseMatch(ChanBase(nm),ndl)and not dis[id]then return id,nm end
  end
  local ok,id,nm=pcall(GetChannelName,sub)
  if ok and NS(id)and NS(nm)and IsNum(id)and id>0 then
   local s=Str(nm,sub);if BaseMatch(ChanBase(s),ndl)and not dis[id]then return id,s end
  end
 end
 if list then
  for i=1,#list,step do
   local id,nm,d=list[i],list[i+1],(step==3 and list[i+2]or false)
   if NS(d)and not d and NS(id)and NS(nm)and IsNum(id)and id>0 and IsStr(nm)and BaseMatch(ChanBase(nm),ndl)then return id,nm end
  end
 end
 return 0,nil
end
local function IsAddCh(ch)local l=NormCh(ch);return l:sub(1,10)=="opensummon"or l:sub(1,5)=="wuber"or l:sub(1,4)=="wyft"or l=="summonersunion"end
local function CanMutCh()if OS.IsRestricted()then return false end;local ii,t=OS.PlayerInInstance();return not(ii and(t=="pvp"or t=="arena"))end
local pLeaves,leftAt={},{}
function OS.CancelPendingLeave(ch)
 local s,hit=NormCh(ch),false;if s==""then return false end
 if s:sub(-1)=="*"then
  local p=s:sub(1,-2)
  if p~=""then for k in pairs(pLeaves)do if k:sub(1,#p)==p then pLeaves[k],hit=nil,true end end end
 elseif pLeaves[s]~=nil then pLeaves[s],hit=nil,true end
 return hit
end
function OS.WasRecentOwnLeave(ch,sec)
 local l=NormCh(ch);local ts=l~=""and leftAt[l]or nil;if not ts then return false end
 local d=OS.Now()-ts
 if d>=0 and d<=Num(sec,2)then return true end
 if d<0 or d>10 then leftAt[l]=nil end;return false
end
local function FlushLeaves()
 if OS.IsTestMode()or not CanMutCh()or not IsFn(LeaveChannelByName)then return end
 for k,ch in pairs(pLeaves)do pLeaves[k]=nil;if IsAddCh(ch)then leftAt[k]=OS.Now();InvalDis();pcall(LeaveChannelByName,ch)end end
end
function OS.JoinChan(ch)
 if IsSecret(ch)then return 0,"invalid"end
 local nm=Trim(Str(ch,""));if nm==""then return 0,"invalid"end
 pLeaves[nm:lower()]=nil
 if OS.IsTestMode()then return 99 end
 local rawId,rawNm,rawDis=FindChanRaw(nm)
 if rawId>0 and not rawDis then return rawId end
 if rawId==0 and OS.GetChannelSlotStats().full then return 0,"channel_cap"end
 if not CanMutCh()then return 0,"restricted"end
 local fn=(IsFn(JoinTemporaryChannel)and JoinTemporaryChannel)or(IsFn(JoinChannelByName)and JoinChannelByName)
 if fn then InvalDis();pcall(fn,rawNm or nm)end
 return OS.GetChannelIdByName(nm)
end
function OS.LeaveChan(ch)
 local nm=Trim(Str(ch,""));if nm==""or not IsAddCh(nm)then return false end
 if OS.IsTestMode()then return true end
 local l,_,rnm=nm:lower(),FindChanRaw(nm)
 local tgt=rnm or nm
 if not CanMutCh()then pLeaves[l]=tgt;return false end
 pLeaves[l]=nil
 if not IsFn(LeaveChannelByName)then return false end
 leftAt[l]=OS.Now();InvalDis();return pcall(LeaveChannelByName,tgt)and true or false
end
local cfOn,nfF,nfP,cF1,cP1,cF2,cP2=false
local function FmtPat(f,cap)return"^"..f:gsub("%%[1-9]%$[ds]","\1"):gsub("%%[ds]","\1"):gsub("([%^%$%(%)%.%[%]%*%+%-%?%%])","%%%1"):gsub("\1",cap).."$"end
function OS.MatchPlayerNotFound(msg)
 local s=Str(msg,"");if s==""then return nil end
 local f=OS.Plain(_G.ERR_CHAT_PLAYER_NOT_FOUND_S)
 if IsStr(f)and f~=""and(f:find("%%s")or f:find("%%[1-9]%$s"))then
  if f~=nfF then nfF,nfP=f,FmtPat(f,"(.+)")end
  local nm=s:match(nfP);if nm and nm~=""then return nm end
 end
 local q=s:match("No player named '(.+)' is currently playing")or s:match("No player named '(.+)'")or s:match("No player named ([^%.]+)")
 return(q and q~="")and q or nil
end
local function CapHit(s,g,cf,cp)
 if not IsStr(g)or g==""then return false,cf,cp end
 if s==g then return true,cf,cp end
 if g:find("%%[ds]")or g:find("%%[1-9]%$[ds]")then if g~=cf then cf,cp=g,FmtPat(g,".+")end;if s:match(cp)then return true,cf,cp end end
 return false,cf,cp
end
function OS.IsChannelCapMessage(msg)
 local s=Str(msg,"");if s==""then return false end
 local lw=s:lower()
 if lw:find("maximum number of channels",1,true)or lw:find("too many chat channels",1,true)then return true end
 local ok;ok,cF1,cP1=CapHit(s,OS.Plain(_G.ERR_TOO_MANY_CHAT_CHANNELS),cF1,cP1);if ok then return true end
 ok,cF2,cP2=CapHit(s,OS.Plain(_G.ERR_CHAT_CHANNEL_LIMIT_EXCEEDED),cF2,cP2);return ok
end
OS._suppressNotFoundUntil=0
local function ChatFn(uK,gF)return(IsTbl(ChatFrameUtil)and IsFn(ChatFrameUtil[uK])and ChatFrameUtil[uK])or(IsFn(gF)and gF)or nil end
local function EnsureChatFilters()
 if cfOn then return end
 local addFn=ChatFn("AddMessageEventFilter",ChatFrame_AddMessageEventFilter)
 if not addFn then return end
 cfOn=true
 pcall(addFn,"CHAT_MSG_CHANNEL_NOTICE",function(_,_,_,_,_,cf,_,_,_,_,cb)return IsAddCh(cb)or IsAddCh(cf)end)
 pcall(addFn,"CHAT_MSG_SYSTEM",function(_,_,msg)return OS.Now()<Num(OS._suppressNotFoundUntil,0)and OS.MatchPlayerNotFound(msg)~=nil end)
end
EnsureChatFilters()
function OS.HideAddonChannel(ch)
 EnsureChatFilters()
 local nm=Trim(Str(ch,""))
 if nm==""or not IsAddCh(nm)then return false end
 local remFn=ChatFn("RemoveChannel",ChatFrame_RemoveChannel)
 if not remFn then return false end
 local _,rnm=OS.GetChannelIdByName(nm)
 for i=1,max(1,floor(Num(NUM_CHAT_WINDOWS,10)))do
  local cf=rawget(_G,"ChatFrame"..i)
  if IsTbl(cf)then
   pcall(remFn,cf,nm)
   if rnm and rnm~=nm then pcall(remFn,cf,rnm)end
  end
 end
 return true
end
local function SafeCall(fn,...)
 local ok,err=pcall(fn,...)
 if not ok then local errs=_G.__OS_TEST_ERRORS;if IsTbl(errs)then errs[#errs+1]=tostring(err)end end
 return ok,err
end
local busL={}
function OS.On(ev,fn)
 if not IsFn(fn)then return end
 local l=busL[ev];if not l then l={};busL[ev]=l end;l[#l+1]=fn
end
function OS.Emit(ev,...)local l=busL[ev];if l then for i=1,#l do SafeCall(l[i],...)end end end
local function DeepCopyDefaults(dst,src)
 for k,v in pairs(src)do
  if IsTbl(v)then if not IsTbl(dst[k])then dst[k]={}end;DeepCopyDefaults(dst[k],v)
  elseif dst[k]==nil then dst[k]=v end
 end
end
OS.DEFAULTS={
 version=OS.VERSION,schemaVersion=2,blocklist={},
 adapters={native=true,wuber=true,wyft=true,chat=true,sumunion=true,demondash=false,oddjobs=false,muber=false},
 driver={
  dest="Orgrimmar",price=100000,seats=3,seatsMode="auto",ruleset="",
  minShards=1,note="",autoPause=true,holdInCombat=false,
  adText="WTS Summon to {dest} - {price} (OpenSummons)",adCooldown=900,
  partyCallout=true,partyText="Summoning {rider} to {dest} - click the portal!",
  sounds=true,crew={},autoInvite=true,acceptQuickRides=false,
  whisperKeyword="summon",whisperBack=false,
  thanksText="Thanks for riding with OpenSummons! Safe travels.",autoKickAfterThanks=true,
 },
 rider={
  favs={},letDown={},freeCooldown={},activeByChar={},
  autoLeaveOnCancel=false,autoAcceptInvite=true,autoThank=true,
  thanksText="Thanks for the summon!",bounty=nil,
 },
 history={rides=0,summons=0},
 stats={ignoredVigProofs=0,ignoredVigFlags=0,chatAdsSeen=0,servicesPosts=0,lastServicesPostAt=0,wuberLiveChannel={}},
 ui={minimapAngle=220,point="CENTER",x=0,y=0,activeTab="ride",showMinimap=true,showMapPins=true,testMode=false},
}
local function MigrateDB(db)
 if not IsTbl(db)then return db end
 db._osDefaultsApplied=nil
 if floor(Num(db.schemaVersion,1))<2 then
  db.version,db.schemaVersion=OS.VERSION,2
  if IsTbl(db.ui)and db.ui.activeTab=="fairness"then db.ui.activeTab="ride"end
  if not IsTbl(db.blocklist)then db.blocklist={}end
  if IsTbl(db.rider)then
   local nowE=OS.Epoch()
   if IsTbl(db.rider.hidden)then
    local bk=IsTbl(db.rider._hiddenBackupV1)and db.rider._hiddenBackupV1 or{}
    for k,v in pairs(db.rider.hidden)do
     if v then
      bk[k]=v
      local key=OS.Key(k)
      if key~=""and not IsTbl(db.blocklist[key])then db.blocklist[key]={name=tostring(k),role="driver",note="",ts=nowE}end
     end
    end
    db.rider._hiddenBackupV1,db.rider.hidden=bk,{}
   end
   if IsTbl(db.rider.letDown)then
    for k,v in pairs(db.rider.letDown)do
     if v==true then db.rider.letDown[k]=nowE elseif not IsNum(v)then db.rider.letDown[k]=nil end
    end
   end
  end
 else db.version=OS.VERSION end
 if IsTbl(db.rider)then
  if not IsTbl(db.rider.freeCooldown)then db.rider.freeCooldown={}end
  if IsTbl(db.rider.letDown)then
   local nowE=OS.Epoch()
   for k,v in pairs(db.rider.letDown)do
    if not IsNum(v)or v~=v or(nowE-v)>86400 then db.rider.letDown[k]=nil end
   end
  end
 end
 if IsTbl(db.driver)then
  if db.driver.price~=nil then db.driver.price=max(0,floor(Num(db.driver.price,100000)))end
  if db.driver.minShards~=nil then db.driver.minShards=max(0,floor(Num(db.driver.minShards,1)))end
  if db.driver.adCooldown~=nil then db.driver.adCooldown=max(300,min(1800,floor(Num(db.driver.adCooldown,900))))end
 end
 if IsTbl(db.blocklist)then for k,v in pairs(db.blocklist)do if not IsTbl(v)then db.blocklist[k]=nil end end end
 return db
end
function OS.EnsureDB()
 local db=_G.OpenSummonDB
 if not IsTbl(db)then db={};_G.OpenSummonDB=db end
 local u=db.ui
 if OS.db==db and db._osDefaultsApplied==true and db.schemaVersion==2
  and IsTbl(db.driver)and IsTbl(db.rider)and IsTbl(db.rider.freeCooldown)and IsTbl(db.stats)and IsTbl(u)
  and IsTbl(db.blocklist)and IsTbl(db.adapters)and IsTbl(db.history)then return db end
 if db.schemaVersion==nil and next(db)~=nil then MigrateDB(db)end
 DeepCopyDefaults(db,OS.DEFAULTS)
 db._osDefaultsApplied,OS.db=true,db
 return db
end
local function IncHist(k)
 if OS.IsTestMode()then return 0 end
 OS.EnsureDB()
 local h=OS.db.history;if not IsTbl(h)then h={rides=0,summons=0};OS.db.history=h end
 h[k]=floor(Num(h[k],0))+1;return h[k]
end
function OS.RecordRide()return IncHist("rides")end
function OS.RecordSummon()return IncHist("summons")end
function OS.Print(msg)
 local line="|cff38bdf8"..OS.DISPLAY_NAME.."|r: "..Str(msg,"")
 if IsTbl(DEFAULT_CHAT_FRAME)and IsFn(DEFAULT_CHAT_FRAME.AddMessage)then DEFAULT_CHAT_FRAME:AddMessage(line)
 elseif IsFn(print)then print(line)end
end
local evH,frame={},nil
if IsFn(CreateFrame)then
 frame=CreateFrame("Frame","OpenSummonEventFrame")
 frame:SetScript("OnEvent",function(_,ev,...)local l=evH[ev];if l then for i=1,#l do SafeCall(l[i],ev,...)end end end)
end
function OS.RegisterEvent(ev,fn)
 if not IsFn(fn)then return end
 local l=evH[ev]
 if not l then l={};evH[ev]=l;if frame and IsFn(frame.RegisterEvent)then pcall(frame.RegisterEvent,frame,ev)end end
 l[#l+1]=fn
end
function OS.FireWowEvent(ev,...)local l=evH[ev];if l then for i=1,#l do SafeCall(l[i],ev,...)end end end
local tks,aftQ={},{}
function OS.Every(iv,fn)
 if not IsFn(fn)then return nil end
 local e={interval=iv or 5,fn=fn,last=OS.Now()}
 tks[#tks+1]=e
 if IsTbl(C_Timer)and IsFn(C_Timer.NewTicker)then pcall(C_Timer.NewTicker,e.interval,function()SafeCall(fn)end)end
 return e
end
function OS.After(delay,fn)
 if not IsFn(fn)then return nil end
 local d=max(0,Num(delay,0))
 local e={due=OS.Now()+d,fn=fn,fired=false,cancelled=false}
 function e.Cancel()e.cancelled=true end
 local function Run()if not e.fired and not e.cancelled then e.fired=true;SafeCall(e.fn)end end
 e._run=Run
 if IsTbl(C_Timer)and IsFn(C_Timer.After)and pcall(C_Timer.After,d,Run)then return e end
 if#aftQ>=64 then
  local keep={}
  for i=1,#aftQ do local a=aftQ[i];if not a.fired and not a.cancelled then keep[#keep+1]=a end end
  aftQ=keep
 end
 aftQ[#aftQ+1]=e
 return e
end
function OS.RunTickers()
 local now=OS.Now()
 for i=1,#tks do local t=tks[i];if now-t.last>=t.interval then t.last=now;SafeCall(t.fn)end end
 if#aftQ>0 then
  local due,keep={},{}
  for i=1,#aftQ do
   local a=aftQ[i]
   if not a.fired and not a.cancelled then if now>=a.due then due[#due+1]=a else keep[#keep+1]=a end end
  end
  aftQ=keep
  for i=1,#due do due[i]._run()end
 end
end
local Outbox={BURST=6,RATE=1,MAX_QUEUE=40}
OS.ChannelOutbox=Outbox
local obTok,obLast,obBackoff,obQ,obByK,obPend=Outbox.BURST,OS.Now(),0,{},{},false
local function RefillOB()local now=OS.Now();if now>obLast then obTok,obLast=min(Outbox.BURST,obTok+(now-obLast)*Outbox.RATE),now end end
local function SchedOB(d)if not obPend then obPend=true;OS.After(max(0.25,Num(d,1)),function()obPend=false;Outbox.Drain()end)end end
local function PopHead(it)tremove(obQ,1);obByK[it.key]=nil end
function Outbox.Drain()
 local now=OS.Now()
 if#obQ==0 then return 0 end
 if now<obBackoff then SchedOB(obBackoff-now);return 0 end
 RefillOB()
 local sent=0
 while#obQ>0 and obTok>=1 do
  local it=obQ[1]
  if it.adapterId and it.kind~="X"and not(OS.AdapterHost and OS.AdapterHost.IsEnabled(it.adapterId))then
   PopHead(it)
  elseif not OS.IsTestMode()and OS.IsRestricted()then
   SchedOB(1);break
  else
   local tgt,ok,err=it.target,false,nil
   if it.chatType=="CHANNEL"and it.channelName and not OS.IsTestMode()then
    tgt=OS.GetChannelIdByName(it.channelName)
    if tgt<=0 then err="left"end
   end
   if not err then ok,err=OS.SendAddonMsg(it.prefix,it.msg,it.chatType,tgt)end
   if ok then
    PopHead(it);obTok,sent=max(0,obTok-1),sent+1
   elseif err=="throttle"then
    if it.chatType=="CHANNEL"then
     if it.kind=="X"and(it.retries or 0)<2 then it.retries=(it.retries or 0)+1 else PopHead(it)end
    end
    local t=OS.Now()
    obTok,obBackoff,obLast=0,t+2,t+1
    SchedOB(2);break
   elseif err=="restricted"then
    SchedOB(1);break
   elseif err=="invalid_channel"then
    PopHead(it)
    if IsFn(it.onInvalidChan)then SafeCall(it.onInvalidChan,it.channelName)end
   else PopHead(it)end
  end
 end
 if#obQ>0 and obTok<1 then SchedOB((1-obTok)/Outbox.RATE)end
 return sent
end
function Outbox.Enqueue(pfx,kind,msg,ct,tgt,chName,opts,onInv)
 local pay=Str(msg,"")
 if#pay==0 or#pay>255 then return false,"length"end
 local aid,invFn,cOpt=nil,nil,nil
 if IsTbl(opts)then aid,invFn,cOpt=opts.adapterId,opts.onInvalidChan,opts.coalesceKey
 else
  if IsStr(opts)and opts~=""then aid=opts end
  if IsFn(onInv)then invFn=onInv end
 end
 local ps,ks=Str(pfx,""),Str(kind,"")
 local cn=(IsStr(chName)and chName~="")and chName or nil
 local dist=Str(ct,"CHANNEL"):upper()
 local scope=dist..":"..(dist=="CHANNEL"and(cn and cn:lower()or Str(tgt,""):lower())or Str(tgt,""):lower())
 if ks=="D"or ks=="X"then
  local okKey=ps..":"..scope..":"..(ks=="D"and"X"or"D")
  local opp=obByK[okKey]
  if opp then obByK[okKey]=nil;for i=#obQ,1,-1 do if obQ[i]==opp then tremove(obQ,i);break end end end
 end
 local ckey
 if IsStr(cOpt)and cOpt~=""then
  ckey=ps..":"..scope..":"..cOpt
 elseif ks=="W"then
  ckey=ps..":"..scope..":W:"..(pay:match("^W~[^~]*~([^~]*)")or""):lower()
 else
  ckey=ps..":"..scope..":"..ks
 end
 local ex=obByK[ckey]
 if ex then
  ex.kind,ex.msg,ex.chatType,ex.target,ex.channelName,ex.adapterId,ex.onInvalidChan,ex.retries=kind,pay,dist,tgt,cn,aid,invFn,nil
  for i=1,#obQ do if obQ[i]==ex then tremove(obQ,i);break end end
  obQ[#obQ+1]=ex
 else
  if#obQ>=Outbox.MAX_QUEUE then local d=tremove(obQ,1);if d then obByK[d.key]=nil end end
  local e={key=ckey,prefix=pfx,kind=kind,msg=pay,chatType=dist,target=tgt,channelName=cn,adapterId=aid,onInvalidChan=invFn}
  obQ[#obQ+1],obByK[ckey]=e,e
 end
 return true,Outbox.Drain()
end
function Outbox.FlushCloseNow()
 if#obQ==0 or(not OS.IsTestMode()and OS.IsRestricted())then return 0 end
 local sent,hit=0,false
 for i=1,#obQ do
  local it=obQ[i]
  if it and it.kind=="X"then
   hit=true
   local t=it.target
   if it.chatType=="CHANNEL"and it.channelName and not OS.IsTestMode()then t=OS.GetChannelIdByName(it.channelName)end
   if(t==nil or type(t)~="number"or t>0)and OS.SendAddonMsg(it.prefix,it.msg,it.chatType,t)then sent=sent+1 end
   if it.key and obByK[it.key]==it then obByK[it.key]=nil end;obQ[i]=false
  end
 end
 if hit then
  local j=1;for i=1,#obQ do if obQ[i]then obQ[j]=obQ[i];j=j+1 end end
  for i=j,#obQ do obQ[i]=nil end
 end
 return sent
end
local function PurgeOB(pred)
 local n=0;for i=#obQ,1,-1 do local it=obQ[i];if it and pred(it)then tremove(obQ,i);if it.key then obByK[it.key]=nil end;n=n+1 end end;return n
end
function Outbox.PurgeAdapter(id)return id and PurgeOB(function(x)return x.adapterId==id end)or 0 end
function Outbox.DropShiftBeacons()return PurgeOB(function(x)return x.kind=="D"or(IsStr(x.msg)and x.msg:sub(1,2)=="D~")end)end
function Outbox.Size()return#obQ end
function Outbox.Clear()obQ,obByK,obPend={},{},false end
function Outbox.Reset()Outbox.Clear();obTok,obLast,obBackoff=Outbox.BURST,OS.Now(),0 end
local function FlushAll()
 if OS.Driver and IsFn(OS.Driver.OnCombatExit)then OS.Driver.OnCombatExit()end
 if OS.AdapterHost and IsFn(OS.AdapterHost.FlushCombatDeferred)then OS.AdapterHost.FlushCombatDeferred()end
 Outbox.Drain();FlushLeaves()
 if OS.TestMode and IsFn(OS.TestMode.FlushPendingRejoin)then OS.TestMode.FlushPendingRejoin()end
end
OS.Every(1,function()
 local hd=next(pLeaves)~=nil or(OS.AdapterHost and IsFn(OS.AdapterHost.HasCombatDeferred)and OS.AdapterHost.HasCombatDeferred())
  or(OS.TestMode and IsFn(OS.TestMode.HasPendingRejoin)and OS.TestMode.HasPendingRejoin())
 if(#obQ>0 or hd)and not OS.IsRestricted()then FlushAll()end
end)
OS.RegisterEvent("CHAT_MSG_CHANNEL_NOTICE",InvalDis)
OS.RegisterEvent("CHANNEL_UI_UPDATE",InvalDis)
OS.RegisterEvent("PLAYER_REGEN_ENABLED",FlushAll)
OS.RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED",function()if not OS.IsRestricted()then FlushAll()end end)
OS.db={}
DeepCopyDefaults(OS.db,OS.DEFAULTS)
OS.RegisterEvent("ADDON_LOADED",function(_,name)
 if Str(name,"")==OS.NAME then
  if not IsTbl(_G.OpenSummonDB)then _G.OpenSummonDB={}end
  MigrateDB(_G.OpenSummonDB);OS.EnsureDB();OS.Emit("DB_READY",OS.db)
 end
end)
OS.RegisterEvent("PLAYER_LOGIN",function()OS.EnsureDB();EnsureChatFilters()end)
