-- Independent HAVOC round ledger. Never calls ordinary mission settlement/drops.
local H={version=1}
local T=require('offline/Tasks');local E=require('offline/FeatureEconomy')
local R=require('offline/HavocRules');local BS=require('offline/BattleSkills')
local p=card_cs_pb
require('restable/card_havoc_desc');require('restable/card_counter')
local maps={};local count=0
for _,d in pairs(card_havoc_desc)do
  maps[d.MapID]=maps[d.MapID]or {nodes={},name=d.Name,fight=d.FightID}
  maps[d.MapID].nodes[d.NodeID]=d;count=math.max(count,d.MapID)
end
H.maps=maps
local queryMarks=setmetatable({},{__mode='k'})
function H.limit()local c=assert(card_counter[p.COUNTER_HAVOC_TIMES]);assert(c.Type==1);return c.Limit end
-- Authorized policy: daily reset count unlimited. Backend/eligibility + client display
-- both read this single switch so they never diverge.
function H.unlimited()return require('offline/HavocRules').unlimitedReset end
local function initialInfo()
  return {max_map_id=1,cur_map_id=0,cur_node_id=1,dieinsts={},counter=H.limit(),max_open_map_id=1}
end
function H.refresh(O)
  local s=O.state;local now=math.floor(T.now(O));local l=s.havocOffline;local changed=false
  if not l then
    local legacy=s.havoc and T.clone(s.havoc)
    if not s.havoc then s.havoc=initialInfo()end
    local info=s.havoc
    -- A legacy save may carry counter >= limit (prior unlimited usage). It must be a
    -- valid count; whether it exceeds the current per-day numeric limit is NOT a
    -- reason to reject the account. Derive used from counter, clamped non-negative
    -- (an over-limit legacy counter simply means all allowance already spent).
    assert(E.uint(info.counter),'旧天宫重置次数无法核实，已保留原记录')
    l={version=H.version,round=1,revision=0,at=now,day=T.day(now),used=math.max(0,H.limit()-info.counter),
      opponents={},claims={},wins={},completed={},legacy=legacy,started=now,battles=0}
    if legacy then l.equipmentSeedAnchor=require('offline/HavocEquipmentRules').legacySeedAnchor end
    s.havocOffline=l;changed=true
  end
  local h=s.havoc
  -- Structure validity is SEPARATE from operation permission. `used` may legally be
  -- any non-negative integer (a prior finite-limit or unlimited build can have
  -- used=2,10,...). It must be a valid count (reject negatives / non-integers /
  -- non-numbers), but it must NOT decide whether the account can log in. The daily
  -- per-operation cap is enforced at reset time, not here.
  assert(l.version==H.version and E.uint(l.round)and l.round>0 and E.uint(l.revision)
    and E.uint(l.at)and E.uint(l.day)and E.uint(l.used)
    and type(l.opponents)=='table'and type(l.claims)=='table'and type(l.wins)=='table'
    and type(l.completed)=='table','大闹天宫存档无效，未重置')
  assert(h and E.uint(h.max_map_id)and h.max_map_id<=count+1 and E.uint(h.max_open_map_id)
    and h.max_open_map_id<=count and E.uint(h.cur_map_id)and h.cur_map_id<=count
    and E.uint(h.cur_node_id)and h.cur_node_id<=31 and type(h.dieinsts)=='table','大闹天宫进度无效')
  local seen={};for _,id in ipairs(h.dieinsts)do assert(E.uint(id)and id>0 and not seen[id],'阵亡记录无效');seen[id]=true end
  assert(#h.dieinsts<=p.HAVOC_DIE_NUM,'阵亡名单超过原规则上限')
  now=math.max(now,l.at)
  -- The reset-count statistic follows its original daily cycle. Under unlimited
  -- reset this is a real accumulated count (not used to grant allowance), so the
  -- day-roll simply starts a fresh count for the next cycle.
  if T.day(now)>l.day then l.day=T.day(now);l.used=0;h.counter=H.limit();changed=true end
  if now>l.at then l.at=now end
  return changed
end
function H.gate(O)assert(O.state.role.level>=p.HAVOC_ROLE_LV,'大闹天宫需要玩家40级')end
function H.info(O)
  -- Login is a read-only projection. Persist a new ledger in the first HAVOC
  -- transaction, never leave unsaved fields behind merely by requesting info.
  -- `counter` is the remaining finite budget; under unlimited reset it carries a
  -- non-negative constant (client shows "不限次数" from H.unlimited()), never -1.
  local info=T.clone(O.state.havoc or initialInfo())
  if O.state.havocOffline then
    local used=O.state.havocOffline.used
    info.counter=H.unlimited() and H.limit() or math.max(0,H.limit()-used)
  end
  if info.max_map_id==0 then info.max_map_id=1 end
  if info.cur_node_id==0 then info.cur_node_id=1 end
  return info
end
function H.counter(O)
  local used=O.state.havocOffline.used
  -- Under unlimited reset, report a max >= used so the client's derived "left"
  -- (max-val) stays non-negative and no -1/negative ever crosses the wire; the
  -- actual "不限次数" message comes from H.unlimited() on the client.
  local max=H.limit()
  if H.unlimited() and max<used then max=used end
  return {ID=p.COUNTER_HAVOC_TIMES,val=used,max=max}
end
function H.messages(O)return {O.response(p.MISC,'cardMisc',{cmd=p.UPDATE_COUNTER,counters={item={H.counter(O)}}})}end
local function key(map,node)return map..':'..node end
function H.select(O,map,node)
  H.gate(O);local h=H.info(O)
  assert(E.uint(map)and maps[map]and map<=h.max_map_id and map<=h.max_open_map_id,'天宫地图尚未开放')
  assert(h.cur_map_id==0 or h.cur_map_id==map,'本轮只能选择一张地图；请先结束并重置')
  local expected=h.cur_map_id==0 and 1 or h.cur_node_id
  assert(E.uint(node)and node==expected and node<=#maps[map].nodes*2,'天宫节点无效或本地图已完成')
  return O.state.havoc,O.state.havocOffline
end
function H.match(O,map,node)
  local h,l=H.select(O,map,node);assert(node%2==1,'请先领取上一关奖励')
  assert(#h.dieinsts<p.HAVOC_DIE_NUM,'本轮阵亡名额已用完，请重置')
  local k=key(map,node);local team=l.opponents[k]
  if not team then
    assert(not(l.legacy and l.legacy.cur_map_id~=0),'旧天宫缺少已匹配对手快照，请使用原重置入口；旧进度与积分保留')
    team=R.enemy(map,node,(l.started+l.round*104729+map*7919+node*131)%2147483646+1)
    l.opponents[k]=team
  end
  assert(team.version==R.version and team.map==map and team.node==node and #team.cards==R.enemyCount,'对手快照不完整')
  local ids,pos={},{}
  for _,c in ipairs(team.cards)do
    assert(c.identity and not ids[c.identity]and not pos[c.pos]and c.pos>=1 and c.pos<=6
      and card_hero_desc[c.resid]and card_active_skill_desc[c.skill]and card_active_skill_desc[c.ulti]
      and E.uint(c.hp)and c.hp<=c.maxhp and c.maxhp>0 and c.atk>0,'对手身份或生命快照无效')
    ids[c.identity]=true;pos[c.pos]=true
  end
  return team
end
function H.teamInfo(team)
  local r={name=team.name,level=team.level,def_bp=0,buddys={},maxhps={},apcost=p.HAVOC_COST_AP}
  for i,c in ipairs(team.cards)do
    r.buddys[i]={resID=c.resid,level=c.level,hp=c.hp,atk=c.atk,ultiSkillLv=1,
      leaderSkillID=c.leaderSkillID or 0,collectionStage=0,collectionFlag=0,armLvupList={},fofaLevel=0}
    r.maxhps[i]=c.maxhp;r.def_bp=r.def_bp+c.atk+math.floor(c.maxhp/10)
  end;return r
end
function H.context(O,b)
  local l=O.state.havocOffline
  assert(b.havocRound==l.round and b.havocRevision==l.revision,'天宫进度已变化，请重新操作')
end
function H.query(O,req)
  H.gate(O);local q=req.msg2s.havoc;local payload={cmd=q.cmd}
  local changed=q.cmd==p.HAVOC_GET_MATCH_TEAM and not O.state.havocOffline.opponents[key(q.team.mapid,q.team.nodeid)]
  if q.cmd==p.HAVOC_GET_INFO then payload.info=H.info(O)
  else payload.team=H.teamInfo(H.match(O,q.team.mapid,q.team.nodeid))end
  local msg=O.response(p.HAVOC,'havoc',payload)
  queryMarks[msg]={round=O.state.havocOffline.round,revision=O.state.havocOffline.revision,
    map=q.team.mapid,node=q.team.nodeid}
  local messages=H.messages(O);if changed then O.save()end;for _,m in ipairs(messages)do O.emit(m)end;O.emit(msg)
end
function H.accept(msg,consumer)
  if msg.eno~=0 then return true end
  -- Consume the matching pending operation even when a later daily refresh
  -- has made its presentation stale. Stale replies must not lock the next click.
  if not E.accept(msg,consumer)then return false end
  local snapshot
  if msg.msg2c.type==p.PK and msg.msg2c.pk.type==p.PK_HAVOC then snapshot=msg.msg2c.pk.havoc.info
  elseif msg.msg2c.type==p.HAVOC then
    local q=msg.msg2c.havoc
    if q.cmd==p.HAVOC_AWARD then snapshot=q.awd.info
    elseif q.cmd~=p.HAVOC_GET_MATCH_TEAM then snapshot=q.info end
  end
  if snapshot then
    local h=H.info(Offline)
    for _,field in ipairs({'cur_map_id','cur_node_id','max_map_id','counter','max_open_map_id'})do
      if snapshot[field]~=h[field]then return false end
    end
    if #snapshot.dieinsts~=#h.dieinsts then return false end
    for i,id in ipairs(snapshot.dieinsts)do if id~=h.dieinsts[i]then return false end end
  end
  local m=queryMarks[msg];if not m then return true end
  local l=Offline.state.havocOffline
  if not l or l.round~=m.round or l.revision~=m.revision then return false end
  if msg.msg2c.havoc.cmd==p.HAVOC_GET_MATCH_TEAM and SkyMap then
    return SkyMap:getCurrMapID()==m.map and SkyMap:getCurrNodeID()==m.node
  end
  return true
end
function H.formation(O,q)
  require('offline/DeploymentUnique').validate(O,q.cardArray.members)
  local ids,places,buddy=require('offline/BattleFormation').requestMembers(q)
  assert(not buddy,'天宫阵容不使用好友助战占位')
  local dead={};for _,id in ipairs(O.state.havoc.dieinsts)do dead[id]=true end
  local allies={};local members={};local bonus=require('offline/Assemble').total(O.state)
  for id,pos in pairs(ids)do
    assert(not dead[id],'本轮已阵亡卡牌不能再次上场')
    local c=assert(O.find(id),'参战卡牌不在背包，不能使用仓库或已消耗实例')
    local h=assert(card_hero_desc[c.resID]);assert(h.Type==1 or h.Type==2,'此卡牌类型不能参加天宫战斗')
    local fofaProfile=require('offline/FofaProfiles').snapshot(O.state,c)
    local f=require('offline/Fofa').snapshot(O.state,c,fofaProfile);require('offline/Fofa').validateSnapshot(c,f)
    local equipment=require('offline/Equipment').snapshot(O.state,c)
    require('offline/Equipment').validate(equipment,c)
    local trumpEffects=require('offline/TrumpProfiles').snapshot(O.state,c)
    require('offline/TrumpProfiles').ensure(trumpEffects,c)
    local maxhp=c.hp+bonus.hp+f.hp+equipment.hp;local atk=c.atk+bonus.atk+f.atk+equipment.atk
    allies[#allies+1]={instID=id,camp=0,pos=pos,resid=c.resID,hp=maxhp,maxhp=maxhp,atk=atk,
      talents=require('offline/CardTalents').snapshot(c),
      fofaEffects=fofaProfile,practiceSnapshot=require('offline/PracticeCombat').snapshot(O.state,c),
      skill=f.skill,ulti=f.ulti,training=T.clone(f),equipment=equipment,base=T.clone(c),trumpEffects=trumpEffects,
      skillLevel=c.ultiSkillLv or 1}
    members[#members+1]={instID=id,arrayPos=pos}
  end
  assert(#allies>0 and #allies<=R.playerCount and #allies<=p.HAVOC_DIE_NUM-#O.state.havoc.dieinsts,'参战人数超过剩余阵亡名额')
  assert(ids[q.cardArray.leaderInst],'请设置合法天宫队长')
  require('offline/Inventory').teamCost(O.state,members)
  table.sort(allies,function(a,b)return a.pos<b.pos end)
  return allies,members
end
function H.battle(O,req,b)
  H.context(O,b);local q=req.msg2s.pk;assert(q.type==p.PK_HAVOC,'战斗类型无效')
  local h,l=H.select(O,q.havoc.mapid,q.havoc.nodeid)
  local map,node=q.havoc.mapid,q.havoc.nodeid;assert(node%2==1,'此节点待领奖或已结算')
  assert(O.state.role.ap>=p.HAVOC_COST_AP,'体力不足')
  local opponent=assert(l.opponents[key(map,node)],'请先通过原入口获取对手')
  H.match(O,map,node)
  local allies,members=H.formation(O,q);local enemies=T.clone(opponent.cards)
  -- Original PVP clears the boss-position list; monster image size is unrelated.
  for _,enemy in ipairs(enemies)do enemy.boss=false;enemy.prof=card_hero_desc[enemy.resid].Prof end
  assert(#BS.alive(enemies)>0,'旧节点敌人已全灭但缺少胜利记录，不能重复结算')
  local result={type=p.PK_HAVOC,winnerCamp=p.CAMP_ENEMY,rounds={},hurtOutput={self=0,enemy=0},star=0,
    array={selfArray={},enemyArray={}}}
  local rng={seed=(opponent.seed+l.battles*7919)%2147483646+1}
  local rand=function(n)return R.random(rng,n)end
  local effects=require('offline/TrumpEffects')
  local auraCards={};for _,u in ipairs(allies)do auraCards[#auraCards+1]=u.base end
  local powerField=require('offline/PowerFieldCombat').snapshot(auraCards,q.cardArray.leaderInst,0)
  local trumpBattle={version=1,round=0,units={},teamGroupVersion=1,practiceVersion=1,normalTargetVersion=require('offline/NormalTargets').version,
    settlementVersion=require('offline/BattleSettlement').version,
    powerField=powerField,powerFieldStatic={},
    talentBattle=require('offline/CardTalents').newBattle(rng.seed,l.battles)}
  require('offline/BattleSettlement').mark(trumpBattle)
  local context=effects.open(allies,enemies,trumpBattle,p,rand,{stage=node,pvp=true,first=true,talentBattle=trumpBattle.talentBattle,powerField=powerField,powerFieldStatic=trumpBattle.powerFieldStatic})
  local function initial(units)
    local by,out={},{}
    for _,v in ipairs(effects.initial(units))do by[v.arrayPos]=v end
    for _,c in ipairs(units)do out[#out+1]=assert(by[c.pos])end
    return out
  end
  local Formation=require('offline/BattleFormation')
  result.array.selfArray=Formation.presentArray(initial(allies))
  result.array.enemyArray=Formation.presentArray(initial(enemies))
  for round=1,R.roundLimit do
    if #BS.alive(allies)==0 or #BS.alive(enemies)==0 then break end
    local actions={}
    local function append(action)
      if not action then return end
      actions[#actions+1]=action
      for _,target in ipairs(action.targets)do for _,effect in ipairs(target.effects)do
        local amount
        if effect.type==p.HURT or effect.type==p.HURT_CRIT then amount=effect.val
        elseif effect.type==p.AUTOHEAL and effect.val<0 then amount=-effect.val end
        if amount then
          -- Auxiliary damage may originate at third-camp (2,1). Attribute it
          -- by the damaged camp, keeping original ordinary-hit totals intact.
          local k=target.camp==1 and 'self'or 'enemy'
          result.hurtOutput[k]=result.hurtOutput[k]+amount
        end
      end end
    end
    local function appendAll(list)for _,action in ipairs(list or {})do append(action)end end
    appendAll(effects.beginRound(context))
    for camp=0,1 do
      local own=camp==0 and allies or enemies;local foe=camp==0 and enemies or allies
      for _,a in ipairs(own)do
        local action,extra=effects.perform(context,a,own,foe,round,card_active_skill_desc)
        append(action);appendAll(extra)
      end
    end
    appendAll(effects.endRound(context))
    if #actions==0 then append(effects.idle(context))end
    if #actions>0 then result.rounds[#result.rounds+1]={actions=actions}end
  end
  -- Original activity rules: 30-round mutual survival clears the gate at the
  -- price of ALL remaining combatants. The client overlay reconciles final HP.
  local timeout=#BS.alive(allies)>0 and #BS.alive(enemies)>0
  if timeout then for _,group in ipairs({allies,enemies})do for _,c in ipairs(group)do c.hp=0 end end end
  local win=#BS.alive(enemies)==0
  h.cur_map_id=map;h.cur_node_id=node+(win and 1 or 0)
  for i,c in ipairs(allies)do
    result.array.selfArray[i].lefthp=c.hp
    if c.hp==0 then h.dieinsts[#h.dieinsts+1]=c.instID end
  end
  for i,c in ipairs(enemies)do opponent.cards[i].hp=c.hp;result.array.enemyArray[i].lefthp=c.hp end
  if win then
    require('offline/Stamina').consume(O,p.HAVOC_COST_AP)
    l.wins[key(map,node)]={serial=b.serial,cost=p.HAVOC_COST_AP,timeout=timeout,at=l.at}
    result.winnerCamp=p.CAMP_SELF;result.star=1
  end
  l.battles=l.battles+1;l.revision=l.revision+1
  l.lastBattle={serial=b.serial,map=map,node=node,team=members,leader=q.cardArray.leaderInst,
    allies=T.clone(allies),enemies=T.clone(enemies),seed=rng.seed,timeout=timeout,winner=result.winnerCamp,
    trumpBattle=trumpBattle}
  result.havoc={info=H.info(O),team=H.teamInfo(opponent)}
  return {type=p.PK,field='pk',payload=result,event={kind='havocBattle',count=1},messages=H.messages(O)}
end
function H.reward(O,map,node,b,batch)
  local l=O.state.havocOffline;local k=key(map,node)
  local multiplier=R.rewardMultiplier
  assert(node%2==0 and l.wins[key(map,node-1)]and not l.claims[k],'尚未攻克此关或奖励已领取')
  local d=assert(maps[map].nodes[math.ceil(node/2)])
  assert(E.uint(d.Xp)and E.uint(d.By)and E.uint(d.Points),'节点奖励配置无效')
  local equipment=require('offline/HavocEquipment').grant(O,map,node,b)
  local extra,used=require('offline/HavocExtras').grant(O,map,node,b,batch)
  for _,v in ipairs(extra)do equipment[#equipment+1]=v end
  -- Fixed flying stone per box, granted only on actual box claim / sweep (no RNG).
  local lootIndex=require('offline/HavocExtraIndex').maps[map]
  local flying=(lootIndex and lootIndex.flyingStone or 0)*multiplier
  if flying and flying>0 then
    require('restable/card_scoredesc');assert(card_scoredesc[61260000],'飞升石配置不存在')
    E.score(O.state,61260000,flying)
    equipment[#equipment+1]={type=card_cs_pb.AWARD_SCORE,id=61260000,value=flying}
  end
  local by,points,xp=d.By*multiplier,d.Points*multiplier,d.Xp*multiplier
  E.money(O.state,'by',by);E.point(O.state,p.POINTS_HAVOC,points)
  if xp>0 then require('offline/RoleProgression').add(O.state.role,xp,O.state)end
  l.claims[k]={serial=b.serial,By=by,Point=points,Xp=xp}
  local h=O.state.havoc;h.cur_map_id=map;h.cur_node_id=node+1
  if node==#maps[map].nodes*2 then
    l.completed[tostring(map)]=true
    h.max_map_id=math.max(h.max_map_id,map+1)
    h.max_open_map_id=math.max(h.max_open_map_id,math.min(count,map+1))
  end
  return {Xp=xp,By=by,Point=points,secrts=equipment,info=H.info(O),randAwd={exp=0,by=0,tb=0}},used
end
function H.cleared(s,map)
  if require('offline/BeginnerAccess').enabled(s)then
    return s.havocOffline and s.havocOffline.completed[tostring(map)]==true or false
  end
  return s.havocOffline and s.havocOffline.completed[tostring(map)]or s.havoc and s.havoc.max_map_id>map or false
end
function H.taskValue(d,s)
  local name=d.AwardDesc:match('^通关大闹天宫%-(.+)$')
  for map,m in pairs(maps)do if m.name==name then return H.cleared(s,map)and 1 or 0 end end
  return 0
end
function H.execute(O,req)
  if H.refresh(O)then O.save()end
  if req.msg2s.type==p.HAVOC then
    local cmd=req.msg2s.havoc.cmd
    if cmd==p.HAVOC_GET_INFO or cmd==p.HAVOC_GET_MATCH_TEAM then H.query(O,req);return end
  end
  E.run(O,req,function(b)
    H.gate(O);H.context(O,b)
    if req.msg2s.type==p.PK then return H.battle(O,req,b)end
    local q=req.msg2s.havoc;local h,l=O.state.havoc,O.state.havocOffline;local payload={cmd=q.cmd};local rewardBatch
    if q.cmd==p.HAVOC_AWARD then
      H.select(O,h.cur_map_id,q.awd.nodeid);payload.awd,rewardBatch=H.reward(O,h.cur_map_id,q.awd.nodeid,b)
    elseif q.cmd==p.HAVOC_RESET then
      assert(h.cur_map_id~=0,'尚未开始本轮挑战')
      if not H.unlimited() then assert(l.used<H.limit(),'今日重置次数已用完')end
      -- Archive the just-finished round for nothing: keep only a bounded marker,
      -- then immediately prune all old-round detail (the round that just ended is
      -- no longer needed). The new current round is the only round with detail.
      l.archive=l.archive or {};l.archive[tostring(l.round)]={claims=l.claims,wins=l.wins,legacy=l.legacy,dieinsts=T.clone(h.dieinsts)}
      l.used=l.used+1;l.round=l.round+1;l.opponents={};l.claims={};l.wins={};l.legacy=nil;l.lastBattle=nil
      h.cur_map_id=0;h.cur_node_id=1;h.dieinsts={};h.counter=H.unlimited() and H.limit() or math.max(0,H.limit()-l.used)
      -- Centralized old-round pruning: drop the just-ended round's detail and all
      -- older rounds' detail, pruning the equipment/card-reward receipts too, in
      -- the SAME transaction as the reset (rolls back together on failure).
      require('offline/HavocHistory').prune(Offline.state,l.round)
      payload.info=H.info(O)
    elseif q.cmd==p.HAVOC_SWEEP then
      local map=q.sweep.mapid;local node=h.cur_map_id==0 and 1 or h.cur_node_id
      H.select(O,map,node);assert(H.cleared(O.state,map),'请先手动完整通关此地图，才能扫荡')
      assert(#h.dieinsts==0,'本轮已有阵亡卡牌，不能扫荡')
      assert(not(l.legacy and l.legacy.cur_map_id~=0),'旧轮次缺少可靠节点领奖记录，请先重置后扫荡')
      local cost=0;local finish=#maps[map].nodes*2
      for n=node,finish do if n%2==1 then cost=cost+p.HAVOC_COST_AP end end
      assert(O.state.role.ap>=cost,'扫荡体力不足')
      require('offline/Stamina').consume(O,cost);payload.awds={}
      local boxes={};for n=node,finish do if n%2==0 then boxes[#boxes+1]=n end end
      rewardBatch=require('offline/HavocExtras').plan(O,map,boxes,b)
      for n=node,finish do
        if n%2==1 then assert(not l.wins[key(map,n)],'节点已结算');l.wins[key(map,n)]={serial=b.serial,cost=p.HAVOC_COST_AP,sweep=true}
        else payload.awds[#payload.awds+1]=H.reward(O,map,n,b,rewardBatch)end
      end
      payload.info=H.info(O)
    else error('此大闹天宫请求尚未支持')end
    l.revision=l.revision+1
    return {type=p.HAVOC,field='havoc',payload=payload,messages=H.messages(O),event={collectionDelta=true,cards=rewardBatch and rewardBatch.added or {}}}
  end)
end
function H.release()
  if SkyMap then SkyMap.bIsWaitRsp=false end
  if Fightsystem then Fightsystem.bSendFightMsg=false end
  if FightArrayLogic then FightArrayLogic.bClickFight=false end
  if SkyAutoFightUI and SkyAutoFightUI.updateLoadingState then SkyAutoFightUI:updateLoadingState(false)end
  if downToolBar and downToolBar.setButtonEnabled and downUITag then downToolBar:setButtonEnabled(downUITag.tag_startfight,true)end
end
function H.submit(O,req)
  E.attach(O,req)
  local ok=O.send(req);if ok==false then H.release();return false end;return true
end
function H.finishVisual(FS,initial)
  -- Resolve original 30-round mutual-death rule and final protocol HP by
  -- camp+position. No new skill/action IDs or altered skill coefficients.
  for camp,units in pairs({[0]=FS.pvpMsgResult.array.selfArray,[1]=FS.pvpMsgResult.array.enemyArray})do
    for _,c in ipairs(units)do
      local hp=initial and c.hp or c.lefthp
      if FS.UpdateDeadInfo then FS.UpdateDeadInfo(camp,c.arrayPos,hp<=0)end
      if FS.InitOneCardHP then FS.InitOneCardHP(camp,c.arrayPos,hp,c.maxhp)end
      if hp<=0 and FS.GetCardNodeByTag then
        local node=FS:GetCardNodeByTag(camp,c.arrayPos);if node then node:setVisible(false)end
      end
    end
  end
end
local formationStatic=H.formation
function H.formation(...)return require('offline/TrumpEffectCatalog').withStatic(formationStatic,...)end
return H
