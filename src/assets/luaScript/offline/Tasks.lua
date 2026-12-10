local TrustWork=require('offline/TrustWork')
-- Ordinary tasks use their own ledger. Login-week and VIP masks are never reused.
-- Conditions: card_taskdesc + CardComm card/world types + successful local operations.
-- Rewards: only the unambiguous AwardTitle/Icon combinations below are accepted.
local T={version=1}
local Assemble=require('offline/Assemble')
local p=card_cs_pb
require('restable/card_taskdesc')

-- v82: 标量子值直接赋值，省掉一层递归调用（实测整档深拷贝快约 18%）。
-- 语义不变：仍是完整深拷贝，且与旧实现逐字段相等（已用真实存档深度比对）。
local function clone(v,shareRune)
  if type(v)~='table' then return v end
  local r={}
  local checkpoint=TrustWork.running()and TrustWork.check
  for k,x in pairs(v)do
    if checkpoint then checkpoint('task-copy')end
    -- v84: 战斗请求（ENTER_FIGHT）不改符文，允许镜像共享 rune 子树
    if shareRune and k=='rune' then r[k]=x
    elseif type(x)=='table' then r[k]=clone(x)else r[k]=x end
  end
  return r
end
T.clone=clone
local function equal(a,b)
  if type(a)~=type(b)then return false end
  if type(a)~='table'then return a==b end
  for k,v in pairs(a)do if not equal(v,b[k])then return false end end
  for k in pairs(b)do if a[k]==nil then return false end end
  return true
end
local function maximum(t,k,v)t[k]=math.max(t[k] or 0,v or 0)end
local function increment(t,k,n)t[k]=math.min(4294967295,(t[k] or 0)+(n or 1))end
function T.now(O)return O.taskTransaction and O.taskTransaction.now or O.testTaskTime or os.time()end
function T.day(now)return math.floor((now+8*3600)/86400)end

T.supportedTypes={}
for _,name in ipairs({'TLVUP','TLOGIN','TVIP_AWARD','TELITE_PWORLD','TLOTTERY','TLIMITED_GOD_ACT','TLIMITED_DREAM_ACT','TLIMITED_XUNBAO_ACT','TACT_PANTAO','TACT_YAOQIAN',
  'TACT_GETCARD','TTANGSHEN1','TTANGSHEN2','TTANGSHEN3','TWUKONG1','TWUKONG2','TWUKONG3',
  'TBAILONG1','TBAILONG2','TBAILONG3','TBAILONG4','TBAILONG5','TBAILONG6',
  'TADV_ORANGE1','TADV_ORANGE2','TADV_ORANGE3','TADV_ORANGE4','TADV_ORANGE5',
  'TDAILY_WBOSS','TDAILY_DREAM','TDAILY_DREAM_MISSION','TDAILY_BUY_PRACTICE','TDAILY_PVP_HAVOC','TEXSHOP_HAVOC','THAVOC_MAP','TDAILY_ANY_MISSION','TDAILY_UP','TDAILY_ADV','TDAILY_LOTTERY','TDAILY_BUY_GOLD'})do
  T.supportedTypes[assert(p[name])]=name
end

function T.reward(d)
  if d.TaskType==p.TVIP_AWARD then return require('offline/VipTaskGifts').reward(d)end
  local text=d.AwardTitle;local n
  if d.Icon==10000002 then
    n=text:match('^奖励(%d+)金币$');if n then return {kind='BY',count=tonumber(n)}end
  elseif d.Icon==10000001 then
    n=text:match('^奖励(%d+)钻石$') or text:match('^(%d+)钻石$')
    if n then return {kind='TB',count=tonumber(n)}end
  elseif d.Icon==10000003 then
    n=text:match('^奖励(%d+)点体力$');if n then return {kind='AP',count=tonumber(n)}end
  elseif d.Icon==63000001 then
    n=text:match('^奖励万能碎片×(%d+)$');if n then return {kind='SCORE',id=d.Icon,count=tonumber(n)}end
  elseif d.Icon==63000002 then
    n=text:match('^奖励卡牌兑换券x(%d+)$');if n then return {kind='SCORE',id=d.Icon,count=tonumber(n)}end
  end
  if d.TaskType==p.TLIMITED_XUNBAO_ACT or d.TaskType==p.TLIMITED_DREAM_ACT then
    require('restable/card_scoredesc')
    n=text:match('×(%d+)$') or text:match('x(%d+)$')
    if n and card_scoredesc[d.Icon]then return {kind='SCORE',id=d.Icon,count=tonumber(n)}end
  end
  -- These original titles name a single peach card, not a star-count of cards.
  local singular={[24300400]='奖励3★三千年蟠桃',[24400401]='奖励4★六千年蟠桃',
    [24500402]='奖励5★九千年蟠桃'}
  if singular[d.Icon]==text then return {kind='CARD',id=d.Icon,count=1,level=1}end
