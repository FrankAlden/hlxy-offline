-- Elite tower encounters end at the original tower result screen. Each explicit
-- next encounter/retry is a new challenge; ordinary PVE cross-wave HP is untouched.
local X={version=1}
local catalog,ids
local function uint(n)return type(n)=='number'and n>=0 and n%1==0 and n<=4294967295 end
local function clone(v)return require('offline/Tasks').clone(v)end
function X.catalog()
 if catalog then return catalog,ids end
 require('restable/card_pworld_desc');require('restable/card_monster_desc');require('restable/tower_award_desc')
 local out,list={},{}
 -- Elite identity is established by the original normal-award link, not a name.
 for normal,a in pairs(tower_award_desc)do
  local id=a.OpenEliteMissionID or 0
  if id~=0 then
   local d=assert(card_pworld_desc[id],'精英塔关联关卡缺失')
   assert(d.PrevMissionID==normal and not out[id],'精英塔前置关联冲突')
   local waves={}
   for i,w in ipairs(d.Rounds)do
    local alive=false;for _,m in ipairs(w.Monsters)do if m~=0 then assert(card_monster_desc[m],'精英塔怪物配置缺失');alive=true end end
    if alive then waves[#waves+1]=i;assert(i==#waves,'精英塔敌阵配置不连续')end
   end
   assert(#waves>0 and uint(d.PlayLimit)and uint(d.OpenLevel)and uint(d.ApCost),'精英塔资格配置无效')
   out[id]={id=id,previous=normal,level=d.OpenLevel,limit=d.PlayLimit,ap=d.ApCost,waves=#waves,gold=a.By};list[#list+1]=id
  end
 end
 table.sort(list);catalog,ids=out,list;return catalog,ids
end
function X.isElite(id)
 return type(id)=='number'and math.floor(id/100000)==416 and X.catalog()[id]~=nil
end
local function empty(id)return {MissionID=id,star=0,FightNum=0,Award=0,DefendIdx=0,Finished=0}end
local function valid(v,id)
 local d=assert(X.catalog()[id],'精英塔进度对应配置缺失')
 assert(type(v)=='table'and v.MissionID==id and uint(v.star)and v.star<=3 and uint(v.FightNum)
  and uint(v.Award)and v.Award<=1 and uint(v.Finished)and v.Finished<=1
  and uint(v.DefendIdx)and v.DefendIdx<=d.waves,'精英塔进度字段无效')
 assert((v.Finished==1)==(v.DefendIdx==d.waves)and v.Award<=v.Finished,'精英塔通关与领取记录冲突')
 return v
end
function X.validate(s)
 local a=s.eliteTower;if not a then return end
 assert(a.version==X.version and type(a.missions)=='table','精英塔存档版本无效')
 for k,v in pairs(a.missions)do local id=tonumber(k);assert(id and tostring(id)==k,'精英塔关卡键无效');valid(v,id)end
 if a.random then assert(uint(a.random.state)and a.random.state>0 and a.random.state<2147483647 and uint(a.random.draws),'精英塔随机状态无效')end
end
function X.migrate(s)
 if s.eliteTower then X.validate(s);return false end
 local old=s.tower or(s.cardPworldProgress and s.cardPworldProgress.tower)
 if not old or not old.eliteList or #old.eliteList==0 then return false end
 local a={version=X.version,missions={}}
 for _,v in ipairs(old.eliteList)do
  local id=v.MissionID;valid(v,id);local k=tostring(id);assert(not a.missions[k],'旧精英塔进度重复');a.missions[k]=clone(v)
 end
 s.eliteTower=a;return true -- No reward, fee, current battle or legacy field is changed.
end
function X.record(s,id)
 assert(X.catalog()[id],'精英塔配置不存在')
 local a=s.eliteTower
 if a then assert(a.version==X.version and type(a.missions)=='table','精英塔存档版本无效')end
 local value=valid(a and a.missions[tostring(id)]or empty(id),id)
 return require('offline/TowerWeekly').project(s,'elite',value,require('offline/Tasks').now(Offline or{}))
end
local function mutable(s,id)
 X.migrate(s)
 local v=clone(X.record(s,id));s.eliteTower=s.eliteTower or {version=X.version,missions={}}
 s.eliteTower.missions[tostring(id)]=v;return v
end
function X.progress(s)
 local _,list=X.catalog();local out={}
 for _,id in ipairs(list)do out[#out+1]=clone(X.record(s,id))end;return out
end
function X.gate(O,id)
 local d=assert(X.catalog()[id],'精英塔配置不存在')
 assert(O.state.role.level>=d.level,'精英千层塔在玩家70级开放')
 if not require('offline/BeginnerAccess').enabled(O.state)then assert(require('offline/TowerMaterials').record(O.state,d.previous).star>0,'请先通关对应普通千层塔')end
 return d
end
function X.prepare(O,req,binding)
 X.gate(O,req.missionID)
 local old=O.state.fight;local highest=math.max(O.state.fightSerial or 0,old and old.serial or 0)
 if binding and binding.serial<=highest then
  assert(old and old.eliteVersion==X.version and old.serial==binding.serial and old.id==req.missionID,'精英塔挑战已过期，请重新出战')
  assert(old.requests[tostring(req.fightCount)]==binding.fingerprint,'精英塔重复请求内容不一致')
  local result=assert(old.results[tostring(req.fightCount)],'精英塔挑战尚未完成');return old,result
 end
 local v=X.record(O.state,req.missionID)
 assert(v.Finished==0,'该层精英塔已通关')
 assert(req.fightCount==v.DefendIdx+1,'精英塔敌阵进度已变化，请重新进入')
 assert(binding and binding.serial>highest,'精英塔出战缺少新的操作编号')
 local stage=req.fightCount;local mission=card_pworld_desc[req.missionID]
 for _,id in ipairs(mission.Rounds[stage].Monsters)do if id~=0 then require('offline/BattleDrops').cardID(id)end end
 local run={dropVersion=1,eliteVersion=X.version,eliteStage=stage,serial=binding.serial,id=req.missionID,stage=0,
  hp={},kills={},cards={},results={},requests={[tostring(stage)]=binding.fingerprint},by=0,exp=0,tb=0,
  startLevel=O.state.role.level,startXp=O.state.role.xp}
 O.state.fightSerial=run.serial;O.state.fight=run;return run
end
function X.begin(O,run,req)
 local d=X.gate(O,run.id);local v=mutable(O.state,run.id)
 assert(not run.tower and run.eliteVersion==X.version and req.fightCount==v.DefendIdx+1 and v.Finished==0,'精英塔挑战资格已变化')
 local p=card_cs_pb;local cost=req.towerMission.continueType;local E=require('offline/FeatureEconomy')
 assert(cost==0 or cost==p.BOSS_C_BY or cost==p.BOSS_C_TB,'精英塔续战费用类型无效')
 if v.FightNum>=d.limit then
  if cost==p.BOSS_C_BY then E.money(O.state,'by',-p.TOWER_CONTINUE_COSTBY)
  elseif cost==p.BOSS_C_TB then E.money(O.state,'tb',-p.TOWER_CONTINUE_COSTTB)
  else error('免费挑战次数已用完，请选择金币或钻石继续')end
 else assert(cost==0,'尚有免费次数，请重新确认挑战')end
 require('offline/Stamina').consume(O,d.ap)
 v.FightNum=v.FightNum+1;assert(uint(v.FightNum),'精英塔挑战计数超限')
 run.tower={version=1,elite=true,previousStage=v.DefendIdx};run.apDebit={version=1,amount=d.ap,at=require('offline/Tasks').now(O)}
end
function X.finish(O,run,result)
 assert(run.eliteVersion==X.version and run.tower and run.tower.elite,'精英塔挑战扣费证据缺失')
 local v=mutable(O.state,run.id);local d=X.catalog()[run.id]
 assert(v.DefendIdx==run.tower.previousStage and result.fightCount==v.DefendIdx+1,'精英塔结算进度不一致')
 if result.winnerCamp==result.selfCamp then v.DefendIdx=result.fightCount;v.Finished=v.DefendIdx==d.waves and 1 or 0;v.star=math.max(v.star,result.starNum) end
 run.finished=true
 return O.response(card_cs_pb.TOWER,'tower',{cmd=card_cs_pb.TOWER_ELITE_UPDATE,towerMission=v})
end
local rewardIndex
function X.rewardRules()
 if rewardIndex then return rewardIndex end
 local r=require('offline/EliteTowerRules');assert(r.version==1 and r.approved,'精英塔奖励方案尚待确认，未消耗资源')
 require('restable/card_trump_desc');require('restable/card_scoredesc')
 assert(card_hero_desc[r.peach]and uint(r.peachCount)and r.peachCount>0 and r.peachCount<=10 and uint(r.scoreCount)and r.scoreCount>0,'精英塔奖励数量无效')
 local validIDs={};for _,v in pairs(card_trump_desc)do validIDs[v.ScoreID]=true end
 local seen={};for _,id in ipairs(r.scoreIDs)do assert(validIDs[id]and card_scoredesc[id]and not seen[id],'精英塔随机法宝候选无效或重复');seen[id]=true end
 assert(#r.scoreIDs>0,'精英塔奖励候选为空');rewardIndex=r;return r
end
local function random(s,n)
 local a=s.eliteTower;a.random=a.random or {state=((s.seed or 1)*97+104729)%2147483646+1,draws=0}
 local r=a.random;local limit=2147483646-2147483646%n;local value
 repeat r.state=r.state*48271%2147483647;value=r.state-1;r.draws=r.draws+1;assert(uint(r.draws),'精英塔随机次数超限')until value<limit
 return value%n+1
end
function X.execute(O,req)
 local p=card_cs_pb;local q=req.msg2s.tower
 if q.cmd==p.TOWER_INFO then
  X.gate(O,q.missionID);local v=X.record(O.state,q.missionID)
  O.emit(O.response(p.TOWER,'tower',{cmd=p.TOWER_INFO,towerMission=v}))
  O.emit(O.response(p.TOWER,'tower',{cmd=p.TOWER_ELITE_UPDATE,towerMission=v}));return
 end
 assert(q.cmd==p.TOWER_ELITE_AWARD,'精英塔操作不支持')
 local r=X.rewardRules();local scope={scoreIDs=r.scoreIDs,pointIDs={},newCards={}}
 require('offline/FeatureEconomy').run(O,req,function()
  local _,list=X.catalog();local eligible={}
  for _,id in ipairs(list)do local v=X.record(O.state,id);if v.Finished==1 and v.Award==0 then X.gate(O,id);eligible[#eligible+1]=id end end
  assert(#eligible>0,'暂无可领取的精英千层塔奖励')
  local first=require('offline/CardInstances').reserve(O.state,#eligible*r.peachCount);local offset=0;local awards={}
  for _,id in ipairs(eligible)do
   local d=X.catalog()[id];local v=mutable(O.state,id);local E=require('offline/FeatureEconomy')
   E.money(O.state,'by',d.gold);local score=r.scoreIDs[random(O.state,#r.scoreIDs)];E.score(O.state,score,r.scoreCount)
   local cards={};for i=1,r.peachCount do
    local c=require('offline/CompletionRewards').card(O,r.peach,first+offset);offset=offset+1
    cards[#cards+1]=c;scope.newCards[#scope.newCards+1]=c
   end
   v.Award=1;require('offline/TowerWeekly').claim(O,'elite',id);awards[#awards+1]={towerMission=clone(v),awards={by=d.gold,exp=0,tb=0,cards={list=cards},
    jifen={jifenIDs={{scoreID=score,value=r.scoreCount}}},points={points={}}}}
  end
  return {type=p.TOWER,field='tower',payload={cmd=p.TOWER_ELITE_AWARD,awards=awards},
   event={kind='eliteTowerAward',collectionDelta=true,cards=scope.newCards}}
 end,scope)
end
function X.accept(msg)
 if msg.eno~=0 then return true end
 local q=msg.msg2c.tower
 if q.cmd==card_cs_pb.TOWER_ELITE_UPDATE then
  local v=X.record(Offline.state,q.towerMission.MissionID)
  for _,k in ipairs({'star','FightNum','Award','DefendIdx','Finished'})do if q.towerMission[k]~=v[k]then return false end end
 end;return true
end
return X
