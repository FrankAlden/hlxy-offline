local TrustWork=require('offline/TrustWork')
require('offline/MaxEvolutionForms')
require('offline/Shop152')
require('offline/Jinbao')
require('offline/DeploymentUnique')
-- Experimental in-process backend for this APK. Original screens and assets remain.
-- Server-only formulas are approximated; unsupported online features fail explicitly.
Offline = Offline or { version = 1, pending = {}, scheduled = false }
local O = Offline
local LoginRewards = require('offline/LoginRewards')
local BattleDrops = require('offline/BattleDrops')
local RoleProgression = require('offline/RoleProgression')
local BattleSkills = require('offline/BattleSkills')
local BattleFormation = require('offline/BattleFormation')
local CardEvolution = require('offline/CardEvolution')
local Purchases = require('offline/Purchases')
local Tasks = require('offline/Tasks')
local Assemble = require('offline/Assemble')
local CardInstances = require('offline/CardInstances')
local Inventory = require('offline/Inventory')
local SaveStore = require('offline/SaveStore')
local CompletionRewards = require('offline/CompletionRewards')
local Stamina = require('offline/Stamina')
local MissionAwards = require('offline/MissionAwards')
local Sweeps = require('offline/Sweeps')
local CardDecompose = require('offline/CardDecompose')
local GoldExchange = require('offline/GoldExchange')
local Challenges = require('offline/Challenges')
local Recruitment = require('offline/Recruitment')
local CardActions = require('offline/CardActions')
local UpgradeMaterials = require('offline/UpgradeMaterials')
local FeatureEconomy = require('offline/FeatureEconomy')
require('offline/CardVoucher').install()
local TowerMaterials = require('offline/TowerMaterials')
local Fairyland = require('offline/Fairyland')
require('offline/ActivityRewards').install()
local Fofa = require('offline/Fofa')
local ExchangeShops = require('offline/ExchangeShops')
local FragmentCompose = require('offline/FragmentCompose')
local TrumpTraining = require('offline/TrumpTraining')

function O.log(s)
  if CCLuaLog then CCLuaLog('[OFFLINE] ' .. tostring(s)) end
end

  local function copy(t,shareRune)
   if type(t) ~= 'table' then return t end
   local r = {}; for k,v in pairs(t) do TrustWork.check('copy')
    if shareRune and k=='rune'then r[k]=v elseif type(v)=='table'then r[k]=copy(v)else r[k]=v end
   end; return r
end

  local function literal(t)
   -- v84: 幂等注册符文容器的文本记忆化（缓存命中时跳过整包序列化）
   require('offline/RuneEquipment').memoize(t)
   require('offline/WarReplayMemo').prepare(t)
   return require('offline/SaveCodec').literal(t)
end

function O.path()
  return O.testPath or CCFileUtils:sharedFileUtils():getWritablePath() .. 'offline-beginner-save-v1.lua'
end

function O.encodeSave(state)
  require('offline/DiamondBalance').check(state.role.tb)
  require('offline/DiamondBalance').check(state.role.accuTb or 0)
  return 'return '..literal(state)
end

function O.save(encoded)
  assert(not TrustWork.busy()or TrustWork.running(),'托管结算中不能另行保存')
  SaveStore.commit(O,encoded or O.encodeSave(O.state));O.log('saved')
end

function O.card(resID, level, id)
  resID=require('offline/GuanyinForms').card(resID)
  local h = assert(card_hero_desc[resID], '缺少卡牌配置 ' .. tostring(resID))
  level = math.min(level or 1, h.MaxLevel)
  local card={instID=id, resID=resID, level=level, xp=0, ultiSkillLv=1,
    hp=math.floor(h.InitHP+(level-1)*h.HPGrow/10000),
    atk=math.floor(h.InitAtk+(level-1)*h.AtkGrow/10000),
    leaderSkillID=h.LeaderSkillID or 0, skillList={}, activeSkillPos=0}
  return card
end

function O.init()
  if TrustWork.busy()and not TrustWork.running()then return end
  if O.state then return end
  require('restable/card_hero_desc'); require('restable/card_monster_desc')
  require('restable/card_pworld_desc'); require('restable/card_active_skill_desc')
  require('restable/card_level_desc')
  local source=O.path();local errors={};local changed=false
  for index,path in ipairs({source,source..'.bak'})do
    local state,status=SaveStore.read(path)
    if state then
      O.state=state
      local ok,err=pcall(function()
        local beginnerAccess=false
        local a=RoleProgression.migrate(state)
        local b=LoginRewards.refresh(O)
        local c=Purchases.migrate(state)
        local d=Inventory.migrate(state)
        local e=CardInstances.migrate(state)
        local starterSupplies=require('offline/StarterSupplies').apply(O,state)
        local guanyinForms=require('offline/GuanyinForms').migrate(state)
        local dizangEvolution=require('offline/DizangEvolution').migrate(state)
        local repairedDrops=require('offline/GoldenDrops').repair(state)
        local f=Tasks.refresh(state,Tasks.now(O))
        local g=Assemble.refresh(state)
        local h=Sweeps.refresh(O)
        local i=CardDecompose.refresh(O)
        local j=GoldExchange.refresh(O)
        local k=Stamina.refresh(O)
        local l=MissionAwards.refresh(O)
        local fairy=state.fairyland and Fairyland.refresh(O)
        local eliteTower=require('offline/EliteTower').migrate(state)
        local weeklyTower=require('offline/TowerWeekly').init(state,Tasks.now(O))
        require('offline/Jinshen').migrate(state)
        local maxPresetUpgrade=false
        local runePreset=false
        local cardProtection=require('offline/MainCardProtection').migrate(state)
        local requestedPlayerSetup=false
        local fiveHeroCopies=false
        Fofa.validate(state)
        require('offline/Practice').validate(state)
        require('offline/WorldBoss').validate(state)
        require('offline/RuneRecruit').validate(state)
        local havocHistory=require('offline/HavocHistory')
        local hp=havocHistory.migrate(state)
        local hh=havocHistory.onLogin(state)   -- idempotent login-time sweep
        -- v73: 主动刷新周期功能已不可达（ActiveChallenge/Period 全树无调用点），旧档若残留
        -- 其死表则一次性清掉。新建档本来就没有该字段，所以这里通常是 no-op。
        local deadPeriod=state.period~=nil
        if deadPeriod then state.period=nil end
        changed=guanyinForms or dizangEvolution or weeklyTower or repairedDrops or starterSupplies or beginnerAccess or a or b or c or d or e or f or g or h or i or j or k or l or fairy or hp or hh or deadPeriod or eliteTower or maxPresetUpgrade or runePreset or cardProtection or requestedPlayerSetup or fiveHeroCopies
      end)
      if ok then
        source=path;O.recoveredFromBackup=index==2 or nil;break
      end
      status='存档字段无效: '..tostring(err);O.state=nil
    end
    errors[index]=status
  end
  if not O.state and (errors[1]~='missing' or errors[2]~='missing')then
    error('主存档及备份读取失败，已停止初始化以保护原进度。主存档: '
      ..tostring(errors[1])..'；备份: '..tostring(errors[2]))
  end
  local resetOK,reset=pcall(require('offline/NewGame').apply,O,source)
  if not resetOK then O.state=nil;error(reset)end
  if reset then return end
  if O.state then
    local ok,err=pcall(function()if changed or O.recoveredFromBackup then O.save()end end)
    -- A failed migration save must not leave a marked, unsaved state in memory.
    if not ok then O.state=nil;error(err) end
    O.log('loaded save'); return
  end
  -- This is the only ordinary first-install path. Never a reset/migration.
  O.state=require('offline/NewGame').create(O,nil,os.time())
  require('offline/TowerWeekly').init(O.state,Tasks.now(O))
  Sweeps.refresh(O)
  local ok,err=pcall(O.save)
  if not ok then O.state=nil;error(err)end
