-- Original-table card evolution planning. This module does not mutate state;
-- Offline.lua constructs every response first, then commits the plan atomically.
local E={replacerID=assert(card_cs_pb.FRACTION_REPLACER_ID),
  flyingID=assert(card_cs_pb.FRACTION_FLYING_ID)}

local function scoreValue(state,id)
  return (state.scores and state.scores[tostring(id)]) or 0
end

local function inCurrentTeam(state,instID)
  for _,member in ipairs(state.team or {}) do if member.instID==instID then return true end end
  return false
end

local function requiredCards(consume)
  local slots={}
  for i=1,5 do
    local primary=consume.Card[i] or 0
    if primary~=0 then slots[#slots+1]={primary,consume.CardBak[i] or 0} end
  end
  return slots
end

local function materialsMatch(slots,materials,index,used)
  if index>#slots then return true end
  local slot=slots[index]
  for i,material in ipairs(materials) do
    if not used[i] and (material.resID==slot[1] or (slot[2]~=0 and material.resID==slot[2])) then
      used[i]=true
      if materialsMatch(slots,materials,index+1,used) then return true end
      used[i]=nil
    end
  end
  return false
end

local function proposedCard(target,oldDesc,nextDesc)
  local level=oldDesc.NextLevel
  assert(level>0 and level<=nextDesc.MaxLevel,'进化后的等级配置无效')
  local ulti=require('offline/EvolutionSkills').inherit(oldDesc,nextDesc,target.ultiSkillLv)
  -- A fresh preview is not evidence of a server-side aura reset. Preserve the
  -- player's three instance-owned fields; no learned skill is silently removed.
  return {instID=target.instID,resID=oldDesc.NextID,level=level,xp=0,
    hp=math.floor(nextDesc.InitHP+level*nextDesc.HPGrow/1000),
    atk=math.floor(nextDesc.InitAtk+level*nextDesc.AtkGrow/1000),
    ultiSkillLv=ulti,leaderSkillID=target.leaderSkillID,skillList=require('offline/Tasks').clone(target.skillList),activeSkillPos=target.activeSkillPos}
end

function E.preview(state,target)
  local old=assert(card_hero_desc[target.resID])
  local card=proposedCard(target,old,assert(card_hero_desc[old.NextID]))
  -- Pure attribute preview does not write the rune ledger.
  local projected=require('offline/Tasks').clone(state,true)
  local found=false
  for i,c in ipairs(projected.cards or{})do if c.instID==target.instID then projected.cards[i]=card;found=true;break end end
  if not found then for i,c in ipairs(projected.warehouse or{})do if c.instID==target.instID then projected.warehouse[i]=card;found=true;break end end end
  assert(found,'进化预览目标实例不存在')
  local hp,atk=require('offline/BattlePower').attributes(projected,card)
  return card,hp,atk
end

function E.plan(O,req,checks)
  checks=checks or {}
  require('restable/card_upclassconsume')
  require('restable/card_gift_skill_desc')
  require('restable/card_scoredesc')
  local state=O.state
  local target=assert(O.find(req.targetCard.instID),'目标卡牌不存在')
  local oldDesc=assert(card_hero_desc[target.resID],'目标卡牌配置不存在')
  assert(oldDesc.NextID and oldDesc.NextID~=0,'该卡牌没有可进化形态')
  assert(oldDesc.CanUpclass==1,'该卡牌当前不允许进化')
  assert(target.level>=oldDesc.NextLevel,'目标卡牌等级未达到当前品质进化等级')
  local nextDesc=assert(card_hero_desc[oldDesc.NextID],'进化后的卡牌配置不存在')
  local consume=assert(card_upclassconsume[oldDesc.ConsumeID],'进化材料配置不存在')
  -- Original requirement is the fourth effect stage, not literal Fofa level 4.
  assert(nextDesc.MaxLevel~=120 or require('offline/Fofa').stage(state,target.resID)>=4,
    '此进化需要对应角色佛法达到第四阶段')

  if inCurrentTeam(state,target.instID) then
    local current=0
    for _,member in ipairs(state.team) do
      local card=O.find(member.instID)
      local desc=card and card_hero_desc[card.resID]
      if desc then current=current+desc.NeedReput end
    end
    assert(state.role.leaderShip-current>=nextDesc.NeedReput-oldDesc.NeedReput,
      '进化后队伍领导力将超过上限')
  end

  local slots=requiredCards(consume)
  local materials,seen={},{}
  for _,id in ipairs(req.consumeCardIDs) do
    local instID=id.instID
    assert(instID~=target.instID,'目标卡牌不能作为进化材料')
    assert(not seen[instID],'进化材料实例重复')
    local material=assert(O.find(instID),'进化材料卡牌不存在')
    assert(not inCurrentTeam(state,instID),'上阵卡牌不能作为进化材料')
    assert(not checks.isInUse or not checks.isInUse(instID),'其他队伍中的卡牌不能作为进化材料')
    assert(not checks.isLocked or not checks.isLocked(instID),'锁定卡牌不能作为进化材料')
    seen[instID]=true;materials[#materials+1]=material
  end
  assert(#materials==#slots,'进化材料卡牌数量不正确')
  assert(materialsMatch(slots,materials,1,{}),'进化材料卡牌类型不符合配置')

  local requiredScores={}
  local function requireScore(id,count)
    if count<=0 then return end
    assert(card_scoredesc[id],'进化道具配置不存在')
    requiredScores[id]=(requiredScores[id] or 0)+count
  end
  for i=1,5 do
    local id=consume.Fraction[i] or 0
    if id~=0 then requireScore(id,1) end
  end
  requireScore(E.replacerID,consume.ReplacerNum or 0)
  requireScore(E.flyingID,consume.FlyingNum or 0)
  local cost=consume.Gold or 0
  assert(state.role.by>=cost,'进化所需金币不足')
  for id,count in pairs(requiredScores) do
    assert(scoreValue(state,id)>=count,'进化所需道具不足')
  end

  local nextCard=proposedCard(target,oldDesc,nextDesc)
  local cards={}
  for _,card in ipairs(state.cards) do
    if card.instID==target.instID then cards[#cards+1]=nextCard
    elseif not seen[card.instID] then cards[#cards+1]=card end
  end
  local scores={}
  for id,value in pairs(state.scores or {}) do scores[id]=value end
  local scoreChanges={}
  for id,count in pairs(requiredScores) do
    local value=scoreValue(state,id)-count
    scores[tostring(id)]=value
    scoreChanges[#scoreChanges+1]={scoreID=id,scoreValue=value,consumed=count}
  end
  table.sort(scoreChanges,function(a,b)return a.scoreID<b.scoreID end)
  return {target=target,nextCard=nextCard,cards=cards,materials=materials,
    scores=scores,scoreChanges=scoreChanges,cost=cost,newBy=state.role.by-cost}
end

return E
