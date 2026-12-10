-- Event ordering for Trump states. Unconfirmed server-only parameters are read
-- from TrumpEffectsRules and these hooks are inert until their approval flag.
local D={version=1}
local R=require('offline/TrumpEffectsRules');local M=require('offline/TrumpMath')
local F=require('offline/FofaEffects')
local AllyTargets=require('offline/AllyTargetPolicy')
local Z=require('offline/ZhenyuanEffects')
local B=require('offline/BattleSettlement')
local W=require('offline/BattleEffectWire');local P=require('offline/TrumpProfiles')
local function effects(u,k)return P.forUnit(u,k)end
-- v74：D.skillStates 只负责「施加到本次攻击目标」的原技能状态。带其它 target
-- （self / healedTargets / revivedTargets …）的声明由各自的专用生产者处理，
-- 否则同一条声明会被重复施加到敌方身上（原技能【水盾】就是这样被误加给敌人的）。
local ATTACK_TARGETS={attackTargets=true,enemyAll=true,selectedEnemies=true}
local function has(a,n)for _,v in ipairs(a or {})do if v==n then return true end end;return false end
local function id(e)return e.source.trumpID..':'..e.source.level..':'..e.source.effectIndex end
local function ally(ctx,u)
  for _,v in ipairs(u.camp==0 and ctx.allies or ctx.enemies)do if v~=u and v.hp>0 then return true end end
  return false
end
local function evidence(skillID,ctx)
  if B.enabled(ctx)then return require('offline/SkillTriggers').effects(ctx,skillID)end
  local e=require('offline/TrumpSkillEvidence').evidence(skillID)
  return e.verified and e.effects or {}
end
local function pierces(skillID,name)
  for _,e in ipairs(evidence(skillID))do
    if e.kind=='pierceUndying'and has(e.statuses or e.params and e.params.statuses,name)then return true end
  end;return false
end
function D.enabled(ctx)return (ctx and ctx.rules or R).approvals.statusParameters==true end
function D.begin(ctx,E)
  local out={};if not D.enabled(ctx)then return out end
  for _,u in ipairs(ctx.units)do
    if u.hp>0 and not u.fx.started then
      u.fx.started=true
      for _,e in ipairs(effects(u,'undying'))do local p=e.params
        local own=u.camp==0 and ctx.allies or ctx.enemies
        if e.trigger=='onBattleStart'and(not p.fullTeam or require('offline/TrumpBattleContract').fullRoster(own,u.camp))and ctx.saved.round==1 then
          E.apply(ctx,u,u,p.status,{},p.untilRound,{negative=false,undying=p.status~='invincible',
            invincible=p.status=='invincible',breakOnAllyDeath=p.breakOnAllyDeath,dispellable=Z.dispellable(ctx,u,e)},out)
        end
      end
    end
    for _,e in ipairs(effects(u,'roundAttack'))do
      if u.hp>0 and ctx.saved.round%e.params.every==0 then
        u.fx.attackStacks=(u.fx.attackStacks or 0)+1
      end
    end
  end
  return out
end
function D.attack(u,ctx)
  local pct=0;if D.enabled(ctx)then for _,e in ipairs(effects(u,'roundAttack'))do pct=pct+(u.fx.attackStacks or 0)*e.params.percent end end
  return require('offline/RuneCombat').attack(ctx,u,math.floor(u.atk*(100+pct)/100))
end
function D.adjustDamage(ctx,E,source,target,amount,skillID)
  if B.enabled(ctx)then return B.protect(ctx,E,source,target,amount,'skill',skillID)end
  if not D.enabled(ctx)then return amount,false end
  if E.has(target,'invincible')then return 0,false end
  if E.has(target,'waterShield')then
    if F.blocksSpecialHealing(ctx,target)then return 0,true end
    return math.min(math.floor(amount*ctx.rules.status.waterShieldConversionPercent/100),target.maxhp-target.hp),true
  end
  for _,name in ipairs({'shenyou','immortal'})do
    if E.has(target,name)and not pierces(skillID,name)then amount=math.min(amount,math.max(0,target.hp-1))end
  end
  return amount,false
