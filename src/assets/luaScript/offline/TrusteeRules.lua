-- Progression uses the already validated, bounded original mission index.
local R={version=1}
local envelopes=setmetatable({},{__mode='k'})
local C=require('offline/MissionCatalog')
function R.next(id)
 local ty=C.parts(id)
 if ty==1 or ty==2 then
  local rank=C.rank(id);return rank and C.get().ordered[ty][rank+1]
 end
 if ty==5 then
  for nextId,d in pairs(card_pworld_desc)do
   if C.parts(nextId)==5 and d.PrevMissionID==id then return nextId end
  end
 end
 if ty==6 then
  local _,ids=require('offline/EliteTower').catalog()
  for i,nextId in ipairs(ids)do if nextId==id then return ids[i+1]end end
 end
end
function R.choose(O,shown)
 local run=O.state and O.state.fight
 if not run or not run.finished or not shown or run.id~=shown.missionID
  or run.stage~=shown.fightCount or run.serial~=O.state.fightSerial then return nil,'当前战斗尚未完成' end
 local result=run.results and run.results[tostring(run.stage)]
 if not result or result.winnerCamp~=result.selfCamp then return nil,'本次战败，托管已停止' end
 local ty=C.parts(run.id)
 if ty~=1 and ty~=2 then return nil,'此副本不支持连续托管' end
 if (ty==1 or ty==2) and result.starNum~=3 then return nil,'本次未达到三星，托管已停止' end
 if ty==6 then
  local elite=require('offline/EliteTower');local v=elite.record(O.state,run.id)
  if v.Finished==0 then
   local d=elite.catalog()[run.id]
   if v.DefendIdx<d.waves then
    if v.FightNum>=d.limit then return nil,'免费挑战次数已用完，托管已停止' end
    if O.state.role.ap<d.ap then return nil,'体力不足，托管已停止' end
    return run.id,nil,run.serial,v.DefendIdx+1
   end
   return nil,'当前精英塔进度未解锁，托管已停止'
  end
 end
 local id=R.next(run.id);if not id then return nil,'已到达当前模式终点' end
 local d=assert(card_pworld_desc[id]);local r=O.state.role
 if r.level<(d.OpenLevel or 0)then return nil,'下一关尚未开放，托管已停止' end
 if ty==1 or ty==2 then
  if d.FeatureID~=0 then return nil,'下一关尚未开放，托管已停止' end
  if d.PrevMissionID~=run.id or C.stars(O.state,run.id)<1 then return nil,'下一关前置条件未满足' end
 elseif ty==5 then
  local tower=require('offline/TowerMaterials')
  if not tower.isNormal(id) or tower.record(O.state,run.id).star<1 then return nil,'下一层尚未开放' end
  if tower.record(O.state,id).FightNum>=d.PlayLimit then return nil,'免费挑战次数已用完，托管已停止' end
 elseif ty==6 then
  local elite=require('offline/EliteTower');local v=elite.record(O.state,id)
  if v.Finished~=0 or v.FightNum>=elite.catalog()[id].limit then return nil,'下一层无法免费挑战，托管已停止' end
  if require('offline/TowerMaterials').record(O.state,elite.catalog()[id].previous).star<1 then return nil,'下一层尚未开放' end
 end
 if r.ap<require('offline/Stamina').cost(id)then return nil,'体力不足，托管已停止' end
 -- Normal missions are unlimited today; do not interpret the -1 sentinel as zero.
 local limit=(ty==1 or ty==2)and require('offline/UnlimitedRules').missionLimit(id)or nil
 if limit==nil then limit=d.PlayLimit end
 if (ty==1 or ty==2)and limit>=0 then
  local daily=O.state.sweeps and O.state.sweeps.daily
  local nowDay=require('offline/Tasks').day(require('offline/Tasks').now(O))
  local used=daily and daily.day>=nowDay and daily.missions[tostring(id)]or 0
  if used>=limit then return nil,'下一关挑战次数不足，托管已停止' end
 end
 local stage=ty==5 and require('offline/TowerMaterials').first(id)or 1
 return id,nil,run.serial,stage
end
function R.bind(req,source)envelopes[req]=source end
function R.validate(O,req,challenge)
 local from=envelopes[req];if not from then return end
 local q=req.msg2s.enterFight;local run=O.state.fight
 -- A committed replay is still checked by the original Challenges/BattleDrops.
 if run and challenge and run.serial==challenge.serial and run.id==q.missionID then return end
 assert(run and run.serial==from,'托管来源挑战已过期')
 local result=run.results and run.results[tostring(run.stage)]
 local id,why,_,stage=R.choose(O,result);assert(id==q.missionID,why or'托管下一关身份不一致')
 assert(q.fightCount==stage,'托管新关卡必须从正确波次开始')
end
return R
