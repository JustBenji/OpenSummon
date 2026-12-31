local _,OS=...
local UI={
 activeTab="ride",rideMode="choose",driverScrollOffset=0,blockScrollOffset=0,queueScrollOffset=0,
 selectedReqId=nil,selectedDriverKey=nil,blockRoleIdx=1,castButtonDirty=false,
 hadActiveRide=false,lastReachTick=0,listHovering=false,listDirty=false,
}
OS.MainWindow=UI
local MAX_DRIVER_ROWS,MAX_QUEUE_ROWS,MAX_NET_ROWS,MAX_CREW_ROWS,MAX_BLOCK_ROWS,MAX_CONN_ROWS=10,3,8,3,9,15
local SUMMON_SPELL_ID=698
local RULESETS={"","EU-PvE","EU-PvP","EU-RP","EU-RP-PvP","EU-HC","US-PvE","US-PvP","US-RP","US-RP-PvP","US-HC"}
local BLOCK_ROLES,SEATS_MODES={"both","driver","rider"},{"auto","raid","manual"}
local Theme=OS.UITheme
local PAL,PaintBox,BtnStyle=Theme.PALETTE,Theme.PaintBackdrop,Theme.ApplyButtonStyle
local QUEUE_NORM_BORDER={0.220,0.741,0.973,0.7}
local FHS,FDS,FNL,FH,FN,FNS,BDT="GameFontHighlightSmall","GameFontDisableSmall","GameFontNormalLarge","GameFontHighlight","GameFontNormal","GameFontNormalSmall","BackdropTemplate"
local TL,TR,BL,BR,LT,RT,CT,TP,BM="TOPLEFT","TOPRIGHT","BOTTOMLEFT","BOTTOMRIGHT","LEFT","RIGHT","CENTER","TOP","BOTTOM"
local floor,max,min,tconcat=math.floor,math.max,math.min,table.concat
local Host,Drv,Rdr,Blk,Str,Num,San,FM,Tr=OS.AdapterHost,OS.Driver,OS.Rider,OS.Block,OS.Str,OS.Num,OS.Sanitize,OS.FormatMoney,OS.TruncUtf8
local IsSec,EnsureDB,RegEv=OS.IsSecret,OS.EnsureDB,OS.RegisterEvent
local function IsFn(f)return type(f)=="function"end
local function IsTbl(t)return type(t)=="table"end
local function IsStr(s)return type(s)=="string"end
local function Print(s)OS.Print(s)end
local function InCbt()return OS.InCombat()end
local function IsRes()return OS.IsRestricted()end
local function IsTM()return OS.IsTestMode()end
local function DDb()return OS.db and OS.db.driver end
local function QBM()return OS.QuickBookMenu end
local function MkFS(p,f)return p:CreateFontString(nil,"OVERLAY",f or FHS)end
local function Sh(f,on)if not f then return end;if on then if not f:IsShown()then f:Show()end else if f:IsShown()then f:Hide()end end end
local function FSh()return UI.frame and UI.frame:IsShown()end
local function SetDim(b,d)if Theme.SetSummonButtonDim then Theme.SetSummonButtonDim(b,d)end end
local function SetAttn(b,on)if Theme.SetButtonAttention then Theme.SetButtonAttention(b,on)end end
local function P1(f,a,r,x,y)f:SetPoint(a,r,a,x or 0,y or 0);return f end
local function P2(f,a,r,b,x,y)f:SetPoint(a,r,b,x or 0,y or 0);return f end
local function SafeNum(f,m)if not f or not IsFn(f[m])then return nil end;local ok,v=pcall(f[m],f);return ok and OS.OptNum(v)or nil end
local function QrTip()return(DDb()and DDb().autoInvite==false)and"Auto-invite must be enabled"or"Opt in to the Quick Ride pool (Free or 10s - 2g)."end
local function UpQr(btn,onL,offL)
 if not btn then return end
 local can=OS.IsQuickRideEligible()and not(DDb()and DDb().autoInvite==false)
 local on=can and DDb()and DDb().acceptQuickRides==true
 local chg=(btn._osLastCanQr~=can);btn._osLastCanQr=can
 if btn.SetEnabled then btn:SetEnabled(can)end
 btn.text:SetText(on and onL or offL);BtnStyle(btn,on and"gold"or"subtle",chg)
end
local function SetSB(sb,st,lbls,acc,cap)
 if not sb or not sb.SetState then return end
 local c=cap or""
 if sb.currentStep==st and sb.accent==acc and sb._osLastStep==st and sb._osLastAccent==acc and sb._osLastCaption==c and sb._osLastLabels==lbls then return end
 sb._osLastStep,sb._osLastAccent,sb._osLastCaption,sb._osLastLabels=st,acc,c,lbls;sb:SetState(st,lbls,acc,cap)
end
local function RunPlan()
 local p=Rdr.NextButtonPlan()
 if p.kind=="summon"then Rdr.AcceptPendingSummon()elseif p.kind=="invite"then Rdr.AcceptPendingInvite()
 elseif p.kind=="trade"then Rdr.OpenTradeWithDriver()elseif p.kind=="thanks"then Rdr.ThankAndLeave()end
end
local function StopDrag(self)if self and self.StopMovingOrSizing then pcall(self.StopMovingOrSizing,self)end end
local function HookHide(f,fn)if f.HookScript then f:HookScript("OnHide",fn)else f:SetScript("OnHide",fn)end end
local function SetCta(rb,pl,bt,bs,dm)
 UI.lastRidePlan=pl;local t,s=bt or"",bs or""
 if rb._osLastTitle~=t then rb._osLastTitle=t;rb.text:SetText(t)end
 if rb.sub and rb._osLastSub~=s then rb._osLastSub=s;rb.sub:SetText(s)end
 SetDim(rb,dm and true or false)
end
local BuildCast
local function HasFoc(box)if not box or not IsFn(box.HasFocus)then return false end;local ok,f=pcall(box.HasFocus,box);return ok and not IsSec(f)and f and true or false end
local function MkL(p,txt,fo,x,y,a)local fs=MkFS(p,fo or FHS);P1(fs,a or TL,p,x,y);fs:SetText(txt or"");return fs end
local function MkCl(p,txt,fo,lx,ty,rT,rA,rx)
 local fs=MkFS(p,fo or FHS)
 if ty~=nil then P1(fs,TL,p,lx or 8,ty);P2(fs,TR,rT or p,rT and(rA or TL)or TR,rx or-8,rT and 0 or ty)
 else P1(fs,LT,p,lx or 8,0);P2(fs,RT,rT or p,rT and(rA or LT)or RT,rx or-8,0)end
 if fs.SetWordWrap then fs:SetWordWrap(false)end;if fs.SetJustifyH then fs:SetJustifyH(LT)end
 fs:SetText(txt or"");return fs
end
local function MkCd(p,w,h,x,y,bg,bd)local c=CreateFrame("Frame",nil,p,BDT);c:SetSize(w,h);P1(c,TL,p,x,y);PaintBox(c,bg or PAL.cardBg,bd or PAL.stoneBorder);return c end
local function Tip(w,tt,tb)
 if not w then return end
 w._osTipTitle,w._osTipBody=tt,tb
 w:SetScript("OnEnter",function(self)
  Theme.SetButtonHover(self,true)
  if not GameTooltip or not self._osTipTitle then return end
  local t=IsFn(self._osTipTitle)and self._osTipTitle(self)or self._osTipTitle
  local b=IsFn(self._osTipBody)and self._osTipBody(self)or self._osTipBody
  if not t or t==""then return end
  GameTooltip:SetOwner(self,"ANCHOR_TOP");GameTooltip:AddLine(t,0.753,0.518,0.988)
  if b and b~=""then GameTooltip:AddLine(b,0.85,0.88,0.94,true)end;GameTooltip:Show()
 end)
 w:SetScript("OnLeave",function(self)Theme.SetButtonHover(self,false);if GameTooltip then GameTooltip:Hide()end end)
 w:SetScript("OnHide",function(self)
  Theme.SetButtonHover(self,false)
  if GameTooltip and IsFn(GameTooltip.IsOwned)then local ok,o=pcall(GameTooltip.IsOwned,GameTooltip,self);if ok and not IsSec(o)and o then GameTooltip:Hide()end end
 end)
end
local function MkB(p,lbl,w,h,onC,var,tt,tb)
 local b=CreateFrame("Button",nil,p,var=="tab"and nil or BDT);b:SetSize(w,h)
 local fs=MkFS(b,FHS);fs:SetPoint(CT,0,0);fs:SetText(lbl);b.text=fs
 if onC then b:SetScript("OnClick",onC)end;Tip(b,tt or lbl,tb)
 if var=="tab"then Theme.ApplyTab(b,false)else BtnStyle(b,var or"default")end;return b
end
local function MkBx(p,w,h,onC)
 local b=CreateFrame("EditBox",nil,p,BDT);b:SetSize(w,h);b:SetAutoFocus(false)
 if b.SetFontObject then b:SetFontObject("ChatFontNormal")end;if b.SetTextInsets then b:SetTextInsets(6,6,2,2)end
 PaintBox(b,PAL.inputBg,PAL.stoneBorder)
 b:SetScript("OnEscapePressed",function(self)if self.ClearFocus then self:ClearFocus()end end)
 if onC then b:SetScript("OnEnterPressed",function(self)if self.ClearFocus then self:ClearFocus()end;onC(self)end);b:SetScript("OnEditFocusLost",function(self)onC(self)end)end
 return b
end
local SINGLE_BADGE={native="[|cff38bdf8OS|r]",wuber="[|cffa855f7W|r]",wyft="[|cff2dd4bfY|r]",sumunion="[|cff34d399U|r]",chat="[|cff94a3b8Chat|r]",whisper="[|cff94a3b8Whisp|r]"}
local BADGE_TAG={native="|cff38bdf8OS|r",wuber="|cffa855f7W|r",wyft="|cff2dd4bfY|r",sumunion="|cff34d399U|r",chat="|cff94a3b8Chat|r",whisper="|cff94a3b8Whisp|r"}
local function SourceBadge(d)
 local srcs=d.sources
 if not srcs then return SINGLE_BADGE[d.adapterId]or(d.adapterId and("["..d.adapterId.."]")or"[?]")end
 local n=#srcs
 if n==1 then local id=srcs[1];return SINGLE_BADGE[id]or("["..id.."]")end
 if n==0 then return"[?]"end
 local tags={}
 for i=1,n do local id=srcs[i];tags[i]=BADGE_TAG[id]or id end
 return"["..tconcat(tags,"+").."]"
end
local function StateColor(st)
 if st=="open"then return"|cff34d399available|r"
 elseif st=="busy"then return"|cfff59e0bbusy|r"
 elseif st=="paused"then return"|cfffb7185paused|r"end
 return"|cff94a3b8"..Str(st,"?").."|r"
end
local function WaitMMSS(secs)
 local s=max(0,floor(Num(secs,0)))
 return string.format("Wait %02d:%02d",floor(s/60),s%60)
end
local cachedSummonSpellName
local function SummonSpellName()
 if cachedSummonSpellName then return cachedSummonSpellName end
 local fn=(IsTbl(C_Spell)and IsFn(C_Spell.GetSpellName))and C_Spell.GetSpellName or(IsFn(GetSpellInfo)and GetSpellInfo or nil)
 if fn then
  local ok,nm=pcall(fn,SUMMON_SPELL_ID)
  if ok and not IsSec(nm)and IsStr(nm)and nm~=""then cachedSummonSpellName=San(nm,48);return cachedSummonSpellName end
 end
 return"Ritual of Summoning"
end
local function BoolCall(fn)
 if not IsFn(fn)then return false end
 local ok,v=pcall(fn)
 return ok and not IsSec(v)and v and true or false
end
local function FindQueueEntry(reqId)
 local q=Drv and Drv.queue
 if not reqId or not IsTbl(q)then return nil end
 for i=1,#q do if q[i].id==reqId then return q[i]end end
 return nil