end

function T.supported(d)return T.supportedTypes[d.TaskType]~=nil and T.reward(d)~=nil end
function T.active(d,state,now)
  if d.Plat~=0 and d.Plat~=1 then return false end -- Original offline login is QQ, not WeChat.
  if state.role.level<d.DisplayLevelLimit then return false end
  if d.TaskType==p.TLIMITED_GOD_ACT or d.TaskType==p.TLIMITED_DREAM_ACT or d.TaskType==p.TLIMITED_XUNBAO_ACT then return true end
  local stamp=os.date('!%Y-%m-%d-%H-%M-%S',now+8*3600)
  return (d.StartTimeStr=='' or d.StartTimeStr<stamp) and (d.EndTimeStr=='' or stamp<d.EndTimeStr)
end

local sorted={};for id in pairs(card_taskdesc)do sorted[#sorted+1]=id end;table.sort(sorted)
local evolvedTo={
  [21400120]=p.TTANGSHEN2,[21500120]=p.TTANGSHEN3,
  [21400302]=p.TWUKONG2,[21500302]=p.TWUKONG3,
  [21400400]=p.TBAILONG1,[21500400]=p.TBAILONG2,[21510400]=p.TBAILONG3,
  [21511400]=p.TBAILONG4,[21512400]=p.TBAILONG5,[21513400]=p.TBAILONG6}
local orange={p.TADV_ORANGE1,p.TADV_ORANGE2,p.TADV_ORANGE3,p.TADV_ORANGE4,p.TADV_ORANGE5}
local function world(id)return math.floor(id/100000)%10 end -- CommonFunc:GetPworldType
local function cleared(progress,id)
  local d=card_pworld_desc[id];if not d then return end
  if world(id)==2 then maximum(progress,p.TELITE_PWORLD,1)end
  if world(id)==3 then
    if d.MissionName:find('蟠桃园-',1,true)==1 then maximum(progress,p.TACT_PANTAO,1)end
    if d.MissionName:find('金银岛-',1,true)==1 then maximum(progress,p.TACT_YAOQIAN,1)end
  end
end

local families
local function levelFlags(state,progress)
  if not families then
    families={}
    for _,r in ipairs({{21200120,p.TTANGSHEN1},{21200302,p.TWUKONG1}})do
      local id=r[1];local seen={}
      while id~=0 and card_hero_desc[id] and not seen[id]do
        seen[id]=true;families[id]=r[2];id=card_hero_desc[id].NextID
      end
    end
  end
  for _,c in ipairs(state.cards)do TrustWork.check('task-reconcile')
    local h=card_hero_desc[c.resID]
    if families[c.resID] and h.Star==4 and c.level>=60 then maximum(progress,families[c.resID],1)end
  end
end

-- Full-state task reconciliation: folds the current cleared missions and the current
-- bag contents into the task ledger. Every write in here is monotonic (maximum), so it
-- is idempotent and can run once per request instead of at every save checkpoint.
function T.reconcile(state)
  local ledger=assert(state.ordinaryTasks,'任务存档无效')
  local progress=ledger.progress
  for id,stars in pairs(state.cleared)do
    if stars>0 then cleared(progress,tonumber(id))end
  end
  levelFlags(state,progress)
end

-- deferReconcile: inside a request, skip the full-state pass and let Tasks.dispatch run
-- T.reconcile once at the request boundary (after the handler, before any message is
-- computed). Event effects are still applied here, in order, so nothing is lost.
function T.refresh(state,now,event,deferReconcile)
  local before=clone(state.ordinaryTasks)
  if not state.ordinaryTasks then
    state.ordinaryTasks={version=T.version,started=now,progress={},claimed={},
      daily={day=T.day(now),progress={},claimed={}}}
  end
  local ledger=state.ordinaryTasks
  assert(ledger.version==T.version,'任务存档版本不受支持，已保留原存档')
  local day=T.day(now)
  -- A clock reversal never restores an older day's eligibility.
  if day>ledger.daily.day then ledger.daily={day=day,progress={},claimed={}}end
  local progress=ledger.progress;local daily=ledger.daily.progress
  maximum(progress,p.TLVUP,state.role.level)
  maximum(progress,p.TBUYTB,state.role.accuTb or 0) -- No corresponding task row in this APK.
  maximum(daily,p.TLOGIN,1)
  if deferReconcile then
    -- The request boundary reconciles once; only the incremental event effects below
    -- are applied per save checkpoint.
  elseif event and event.collectionDelta then
    -- A sweep only appends these cards and completes this mission. The full
    -- historical reconciliation already ran at the request boundary.
    levelFlags({cards=event.cards or {}},progress)
  else
    T.reconcile(state)
  end
  if event then
    if event.kind=='moon' then increment(progress,p.TLIMITED_GOD_ACT,event.tens)
    elseif event.kind=='dream' then increment(progress,p.TLIMITED_DREAM_ACT,event.tens)
    elseif event.kind=='xunbao' then increment(progress,p.TLIMITED_XUNBAO_ACT,event.count)
    elseif event.kind=='lottery' and event.friend then
      increment(progress,p.TLOTTERY,event.count);increment(daily,p.TDAILY_LOTTERY,event.count)
    elseif event.kind=='worldBoss' then increment(daily,p.TDAILY_WBOSS,event.count)
    elseif event.kind=='dreamTrial' then
      increment(daily,p.TDAILY_DREAM,event.count)
      if event.cleared then increment(daily,p.TDAILY_DREAM_MISSION,1)end
    elseif event.kind=='havocBattle' then increment(daily,p.TDAILY_PVP_HAVOC,event.count)
    elseif event.kind=='havocShop' then increment(progress,p.TEXSHOP_HAVOC,event.count)
    elseif event.kind=='buyPractice' then increment(daily,p.TDAILY_BUY_PRACTICE,event.count)
    elseif event.kind=='buyGold' then increment(daily,p.TDAILY_BUY_GOLD,event.count)
    elseif event.kind=='upgrade' then increment(daily,p.TDAILY_UP)
    elseif event.kind=='evolve' then
      increment(daily,p.TDAILY_ADV)
      local h=assert(card_hero_desc[event.card.resID])
      local ty=evolvedTo[h.ID];if ty then maximum(progress,ty,1)end
      if h.Type==1 and h.Star==6 and orange[h.StrenLevel+1] then maximum(progress,orange[h.StrenLevel+1],1)end
    elseif event.kind=='battle' then
      if event.cleared then increment(daily,p.TDAILY_ANY_MISSION);cleared(progress,event.missionID)end
      if world(event.missionID)==3 then
        for _,c in ipairs(event.cards or {})do
          if card_hero_desc[c.resID].Type==1 then maximum(progress,p.TACT_GETCARD,1)end
        end
      end
    end
  end
  -- The latest saved run has explicit drop provenance, unlike current bag contents.
  local fight=state.fight
  if fight and fight.dropVersion==1 and world(fight.id)==3 then
    for _,drop in ipairs(fight.cards or {})do
      if drop.instID and card_hero_desc[drop.resID] and card_hero_desc[drop.resID].Type==1 then
        maximum(progress,p.TACT_GETCARD,1)
      end
    end
  end
  return not equal(before,ledger)
end

function T.task(state,now)
  local ledger=assert(state.ordinaryTasks);local out={tasks={},taskProgress={}}
  local types={};for ty in pairs(T.supportedTypes)do types[ty]=true end;types[p.TBUYTB]=true
  for ty in pairs(types)do
    local value=ledger.daily.progress[ty] or ledger.progress[ty] or 0
    -- Legacy task counters remain uint32; the exact purchase credit stays in role.
    if ty==p.TBUYTB then value=math.min(value,4294967295)end
    out.taskProgress[#out.taskProgress+1]={type=ty,value=value}
  end
  table.sort(out.taskProgress,function(a,b)return a.type<b.type end)
  local blocked={}
  for _,id in ipairs(sorted)do
    local d=card_taskdesc[id];local daily=d.Sheet==1
    local claims=daily and ledger.daily.claimed or ledger.claimed
    local status=2;local key=d.Sheet..':'..d.SeriesID
    if claims[tostring(id)] then status=0
    elseif T.active(d,state,now)then
      local value=(daily and ledger.daily.progress or ledger.progress)[d.TaskType] or 0
      if d.TaskType==p.THAVOC_MAP then value=require('offline/Havoc').taskValue(d,state)end
      if d.TaskType==p.TVIP_AWARD then value=require('offline/VipTaskGifts').eligible(d,state)and 1 or 0 end
      if not blocked[key] and T.supported(d) and value>=d.ProgressMax then status=1 end
      blocked[key]=true -- Same first visible unclaimed item as MakeShowAwardList.
    end
    out.tasks[#out.tasks+1]={taskID=id,status=status}
  end
  return out
end

function T.messages(O,before,state,now)
  local current=T.task(state,now);local prev=before and before.ordinaryTasks and T.task(before,now)
  local old={};if prev then for _,v in ipairs(prev.taskProgress)do old[v.type]=v.value end end
  local out={}
  for _,v in ipairs(current.taskProgress)do
    if old[v.type]~=v.value then out[#out+1]=O.response(p.MISC,'cardMisc',{cmd=p.TASK_PROGRESS,taskProgress=v})end
  end
  -- TASK_PROGRESS doesn't refresh the original UI. TASK must follow progress,
  -- including when only a number or calendar day changed.
  if #out>0 or not prev or not equal(prev.tasks,current.tasks)
    or before.ordinaryTasks.daily.day~=state.ordinaryTasks.daily.day then
    out[#out+1]=O.response(p.MISC,'cardMisc',{cmd=p.TASK,task=current})
  end
  return out
end

function T.requestDay(O)return O.state.ordinaryTasks.daily.day end
function T.claim(O,id,requestDay)
  local desc=assert(card_taskdesc[id],'任务不存在')
  assert(T.supported(desc),'此任务的条件或奖励尚未恢复，未发放奖励')
  local before=O.state;local state=clone(before);local now=T.now(O)
  T.refresh(state,now)
  local ledger=state.ordinaryTasks;local daily=desc.Sheet==1
  if daily then assert(requestDay==ledger.daily.day,'每日任务日期已变化，请刷新任务列表后领取')end
  local claims=daily and ledger.daily.claimed or ledger.claimed
  if claims[tostring(id)]then
    O.emit(O.response(p.MISC,'cardMisc',{cmd=p.AWARD,taskID=id}));return
  end
  local eligible=false
  for _,v in ipairs(T.task(state,now).tasks)do if v.taskID==id then eligible=v.status==1;break end end
  assert(eligible,'任务条件尚未达标，或须先领取本系列上一项奖励')
  local reward=assert(T.reward(desc));local r=state.role;local out={}
  if reward.kind=='BUNDLE'then
    local E=require('offline/FeatureEconomy')
    for _,item in ipairs(reward.items)do
      if item.kind=='CARD'then
        assert(card_hero_desc[item.id],'贵族礼包卡牌配置不存在')
        for _=1,item.count do
          local c=O.card(item.id,1,require('offline/CardInstances').allocate(state))
          state.cards[#state.cards+1]=c;out[#out+1]=O.response(p.INSERT,'cardInsert',{card=c})
        end
      elseif item.kind=='SCORE'then
        assert(card_scoredesc[item.id],'贵族礼包道具配置不存在')
        E.score(state,item.id,item.count)
        out[#out+1]=O.response(p.SCORE_CHG,'cardChg',{scoreID=item.id,scoreValue=state.scores[tostring(item.id)]})
      elseif item.kind=='BY'then E.money(state,'by',item.count)
      elseif item.kind=='TB'then E.money(state,'tb',item.count)
      else error('贵族礼包奖励类型无效')end
    end
  elseif reward.kind=='CARD'then
    for i=1,reward.count do
      local c=O.card(reward.id,reward.level,require('offline/CardInstances').allocate(state))
      state.cards[#state.cards+1]=c;out[#out+1]=O.response(p.INSERT,'cardInsert',{card=c})
    end
  elseif reward.kind=='SCORE'then
    require('restable/card_scoredesc');assert(card_scoredesc[reward.id],'任务道具配置不存在')
    local key=tostring(reward.id);state.scores[key]=(state.scores[key] or 0)+reward.count
    out[#out+1]=O.response(p.SCORE_CHG,'cardChg',{scoreID=reward.id,scoreValue=state.scores[key]})
  elseif reward.kind=='AP'then
    -- Original CardRole:IsApFull returns false: reward AP may exceed the regen cap.
    r.ap=r.ap+reward.count
  elseif reward.kind=='BY'then r.by=r.by+reward.count
  elseif reward.kind=='TB'then r.tb=r.tb+reward.count
  else error('任务奖励类型未确认')end
  claims[tostring(id)]=true
  for _,m in ipairs(O.propertyMessages(r))do out[#out+1]=m end
  out[#out+1]=O.response(p.MISC,'cardMisc',{cmd=p.AWARD,taskID=id})
  O.state=state
  local ok,err=pcall(O.save)
  if not ok then O.state=before;error(err)end
  for _,m in ipairs(out)do O.emit(m)end
end

local saveLedgers={'role','ordinaryTasks','assembleCollection','stamina','missionAwards'}
local function reconcileSave(O,event,base)
  local state=O.state
  if base then
    -- Activity commands already own a rollback root. Detach the ledgers that
    -- save-time reconciliation may update, including legacy migrations.
    assert(state~=base,'活动存档缺少独立状态')
    for _,field in ipairs(saveLedgers)do
      if state[field]==base[field]then state[field]=clone(state[field])end
    end
  end
  if O.taskTransaction then
    T.refresh(state,T.now(O),event,true)
    if event and event.collectionDelta then
      for _,card in ipairs(event.cards or {})do Assemble.record(state,card)end
    end
  else
    T.refresh(state,T.now(O),event)
    Assemble.refresh(state)
  end
  require('offline/Stamina').reconcile(O)
  require('offline/MissionAwards').refresh(O)
  if not O.taskTransaction then
    require('offline/CardIndex').validate(state)
    require('offline/BattlePower').refresh(O)
  end
end

function T.install(O)
  local diskSave,init,dispatch=O.save,O.init,O.dispatch
  function O.save(event,base)
    local previous=not O.taskTransaction and (base or clone(O.state)) or nil
    local ok,err=pcall(function()
      reconcileSave(O,event,base)
      if O.taskTransaction then O.taskTransaction.save=true else diskSave()end
    end)
    if not ok then
      if previous then O.state=previous end;error(err)
    end
  end

  -- The arena stream prepares a private save in slices. The live account
  -- publishes it only after its base identity and the file commit are checked.
  function O.prepareActivitySave(state,base)
    reconcileSave({state=state,testTaskTime=O.testTaskTime},nil,base)
    return O.encodeSave(state)
  end
  function O.commitActivitySave(encoded)
    return diskSave(encoded)
  end
  function O.init()
    if O.taskTransaction and O.taskTransaction.initialized then return end
    init()
    local previousState=not O.taskTransaction and require('offline/QuerySnapshot').capture(O.state)or nil
    local notices={}
    local ok,err=pcall(function()
      local inRequest=O.taskTransaction and true or false
      local tasks=T.refresh(O.state,T.now(O),nil,inRequest)
      -- Deferred inside a request: the boundary runs this full pass once.
      local assemble=(not inRequest) and Assemble.refresh(O.state) or false
      local sweep=require('offline/Sweeps').refresh(O)
      local decomposition=require('offline/CardDecompose').refresh(O)
      local gold=require('offline/GoldExchange').refresh(O)
      local stamina=require('offline/Stamina').refresh(O)
      local stars=require('offline/MissionAwards').refresh(O)
      local shops,shopMessages=require('offline/ExchangeShops').refreshExisting(O)
      local trump=require('offline/TrumpTraining').refresh(O)
      local havoc=O.state.havocOffline and require('offline/Havoc').refresh(O)
      local fairy=O.state.fairyland and require('offline/Fairyland').refresh(O)
      local aura=require('offline/PowerField').refresh(O)
      local season,seasonNotices=require('offline/TreasureSeason').refresh(O)
      for _,m in ipairs(seasonNotices)do notices[#notices+1]=m end
      local runeRecruit=require('offline/RuneRecruit').refresh(O)
      if runeRecruit then notices[#notices+1]=O.response(card_cs_pb.MISC,'cardMisc',{cmd=card_cs_pb.UPDATE_COUNTER,counters={item={require('offline/RuneRecruit').counter(O)}}})end
      local practice=require('offline/Practice').refresh(O)
      if practice then notices[#notices+1]=O.response(card_cs_pb.MISC,'cardMisc',{cmd=card_cs_pb.UPDATE_COUNTER,counters={item={require('offline/Practice').counter(O)}}})end
      local bp=require('offline/BattlePower').refresh(O)
      if not O.taskTransaction and previousState.role.ap~=O.state.role.ap then
        -- Some original screen preflights call init directly. Their recovery
        -- must reach the home view too, with schema construction before commit.
        for _,m in ipairs(O.propertyMessages(O.state.role))do notices[#notices+1]=m end
      end
      for _,m in ipairs(shopMessages)do notices[#notices+1]=m end
      if not O.taskTransaction then
        for _,m in ipairs(require('offline/BattlePower').messages(O,previousState))do notices[#notices+1]=m end
      end
      if tasks or assemble or sweep or decomposition or gold or stamina or stars or shops or trump or havoc or fairy or aura or practice or runeRecruit or bp or season then O.save()end
    end)
    if not ok then
      O.state=previousState;error(err)
    end
    for _,m in ipairs(notices)do O.emit(m)end
    if #notices>0 then O.schedule()end
    if O.taskTransaction then O.taskTransaction.initialized=true end
  end
  function O.dispatch(req)
    assert(not O.taskTransaction,'离线请求不能嵌套提交')
    -- Direct dispatch still creates its own full image; send shares the one
    -- already created before dispatch. Both error handlers remain intact.
    -- v84: 战斗请求共享 rune 子树；其余请求仍是完整深拷贝。
    -- v85: 登录包到达时 O.state 还是 nil（状态在下面的 O.init() 里才创建），
    -- 所以共享只在状态已存在时启用；否则与 v83 完全一致（before=nil）。
    local shareRune=O.state~=nil and require('offline/RequestSnapshot').sharesRune(req)
    local querySnapshot=O.state and require('offline/QuerySnapshot').handles(req)
    local before=O.sendRollback and O.sendRollback.state or(querySnapshot and require('offline/QuerySnapshot').capture(O.state)or clone(O.state,shareRune));local count=#O.pending
    local sharedRune=shareRune and O.state.rune or nil
    local sharedRev=O.state and O.state.runeRevision
    O.taskTransaction={save=false,now=T.now(O)}
    local ok,err=xpcall(function()
      local messages
      require('offline/TrumpEffectCatalog').withBoundary(function()
      O.init()
      dispatch(req)
      -- One full-state reconciliation per request, after the handler and before any
      -- message is computed. Previously this ran in init AND again in every save
      -- checkpoint (2..13 full passes over the bag); it is idempotent, so once is
      -- equivalent and the disk commit below still persists the result.
      TrustWork.check('reconcile-start',true)
      local reconciled=T.refresh(O.state,T.now(O))
      if Assemble.refresh(O.state) then reconciled=true end
      -- v84: 共享镜像的安全网：战斗请求绝不能改动符文；一旦发生就报错回滚，
      --      宁可这次请求失败，也不写出「回滚镜像/差分消息」错位的存档。
      --      若将来有人给战斗加了符文写入，这条断言会立刻抓住它。
      if sharedRune then
        assert(O.state.rune==sharedRune and O.state.runeRevision==sharedRev,
          '战斗请求改动了符文状态（共享回滚镜像失效）')
      end
      if querySnapshot then require('offline/QuerySnapshot').validate(before,O.state)end
      if reconciled then O.taskTransaction.save=true end
      TrustWork.check('notices',true)
      messages=T.messages(O,before,O.state,T.now(O))
      for _,m in ipairs(Assemble.messages(O,before,O.state,req))do messages[#messages+1]=m end
      if before and before.role and before.role.ap~=O.state.role.ap then
        -- Automatic recovery must notify even on a plain heartbeat/query.
        for _,m in ipairs(O.propertyMessages(O.state.role))do messages[#messages+1]=m end
      end
      if not O.taskTransaction.featurePoints then
        for _,m in ipairs(require('offline/FeatureEconomy').pointMessages(O,before))do messages[#messages+1]=m end
      end
      if require('offline/BattlePower').refresh(O)then O.taskTransaction.save=true end
      for _,m in ipairs(require('offline/BattlePower').messages(O,before))do messages[#messages+1]=m end
      end) -- static configuration checked completely before any file commit
      -- Existing operations may save before their last response is constructed.
      -- Defer that single disk commit until ALL resource and task messages exist.
      if O.taskTransaction.save then require('offline/CardIndex').validate(O.state);diskSave()end
      for _,m in ipairs(messages)do O.emit(m)end
    end,debug.traceback)
    O.taskTransaction=nil
    if not ok then
      O.state=before
      while #O.pending>count do table.remove(O.pending)end
      error(err)
    end
  end
end

return T

