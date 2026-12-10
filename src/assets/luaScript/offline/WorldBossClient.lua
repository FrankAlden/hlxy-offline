-- Client lifetime for the one existing isolated worker. No polling/history.
local C={continueType=0}
local W=require('offline/TrustWork')
local request,owner,cancelling
local wanted,waitSchedule,workSchedule
local startWanted
local function stopWaiting()
 if waitSchedule then SchedulerCom:unscheduleScriptEntry(waitSchedule);waitSchedule=nil end
 wanted=nil
end
local function isInfo(req,id)
 local q=req and req.msg2s;local p=card_cs_pb
 return q and q.type==p.BOSS and q.boss.cmd==p.BOSS_INFO and q.boss.bossID==id
end
local function freshInfo(id)
 local L=WorldbossLogic;local info=L.CSBossInfo
 local at=L.CSBossInfoCacheTime and L.CSBossInfoCacheTime[id]
 if not info or info.bossID~=id or not at then return false end
 local now=GetServerTime()
 if now<at or now-at>=L.bossInfoCacheTime then return false end
 local B=require('offline/WorldBoss')
 if not B.acceptInfo(Offline,info)then return false end
 return true -- Always open; epoch/revision effects are checked against committed state above.
end
local function tryInfo()
 local target=wanted
 if not target or C.page~=target.page or WorldbossLogic.lastBossID~=target.id then stopWaiting();return end
 -- Wait only for an existing transaction/delivery batch, never poll Boss data.
 if request or W.busy()or Offline.scheduled or #Offline.pending>0 then return end
 stopWaiting()
 WorldbossLogic:getBossInfo(target.id)
end
function C.ensureInfo(page,id,force)
 if not page or C.page~=page then return end
 if request and not cancelling and isInfo(request,id)then
  owner=page;stopWaiting();return
 end
 if not force and freshInfo(id)then stopWaiting();return end
 wanted={page=page,id=id}
 tryInfo()
 if wanted and not waitSchedule then waitSchedule=SchedulerCom:scheduleScriptFunc(tryInfo,0,false)end
end
function C.handles(req)
 local p=card_cs_pb;local q=req.msg2s
 return q.type==p.BOSS or(q.type==p.ENTER_FIGHT and require('offline/WorldBoss').isBoss(q.enterFight.missionID))
end
function C.start(O,req)
 if request then return false end
 request=req;owner=C.page or(Fightsystem and Fightsystem.fightScene);cancelling=false
 local function done(success,err,cancelled,q)
  local completedOwner=owner
  request=nil;owner=nil;cancelling=false
  if not success then
   C.restartPage=nil
   if startWanted and startWanted.page==completedOwner then startWanted=nil end
   require('offline/FeatureEconomy').release(q);require('offline/Challenges').release(q)
   if ReconnectMgr then ReconnectMgr:RemoveReconnectingLayer()end
   if not cancelled and err and messagebox then messagebox:create1('提示',tostring(err):match('^[^\n]+'))end
  end
 end
 local function launch()
  if cancelling then
   if workSchedule then SchedulerCom:unscheduleScriptEntry(workSchedule);workSchedule=nil end
   done(false,nil,true,req);return true
  end
  if W.busy()or O.scheduled or #O.pending>0 then return false end
  if workSchedule then SchedulerCom:unscheduleScriptEntry(workSchedule);workSchedule=nil end
  return W.start(O,req,function()O.send(req)end,done)
 end
 -- The original battle sender emits OTHER_TEAM before ENTER_FIGHT. Its ack
 -- must drain first; retain one operation instead of silently dropping battle.
 if launch()then return true end
 workSchedule=SchedulerCom:scheduleScriptFunc(launch,0,false)
 return true
end
function C.cancel(page)
 if startWanted and(page==nil or startWanted.page==page)then startWanted=nil end
 if page==nil or C.restartPage==page then C.restartPage=nil end
 if (page==nil or C.page==page)and C.resumeInfo then
  C.resumeInfo=nil
  if WorldbossChallengeUI then WorldbossChallengeUI.hideUI()end
 end
 if wanted and(page==nil or page==wanted.page)then stopWaiting()end
 if request and(page==nil or page==owner)then
  cancelling=true
  if not workSchedule then W.cancel()end
 end
 if page==nil or C.page==page then C.page=nil end
end
function C.busy()return request~=nil end
function C.queueStart(page,id)
 if not page or C.page~=page then return end
 -- Remember one start click only while its information query is pending.
 -- A double-click on a mutation must never queue a second battle or restart.
 if request and not(request.msg2s.type==card_cs_pb.BOSS and request.msg2s.boss.cmd==card_cs_pb.BOSS_INFO)then return end
 startWanted={page=page,id=id};C.ensureInfo(page,id,true)
end
function C.onInfo(info)
 local target=startWanted
 if not target or target.page~=C.page or target.id~=info.bossID then return end
 startWanted=nil;WorldbossPworldInfoUI:startFight()
end
function C.confirmRestart(id)
 local page=C.page;local B=require('offline/WorldBoss')
 if not page or C.busy()then return end
 local epoch,revision=B.identity(Offline.state,id)
 messagebox:create4('开启新一轮','本轮已结算。是否开启新一轮？历史最高伤害保留，本轮首次挑战免费。',function()
  if C.page~=page or WorldbossLogic.lastBossID~=id or C.busy()then return end
  local e,r=B.identity(Offline.state,id)
  if e~=epoch or r~=revision then C.ensureInfo(page,id,true);return end
  local q=card_cs_pb.CltPkgBody();q.msg2s.type=card_cs_pb.BOSS
  q.msg2s.boss.cmd=card_cs_pb.BOSS_FINISH;q.msg2s.boss.bossID=id;B.bindRestart(q)
  C.restartPage=page
  if not NetEngine:SendMsgToSvr(q)then C.restartPage=nil end
 end)
end
function C.afterRestart(info)
 local page=C.restartPage;C.restartPage=nil
 if page and C.page==page and WorldbossLogic.lastBossID==info.bossID then
  WorldbossPworldInfoUI:startFight()
 end
end
function C.resume(id,cost)
 C.continueType=cost
 WorldbossMainUI.hideUI();FightArrayLayer:ShowFightArrayLayer(WorldbossLogic:getTeamArrayType())
end
function C.openFromInfo()
 local info=WorldbossLogic.CSBossInfo
 if not info or info.remainTimes==0 then messagebox:create1('提示','当前世界领主挑战已结束');return true end
 C.continueType=0
 if info.isAtked==1 then
  -- v111: the most recent fight's damage is persisted as v.lastHurt; read it from the
  -- backend record instead of hard-coding 0 (the protocol has no lastHurt field).
  C.resumeInfo={curHurt=require('offline/WorldBoss').lastHurt(Offline.state,info.bossID),totalHurt=info.myHurt,continueTimes=info.continueTimes,continueBy=info.continueBy,continueTb=info.continueTb}
  WorldbossChallengeUI.showUI()
  return true
 end
 return false
end
return C

