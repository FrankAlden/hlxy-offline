local TrustWork=require('offline/TrustWork')
-- Identity is always CardInst.instID. Only positions can change inside a run.
local F={version=1}
function F.recoversBetweenWaves(id)
  local kind=require('offline/MissionCatalog').parts(id)
  return kind==1 or kind==2
end
-- Fight-result `resid` is a presentation key in the old client, not the saved
-- CardInst identity.  The engine has a complete animated actor only for the
-- original Bull row.  Keep the independent 120-level card/snapshot/stats and
-- project only that wire-side visual key to the proven native actor.
-- Restored forms now have explicit checked presentation nodes. Keep the true
-- 21615100 key on the wire so the new level-120 Bull artwork is selected;
-- saved identity, stats and snapshots remain unchanged as before.
function F.visualResID(id)return id end
function F.presentArray(units)
  for _,unit in ipairs(units or{})do unit.resid=F.visualResID(unit.resid)end
  return units
end
function F.presentResult(result,state)
  local array=result and result.array
  if array then F.presentArray(array.selfArray);F.presentArray(array.enemyArray)end
  return result
end
local function integer(n)return type(n)=='number'and n%1==0 and n>=0 and n<=4294967295 end
local function position(n)return integer(n)and n>=1 and n<=6 end
local function clone(t)return require('offline/Tasks').clone(t)end

function F.requestMembers(req)
  local map,places={},{};local buddy
  for _,m in ipairs(req.cardArray.members)do
    assert(integer(m.instID)and m.instID>0 and position(m.arrayPos),'参战实例或站位无效')
    assert(not map[m.instID]and not places[m.arrayPos],'参战实例或站位重复')
    map[m.instID]=m.arrayPos;places[m.arrayPos]=m.instID
    if m.instID==card_cs_pb.FIGHT_BUDDY then buddy=m.arrayPos end
  end
  return map,places,buddy
end

function F.validateReplay(run,req)
  if #req.cardArray.members==0 then return end
  local saved=run.requests and run.requests[tostring(req.fightCount)]
  assert(saved and saved==require('offline/Challenges').fingerprint(req),
    '已结算波次的阵型请求无法核实，不能修改或重算；请继续下一波或重新挑战')
end