end
function UI.BuildSummonMacro(entry)
 local lines={"/stopmacro [combat]"}
 if BoolCall(IsMounted)then lines[#lines+1]="/dismount"end
 if entry then
  local unit=Drv and Drv.FindUnitToken and Drv.FindUnitToken(entry.rawRider or entry.rider)or nil
  if unit then lines[#lines+1]="/target [@"..unit.."]"
  else
   local clean=San(entry.rider or"",48):gsub("[%[%];]","")
   if clean~=""then lines[#lines+1]="/targetexact "..clean end
  end
 end
 lines[#lines+1]="/cast "..SummonSpellName()
 local base=tconcat(lines,"\n")
 if entry and DDb()and DDb().partyCallout then
  local dCfg=OS.db.driver
  local tpl=Str(dCfg.partyText,"")
  if tpl~=""then
   local msg=OS.FormatTemplate(tpl,{
    rider=entry.rider,driver=OS.PlayerName(),dest=Str(dCfg.dest,""),
    price=(entry.isQuickRide or entry.adapterId=="sumunion")and FM(entry.price,"Free")or(entry.price or floor(Num(dCfg.price,0))),
   })
   local ch=BoolCall(IsInRaid)and"/ra "or"/p "
   local avail=255-#base-(#ch+1)
   if msg~=""and avail>0 then
    local trimmed=Tr(msg,avail)
    if trimmed~=""then base=base.."\n"..ch..trimmed end
   end
  end
 end
 return#base>255 and Tr(base,255)or base
end
local function UpAd()
 local mh=UI.miniHud;if not mh or not mh.postAdBtn then return end
 local c=Host.Get("chat");local cd=(c and c.ServicesCooldownRemaining)and c.ServicesCooldownRemaining()or 0
 local t=cd>0 and WaitMMSS(cd)or"Post Ad";if mh.postAdBtn._osLastTxt~=t then mh.postAdBtn._osLastTxt=t;mh.postAdBtn.text:SetText(t)end
end
local function UpReach()
 local mh=UI.miniHud;if not mh or not mh.reachBtn or not OS.Driver or not Drv.ReachabilityStatus then return end
 local rs=Drv.ReachabilityStatus()
 mh.lastReachSummary,mh.lastReachFix=rs.summary or"Checking",rs.fixText or"Open live reachability & network diagnostics."
 mh.reachBtn.text:SetText((rs.level=="ok")and"Visible"or((rs.level=="bad")and"Fix"or"Check"))
 BtnStyle(mh.reachBtn,(rs.level=="ok")and"success"or((rs.level=="bad")and"danger"or"default"))
end
local function PosQD(mh,h)
 local dr=mh and mh.queueDrawer;if not dr then return end;dr:ClearAllPoints()
 local b=SafeNum(mh,"GetBottom")
 if b and b<(h+12)then
  local l,sw=SafeNum(mh,"GetLeft"),SafeNum(UIParent,"GetWidth")or 1024
  if l and(l+416)>(sw-428)and l>=420 then P2(dr,TR,mh,TL,-4,0)else P2(dr,TL,mh,TR,4,0)end
 else P2(dr,TP,mh,BM,0,-4)end
end
local function OnQBtnClick(self)
 local a,r=self._qAction,self._qRow;if not(a and r and r.reqId)then return end
 local D,rid=OS.Driver,r.reqId
 if a=="accept"then D.AcceptById(rid)elseif a=="decline"then D.Decline(rid,"busy")elseif a=="invite"then D.OnInviteClicked(rid)
 elseif a=="paid"then D.MarkPaid(rid)elseif a=="trade"then D.OpenTradeWith(rid)elseif a=="done"then D.MarkDone(rid)elseif a=="kick"then D.KickRider(rid)
 elseif a=="whisper"then local c=Host.Get("chat");if c and c.OpenWhisper then c.OpenWhisper(r.rawR,r.dest)end
 elseif a=="block"then
  local e,rawR,isC=FindQueueEntry(rid),r.rawR,false;local ck,cr=OS.Key(rawR),DDb()and DDb().crew
  if IsTbl(cr)then for i=1,#cr do if OS.Key(cr[i])==ck then isC=true;break end end end
  if e and ck~=""and ck~=OS.Key(OS.PlayerName())and not isC then D.Decline(rid,"blocked")end;Blk.Add(rawR,"rider","","queue_row")
 end
end
local function SetQBtn(b,l,v,t,ak)if b._osLastLbl~=l then b._osLastLbl=l;b.text:SetText(l)end;b._qAction,b._osTipTitle,b._osTipBody=ak,l,t;BtnStyle(b,v);Sh(b,true)end
local function RefQD(forcePos)
 local mh=UI.miniHud;if not mh or not mh.queueDrawer then return end
 local dr,q=mh.queueDrawer,(Drv and Drv.queue)or{}
 if not mh:IsShown()or#q==0 then UI.queueScrollOffset,dr._lastH=0,nil;dr:Hide();return end
 UI.queueScrollOffset=max(0,min(UI.queueScrollOffset,max(0,#q-MAX_QUEUE_ROWS)))
 local vis,more=min(MAX_QUEUE_ROWS,#q),(#q>MAX_QUEUE_ROWS)
 local h=12+vis*50+(more and 16 or 0)
 if forcePos or dr._lastH~=h then dr._lastH=h;dr:SetSize(416,h);PosQD(mh,h)end
 for i=1,MAX_QUEUE_ROWS do
  local row,qi=dr.rows[i],UI.queueScrollOffset+i;local e=q[qi]
  if e then
   local sel=(e.id==UI.selectedReqId)
   PaintBox(row,sel and PAL.cardSelected or PAL.cardBg,e.isQuickRide and PAL.goldBorder or(sel and PAL.voidPurpleLight or QUEUE_NORM_BORDER))
   row.reqId,row.rawR,row.dest=e.id,e.rawRider or e.rider,e.dest
   local stg,fl=Str(e.stage,e.status),(e.isQuickRide or e.adapterId=="sumunion")and"Free"or nil
   row.text:SetText("#"..qi.." "..(e.isQuickRide and"|cfffbbf24[QUICK]|r"or"|cff38bdf8[NORM]|r")..(SINGLE_BADGE[e.adapterId]or"").." "..Tr(e.rider,16).." · "..FM(e.price,fl).." · "..stg)
   if stg=="queued"or e.status=="pending"then SetQBtn(row.btn1,"Accept","primary","Accept request.","accept");SetQBtn(row.btn2,"Decline","default","Decline request.","decline");SetQBtn(row.btn3,"Block","danger","Block rider locally.","block")
   elseif stg=="accepted"or stg=="invited"then SetQBtn(row.btn1,"Invite","primary","Send party invite.","invite");SetQBtn(row.btn2,"Whisper","default","Open manual whisper.","whisper");SetQBtn(row.btn3,"Decline","subtle","Decline request.","decline")
   elseif stg=="arrived"then
    if floor(Num(e.price,0))>0 then SetQBtn(row.btn1,"Paid","primary","Mark payment received (manual/crew).","paid");SetQBtn(row.btn2,"Trade","default","Open trade window.","trade")
    else SetQBtn(row.btn1,"Done","primary",fl and"Mark free summon complete."or"Mark summon complete.","done");SetQBtn(row.btn2,"Whisper","default","Open manual whisper.","whisper")end
    SetQBtn(row.btn3,"Kick","danger","Remove from group.","kick")
   else SetQBtn(row.btn1,"Done","primary","Mark summon complete.","done");SetQBtn(row.btn2,"Trade","default","Open trade window.","trade");SetQBtn(row.btn3,"Kick","danger","Remove from group.","kick")end
   Sh(row,true)
  else row.reqId=nil;Sh(row,false)end
 end
 if more then dr.moreLabel:SetText("Showing "..(UI.queueScrollOffset+1).."-"..min(#q,UI.queueScrollOffset+vis).." of "..#q.." (scroll wheel)");dr.moreLabel:Show()else dr.moreLabel:Hide()end
 dr:Show()
end
local function StopMH(fromStop)
 local mh=UI.miniHud;if not mh then return end
 local was=mh._dragging;mh._dragging=false
 if InCbt()then if was then mh._stopDragOnRegen=true end;return end
 mh._stopDragOnRegen=false;if was or fromStop then pcall(mh.StopMovingOrSizing,mh)end;if fromStop then RefQD(true)end
end
local function RefMH()
 local mh=UI.miniHud;if not mh then return end;EnsureDB()
 local st,sh,wbOn,tp=Drv and Drv.state or"closed",Drv and Drv.GetShift and Drv.GetShift()or{},DDb()and DDb().whisperBack and true or false,IsTM()and"|cfffbbf24[TEST] |r"or""
 if st=="open"then mh.statusText:SetText(tp.."|cff34d399AVAILABLE · "..Str(sh.dest,"").." · "..FM(sh.price,(DDb()and DDb().acceptQuickRides)and"Free"or nil).."|r")
 elseif st=="paused"then mh.statusText:SetText(tp.."|cfffbbf24PAUSED"..(Drv.pauseReason and(" ("..Drv.pauseReason..")")or"").."|r")
 else mh.statusText:SetText(tp.."|cff94a3b8UNAVAILABLE|r")end
 UpReach();mh.wbBtn.text:SetText("Whisper: "..(wbOn and"ON"or"OFF"));BtnStyle(mh.wbBtn,wbOn and"primary"or"default")
 UpQr(mh.qrBtn,"QR: ON","QR: OFF");UpAd();mh.pauseBtn.text:SetText(st=="paused"and"Resume"or"Pause")
 mh.shardsText:SetText("|cffc084fc"..OS.ShardCount().." Shards|r · "..tostring(sh.seats or 0).." Seats")
 if mh.stepBar and OS.StepBar and IsFn(OS.StepBar.DriverStep)then
  local q=Drv and Drv.queue
  local pr=(q and#q>1 and Drv.NextButtonPlan)and Drv.NextButtonPlan(nil,UI.selectedReqId).reqId or nil
  local ae=(pr and FindQueueEntry(pr))or(UI.selectedReqId and FindQueueEntry(UI.selectedReqId))or(q and q[1])or nil
  local step,cap=OS.StepBar.DriverStep(ae,Drv and Drv.tradeState)
  SetSB(mh.stepBar,step,OS.StepBar.DRIVER_LABELS,(step>=5)and"green"or"purple",cap)
 end
 RefQD()
end
local function BuildMH()
 if UI.miniHud or not IsFn(CreateFrame)then return UI.miniHud end
 local mh=CreateFrame("Frame","OpenSummonMiniHud",UIParent,BDT)
 mh:SetSize(416,214);P1(mh,CT,UIParent,260,-40);mh:SetFrameStrata("DIALOG");mh:SetMovable(true);mh:EnableMouse(true)
 if mh.SetClampedToScreen then mh:SetClampedToScreen(true)end;if mh.SetClampRectInsets then mh:SetClampRectInsets(0,0,72,0)end
 HookHide(mh,function()StopMH(false)end);Theme.ApplyPanelFrame(mh,PAL.stoneBorder)
 local sb=MkCd(mh,396,30,10,-10,PAL.inputBg,PAL.stoneBorder)
 mh.reachBtn=P1(MkB(sb,"Check",74,22,function()UI.ToggleReachModal()end,"default",
  function()return"Reachability: "..(mh.lastReachSummary or"Checking")end,
  function()return mh.lastReachFix or"Open live reachability & network diagnostics."end),RT,sb,-4,0)
 mh.statusText=MkCl(sb,"",FH,8,nil,mh.reachBtn,LT,-6)
 mh.stepBar=(OS.StepBar and IsFn(OS.StepBar.Create))and OS.StepBar.Create(mh,396,5,true)or nil
 if mh.stepBar then P1(mh.stepBar,TL,mh,10,-60)end
 mh.wbBtn=P1(MkB(mh,"Whisper: OFF",144,28,function()
  EnsureDB();DDb().whisperBack=not(DDb().whisperBack and true or false);RefMH()
  if FSh()then if UI.activeTab=="drive"then UI.RefreshDrive()elseif UI.activeTab=="settings"then UI.RefreshSettings()end end
 end,"default","Whisper Back","Opt-in auto-whisper for matching /Services demand (1x/player/hr, >=8s gap)."),TL,mh,10,-100)
 mh.qrBtn=P2(MkB(mh,"QR: OFF",98,28,function()EnsureDB();Drv.SetAcceptQuickRides(not(DDb().acceptQuickRides==true))end,"subtle","Quick Rides",QrTip),LT,mh.wbBtn,RT,6,0)
 if mh.qrBtn.SetMotionScriptsWhileDisabled then mh.qrBtn:SetMotionScriptsWhileDisabled(true)end
 mh.postAdBtn=P2(MkB(mh,"Post Ad",142,28,function()
  local c=Host.Get("chat")
  if c and c.PostServicesAd then
   local ok,err,rem=c.PostServicesAd()
   if ok then Print("Posted ad to /Services.")elseif err=="cooldown"and rem then Print("Services cooldown: "..WaitMMSS(rem))else Print("Ad blocked: "..Str(err,"services_only"))end;UpAd()
  end
 end,"default","Post /Services","Post ad template to /Services only (cooldown enforced)."),LT,mh.qrBtn,RT,6,0)
 mh.pauseBtn=P1(MkB(mh,"Pause",100,28,function()if Drv.state=="paused"then Drv.Resume()else Drv.Pause("manual")end end,"default","Pause / Resume","Pause or resume taking new riders."),TL,mh,10,-136)
 mh.stopBtn=P1(MkB(mh,"Stop Service",124,28,function()Drv.Close()end,"danger","Stop Service","Close shift, decline queued riders, and hide Mini HUD."),TR,mh,-10,-136)
 mh.shardsText=MkFS(mh,FH);P2(mh.shardsText,LT,mh.pauseBtn,RT,4,0);P2(mh.shardsText,RT,mh.stopBtn,LT,-4,0)
 if mh.shardsText.SetJustifyH then mh.shardsText:SetJustifyH(CT)end
 mh.grip=P1(MkB(mh,"::",34,28,nil,"subtle","Drag Mini HUD","Drag to reposition (disabled in combat)."),BL,mh,10,10)
 mh.grip:RegisterForDrag("LeftButton")
 mh.grip:SetScript("OnDragStart",function()if not InCbt()then mh._dragging,mh._stopDragOnRegen=true,false;mh:StartMoving()end end)
 mh.grip:SetScript("OnDragStop",function()StopMH(true)end)
 mh.setupBtn=P2(MkB(mh,"Setup",356,28,function()UI.ShowTab("drive")end,"default","Drive Setup","Edit Destination, Price, Note, and Clicker Crew."),LT,mh.grip,RT,6,0)
 local dr=CreateFrame("Frame","OpenSummonQueueDrawer",mh,BDT)
 dr:SetSize(416,62);P2(dr,TP,mh,BM,0,-4);dr:SetFrameStrata("DIALOG")
 if dr.SetClampedToScreen then dr:SetClampedToScreen(true)end
 if dr.EnableMouseWheel then dr:EnableMouseWheel(true);dr:SetScript("OnMouseWheel",function(_,d)UI.queueScrollOffset=max(0,UI.queueScrollOffset-(d or 0));RefQD()end)end
 Theme.ApplyPanelFrame(dr,PAL.stoneBorder);dr.rows={}
 for i=1,MAX_QUEUE_ROWS do
  local row=CreateFrame("Button",nil,dr,BDT);row:SetSize(400,46);P1(row,TL,dr,8,-6-(i-1)*50);Theme.ApplyCard(row,false)
  row:SetScript("OnClick",function(self)
   if self.reqId then if Drv then Drv.pendingSummonReqId,Drv.pendingSummonAt=nil,0 end;UI.selectedReqId=self.reqId;if UI.castBtn then UI.SyncCastButton()else RefQD()end end
  end)
  row.text=MkCl(row,"",FHS,6,-4,nil,nil,-6)
  row.btn1=P1(MkB(row,"Accept",126,20,OnQBtnClick,"primary","Action","Contextual queue action."),BL,row,6,4);row.btn1._qRow=row
  row.btn2=P2(MkB(row,"Decline",126,20,OnQBtnClick,"default","Action","Contextual queue action."),LT,row.btn1,RT,5,0);row.btn2._qRow=row
  row.btn3=P2(MkB(row,"Block",126,20,OnQBtnClick,"subtle","Action","Contextual queue action."),LT,row.btn2,RT,5,0);row.btn3._qRow=row
  row:Hide();dr.rows[i]=row
 end
 dr.moreLabel=P1(MkFS(dr,FDS),BM,dr,0,4);dr.moreLabel:Hide();dr:Hide();mh.queueDrawer=dr;mh:Hide();UI.miniHud=mh;return mh
end
function UI.SyncCastButton(castOnly)
 if not UI.castBtn and not InCbt()and IsFn(BuildCast)then BuildCast()end
 local btn=UI.castBtn
 local isOpen,inC,isR=(Drv and Drv.state~="closed")and true or false,InCbt(),IsRes()
 local blk,shH=inC or isR,isOpen or(inC and btn~=nil and btn:IsShown())
 if UI.miniHud then Sh(UI.miniHud,shH);if shH and not castOnly then RefMH()elseif not shH and UI.miniHud.queueDrawer then UI.miniHud.queueDrawer:Hide()end end
 if not btn then return end
 if btn.combatText then local ct=inC and"|cfff59e0bPaused during combat|r"or"|cfff59e0bPaused (restricted)|r";if btn._osLastCbtTxt~=ct then btn._osLastCbtTxt=ct;btn.combatText:SetText(ct)end end
 Sh(btn.combatLabel,blk and shH);SetDim(btn,blk and shH)
 if inC then SetAttn(btn,false);UI.castButtonDirty=true;return end
 if not isOpen then
  UI.castButtonDirty,UI.lastDrivePlan,btn.boundReqId,btn.actionMode=false,nil,nil,"idle"
  if btn.SetAttribute and btn._osLastMacro~=""then btn._osLastMacro="";btn:SetAttribute("macrotext","")end
  SetAttn(btn,false);Sh(btn,false);return
 end
 if isR then
  UI.castButtonDirty,btn.boundReqId,btn.actionMode=true,nil,"idle"
  if btn.SetAttribute and btn._osLastMacro~=""then btn._osLastMacro="";btn:SetAttribute("macrotext","")end
  if btn.text and btn._osLastTitle~="Paused (restricted)"then btn._osLastTitle="Paused (restricted)";btn.text:SetText("Paused (restricted)")end
  if btn.sub and btn._osLastSub~=""then btn._osLastSub="";btn.sub:SetText("")end
  SetAttn(btn,false);Sh(btn,true);return
 end
 local wasD=UI.castButtonDirty;UI.castButtonDirty=false
 local pl=(Drv and Drv.NextButtonPlan)and Drv.NextButtonPlan(UI.BuildSummonMacro,UI.selectedReqId)or{mode="idle",title="Unavailable",sub="Start Summon Service in Drive",macro="",reqId=nil}
 UI.lastDrivePlan,btn.boundReqId,btn.actionMode=pl,pl.reqId,pl.mode
 if btn.SetAttribute then local m=IsTM()and""or(pl.macro or"");if wasD or btn._osLastMacro~=m then btn._osLastMacro=m;btn:SetAttribute("macrotext",m)end end
 local t,s=pl.title or"",pl.sub or""
 if btn.text and btn._osLastTitle~=t then btn._osLastTitle=t;btn.text:SetText(t)end
 if btn.sub and btn._osLastSub~=s then btn._osLastSub=s;btn.sub:SetText(s)end
 if Theme.SetSummonButtonAccent then Theme.SetSummonButtonAccent(btn,(pl.mode=="invite"and pl.isQuickRide==true)and"gold"or"purple")end
 SetAttn(btn,not blk and(pl.mode=="invite"or pl.mode=="summon"or pl.mode=="thanks"));Sh(btn,true)
end
BuildCast=function()
 if UI.castBtn or not IsFn(CreateFrame)then return UI.castBtn end
 local mh=BuildMH();if InCbt()or IsRes()then UI.castButtonDirty=true;return nil end
 local btn=CreateFrame("Button","OpenSummonCastButton",UIParent,"SecureActionButtonTemplate")
 btn:SetSize(416,66);P2(btn,BM,mh,TP,0,6);btn:SetFrameStrata("DIALOG")
 if mh.GetFrameLevel and btn.SetFrameLevel then btn:SetFrameLevel((SafeNum(mh,"GetFrameLevel")or 1)+4)end
 btn:RegisterForClicks("LeftButtonUp")
 if btn.SetAttribute then btn:SetAttribute("type","macro");btn:SetAttribute("useOnKeyDown",false);btn:SetAttribute("macrotext","");btn._osLastMacro=""end
 btn.text=MkL(btn,"Summon Portal",FNL,0,0,CT)
 Tip(btn,function()return(UI.lastDrivePlan and UI.lastDrivePlan.title)or"Summon Portal"end,function()return(UI.lastDrivePlan and UI.lastDrivePlan.sub)or"Shown while driving (bindable in Key Bindings)."end)
 Theme.ApplySummonButton(btn)
 local cov=CreateFrame("Frame",nil,btn);cov:SetAllPoints(btn)
 local clbl=P1(MkFS(cov,FNS),BM,cov,0,4);clbl:SetText("|cfff59e0bPaused during combat|r");cov:Hide()
 btn.combatLabel,btn.combatText,btn.boundReqId,btn.actionMode=cov,clbl,nil,"idle"
 btn:SetScript("PreClick",function(self,_,down)
  self._hasClick,self._clickReqId,self._clickMode=false,nil,nil
  if down==true or InCbt()or IsRes()then return end
  self._hasClick,self._clickReqId,self._clickMode=true,self.boundReqId,self.actionMode
  if self.actionMode=="summon"and self.boundReqId and Drv and FindQueueEntry(self.boundReqId)then Drv.pendingSummonReqId,Drv.pendingSummonAt=self.boundReqId,OS.Now()end
 end)
 btn:SetScript("PostClick",function(self,_,down)
  local rid,mode=self.boundReqId,self.actionMode
  if self._hasClick then rid,mode=self._clickReqId,self._clickMode;self._hasClick,self._clickReqId,self._clickMode=false,nil,nil end
  if down==true or InCbt()or IsRes()or not rid or not FindQueueEntry(rid)then return end
  if mode=="thanks"then Drv.OnThanksClicked(rid)elseif mode=="invite"then Drv.OnInviteClicked(rid)elseif mode=="summon"then Drv.OnSummonClicked(rid)end
 end)
 btn:Hide();UI.castBtn=btn;return btn
end
local function BuildRH()
 if UI.riderHud or not IsFn(CreateFrame)then return UI.riderHud end
 local rh=CreateFrame("Frame","OpenSummonRiderHud",UIParent,BDT)
 rh:SetSize(420,168);P1(rh,CT,UIParent,0,-140);rh:SetFrameStrata("DIALOG");rh:SetMovable(true);rh:EnableMouse(true)
 if rh.SetClampedToScreen then rh:SetClampedToScreen(true)end;rh:RegisterForDrag("LeftButton")
 rh:SetScript("OnDragStart",function(self)self:StartMoving()end);rh:SetScript("OnDragStop",function(self)self:StopMovingOrSizing()end)
 HookHide(rh,StopDrag);Theme.ApplyPanelFrame(rh,PAL.stoneBorder)
 local ab=CreateFrame("Button","OpenSummonRiderHudBtn",rh);ab:SetSize(400,62);P1(ab,TL,rh,10,-10);ab:RegisterForDrag("LeftButton")
 ab:SetScript("OnDragStart",function()rh:StartMoving()end);ab:SetScript("OnDragStop",function()rh:StopMovingOrSizing()end)
 ab.text=MkL(ab,"Waiting...",FNL,0,0,CT)
 Tip(ab,function()return(UI.lastRiderHudPlan and UI.lastRiderHudPlan.title)or"Summon Status"end,function()return(UI.lastRiderHudPlan and UI.lastRiderHudPlan.sub)or"Follow the step shown on the button."end)
 Theme.ApplySummonButton(ab);ab:SetScript("OnClick",function()if not ab._osDimmed and OS.Rider and Rdr.active then RunPlan()end end)
 rh.actionBtn=ab
 rh.cancelBtn=P1(MkB(rh,"X",20,20,function()if OS.Rider and Rdr.Cancel then Rdr.Cancel()end end,"danger","Cancel Ride","Cancel active summon request."),TR,rh,-10,-77);rh.cancelBtn:Hide()
 rh.dismissBtn=P1(MkB(rh,"X",20,20,function()if OS.Rider and Rdr.EndRide then Rdr.EndRide()end end,"subtle","Finish / Dismiss","Dismiss arrived or completed ride."),TR,rh,-10,-77);rh.dismissBtn:Hide()
 rh.infoText=MkCl(rh,"",FH,12,-79,rh.cancelBtn,LT,-8)
 rh.stepBar=(OS.StepBar and IsFn(OS.StepBar.Create))and OS.StepBar.Create(rh,400,5,false)or nil
 if rh.stepBar then P1(rh.stepBar,TL,rh,10,-104)end;rh:Hide();UI.riderHud=rh;return rh
end
function UI.SyncRiderHud()
 if not UI.riderHud and IsFn(CreateFrame)then BuildRH()end
 local rh=UI.riderHud;if not rh then return end
 local a=OS.Rider and Rdr.active
 if not a or FSh()then SetAttn(rh.actionBtn,false);Sh(rh,false);return end
 local pl=(Rdr.NextButtonPlan and Rdr.NextButtonPlan())or{kind="wait",title="Requested",sub="",enabled=false};UI.lastRiderHudPlan=pl
 if rh.actionBtn then if rh.actionBtn.text then rh.actionBtn.text:SetText(pl.title or"Summon")end;if rh.actionBtn.sub then rh.actionBtn.sub:SetText(pl.sub or"")end;SetDim(rh.actionBtn,not pl.enabled)end
 local ar,rk=(Rdr.STAGE_RANK and Rdr.STAGE_RANK.arrived)or 8,(Rdr.STAGE_RANK and Rdr.STAGE_RANK[a.stage])or 0
 Sh(rh.cancelBtn,rk<ar);Sh(rh.dismissBtn,rk>=ar)
 local step,cap=1,Str(a.stage,a.status)
 if OS.StepBar and IsFn(OS.StepBar.RiderStep)then step,cap=OS.StepBar.RiderStep(a,Rdr.pendingInviteFrom,Rdr.pendingSummon)end
 local pZ=(Rdr.PriceZeroLabel and Rdr.PriceZeroLabel(a))or((a.isQuickRide or a.adapterId=="sumunion"or a.gifted)and"Free"or nil)
 if rh.infoText then rh.infoText:SetText((a.isQuickRide and"|cfffbbf24[QUICK]|r "or"|cff38bdf8[NORMAL]|r ")..Str(a.dest,"").." ("..FM(a.price,pZ)..") · "..Str(cap,""))end
 if rh.stepBar then SetSB(rh.stepBar,step,OS.StepBar.RIDER_LABELS,(step>=5)and"green"or"purple",nil);Sh(rh.stepBar,true)end
 SetAttn(rh.actionBtn,pl.enabled and true or false);Sh(rh,true)
end
local function BuildRide(p)
 p.modeListBtn=P1(MkB(p,"List",152,24,function()UI.SetRideMode("drivers")end,"default","List","Browse all active summon drivers."),TL,p,8,-6)
 p.modeMapBtn=P2(MkB(p,"Map",152,24,function()UI.SetRideMode("qb_map")end,"default","Map","View active summon hubs on the Azeroth map."),LT,p.modeListBtn,RT,4,0)
 p.modeQuickBtn=P2(MkB(p,"Quick Ride",152,24,function()UI.SetRideMode("qb_list")end,"default","Quick Ride","Fair-price Quick Ride hub list."),LT,p.modeMapBtn,RT,4,0)
 local cw=CreateFrame("Frame",nil,p);cw:SetSize(464,404);P1(cw,TL,p,8,-40)
 MkL(cw,"|cfff8fafcChoose how to find a summon|r",FNL,0,-10,TP)
 local sIcon=Theme.WOW.iconQuick
 local tf=(IsTbl(C_Spell)and IsFn(C_Spell.GetSpellTexture)and C_Spell.GetSpellTexture)or(IsFn(GetSpellTexture)and GetSpellTexture)or nil
 if tf then local okT,tx=pcall(tf,SUMMON_SPELL_ID);tx=okT and OS.Plain(tx,nil)or nil;if tx and tx~=""then sIcon=tx end end
 local chs={
  {key="list",title="List",sub="Browse every active driver and price",mode="drivers",icon=Theme.WOW.iconList,accent="purple",w=396,h=90,y=-42},
  {key="map",title="Map",sub="Pick a hub on the Azeroth map",mode="qb_map",icon=Theme.WOW.iconMap,accent="purple",w=396,h=90,y=-144},
  {key="quick",title="Quick Ride",sub="Fair-price hubs · Free or 10s - 2g",mode="qb_list",icon=sIcon,accent="gold",w=464,h=126,y=-250},
 }
 cw.btns={}
 for i=1,#chs do
  local ch=chs[i];local cb=CreateFrame("Button",nil,cw);cb:SetSize(ch.w,ch.h);P1(cb,TP,cw,0,ch.y)
  cb:SetScript("OnClick",function()UI.SetRideMode(ch.mode)end);Tip(cb,ch.title,ch.sub);Theme.ApplyChoiceCard(cb,ch.accent,ch);cw.btns[ch.key]=cb
 end
 cw:Hide();p.chooseWrap=cw
 local fc=MkCd(p,464,34,8,-34);p.filterCard=fc
 p.filterBox=P1(MkBx(fc,206,22),TL,fc,8,-6);p.filterHint=MkL(p.filterBox,"|cff64748bWhere to?|r",FHS,8,-5)
 p.filterBox:SetScript("OnTextChanged",function(self)
  if(self:GetText()or"")~=""then p.filterHint:Hide()else p.filterHint:Show()end
  if not p._suppressFilterChange then UI.driverScrollOffset,UI.qbScrollOffset=0,0;UI.RefreshRide(true)end
 end)
 p.filterBox:SetScript("OnEnterPressed",function(self)if self.ClearFocus then self:ClearFocus()end;UI.RefreshRide(true)end)
 p.clearFilterBtn=P2(MkB(fc,"X",22,22,function()
  p._suppressFilterChange=true;p.filterBox:SetText("");p._suppressFilterChange=false
  if p.filterHint then p.filterHint:Show()end;UI.driverScrollOffset,UI.qbScrollOffset=0,0;UI.RefreshRide(true)
 end,"subtle","Clear Filter","Reset destination search."),LT,p.filterBox,RT,2,0)
 p.pingBtn=P2(MkB(fc,"Refresh",78,22,function()
  local s,rem=Host.PingAll();if s>0 then Print("Refreshed active networks for drivers.")elseif rem and rem>0 then Print("Refresh cooldown: "..rem.."s.")end;UI.RefreshRide(true)
 end,"default","Refresh Networks","Refresh active summon networks (20s cooldown)."),LT,p.clearFilterBtn,RT,6,0)
 p.countLabel=MkCl(fc,"",FDS,328,nil,fc,RT,-8);if p.countLabel.SetJustifyH then p.countLabel:SetJustifyH(RT)end
 local b=MkCd(p,464,58,8,-72,PAL.bannerBg,PAL.voidPurpleLight)
 b.actionBtn=P1(MkB(b,"Cancel",58,18,function(self)if self._isDismiss then if Rdr.EndRide then Rdr.EndRide()end else Rdr.Cancel()end end,"danger","Cancel Ride","Cancel active summon request."),TR,b,-6,-4);b.actionBtn:Hide()
 b.text=MkCl(b,"",FHS,10,-7,nil,nil,-10)
 b.stepBar=(OS.StepBar and IsFn(OS.StepBar.Create))and OS.StepBar.Create(b,444,5,true)or nil
 if b.stepBar then P1(b.stepBar,BL,b,10,2);b.stepBar:Hide()end;b:Hide();p.banner=b
 local lf=CreateFrame("Frame",nil,p);lf:SetSize(464,300);P1(lf,TL,p,8,-72)
 local function EntL()UI.listHovering=true end
 local function LvL()if lf.IsMouseOver and lf:IsMouseOver()then return end;UI.listHovering=false;if UI.listDirty then UI.listDirty=false;if lf:IsShown()then UI.RefreshRide(true)end end end
 if lf.EnableMouse then lf:EnableMouse(true)end;lf:SetScript("OnEnter",EntL);lf:SetScript("OnLeave",LvL)
 lf:SetScript("OnHide",function()UI.listHovering,UI.listDirty=false,false end)
 if lf.EnableMouseWheel then lf:EnableMouseWheel(true);lf:SetScript("OnMouseWheel",function(_,d)UI.driverScrollOffset=max(0,UI.driverScrollOffset-(d or 0));UI.RefreshRide(true)end)end
 p.listFrame,p.rows=lf,{}
 p.driverScroll=P1(Theme.CreateScrollbar(lf,8,297,function(off)UI.driverScrollOffset=off;UI.RefreshRide(true)end),TR,lf,0,0)
 if p.driverScroll.HookScript then p.driverScroll:HookScript("OnLeave",LvL)end
 for i=1,MAX_DRIVER_ROWS do
  local row=CreateFrame("Button",nil,lf,BDT);row:SetSize(464,27);P1(row,TL,lf,0,-(i-1)*30);Theme.ApplyCard(row,false)
  row._lastW,row._lastSel,row._lastRo,row._lastFav,row._lastLine=464,false,false,false,""
  row:SetScript("OnEnter",EntL);row:SetScript("OnLeave",LvL)
  row:SetScript("OnClick",function(self)
   local k=self.driverKey;if not k or UI.selectedDriverKey==k then return end
   local pv=UI.selectedDriverKey;UI.selectedDriverKey=k
   for j=1,MAX_DRIVER_ROWS do local r=p.rows[j];if r and r.driverKey then if r.driverKey==pv and r._lastSel~=false then r._lastSel=false;Theme.ApplyCard(r,false)elseif r.driverKey==k and r._lastSel~=true then r._lastSel=true;Theme.ApplyCard(r,true)end end end
  end)
  row.blockBtn=P1(MkB(row,"Block",42,20,function(self)if self.driver then Blk.Add(self.driver.name,"driver","","ride_row")end end,"subtle","Block Driver","Hide driver locally."),RT,row,-6,0)
  row.favBtn=P2(MkB(row,"Fav",42,20,function(self)if self.driver then Rdr.ToggleFav(self.driver.name);UI.RefreshRide(true)end end,"default","Favorite","Pin driver locally."),RT,row.blockBtn,LT,-4,0)
  row.actBtn=P2(MkB(row,"Book",56,20,function(self)
   local d=self.driver;if not d then return end
   if d.readOnly then local c=Host.Get("chat");if c and c.OpenWhisper then c.OpenWhisper(d.name,d.dest)end
   else local ok,err=Rdr.BookDriver(d);if not ok then Print("Book failed: "..Str(err,"error"))end end
  end,"primary","Book / Whisper","Book driver or whisper [Chat] listing."),RT,row.favBtn,LT,-4,0)
  for _,bt in ipairs({row.actBtn,row.favBtn,row.blockBtn})do if bt.HookScript then bt:HookScript("OnEnter",EntL);bt:HookScript("OnLeave",LvL)end end
  row.text=MkCl(row,"",FHS,8,nil,row.actBtn,LT,-6);row:Hide();p.rows[i]=row
 end
 p.emptyLabel=MkCl(p,"No drivers heard yet. Click Refresh or open Quick Ride.",FDS,16,-94,nil,nil,-16)
 p.moreLabel=MkCl(p,"",FDS,16,-380,nil,nil,-16)
 local rb=CreateFrame("Button","OpenSummonRideActionBtn",p);rb:SetSize(436,46);P1(rb,TL,p,22,-408)
 rb.text=MkL(rb,"Quick Ride Summons",FNL,0,0,CT)
 Tip(rb,function()return(UI.lastRidePlan and UI.lastRidePlan.title)or"Quick Ride Summons"end,function()return(UI.lastRidePlan and UI.lastRidePlan.sub)or"Select bookings with fair drivers."end)
 Theme.ApplySummonButton(rb);if rb.sub then rb.sub:SetText("Select bookings with fair drivers")end
 rb:SetScript("OnClick",function()
  if rb._osDimmed then return end;if Rdr.active then RunPlan();return end
  if UI.rideMode=="qb_list"or UI.rideMode=="qb_map"then
   local l=QBM()and QBM().lastLoc;if l and l.qrAvailable then Rdr.QuickRideLocation(l.key,l.qrPrice)elseif l and l.canBookNormal then Rdr.QuickBookLocation(l.key,l.normalBookPrice)end;return
  end
  UI.SetRideMode("qb_list")
 end)
 p.rideActionBtn=rb
end
local function ClrDFoc(p)for _,b in ipairs({p.destBox,p.priceBox,p.noteBox,p.crewBox})do if b and IsFn(b.ClearFocus)then pcall(b.ClearFocus,b)end end end
local function BuildDrive(p)
 local sc=MkCd(p,464,184,8,-6);MkL(sc,"|cffc084fcShift Setup|r",FNS,10,-8)
 MkL(sc,"Destination:",FHS,10,-35);p.destBox=P1(MkBx(sc,224,22),TL,sc,100,-30)
 p.currentLocBtn=P2(MkB(sc,"Current Location",122,22,function()
  local cur=OS.Places.Current();if cur and cur~=""then p.destBox:SetText(cur);Drv.UpdateShiftFields(cur,nil,nil)else Print("Could not read your current zone.")end
 end,"default","Use Current Location","Fill Destination with your current WoW zone or subzone."),LT,p.destBox,RT,6,0)
 MkL(sc,"Price:",FHS,10,-65);p.priceBox=P1(MkBx(sc,102,22),TL,sc,100,-60);MkCl(sc,"e.g. 1g, 1g 50s, 0 = free",FDS,210,-65,nil,nil,-10)
 MkL(sc,"Note:",FHS,10,-95);p.noteBox=P1(MkBx(sc,352,22),TL,sc,100,-90)
 MkL(sc,"Quick Rides:",FHS,10,-125);MkCl(sc,"Quick Ride pool: Free or 10s - 2g",FDS,100,-125,nil,nil,-112)
 p.qrOptInBtn=P1(MkB(sc,"OFF",96,22,function()EnsureDB();Drv.SetAcceptQuickRides(not(DDb().acceptQuickRides==true));UpQr(p.qrOptInBtn,"ON","OFF")end,"subtle","Quick Rides",QrTip),TR,sc,-10,-120)
 if p.qrOptInBtn.SetMotionScriptsWhileDisabled then p.qrOptInBtn:SetMotionScriptsWhileDisabled(true)end
 MkL(sc,"Whisper back:",FHS,10,-155);MkCl(sc,"Auto-reply once/hr to /Services demand",FDS,100,-155,nil,nil,-112)
 p.wbSetupBtn=P1(MkB(sc,"OFF",96,22,function()EnsureDB();DDb().whisperBack=not(DDb().whisperBack and true or false);UI.RefreshDrive()end,"default","Whisper Back","Opt-in auto-whisper to matching /Services demand (1x/player/hr, >=8s gap)."),TR,sc,-10,-150)
 local cc=MkCd(p,464,140,8,-198);MkL(cc,"|cffc084fcClicker Crew|r",FNS,10,-10)
 p.inviteCrewBtn=P1(MkB(cc,"Invite Crew",96,20,function()
  local n,err=Drv.InviteCrew();if n and n>0 then Print("Invited "..n.." crew member(s).")elseif err then Print("Invite Crew failed: "..err)end
 end,"default","Invite Crew","Invite listed clicker crew to party/raid."),TR,cc,-10,-6)
 local function AddC()local ok,err=Drv.AddCrew(p.crewBox:GetText());if ok then p.crewBox:SetText("")else Print("Crew add failed: "..Str(err,"error"))end end
 p.crewBox=P1(MkBx(cc,386,22),TL,cc,10,-32)
 p.crewBox:SetScript("OnEnterPressed",function(self)AddC();if self.ClearFocus then self:ClearFocus()end end)
 p.addCrewBtn=P2(MkB(cc,"Add",52,22,AddC,"default","Add Crew","Add clicker character name (max 3)."),LT,p.crewBox,RT,6,0)
 p.crewEmptyLabel=MkCl(cc,"Add up to 3 clicker names (Friends/Guild for pre-invite online status).",FDS,12,-74,nil,nil,-12)
 p.crewRows={}
 for i=1,MAX_CREW_ROWS do
  local row=MkCd(cc,444,22,10,-60-(i-1)*26,PAL.cardSubBg,PAL.btnBorder)
  row.rmBtn=P1(MkB(row,"x",20,16,function(self)if self.crewName then Drv.RemoveCrew(self.crewName)end end,"danger","Remove Crew","Remove clicker from list."),RT,row,-3,0)
  row.statusBadge=P2(MkFS(row,FHS),RT,row.rmBtn,LT,-8,0);row.text=MkCl(row,"",FHS,8,nil,row.statusBadge,LT,-8);row:Hide();p.crewRows[i]=row
 end
 local sb=CreateFrame("Button",nil,p);sb:SetSize(436,46);P1(sb,TL,p,22,-402)
 sb.text=MkL(sb,"Start Summon Service",FNL,0,0,CT);Tip(sb,"Start / Return","Open the Mini HUD as your only active shift window.")
 Theme.ApplySummonButton(sb);if sb.sub then sb.sub:SetText("Opens Mini HUD & Summon Portal")end
 sb:SetScript("OnClick",function()
  local rd,rp,nt=San(p.destBox:GetText(),40),San(p.priceBox:GetText(),24),San(p.noteBox:GetText(),48)
  if rd==""then Print("Enter a Destination or click Current Location first.");return end
  local pp,lp=OS.ParseMoney(rp),rp:lower()
  local zOk=lp==""or lp:find("^0+%.?0*%s*[gsc]?$")~=nil or lp:find("^0+%s*g%s+0+%s*s$")~=nil or lp:find("free",1,true)~=nil or lp:find("ask",1,true)~=nil
  if pp==0 and not zOk then Print("Invalid Price '"..rp.."' — use e.g. 1g, 1g 50s, or 0 for free.");return end
  ClrDFoc(p);p._lastDbDest,p._lastDbPrice,p._lastDbNote=nil,nil,nil;if UI.frame then UI.frame:Hide()end
  if Drv.state=="closed"then Drv.Open(rd,pp,nil,nt)elseif not Drv.UpdateShiftFields(rd,pp,nt)then UI.SyncCastButton()end
 end)
 p.startServiceBtn=sb
end
local function GetHealth()
 if Host and IsFn(Host.ConnectionHealth)then local ok,h=pcall(Host.ConnectionHealth);if ok and IsTbl(h)then return h end end
 return{level="loading",summary="Checking networks...",rows={},primaryFix=nil}
end
local lastHAt=-1
local function RefHealth(force)
 local sm=UI.reachModal and UI.reachModal:IsShown();if not(FSh()or sm)then return end
 local now=OS.Now()
 if not force and not sm and UI.connBtn and UI.connBtn._osLastConnLbl=="OK"and lastHAt>=0 and now>=lastHAt and(now-lastHAt)<1 then return end
 lastHAt=now;local h=UI.RefreshConnectionBadge();if sm then UI.RefreshReachModal(h)end
end
local function RunFix(fix)if not fix then return end;if Host and IsFn(Host.RunFix)then Host.RunFix(fix)end;RefHealth(true);if FSh()then UI.RefreshAll()end end
local function BuildNets(p)
 p.rows={}
 for i=1,MAX_NET_ROWS do
  local row=MkCd(p,464,48,8,-8-(i-1)*53)
  row.toggleBtn=P1(MkB(row,"Toggle",72,24,function(self)
   if not self.adapterId then return end
   if InCbt()or IsRes()then Print("Finish combat/restriction before toggling networks.");return end
   Host.SetEnabled(self.adapterId,not Host.IsEnabled(self.adapterId))
  end,"default","Toggle Adapter","Enable or disable network adapter."),RT,row,-10,0)
  row.fixBtn=P2(MkB(row,"Fix",54,24,function(self)if self.fix then RunFix(self.fix)end end,"warn","Fix Network","Run one-click fix for this network."),RT,row.toggleBtn,LT,-6,0)
  row.fixBtn:Hide();row.title=MkCl(row,"",FN,10,-8,nil,nil,-148);row.meta=MkCl(row,"",FDS,10,-27,nil,nil,-148);row._lastHasFix=true;row:Hide();p.rows[i]=row
 end
end
local function BuildBlk(p)
 local fc=MkCd(p,464,62,8,-6)
 MkL(fc,"Name:",FHS,8,-13);p.nameBox=P1(MkBx(fc,156,22),TL,fc,50,-8);MkL(fc,"Role:",FHS,214,-13)
 p.roleBtn=P1(MkB(fc,"both",68,22,function()UI.blockRoleIdx=(UI.blockRoleIdx%#BLOCK_ROLES)+1;p.roleBtn.text:SetText(BLOCK_ROLES[UI.blockRoleIdx])end,"default","Block Role","Cycle both / driver / rider."),TL,fc,248,-8)
 p.addBtn=P1(MkB(fc,"Add Block",132,22,function()
  local ok,err=Blk.Add(p.nameBox:GetText(),BLOCK_ROLES[UI.blockRoleIdx]or"both",p.noteBox:GetText(),"manual")
  if ok then p.nameBox:SetText("");p.noteBox:SetText("")else Print("Block failed: "..Str(err,"invalid"))end
 end,"primary","Add Block","Add player to local blocklist (silent drop)."),TL,fc,324,-8)
 MkL(fc,"Note:",FHS,8,-39);p.noteBox=P1(MkBx(fc,266,22),TL,fc,50,-34)
 p.clearLetDownBtn=P1(MkB(fc,"Clear Let-Downs",132,22,function()Rdr.ClearLetDown();Print("Cleared local let-down penalties.");UI.RefreshBlocklist()end,"subtle","Clear Let-Downs","Clear active 24h let-down penalties."),TL,fc,324,-34)
 p.letDownLabel=MkCl(p,"",FDS,10,-76,nil,nil,-10)
 local lf=CreateFrame("Frame",nil,p);lf:SetSize(464,290);P1(lf,TL,p,8,-96)
 if lf.EnableMouseWheel then lf:EnableMouseWheel(true);lf:SetScript("OnMouseWheel",function(_,d)UI.blockScrollOffset=max(0,UI.blockScrollOffset-(d or 0));UI.RefreshBlocklist()end)end
 p.rows={}
 for i=1,MAX_BLOCK_ROWS do
  local row=MkCd(lf,464,28,0,-(i-1)*32)
  row.unblockBtn=P1(MkB(row,"Unblock",66,20,function(self)if self.entryKey or self.entryName then Blk.Remove(self.entryKey or self.entryName)end end,"default","Unblock","Remove from blocklist."),RT,row,-6,0)
  row.text=MkCl(row,"",FHS,8,nil,row.unblockBtn,LT,-6);row:Hide();p.rows[i]=row
 end
 p.emptyLabel=MkCl(p,"Blocklist is empty.",FDS,16,-110,nil,nil,-16);p.moreLabel=MkCl(p,"",FDS,24,-418,nil,nil,-24)
end
local function BuildSet(p)
 local sc=MkCd(p,464,436,8,-2);MkCl(sc,"OpenSummons Settings (saved locally per account):",FN,12,-6,nil,nil,-12)
 local function AddT(y,l,tip,gF,sF)MkCl(sc,l,FHS,12,y-3,nil,nil,-108);return P1(MkB(sc,"ON",78,17,function()sF(not gF());UI.RefreshSettings()end,"default",l,tip),TR,sc,-12,y)end
 p.autoInviteBtn=AddT(-22,"Auto-Invite Riders","Invite incoming riders automatically when Available.",function()return DDb().autoInvite~=false end,function(v)if Drv and Drv.SetAutoInvite then Drv.SetAutoInvite(v)else DDb().autoInvite=v;UI.SyncCastButton()end;if UI.panels and UI.panels.drive then UpQr(UI.panels.drive.qrOptInBtn,"ON","OFF")end end)
 p.whisperBackBtn=AddT(-40,"Whisper-Back /Services","Reply once/hr to matching public requests (opt-in).",function()return DDb().whisperBack and true or false end,function(v)DDb().whisperBack=v;if UI.miniHud and UI.miniHud:IsShown()then RefMH()end end)
 p.autoThankBtn=AddT(-58,"Auto-Thank Driver (Rider)","Whisper thanks on Thank & Leave click.",function()return OS.db.rider.autoThank~=false end,function(v)OS.db.rider.autoThank=v end)
 p.soundsBtn=AddT(-76,"Alert Sounds & Flash","Sound & flash on request, invite, summon.",function()return DDb().sounds and true or false end,function(v)DDb().sounds=v end)
 p.autoPauseBtn=AddT(-94,"Auto-Pause Driver Shift","Auto-pause on combat, death, shards, AFK, taxi, instance.",function()return DDb().autoPause and true or false end,function(v)DDb().autoPause=v;Drv.EvaluateAutoPause()end)
 p.autoLeaveBtn=AddT(-112,"Auto-Leave Party on Cancel","Leave group automatically when clicking Cancel.",function()return OS.db.rider.autoLeaveOnCancel and true or false end,function(v)OS.db.rider.autoLeaveOnCancel=v end)
 p.partyCalloutBtn=AddT(-130,"Party Callout in Macro","Append /p callout trimmed first to <=255B.",function()return DDb().partyCallout and true or false end,function(v)DDb().partyCallout=v;UI.SyncCastButton()end)
 p.minimapBtn=AddT(-148,"Show Minimap Button","Show/hide minimap icon (/os minimap).",function()return OS.db.ui.showMinimap~=false end,function(v)if OS.MinimapButton then OS.MinimapButton.SetShown(v)else OS.db.ui.showMinimap=v end end)
 p.mapPinsBtn=AddT(-166,"Show World Map Pins","Show OpenSummons logo pins on World Map (/os mappins).",function()return OS.db.ui.showMapPins~=false end,function(v)OS.db.ui.showMapPins=v;if OS.WorldMapPins and OS.WorldMapPins.Refresh then OS.WorldMapPins.Refresh()end end)
 MkCl(sc,"Realm Ruleset",FHS,12,-188,nil,nil,-108)
 p.rulesetBtn=P1(MkB(sc,"Auto",78,20,function()
  EnsureDB();local cur,nxt=Str(DDb().ruleset,""),RULESETS[1]
  for i=1,#RULESETS do if RULESETS[i]:lower()==cur:lower()then nxt=RULESETS[(i%#RULESETS)+1];break end end
  DDb().ruleset=nxt
  if OS.ClearOtherRuleset then OS.ClearOtherRuleset()end
  if Host and Host.RemoveDriver then for _,d in ipairs(Host.GetDrivers("",true))do local rn=d.rawName or d.name;for _,id in ipairs({"native","wuber","wyft","sumunion"})do Host.RemoveDriver(id,rn)end end end
  if Host and Host.PingAll then Host.PingAll(true)end
  if Drv.IsBroadcasting()then Host.BroadcastShift(Drv.GetShift())end;UI.RefreshSettings()
 end,"default","Realm Ruleset","Cycle Auto / EU-PvE..US-HC ruleset code."),TR,sc,-12,-186)
 MkCl(sc,"Seats Mode",FHS,12,-210,nil,nil,-168)
 p.seatsModeBtn=P1(MkB(sc,"Auto",78,20,function()
  EnsureDB();local cur,nxt=Str(DDb().seatsMode,"auto"):lower(),SEATS_MODES[1]
  for i=1,#SEATS_MODES do if SEATS_MODES[i]==cur then nxt=SEATS_MODES[(i%#SEATS_MODES)+1];break end end
  Drv.SetSeatsMode(nxt);UI.RefreshSettings()
 end,"default","Seats Mode","Auto detects party (5) / raid (40); Manual uses the count beside it."),TR,sc,-62,-208)
 p.seatsBox=P1(MkBx(sc,42,20,function(self)local n=floor(Num(self:GetText(),-1));if n>=0 then Drv.SetSeats(n)end;UI.RefreshSettings()end),TR,sc,-12,-208)
 local function SvSh()EnsureDB();DDb().minShards=max(0,floor(Num(p.minShardsBox:GetText(),1)));Drv.EvaluateAutoPause()end
 local function SvCd()EnsureDB();DDb().adCooldown=max(300,min(1800,floor(Num(p.adCooldownBox:GetText(),900))))end
 local function SvKw()EnsureDB();local kw=San(p.kwBox:GetText(),20);if kw~=""then DDb().whisperKeyword=kw end end
 local function SvAd()EnsureDB();local s=San(p.adTextBox:GetText(),180);if s~=""then DDb().adText=s end end
 local function SvPt()EnsureDB();DDb().partyText=San(p.partyTextBox:GetText(),160);UI.SyncCastButton()end
 MkL(sc,"Min Shards:",FHS,12,-237);p.minShardsBox=P1(MkBx(sc,38,20,function()SvSh();UI.RefreshSettings()end),TL,sc,84,-234)
 MkL(sc,"CD(s):",FHS,132,-237);p.adCooldownBox=P1(MkBx(sc,52,20,function()SvCd();UI.RefreshSettings()end),TL,sc,170,-234)
 MkL(sc,"Whisper word:",FHS,232,-237);p.kwBox=P1(MkBx(sc,134,20,function()SvKw();UI.RefreshSettings();UI.SyncCastButton()end),TR,sc,-12,-234)
 MkCl(sc,"/Services Ad Template ({dest}, {price}):",FHS,12,-259,nil,nil,-12);p.adTextBox=P1(MkBx(sc,440,22,SvAd),TL,sc,12,-274)
 MkCl(sc,"Party Callout Template ({rider}, {dest}, {price}):",FHS,12,-301,nil,nil,-12);p.partyTextBox=P1(MkBx(sc,440,22,SvPt),TL,sc,12,-316)
 P1(MkB(sc,"Save Settings",112,24,function()SvSh();SvCd();SvKw();SvAd();SvPt();Print("Settings saved.");UI.RefreshAll()end,"primary","Save Settings","Apply numeric and template settings."),TL,sc,12,-345)
 p.historyLabel=MkCl(sc,"",FNS,136,-351,nil,nil,-12)
 MkCl(sc,"Test Mode (UI Sandbox)",FHS,12,-380,nil,nil,-108)
 p.testModeBtn=P1(MkB(sc,"OFF",78,20,function()OS.TestMode.SetEnabled(not IsTM())end,"subtle","Test Mode (UI Sandbox)","Seed local synthetic drivers to test UI without sending network traffic (/os testmode)."),TR,sc,-12,-376)
 MkCl(sc,"Keybindings: ESC -> Key Bindings -> AddOns -> OpenSummons",FDS,12,-405,nil,nil,-12)
end
local function UpNav()
 if not UI.tabs then return end
 local cnt=(OS.Block and Blk.Count)and Blk.Count()or 0
 if UI.tabs.blocklist and UI.tabs.blocklist.text and UI._lastBlockCnt~=cnt then UI._lastBlockCnt=cnt;UI.tabs.blocklist.text:SetText("Blocklist ("..cnt..")")end
 for id,btn in pairs(UI.tabs)do Theme.ApplyTab(btn,id==UI.activeTab)end
end
function UI.RefreshTestBadge()Sh(UI.testBadge,IsTM())end
function UI.RefreshConnectionBadge(health)
 if not UI.connBtn then return health end
 lastHAt=OS.Now();local h=health or GetHealth();local lvl=h and h.level or"loading"
 local var,lbl=(lvl=="ok")and"success"or((lvl=="error")and"danger"or"warn"),(lvl=="ok")and"OK"or((lvl=="error")and"!"or"..")
 if UI.connBtn._osLastConnLbl~=lbl then UI.connBtn._osLastConnLbl=lbl;UI.connBtn.text:SetText(lbl)end
 BtnStyle(UI.connBtn,var);UI.connBtn._osTipTitle="Connection: "..Str(h and h.summary,lvl)
 UI.connBtn._osTipBody=(h and h.primaryFix and h.primaryFix.label)and("Click to open diagnostics · Fix: "..h.primaryFix.label)or"Click to open Connection & Fix diagnostics."
 return h
end
function UI.RefreshRide(force)
 local p=UI.panels and UI.panels.ride;if not p then return end;EnsureDB()
 local pr=Host.PingCooldownRemaining and Host.PingCooldownRemaining()or 0
 local pt=pr>0 and("Refresh "..pr.."s")or"Refresh";if p.pingBtn._osLastTxt~=pt then p.pingBtn._osLastTxt=pt;p.pingBtn.text:SetText(pt)end
 local a,mode=Rdr.active,UI.rideMode or"choose";if mode=="choose"and a then mode,UI.rideMode="drivers","drivers"end
 if p._lastMode~=mode then
  p._lastMode=mode
  if p.modeListBtn then BtnStyle(p.modeListBtn,mode=="drivers"and"tabActive"or"default")end
  if p.modeMapBtn then BtnStyle(p.modeMapBtn,mode=="qb_map"and"tabActive"or"default")end
  if p.modeQuickBtn then BtnStyle(p.modeQuickBtn,mode=="qb_list"and"tabActive"or"default")end
 end
 if mode=="choose"then
  Sh(p.chooseWrap,true);Sh(p.filterCard,false);p.banner:Hide();p.listFrame:Hide();p.emptyLabel:Hide();p.moreLabel:Hide();Sh(p.rideActionBtn,false)
  if QBM()and QBM().HideAll then QBM().HideAll()end;return
 end
 Sh(p.chooseWrap,false);Sh(p.filterCard,true);Sh(p.rideActionBtn,true)
 local listY=a and-134 or-72
 if a then
  local sr=Rdr.STAGE_RANK or{};local isArr=(sr[a.stage]or 0)>=(sr.arrived or 8)
  local step,cap=1,Str(a.stage,a.status)
  if OS.StepBar and IsFn(OS.StepBar.RiderStep)then step,cap=OS.StepBar.RiderStep(a,Rdr.pendingInviteFrom,Rdr.pendingSummon)end
  local qi=(Num(a.queuePos,0)>0 and(" Q#"..floor(a.queuePos))or"")..(Num(a.eta,0)>0 and(" ~"..floor(a.eta).."s")or"")
  if p.banner._lastIsArr~=isArr then
   p.banner._lastIsArr,p.banner.actionBtn._isDismiss=isArr,isArr
   p.banner.actionBtn.text:SetText(isArr and"Dismiss"or"Cancel");BtnStyle(p.banner.actionBtn,isArr and"subtle"or"danger")
   p.banner.actionBtn._osTipTitle=isArr and"Finish / Dismiss"or"Cancel Ride"
   p.banner.actionBtn._osTipBody=isArr and"Dismiss arrived or completed ride."or"Cancel active summon request."
   p.banner.text:ClearAllPoints();P1(p.banner.text,TL,p.banner,10,-7);P1(p.banner.text,TR,p.banner,-70,-7)
  end
  local pZ=(Rdr.PriceZeroLabel and Rdr.PriceZeroLabel(a))or((a.isQuickRide or a.adapterId=="sumunion"or a.gifted)and"Free"or nil)
  p.banner.text:SetText((a.isQuickRide and"|cfffbbf24[QUICK]|r "or"|cff38bdf8[NORMAL]|r ")..a.driver.." -> "..a.dest.." ("..FM(a.price,pZ)..") · "..cap..qi)
  Sh(p.banner.actionBtn,true)
  if p.banner.stepBar then
   if p.banner.stepBar._osLastLayoutW~=444 then p.banner.stepBar._osLastLayoutW=444;p.banner.stepBar:Layout(444)end
   SetSB(p.banner.stepBar,step,OS.StepBar.RIDER_LABELS,(step>=5)and"green"or"purple",nil);Sh(p.banner.stepBar,true)
  end
  Sh(p.banner,true)
 elseif p.banner:IsShown()then
  p.banner.actionBtn:Hide();if p.banner.stepBar then SetSB(p.banner.stepBar,0,OS.StepBar.RIDER_LABELS,"purple",nil);p.banner.stepBar:Hide()end;p.banner:Hide()
 end
 if p._lastListY~=listY then
  p._lastListY=listY;if QBM()and QBM().SetTopOffset then QBM().SetTopOffset(listY)end
  p.listFrame:ClearAllPoints();P1(p.listFrame,TL,p,8,listY);p.listFrame:SetSize(464,a and 240 or 300)
  p.emptyLabel:ClearAllPoints();P1(p.emptyLabel,TL,p,16,listY-16);P1(p.emptyLabel,TR,p,-16,listY-16)
 end
 local flt=p.filterBox and p.filterBox:GetText()or""
 if mode=="qb_list"or mode=="qb_map"then
  p.listFrame:Hide();p.emptyLabel:Hide();p.moreLabel:Hide()
  local sl,mt=nil,nil;if QBM()and QBM().Refresh then sl,mt=QBM().Refresh(mode,flt,force)end
  local ct=(mt and mt.totalLocations or 0).." hubs · |cfffbbf24"..(mt and mt.qrLocations or 0).." Quick|r"
  if p._lastCountTxt~=ct then p._lastCountTxt=ct;p.countLabel:SetText(ct)end
  if p.rideActionBtn then
   local ic=InCbt()or IsRes()
   if a then local rp=Rdr.NextButtonPlan();SetCta(p.rideActionBtn,rp,rp.title or"Ride",rp.sub or"",not rp.enabled)
   elseif sl and sl.qrAvailable then local s="Quick Ride · "..sl.qrCount.." open";SetCta(p.rideActionBtn,{title="Quick Ride: "..sl.name,sub=s,enabled=not ic},"Quick Ride: "..Tr(sl.name,16).." ("..FM(sl.qrPrice,"Free")..")",s,ic)
   elseif sl and sl.canBookNormal then local s="No Quick Ride available · normal list";SetCta(p.rideActionBtn,{title="Book Normal: "..sl.name,sub=s,enabled=not ic},"Book Normal: "..Tr(sl.name,14).." ("..FM(sl.normalBookPrice)..")",s,ic)
   else SetCta(p.rideActionBtn,{title="Select a hub",sub="",enabled=false},"Select a hub","",true)end
   SetAttn(p.rideActionBtn,(a~=nil and UI.lastRidePlan and UI.lastRidePlan.enabled)and true or false)
  end
  return
 end
 if QBM()and QBM().HideAll then QBM().HideAll()end
 if p.listFrame:IsShown()then
  if UI.listHovering and p.listFrame.IsMouseOver and not p.listFrame:IsMouseOver()then UI.listHovering=false end
  if not force and UI.listHovering then UI.listDirty=true;return end
 end
 if force then UI.listDirty=false end;p.listFrame:Show();p.moreLabel:Show()
 local drivers,vis=Host.GetDrivers(flt,false),a and 8 or MAX_DRIVER_ROWS
 UI.driverScrollOffset=min(UI.driverScrollOffset,max(0,#drivers-vis))
 local hasS=false;if p.driverScroll then p.driverScroll:SetHeight(vis*30-3);hasS=p.driverScroll:Update(UI.driverScrollOffset,vis,#drivers)end
 local rw,favs=hasS and 452 or 464,(OS.db and OS.db.rider and OS.db.rider.favs)or{}
 Sh(p.emptyLabel,#drivers==0)
 local ct=#drivers..(#drivers==1 and" driver"or" drivers");if p._lastCountTxt~=ct then p._lastCountTxt=ct;p.countLabel:SetText(ct)end
 for i=1,MAX_DRIVER_ROWS do
  local row,d=p.rows[i],(i<=vis)and drivers[UI.driverScrollOffset+i]or nil
  if d then
   if row._lastW~=rw then row._lastW=rw;row:SetWidth(rw)end
   local sel=(d.key==UI.selectedDriverKey);if row._lastSel~=sel then row._lastSel=sel;Theme.ApplyCard(row,sel)end
   local ak=OS.AltRealmlessKey and OS.AltRealmlessKey(d.key)or nil
   local fav=(favs[d.key]or(ak and favs[ak]))and true or false
   if row._lastDrv~=d or row._lastFav~=fav then
    row._lastDrv,row.driverKey=d,d.key;local ro=d.readOnly and true or false
    local ln=(fav and"|cfffbbf24*|r "or"")..d.name.." - "..d.dest.."  "..FM(d.price,d.quickRide and"Free"or nil).."  "..StateColor(d.state)..((d.seats~=nil and d.seats==0)and" |cfffb7185FULL|r"or"").." Q:"..d.queue.." "..SourceBadge(d)
    if row._lastLine~=ln then row._lastLine=ln;row.text:SetText(ln)end
    row.actBtn.driver,row.favBtn.driver,row.blockBtn.driver=d,d,d
    if row._lastRo~=ro then row._lastRo=ro;row.actBtn.text:SetText(ro and"Whisper"or"Book");BtnStyle(row.actBtn,ro and"default"or"primary")end
    if row._lastFav~=fav then row._lastFav=fav;row.favBtn.text:SetText(fav and"Unfav"or"Fav")end
   end
   if not row:IsShown()then row:Show()end
  else row.driverKey,row._lastDrv=nil,nil;if row:IsShown()then row:Hide()end end
 end
 local mt=#drivers>vis and("Showing "..(UI.driverScrollOffset+1).."-"..min(#drivers,UI.driverScrollOffset+vis).." of "..#drivers)or""
 if p._lastMoreTxt~=mt then p._lastMoreTxt=mt;p.moreLabel:SetText(mt)end
 if p.rideActionBtn then
  if a and Rdr.NextButtonPlan then local rp=Rdr.NextButtonPlan();SetCta(p.rideActionBtn,rp,rp.title or"Quick Ride Summons",rp.sub or"",not rp.enabled)
  else SetCta(p.rideActionBtn,{title="Quick Ride Summons",sub="Select bookings with fair drivers",enabled=true},"Quick Ride Summons","Select bookings with fair drivers",false)end
  SetAttn(p.rideActionBtn,(a~=nil and UI.lastRidePlan and UI.lastRidePlan.enabled)and true or false)
 end
end
function UI.RefreshDrive()
 local p=UI.panels and UI.panels.drive;if not p then return end;EnsureDB()
 local dD,pr,dN=DDb().dest or"Orgrimmar",floor(Num(DDb().price,0)),DDb().note or"";local dP=pr>0 and FM(pr)or"0"
 if not HasFoc(p.destBox)and p._lastDbDest~=dD then p._lastDbDest=dD;p.destBox:SetText(dD)end
 if not HasFoc(p.priceBox)and p._lastDbPrice~=dP then p._lastDbPrice=dP;p.priceBox:SetText(dP)end
 if not HasFoc(p.noteBox)and p._lastDbNote~=dN then p._lastDbNote=dN;p.noteBox:SetText(dN)end
 UpQr(p.qrOptInBtn,"ON","OFF")
 if p.wbSetupBtn then local on=DDb().whisperBack and true or false;p.wbSetupBtn.text:SetText(on and"ON"or"OFF");BtnStyle(p.wbSetupBtn,on and"primary"or"default")end
 local crew=Drv.CrewList();Sh(p.crewEmptyLabel,#crew==0)
 for i=1,MAX_CREW_ROWS do
  local row,c=p.crewRows[i],crew[i]
  if c then row.text:SetText(Tr(c.name,26));row.statusBadge:SetText((c.status=="group")and"|cff34d399In Group|r"or((c.status=="online")and"|cff38bdf8Online|r"or"|cff94a3b8Offline|r"));row.rmBtn.crewName=c.name;row:Show()
  else row:Hide()end
 end
 if p.startServiceBtn then local op=Drv.state~="closed";p.startServiceBtn.text:SetText(op and"Return to Mini HUD"or"Start Summon Service");if p.startServiceBtn.sub then p.startServiceBtn.sub:SetText(op and"Show active shift Mini HUD"or"Opens Mini HUD & Summon Portal")end end
 if UI.reachModal and UI.reachModal:IsShown()then UI.RefreshReachModal()end;UI.SyncCastButton()
end
local function HCol(l)return l=="ok"and"|cff34d399"or(l=="error"and"|cfffb7185"or(l=="loading"and"|cfff59e0b"or"|cff94a3b8"))end
function UI.RefreshReachModal(health)
 local m=UI.reachModal;if not m then return end
 local h=health or GetHealth();local rows=(h and IsTbl(h.rows))and h.rows or{}
 if m.subText then m.subText:SetText(HCol(h and h.level)..Str(h and h.summary,"Checking connection...").."|r")end
 for i=1,MAX_CONN_ROWS do
  local r,d=m.rows[i],rows[i]
  if r and d then
   r.lbl:SetText(Str(d.label,""));r.val:SetText(HCol(d.level)..Str(d.value,"").."|r");r.val:ClearAllPoints()
   if d.fix then r.fixBtn.fix,r.fixBtn._osTipTitle,r.fixBtn._osTipBody=d.fix,Str(d.fix.label,"Fix"),"Run one-click fix for "..Str(d.label,"issue")..".";r.fixBtn.text:SetText(Str(d.fix.label,"Fix"));r.fixBtn:Show();P2(r.val,RT,r.fixBtn,LT,-6,0)
   else r.fixBtn.fix=nil;r.fixBtn:Hide();P1(r.val,RT,r,-8,0)end;r:Show()
  elseif r then r.fixBtn.fix=nil;r.fixBtn:Hide();r:Hide()end
 end
 local rc=max(1,min(MAX_CONN_ROWS,#rows));m.fixCard:ClearAllPoints();P1(m.fixCard,TL,m,14,-(56+rc*24))
 local shF=false
 if h and h.primaryFix then
  shF=true;m.primaryFixBtn.fix,m.primaryFixBtn._osTipTitle,m.primaryFixBtn._osTipBody=h.primaryFix,Str(h.primaryFix.label,"Fix"),"Apply recommended one-click fix."
  m.primaryFixBtn.text:SetText(Str(h.primaryFix.label,"Fix"));m.primaryFixBtn:Show();m.fixText:ClearAllPoints();P1(m.fixText,LT,m.fixCard,10,0);P2(m.fixText,RT,m.primaryFixBtn,LT,-8,0);m.fixText:SetText("Fix first: "..Str(h.primaryFix.label,h.summary))
 elseif h and h.level~="ok"and h.summary and h.summary~=""then
  shF=true;m.primaryFixBtn.fix=nil;m.primaryFixBtn:Hide();m.fixText:ClearAllPoints();P1(m.fixText,LT,m.fixCard,10,0);P1(m.fixText,RT,m.fixCard,-10,0);m.fixText:SetText(h.summary)
 else m.primaryFixBtn.fix=nil;m.primaryFixBtn:Hide()end
 if shF then PaintBox(m.fixCard,PAL.bannerBg,(h.level=="error")and PAL.dangerBorder or((h.level=="loading")and PAL.warnBorder or PAL.stoneBorder));m.fixCard:Show();m:SetSize(380,148+rc*24)
 else m.fixCard:Hide();m:SetSize(380,100+rc*24)end
end
function UI.ToggleReachModal()
 if not UI.reachModal then
  if not IsFn(CreateFrame)then return end
  local m=CreateFrame("Frame","OpenSummonReachModal",UIParent,BDT)
  m:SetSize(380,296);P1(m,CT,UIParent,0,0);m:SetFrameStrata("FULLSCREEN_DIALOG");m:SetMovable(true);m:EnableMouse(true);m:RegisterForDrag("LeftButton")
  if m.SetClampedToScreen then m:SetClampedToScreen(true)end
  m:SetScript("OnDragStart",function(self)self:StartMoving()end);m:SetScript("OnDragStop",function(self)self:StopMovingOrSizing()end)
  HookHide(m,StopDrag);Theme.ApplyPanelFrame(m,PAL.voidPurpleLight)
  MkL(m,"|cfff8fafcConnection & Diagnostics|r",FNL,14,-12);m.subText=MkCl(m,"|cff94a3b8Checking network status...|r",FDS,14,-32,nil,nil,-14);m.rows={}
  for i=1,MAX_CONN_ROWS do
   local r=MkCd(m,352,22,14,-52-(i-1)*24,PAL.cardBg,PAL.stoneBorder)
   r.fixBtn=P1(MkB(r,"Fix",64,18,function(self)if self.fix then RunFix(self.fix)end end,"warn","Fix","Run one-click fix."),RT,r,-4,0)
   r.fixBtn:Hide();r.lbl=MkCl(r,"",FHS,8,nil,nil,nil,-175);r.val=P1(MkFS(r,FHS),RT,r,-8,0);r:Hide();m.rows[i]=r
  end
  m.fixCard=MkCd(m,352,42,14,-200,PAL.bannerBg,PAL.dangerBorder)
  m.primaryFixBtn=P1(MkB(m.fixCard,"Fix",72,22,function(self)if self.fix then RunFix(self.fix)end end,"warn","Fix","Run recommended one-click fix."),RT,m.fixCard,-8,0);m.primaryFixBtn:Hide()
  m.fixText=P1(P1(MkFS(m.fixCard,FHS),LT,m.fixCard,10,0),RT,m.fixCard,-10,0)
  if m.fixText.SetWordWrap then m.fixText:SetWordWrap(true)end;if m.fixText.SetJustifyH then m.fixText:SetJustifyH(LT)end
  P1(MkB(m,"Check again",170,26,function()if Drv and Drv.CheckReachabilityNow then Drv.CheckReachabilityNow()end;if Host and Host.PingAll then Host.PingAll()end;UI.RefreshReachModal(UI.RefreshConnectionBadge())end,"primary","Check Again","Send a fresh beacon and ping now."),BL,m,14,12)
  P1(MkB(m,"Close",170,26,function()m:Hide()end,"default","Close","Close diagnostics."),BR,m,-14,12)
  m:Hide();UI.reachModal=m
 end
 if UI.reachModal:IsShown()then UI.reachModal:Hide()else UI.RefreshReachModal(UI.RefreshConnectionBadge());UI.reachModal:Show()end
end
local function FindFix(a,on,health)
 if not a or a.isStub then return nil end
 local lbl=Str(a.label or a.name,a.id);if not on then return{label="Enable "..lbl,kind="enable_nets",target=a.id}end
 if IsFn(a.NeedsManualJoin)and a.NeedsManualJoin()then
  local rawCh=IsFn(a.ActiveChannelName)and a.ActiveChannelName()or""
  local ch=(IsStr(rawCh)and rawCh~="")and rawCh or(a.id=="sumunion"and"SummonersUnion"or a.id)
  return{label="Join "..ch,kind="join",target=ch}
 end
 if health and IsTbl(health.rows)then
  local idL,lbL=Str(a.id,""):lower(),lbl:lower()
  for i=1,#health.rows do
   local hr=health.rows[i]
   if hr and hr.fix and hr.level~="ok"then
    local rl,tl=Str(hr.label,""):lower(),Str(hr.fix.target,""):lower()
    if(hr.adapterId and hr.adapterId==a.id)or(idL~=""and(rl:find(idL,1,true)or tl==idL))or(idL=="native"and(rl:find("opensummon",1,true)or rl:find("opensum",1,true)))or(lbL~=""and rl:find(lbL,1,true))then return hr.fix end
   end
  end
 end
 return nil
end
function UI.RefreshNetworks()
 local p=UI.panels and UI.panels.networks;if not p then return end;EnsureDB()
 local stDB,list,health=OS.db.stats or{},Host.List(),GetHealth()
 for i=1,MAX_NET_ROWS do
  local row,a=p.rows[i],list[i]
  if a then
   local on,st,lbl=Host.IsEnabled(a.id),IsFn(a.Stats)and a:Stats()or{},Str(a.label or a.name,a.id)
   row.title:SetText(lbl.."  "..(on and"|cff34d399ON|r"or"|cff94a3b8OFF|r"))
   if a.isStub then row.meta:SetText(a.stubNote or"Stub")
   elseif a.id=="chat"then row.meta:SetText("RX: "..(st.rx or 0).."  Seen: "..(st.seen or 0).."  Ads: "..(stDB.chatAdsSeen or 0).."  /Services: "..(stDB.servicesPosts or 0))
   elseif a.id=="wuber"or a.id=="wyft"or a.id=="sumunion"then
    local rf=IsFn(a.ReachFacts)and a.ReachFacts()or nil
    local rawCh=(IsFn(a.ActiveChannelName)and a.ActiveChannelName())or(rf and rf.channel)or""
    local chN=(IsStr(rawCh)and rawCh~="")and rawCh or(a.id=="sumunion"and"SummonersUnion"or nil)
    local man=(IsFn(a.NeedsManualJoin)and a.NeedsManualJoin())or(rf and rf.needsManualJoin)or false
    local jnd=on and((rf and rf.joined)or(chN and chN~=""and OS.GetChannelIdByName(chN)>0))
    local cs=""
    if on and chN and chN~=""then
     if rf and rf.channelCapHit then cs="  |cfffb7185Channels full|r"
     elseif rf and rf.refusedReason then cs="  |cfffb7185Refused: "..Str(rf.refusedReason,"").."|r"
     elseif man then cs="  |cfff59e0bFix: /join "..chN.."|r"
     elseif jnd then cs="  Ch: "..chN
     elseif IsFn(OS.IsChannelDisabled)and OS.IsChannelDisabled(chN)then cs="  |cfff59e0bDisabled slot|r"
     elseif rf and rf.loginDeferred then cs="  |cfff59e0bJoining...|r"
     else cs="  |cfff59e0bNot joined|r"end
    end
    local nt=(a.id=="sumunion"and not(on and man))and(cs~=""and" · Passive; ignores flag sync"or"  Passive; ignores flag sync")or""
    row.meta:SetText("RX:"..(st.rx or 0).." TX:"..(st.tx or 0).." Seen:"..(st.seen or 0)..cs..nt)
   else row.meta:SetText("RX: "..(st.rx or 0).."  TX: "..(st.tx or 0).."  Seen: "..(st.seen or 0).."  Dropped: "..(st.dropped or 0))end
   row.toggleBtn.adapterId=a.id;row.toggleBtn.text:SetText(on and"Disable"or"Enable")
   row.toggleBtn._osTipBody=a.id=="sumunion"and"Enable or disable Summoners Union (Passive; ignores flag sync)."or"Enable or disable network adapter."
   local fix=FindFix(a,on,health);local hf=fix~=nil
   if row._lastHasFix~=hf then row._lastHasFix=hf;row.meta:ClearAllPoints();P1(row.meta,TL,row,10,-27);P1(row.meta,TR,row,hf and-148 or-88,-27)end
   if fix then row.fixBtn.fix,row.fixBtn._osTipTitle,row.fixBtn._osTipBody=fix,Str(fix.label,"Fix Network"),"Run one-click fix for "..lbl..".";row.fixBtn:Show()else row.fixBtn.fix=nil;row.fixBtn:Hide()end
   row:Show()
  else row:Hide()end
 end
end
function UI.RefreshBlocklist()
 local p=UI.panels and UI.panels.blocklist;if not p then return end;EnsureDB()
 local entries=Blk.List();UI.blockScrollOffset=min(UI.blockScrollOffset,max(0,#entries-MAX_BLOCK_ROWS))
 local nowE,ld=OS.Epoch(),{}
 for k,v in pairs(OS.db.rider.letDown or{})do if OS.FairSort.IsLetDownActive(v,nowE)then ld[#ld+1]=k end end;table.sort(ld)
 p.letDownLabel:SetText(#ld>0 and("Active let-downs ("..#ld.."): "..tconcat(ld,", "))or"Active let-downs (24h local penalty): none.")
 Sh(p.emptyLabel,#entries==0)
 for i=1,MAX_BLOCK_ROWS do
  local row,e=p.rows[i],entries[UI.blockScrollOffset+i]
  if e then row.text:SetText(e.name.." |cffa855f7["..e.role.."]|r"..((e.note and e.note~="")and(" - "..e.note)or""));row.unblockBtn.entryKey,row.unblockBtn.entryName=e.key,e.name;row:Show()else row:Hide()end
 end
 local rem=#entries-(UI.blockScrollOffset+MAX_BLOCK_ROWS)
 p.moreLabel:SetText(rem>0 and("+"..rem.." more blocked (scroll wheel)")or("Total blocked: "..#entries))
end
local function PaintBtn(b,on)b.text:SetText(on and"ON"or"OFF");BtnStyle(b,on and"primary"or"subtle")end
local function SyncTMB()local b=UI.panels and UI.panels.settings and UI.panels.settings.testModeBtn;if not b then return end;local tm=IsTM();b.text:SetText(tm and"ON"or"OFF");BtnStyle(b,tm and"warn"or"subtle")end
function UI.RefreshSettings()
 local p=UI.panels and UI.panels.settings;if not p then return end;EnsureDB()
 local d,r,h=OS.db.driver,OS.db.rider,OS.db.history or{}
 PaintBtn(p.autoInviteBtn,d.autoInvite~=false);PaintBtn(p.whisperBackBtn,d.whisperBack and true or false);PaintBtn(p.autoThankBtn,r.autoThank~=false)
 PaintBtn(p.soundsBtn,d.sounds and true or false);PaintBtn(p.autoPauseBtn,d.autoPause and true or false);PaintBtn(p.autoLeaveBtn,r.autoLeaveOnCancel and true or false)
 PaintBtn(p.partyCalloutBtn,d.partyCallout and true or false);PaintBtn(p.minimapBtn,OS.db.ui.showMinimap~=false)
 if p.mapPinsBtn then PaintBtn(p.mapPinsBtn,OS.db.ui.showMapPins~=false)end
 local det=IsFn(OS.DetectRuleset)and OS.DetectRuleset()or""
 p.rulesetBtn.text:SetText((d.ruleset and d.ruleset~="")and d.ruleset or(det~=""and("Auto ("..det..")")or"Auto"))
 if p.seatsModeBtn then
  local m=Str(d.seatsMode,"auto"):lower();p.seatsModeBtn.text:SetText(m:sub(1,1):upper()..m:sub(2))
  if p.seatsBox and not HasFoc(p.seatsBox)then p.seatsBox:SetText(tostring(floor(Num(d.seats,3))))end
  if p.seatsBox and p.seatsBox.SetEnabled then p.seatsBox:SetEnabled(m=="manual")end
 end
 if not HasFoc(p.minShardsBox)then p.minShardsBox:SetText(tostring(floor(Num(d.minShards,1))))end
 if not HasFoc(p.adCooldownBox)then p.adCooldownBox:SetText(tostring(floor(Num(d.adCooldown,900))))end
 if not HasFoc(p.kwBox)then p.kwBox:SetText(Str(d.whisperKeyword,"summon"))end
 if not HasFoc(p.adTextBox)then p.adTextBox:SetText(Str(d.adText,""))end
 if not HasFoc(p.partyTextBox)then p.partyTextBox:SetText(Str(d.partyText,""))end
 SyncTMB();if p.historyLabel then p.historyLabel:SetText("Local history: "..floor(Num(h.rides,0)).." rides | "..floor(Num(h.summons,0)).." summons")end
end
local function RefTab(t,f)
 if t=="ride"then UI.RefreshRide(f)elseif t=="drive"then UI.RefreshDrive()elseif t=="networks"then UI.RefreshNetworks()
 elseif t=="blocklist"then UI.RefreshBlocklist()elseif t=="settings"then UI.RefreshSettings()end
end
function UI.RefreshAll()if not FSh()then return end;UpNav();UI.RefreshTestBadge();UI.RefreshConnectionBadge();RefTab(UI.activeTab,true)end
function UI.SetRideMode(mode)
 UI.rideMode=(mode=="qb_list"or mode=="qb_map"or mode=="choose")and mode or"drivers"
 UI.qbScrollOffset,UI.listHovering,UI.listDirty=0,false,false;if OS.QuickBookMenu then QBM().hovering,QBM().dirty=false,false end
 if UI.panels and UI.panels.ride then if FSh()and UI.activeTab=="ride"then UI.RefreshRide(true)else UI.ShowTab("ride")end end
end
function UI.OpenDriversFiltered(dest,driverKey)
 if not UI.frame then UI.Create()end;UI.rideMode,UI.selectedDriverKey="drivers",driverKey
 local rp=UI.panels and UI.panels.ride
 if rp and rp.filterBox and dest~=nil then local t=Str(dest,"");rp._suppressFilterChange=true;rp.filterBox:SetText(t);rp._suppressFilterChange=false;Sh(rp.filterHint,t=="");UI.driverScrollOffset=0 end
 if UI.ShowTab then UI.ShowTab("ride")end
end
function UI.ShowTab(name)
 if not UI.frame then UI.Create()end;if not UI.frame then return end
 local t=Str(name,"ride"):lower();if not UI.panels[t]then t="ride"end
 local ws=UI.frame:IsShown();UI.activeTab=t;EnsureDB();OS.db.ui.activeTab=t
 if t=="drive"and Drv and Drv.RequestCrewExternalRefresh then Drv.RequestCrewExternalRefresh()end
 for k,p in pairs(UI.panels)do if k==t then p:Show()else p:Hide()end end
 UI.frame:Show();UI.SyncRiderHud();UpNav();if not ws then UI.RefreshTestBadge();UI.RefreshConnectionBadge()end;RefTab(t,true)
end
function UI.Toggle()
 if not UI.frame then UI.Create()end;if not UI.frame then return end
 if UI.frame:IsShown()then UI.frame:Hide();UI.SyncCastButton();UI.SyncRiderHud()else UI.ShowTab(OS.db and OS.db.ui and OS.db.ui.activeTab or"ride")end
end
local V_ANC={TOPLEFT=true,TOP=true,TOPRIGHT=true,LEFT=true,CENTER=true,RIGHT=true,BOTTOMLEFT=true,BOTTOM=true,BOTTOMRIGHT=true}
local function ApplyPos(f)
 if not f then return end
 local u=OS.db and OS.db.ui
 local pt=(IsTbl(u)and not IsSec(u.point)and IsStr(u.point)and V_ANC[u.point])and u.point or CT
 local x,y=OS.OptNum(IsTbl(u)and u.x or nil)or 0,OS.OptNum(IsTbl(u)and u.y or nil)or 0
 if math.abs(x)>4000 or math.abs(y)>4000 then pt,x,y=CT,0,0 end;f:ClearAllPoints();P1(f,pt,UIParent,x,y)
end
local function SavePos(f)
 if not f or not IsFn(f.GetPoint)then return end
 local ok,pt,_,_,x,y=pcall(f.GetPoint,f,1);if not ok or IsSec(pt)or not IsStr(pt)or not V_ANC[pt]then return end
 local fx,fy=OS.OptNum(x),OS.OptNum(y);if not fx or not fy or math.abs(fx)>4000 or math.abs(fy)>4000 then return end
 EnsureDB();OS.db.ui.point,OS.db.ui.x,OS.db.ui.y=pt,floor(fx+0.5),floor(fy+0.5)
end
function UI.Create()
 if UI.frame or not IsFn(CreateFrame)then return UI.frame end
 local f=CreateFrame("Frame","OpenSummonMainFrame",UIParent,BDT)
 f:SetSize(520,580);ApplyPos(f);f:SetFrameStrata("DIALOG");f:SetMovable(true);f:EnableMouse(true)
 if f.SetClampedToScreen then f:SetClampedToScreen(true)end;f:RegisterForDrag("LeftButton")
 f:SetScript("OnDragStart",function(self)self._dragging=true;self:StartMoving()end)
 f:SetScript("OnDragStop",function(self)self._dragging=false;self:StopMovingOrSizing();SavePos(self)end)
 HookHide(f,function(self)local w=self._dragging;self._dragging=false;StopDrag(self);if w then SavePos(self)end end)
 Theme.ApplyWindowChrome(f);Theme.ApplyHeader(f)
 local tb=CreateFrame("Frame",nil,f,BDT);tb:SetSize(48,18)
 if f._osHeader and f._osHeader.title then P2(tb,LT,f._osHeader.title,RT,8,0)else P1(tb,TL,f,240,-30)end
 PaintBox(tb,PAL.warnBg,PAL.warnBorder);tb.text=MkL(tb,"|cfffbbf24[TEST]|r",FHS,0,0,CT);tb:Hide();UI.testBadge=tb
 UI.connBtn=P1(MkB(f,"..",24,24,function()UI.ToggleReachModal()end,"warn","Connection Status","Click to open Connection & Fix diagnostics."),TR,f,-74,-27)
 P1(MkB(f,"X",24,24,function()f:Hide();UI.SyncCastButton();UI.SyncRiderHud()end,"danger","Close","Hide OpenSummons."),TR,f,-44,-27)
 local strip=f:CreateTexture(nil,"BACKGROUND",nil,-3);Theme.SetSolid(strip,{0.06,0.055,0.048,1})
 P1(strip,TL,f,18,-61);P1(strip,TR,f,-18,-61);strip:SetHeight(34);UI.tabStrip=strip
 local sdiv=f:CreateTexture(nil,"BORDER",nil,1);Theme.SetSolid(sdiv,{0.62,0.52,0.30,0.90})
 P1(sdiv,TL,f,18,-95);P1(sdiv,TR,f,-18,-95);sdiv:SetHeight(1);UI.tabDivider=sdiv
 UI.tabs,UI.panels={},{}
 local navs={{"ride","Ride",26,54,"Browse drivers and book summons."},{"drive","Drive",86,58,"Run a Warlock shift, crew, and queue."},{"networks","Networks",150,78,"Enable or disable summon networks."},{"blocklist","Blocklist (0)",322,96,"Manage local blocklist and let-downs."},{"settings","Settings",424,68,"Configure alerts, ruleset, and templates."}}
 for i=1,#navs do
  local nd=navs[i];UI.tabs[nd[1]]=P1(MkB(f,nd[2],nd[4],32,function()UI.ShowTab(nd[1])end,"tab",nd[2],nd[5]),TL,f,nd[3],-62)
  local pan=CreateFrame("Frame",nil,f);pan:SetSize(480,462);P1(pan,TL,f,20,-98);pan:Hide();UI.panels[nd[1]]=pan
 end
 BuildRide(UI.panels.ride);if QBM()and QBM().Build then QBM().Build(UI.panels.ride)end
 BuildDrive(UI.panels.drive);BuildNets(UI.panels.networks);BuildBlk(UI.panels.blocklist);BuildSet(UI.panels.settings)
 f:Hide();UI.frame=f;BuildCast();UI.SyncRiderHud();UpNav();UI.RefreshTestBadge();UI.RefreshConnectionBadge();return f
end
local drPend=false
local function RunDrRef()drPend=false;if not(FSh()or(UI.reachModal and UI.reachModal:IsShown()))then return end;RefHealth();if FSh()and UI.activeTab=="ride"then UI.RefreshRide()end end
OS.On("DRIVERS_CHANGED",function()if drPend then return end;if not(FSh()or(UI.reachModal and UI.reachModal:IsShown()))then return end;drPend=true;OS.After(0.2,RunDrRef)end)
OS.On("DEMAND_CHANGED",function()if FSh()and UI.activeTab=="ride"and(UI.rideMode=="qb_list"or UI.rideMode=="qb_map")then UI.RefreshRide()end end)
OS.On("RIDER_CHANGED",function()
 if OS.QuickBookMenu then QBM()._cache=nil end
 local na=(OS.Rider and Rdr.active~=nil)and true or false;if na and not UI.hadActiveRide and FSh()then UI.frame:Hide()end
 UI.hadActiveRide=na;UI.SyncRiderHud();if FSh()and UI.activeTab=="ride"then UI.RefreshRide(true)end
end)
OS.On("DRIVER_CHANGED",function()RefHealth();if FSh()and UI.activeTab=="drive"then UI.RefreshDrive()else UI.SyncCastButton()end end)
OS.On("NETWORKS_CHANGED",function()RefHealth(true);if FSh()and UI.activeTab=="networks"then UI.RefreshNetworks()end end)
OS.On("TESTMODE_CHANGED",function()UI.SyncCastButton();UI.SyncRiderHud();SyncTMB();if FSh()then UI.RefreshAll()else UI.RefreshTestBadge()end end)
OS.On("BLOCKLIST_CHANGED",function()UpNav();if FSh()then if UI.activeTab=="blocklist"then UI.RefreshBlocklist()elseif UI.activeTab=="ride"then UI.RefreshRide(true)end end end)
OS.On("DB_READY",function()UI.hadActiveRide=(OS.Rider and Rdr.active~=nil)and true or false;if UI.frame then ApplyPos(UI.frame)end;UI.SyncCastButton();UI.SyncRiderHud();if FSh()then UI.RefreshAll()end end)
RegEv("PLAYER_REGEN_DISABLED",function()
 if UI.castBtn then
  UI.castButtonDirty=true
  if UI.castBtn.combatText and UI.castBtn._osLastCbtTxt~="|cfff59e0bPaused during combat|r"then UI.castBtn._osLastCbtTxt="|cfff59e0bPaused during combat|r";UI.castBtn.combatText:SetText("|cfff59e0bPaused during combat|r")end
  if UI.castBtn.combatLabel and(UI.castBtn:IsShown()or(Drv and Drv.state~="closed"))then UI.castBtn.combatLabel:Show()end
  SetDim(UI.castBtn,true);SetAttn(UI.castBtn,false)
 end
 UI.SyncRiderHud();if FSh()and UI.activeTab=="ride"then UI.RefreshRide(true)end
end)
RegEv("PLAYER_REGEN_ENABLED",function()
 if UI.miniHud and UI.miniHud._stopDragOnRegen then UI.miniHud._stopDragOnRegen=false;pcall(UI.miniHud.StopMovingOrSizing,UI.miniHud);RefQD(true)end
 if UI.castBtn then if UI.castBtn.combatLabel then UI.castBtn.combatLabel:Hide()end;SetDim(UI.castBtn,false);if UI.castButtonDirty then UI.castBtn._osLastMacro=nil end end
 if UI.castButtonDirty or(Drv and Drv.state~="closed")then UI.SyncCastButton()end
 UI.SyncRiderHud();if FSh()and UI.activeTab=="ride"then UI.RefreshRide(true)end
end)
RegEv("ADDON_RESTRICTION_STATE_CHANGED",function()UI.SyncCastButton();UI.SyncRiderHud();if FSh()and UI.activeTab=="ride"then UI.RefreshRide(true)end end)
RegEv("PLAYER_MOUNT_DISPLAY_CHANGED",function()if Drv and Drv.state~="closed"then UI.SyncCastButton()end end)
OS.Every(1,function()
 if UI.miniHud and UI.miniHud:IsShown()then UpAd()end
 if Drv and Drv.HasPendingQuickRide and Drv.HasPendingQuickRide()and not InCbt()and not IsRes()then UI.SyncCastButton(true)end
 local now=OS.Now()
 if(now-UI.lastReachTick)>=5 then
  UI.lastReachTick=now;if UI.miniHud and UI.miniHud:IsShown()then UpReach()end
  local h=(UI.connBtn and FSh())and UI.RefreshConnectionBadge()or nil
  if UI.reachModal and UI.reachModal:IsShown()then UI.RefreshReachModal(h)end
 end
 if FSh()and UI.activeTab=="ride"and UI.panels and UI.panels.ride and UI.panels.ride.pingBtn then
  local pb=UI.panels.ride.pingBtn;local rem=Host.PingCooldownRemaining and Host.PingCooldownRemaining()or 0
  local txt=rem>0 and("Refresh "..rem.."s")or"Refresh";if pb._osLastTxt~=txt then pb._osLastTxt=txt;pb.text:SetText(txt)end
 end
end)
function UI.HandleSlash(raw)
 local cmd=Str(raw,""):lower():match("^%s*(.-)%s*$")or""
 if cmd==""or cmd=="show"or cmd=="toggle"then UI.Toggle()
 elseif cmd=="open"or cmd=="available"then local st=Drv.Open();Print(st=="open"and("Now AVAILABLE ("..Drv.GetShift().dest..").")or("Shift "..st:upper()..(Drv.pauseReason and(" ("..Drv.pauseReason..")")or"").."."))
 elseif cmd=="pause"then if Drv.state=="closed"then Print("Shift is UNAVAILABLE. Start Summon Service first.")else Drv.Pause("manual");Print("Driver shift PAUSED.")end
 elseif cmd=="resume"then if Drv.state=="closed"then Print("Shift is UNAVAILABLE. Start Summon Service first.")else local st=Drv.Resume();Print("Driver shift "..st:upper()..(Drv.pauseReason and(" ("..Drv.pauseReason..")")or"")..".")end
 elseif cmd=="close"or cmd=="unavailable"then Drv.Close();Print("Now UNAVAILABLE.")
 elseif cmd=="mini"then if Drv and Drv.state~="closed"then if UI.frame then UI.frame:Hide()end;UI.SyncCastButton()else UI.ShowTab("drive")end
 elseif cmd=="qb"or cmd=="locations"then UI.SetRideMode("qb_list")
 elseif cmd=="map"then UI.SetRideMode("qb_map")
 elseif cmd=="reach"then UI.ToggleReachModal()
 elseif cmd=="testmode"then OS.TestMode.SetEnabled(not IsTM())
 elseif cmd=="mappins"then EnsureDB();OS.db.ui.showMapPins=not(OS.db.ui.showMapPins~=false);if OS.WorldMapPins and OS.WorldMapPins.Refresh then OS.WorldMapPins.Refresh()end;if FSh()then UI.RefreshSettings()end;Print("World Map pins "..(OS.db.ui.showMapPins and"shown."or"hidden."))
 elseif cmd=="fairness"then EnsureDB();local st=OS.db.stats or{};Print("Zero-VIP Guarantee: every driver sorts strictly by local prefs, availability, price, queue, and hourly TieHash (ignored VIP: "..(st.ignoredVigFlags or 0).." flags / "..(st.ignoredVigProofs or 0).." proofs). See FAIRNESS.md.")
 elseif cmd=="networks"or cmd=="drive"or cmd=="ride"then UI.ShowTab(cmd)
 elseif cmd=="blocklist"or cmd=="block"then UI.ShowTab("blocklist")
 elseif cmd=="settings"or cmd=="config"then UI.ShowTab("settings")
 elseif cmd=="minimap"then if OS.MinimapButton and OS.MinimapButton.Toggle then Print("Minimap button "..(OS.MinimapButton.Toggle()and"shown."or"hidden."));if FSh()then UI.RefreshSettings()end end
 elseif cmd=="status"then EnsureDB();local ds,dr=Drv.GetShift(),Host.GetDrivers("");Print("Shift="..Drv.state.." Dest="..ds.dest.." Shards="..OS.ShardCount().." Drivers="..#dr.." IgnoredProofs="..(OS.db.stats.ignoredVigProofs or 0))
 else Print("Commands: /os [toggle|ride|qb|map|drive|mini|reach|testmode|mappins|networks|blocklist|settings|minimap|fairness|available|pause|resume|unavailable|status]")end
end
UI.Helpers={MakeLabel=MkL,MakeClip=MkCl,MakeCard=MkCd,MakeBtn=MkB,MakeBox=MkBx,HasFocusSafe=HasFoc,SetShown=Sh}
_G.BINDING_HEADER_OPENSUMMON="OpenSummons"
_G.BINDING_NAME_OPENSUMMON_TOGGLE="Toggle OpenSummons Window"
rawset(_G,"BINDING_NAME_CLICK OpenSummonCastButton:LeftButton","Driver Summon / Next Action")
_G.SLASH_OPENSUMMON1,_G.SLASH_OPENSUMMON2,_G.SLASH_OPENSUMMON3="/os","/opensummon","/opensummons"
if not IsTbl(_G.SlashCmdList)then _G.SlashCmdList={}end
_G.SlashCmdList["OPENSUMMON"]=UI.HandleSlash
RegEv("PLAYER_LOGIN",function()UI.Create()end)
