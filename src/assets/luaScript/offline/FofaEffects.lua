-- v34 Fofa event adapters. Arithmetic, statuses, protocol actions and death
-- sequencing remain owned by the shared v33 engine.
local F={};local P=require('offline/FofaProfiles');local C=require('offline/FofaEffectCatalog')
local R=require('offline/FofaEffectsRules');local M=require('offline/TrumpMath')
local W=require('offline/BattleEffectWire');local T=require('offline/Tasks')
local B=require('offline/BattleSettlement')
local AllyTargets=require('offline/AllyTargetPolicy')
local V=require('offline/FofaRuntime')
local function one(u,k)return P.one(u,k)end
local function list(u,k)return P.effects(u,k)end
local function add(t,k,v)t[k]=(t[k]or 0)+v end
local function eventList(ctx,u,event)
 local e=ctx.basic and ctx.basic.events and ctx.basic.events[u]
 return e and e[event]or list(u)
end
local function contains(a,n)for _,v in ipairs(a or {})do if v==n then return true end end;return false end
local function own(ctx,u)return u.camp==0 and ctx.allies or ctx.enemies end
local function foe(ctx,u)return u.camp==0 and ctx.enemies or ctx.allies end
local function alive(a)local out={};for _,u in ipairs(a)do if u.hp>0 then out[#out+1]=u end end;return out end
local function lowestAlly(ctx,source,includeSelf)
 local lowest
 for _,unit in ipairs(own(ctx,source))do
  if unit.hp>0 and (includeSelf or unit~=source) and not AllyTargets.blocked(ctx,source,unit) then
   if not lowest or unit.hp*lowest.maxhp<lowest.hp*unit.maxhp
     or unit.hp*lowest.maxhp==lowest.hp*unit.maxhp and unit.pos<lowest.pos then
    lowest=unit
   end
  end
 end
 return lowest
end
local function row(u)return u.pos<=3 and 'front'or 'back'end
local function param(ctx,k)local v=ctx.saved.fofaRules.parameters[k];assert(v~=nil,'缺失佛法参数：'..k);return v end
function F.enabled(ctx)return ctx and ctx.fofa==true end
function F.blocksSpecialHealing(ctx,u)
 local b=u.fx and u.fx.statuses and u.fx.statuses.dongcha
 return F.enabled(ctx)and b and b.options.blockSpecialHealing==true
end
function F.open(ctx)
 V.open(ctx)
 local saved=ctx.saved;local found=false
 for _,u in ipairs(ctx.allies)do if u.fofaEffects then
  if B.enabled(ctx)then P.bind(u,u.fofaPreparation)else P.validatePrepared(u,u.fofaPreparation)end;u.fofaPreparation=nil
  if u.fofaEffects.enabled then found=true end end end
 if B.enabled(ctx)then for _,u in ipairs(ctx.enemies)do if u.fofaEffects then P.bind(u);if u.fofaEffects.enabled then found=true end end end end
 if not found then return false end
 if not saved.fofaRules then assert(saved.round==0,'旧战斗缺少佛法规则快照，不能注入新效果');saved.fofaRules=T.clone(R)end
 assert(saved.fofaRules.version==1 and type(saved.fofaRules.parameters)=='table','佛法规则快照无效')
 -- v34-1 omitted Bull's vague normal-skill increase. Repair only that known
 -- snapshot format, including a challenge retained after a failed attempt.
 if saved.fofaRules.revision=='v34-1' and saved.fofaRules.parameters.bullNormalIncrease==nil then
  saved.fofaRules.parameters.bullNormalIncrease=R.parameters.bullNormalIncrease
  saved.fofaRules.revision=R.revision
 end
 local ranges={whiteDragonUltimateIncrease={0,100},bullNormalIncrease={0,100},liuboLeihuoDuration={1,6}}
 for k,r in pairs(ranges)do local n=saved.fofaRules.parameters[k]
  assert(type(n)=='number'and n%1==0 and n>=r[1]and n<=r[2],'佛法参数范围无效：'..k)
 end
 assert(type(saved.fofaRules.parameters.normalSwordDispellable)=='boolean','普通剑阵可驱散参数无效')
 for k in pairs(saved.fofaRules.parameters)do assert(ranges[k]or k=='normalSwordDispellable','未知佛法参数')end
 for _,character in pairs(C.data)do for _,stage in ipairs(character.stages)do for _,effect in ipairs(stage.effects)do
  if effect.kind=='normalVague' or effect.kind=='ultimateVague' then
   assert(saved.fofaRules.parameters[effect.parameter]~=nil,'缺失佛法参数：'..effect.parameter)
  end
 end end end
 for k,v in pairs(R.policies)do assert(saved.fofaRules.policies[k]==v,'佛法计算策略尚未实现：'..k)end
 for k in pairs(saved.fofaRules.policies)do assert(R.policies[k],'未知佛法计算策略')end
 ctx.fofa=true
 if V.enabled(ctx)then
  ctx.fofaRuneFamilies={}
  for _,group in ipairs({ctx.allies,ctx.enemies})do for _,u in ipairs(group)do
   for _,e in ipairs(list(u,'runeTargetMultiplier'))do ctx.fofaRuneFamilies[e.runeName]=V.runeFamily(e.runeName)end
  end end
 end
 return true
end
function F.extra(ctx,u,new)
 if not F.enabled(ctx)then return end
 local f=u.fx
 if f.fofaExtra==nil then
  assert(new,'旧战斗缺少佛法有效属性快照')
  f.fofaExtra=u.fofaEffects and P.extraHp(u.fofaEffects,u.maxhp)or 0
  f.fofaAtk=u.fofaEffects and require('offline/RuneProfile').attackExtra(u.fofaEffects.rune,u.atk)or 0
 end
 assert(f.fofaExtra==(u.fofaEffects and P.extraHp(u.fofaEffects,u.maxhp)or 0)
  and(f.fofaAtk or 0)==(u.fofaEffects and require('offline/RuneProfile').attackExtra(u.fofaEffects.rune,u.atk)or 0),'佛法有效属性快照不一致')
 u.maxhp=u.maxhp+f.fofaExtra;u.atk=u.atk+(f.fofaAtk or 0)
 if new and u.hp>0 then u.hp=u.hp+f.fofaExtra end
end
function F.immune(u,name)
 for _,e in ipairs(list(u,'immune'))do if e.status==name then return true end end;return false
end
function F.stats(ctx,E,u,other,out)
 if not F.enabled(ctx)then return end
 local round=ctx.saved.round
 for _,e in ipairs(eventList(ctx,u,'stats'))do local k=e.kind
  if k=='stats'then for field,n in pairs(e)do if type(n)=='number'and field~='stage'then add(out,field,n)end end
  elseif k=='runeCondition'then for field,n in pairs(e.values)do if field~='hp'and field~='finalHpPct'then add(out,field,n)end end
  elseif k=='roundGrowth'then add(out,'damagePct',math.min(round,e.rounds)*e.step)
  elseif k=='roundRegenGrowth'then add(out,'damagePct',(u.fx.fofaGrowth or 0)*e.damageStep)
  elseif k=='opening'and round<=e.rounds then add(out,'damagePct',e.damage or 0);add(out,'healingPct',e.healing or 0)
  elseif k=='hiddenOpening'and E.has(u,'hidden')then add(out,'damagePct',e.damage)
  elseif k=='negativeCritical'and other then for _,b in pairs(other.fx.statuses)do if b.negative then add(out,'critDamagePct',e.extra);break end end
  elseif k=='hpAttack'then local pct=e.maximum*u.hp/u.maxhp;add(out,'physicalAttackPct',pct);add(out,'magicAttackPct',pct)
  elseif k=='enemyCountPower'then add(out,'damagePct',math.min(#alive(foe(ctx,u)),e.maximum)*e.damageMaximum/e.maximum)
  end
 end
 if u.fofaEffects then add(out,'finalDamage',P.rune(u).finalDamage)end
 -- Stage-one auras follow the established frozen-roster lifetime. Only effects
 -- explicitly saying death cancels them (rowGuard) add a live-owner condition.
 if ctx.basic and ctx.basic.auras then
  for _,entry in ipairs(ctx.basic.auras)do
   local e=V.enabled(ctx)and entry.effect or entry
   local camp=V.enabled(ctx)and entry.camp or 0
   if u.prof==e.prof and((e.scope=='allies'and u.camp==camp and not u.buddy)or(e.scope=='enemies'and u.camp~=camp))then add(out,e.field,e.value)end
  end
 else
 local seen={}
 for _,source in ipairs(ctx.allies)do if not source.buddy and source.fofaEffects then
  local ch=source.fofaEffects.characterID
  if not seen[ch]then seen[ch]=true
   for _,e in ipairs(list(source,'aura'))do
    if u.prof==e.prof and((e.scope=='allies'and u.camp==0 and not u.buddy)or(e.scope=='enemies'and u.camp==1))then add(out,e.field,e.value)end
   end
  end
 end end
 end
 if not ctx.basic and other and E.has(u,'bleed')then
  local b=u.fx.statuses.bleed
  if other.prof==5 and b.options.earthIncrease then
   -- Override the inherited bleed vulnerability, not add it a second time.
   add(out,'elementReductionPct',ctx.rules.status.bleedEarthDamagePercent-b.options.earthIncrease)
  end
 end
 local rage=u.fx.statuses.teamRage
 if rage and other then
  -- Effective penetration is applied to the defender after shared resistance
  -- clamping by damageStats, so 100 points may make resistance negative.
 end
end
function F.damageStats(ctx,E,u,t,ulti,mode,id,a,b)
 if not F.enabled(ctx)then return end
 local bound=B.enabled(ctx)and ctx.skillTriggers[id]
 local evidence=bound or (not B.enabled(ctx)and require('offline/TrumpSkillEvidence').evidence(id))or{}
 local function already(status)
  for _,v in ipairs(evidence.verified and evidence.effects or {})do
   if v.kind=='damageCondition'and v.params and v.params.targetImmuneStatus==status then return true end
  end;return false
 end
 for _,e in ipairs(eventList(ctx,u,'damage'))do local k=e.kind
  if k=='healing'then -- handled only in healing, never damage
  elseif k=='normalIncrease'and not ulti then add(a,'damagePct',e.percent)
  elseif k=='normalVague'and not ulti then add(a,'damagePct',param(ctx,e.parameter))
  elseif k=='ultimateVague'and ulti then add(a,'ultimatePct',param(ctx,e.parameter))
  elseif k=='targetElementMultiplier'and contains(e.profs,t.prof)then add(a,'conditionalDamagePct',(e.multiplier-1)*100)
  elseif k=='immuneTargetMultiplier'and ulti and E.immune(t,e.status,true)and not already(e.status)then add(a,'conditionalDamagePct',(e.multiplier-1)*100)
  elseif k=='undyingStrike'and ulti then
   local match=false;for _,s in ipairs(e.statuses)do if E.has(t,s)then match=true end end
   local inSkill=false;for _,v in ipairs(evidence.verified and evidence.effects or {})do if v.kind=='damageCondition'and v.params and v.params.targetHasAnyStatus then inSkill=true end end
   if match and not inSkill then add(a,'conditionalDamagePct',e.percent)end
  elseif k=='runeTargetMultiplier'and ulti and t.fofaEffects and P.rune(t).special then
   local rd=rune_desc[P.rune(t).special]
   local match=V.enabled(ctx)and ctx.fofaRuneFamilies[e.runeName][P.rune(t).special]
    or not V.enabled(ctx)and rd and rd.Name==e.runeName
   if match then add(a,'conditionalDamagePct',(e.multiplier-1)*100)end
  elseif k=='fireCountUltimate'and ulti then
   local n=0;for _,v in ipairs(own(ctx,u))do if not v.buddy and v.prof==e.prof then n=n+1 end end
   add(a,'ultimatePct',math.min(e.maximum,math.max(e.minimum,n))*e.perMember)
  end
 end
 for _,e in ipairs(list(t,'opening'))do if ctx.saved.round<=e.rounds and e.skillReduction then add(a,'conditionalDamagePct',-e.skillReduction)end end
 if E.has(u,'teamRage')then
  local x=u.fx.statuses.teamRage.options.resistanceIgnore or 0
  add(b,'physicalResistPct',-x);add(b,'magicResistPct',-x)
 end
 for _,source in ipairs(own(ctx,t))do if source.hp>0 and not source.buddy then
  for _,e in ipairs(list(source,'diverseGuard'))do
   if ulti and ctx.saved.round<=e.rounds then
    local seen,n={},0
    for _,v in ipairs(own(ctx,t))do if not v.buddy then seen[v.prof]=true;n=n+1 end end
    local distinct=0;for _ in pairs(seen)do distinct=distinct+1 end
    if n==e.count and distinct==e.count then add(a,'conditionalDamagePct',-e.ultimateReduction);return end
   end
  end
 end end
end
function F.reduction(ctx,E,u,t,mode,special)
 if not F.enabled(ctx)then return 0 end
 local n=0;local guards={}
 local weakness=t.fx.statuses.weakness
 -- Original buff 1112 uses effect 51 (incoming damage), not effects 1/3
 -- (physical/magic resistance). Preserve -40 in its own reduction bucket.
 if weakness then n=n+(weakness.stats.damageReductionPct or 0)end
 for _,source in ipairs(own(ctx,t))do if source.hp>0 and not source.buddy then
  for _,e in ipairs(list(source,'rowGuard'))do if row(t)==e.row and mode==e.mode then guards[e.row..e.mode]=e.percent end end
 end end
 for _,v in pairs(guards)do n=n+v end
 for _,e in ipairs(eventList(ctx,t,'reduction'))do local k=e.kind
  if k=='opening'and ctx.saved.round<=e.rounds then n=n+(e.allReduction or 0)
  elseif k=='elementGuard'and not special and contains(e.profs,u.prof)then n=n+e.percent
  elseif k=='selfRowGuard'and not special and row(t)==e.row then n=n+e.percent
  elseif k=='roundGuard'and not special then n=n+math.min(e.cap,e.step*ctx.saved.round)
  elseif k=='hpGuard'and not special then n=n+(t.hp*100<t.maxhp*e.threshold and e.minimum or e.minimum+(e.maximum-e.minimum)*(t.hp*100/t.maxhp-e.threshold)/(100-e.threshold))
  elseif k=='enemyCountPower'and not special then n=n+math.min(#alive(foe(ctx,t)),e.maximum)*e.reductionMaximum/e.maximum
  end
 end
 return math.min(100,math.max(-100,n))
end
function F.damage(ctx,E,u,t,amount,mode,ulti,critical,miss,sourceStats,targetStats,intrinsicExtra)
 if miss then return amount end
 if not F.enabled(ctx)then return amount+(intrinsicExtra or 0)end
 -- Appended damage is a distinct ignore-defense component; original % and
 -- PvP divisor are preserved. It is not multiplied by attack or final damage.
 local immune=one(t,'immuneAppended')
 local extra=not immune and (intrinsicExtra or 0) or 0
 if not ulti and not immune then for _,e in ipairs(list(u,'normalHpExtra'))do
  local x=u.hp*e.percent/100/(ctx.options.pvp and e.pvpDivisor or 1)
  if e.critical and critical then
   local factor=ctx.rules.criticalBasePercent
   if V.enabled(ctx)then
    assert(sourceStats and targetStats,'追加暴击缺少本次命中的属性')
    factor=math.max(100,factor+(sourceStats.critDamagePct or 0)-(targetStats.critDamageReductionPct or 0))
   end
   x=x*factor/100
  end
  extra=extra+x
 end end
 if E.has(t,'thunderShield')and mode=='physical'then amount=0 end
 amount=amount*math.max(0,100-F.reduction(ctx,E,u,t,mode,false))/100
 extra=extra*math.max(0,100-F.reduction(ctx,E,u,t,mode,true))/100
 local fixed=t.fofaEffects and P.rune(t).finalReduction or 0
 return math.max(0,math.floor(amount+extra-fixed))
end
function F.healStats(ctx,u,ulti,a)
 if not F.enabled(ctx)then return end
 for _,e in ipairs(list(u,'healing'))do if e.skill=='both'or(e.skill=='normal'and not ulti)or(e.skill=='ultimate'and ulti)then add(a,'healingPct',e.percent)end end
end
function F.targets(ctx,E,S,u,targets,ownTeam,enemyTeam,ulti,mode,rand,skill)
 if not F.enabled(ctx)then return targets end
 ctx.biyueTarget=ulti and mode=='heal' and one(u,'extraBiyue') and lowestAlly(ctx,u,false) or nil
 for _,e in ipairs(list(u,'healing'))do if mode=='heal'and(e.skill=='both'or e.skill=='normal'and not ulti)then
  -- Original Fofa changes only count; share the same legal pool and current
  -- effective-HP triage as normal/ultimate healing on either camp.
  targets=S.healingTargets(skill,u,ownTeam,e.count)
 end end
 if ulti and one(u,'runeTargetMultiplier')then
  local candidates={};for _,v in ipairs(S.alive(enemyTeam))do if not contains(targets,v)then candidates[#candidates+1]=v end end
  -- Original default single-target attack order, not a fresh random draw.
  if V.enabled(ctx)then candidates=require('offline/NormalTargets').select(u,candidates)
  else table.sort(candidates,function(a,b)return a.pos<b.pos end)end
  if #candidates>0 then targets[#targets+1]=candidates[1]end
 end
 return targets
end
function F.visible(ctx,E,team)
 if not F.enabled(ctx)then return team end
 local out={};for _,u in ipairs(team)do if not E.has(u,'hidden')then out[#out+1]=u end end;return out
end
function F.status(ctx,E,source,target,name,values,duration,options)
 if not F.enabled(ctx)or not source then return values,duration,options end
 values=T.clone(values or {});options=T.clone(options or {})
 local e
 if name=='mingzhou'then e=one(source,'blessing');if e then values.physicalResistPct=e.percent;values.magicResistPct=e.percent;duration=e.duration end
 elseif name=='jielv'then e=one(source,'jielvUpgrade');if e then for k,n in pairs(values)do values[k]=n*(100+e.increase)/100 end end
 elseif name=='swordCurse'then e=one(source,'swordUpgrade');if e then
  -- The Fofa skill's explicit -75/-30 table already includes the upgrade.
  values={receivedHealingPct=-75,physicalAttackPct=-30,magicAttackPct=-30};duration=e.duration
 end
 elseif name=='rongjia'then e=one(source,'rongjiaUpgrade');if e then values.tenacityPct=e.tenacity;values.hitPct=e.hit;duration=e.duration end
 elseif name=='lightning'then e=one(source,'lightningUpgrade');if e and(not B.enabled(ctx)or options.skillID==source.ulti)then duration=e.duration end end
 if name=='douzhan'then e=one(source,'reviveUpgrade');if e and e.status=='douzhan'then
  duration=e.duration;options.keepDeath=e.keepDeath;options.dispellable=e.dispellable
 end end
 if name=='dongcha'then
  if V.enabled(ctx)and ctx.basicAction and ctx.basicAction.source==source and ctx.basicAction.id==source.ulti then
   local upgrade=one(source,'ultimateStatus')
   if upgrade and upgrade.status==name then duration=upgrade.duration;values=T.clone(upgrade.stats)end
  end
  if one(source,'dongchaSpecialHealBlock')then options.blockSpecialHealing=true end
 end
 return values,duration,options
end
function F.afterStatus(ctx,E,source,target,name,options,out)
 if not F.enabled(ctx)then return end
 if name=='biyue' and source==target and ctx.biyueTarget then
  local ally=ctx.biyueTarget
  ctx.biyueTarget=nil
  local b=target.fx.statuses[name]
  E.apply(ctx,source,ally,name,b.stats,b.expires-ctx.saved.round+1,options,out)
 end
 if name=='shenyou'and source and one(source,'extraShenyou')and not options.fofaExtra then
  -- TargetLogic 17 has already selected max-HP and lowest-ratio recipients
  -- BEFORE healing. Re-ranking here after healing used to add a third unit.
  local action=ctx.basicAction
  if V.enabled(ctx)and action and action.source==source then
   local skill=card_active_skill_desc[action.id]
   if skill and skill.Target==1 and skill.TargetLogic==17 then return end
  end
  local candidates=alive(AllyTargets.pool(ctx,source,own(ctx,source)));table.sort(candidates,function(a,b)local x,y=a.hp*b.maxhp,b.hp*a.maxhp;return x==y and a.pos<b.pos or x<y end)
  local v=candidates[1];if v and v~=target then local p=T.clone(options);p.fofaExtra=true
   local b=target.fx.statuses[name];E.apply(ctx,source,v,name,b.stats,b.expires-ctx.saved.round+1,p,out)
  end
 end
end
function F.dispel(ctx,E,source,target,negative,out,limit)
 if ctx.basic and not require('offline/BasicSkillEffects').dispelOnce(ctx,target,negative)then return end
 local names={};for name,b in pairs(target.fx.statuses)do if b.dispellable and b.negative==negative then names[#names+1]=name end end
 table.sort(names);local removed=false
 for i,name in ipairs(names)do
  E.remove(ctx,target,name,out);removed=true
  if limit and i>=limit then break end
 end
 if removed and not negative and source.camp~=target.camp then
  for _,owner in ipairs(own(ctx,target))do local e=one(owner,'dispelBlessing')
   if owner.hp>0 and e then E.apply(ctx,owner,target,'mingzhou',{physicalResistPct=e.percent,magicResistPct=e.percent},e.duration,{negative=false,fofaExact=true},out);break end
  end
 end
end
local function heal(ctx,E,u,n,out,special)
 if u.hp<=0 or special and F.blocksSpecialHealing(ctx,u)then return end
 n=math.min(u.maxhp-u.hp,math.max(0,math.floor(n)))
 if n>0 then u.hp=u.hp+n;out[#out+1]=W.life(u,ctx.pb,'heal',n)end
end
function F.low(ctx,E,u,out)
 if not F.enabled(ctx)or u.hp<=0 then return end
 local e=one(u,'lowInvincible')
 if e and u.hp*100<u.maxhp*e.threshold and not u.fx.uses.fofaInvincible then
  u.fx.uses.fofaInvincible=true;E.apply(ctx,u,u,'invincible',{},e.duration,{negative=false,invincible=true},out)
 end
end
function F.begin(ctx,E,out)
 if not F.enabled(ctx)then return end
 -- Resolve opening invisibility before any ally producer, independent of slot.
 if AllyTargets.enabled(ctx)and ctx.saved.round==1 then
  for _,u in ipairs(ctx.units)do if u.hp>0 and not u.fx.fofaStarted then
   for _,e in ipairs(list(u,'hiddenOpening'))do E.apply(ctx,u,u,'hidden',{},e.duration,{negative=false,clearOnRevive=true},out)end
  end end
  F.updateHidden(ctx,E,out)
 end
 for _,u in ipairs(ctx.units)do if u.hp>0 and not u.fx.fofaStarted then
  u.fx.fofaStarted=true
  if ctx.saved.round==1 then for _,e in ipairs(list(u))do
   if e.kind=='hiddenOpening'then if not AllyTargets.enabled(ctx)then E.apply(ctx,u,u,'hidden',{},e.duration,{negative=false,clearOnRevive=true},out)end
   elseif e.kind=='thunderShield'then for _,v in ipairs(own(ctx,u))do if v.hp>0 and not v.buddy and v.prof==e.prof then
    E.apply(ctx,u,v,'thunderShield',{},e.duration,{negative=false,dispellable=e.dispellable,keepDeath=e.keepDeath,deathPercent=e.deathCurrentHpPercent,deathCap=e.deathCap},out)
   end end
   elseif e.kind=='teamRage'then for _,v in ipairs(own(ctx,u))do if v.hp>0 and not v.buddy then
    E.apply(ctx,u,v,'teamRage',{dodgePct=e.dodge},e.duration,{negative=false,dispellable=e.dispellable,keepDeath=e.keepDeath,resistanceIgnore=e.resistanceIgnore},out)
   end end end
  end end
 end end
 F.updateHidden(ctx,E,out)
end
function F.updateHidden(ctx,E,out)
 if not F.enabled(ctx)then return end
 for _,u in ipairs(ctx.units)do if E.has(u,'hidden')then
  local others=0;for _,v in ipairs(own(ctx,u))do if v~=u and v.hp>0 then others=others+1 end end
  if others==0 then E.remove(ctx,u,'hidden',out)end
 end end
end
function F.onRevive(ctx,E,u,out)
 u.fx.deathHandled=nil
 if not F.enabled(ctx)then return end
 u.fx.fofaGrowth=0
 local remove={};for name,b in pairs(u.fx.statuses)do if b.options.clearOnRevive then remove[#remove+1]=name end end
 table.sort(remove);for _,n in ipairs(remove)do E.remove(ctx,u,n,out)end
 -- Some original icons (e.g. 明咒) have IsDeadKeep=0 even when Fofa
 -- explicitly preserves the effect. Re-announce the retained state after the
 -- real REBORN event, so the native client cannot silently clear its icon.
 local kept={};for name,b in pairs(u.fx.statuses)do if b.options.keepDeath and card_buff_desc[b.buffID].IsDeadKeep==0 then kept[#kept+1]=name end end
 table.sort(kept);for _,name in ipairs(kept)do out[#out+1]=W.status(u,ctx.pb,'add',u.fx.statuses[name].buffID)end
end
function F.revive(ctx,E,u,timing,out)
 if not F.enabled(ctx)or timing~='immediate'then return false end
 for _,e in ipairs(list(u,'selfRevive'))do
  local key='fofaRevive:'..e.stage;local limit=u.fx.uses[key]or 0
  if limit<e.limit and(not E.has(u,'seal')or e.unsealable)and M.roll(e.chance,ctx.rand,ctx.rules)then
   u.fx.uses[key]=limit+1;u.hp=math.max(1,math.floor(u.maxhp*e.hpPercent/100));u.fx.pendingRevive=nil
   out[#out+1]=W.life(u,ctx.pb,'reborn',u.hp);F.onRevive(ctx,E,u,out)
   if e.status then
    local op={negative=false,dispellable=e.dispellable,keepDeath=e.keepDeath}
    if B.enabled(ctx)and require('offline/StatusPolicy').exclusiveRevive(u,e)then op.exclusiveDouzhan=1 end
    E.apply(ctx,u,u,e.status,e.stats or {},e.duration,op,out)
   end
   return true
  end
 end;return false
end
function F.reviveAmount(ctx,u,target,amount)
 local e=F.enabled(ctx)and one(u,'reviveUpgrade');return e and math.floor(target.maxhp*e.hpPercent/100)or amount
end
function F.afterRevive(ctx,E,u,target,out)
 target.fx.deathHandled=nil
 if not F.enabled(ctx)then return end
 F.onRevive(ctx,E,target,out);local e=one(u,'reviveUpgrade')
 if e and e.status and(not B.enabled(ctx)or not E.produces(u,e.status,false,'afterRevive'))then
  E.apply(ctx,u,target,e.status,{},e.duration,{negative=false,dispellable=e.dispellable,keepDeath=e.keepDeath},out)
 end
end
function F.death(ctx,E,killer,u,out,onKill,depth)
 if not F.enabled(ctx)then return end
 for _,e in ipairs(list(u,'deathStatus'))do for _,t in ipairs(foe(ctx,u))do if t.hp>0 then
  local values=e.status=='weakness'and{damagePct=e.damage,damageReductionPct=e.damageReduction,tenacityPct=e.tenacity}or{}
  E.apply(ctx,u,t,e.status,values,e.duration,{negative=true,dispellable=e.dispellable,bossImmune=e.bossImmune,
   fixed=e.fixed,maxHpPercent=e.maxHpPercent,cap=e.cap,sealOnDeath=e.seal,fofaBleed=true},out)
 end end end
 local shield=u.fx.statuses.thunderShield
 if shield and killer and killer.hp>0 then
  -- Original says reflection on death, not immunity/reflection on every hit.
  local names={};for name,b in pairs(u.fx.statuses)do if b.negative and name~='seal'then names[#names+1]=name end end
  table.sort(names);for _,name in ipairs(names)do local b=u.fx.statuses[name];local op=T.clone(b.options)
   op.reflected=true;op.fofaExact=true
   local applied=E.apply(ctx,u,killer,name,b.stats,math.max(1,b.expires-ctx.saved.round+1),op,out)
   if applied and killer.fx.statuses[name]then killer.fx.statuses[name].sourceAtk=b.sourceAtk end
  end
  local n=math.min(killer.hp,math.floor(killer.hp*shield.options.deathPercent/100),shield.options.deathCap)
  if B.enabled(ctx)then n=B.protect(ctx,E,u,killer,n,'reflection')
  elseif E.has(killer,'invincible')then n=0 end
  killer.hp=killer.hp-n;local a=W.life(killer,ctx.pb,'hurt',n);out[#out+1]=a
  if killer.hp<=0 then require('offline/TrumpStatusEngine').death(ctx,E,u,killer,a.targets[1],out,onKill,depth)end
 end
end
function F.beforeDeath(ctx,E,u,t,mode,critical,miss,out,converted)
 if B.enabled(ctx)and converted then return end
 if not F.enabled(ctx)or miss or not critical or(mode~='physical'and mode~='magic')then return end
 local d=one(t,'criticalWaterShield');if d and t.hp>0 then E.apply(ctx,t,t,'waterShield',{},d.duration,{negative=false},out)end
 d=one(t,'criticalBlessing');if d then E.apply(ctx,t,t,'mingzhou',{physicalResistPct=d.percent,magicResistPct=d.percent},d.duration,{negative=false,keepDeath=d.keepDeath,fofaExact=true},out)end
end
function F.afterTarget(ctx,E,u,t,ulti,mode,critical,miss,amount,converted,id,out)
 if not F.enabled(ctx)or miss then return end
 if id==11100257 and t.hp>0 then
  F.dispel(ctx,E,u,t,false,out)
  E.apply(ctx,u,t,'karmicBurden',{damagePct=-10,healingPct=-20},1,{negative=true,chancePercent=60},out)
 elseif id==11721311 and mode=='heal'and t.hp>0 then
  local attack=ctx.basicAction and ctx.basicAction.attack or require('offline/TrumpStatusEngine').attack(u,ctx)
  F.dispel(ctx,E,u,t,true,out,1)
  E.apply(ctx,u,t,'waterShield',{},2,{negative=false,absorbRemaining=math.floor(attack*1.5)},out)
 end
 local producer=C.skillSupport[id]
 if producer and mode=='heal'and t.hp>0 then
  E.apply(ctx,u,t,producer.status,{criticalPct=producer.criticalPct},param(ctx,producer.durationParameter),{negative=false},out)
 end
 local attack=mode=='physical'or mode=='magic'
 if attack and amount>0 and not converted and t.hp>0 then
  local d=one(t,'hitDodge');if d then E.apply(ctx,t,t,'fofaDodge',{dodgePct=d.percent},d.duration,{negative=false,dispellable=true},out)end
 end
 if attack then
  local r=one(t,'reflect')
  if r and u.hp>0 then
   local n=math.floor(math.min(u.maxhp*r.attackerMaxHpPercent/100,t.maxhp*r.selfMaxHpCapPercent/100))
   n=math.floor(n*(100-F.reduction(ctx,E,t,u,'physical',true))/100)
   if B.enabled(ctx)then n=B.protect(ctx,E,t,u,n,'reflection')
   elseif E.has(u,'invincible')then n=0 end
   n=math.min(n,u.hp);u.hp=u.hp-n;local a=W.life(u,ctx.pb,'hurt',n);out[#out+1]=a
   if u.hp==0 then require('offline/TrumpStatusEngine').death(ctx,E,t,u,a.targets[1],out,ctx.options.onKill)else F.low(ctx,E,u,out)end
  end
 end
 if attack and t.hp>0 then
  if one(u,'attackDispel')then F.dispel(ctx,E,u,t,false,out)end
  if ulti then for _,e in ipairs(list(u,'ultimateStatus'))do
   -- The corresponding Trump producer owns the final values and duration.
   -- Do not emit a second intermediate status from the Fofa adapter.
   if not B.enabled(ctx)or not E.produces(u,e.status,true,'afterAction')then
    E.apply(ctx,u,t,e.status,e.stats,e.duration,{negative=true},out)
   end
  end end
  if (not ulti and (one(u,'normalDispel') or one(u,'normalHealLowest'))) or (ulti and one(u,'ultimateDispel'))then
   F.dispel(ctx,E,u,t,false,out)
  end
  if not ulti then
   -- The evolved normal attack owns its Dongcha application. F.status attaches
   -- the existing special-healing block; active direct healing stays untouched.
   if u.skill==11730112 and one(u,'dongchaSpecialHealBlock')then
    E.apply(ctx,u,t,'dongcha',{damagePct=-50},2,{negative=true,bossImmune=true},out)
   end
   if one(u,'normalSword')then E.apply(ctx,u,t,'swordCurse',{receivedHealingPct=-75,physicalAttackPct=-30,magicAttackPct=-30},30,{negative=true,dispellable=param(ctx,'normalSwordDispellable'),fofaNormalSword=true},out)end
   local e=one(u,'normalHpExtra');if e and e.dispelChance and M.roll(e.dispelChance,ctx.rand,ctx.rules)then F.dispel(ctx,E,u,t,false,out)end
   e=one(u,'normalBleed');if e then E.apply(ctx,u,t,'bleed',{},e.duration,{negative=true,dispellable=true,fixed=e.fixed,earthIncrease=e.earthIncrease,sealOnDeath=true,fofaBleed=true},out)end
   e=one(u,'normalLightning');if e then
    E.apply(ctx,u,t,'lightning',{},e.duration or param(ctx,e.parameter),{negative=true,chancePercent=e.chance},out)
    if M.roll(e.dispelChance,ctx.rand,ctx.rules)then F.dispel(ctx,E,u,t,false,out)end
   end
  end
 end
 if mode=='heal'and not ulti and t.hp>0 then local e=one(u,'normalBlessing')
  if e then E.apply(ctx,u,t,'mingzhou',{physicalResistPct=e.percent,magicResistPct=e.percent},e.duration,{negative=false,chancePercent=e.chance,fofaExact=true},out)end
 end
end
function F.afterAction(ctx,E,u,targets,ulti,mode,total,out)
 if not F.enabled(ctx)then return end
 if not ulti and(mode=='physical'or mode=='magic')then
  local leech=one(u,'normalLeech')
  if leech then heal(ctx,E,u,total*leech.percent/100,out,true)end
  local extra=one(u,'normalHealLowest')
  local target=extra and lowestAlly(ctx,u,true)
  if u.hp>0 and target then
   local sourceStats,targetStats=E.stats(ctx,u,target),E.stats(ctx,target,u)
   F.healStats(ctx,u,false,sourceStats)
   local attack=ctx.basicAction and ctx.basicAction.attack or require('offline/TrumpStatusEngine').attack(u,ctx)
   local amount=M.heal(attack*extra.percent/100,sourceStats,targetStats)
   heal(ctx,E,target,amount,out,false)
  end
 end
 ctx.biyueTarget=nil
 F.updateHidden(ctx,E,out)
end
function F.finish(ctx,E,out)
 if not F.enabled(ctx)then return end
 for _,u in ipairs(ctx.units)do if u.hp>0 then
  local e=one(u,'roundRegenGrowth');if e then
   heal(ctx,E,u,u.maxhp*e.healPercent/100,out,true);u.fx.fofaGrowth=(u.fx.fofaGrowth or 0)+1
  end
 end end
 F.updateHidden(ctx,E,out)
end
function F.describe(d,i,resID)
 return d.LevelEffectDesc[i]
end
return F