end
function D.onLowHp(ctx,E,u,out)
  F.low(ctx,E,u,out)
  if not D.enabled(ctx)or u.hp<=0 then return end
  for _,e in ipairs(effects(u,'applyStatus'))do local p=e.params
    if e.trigger=='onHpBelow'and u.hp*100<u.maxhp*p.hpBelow and(u.fx.uses[id(e)]or 0)<(e.limit or 1)then
      u.fx.uses[id(e)]=(u.fx.uses[id(e)]or 0)+1
      E.apply(ctx,u,u,'douzhan',{damagePct=ctx.rules.status.lowHpDouzhanDamagePercent},e.durationRounds,{negative=false},out)
      E.apply(ctx,u,u,'waterShield',{},e.durationRounds,{negative=false},out)
    end
  end
end
local function revived(ctx,E,u,p,out,usage)
  u.fx.uses[usage]=(u.fx.uses[usage]or 0)+1
  u.hp=math.max(1,math.floor(u.maxhp*p.percent/100));u.fx.pendingRevive=nil;u.fx.deathHandled=nil
  out[#out+1]=W.life(u,ctx.pb,'reborn',u.hp)
  F.onRevive(ctx,E,u,out)
end
local function reviveCandidate(ctx,E,u,p,usage,timing,out)
  if E.has(u,'seal')or (u.fx.uses[usage]or 0)>=(p.maxTimes or 0)or(p.requiresAlly and not ally(ctx,u))then return false end
  if p.timing~=timing then return false end
  if p.chancePercent and not M.roll(p.chancePercent,ctx.rand,ctx.rules)then return false end
  revived(ctx,E,u,p,out,usage);return true
end
function D.tryRevive(ctx,E,u,timing,out)
  if not D.enabled(ctx)or u.hp>0 then return false end
  if ctx.options.realmRaid and timing=='immediate' and u.raidRole=='bone'
    and (u.fx.uses.realmRaidRebirth or 0)==0 and not E.has(u,'seal')then
   revived(ctx,E,u,{percent=50},out,'realmRaidRebirth')
   return true
  end
  if F.revive(ctx,E,u,timing,out)then return true end
  local passive=B.enabled(ctx)and require('offline/SkillTriggers').passive(ctx,u.ulti)
  local seal=u.fx.statuses.seal
  if passive and(not seal or seal.options.fromBleed)and timing=='immediate'and (u.fx.uses.nirvana or 0)<1 then
    revived(ctx,E,u,{percent=ctx.rules.status[passive.percent]},out,'nirvana');return true
  end
  if not B.enabled(ctx)and timing=='immediate'and D.bypassSeal(u.ulti)and (u.fx.uses.nirvana or 0)<1
    and (E.has(u,'seal')or D.needs(ctx,'bleed'))then
    local skill=card_active_skill_desc[u.ulti]
    local advanced=skill.Name=='高级轮回'
    revived(ctx,E,u,{percent=advanced and ctx.rules.status.nirvanaAdvancedHealingPercent
      or ctx.rules.status.nirvanaNormalHealingPercent},out,'nirvana');return true
  end
  for _,e in ipairs(effects(u,'revive'))do if e.params.target=='self'then
    local p=require('offline/Tasks').clone(e.params);p.timing=p.timing or ctx.rules.status.yanluoReviveTiming
    if reviveCandidate(ctx,E,u,p,id(e),timing,out)then return true end
  end end
  for _,e in ipairs(ctx.auras)do local p=e.params
    if e.kind=='revive'and p.target=='allFireOnField'and u.camp==0 and has(p.profs,u.prof)then -- v105: own camp only
      if reviveCandidate(ctx,E,u,p,'fireRevival',timing,out)then return true end
    end
  end
  return false
end
local function immuneDamage(u,name)
  for _,e in ipairs(effects(u,'immuneDamage'))do if has(e.params.damageKinds,name)then return true end end
  return false
end
local function clearDead(ctx,E,u,out)
  local remove={}
  for name,b in pairs(u.fx.statuses)do if b.options.clearOnRevive or(not b.options.keepDeath and card_buff_desc[b.buffID].IsDeadKeep==0)then remove[#remove+1]=name end end
  table.sort(remove);for _,name in ipairs(remove)do E.remove(ctx,u,name,out)end
end
function D.death(ctx,E,killer,u,targetEffect,out,onKill,depth)
  if u.hp>0 then return end
  if not D.enabled(ctx)then if onKill then onKill(u,targetEffect)end;return end
  if u.fx.deathHandled then return end
  u.fx.deathHandled=true
  depth=(depth or 0)+1;assert(depth<=#ctx.units+1,'法宝死亡事件出现循环')
  u.fx.deathCount=u.fx.deathCount+1
  require('offline/BasicSkillEffects').death(ctx,u)
  local bleeding=u.fx.statuses.bleed
  if bleeding and bleeding.options.sealOnDeath then
    local op={negative=true,dispellable=false}
    if B.enabled(ctx)then op.fromBleed=true end
    E.apply(ctx,killer,u,'seal',{},ctx.rules.status.sealDuration,op,out)
  end
  -- Death is an event even if the same instance revives immediately.
  for _,v in ipairs(u.camp==0 and ctx.allies or ctx.enemies)do
    local b=v.fx.statuses.invincible
    if v~=u and b and b.options.breakOnAllyDeath then E.remove(ctx,v,'invincible',out)end
  end
  require('offline/RuneCombat').death(ctx,E,u,out)
  F.death(ctx,E,killer,u,out,onKill,depth)
  clearDead(ctx,E,u,out)
  if D.tryRevive(ctx,E,u,'immediate',out)then return end
  F.updateHidden(ctx,E,out)
  for _,e in ipairs(effects(u,'revive'))do
    if e.params.target=='self'and e.params.timing=='endRound'and ally(ctx,u)
      and not E.has(u,'seal')and(u.fx.uses[id(e)]or 0)<e.params.maxTimes then u.fx.pendingRevive=true end
  end
  -- Emit drops only after immediate resurrection has been ruled out. A pending
  -- end-round resurrection defers the decision until that event has resolved.
  if not u.fx.pendingRevive and onKill and not u.fx.dropEmitted then onKill(u,targetEffect);u.fx.dropEmitted=true end
  for _,e in ipairs(effects(u,'deathBlast'))do
    if killer and killer.hp>0 and not immuneDamage(killer,'deathBlast')then
      local p=e.params;local amount=math.min(killer.hp,math.floor(killer.hp*p.currentHpPercent/100),p.cap)
      if B.enabled(ctx)then amount=B.protect(ctx,E,u,killer,amount,'deathBlast')end
      killer.hp=killer.hp-amount
      local action=W.life(killer,ctx.pb,'hurt',amount);out[#out+1]=action
      require('offline/RuneReflection').damage(ctx,E,u,killer,amount,out,onKill)
      if killer.hp<=0 then D.death(ctx,E,u,killer,action.targets[1],out,onKill,depth)else D.onLowHp(ctx,E,killer,out)end
    end
  end
end
function D.afterReviveSkill(ctx,E,u,target,limit,out)
  if not D.enabled(ctx)or not limit then return end
  local b=limit.params.afterReviveStatus
  if b then E.apply(ctx,u,target,b.status,{},b.durationRounds,{negative=false,undying=b.undying},out)end
end
function D.afterAction(ctx,E,u,targets,ulti,critical,mode,out)
  if not D.enabled(ctx)then return end
  E.post(ctx,u,nil,'afterAction',ulti,critical,mode,out)
  if mode=='heal'and ulti then
    for _,e in ipairs(effects(u,'undying'))do local p=e.params
      if p.setupTrigger=='afterUltimate'and p.whileStatus=='shenyou'then
        for _,v in ipairs(targets)do if v.hp>0 then E.apply(ctx,u,v,'shenyou',{},ctx.rules.status.shenyouDuration,{negative=false,undying=true},out)end end
      end
    end
  end
end
function D.leech(ctx,E,u,damage,skillID,out)
  if not D.enabled(ctx)or u.hp<=0 or damage<=0 then return end
  local existing=false
  for _,e in ipairs(evidence(skillID,ctx))do if e.kind=='leech'then existing=true end end
  local pct=0
  for _,e in ipairs(ctx.auras)do local p=e.params
    if e.kind=='leech'and p.target=='allies'and u.camp==0 and not u.buddy and not existing then pct=math.max(pct,p.percent or 0)end
  end
  for _,e in ipairs(effects(u,'leech'))do if e.params.target=='self'and existing then
    local level=u.skillLevel or 1
    local maximum=assert(card_hero_desc[u.resid]).MaxUltiSkillLevel
    assert(type(level)=='number'and level%1==0 and level>=1 and level<=maximum,'本场必杀等级超出原卡上限')
    local curve=ctx.rules.status.baiLifestealPercentByLevel
    -- Seven-entry legacy rules belong to an already-started fight. Preserve
    -- that frozen curve; only a newly created six-level profile gains the fix.
    assert(#curve==maximum or #curve==7 and ctx.rules.revision=='v33-temporary-1','吸血曲线与原技能上限不一致')
    pct=assert(curve[level])
  end end
  -- The original max-100% leech skill has a complete explicit coefficient.
  if existing and #effects(u,'leech')==0 then
    for _,e in ipairs(evidence(skillID,ctx))do if e.kind=='leech' and e.params and type(e.params.percent)=='number'then pct=e.params.percent end end
    if ctx.basic then pct=require('offline/BasicSkillEffects').leechPercent(ctx,u,skillID)or pct end
  end
  if F.blocksSpecialHealing(ctx,u)then pct=0 end
  if pct>0 then
    local n=math.min(u.maxhp-u.hp,ctx.basic and math.floor(damage*math.floor(pct*100+0.5)/10000)or math.floor(damage*pct/100))
    if n>0 then u.hp=u.hp+n;out[#out+1]=W.life(u,ctx.pb,'heal',n)end
  end
end
function D.finish(ctx,E)
  local out={};if not D.enabled(ctx)then return out end
  for _,u in ipairs(ctx.units)do
    local hot=u.fx.statuses.enci
    if u.hp>0 and hot and not F.blocksSpecialHealing(ctx,u)and not AllyTargets.statusBlocked(ctx,u,hot)then
      local n=require('offline/TrumpMath').heal(math.floor(hot.sourceAtk*ctx.rules.status.enciHealingPercent/100),{},E.stats(ctx,u))
      n=math.min(n,u.maxhp-u.hp)
      if n>0 then u.hp=u.hp+n;out[#out+1]=W.life(u,ctx.pb,'regen',n)end
    end
    local bleed=u.fx.statuses.bleed
    if u.hp>0 and bleed then
      local tick=ctx.basic and bleed.options.basicTickPercent or ctx.rules.status.bleedDamagePercent
      local base=math.floor(bleed.sourceAtk*tick/100)
      local stats=E.stats(ctx,u);local resistance=M.clamp(stats.physicalResistPct or 0,ctx.rules.resistanceMin,ctx.rules.resistanceMax)
      local n=math.min(u.hp,math.max(1,math.floor(base*(100-resistance)/100)))
      if F.enabled(ctx)and bleed.options.fofaBleed then
        local p=bleed.options;local v=p.fixed or u.maxhp*(p.maxHpPercent or 0)/100
        if p.cap then v=math.min(v,p.cap)end;n=math.min(u.hp,math.floor(v))
      end
      if B.enabled(ctx)then n=B.protect(ctx,E,nil,u,n,'periodic')else
        if E.has(u,'invincible')then n=0 end
        for _,name in ipairs({'shenyou','immortal'})do if E.has(u,name)then n=math.min(n,math.max(0,u.hp-1))end end
      end
      u.hp=u.hp-n;local a=W.life(u,ctx.pb,'bleed',n);out[#out+1]=a
      local source;for _,v in ipairs(ctx.units)do if E.key(ctx,v)==bleed.sourceKey then source=v end end
      require('offline/RuneReflection').damage(ctx,E,source,u,n,out,ctx.options.onKill)
      if u.hp<=0 then
        D.death(ctx,E,source,u,a.targets[1],out,ctx.options.onKill)
      else D.onLowHp(ctx,E,u,out)end
    end
  end
  for _,u in ipairs(ctx.units)do if u.hp<=0 and u.fx.pendingRevive then
    if not D.tryRevive(ctx,E,u,'endRound',out)then
      u.fx.pendingRevive=nil
      if ctx.options.onKill and not u.fx.dropEmitted then local a=W.idle(u,ctx.pb);ctx.options.onKill(u,a.targets[1]);u.fx.dropEmitted=true;out[#out+1]=a end
    end
  end end
  return out
end
function D.bypassSeal(skillID)
  for _,e in ipairs(evidence(skillID))do
    if e.kind=='selfRevive'and e.params and e.params.bypassBleedSeal==true then return true end
  end
  return false
end
function D.reactiveHeal(ctx,E,u,out)
  if not D.enabled(ctx)or not E.has(u,'shenyou')then return end
  local own=u.camp==0 and ctx.allies or ctx.enemies
  local base=math.floor(u.maxhp*ctx.rules.status.shenyouHealingPercent/100)
  for _,v in ipairs(own)do if v.hp>0 and not F.blocksSpecialHealing(ctx,v)and not AllyTargets.blocked(ctx,u,v)then
    local n=math.min(v.maxhp-v.hp,M.heal(base,{},E.stats(ctx,v)))
    if n>0 then v.hp=v.hp+n;out[#out+1]=W.life(v,ctx.pb,'heal',n)end
  end end
end
-- Only activate original skill states needed by a participating Trump effect.
-- Ordinary battles and unrelated level-1 flat bonuses keep their old skills.
local function needed(ctx,name)
  for _,v in ipairs(ctx.allies)do if v.trumpEffects then
    for _,e in ipairs(P.forUnit(v))do local p=e.params
      if e.kind=='immune'and(p.all or p.status==name or(p.status=='allBleed'and name=='bleed')or(p.status=='buddhistSound'and name=='pig'))then return true end
      if e.kind=='damageCondition'and(p.status==name or has(p.statuses,name))then return true end
      if e.kind=='dispel'then return true end
      if e.kind=='undying'and(name=='swordCurse'or name=='bleed')then return true end
    end
  end end
  return false
end
D.needs=needed
function D.skillStates(ctx,E,u,targets,skillID,mode,hit,out)
  if not D.enabled(ctx)or(mode~='physical'and mode~='magic')then return end
  local info=B.enabled(ctx)and ctx.skillTriggers[skillID]or require('offline/TrumpSkillEvidence').evidence(skillID)
  if not info or not info.verified then return end
  for _,e in ipairs(info.effects)do if e.kind=='applyStatus'then local p=e.params
    local relevant=B.enabled(ctx)or needed(ctx,p.status)or F.enabled(ctx)
    if F.enabled(ctx)and p.status=='swordCurse'and skillID==u.skill and require('offline/FofaProfiles').one(u,'normalSword')then relevant=false end
    for _,own in ipairs(effects(u,'applyStatus'))do
      if own.params.status==p.status and ((not B.enabled(ctx)and(own.trigger=='afterUltimate'or own.trigger=='afterNormal'))
        or(own.trigger=='afterUltimate'and skillID==u.ulti)or(own.trigger=='afterNormal'and skillID==u.skill))then relevant=false end
    end
    if relevant and(p.target==nil or ATTACK_TARGETS[p.target])then
      local duration=type(e.durationRounds)=='number'and e.durationRounds or ctx.rules.status[p.status..'Duration']
      if p.status=='bleed'and not ctx.basic then duration=ctx.rules.status.baseBleedDuration end
      if duration then
        local selected={}
        for i,t in ipairs(targets)do
          if t.hp>0 and hit[i].effects[1].type~=ctx.pb.HURT_EVADE then selected[#selected+1]=t end
        end
        if p.selector then
          table.sort(selected,function(a,b)
            local ar,br=a.hp*b.maxhp,b.hp*a.maxhp;return ar==br and a.pos<b.pos or ar>br
          end)
          while #selected>p.selector.count do table.remove(selected)end
        end
        local stats=require('offline/Tasks').clone(p.stats or {})
        -- Control and elemental vulnerability are executed by the engine, not
        -- treated as numeric attack-stat fields.
        stats.cannotAct=nil;stats.incomingElementDamage=nil;stats.symbol=nil
        for _,t in ipairs(selected)do
          local options={negative=p.negative,dispellable=p.dispellable,bossImmune=p.bossImmune,
            chancePercent=p.chancePercent,sealOnDeath=p.status=='bleed'}
          if B.enabled(ctx)then options.skillID=skillID end
          if ctx.basic and p.status=='bleed'then
            options.sealOnDeath=p.sealOnDeath;options.earthIncrease=p.earthIncrease;options.basicBleed=not p.sealOnDeath
            if options.basicBleed then options.basicTickPercent=ctx.basic.parameters.bleedTickPercent end
          end
          if ctx.basic and p.status=='lightning'and skillID==11100236 then options.lightningVulnerability=ctx.basic.parameters.normalLightningVulnerability end
          E.apply(ctx,u,t,p.status,stats,duration,options,out)
        end
      end
    end
  end end
end
function D.skillDamage(ctx,E,u,target,skillID,stats)
  if not D.enabled(ctx)then return end
  for _,e in ipairs(evidence(skillID,ctx))do if e.kind=='damageCondition'then local p=e.params
    local yes=false
    for _,name in ipairs(p.targetHasAnyStatus or {})do if E.has(target,name)then yes=true end end
    if p.targetImmuneStatus then yes=E.immune(target,p.targetImmuneStatus,true)end
    if yes then stats.conditionalDamagePct=(stats.conditionalDamagePct or 0)+(p.multiplier-1)*100 end
  end end
end
return D
