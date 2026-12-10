-- Scene-local progression. No save fields, growing history or timer per card.
local T={}
local R=require('offline/TrusteeRules')
local page,transition,guard,epoch=nil,nil,nil,0
local function cancelTimer(p)
 if p and p.timer then SchedulerCom:unscheduleScriptEntry(p.timer);p.timer=nil end
end
local function notify(s)if s and messagebox then messagebox:create1('提示',s)end end
local function button(F)
 if F.updateTrusteeshipButton then F.updateTrusteeshipButton()end
end
function T.stop(F,why)
 F=F or Fightsystem;epoch=epoch+1;cancelTimer(page)
 if page then page.epoch=epoch end
 if F then F.bTrusteeshipFight=false;button(F)end
 -- Never cancel the wave producer or committed resource loading here. Their
 -- callbacks must finish even after the player turns continuous progression off.
 notify(why)
end
function T.exit(F)
 T.stop(F);require('offline/TrustWork').cancel();require('offline/TrustResources').cancel();page=nil;transition=nil
 if guard then guard.closed=true;require('offline/Challenges').release(guard.req)end
 if F then F.updateTrusteeshipButton=nil end
end
function T.attach(F,node)
 cancelTimer(page);epoch=epoch+1
 page={node=node,epoch=epoch,F=F,result=F.msg_cardFightResult}
 return page
end
function T.detach(p)
 cancelTimer(p)
 if page==p then page=nil end
end
function T.later(p,delay,fn)
 if not p or page~=p or not p.F.bTrusteeshipFight then return end
 cancelTimer(p)
 p.timer=SchedulerCom:scheduleScriptFunc(function()
  cancelTimer(p)
  if page==p and p.epoch==epoch and p.F.bTrusteeshipFight then fn()end
 end,delay,false)
end
function T.toggle(F)
 if not F.bTrusteeshipFight then T.stop(F)
 elseif page and page.F==F then T.later(page,3,function()T.advance(F,page)end)end
end
function T.bind(F,req)
 if transition and transition.to==req.msg2s.enterFight.missionID then
  R.bind(req,transition.source);transition.req=req
 end
end
function T.advance(F,p)
 if not p or page~=p or p.epoch~=epoch or not F.bTrusteeshipFight or transition then return false end
 if require('offline/Challenges').busy()or require('offline/TrustWork').busy()then return false end
 -- A result callback can run in the middle of notification delivery. Wait for
 -- its completion, not for another account scan or another battle calculation.
 if Offline.scheduled or #Offline.pending>0 then
  T.later(p,0,function()T.advance(F,p)end);return false
 end
 local id,why,source,stage=R.choose(Offline,p.result);stage=stage or 1
 if not id then T.stop(F,why);return false end
 cancelTimer(p)
 transition={from=F.CurrentMissionId,wave=F.CurrentRoundId,to=id,stage=stage,source=source,scene=F.fightScene}
 F.bTrustSendFight=true;F.bWaitTrustResult=true;F.bAutoFight=true
 F.CurrentMissionId=id;F.CurrentRoundId=stage
 local prefix=math.floor(id/100000);local tower=prefix==415 or prefix==416
 if tower and TowerLogic then TowerLogic:setMissionID(id)end
 local ok,err=pcall(function()
  if tower then
   F.SendStartFightMsg_PVE_Tower(0)
   assert(F.bSendFightMsg,'千层塔下一层出战未提交')
  else F.SendStartFightMsg_PVE_COMMON()end
 end)
 if not ok then
  F.CurrentMissionId=transition.from;F.CurrentRoundId=transition.wave
  if tower and TowerLogic then TowerLogic:setMissionID(transition.from)end
  F.bTrustSendFight=false;F.bWaitTrustResult=false;transition=nil
  T.stop(F,tostring(err));return false
 end
 return true
end
function T.workDone(ok,err,cancelled,req,scene)
 local F=Fightsystem
 if not ok then
  if transition and not transition.committed then
   F.CurrentMissionId=transition.from;F.CurrentRoundId=transition.wave;transition=nil
   if TowerLogic and require('offline/TowerMaterials').isTower(F.CurrentMissionId)then
    TowerLogic:setMissionID(F.CurrentMissionId)
   end
  end
  F.bTrustSendFight=false;F.bWaitTrustResult=false
  T.stop(F,cancelled and nil or err);return
 end
 local b=require('offline/Challenges').get(req)
 guard={req=req,key=b.serial..':'..b.stage,scene=scene}
 if transition then transition.committed=true end
end
function T.accept(msg)
 if not guard then return true end
 local key=Offline.battleMessageKeys and Offline.battleMessageKeys[msg]
 if key~=guard.key then return true end
 if guard.closed or guard.scene~=Fightsystem.fightScene then
  require('offline/Challenges').release(guard.req);return false
 end
 guard=nil;return true
end
function T.result(F,result)
 local tr=transition
 if not tr or result.missionID~=tr.to or result.fightCount~=tr.stage then return false end
 tr.committed=true
 if tr.scene~=F.fightScene then transition=nil;return true end
 -- The real response has already been copied once by FightSysBase. Resource
 -- readiness only resumes presentation; it never sends a second request.
 require('offline/TrustResources').start(tr.to,function(ok,err)
  if transition~=tr or tr.scene~=F.fightScene then return end
  if not ok then T.stop(F,err);return end
  F.bWaitTrustResult=false;F.EnterFightAgain()
 end)
 return true
end
function T.map(F)
 local tr=transition
 if not tr then return false end
 transition=nil;T.detach(page)
 require('offline/TrustResources').releaseUnused()
 local old,new=card_pworld_desc[tr.from],card_pworld_desc[tr.to]
 assert(new and old,'托管地图配置缺失')
 if old.MapID==new.MapID then return false end
 F.Layer_map:removeAllChildrenWithCleanup(true);F.tiledMap=nil
 F.arrObjInfo={}
 F.EnterTiledMap(string.format('map/fightMap/combatmap%d/map.tmx',new.MapID),1)
 F.AddMapObj();return true
end
return T
