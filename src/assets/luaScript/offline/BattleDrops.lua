-- User-confirmed offline rule: one matching card for each defeated enemy.
-- This is not a claim about the unavailable official server's drop rates.
local D = {rule='ten_percent_each_defeated_enemy', cardLevel=1}

function D.cardID(monsterID,missionID)
  local m=assert(card_monster_desc[monsterID], '缺少怪物配置')
  local id=m.HeroResID4MonsterImage
  local h=card_hero_desc[id]
  -- Type 2/3 (including normal fodder) are intentionally included.
  assert(h and h.MaxLevel>0 and h.AvatarID~=0, '敌人缺少可持有的对应卡牌')
  local ty=missionID and math.floor(missionID/100000)%10
  local tower=missionID and require('offline/TowerMaterials').isTower(missionID)
  if not missionID or ty==1 or ty==2 or tower then return require('offline/GoldenDrops').card(id)end
  return require('offline/PurpleDrops').card(id)
end

function D.beginVisit(O)
  O.init()
  local previous=O.state.fight
  O.state.fight=nil
  local ok,err=pcall(O.save)
  if not ok then O.state.fight=previous;error(err) end
end

function D.prepare(O,req,mission,challenge)
  if require('offline/DreamTrial').isMission(req.missionID)then return require('offline/DreamTrial').prepare(O,req,challenge)end
  if require('offline/GuildNine').isMission(req.missionID)then return require('offline/GuildNine').prepare(O,req,challenge)end
  if require('offline/LocalGuild').isMission(req.missionID)then return require('offline/LocalGuild').prepare(O,req,challenge)end
  if require('offline/WorldBoss').isBoss(req.missionID)then return require('offline/WorldBoss').prepare(O,req,challenge)end
  if require("offline/EliteTower").isElite(req.missionID)then return require("offline/EliteTower").prepare(O,req,challenge)end
  local stage=math.max(1,req.fightCount)
  local first=require('offline/Fairyland').first(req.missionID)
  local run=O.state.fight
  local fresh=false
  if challenge then
    local highest=math.max(O.state.fightSerial or 0,run and run.serial or 0)
    if challenge.serial>highest then
      assert(stage==first,'新挑战必须从原配置的起始波次开始')
      fresh=true
    else
      assert(run and run.serial==challenge.serial and run.id==req.missionID,'挑战编号已过期，请重新出战')
      local previous=run.requests and run.requests[tostring(stage)]
      if previous then assert(previous==challenge.fingerprint,'重复挑战编号内容不一致')end
    end
  end
  if not fresh and run and run.dropVersion==1 and run.id==req.missionID then
    local cached=run.results[tostring(stage)]
    if cached then return run,cached end
  end
  if stage==first then
    assert(fresh or not run or run.dropVersion~=1 or run.id~=req.missionID,
      '本次副本仍在进行，请退出后重新挑战')
    O.state.fightSerial=challenge and challenge.serial or math.max(O.state.fightSerial or 0,run and run.serial or 0)+1
    run={dropVersion=1,serial=O.state.fightSerial,id=req.missionID,stage=0,freshFormation=true,
      hp={},kills={},cards={},results={},by=0,exp=0,tb=0,
      startLevel=O.state.role.level,startXp=O.state.role.xp}
  else
    assert(run and run.dropVersion==1 and run.id==req.missionID,
      '没有可继续的副本，请返回重新挑战')
    assert(not run.finished and stage==run.stage+1, '副本波次不连续，请返回重新挑战')
  end
  if challenge then
    run.requests=run.requests or {};run.requests[tostring(stage)]=challenge.fingerprint
  end
  -- Validate every remaining enemy's guaranteed drop before simulating; capacity
  -- is unlimited and therefore requires neither slot reservation nor rejection.
  for i=stage,#mission.Rounds do
    for _,id in ipairs(mission.Rounds[i].Monsters) do
      if id~=0 then D.cardID(id,run.id) end
    end
  end
  O.state.fight=run
  return run
end

function D.onKill(O,run,stage,target,targetEffect)
  if target.camp~=1 or target.hp>0 then return end
  local key=stage..':'..target.pos
  if run.kills[key] then return end
  local id=D.cardID(target.resid,run.id)
  run.kills[key]=true
  if O.rand(100)>10 then return end
  local drop={key=key,stage=stage,pos=target.pos,monsterID=target.resid,resID=id}
  run.kills[key]=drop
  run.cards[#run.cards+1]=drop
  targetEffect.effects[#targetEffect.effects+1]={type=card_cs_pb.GET_CARD,val=id,valEx=1}
end

function D.settle(O,run,stage,result,last,hp)
  if last and result.winnerCamp==0 then
    local forced=require('offline/HardPurple').finish(O,run.id,run.cards)
    if forced then run.cards[#run.cards+1]={key='purple-pity',stage=stage,pos=0,monsterID=0,resID=forced}end
  end
  local added={}
  for _,drop in ipairs(run.cards) do
    if not drop.instID then
      local c=require('offline/CompletionRewards').card(O,drop.resID)
      local id=c.instID
      drop.instID=id;added[#added+1]=c
      O.log('drop run='..run.serial..' wave='..stage..' pos='..drop.pos..
        ' monster='..drop.monsterID..' card='..drop.resID..' inst='..id)
    end
  end
  local ids={};for _,drop in ipairs(run.cards) do ids[#ids+1]=drop.resID end
  result.awards.cards={list=ids}
  local scoreChange
  if last and result.winnerCamp==0 then
    -- The stage-list scroll icon is exactly this original LootScore field.
    -- User requested a grant on every clear; one item per clear is explicit here.
    local materials,changes=require('offline/CompletionRewards').materials(O,run.id)
    if #materials>0 then result.awards.jifen={jifenIDs=materials};scoreChange=#changes==1 and changes[1]or changes end
  end
  -- The original settlement screen consumes the last response, not a wave sum.
  run.by=run.by+result.awards.by;run.exp=run.exp+result.awards.exp;run.tb=run.tb+result.awards.tb
  result.awards.by=run.by;result.awards.exp=run.exp;result.awards.tb=run.tb
  result.levelupDiff.xp.before=run.startXp
  result.levelupDiff.level.before=run.startLevel
  run.stage=stage;run.hp=hp;run.finished=last or result.winnerCamp~=0
  run.results[tostring(stage)]=result
  return added,scoreChange
end

return D
