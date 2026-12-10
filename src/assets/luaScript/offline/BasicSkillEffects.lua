-- v70 intrinsic skill producers. Exact-ID/source checked at encounter boundary;
-- no inventory/config scan, RNG replay, or full profile copy in an action.
local K={version=3}
-- v74：v1 = v70 原基础技能规则（无水盾生产）；v2 = 增加原技能【水盾】生产者。
-- 两版都继续受理，已经开打的 v1 续战保持原行为，不会因为升级而中断。
local SUPPORTED={[1]=true,[2]=true,[3]=true}
local C=require('offline/BasicSkillData')
local P=require('offline/TrumpProfiles')
local F=require('offline/FofaEffects')
local M=require('offline/TrumpMath')
local W=require('offline/BattleEffectWire')
local T=require('offline/Tasks')
local function uint(n)return type(n)=='number'and n%1==0 and n>=0 and n<=9007199254740991 end
local function enabled(ctx)return ctx and ctx.basic~=nil end
local function data(ctx,id)return ctx.basic and ctx.basic.rows[id]end
-- v74 原技能【水盾】。原文两处（均经 TrumpSkillEvidence 逐字段核对）：
--   水泽/高级水泽「治疗生命百分比最低的三个友军，附带【水盾】增益效果，持续1回合」
--   龙拳/高级龙拳「……50%概率给自己施加【水盾】持续2回合」
-- 时长与概率全部取自 card_active_skill_desc 原文；水盾自身的「吸收技能伤害并转化为治疗」
-- 语义完全复用既有引擎(BattleSettlement.protect)，因此不新增任何数值。
local function shieldEffect(ctx,id)
  local info=ctx.skillTriggers and ctx.skillTriggers[id]
  if not info or not info.verified then return nil end
  for _,e in ipairs(info.effects or {})do
    if e.kind=='applyStatus'and e.params and e.params.status=='waterShield'then return e end
  end
  return nil
end
-- 概率交给 E.apply 自己掷骰（引擎内部消费 ctx.rand），保证随机流顺序唯一、可重放。
local function shieldOpts(e,id)
  return {negative=false,dispellable=false,chancePercent=e.params.chancePercent,skillID=id}
