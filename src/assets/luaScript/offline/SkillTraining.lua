-- Original CardObject probability, one capped roll per committed UPGRADE.
-- Keyed, private Park-Miller stream: failures may roll back every byte without
-- allowing retry/order/restart to reroll the same target/material operation.
local S={version=1}
-- Reviewed configured ultimates only. This private immutable index is bounded
-- by configuration size; no per-card/backpack scans or account cache lifetime.
local families=require('offline/SkillFamilyIndex').bySkill
function S.sameSkill(left,right)
  return left==right or(families[left]~=nil and families[left]==families[right])
end
function S.probabilitySkill(materialSkill,targetSkill)
  return S.sameSkill(materialSkill,targetSkill)and materialSkill or targetSkill
end
-- Compatibility exports for existing callers; evolution never depends on families.
S.evolutionLevel=require('offline/EvolutionSkills').inherit
S.acceptEvolution=require('offline/EvolutionSkills').accept
local MOD=2147483647
local function uint(n)return type(n)=='number'and n%1==0 and n>=0 and n<=4294967295 end
local function hash(seed,text)
  for i=1,#text do seed=(seed*131+text:byte(i))%MOD end
  return seed==0 and 1 or seed
end
function S.state(state)
  local r=state.skillTraining
  if r then
    assert(r.version==S.version and uint(r.seed)and r.seed>0 and r.seed<MOD and uint(r.count),
      '必杀修炼随机记录无效')
    return r
  end
  -- These creation/account fields do not depend on gameplay RNG or the clock
  -- of an attempt. Lazy migration therefore remains identical after rollback.
  local gid=state.role.gid or {}
  return {version=S.version,seed=hash(357113,'skill-training/'..tostring(state.created or 0)
    ..'/'..tostring(gid.high or 0)..'/'..tostring(gid.low or 0)),count=0}
end
function S.roll(seed,key)
  assert(uint(seed)and seed>0 and seed<MOD and type(key)=='string','必杀修炼随机参数无效')
  local value=hash(seed,key)
  -- Rejection sampling avoids assigning the modulus remainder to low rolls.
  repeat value=(value*48271)%MOD until value<=2147483600
  return 1+(value-1)%100,value
end
function S.plan(state,target,materials,key)
  local h=assert(card_hero_desc[target.resID],'强化目标配置不存在')
  local types=require('offline/CardKinds').types
  assert(h.Type~=types.Exp and h.Type~=types.Sliver,'经验卡和金钱卡不能作为强化目标')
  assert(uint(target.level)and target.level>=1 and target.level<=h.MaxLevel,'强化目标等级无效')
  assert(uint(target.ultiSkillLv)and target.ultiSkillLv>=1 and target.ultiSkillLv<=h.MaxUltiSkillLevel,
    '强化目标必杀技等级无效')
  assert(target.level<h.MaxLevel or target.ultiSkillLv<h.MaxUltiSkillLevel,'卡牌和必杀技均已满级')
  require('uilogic/logic/CardObject')
  local total,entries=0,{}
  for _,m in ipairs(materials)do
    local obj=CardObject:new();obj:InitObjectBySvrInst(m)
    local contribution=obj:GetSkillProb(S.probabilitySkill(obj.pHeroDesc.UltiSkillID,h.UltiSkillID))
    total=total+contribution
    entries[#entries+1]={instID=m.instID,resID=m.resID,skillID=obj.pHeroDesc.UltiSkillID,
      star=obj.pHeroDesc.Star,probability=contribution}
  end
  table.sort(entries,function(a,b)return a.instID<b.instID end)
  local probability=math.min(100,total)
  local random=S.state(state)
  local roll,nextSeed=S.roll(random.seed,key)
  local won=target.ultiSkillLv<h.MaxUltiSkillLevel and roll<=probability
  assert(random.count<4294967295,'必杀修炼计数超出存档范围')
  return {version=S.version,key=key,target=target.instID,resID=target.resID,skillID=h.UltiSkillID,
    materials=entries,totalProbability=total,probability=probability,roll=roll,result=won,
    before=target.ultiSkillLv,after=target.ultiSkillLv+(won and 1 or 0),cap=h.MaxUltiSkillLevel,
    seed=random.seed,rollState=nextSeed,count=random.count+1}
end
function S.commit(state,plan)
  state.skillTraining={version=S.version,seed=plan.seed,count=plan.count}
end
return S