function F.prepare(O,run,req,stage)
  require('offline/DeploymentUnique').validate(O,req.cardArray.members)
  local requested,places,buddy=F.requestMembers(req)
  -- A newly allocated run owns no trustworthy formation yet.  In particular,
  -- delayed-entry activities start at wave 3 and an aborted older attempt may
  -- still leave a formation table in the rolled-back save.  The explicit flag
  -- makes the new challenge authoritative instead of reusing that snapshot.
  local first=run.worldBoss~=nil or run.freshFormation==true or run.eliteVersion~=nil
    or stage==require('offline/Fairyland').first(run.id)
  if first then
    run.formation={};run.practiceVersion=1;run.buddyPos=buddy
    run.talentBattle=require('offline/CardTalents').newBattle(O.state.seed,run.serial)
    local cards={};for _,m in ipairs(O.state.team)do cards[#cards+1]=clone(assert(O.find(m.instID)))end
    run.powerField=require('offline/PowerFieldCombat').snapshot(cards,O.state.leader,0);run.powerFieldStatic={}
    for _,m in ipairs(O.state.team)do
      TrustWork.check('snapshot',true)
      local c=clone(assert(O.find(m.instID)))
      local fofa=require('offline/FofaProfiles').snapshot(O.state,c)
      -- Store only protocol identity fields and source instID from the card we
      -- just resolved.  UI/protobuf member objects may carry stale or hidden
      -- fields after a remove-and-reselect operation.
      local member={instID=c.instID,arrayPos=m.arrayPos,gid=clone(m.gid or O.state.role.gid)}
      run.formation[#run.formation+1]={member=member,card=c,training=require('offline/Fofa').snapshot(O.state,c,fofa),
        talents=require('offline/CardTalents').snapshot(c),
        equipment=require('offline/Equipment').snapshot(O.state,c),
        trumpEffects=require('offline/TrumpProfiles').snapshot(O.state,c),
        fofaEffects=fofa,practiceSnapshot=require('offline/PracticeCombat').snapshot(O.state,c)}
    end
    run.freshFormation=nil
  end
  assert(type(run.formation)=='table'and #run.formation>0,
    '旧战斗缺少参战卡牌属性快照，无法安全续战；请返回重新挑战，已结算奖励不变')
  local bonus=run.assembleBonus
  assert(bonus and integer(bonus.hp)and integer(bonus.atk),'旧战斗缺少本场加成快照，不能猜测续战属性')
  local ids,oldPositions,prepared={},{},{}
  for _,entry in ipairs(run.formation)do TrustWork.check('snapshot-validate',true)
    local m,c=entry.member,entry.card
    assert(m and c,'参战快照缺少成员或卡牌')
    assert(integer(c.instID)and c.instID>0,'参战卡牌实例无效')
    assert(c.instID~=card_cs_pb.FIGHT_BUDDY,'助战不能写入主卡快照')
    assert(m.instID==c.instID,'参战成员与卡牌实例不一致')
    assert(position(m.arrayPos),'参战站位无效')
    assert(not ids[c.instID]and not oldPositions[m.arrayPos],'参战快照实例或站位重复')
    ids[c.instID]=entry;oldPositions[m.arrayPos]=c.instID
    local h=assert(card_hero_desc[c.resID],'参战配置不存在')
    if run.practiceVersion then
      assert(run.practiceVersion==1,'神通战斗版本无效');require('offline/PracticeCombat').validate(entry.practiceSnapshot,c)
    else assert(not entry.practiceSnapshot,'旧挑战不能追加神通快照')end
    if run.talentBattle then
      require('offline/CardTalents').validate(entry.talents,c)
    else assert(not entry.talents,'旧挑战包含无法核实的天赋快照')end
    assert(integer(c.hp)and c.hp>0 and integer(c.atk),'参战基础属性快照无效')
    -- New runs freeze training once by instID. Legacy runs keep their exact
    -- saved values and original skill IDs; never apply current training mid-run.
    local training=entry.training
    if training then require('offline/Fofa').validateSnapshot(c,training)end
    local equipment=entry.equipment
    if equipment then require('offline/Equipment').validate(equipment,c)end
    -- A pre-v33 visit has no profile. Never attach current Trump effects
    -- to an already-started fight or change a committed replay's semantics.
    if entry.fofaEffects then prepared[c.instID]=require('offline/FofaProfiles').prepare(entry.fofaEffects,c)end
    if entry.trumpEffects then require('offline/TrumpProfiles').ensure(entry.trumpEffects,c)end
    -- Legacy live runs without an equipment snapshot retain their old values.
    local maxhp=c.hp+bonus.hp+(training and training.hp or 0)+(equipment and equipment.hp or 0)
    local atk=c.atk+bonus.atk+(training and training.atk or 0)+(equipment and equipment.atk or 0)
    local skill=training and training.skill or h.NormalSkillID
    local ulti=training and training.ulti or h.UltiSkillID
    if not entry.combat then entry.combat={maxhp=maxhp,atk=atk,skill=skill,ulti=ulti}end
    local combat=entry.combat
    assert(integer(combat.maxhp)and combat.maxhp==maxhp and combat.maxhp>0 and combat.atk==atk
      and combat.skill==skill and combat.ulti==ulti,'本场战斗属性快照无效')
    if not first then
      local hp=run.hp[tostring(c.instID)]
      local groups=run.trumpBattle and run.trumpBattle.groupBonuses
      local extra=groups and groups[c.instID]and groups[c.instID].hp or 0
      local fx=run.trumpBattle and run.trumpBattle.units['i:'..c.instID]
      extra=extra+(fx and fx.fofaExtra or 0)
      local aura=run.powerFieldStatic and run.powerFieldStatic['0:'..c.instID];extra=extra+(aura and aura.hpBonus or 0)
      assert(integer(hp)and hp<=combat.maxhp+extra,'旧战斗缺少可靠剩余生命，不能补满或复活续战')
    end
  end
  if #req.cardArray.members>0 then
    local count=0
    for id,pos in pairs(requested)do if id~=card_cs_pb.FIGHT_BUDDY then
      assert(ids[id],'下一波不能增加或替换本场参战卡牌');count=count+1
    end end
    -- ConfigTeamData keeps dead cards (HasCard remains 1); its changed-array
    -- request is a COMPLETE snapshot. Empty members means no position change.
    assert(count==#run.formation,'阵型快照缺少参战实例（死亡卡仍须保留）')
    -- The old client can retain a previous leaderInst after the max-preset
    -- migration even though its complete member list is current. O.setTeam has
    -- already normalized first-wave leadership to a listed member; continued
    -- waves use the frozen leader-dependent snapshots. Do not reject an
    -- otherwise exact roster merely because this redundant UI field is stale.
    for id,entry in pairs(ids)do entry.member.arrayPos=requested[id]end
    run.buddyPos=buddy -- Reserved placeholder only; this adapter grants no buddy unit.
  end
  run.formationVersion=F.version
  run.requests=run.requests or {}
  run.requests[tostring(stage)]=require('offline/Challenges').fingerprint(req)
  table.sort(run.formation,function(a,b)return a.member.arrayPos<b.member.arrayPos end)
  -- Persist a changed main-team layout only if it is still this exact roster.
  -- A separately selected newer team must never be silently overwritten.
  local same=#O.state.team==#run.formation
  for _,m in ipairs(O.state.team)do if not ids[m.instID]then same=false end end
  if same and not run.tower then for _,m in ipairs(O.state.team)do m.arrayPos=ids[m.instID].member.arrayPos end end
  return run.formation,prepared
end

local function client(FS)
  return Offline and Offline.state and FS.isCommonPVE and FS.isCommonPVE()
    and not(FS.isVedio and FS.isVedio()) and FS.msg_cardFightResult
    and card_pworld_desc[FS.msg_cardFightResult.missionID]
end
function F.clientHealth(FS,after)
  if not client(FS)then return end
  for _,unit in ipairs(FS.msg_cardFightResult.array.selfArray)do
    local pos=unit.arrayPos;local hp=after and unit.lefthp or unit.hp
    local desc=FS.attackCard and FS.attackCard[pos]
    if desc then desc.resid=unit.resid;desc.hp=hp;desc.maxHp=unit.maxhp end
    if FS.UpdateDeadInfo and FS.AttCamp~=nil then FS.UpdateDeadInfo(FS.AttCamp,pos,hp<=0)end
    if FS.Layer_Card and FS.GetCardNodeByTag then
      local node=FS:GetCardNodeByTag(FS.AttCamp,pos)
      if node then
        node:setVisible(hp>0)
        if FS.InitOneCardHP then FS.InitOneCardHP(FS.AttCamp,pos,hp,unit.maxhp)end
      end
    end
  end
end
function F.installSystem(FS)
  local pre,init,def=FS.PreAttCardData,FS.InitCardHp,FS.DefCardOccur
  FS.PreAttCardData=function(...)local out=pre(...);F.clientHealth(FS,false);return out end
  FS.InitCardHp=function(camp,...)
    local out=init(camp,...);if camp==FS.AttCamp then F.clientHealth(FS,false)end;return out
  end
  -- Original DefCardOccur clears BOTH camps' death flags after InitCardHp.
  FS.DefCardOccur=function(...)local out=def(...);F.clientHealth(FS,false);return out end
end
function F.installUI(FS)
  local touch=FS.OnTouchEnded
  FS.OnTouchEnded=function(...)
    local state={}
    if client(FS)then for pos,desc in pairs(FS.attackCard or {})do state[desc]=FS.IsCardDead(FS.AttCamp,pos)end end
    local out=touch(...)
    if client(FS)then
      for pos=1,6 do FS.UpdateDeadInfo(FS.AttCamp,pos,false)end
      for pos,desc in pairs(FS.attackCard or {})do
        if state[desc]~=nil then FS.UpdateDeadInfo(FS.AttCamp,pos,state[desc])end
      end
    end
    return out
  end
end
function F.installNext(FS)
  local revive,clean=FS.ReviveDeadCard,FS.CleanAdventureUI
  FS.ReviveDeadCard=function(delta,schedule)
    if not client(FS)then return revive(delta,schedule)end
    if F.recoversBetweenWaves(FS.msg_cardFightResult.missionID)then
      return revive(delta,schedule)
    end
    if schedule then SchedulerCom:unscheduleScriptEntry(schedule)end
    F.clientHealth(FS,true);return 0.3 -- No free heal/revive between offline waves.
  end
  FS.CleanAdventureUI=function(...)
    local out=clean(...)
    if client(FS)then for pos,desc in pairs(FS.attackCard or {})do
      FS.UpdateDeadInfo(FS.AttCamp,pos,desc.hp<=0)
    end end
    return out
  end
end
local calculateStatic=F.prepare
function F.prepare(...)return require('offline/TrumpEffectCatalog').withStatic(calculateStatic,...)end
return F