end
local function validateParameters()
 assert(C.version==1,'基础技能配置版本无效')
 local bounds={angerHealPercent={0,100},bleedDuration={1,30},bleedEarthPercent={0,100},bleedTickPercent={0,100},normalLightningDuration={1,30},normalLightningVulnerability={0,300},pigNormalChance={0,100},pigAdvancedChance={0,100},pigDuration={1,30},poisonRootDuration={1,30},swordDuration={1,30}}
 local count=0
 for k,v in pairs(C.parameters)do
  count=count+1;local r=bounds[k]
  if r then assert(uint(v)and v>=r[1]and v<=r[2],'基础技能参数越界：'..k)
  elseif k=='baseLeechCurve'then
   assert(type(v)=='table'and #v==6,'基础吸血必须对应六个实际技能等级')
   local last=0;for _,x in ipairs(v)do assert(type(x)=='number'and x>=last and x<=32,'基础吸血曲线无效');last=x end
   assert(v[6]==32,'基础吸血原明确上限必须为32%')
  elseif k=='normalSwordDispellable'then assert(type(v)=='boolean','普通剑咒驱散规则无效')
  elseif k=='normalSwordValues'then
   local n=0;for f,x in pairs(v)do n=n+1;assert((f=='physicalAttackPct'or f=='magicAttackPct'or f=='receivedHealingPct')and type(x)=='number'and x>=-100 and x<=0,'普通剑咒属性无效')end
   assert(n==3,'普通剑咒字段缺失')
  else error('未实现的基础技能参数：'..k)end
 end
 assert(count==14,'基础技能参数缺失')
end
validateParameters()
function K.bind(ctx)
 local v=ctx.saved.basicSkillsVersion
 assert(v==nil or SUPPORTED[v],'不支持此基础技能规则版本')
 if not v then return false end -- old challenge stays on its frozen v69 rules
 validateParameters()
 if ctx.saved.basicDeathSequence==nil then
  assert(ctx.saved.round==0,'续战缺少死亡事件顺序，不能重新猜测')
  ctx.saved.basicDeathSequence=0
 end
 assert(uint(ctx.saved.basicDeathSequence),'死亡事件序号无效')
 local selected,needed={},false;local parameters=T.clone(C.parameters)
 ctx.basic={rows=selected,parameters=parameters,waterShield=(v>=2),jianglong=(v>=3)}
 for _,group in ipairs({ctx.allies,ctx.enemies})do for _,u in ipairs(group)do
  for _,id in ipairs({u.skill,u.ulti})do if not selected[id]then
   if id==11100251 and ctx.basic.jianglong then
    local s=assert(card_active_skill_desc[id])
    assert(s.Type==0 and s.Effect==9 and s.Target==1 and s.TargetLogic==20
      and s.Desc=='恢复两名队友生命，并附加【降龙】效果','叱令降龙原配置发生变化')
    needed=true
   end
   local row=C.rows[id]
   if row then
    local s=assert(card_active_skill_desc[id],'基础技能原配置缺失')
    for k,value in pairs(row.expected)do assert(s[k]==value,'基础技能原配置冲突：'..id..'.'..k)end
    selected[id]={dispel=row.dispel,blessing=row.blessing,anger=row.anger,
      leech=row.leech,revive=row.revive,baseLimit=row.baseLimit};needed=true
   end
   local info=ctx.skillTriggers[id]
   if info and info.verified then
    local sealed=false
    for _,e in ipairs(info.effects)do if e.kind=='sealRelation'then sealed=true end end
    -- SkillTriggers entries are private copies made at this trust boundary.
    for _,e in ipairs(info.effects)do if e.kind=='applyStatus'then local p=e.params
     if p.status=='bleed'then
      p.sealOnDeath=sealed
      p.earthIncrease=p.incomingEarthDamagePercent and parameters.bleedEarthPercent or 0
      e.durationRounds=type(e.durationRounds)=='number'and e.durationRounds or parameters.bleedDuration
     elseif p.status=='buddhistSound'then
      p.status='pig';e.durationRounds=parameters.pigDuration
      p.chancePercent=id==11200230 and parameters.pigNormalChance or parameters.pigAdvancedChance
     elseif p.status=='lightning'then
      if type(e.durationRounds)~='number'then e.durationRounds=parameters.normalLightningDuration end
     elseif p.status=='root'and type(e.durationRounds)~='number'then e.durationRounds=parameters.poisonRootDuration
     elseif p.status=='swordCurse'then
      if p.stats and p.stats.symbol then p.stats=T.clone(parameters.normalSwordValues);p.dispellable=parameters.normalSwordDispellable end
      if type(e.durationRounds)~='number'then e.durationRounds=parameters.swordDuration end
     end
    end end
   end
  end end
 end end
 return needed
end
function K.validateUnit(ctx,u)
 if not enabled(ctx)then return end
 local order=u.fx.deathOrder
 assert(order==nil or uint(order)and order>0 and order<=ctx.saved.basicDeathSequence,'死亡顺序与本场快照不一致')
end
local eventKinds={
 stats={stats=true,runeCondition=true,roundGrowth=true,roundRegenGrowth=true,opening=true,hiddenOpening=true,negativeCritical=true,hpAttack=true,enemyCountPower=true},
 damage={normalIncrease=true,normalVague=true,ultimateVague=true,targetElementMultiplier=true,immuneTargetMultiplier=true,undyingStrike=true,runeTargetMultiplier=true,fireCountUltimate=true},
 reduction={opening=true,elementGuard=true,selfRowGuard=true,roundGuard=true,hpGuard=true,enemyCountPower=true},
}
function K.prepare(ctx)
 if not enabled(ctx)or not F.enabled(ctx)then return end
 local FP=require('offline/FofaProfiles');local events={};local auras={};local seen={}
 -- FP.bind already made private, fully validated per-encounter entries.
 -- Filtering preserves original effect order. HP/round/status conditions are
 -- deliberately evaluated by FofaEffects at each actual event, never cached.
 for _,u in ipairs(ctx.units)do
  local e={stats={},damage={},reduction={}};events[u]=e
  for _,effect in ipairs(FP.effects(u))do for name,kinds in pairs(eventKinds)do
   if kinds[effect.kind]then e[name][#e[name]+1]=effect end
  end end
 end
 if require('offline/FofaRuntime').enabled(ctx)then
  for _,group in ipairs({ctx.allies,ctx.enemies})do for _,u in ipairs(group)do if not u.buddy and u.fofaEffects then
   local key=u.camp..':'..u.fofaEffects.characterID
   if not seen[key]then seen[key]=true;for _,e in ipairs(FP.effects(u,'aura'))do auras[#auras+1]={effect=e,camp=u.camp}end end
  end end end
 else
  for _,u in ipairs(ctx.allies)do if not u.buddy and u.fofaEffects then
   local ch=u.fofaEffects.characterID
   if not seen[ch]then seen[ch]=true;for _,e in ipairs(FP.effects(u,'aura'))do auras[#auras+1]=e end end
  end end
 end
 ctx.basic.events=events;ctx.basic.auras=auras
end
function K.death(ctx,u)
 if not enabled(ctx)then return end
 ctx.saved.basicDeathSequence=ctx.saved.basicDeathSequence+1
 assert(uint(ctx.saved.basicDeathSequence),'死亡事件序号溢出')
 u.fx.deathOrder=ctx.saved.basicDeathSequence
end
function K.limit(ctx,u,id,existing)
 local row=data(ctx,id)
 if not row or not row.baseLimit or existing then return existing end
 -- Share the existing once-per-battle counter with cultivated resurrection.
 return {params={maxUses=row.baseLimit}}
end
function K.targets(ctx,E,u,own,id,targets)
 local row=data(ctx,id);if not row or not row.revive then return targets end
 local chosen
 for _,v in ipairs(own)do if v~=u and v.hp<=0 and not E.has(v,'seal')then
  -- Units already dead when a new encounter begins have no observed ordering;
  -- retain the original position tie-break for those, ahead of new deaths.
  local n=v.fx.deathOrder or 0
  if not chosen or n<(chosen.fx.deathOrder or 0)or n==(chosen.fx.deathOrder or 0)and v.pos<chosen.pos then chosen=v end
 end end
 return chosen and {chosen}or{}
end
function K.start(ctx,u,id,attack)
 if not enabled(ctx)then return end
 ctx.basicAction={source=u,id=id,attack=attack,dispels={}}
end
function K.dispelOnce(ctx,target,negative)
 if not enabled(ctx)or not ctx.basicAction then return true end
 local key=(target.camp*6+target.pos)*2+(negative and 1 or 0)
 if ctx.basicAction.dispels[key]then return false end
 ctx.basicAction.dispels[key]=true;return true
end
function K.afterTarget(ctx,E,u,t,id,mode,miss,out)
 -- User-confirmed v126: permanent for this battle, once per recipient, no stack.
 -- Apply even at full HP: receiving the heal skill, not positive HP delta, is the trigger.
 if ctx.basic and ctx.basic.jianglong and id==11100251 and mode=='heal'
   and not miss and t.hp>0 and not t.fx.uses.jianglong then
  if E.apply(ctx,u,t,'jianglong',{ignoreResistancePct=35},4294967295-ctx.saved.round+1,
    {negative=false,dispellable=false,keepDeath=true,fofaExact=true,skillID=id},out)then
   t.fx.uses.jianglong=1
  end
 end
 local row=data(ctx,id)
 if row and not miss and t.hp>0 then
  if row.dispel=='positive'and(mode=='magic'or mode=='physical')then F.dispel(ctx,E,u,t,false,out)
  elseif row.dispel=='negative'and mode=='heal'then
   F.dispel(ctx,E,u,t,true,out)
   E.apply(ctx,u,t,'cifu',{tenacityPct=40,damagePct=40,dodgePct=40},3,{negative=false,dispellable=false,skillID=id},out)
  end
 end
 -- v74 水盾跟随实际被治疗的目标（原文「治疗……附带【水盾】」），时长来自原文 1 回合。
 if ctx.basic and ctx.basic.waterShield and mode=='heal' and not miss and t.hp>0 then
  local e=shieldEffect(ctx,id)
  if e and e.params.target=='healedTargets' then
   E.apply(ctx,u,t,'waterShield',{},e.durationRounds,shieldOpts(e,id),out)
  end
 end
end
function K.afterAction(ctx,E,u,id,mode,hit,out)
 local row=data(ctx,id)
 if row and row.anger and(mode=='physical'or mode=='magic')and u.hp>0 and not F.blocksSpecialHealing(ctx,u)then
  local landed=false
  for _,t in ipairs(hit)do if t.effects[1].type~=ctx.pb.HURT_EVADE then landed=true end end
  if landed then
   local base=math.floor(ctx.basicAction.attack*ctx.basic.parameters.angerHealPercent/100)
   local n=math.min(u.maxhp-u.hp,M.heal(base,{},E.stats(ctx,u)))
   if n>0 then u.hp=u.hp+n;out[#out+1]=W.life(u,ctx.pb,'heal',n)end
  end
 end
 -- v74 自身水盾（龙拳/高级龙拳）：50% 概率、持续 2 回合，均取自原文。
 -- 原文只写「50%概率给自己施加」，未以命中为条件，故只要技能被释放就参与判定。
 if ctx.basic and ctx.basic.waterShield and u.hp>0 and(mode=='physical'or mode=='magic')then
  local e=shieldEffect(ctx,id)
  if e and e.params.target=='self' then
   E.apply(ctx,u,u,'waterShield',{},e.durationRounds,shieldOpts(e,id),out)
  end
 end
 if enabled(ctx)then ctx.basicAction=nil end
end
function K.leechPercent(ctx,u,id)
 local row=data(ctx,id);if not row or not row.leech then return nil end
 local lv=u.skillLevel or 1;local hero=card_hero_desc[u.resid];local max
 if hero then max=hero.MaxUltiSkillLevel else
  -- Monsters use their own explicit skill reference, never the portrait hero.
  -- The existing monster adapter has no skill-level field and uses level one.
  local monster=card_monster_desc and card_monster_desc[u.resid]
  assert(monster and monster.UltiSkillID==id and u.skillLevel==nil,'怪物吸血技能来源无效')
  max=1
 end
 assert(uint(lv)and lv>=1 and lv<=max and lv<=#ctx.basic.parameters.baseLeechCurve,'基础吸血技能等级无效')
 return ctx.basic.parameters.baseLeechCurve[lv]
end
function K.buffID(ctx,name,options,default)
 if enabled(ctx)and name=='bleed'and options.basicBleed and not options.fofaBleed then return 1069 end
 return default
end
return K
