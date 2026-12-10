-- Normal tower: original enemies, gates, costs and explicit award table.
-- Server-only elite loot / random Trump stock are never fabricated.
local M={version=1,rules={firstStage=3,freeAttempts=3,reset='none_without_evidence',
  stars='existing_offline_survivors',starBonus='base_times_Star3Rate_percent'}}
local E=require('offline/FeatureEconomy');local T=require('offline/Tasks')
require('restable/tower_award_desc')
function M.isNormal(id)return type(id)=='number'and math.floor(id/100000)==415 and tower_award_desc[id]~=nil end
function M.isTower(id)return type(id)=='number'and (math.floor(id/100000)==415 or math.floor(id/100000)==416)end
-- v93: 非千层塔关的进入波次由数据决定（活动关第 1 波可能是空的）。
--      普通/精英关第一个有敌人的波次就是 1，返回值与改动前完全一致。
function M.first(id)return M.isNormal(id)and M.rules.firstStage
  or(require('offline/ActivityMissions').entryWave(id)or 1)end
local function empty(id)return {MissionID=id,star=0,FightNum=0,Award=0,DefendIdx=2,Finished=0}end
function M.records(s)
  if s.towerOffline then
    assert(s.towerOffline.version==M.version and type(s.towerOffline.normal)=='table','千层塔存档无法确认')
    return s.towerOffline.normal
  end
  -- Preserve original reliable progress without inferring claims from bag items
  -- or a generic old cleared[] flag. Login is read-only and grants nothing.
  local out={};local old=s.tower or(s.cardPworldProgress and s.cardPworldProgress.tower)
  if old then
    assert(type(old)=='table'and type(old.normalList)=='table','旧千层塔记录格式无法确认')
    for _,v in ipairs(old.normalList)do assert(not out[tostring(v.MissionID)],'旧千层塔记录重复');out[tostring(v.MissionID)]=T.clone(v)end
  end
  return out
end
function M.record(s,id)
  assert(M.isNormal(id),'普通千层塔配置不存在')
  local v=M.records(s)[tostring(id)]or empty(id)
  assert(v.MissionID==id and E.uint(v.star)and v.star<=3 and E.uint(v.FightNum)
    and E.uint(v.Award)and v.Award<=3 and v.Award<=v.star,'千层塔星数或领奖记录无效')
  return require('offline/TowerWeekly').project(s,'normal',v,T.now(Offline or{}))
end
local function mutable(s,id)
  if not s.towerOffline then s.towerOffline={version=M.version,normal=T.clone(M.records(s))}end
  local v=T.clone(M.record(s,id));s.towerOffline.normal[tostring(id)]=v;return v
