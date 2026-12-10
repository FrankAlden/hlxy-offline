-- Config-driven skill scheduling and target resolution for the local battle backend.
-- The original server's coefficient/defence formula is unavailable in the APK.
-- Offline rule: normal actions retain the old 91%-111% roll; ultimates use 150% ATK.
local S = {ultimateNumerator=3, ultimateDenominator=2}
local normalTargets=require('offline/NormalTargets')

local function sorted(units, predicate)
  local out={}
  for _,unit in ipairs(units) do if not predicate or predicate(unit) then out[#out+1]=unit end end
  table.sort(out,function(a,b)return a.pos<b.pos end)
  return out
end

function S.alive(units)
  return sorted(units,function(unit)return unit.hp>0 end)
end

local function dead(units)
  return sorted(units,function(unit)return unit.hp<=0 end)
end

local function ratio(unit)
  if unit.maxhp<=0 then return 0 end
  return unit.hp/unit.maxhp
end

local function takeSorted(pool,count,less)
  local out={}
  for _,unit in ipairs(pool) do out[#out+1]=unit end
  table.sort(out,less)
  while #out>count do table.remove(out) end
  return out
end

local function randomTake(pool,count,rand)
  local source={}
  for _,unit in ipairs(pool) do source[#source+1]=unit end
  local out={}
  while #source>0 and #out<count do
    local index=rand(#source)
    out[#out+1]=table.remove(source,index)
  end
  return out
end

local function row(pool,front)
  local out={}
  for _,unit in ipairs(pool) do
    if (front and unit.pos<=3) or (not front and unit.pos>3) then out[#out+1]=unit end
  end
  return out
end

local function fallback(result,pool)
  return #result>0 and result or pool
end

function S.mode(skill)
  if skill.Target==1 and skill.Effect==12 then return 'reborn' end
  if skill.Target==1 and skill.Effect==9 then return 'heal' end
  if skill.Target==0 and skill.Effect==2 then return 'magic' end
  return 'physical'
end

function S.skillFor(unit,round,skills)
  local ultimate=skills[unit.ulti]
  if ultimate and ultimate.Type==1 and unit.ulti~=11740611 then
    local first=unit.ultimateFirstRound or tonumber(ultimate.UltiSkillRound) or 0
    local period=tonumber(ultimate.UltiSkillPeriod) or 0
    local due=first>0 and round>=first and
      ((period>0 and (round-first)%period==0) or (period<=0 and round==first))
    if due then return unit.ulti,ultimate,true end
  end
  local normal=skills[unit.skill]
  return unit.skill,normal,false
end

-- TargetLogic values are recovered from card_active_skill_desc descriptions.
-- Positions 1-3 are the front row and 4-6 are the back row in fightarray.lua.
function S.selectTargets(skill,unit,own,foe,rand,normalVersion,isUltimate,skillID)
  if normalTargets.applies(skill,unit,normalVersion,isUltimate,skillID)then
    return normalTargets.select(unit,foe)
  end
  local mode=S.mode(skill)
  if mode=='heal'then return S.healingTargets(skill,unit,own)end
  local pool
  if mode=='reborn' then pool=dead(own)
  elseif skill.Target==1 then pool=S.alive(own)
  else pool=S.alive(foe) end
  if #pool==0 then return {} end
  local logic=tonumber(skill.TargetLogic) or 0
  if logic==6 then return pool end                                      -- all
  if logic==1 then return fallback(row(pool,true),pool) end             -- front row
  if logic==2 or logic==15 then return fallback(row(pool,false),pool) end -- back row
  if logic==4 or logic==8 then return randomTake(pool,3,rand) end        -- random three
  if logic==7 then return randomTake(pool,2,rand) end                    -- random two
  if logic==11 or logic==13 then return randomTake(pool,1,rand) end      -- random one
  if logic==19 then return randomTake(fallback(row(pool,false),pool),1,rand) end
  if logic==5 then
    return takeSorted(pool,3,function(a,b)
      local ar,br=ratio(a),ratio(b);return ar==br and a.pos<b.pos or ar<br
    end)
  end
  if logic==9 then                                                       -- nearest horizontal row
    return fallback(row(pool,true),row(pool,false))
  end
  if logic==10 then                                                      -- same column, nearest first
    local column=(unit.pos-1)%3
    local out={}
    for _,target in ipairs(pool) do if (target.pos-1)%3==column then out[#out+1]=target end end
    return #out>0 and out or {pool[1]}
  end
  if logic==12 then
    return takeSorted(pool,1,function(a,b)return a.maxhp==b.maxhp and a.pos<b.pos or a.maxhp>b.maxhp end)
  end
  if logic==16 then
    return takeSorted(pool,1,function(a,b)
      local ar,br=ratio(a),ratio(b);return ar==br and a.pos<b.pos or ar<br
    end)
  end
  if logic==17 then
    local high=takeSorted(pool,1,function(a,b)return a.maxhp==b.maxhp and a.pos<b.pos or a.maxhp>b.maxhp end)[1]
    local low=takeSorted(pool,1,function(a,b)
      local ar,br=ratio(a),ratio(b);return ar==br and a.pos<b.pos or ar<br
    end)[1]
    return high==low and {high} or {high,low}
  end
  if logic==21 then
    local high=takeSorted(pool,1,function(a,b)return a.maxhp==b.maxhp and a.pos<b.pos or a.maxhp>b.maxhp end)[1]
    local low=takeSorted(pool,1,function(a,b)return a.maxhp==b.maxhp and a.pos<b.pos or a.maxhp<b.maxhp end)[1]
    return high==low and {high} or {high,low}
  end
  if skill.Target==1 and mode=='heal' then
    return takeSorted(pool,1,function(a,b)return a.hp==b.hp and a.pos<b.pos or a.hp<b.hp end)
  end
  -- Logic 0 is single/nearest. Unknown special-control logics 3/14 also use a
  -- single target because the offline backend does not simulate server buffs.
  return {pool[1]}
end

function S.healingTargets(skill,unit,own,count)
  return require('offline/HealingTargets').select(skill,unit,own,count)
end

local function actionEffect(target,kind,amount)
  return {camp=target.camp,arrayPos=target.pos,effects={{type=kind,val=amount,valEx=0}}}
end

local function amountFor(unit,isUltimate,rand)
  if isUltimate then
    return math.max(1,math.floor(unit.atk*S.ultimateNumerator/S.ultimateDenominator))
  end
  return math.max(1,math.floor(unit.atk*(0.9+rand(21)/100)))
end
S.amountFor=amountFor

function S.perform(unit,own,foe,round,skills,pb,rand,onKill,context)
  if context and context.active then
    return require('offline/TrumpEffects').action(S,context,unit,own,foe,round,skills,pb,rand,onKill)
  end
  if unit.hp<=0 or #S.alive(foe)==0 then return nil end
  local skillID,skill,isUltimate=S.skillFor(unit,round,skills)
  if not skill then return nil end
  local targets=S.selectTargets(skill,unit,own,foe,rand,context and context.normalTargetVersion,isUltimate,skillID)
  -- A resurrection ultimate without a dead ally falls back to the normal action.
  if #targets==0 and isUltimate then
    skillID,skill,isUltimate=unit.skill,skills[unit.skill],false
    if not skill then return nil end
    targets=S.selectTargets(skill,unit,own,foe,rand,context and context.normalTargetVersion,isUltimate,skillID)
  end
  if #targets==0 then return nil end
  local mode=S.mode(skill)
  local value=amountFor(unit,isUltimate,rand)
  local effects={}
  for _,target in ipairs(targets) do
    -- v90: amount = 真正扣/加的生命（仍按目标血量截断，战斗逻辑与死亡判定不变）；
    --      shown  = 发给客户端飘字的显示值 = 未截断的原始伤害/治疗。
    --      复活(reborn)没有"溢出"概念，显示值保持与改血一致。
    local amount,kind,shown
    if mode=='heal' then
      amount=math.min(value,math.max(0,target.maxhp-target.hp));shown=value
      target.hp=target.hp+amount;kind=pb.HEAL
    elseif mode=='reborn' then
      amount=math.min(value,target.maxhp);shown=amount
      target.hp=amount;kind=pb.REBORN
    else
      amount=math.min(value,target.hp);shown=value
      target.hp=target.hp-amount;kind=pb.HURT
    end
    if context and context.options and (context.options.powerField or context.talents or context.teamGroups)then
      -- Reverse the baseline life delta, then use the same shared arithmetic.
      -- The normal target set, base amount and cooldown are unchanged.
      if mode=='heal'then target.hp=target.hp-amount
      elseif mode=='reborn'then target.hp=0 else target.hp=target.hp+amount end
      amount,kind,shown=require('offline/PowerFieldCombat').legacyAmount(context,unit,target,value,mode,isUltimate,pb,rand)
      if mode=='heal'then target.hp=target.hp+amount
      elseif mode=='reborn'then target.hp=amount else target.hp=target.hp-amount end
    end
    -- 协议 val 是 int32：极端数值下回落到截断值，绝不写出协议范围。
    if not(type(shown)=='number'and shown>=0 and shown<=2147483647)then shown=amount end
    local targetEffect=actionEffect(target,kind,shown)
    if (mode=='physical'or mode=='magic')and target.hp==0 and onKill then onKill(target,targetEffect) end
    effects[#effects+1]=targetEffect
  end
  return {type=skill.Type or (isUltimate and 1 or 0),ID=skillID,
    src={camp=unit.camp,arrayPos=unit.pos},targets=effects}
end

return S
