local _,OS=...
local FS={}
OS.FairSort=FS
local floor,max,min,huge,sort,byte,type,pairs,tostring=math.floor,math.max,math.min,math.huge,table.sort,string.byte,type,pairs,tostring
local IsSec,OptNum,Num,Str,Key,Alt=OS.IsSecret,OS.OptNum,OS.Num,OS.Str,OS.Key,OS.AltRealmlessKey
local MOD,LD_TTL,EMPTY=2147483647,86400,{}
local thHr,thC,thN=nil,{},0
local function FNum(v)
 if type(v)=="number"and not IsSec(v)and v==v and v~=huge and v~=-huge then return v end
 return Num(v,0)
end
function FS.TieHash(dk,dst,hr)
 hr=floor(FNum(hr))
 if hr~=thHr then thHr,thC,thN=hr,{},0 end
 local a=(type(dk)=="string"and not IsSec(dk))and dk:lower()or Str(dk,""):lower()
 local b=(type(dst)=="string"and not IsSec(dst))and dst:lower()or Str(dst,""):lower()
 local ck=a.."|"..b
 local cv=thC[ck]
 if cv~=nil then return cv end
 local inp,h=tostring(hr).."|"..ck,5381
 for i=1,#inp do h=(h*33+byte(inp,i))%MOD end
 for _=1,2 do local lo,hi=h%65536,floor(h/65536);h=(lo*48271+hi*65537+lo*hi)%MOD end
 if thN>=1024 then thC,thN={},0 end
 thC[ck],thN=h,thN+1
 return h
end
function FS.StateRank(st,q,seats)
 local s=(type(st)=="string"and not IsSec(st))and st or Str(st,"")
 if s~="open"and s~="busy"and s~="paused"then s=s:lower()end
 if s=="open"then
  if seats~=nil then local sn=OptNum(seats);if sn~=nil and floor(sn)<=0 then return 3 end end
  return floor(FNum(q))<=0 and 1 or 2
 elseif s=="busy"then return 4
 elseif s=="paused"then return 5 end
 return 6
end
local function NormSeats(v)local n=OptNum(v);return n~=nil and max(0,floor(n))or nil end
local function CopyTbl(s)local d={};for k,v in pairs(s)do d[k]=v end;return d end
local function NormDK(s)
 local dk=Str(s.destKey,""):lower():match("^%s*(.-)%s*$")or""
 if dk~=""then return dk end
 local d=Str(s.dest,""):lower():match("^%s*(.-)%s*$")or""
 if d~=""and OS.Places and type(OS.Places.Normalize)=="function"then local _,k=OS.Places.Normalize(d);return k end
 return d
end
local function PreserveSparse(dst,src)
 if type(dst)~="table"or type(src)~="table"then return end
 local rS=src.seats~=nil and NormSeats(src.seats)or nil
 local nS=dst.seats==nil and rS~=nil
 local nN=(dst.note==nil or IsSec(dst.note)or dst.note=="")and src.note~=nil and not IsSec(src.note)and type(src.note)=="string"and src.note~=""
 local nQ=not dst.quickRide and not dst.readOnly and src.quickRide==true and Num(src.driverLevel,0)>=20
  and dst.adapterId~="native"and Num(dst.queue,0)==0 and Num(src.queue,0)==0
  and(dst.seats==nil or Num(dst.seats,0)>0)and(rS==nil or rS>0)
  and Str(dst.state,"open"):lower()=="open"and Str(src.state,"open"):lower()=="open"
  and(max(0,floor(Num(dst.price,0)))==0)==(max(0,floor(Num(src.price,0)))==0)
 local sx,sy=Num(src.x,0),Num(src.y,0)
 local nM=Num(dst.mapID,0)<=0 and Num(src.mapID,0)>0 and not(sx==0 and sy==0)
 if not(nS or nN or nQ or nM)or NormDK(dst)~=NormDK(src)then return end
 if nS then dst.seats=rS end
 if nN then dst.note=src.note end
 if nQ then dst.quickRide,dst.driverLevel=true,floor(Num(src.driverLevel,0))end
 if nM then dst.mapID,dst.x,dst.y=floor(Num(src.mapID,0)),sx,sy end
end
local PRIO={native=4,wuber=3,wyft=2,sumunion=1}
local function Prio(id)return PRIO[id]or 0 end
local function CmpSrc(a,b)local pa,pb=Prio(a),Prio(b);if pa~=pb then return pa>pb end;return Str(a,"")<Str(b,"")end
local function ShouldRep(e,c)
 local er,cr=e.readOnly and true or false,c.readOnly and true or false
 if er~=cr then return er end
 local et,ct=Num(e.ts,0),Num(c.ts,0);if ct~=et then return ct>et end
 local ep,cp=Prio(e.adapterId),Prio(c.adapterId);if cp~=ep then return cp>ep end
 return Str(c.adapterId,"")<Str(e.adapterId,"")
end
local function IsLdAct(v,ne)return v==true or(type(v)=="number"and(ne-v)<=LD_TTL)end
FS.IsLetDownActive=IsLdAct
function FS.QuickRidePrice(cnt,prices)
 local n=floor(Num(cnt,0));if n<=0 then return nil end
 local sp=(n<=2 and 20000)or(n<=5 and 15000)or(n<=9 and 10000)or max(1000,5000-floor((n-10)/2)*1000)
 if type(prices)=="table"and#prices>0 then
  local p={}
  for i=1,#prices do local v=floor(Num(prices[i],0));if v>0 then p[#p+1]=v end end
  local m=#p
  if m>0 then
   sort(p)
   local med=(m%2==1)and p[(m+1)/2]or floor((p[m/2]+p[m/2+1])/2)
   return min(sp,max(1000,min(20000,floor(med/1000)*1000)))
  end
 end
 return sp