end

function O.rand(n)
  O.state.seed = (O.state.seed * 48271) % 2147483647
  return 1 + O.state.seed % n
end

function O.find(id)
  return require('offline/CardIndex').find(O.state,id)
end

-- Populate original protobuf message objects, including repeated fields.
function O.fill(dst, src)
  for k,v in pairs(src) do TrustWork.check('protocol')
    -- Older local login producers supplied this field, absent from this APK's
    -- protobuf schema. It is a local guide flag and must never enter protobuf.
    if k ~= 'isSkipGuide' then
    if type(v) ~= 'table' then dst[k]=v
    else
      local target=dst[k]
      assert(target ~= nil, '协议字段不存在: ' .. tostring(k))
      if type(target.add) == 'function' then
        for _,item in ipairs(v) do O.fill(target:add(), item) end
      elseif type(target.append) == 'function' then
        for _,item in ipairs(v) do target:append(item) end
      else O.fill(target,v) end
    end
    end
  end
  return dst
end

function O.response(cmd, field, data)
  local msg = card_cs_pb.SvrPkgBody()
  msg.eno=0; msg.svrtime=os.time(); msg.msg2c.type=cmd
  if field and data then O.fill(msg.msg2c[field],data) end
  return msg
end

function O.emit(msg)
  O.pending[#O.pending+1]=msg
end

function O.flush()
  local runeDisplay=require('offline/RuneClient');runeDisplay.begin()
  local items=O.pending; O.pending={}
  local errors={}
  for _,m in ipairs(items) do
    local ok,err=xpcall(function()
    SetServerTime(m.svrtime)
    if ReconnectMgr then ReconnectMgr:RecvResponseMsg(m.msg2c.type) end
    local key=O.battleMessageKeys and O.battleMessageKeys[m]
    local latest=O.state.fightSerial or 0
    if O.deliverySerial~=latest then O.deliveredBattles={};O.deliverySerial=latest end
    O.deliveredBattles=O.deliveredBattles or {}
    local serial=key and tonumber(key:match('^(%d+):'))
    if key and (O.deliveredBattles[key] or serial and serial<latest) then
      O.log('ignored duplicate battle delivery '..key)
    elseif NetEngine.isCacheBufferState then
      NetEngine.msgCacheBuffer[#NetEngine.msgCacheBuffer+1]=m
      if key then O.deliveredBattles[key]=true end
    else
      -- Mark before playback: a callback may partly run before throwing.
      if key then O.deliveredBattles[key]=true end
      NetEngine:ProcessMsg(m)
    end
    end,debug.traceback)
    if not ok then
      if m.msg2c.type==card_cs_pb.RUNE then require('offline/RuneBuyClient').failedReply(m)end
      if m.msg2c.type==card_cs_pb.FIGHT_RESULT or m.msg2c.type==card_cs_pb.ENTER_FIGHT then Challenges.release()end
      errors[#errors+1]=err
    end
  end
  for _,e in ipairs(runeDisplay.finish())do errors[#errors+1]=e end
  -- Resource notifications following a failed scene callback must still run.
  if #errors>0 then error(table.concat(errors,'\n'))end
end

function O.schedule()
  if TrustWork.running()then return end
  if O.testMode then return end
  if O.scheduled then return end
  O.scheduled=true
  local scheduler=CCDirector:sharedDirector():getScheduler()
  local id
  id=scheduler:scheduleScriptFunc(function()
    scheduler:unscheduleScriptEntry(id) -- keep the guard through delivery; nested replies wait for a later frame
    local ok,err=xpcall(O.flush,debug.traceback)
    if not ok then
      O.log(err)
      local f=io.open(O.path() .. '.error.txt','ab')
      if f then f:write(os.date() .. '\n' .. tostring(err) .. '\n'); f:close() end
      if ReconnectMgr then ReconnectMgr:RemoveReconnectingLayer() end
      if messagebox then messagebox:create1('单机 v217 运行错误',tostring(err):sub(1,700)) end
    end
    O.scheduled=false
    if #O.pending > 0 then O.schedule() end
  end, 0, false) -- Cocos next-frame queue, never inline in a transaction
end

function O.propertyMessages(r)
  r=Inventory.role(r)
  local messages={O.response(card_cs_pb.PROPERTY,'property',
    {tb=r.tb,accTb=r.accuTb,by=r.by,source=0})}
  local attrs={}
  attrs[#attrs+1]={type=card_cs_pb.BOX_NUM,val=r.boxNum or 0}
  for _,pair in ipairs({{'level','LEVEL'},{'ap','AP'},{'xp','XP'},{'bagLimit','BAG_LIMIT'},
    {'leaderShip','LEADERSHIP'},{'frdLimit','FRD_LIMIT'},{'storageLimit','STORAGE_LIMIT'}}) do
    attrs[#attrs+1]={type=card_cs_pb[pair[2]],val=r[pair[1]]}
  end
  if O.state.stamina then attrs[#attrs+1]={type=card_cs_pb.NEXT_AP_TIMER,val=Stamina.timer(O,r)}end
  -- Attribute field names are checked against the APK schema by the host tests.
  messages[#messages+1]=O.response(card_cs_pb.ATTR_UPDATE,'attr',{attrs=attrs})
  return messages
end

function O.property()
  for _,message in ipairs(O.propertyMessages(O.state.role)) do O.emit(message) end
end

function O.progress()
  local result=MissionAwards.progress(O.state);result.tower=TowerMaterials.progress(O.state);return result
end

function O.login()
  if LoginSystem then LoginSystem.IsFirstReg=not O.state.introComplete end
  CardActions.onLogin(O)
  FeatureEconomy.onLogin(O)
  Challenges.onLogin(O)
  if LoginRewards.refresh(O) then O.save() end
  CardDecompose.onLogin(O)
  -- The original buddy screen assumes this session counter always exists.
  -- The online server normally initializes it before the first buddy request.
  g_PubHelp=tonumber(g_PubHelp) or 0
  local r=O.state.role;local role=Inventory.role(copy(r));role.nextApTimer=Stamina.timer(O)
  local counters=GoldExchange.counter(O);counters.item[#counters.item+1]=Stamina.counter(O)
  counters.item[#counters.item+1]=ExchangeShops.counter(O)
  counters.item[#counters.item+1]=require('offline/PowerField').counter(O)
  counters.item[#counters.item+1]=require('offline/Practice').counter(O)
  counters.item[#counters.item+1]=require('offline/RuneRecruit').counter(O)
  local moon=require('offline/MoonBox').login(O,counters)
  local treasurePoints=require('offline/TreasureHunts').login(O,counters)
  require('offline/LocalActivities').login(O,counters)
  local fofa,trump,fofaCount=Fofa.login(O.state)
  local _,dreamChanged=require('offline/DreamTrial').refresh(O)
  if dreamChanged then O.save()end
  local data={connectFlag=0,cardRoleData=role,cardInsts={insts=require('offline/PowerField').loginCards(O.state.cards)},
    storage={insts=require('offline/PowerField').loginCards(O.state.warehouse)},
    cardTeam={leaderInstID=O.state.leader,members=copy(O.state.team)},
    cardPworldProgress=O.progress(),points=MissionAwards.pointsLogin(O.state),dream=require('offline/DreamTrial').info(O),
    -- Do not enter the obsolete native Midas sandbox switch during offline login.
    -- Android runtime testing found a SIGSEGV inside CCommon.luaSetPayEnv there.
    worldID=1,midasZoneID=1,isGm=0,isNormalMidas=1,CurPer=100,
    createTime=O.state.created,currTime=os.time(),IsFirstLogin=O.state.introComplete and 0 or 1,
    newGuideStep=O.state.guideStep or 0,
    godID=moon.godID,FreeGodTime=moon.FreeGodTime,
    xunbaoPoints=treasurePoints,
    module={items={{id=card_cs_pb.MOD_ACT_DREAM,stat=card_cs_pb.HIDDEN_VALUE_DISPALY,
      beginTime=0,endTime=0},
      {id=card_cs_pb.MOD_ACT_GOD,stat=card_cs_pb.HIDDEN_VALUE_DISPALY,
      beginTime=0,endTime=0},
      {id=card_cs_pb.MOD_ACT_DIG,stat=card_cs_pb.HIDDEN_VALUE_DISPALY,
        beginTime=os.time()-60,endTime=os.time()+30*86400},
      {id=card_cs_pb.MOD_ACT_XUNBAO,stat=card_cs_pb.HIDDEN_VALUE_DISPALY,
        beginTime=os.time()-60,endTime=os.time()+30*86400},
      {id=card_cs_pb.MOD_ACT_DICE_TREASURE_MARKET,stat=card_cs_pb.HIDDEN_VALUE_DISPALY,
        beginTime=os.time()-60,endTime=os.time()+30*86400},
      {id=card_cs_pb.MOD_ACT_MARKET,stat=card_cs_pb.HIDDEN_VALUE_DISPALY,
        beginTime=os.time()-60,endTime=os.time()+30*86400},
      {id=card_cs_pb.MOD_ACT_GET_TREASURE,stat=card_cs_pb.HIDDEN_VALUE_DISPALY,
        beginTime=os.time()-60,endTime=os.time()+30*86400}}},
    -- No unimplemented online daily reward should intercept entry to the game.
    freeSweepTimes=Sweeps.onLogin(O),buddyLastArrayPos=6,task=LoginRewards.task(O),score=LoginRewards.scores(O),
    assemble=Assemble.login(O.state),buyGoldCheck=GoldExchange.onLogin(O),
    cardCounter=counters,fofa=fofa,Trump=trump,fofaComposeCount=fofaCount}
  data.skill=require('offline/PowerField').login(O)
  data.signin=require('offline/SignIn').info(O)
  data.practice=require('offline/PracticeConfig').wire(O.state);data.jinshen=O.state.jinshen;data.pvpInfo=O.state.pvpInfo
  data.havoc=require('offline/Havoc').info(O) -- Preserve reliable original progress; never infer a shop unlock.
  data.collections=require('offline/Equipment').login(O.state)
  data.rune=require('offline/RuneEquipment').login(O.state)
  O.emit(O.response(card_cs_pb.LOGIN,'login',data))
  MissionAwards.onLogin(O)
  require('offline/JourneyMail').list(O)
  O.emit(O.response(card_cs_pb.MARKET,'market',{cmd=card_cs_pb.CARD_MARKET_CHECK_BUY_AP,apBuyParam=Stamina.onLogin(O)}))
end

local function progressMessage()
  local p=O.state.progress or 0
  return {normalFinishedMissionID=p,eliteFinishedMissionID=0}
end

function O.setTeam(members,leader)
  if #members == 0 then return end
  require('offline/DeploymentUnique').validate(O,members)
  local t,seen,pos={}, {}, {}
  for _,m in ipairs(members) do
    if m.instID~=card_cs_pb.FIGHT_BUDDY then
      assert(O.find(m.instID),'上阵卡牌不在背包中')
      assert(not seen[m.instID] and not pos[m.arrayPos],'上阵卡牌或位置重复')
      assert(m.arrayPos>=1 and m.arrayPos<=6,'上阵位置无效')
      t[#t+1]={instID=m.instID,arrayPos=m.arrayPos,gid={high=0,low=1}}
      seen[m.instID]=true;pos[m.arrayPos]=true
    end
  end
  assert(#t>0, '至少需要一名上阵角色')
  Inventory.teamCost(O.state,t);O.state.team=t
  O.state.leader=seen[leader] and leader or t[1].instID
end

function O.publishBattle(run,result,added,scoreChange,taskEvent)
  -- Construct all messages before saving; a schema error cannot half-commit loot.
  -- Apply presentation IDs at the single response boundary as well as during
  -- new simulation. This also repairs battle results cached by older builds.
  BattleFormation.presentResult(result,O.state)
  local ack=O.response(card_cs_pb.ENTER_FIGHT,'enterFight',{})
  local msg=O.response(card_cs_pb.FIGHT_RESULT,'fightResult',result)
  local dreamNotice=run.dream and require('offline/DreamTrial').message(O,run)
  local inserts={}
  for _,c in ipairs(added or {}) do
    inserts[#inserts+1]=O.response(card_cs_pb.INSERT,'cardInsert',{card=c})
  end
  if scoreChange then
    for _,change in ipairs(scoreChange.scoreID and {scoreChange}or scoreChange)do
      inserts[#inserts+1]=O.response(card_cs_pb.SCORE_CHG,'cardChg',change)
    end
  end
  local towerNotice
  if taskEvent and run.tower then towerNotice=TowerMaterials.finish(O,run,result)end
  if taskEvent then O.save(taskEvent)end -- A cached response never commits rewards again.
  O.battleMessageKeys=O.battleMessageKeys or setmetatable({},{__mode='k'})
  O.battleMessageKeys[msg]=run.serial..':'..result.fightCount
  if towerNotice then O.emit(towerNotice)end
  O.emit(ack);if dreamNotice then O.emit(dreamNotice)end;O.emit(msg)
  for _,insert in ipairs(inserts) do O.emit(insert) end
  O.property()
  if taskEvent and taskEvent.cleared and not run.tower and not run.dream then
    O.emit(O.response(card_cs_pb.MISSION_INFO,'missionInfo',{missions={Sweeps.missionInfo(O,run.id)}}))
  end
end

function O.battle(req,challenge)
  local mission=card_pworld_desc[req.missionID]
  assert(mission, '未找到此关卡')
  if TowerMaterials.isTower(req.missionID)then TowerMaterials.gate(O,req.missionID)end
  local stage=math.max(1,req.fightCount)
  local wave=mission.Rounds[stage]
  assert(wave, '关卡波次无效')
  BattleFormation.requestMembers(req)
  local run,cached=BattleDrops.prepare(O,req,mission,challenge)
  if cached then
    BattleFormation.validateReplay(run,req)
    O.log('replay committed battle '..run.serial..':'..stage)
    O.publishBattle(run,cached,{})
    return cached
  end
  local first=run.dream or run.guildNine or run.localGuild or run.worldBoss~=nil or run.eliteVersion~=nil or stage==Fairyland.first(req.missionID)
  local mainTeam,mainLeader
  if first then require('offline/ActivityRewards').gate(O,req.missionID)end
  if run.dream or run.guildNine or run.localGuild or run.worldBoss or TowerMaterials.isTower(req.missionID)or Fairyland.isMission(req.missionID)then mainTeam=copy(O.state.team);mainLeader=O.state.leader end
  if first and Fairyland.isMission(req.missionID)then Fairyland.roster(O,req.missionID,req)end
  if first then O.setTeam(req.cardArray.members,req.cardArray.leaderInst) end
  if first then Inventory.teamCost(O.state,O.state.team) end
  if run.dream then run.apDebit={version=1,amount=0,at=Tasks.now(O)}
  elseif run.worldBoss then require('offline/WorldBoss').begin(O,run,req)
  elseif TowerMaterials.isTower(req.missionID)then TowerMaterials.begin(O,run,req)
  elseif Fairyland.isMission(req.missionID)then Fairyland.begin(O,run,req)
  else Stamina.begin(O,run,stage)end
  -- Freeze extra attributes for the entire visit, including resumed waves.
  -- An old in-progress visit had no bonus: keep it unchanged until a new visit.
  if not run.assembleBonus then
    run.assembleBonus=first and Assemble.total(O.state) or {hp=0,atk=0}
  end
  local bonus=run.assembleBonus
  local allies,enemies={},{}
  local result={missionID=req.missionID,randomMissionID=0,selfCamp=0,winnerCamp=1,
    fightCount=stage,rounds={},array={selfArray={},enemyArray={}},starNum=0,
    deadCards={insts={}},awards={exp=0,by=0,tb=0},levelupDiff={}}
  local formation,prepared=BattleFormation.prepare(O,run,req,stage)
  for _,entry in ipairs(formation) do
    local m,c=entry.member,entry.card;local h=card_hero_desc[c.resID]
    local combat=entry.combat
    local maxhp=combat.maxhp
    local hp=maxhp
    if not first and not BattleFormation.recoversBetweenWaves(req.missionID)
      and O.state.fight and O.state.fight.id==req.missionID then
      hp=assert(O.state.fight.hp[tostring(c.instID)],'缺少本场剩余生命')
    end
    allies[#allies+1]={camp=0,pos=m.arrayPos,resid=c.resID,instID=c.instID,
      hp=hp,maxhp=maxhp,atk=combat.atk,skill=combat.skill,ulti=combat.ulti,
      fofaPreparation=prepared[c.instID],practiceSnapshot=entry.practiceSnapshot,trumpEffects=entry.trumpEffects,fofaEffects=entry.fofaEffects,talents=entry.talents,base=c,skillLevel=c.ultiSkillLv or 1}
  end
  if mainTeam then O.state.team=mainTeam;O.state.leader=mainLeader end
  local bosses={}
  local bossWave=mission.Boss and mission.Boss[stage]
  for _,pos in ipairs(bossWave and bossWave.ArrayPos or {})do bosses[pos]=true end
  for pos,id in ipairs(wave.Monsters) do
    if id~=0 then
      local m=assert(card_monster_desc[id], '缺少怪物配置')
      enemies[#enemies+1]={camp=1,pos=pos,resid=id,hp=m.Hp,maxhp=m.Hp,
        atk=m.Atk,skill=m.NormalSkillID,ulti=m.UltiSkillID,prof=m.Prof,boss=bosses[pos]==true}
    end
  end
  if run.worldBoss then for _,enemy in ipairs(enemies)do require('offline/WorldBoss').enemy(run,enemy)end end
  if run.localGuild then for _,enemy in ipairs(enemies)do require('offline/LocalGuild').enemy(O,run,enemy)end end
  if run.dream then for _,ally in ipairs(allies)do require('offline/DreamTrial').stats(run,ally)end end
  local alive=BattleSkills.alive
  assert(#enemies>0,'此关卡没有可用怪物')
  local effects=require('offline/TrumpEffects')
  if first then run.trumpBattle={version=1,round=0,units={},teamGroupVersion=1,practiceVersion=run.practiceVersion,
    normalTargetVersion=require('offline/NormalTargets').version,settlementVersion=require('offline/BattleSettlement').version,
    jinshen=require('offline/JinshenEffects').snapshot(O.state)}end
  if first then require('offline/BattleSettlement').mark(run.trumpBattle)end
  local context=effects.open(allies,enemies,run.trumpBattle,card_cs_pb,require('offline/CardTalents').battleRandom(run,O.rand),
    {stage=stage,pvp=false,first=first,worldBoss=run.worldBoss~=nil,talentBattle=run.talentBattle,powerField=run.powerField,powerFieldStatic=run.powerFieldStatic,onKill=function(target,targetEffect)if not run.worldBoss and not run.dream then BattleDrops.onKill(O,run,stage,target,targetEffect)end end})
  -- Apply recovery after group/Fofa/aura bonuses establish the effective
  -- maximum; the result's starting HP must agree with the revival animation.
  if not first and BattleFormation.recoversBetweenWaves(req.missionID)then
    for _,unit in ipairs(allies)do unit.hp=unit.maxhp end
  end
  if run.dream then require('offline/DreamTrial').health(O,run,allies,enemies)end
  local function initial(units)
    local by,out={},{}
    for _,v in ipairs(effects.initial(units))do by[v.arrayPos]=v end
    -- Initial projections may be sorted; final HP is written by the existing
    -- unit index, so preserve this battle's original order explicitly.
    for _,c in ipairs(units)do out[#out+1]=assert(by[c.pos])end
    return out
  end
  result.array.selfArray=BattleFormation.presentArray(initial(allies))
  result.array.enemyArray=BattleFormation.presentArray(initial(enemies))
  -- v97: non-blocking preload of our own team's skill resources
  pcall(require('offline/SkillPreload').start,allies)
  local turnOrder=require('offline/BattleTurnOrder').build(allies,enemies,true)
  for round=1,30 do
    if #alive(allies)==0 or #alive(enemies)==0 then break end
    local actions={}
    local function append(list)for _,action in ipairs(list or {})do actions[#actions+1]=action end end
    append(effects.beginRound(context))
    for _,a in ipairs(turnOrder) do
      local own=a.camp==0 and allies or enemies;local foe=a.camp==0 and enemies or allies
      TrustWork.check('action',true)
        local action,extra=effects.perform(context,a,own,foe,round,card_active_skill_desc)
        if action then actions[#actions+1]=action end
        append(extra)
    end
    append(effects.endRound(context))
    if #actions==0 then local idle=effects.idle(context);if idle then actions[1]=idle end end
    if #actions>0 then result.rounds[#result.rounds+1]={actions=actions} end
  end
  result.winnerCamp=#alive(enemies)==0 and 0 or 1
  local hp={}
  for i,c in ipairs(allies) do
    result.array.selfArray[i].lefthp=c.hp;hp[tostring(c.instID)]=c.hp
    if c.hp<=0 then result.deadCards.insts[#result.deadCards.insts+1]={camp=0,instID=c.instID} end
  end
  for i,c in ipairs(enemies) do result.array.enemyArray[i].lefthp=c.hp end
  if run.dream then
    require('offline/DreamTrial').finish(O,run,result,allies,enemies,hp)
    O.publishBattle(run,result,{},nil,{kind='dreamTrial',count=1,cleared=result.winnerCamp==0})
    return result
  end
  if run.worldBoss then
    local scores,event=require('offline/WorldBoss').finish(O,run,result,enemies,hp)
    O.publishBattle(run,result,{},scores,event);return result
  end
  if run.localGuild then
    require('offline/LocalGuild').finish(O,run,result,enemies)
    O.publishBattle(run,result,{},nil,{kind='guildBattle',missionID=run.id});return result
  end
  if run.guildNine then
    require('offline/GuildNine').finish(O,run,result,enemies)
    O.publishBattle(run,result,{},nil,{kind='guildNine',missionID=run.id});return result
  end
  local last=true
  for i=stage+1,#mission.Rounds do
    for _,id in ipairs(mission.Rounds[i].Monsters) do if id~=0 then last=false end end
  end
  local r=O.state.role;local before=copy(r)
  if result.winnerCamp==0 then
    if not run.tower then result.awards.exp,result.awards.by=CompletionRewards.wave(O,stage,req.missionID)end
    if last then
      result.starNum=#alive(allies)==#allies and 3 or 2
      if not run.tower then
        result.awards.tb=CompletionRewards.finish(O,req.missionID,result.starNum)
        Sweeps.recordClear(O,req.missionID)
      end
    end
  end
  for _,k in ipairs({'level','leaderShip','ap','xp'}) do
    result.levelupDiff[k]={before=before[k] or 0,after=r[k] or 0}
  end
  result.levelupDiff.bagNum={before=r.bagLimit,after=r.bagLimit}
  result.levelupDiff.friendNum={before=r.frdLimit,after=r.frdLimit}
  local added,scoreChange=BattleDrops.settle(O,run,stage,result,last,hp)
  O.publishBattle(run,result,added,scoreChange,{kind='battle',missionID=req.missionID,
    cleared=last and result.winnerCamp==0,cards=added})
  return result
end

function O.market(req)
  local cmd=req.cmd;local P=card_cs_pb;local r=O.state.role
  if cmd==P.CARD_MARKET_DICE_TREASURE then require('offline/LocalActivities').books(O);return end
  if cmd==P.CARD_MARKET_DIG_1 or cmd==P.CARD_MARKET_DIG_10 or
    cmd==P.CARD_MARKET_XUNBAO_1 or cmd==P.CARD_MARKET_XUNBAO_10 then
    require('offline/TreasureHunts').draw(O,cmd);return
  end
  if cmd==P.CARD_MARKET_XUNBAO_GET_RANKLIST then
    require('offline/TreasureHunts').rank(O);return
  end
  if cmd==P.CARD_MARKET_GOD_1 or cmd==P.CARD_MARKET_GOD_10 then
    require('offline/MoonBox').draw(O,cmd);return
  end
  if cmd==P.CARD_MARKET_TRUMP_1 or cmd==P.CARD_MARKET_TRUMP_N or cmd==P.CARD_MARKET_TRUMP_REFRESH or cmd==P.CARD_MARKET_TRUMP_QUERY then
    -- The full request envelope is required for stock revision and replay checks.
    error('法宝购买须通过原完整MARKET请求提交')
  end
  if cmd==P.CARD_MARKET_DREAM_ACT then
    require('offline/DreamBox').draw(O,cmd);return
  end
  if cmd==P.CARD_MARKET_SELL_HERO then CardActions.sell(O,req);return end
  if cmd==P.CARD_MARKET_RECHARGE then Purchases.buy(O,req.reCharge);return end
  local n=(cmd==P.CARD_MARKET_RECRUIT_TB_10 or cmd==P.CARD_MARKET_RECRUIT_CREDIT_10) and 10 or 1
  local currency=(cmd==P.CARD_MARKET_RECRUIT_CREDIT_1 or cmd==P.CARD_MARKET_RECRUIT_CREDIT_10) and 'credit' or 'tb'
  local recruit=cmd==P.CARD_MARKET_RECRUIT_TB_1 or cmd==P.CARD_MARKET_RECRUIT_TB_10
    or cmd==P.CARD_MARKET_RECRUIT_CREDIT_1 or cmd==P.CARD_MARKET_RECRUIT_CREDIT_10
  if recruit then
    local cost=currency=='tb' and (n==10 and 1800 or 200) or n*100
    assert(r[currency]>=cost,'招募资源不足')
    local pools=Recruitment.pools(card_hero_desc)
    local unit={}
    for i=1,n do
      local id=Recruitment.choose(O,pools)
      local c=O.card(require('offline/PurpleDrops').card(id),1,CardInstances.allocate(O.state));O.state.cards[#O.state.cards+1]=c
      -- The original lottery callbacks resolve CARD dice IDs through GetCard(instID).
      -- INSERT must precede MARKET so the original animation can find this instance.
      unit[#unit+1]={ID=c.instID,Type=P.ENM_RES_CARDDICE_TYPE_CARD,Num=1}
      O.emit(O.response(P.INSERT,'cardInsert',{card=c}))
    end
    r[currency]=r[currency]-cost
    O.emit(O.response(P.MARKET,'market',{cmd=cmd,cardDices={Unit=unit,remainTimes=0},CurPer=100}))
    O.property();O.save({kind='lottery',friend=currency=='credit',count=n});return
  end
  error('此离线测试包暂未实现这个商城功能；请使用普通卡牌招募')
end

function O.upgrade(req)
  if CardActions.replayUpgrade(O,req)then return end
  require('restable/card_xp');require('uilogic/logic/CardObject')
  local c=assert(O.find(req.targetCardID.instID),'目标卡牌不存在')
  local target=CardObject:new();target:InitObjectBySvrInst(c)
  local consume,seen={},{}
  local gainXp=0
  local context=CardActions.context(O)
  for _,id in ipairs(req.consumeCardIDs) do
    assert(id.instID~=c.instID and not seen[id.instID],'强化材料重复或包含目标卡牌')
    local material=CardActions.requireCard(O,id.instID,c.instID,context)
    assert(UpgradeMaterials.manual(card_hero_desc[material.resID]),'原规则不允许此类型或品质作为强化材料')
    local food=CardObject:new();food:InitObjectBySvrInst(material)
    gainXp=gainXp+food:GetSwallowXp()
    consume[#consume+1]=material;seen[id.instID]=true
  end
  assert(#consume>0,'请选择强化材料')
  assert(#consume<=200,'强化材料数量超过上限')
  local cost=#consume*c.level*100;assert(O.state.role.by>=cost,'金币不足')
  local h=card_hero_desc[c.resID]
  local training=require('offline/SkillTraining')
  local skillPlan=training.plan(O.state,c,consume,CardActions.upgradeKey(req))
  -- Use the original preview's experience methods, including full-level food bonus.
  local level,xp=c.level,c.xp
  if c.level<h.MaxLevel then level,xp=target:GetTargetLevel(gainXp)end
  local oldLevel=c.level;local delta=level-oldLevel
  c.level=level;c.xp=xp
  c.hp=c.hp+math.floor(delta*h.HPGrow/1000)
  c.atk=c.atk+math.floor(delta*h.AtkGrow/1000)
  c.ultiSkillLv=skillPlan.after
  local kept={};for _,v in ipairs(O.state.cards) do if not seen[v.instID] then kept[#kept+1]=v end end
  O.state.cards=kept;O.state.role.by=O.state.role.by-cost
  local ids={};for _,m in ipairs(consume) do ids[#ids+1]={instID=m.instID} end
  local reply=CardActions.upgradeReply(O,req,{targetCardID={instID=c.instID},targetCard=c,consumeCardIDs=ids},skillPlan)
  training.commit(O.state,skillPlan)
  O.save({kind='upgrade'})
  O.emit(reply) -- Original UPGRADE consumer updates target and deletes materials.
  CardActions.upgradeProperties(O)
  O.log('upgrade '..c.instID..': '..oldLevel..' -> '..level..'; gainedXp='..gainXp..'; remainingXp='..xp..'; cost='..cost)
end

local function clientCardCheck(owner,name,instID)
  local fn=owner and owner[name]
  if type(fn)~='function' then return false end
  local ok,value=pcall(fn,owner,instID)
  return ok and value==true
end

function O.isCardLocked(instID)
  if require('offline/MainCardProtection').locked(O.state,instID)then return true end
  if O.testLockedCards and O.testLockedCards[instID] then return true end
  return clientCardCheck(CardLogic,'isLocked',instID)
end

function O.isCardInOtherTeam(instID)
  if O.testInUseCards and O.testInUseCards[instID] then return true end
  return clientCardCheck(TeamSystem,'IsInTeam',instID)
    or clientCardCheck(TeamManager,'IsInPVPDefTeam',instID)
    or clientCardCheck(TeamManager,'IsInWorldPVPDefTeam',instID)
end

function O.upclass(req)
  local inheritance=require('offline/EvolutionSkills')
  local plan=CardEvolution.plan(O,req,{
    isLocked=function(id)return O.isCardLocked(id)end,
    isInUse=function(id)return O.isCardInOtherTeam(id)end})
  local binding=inheritance.prepare(O,req,plan.target)
  local p=card_cs_pb
  local messages={O.response(p.UPCLASS,'upclass',{
    targetCard={instID=plan.target.instID},card=plan.nextCard})}
  for _,material in ipairs(plan.materials) do
    messages[#messages+1]=O.response(p.REMOVE,'cardRemove',{instID=material.instID})
  end
  for _,change in ipairs(plan.scoreChanges) do
    messages[#messages+1]=O.response(p.SCORE_CHG,'cardChg',
      {scoreID=change.scoreID,scoreValue=change.scoreValue})
  end
  local role=copy(O.state.role);role.by=plan.newBy
  for _,message in ipairs(O.propertyMessages(role)) do messages[#messages+1]=message end
  -- Protocol construction above can fail without touching state. From here,
  -- O.send's state snapshot plus the atomic save covers any commit failure.
  O.state.cards=plan.cards;O.state.scores=plan.scores;O.state.role.by=plan.newBy
  inheritance.commit(O,binding,plan)
  O.save({kind='evolve',card=plan.nextCard})
  for _,message in ipairs(messages) do O.emit(message) end
  O.log('upclass '..plan.target.instID..': '..plan.target.resID..' -> '..plan.nextCard.resID..
    '; cards='..#plan.materials..'; scores='..#plan.scoreChanges..'; cost='..plan.cost)
end

function O.dispatch(req)
  O.init();local p=card_cs_pb;local cmd=req.msg2s.type;local q=req.msg2s
  O.log('request '..tostring(cmd))
  if cmd==p.GUILD then require('offline/LocalGuild').execute(O,req);return end
  if cmd==p.PK and q.pk.type==p.PK_LADDER then require('offline/NativeArena').fight();return end
  if cmd==p.VERIFY_VER then O.emit(O.response(cmd,'ver',{ver=q.ver.ver}));return end
  if cmd==p.LOGIN or cmd==p.REG then O.login();return end
  if cmd==p.HEART_BEAT or cmd==p.CHECKNET then O.emit(O.response(cmd));return end
  if cmd==p.SIGNIN then require('offline/SignIn').execute(O,req);return end
  if cmd==p.MISC and q.cardMisc.cmd==p.OPENBOX then require('offline/NineRewards').open(O,req);return end
  if cmd==p.ENTER_FIGHT then require('offline/TrusteeRules').validate(O,req,Challenges.get(req));O.battle(q.enterFight,Challenges.get(req));return end
  if cmd==p.HAVOC or(cmd==p.PK and q.pk.type==p.PK_HAVOC)then require('offline/Havoc').execute(O,req);return end
  if cmd==p.SKILL_LEARN then require('offline/PowerField').execute(O,req);return end
  if cmd==p.ARM then require('offline/Equipment').execute(O,req);return end
  if cmd==p.DREAM then require('offline/DreamTrial').execute(O,req);return end
  if cmd==p.RUNE then require('offline/RuneEquipment').execute(O,req);return end
  if cmd==p.FOFA then Fofa.execute(O,req);return end
  if cmd==p.JINSHEN then require('offline/Jinshen').execute(O,req);return end
  if cmd==p.PRACTICE then require('offline/Practice').execute(O,req);return end
  if cmd==p.EXSHOP then
    local x=q.exshop;local r=x.cmd==p.EXSHOP_GET and x.get or(x.cmd==p.EXSHOP_EXCHG and x.exchg or x.refresh)
    if r.ShopType==p.EXSHOP_GUILDFIGHT then require('offline/TrumpSupplyShop').execute(O,req)
    else ExchangeShops.execute(O,req)end;return
  end
  if cmd==p.COMPOSE then
    local peaches = require('offline/PeachEvolution')
    if peaches.isTarget(q.compose.ID) then peaches.execute(O,req)
    else FragmentCompose.execute(O,req) end
    return
  end
  if cmd==p.CHANGE then require('offline/CardVoucher').execute(O,req);return end
  if cmd==p.TRUMP_CMD then TrumpTraining.execute(O,req);return end
  if cmd==p.TRUMP_CMD_LIST then TrumpTraining.batch(O,req);return end
  if cmd==p.TOWER then TowerMaterials.execute(O,req);return end
  if cmd==p.MARKET then
    if q.market.cmd==p.CARD_MARKET_BUY_AP or q.market.cmd==p.CARD_MARKET_CHECK_BUY_AP then
      Stamina.execute(O,req)
    elseif q.market.cmd==p.CARD_MARKET_BUY_GOLD or q.market.cmd==p.CARD_MARKET_BUY_GOLD_CHECK then
      GoldExchange.execute(O,req)
    elseif q.market.cmd==p.CARD_MARKET_BUY_NIMBUS then TrumpTraining.nimbus(O,req)
    elseif require('offline/TrumpPurchase').handles(q.market.cmd)then require('offline/TrumpPurchase').execute(O,req)
    else O.market(q.market)end
    return
  end
  if cmd==p.DECOMPOSE then
    if require('offline/DecomposeBatch').handles(req)then require('offline/DecomposeBatch').execute(O,req)else CardDecompose.execute(O,q.decompose)end
    return
  end
  if cmd==p.UPGRADE then O.upgrade(q.upgrade);return end
  if cmd==p.UPCLASS then O.upclass(q.upclass);return end
  if cmd==p.STORAGE then Inventory.move(O,q.storage);return end
  if cmd==p.MISC and q.cardMisc.cmd==p.QUERY_PURPLE_MISSION then
    O.emit(O.response(p.MISC,'cardMisc',{cmd=p.QUERY_PURPLE_MISSION,purpleMission=require('offline/HardPurple').query(O)}));return
  end
  if cmd==p.MISC then
    O.log('misc '..tostring(q.cardMisc.cmd))
    if q.cardMisc.cmd==p.GET_TREASURE or q.cardMisc.cmd==p.GET_TREASURE_INFO then
      require('offline/LocalActivities').fortune(O,q.cardMisc.cmd);return
    end
    if q.cardMisc.cmd==p.AWARD then Tasks.claim(O,q.cardMisc.taskID,q.cardMisc.none);return end
    if q.cardMisc.cmd==p.MISSION_AWARD then MissionAwards.claim(O,q.cardMisc.missionAward);return end
    if q.cardMisc.cmd==p.TASK or q.cardMisc.cmd==p.TASK_PROGRESS then
      local task=Tasks.task(O.state,Tasks.now(O))
      for _,value in ipairs(task.taskProgress)do
        O.emit(O.response(p.MISC,'cardMisc',{cmd=p.TASK_PROGRESS,taskProgress=value}))
      end
      O.emit(O.response(p.MISC,'cardMisc',{cmd=p.TASK,task=task}));return
    end
    if q.cardMisc.cmd==p.VIP_AWARD then Purchases.claimVip(O,q.cardMisc.level);return end
    if q.cardMisc.cmd==p.PAY_STATUS then
      O.emit(O.response(p.MISC,'cardMisc',{cmd=p.PAY_STATUS,payStatus=p.UNLOCK}));return
    end
    if q.cardMisc.cmd==p.CLICK_BANNER then
      -- This is a fire-and-forget banner analytics event, with no reward grant.
      return
    end
    if q.cardMisc.cmd==p.LOGIN_AWARD then LoginRewards.claim(O,q.cardMisc.regDay);return end
  end
  if cmd==p.FIGHT_BUDDY_LIST then
    -- A buddy query is not a new challenge; the actual fight button owns that boundary.
    O.emit(O.response(cmd,'fightBuddys',{buddyList={},isAll=1,frdBuddyPoint=0,stangerBuddyPoint=0}));return
  end
  if cmd==p.MISSION_INFO then
    local missions={}
    for _,id in ipairs(q.missionInfo.missionIDs) do
      missions[#missions+1]=Sweeps.missionInfo(O,id)
    end
    O.emit(O.response(cmd,'missionInfo',{missions=missions}));
    -- Fairyland.refresh marks the existing transaction dirty only when its
    -- ledger is created or its monotonic clock advances. Pure queries do not save.
    return
  end
  if cmd==p.SWEEP then Sweeps.execute(O,req);return end
  if cmd==p.TEAM then
    local members={}
    for i,id in ipairs(q.team.newTeam.members) do if id~=0 then members[#members+1]={instID=id,arrayPos=i} end end
    O.setTeam(members,q.team.newTeam.leaderInstID)
    O.emit(O.response(cmd,'team',{orgTeam={leaderInstID=O.state.leader,members=O.state.team}}));O.save();return
  end
  if cmd==p.MISC and q.cardMisc.cmd==p.QUERY_OTHER_PLAYER then
    local team={}
    for _,m in ipairs(O.state.team) do
      local c=O.find(m.instID)
      team[#team+1]={resID=c.resID,level=c.level,hp=c.hp,atk=c.atk,
        ultiSkillLv=c.ultiSkillLv,leaderSkillID=c.leaderSkillID}
    end
    local r=O.state.role
    local player={gid=copy(r.gid),name=r.name,team=team,level=r.level,openid='offline',
      bp=r.bp,vipLevel=r.vipLevel,world=1,missionFinish=O.state.progress or 0,lastGameTime=os.time()}
    if O.state.localGuild then player.guild={gid={high=0,low=900000001},name=O.state.localGuild.name,post=p.GUILD_POST_MASTER}end
    local players={player}
    if O.state.localGuild then players[#players+1]={gid={high=0,low=910000001},name='竞拍常客',team={},level=r.level,openid='offline-guild-bot',
      bp=r.bp,vipLevel=0,world=1,missionFinish=0,lastGameTime=os.time(),guild={gid={high=0,low=900000001},name=O.state.localGuild.name,post=p.GUILD_POST_MEMBER}}end
    O.emit(O.response(p.MISC,'cardMisc',{cmd=p.QUERY_OTHER_PLAYER,queryOtherPlayer={
      players=players,Content={reason=q.cardMisc.queryOtherPlayer.Content.reason,all=1}}}));return
  end
  if cmd==p.MISC and q.cardMisc.cmd==p.NEW_GUIDE then
    O.state.guideStep=math.max(O.state.guideStep or 0,q.cardMisc.guideStep or 0)
    O.emit(O.response(p.MISC,'cardMisc',{cmd=p.NEW_GUIDE}));O.save();return
  end
  if cmd==p.BOSS then require('offline/WorldBoss').execute(O,req);return end
  if cmd==p.OTHER_TEAM then require('offline/OtherTeam').execute(O,req);return end
  if cmd==p.MAIL then require('offline/JourneyMail').execute(O,q.mail);return end
  -- Online-only modules may request data at login. No fake successful mutation.
  if cmd==p.PLATFORM or cmd==p.OP_ACT or cmd==p.FRIEND or cmd==p.GUILD
    or cmd==p.PVP or cmd==p.WORLD_FIGHT then
    O.log('online module unavailable '..cmd);return
  end
  error('离线测试版暂不支持此操作（协议 '..tostring(cmd)..'）')
end

function O.send(req)
  if not TrustWork.running()then
    if TrustWork.busy()then return false end
    if O.state and SchedulerCom and req.msg2s.type==card_cs_pb.PK and req.msg2s.pk.type==card_cs_pb.PK_LADDER then
      return require('offline/ArenaFightClient').start(O,req)
    end
    if O.state and SchedulerCom and require('offline/WorldBossClient').handles(req)then
      return require('offline/WorldBossClient').start(O,req)
    end
    if O.state and SchedulerCom and req.msg2s.type==card_cs_pb.ENTER_FIGHT
      and Fightsystem and Fightsystem.bTrusteeshipFight
      and require('offline/MissionCatalog').parts(req.msg2s.enterFight.missionID)==1 then
      return TrustWork.start(O,req,function()O.send(req)end,require('offline/Trustee').workDone)
    end
  end
  O.lastError=nil
  if FeatureEconomy.handles(req)and not O.testMode and not FeatureEconomy.clientBegin(O,req)then return false end
  assert(not O.sendRollback,'离线请求不能嵌套提交')
  -- v84: 战斗请求不改符文，旧状态镜像共享 rune 子树（省一次整包深拷贝）。
  -- Tasks 侧会用同一标志，并在请求内断言符文状态确实没被改动。
  local shareRune=require('offline/RequestSnapshot').sharesRune(req)
  local oldState
  if TrustWork.running()then
    TrustWork.check('transaction-copy',true)
    oldState=O.state;O.state=copy(oldState,shareRune)
  else oldState=O.state and(require('offline/QuerySnapshot').handles(req)and require('offline/QuerySnapshot').capture(O.state)or copy(O.state,shareRune))or nil end
  -- Keep the outer recovery path; share its detached image with Tasks.dispatch.
  O.sendRollback={state=oldState}
  local pendingCount=#O.pending
  local ok,err=xpcall(function() O.dispatch(req) end,debug.traceback)
  O.sendRollback=nil
  if not ok then
    if oldState then O.state=oldState end
    while #O.pending>pendingCount do table.remove(O.pending) end
    O.log(err)
    if ReconnectMgr then ReconnectMgr:RemoveReconnectingLayer() end
    if req.msg2s.type==card_cs_pb.ENTER_FIGHT then Challenges.release(req)end
    if messagebox and not TrustWork.running()then messagebox:create1('单机 v217 运行错误',tostring(err):sub(1,700))end
    O.lastError=err
    if FeatureEconomy.handles(req)then FeatureEconomy.release(req)end
    if req.msg2s.type==card_cs_pb.MARKET and (req.msg2s.market.cmd==card_cs_pb.CARD_MARKET_BUY_GOLD
      or req.msg2s.market.cmd==card_cs_pb.CARD_MARKET_BUY_AP)then
      local made,ack=pcall(O.response,card_cs_pb.MARKET,'market',{cmd=req.msg2s.market.cmd})
      if made then ack.eno=card_cs_pb.MARKET_ERROR;O.emit(ack)end -- original failure code; no success animation or debit
    end
    if req.msg2s.type==card_cs_pb.SWEEP then
      local made,ack=pcall(O.response,card_cs_pb.SWEEP,'sweep',{})
      if made then
        ack.eno=tonumber(tostring(err):match('SWEEP_ERROR:(%d+):')) or card_cs_pb.SWEEP_FAIL
        O.emit(ack)
      end
    end
  end
  O.schedule()
  -- Original upgrade sender only locks the UI when SendMsgToSvr returns true.
  if not ok and (require('offline/WorldBossClient').handles(req)or req.msg2s.type==card_cs_pb.UPGRADE or req.msg2s.type==card_cs_pb.UPCLASS or FeatureEconomy.handles(req)
    or(req.msg2s.type==card_cs_pb.ENTER_FIGHT and(Fairyland.isMission(req.msg2s.enterFight.missionID)or require('offline/DreamTrial').isMission(req.msg2s.enterFight.missionID)or require('offline/EliteTower').isElite(req.msg2s.enterFight.missionID))))then return false end
  return true
end

local clickPerf=require('offline/ClickPerf')
-- Install before Tasks captures the actual disk writer.
O.save=clickPerf.wrap(O.save,'storage:commit')
Tasks.install(O)
Inventory.install(O)
O.init=clickPerf.wrap(O.init,'state:refresh')
O.send=clickPerf.wrap(O.send,'request:send')
return O