end
function M.progress(s)
  local p={normalList={},eliteList={}}
  for id in pairs(tower_award_desc)do p.normalList[#p.normalList+1]=T.clone(M.record(s,id))end
  table.sort(p.normalList,function(a,b)return a.MissionID<b.MissionID end)
  local old=s.tower or(s.cardPworldProgress and s.cardPworldProgress.tower)
  p.eliteList=require('offline/EliteTower').progress(s)
  return p
end
function M.gate(O,id)
  if require('offline/EliteTower').isElite(id)then return require('offline/EliteTower').gate(O,id)end
  assert(M.isNormal(id),'精英千层塔随机掉落数量与完整规则缺失，本版不伪造战斗领奖')
  local d=assert(card_pworld_desc[id]);assert(O.state.role.level>=d.OpenLevel,'千层塔在玩家70级开放')
  if d.PrevMissionID~=0 and not require('offline/BeginnerAccess').enabled(O.state)then assert(M.record(O.state,d.PrevMissionID).star>0,'请先通关上一层')end
  return d
end
function M.begin(O,run,req)
  if require('offline/EliteTower').isElite(run.id)then return require('offline/EliteTower').begin(O,run,req)end
  local d=M.gate(O,run.id);assert(req.fightCount==M.rules.firstStage,'普通塔原请求须从配置第3波开始')
  assert(not run.tower,'本次千层塔挑战已扣费')
  local v=mutable(O.state,run.id);local cost=req.towerMission.continueType
  assert(cost==0 or cost==card_cs_pb.BOSS_C_BY or cost==card_cs_pb.BOSS_C_TB,'千层塔续战费用类型无效')
  if v.FightNum>=d.PlayLimit then
    if cost==card_cs_pb.BOSS_C_BY then E.money(O.state,'by',-card_cs_pb.TOWER_CONTINUE_COSTBY)
    elseif cost==card_cs_pb.BOSS_C_TB then E.money(O.state,'tb',-card_cs_pb.TOWER_CONTINUE_COSTTB)
    else error('免费挑战次数已用完，请从原界面选择金币或钻石继续')end
  else assert(cost==0,'尚有免费次数，请重新确认挑战')end
  require('offline/Stamina').consume(O,d.ApCost)
  run.apDebit={version=1,amount=d.ApCost,at=T.now(O)}
  v.FightNum=v.FightNum+1;assert(E.uint(v.FightNum),'千层塔挑战计数超限')
  run.tower={version=1,previousStar=v.star};return v
end
function M.finish(O,run,result)
  if run.tower and run.tower.elite then return require('offline/EliteTower').finish(O,run,result)end
  assert(run.tower and run.tower.version==1,'旧千层塔挑战缺少扣费证据，请重新挑战')
  local v=mutable(O.state,run.id)
  if result.winnerCamp==0 then v.star=math.max(v.star,result.starNum);v.Finished=1 end
  return O.response(card_cs_pb.TOWER,'tower',{cmd=card_cs_pb.TOWER_NORMAL_UPDATE,towerMission=v})
end
function M.reward(id,base,extra)
  local d=assert(tower_award_desc[id]);local r={by=0,exp=0,tb=0,cards={list={}},jifen={jifenIDs={}},points={points={}}}
  local function amount(n)
    assert(E.uint(n),'千层塔奖励数值无效')
    return (base and n or 0)+(extra and math.floor(n*d.Star3Rate/100)or 0)
  end
  r.by=amount(d.By);r.exp=amount(d.Xp)
  if amount(d.Point)>0 then r.points.points[#r.points.points+1]={type=card_cs_pb.POINTS_GUILDFIGHT,value=amount(d.Point)}end
  if amount(d.Score)>0 then r.jifen.jifenIDs[#r.jifen.jifenIDs+1]={scoreID=card_cs_pb.FRACTION_FLYING_ID,value=amount(d.Score)}end
  if extra then for _,v in ipairs(d.Star3Items)do if v.ID~=0 then
    assert(card_scoredesc[v.ID]and E.uint(v.Num)and v.Num>0,'三星额外材料配置无法确认')
    r.jifen.jifenIDs[#r.jifen.jifenIDs+1]={scoreID=v.ID,value=v.Num}
  end end end
  return r
end
function M.execute(O,req)
  local p=card_cs_pb;local q=req.msg2s.tower
  if q.cmd==p.TOWER_ELITE_AWARD or(q.cmd==p.TOWER_INFO and require('offline/EliteTower').isElite(q.missionID))then return require('offline/EliteTower').execute(O,req)end
  if q.cmd==p.TOWER_INFO then
    M.gate(O,q.missionID)
    O.emit(O.response(p.TOWER,'tower',{cmd=p.TOWER_INFO,towerMission=M.record(O.state,q.missionID)}))
    O.emit(O.response(p.TOWER,'tower',{cmd=p.TOWER_NORMAL_UPDATE,towerMission=M.record(O.state,q.missionID)}));return
  end
  assert(q.cmd==p.TOWER_AWARD,'此千层塔入口缺少可靠的服务器奖励或录像，本版尚未恢复')
  E.run(O,req,function()
    local awards={};local ids={};for id in pairs(tower_award_desc)do ids[#ids+1]=id end;table.sort(ids)
    for _,id in ipairs(ids)do
      local old=M.record(O.state,id);local base=old.star>0 and old.Award==0
      local extra=old.star==3 and old.Award<3
      if base or extra then
        M.gate(O,id);local r=M.reward(id,base,extra)
        E.money(O.state,'by',r.by);require('offline/RoleProgression').add(O.state.role,r.exp,O.state)
        for _,v in ipairs(r.points.points)do E.point(O.state,v.type,v.value)end
        for _,v in ipairs(r.jifen.jifenIDs)do E.score(O.state,v.scoreID,v.value)end
        local v=mutable(O.state,id);v.Award=v.star==3 and 3 or 1
        require('offline/TowerWeekly').claim(O,'normal',id)
        awards[#awards+1]={towerMission=T.clone(v),awards=r}
      end
    end
    assert(#awards>0,'暂无可领取的普通千层塔奖励')
    return {type=p.TOWER,field='tower',payload={cmd=q.cmd,awards=awards}}
  end)
end
function M.accept(msg)
  if not E.accept(msg,'TowerLogic.OnSrvMsg')then return false end
  if msg.eno~=0 then return true end
  local q=msg.msg2c.tower
  if not require('offline/EliteTower').accept(msg)then return false end
  if q.cmd==card_cs_pb.TOWER_NORMAL_UPDATE then
    local v=M.record(Offline.state,q.towerMission.MissionID)
    for _,k in ipairs({'star','FightNum','Award','DefendIdx'})do if q.towerMission[k]~=(v[k]or 0)then return false end end
  end
  return true
end
return M