end
local function CmpLoc(a,b)
 local pa,pb=a.allPenalized and true or false,b.allPenalized and true or false
 if pa~=pb then return not pa end
 if a.availTier~=b.availTier then return a.availTier<b.availTier end
 local ap,bp=max(0,floor(FNum(a.displayPrice))),max(0,floor(FNum(b.displayPrice)))
 if(a.availTier or 2)>1 and(ap>0)~=(bp>0)then return ap>0 end
 if ap~=bp then return ap<bp end
 local af,bf=FNum(a.freeCount),FNum(b.freeCount);if af~=bf then return af>bf end
 local ao,bo=FNum(a.openBookableCount),FNum(b.openBookableCount);if ao~=bo then return ao>bo end
 local aq,bq=FNum(a.minQueue),FNum(b.minQueue);if aq~=bq then return aq<bq end
 local ak=(type(a.key)=="string"and not IsSec(a.key))and a.key or Str(a.key,"")
 local bk=(type(b.key)=="string"and not IsSec(b.key))and b.key or Str(b.key,"")
 return ak<bk
end
function FS.SortLocations(list)
 local out={}
 if type(list)~="table"then return out end
 for i=1,#list do out[i]=list[i]end
 sort(out,CmpLoc);return out
end
local function MkE(s,k,hp,srcs)
 local c=CopyTbl(s)
 c.key,c.name,c.price,c._hadPrice=k,OS.CleanName(s.name or k),max(0,floor(Num(s.price,0))),hp
 c.queue,c.seats,c.sources=max(0,floor(Num(s.queue,0))),NormSeats(s.seats),srcs
 return c
end
local function Ingest(m,s)
 if type(s)~="table"then return end
 local k=Key(s.key or s.name)
 if k==""or Str(s.state,"open"):lower()=="offline"then return end
 local hp,sk,e=s.price~=nil and not IsSec(s.price),k,m[k]
 if not e then local alt=Alt(k);if alt and m[alt]then sk,e=alt,m[alt]end end
 if not e then m[k]=MkE(s,k,hp,s.adapterId and{s.adapterId}or{});return end
 local src=s.adapterId
 if src then
  local has=false
  for i=1,#e.sources do if e.sources[i]==src then has=true;break end end
  if not has then e.sources[#e.sources+1]=src end
 end
 if ShouldRep(e,s)then
  local r=MkE(s,k,hp,e.sources)
  if not hp and e._hadPrice and e.price>0 then r.price,r._hadPrice=e.price,true end
  PreserveSparse(r,e)
  if sk~=k then m[sk]=nil end
  m[k]=r
 else
  if not e._hadPrice and hp and Num(s.price,0)>0 then e.price,e._hadPrice=floor(Num(s.price,0)),true end
  PreserveSparse(e,s)
 end
end
function FS.Merge(byA,faction)
 if type(byA)~="table"then return{}end
 local fac=(type(faction)=="string"and faction~="")and faction or nil
 local m,ids={},{}
 for id in pairs(byA)do ids[#ids+1]=id end
 if#ids>1 then sort(ids,CmpSrc)end
 for i=1,#ids do
  local b=byA[ids[i]]
  if type(b)=="table"then for _,s in pairs(b)do if not fac or(type(s)=="table"and s.faction==fac)then Ingest(m,s)end end end
 end
 local out={}
 for _,v in pairs(m)do v._hadPrice=nil;if#v.sources>1 then sort(v.sources,CmpSrc)end;out[#out+1]=v end
 return out
end
local function CmpKeyed(a,b)
 if a.ld~=b.ld then return not a.ld end
 if a.fav~=b.fav then return a.fav end
 if a.rank~=b.rank then return a.rank<b.rank end
 if a.priced~=b.priced then return a.priced end
 if a.price~=b.price then return a.price<b.price end
 if a.queue~=b.queue then return a.queue<b.queue end
 if a.ro~=b.ro then return not a.ro end
 if a.hash~=b.hash then return a.hash<b.hash end
 return a.k<b.k
end
function FS.Sort(list,ctx)
 local out={}
 if type(list)~="table"then return out end
 local n=#list
 if n<=1 then if n==1 then out[1]=list[1]end;return out end
 ctx=type(ctx)=="table"and ctx or EMPTY
 local favs=type(ctx.favs)=="table"and ctx.favs or EMPTY
 local ld=type(ctx.letDown)=="table"and ctx.letDown or EMPTY
 local hr,ne,cd=ctx.hour,ctx.epoch,Str(ctx.dest,"")
 if hr==nil then hr=OS.CurrentHour()end
 if ne==nil then ne=OS.Epoch()end
 local kd={}
 for i=1,n do
  local it=list[i]
  local k=Key(it.key or it.name)
  local alt,p,q=Alt(k),max(0,floor(FNum(it.price))),max(0,floor(FNum(it.queue)))
  kd[i]={
   item=it,k=k,ld=IsLdAct(ld[k],ne)or(alt~=nil and IsLdAct(ld[alt],ne)),
   fav=(favs[k]or(alt~=nil and favs[alt]))and true or false,
   rank=FS.StateRank(it.state,q,it.seats),priced=p>0,price=p,queue=q,ro=it.readOnly and true or false,
   hash=FS.TieHash(k,cd~=""and cd or Str(it.dest,""),hr),
  }
 end
 sort(kd,CmpKeyed)
 for i=1,n do out[i]=kd[i].item end
 return out
end
