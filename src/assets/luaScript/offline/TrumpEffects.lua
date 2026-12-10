local TrustWork=require('offline/TrustWork')
-- Trump-only combat runtime. Immutable profiles and mutable per-instance state
-- are deliberately separate; the outer battle transaction owns persistence.
local E={version=1}
local P=require('offline/TrumpProfiles')
local C=require('offline/TrumpEffectCatalog')
local M=require('offline/TrumpMath')
local R=require('offline/TrumpEffectsRules')
local W=require('offline/BattleEffectWire')
local D=require('offline/TrumpStatusEngine')
local F=require('offline/FofaEffects')
local AllyTargets=require('offline/AllyTargetPolicy')
local Z=require('offline/ZhenyuanEffects')
local B=require('offline/BattleSettlement')
local K=require('offline/BasicSkillEffects')
local Practice=require('offline/PracticeCombat')
local JS=require('offline/JinshenEffects')
local function clone(t)return require('offline/Tasks').clone(t)end
local function uint(n)return type(n)=='number'and n%1==0 and n>=0 and n<=9007199254740991 end
local function add(t,k,n)t[k]=(t[k]or 0)+n end
local function contains(a,n)for _,v in ipairs(a or {})do if v==n then return true end end;return false end
local function living(a)local out={};for _,v in ipairs(a)do if v.hp>0 then out[#out+1]=v end end;return out end
local function effects(u,kind)return P.forUnit(u,kind)end
local function all(u)return P.forUnit(u)end
local function stat(t,values)
  for k,v in pairs(values or {})do
    if k=='criticalPct'then add(t,'critPct',v)
    elseif k=='receivedHealingPct'then add(t,'receivedHealPct',v)
    elseif k=='activeHealingPct'then add(t,'activeHealDownPct',-v)
    elseif k=='criticalExtraDamagePct'then add(t,'critDamagePct',v)
    else add(t,k,v)end
  end
end
local buffs={jianglong=1120,mingzhou=1092,jielv=1093,shenyou=1123,biyue=1016,leihuo=1033,
  douzhan=1089,enci=1001,waterShield=1124,invincible=1122,jinling=1032,
  dongcha=1127,kuangyi=1033,fengxing=1097,bleed=1096,seal=1027,
  swordCurse=1083,pig=1010,buddhistSound=1010,immortal=1119,karmicBurden=1130,raidSuppress=1112,
  rongjia=1053,pojia=1036,lightning=1070,root=1110,hidden=1080,thunderShield=1121,weakness=1112,teamRage=1033,fofaDodge=1097,cifu=1113}
local function key(ctx,u)
  return u.camp==0 and ('i:'..assert(u.instID))or ('e:'..ctx.stage..':'..u.pos)
end
E.key=key
local function unitProf(u)
  if u.prof then return u.prof end
  if u.camp==1 and card_monster_desc and card_monster_desc[u.resid]then return card_monster_desc[u.resid].Prof end
  local h=card_hero_desc[u.resid]
  if not h and card_monster_desc and card_monster_desc[u.resid]then
    local d=card_monster_desc[u.resid];h=card_hero_desc[d.HeroResID4MonsterImage]
  end
  return h and h.Prof or 0
end
local function sameSource(u,a)
  return u.camp==0 and u.trumpEffects and
    u.trumpEffects.characterID==a.sourceCharacterID and #all(u)>0
end
-- A continued wave carries final remaining HP but starts with pre-bonus maxHP.
-- Restore group -> Fofa -> aura in the existing order; only this completed
-- boundary may compare remaining HP with the effective maximum. Never clamp.
local function validateHealth(u)
  assert(uint(u.hp) and uint(u.maxhp) and u.maxhp>0,'本场生命数值无效')
  assert(u.hp<=u.maxhp,'剩余生命超出本场最大生命')
end
local function finishHealth(ctx,u)
  require('offline/PowerFieldCombat').apply(ctx,u)
  validateHealth(u)
end
local function restoreInactive(ctx)
  for _,group in ipairs({ctx.allies,ctx.enemies})do for _,u in ipairs(group)do
    require('offline/TeamGroups').applyInactive(ctx,u)
    finishHealth(ctx,u)
  end end
end
function E.open(allies,enemies,saved,pb,rand,options)
  options=options or {};local ctx={allies=allies,enemies=enemies,saved=saved,pb=pb,rand=rand,
    options=options,stage=options.stage or 1,active=false,auras={},units={},initialActions={}}
  AllyTargets.open(ctx)
  -- Missing marker is a pre-v50 challenge: preserve its targeting for all waves.
  ctx.normalTargetVersion=require('offline/NormalTargets').rule(saved)
  require('offline/PowerFieldCombat').validate(options.powerField)
  require('offline/PowerFieldCombat').validate(options.enemyPowerField)
  require('offline/CardTalents').open(ctx)
  local practiceActive=Practice.open(ctx)
  if practiceActive or options.putian or options.journeyStats or options.realmRaid then ctx.active=true end
  if saved==nil then -- A pre-v33 live battle stays on its frozen old rules.
    for _,group in ipairs({allies,enemies})do for _,u in ipairs(group)do validateHealth(u)end end
    return ctx
  end
  assert(saved.version==E.version and uint(saved.round)and type(saved.units)=='table','法宝战斗缓存版本或回合无效')
  ctx.rules=require('offline/TrumpRuleConfig').attach(saved)
  -- v94: 金身战斗效果（快照缺失=旧战斗，保持原样）
  JS.open(ctx)
  for _,u in ipairs(allies)do P.bind(u)end
  if options.pvp then for _,u in ipairs(enemies)do if u.trumpEffects then P.bind(u)end end end
  require('offline/TeamGroups').open(ctx)
  local originalSkills=B.enabled(ctx)and require('offline/SkillTriggers').bind(ctx)
  if B.enabled(ctx)and K.bind(ctx)then originalSkills=true end
  if Z.bind(ctx)then originalSkills=true end
  if originalSkills then ctx.active=true end
  if F.open(ctx)then ctx.active=true end
  for _,u in ipairs(allies)do
    if u.trumpEffects and u.trumpEffects.enabled then ctx.active=true end
  end
  if not ctx.active then
    restoreInactive(ctx)
    return ctx
  end
  local auraSeen={}
  for _,u in ipairs(allies)do for _,a in ipairs(u.trumpEffects and u.trumpEffects.auras or {})do
    local found=false;for _,source in ipairs(allies)do if sameSource(source,a)then found=true end end
    local s=a.source;local id=s.trumpID..':'..s.level..':'..s.effectIndex
    if found and not auraSeen[id]then ctx.auras[#ctx.auras+1]=clone(a);auraSeen[id]=true end
  end end
  local relevant=options.putian or options.journeyStats or options.realmRaid or #ctx.auras>0 or ctx.fofa or originalSkills or practiceActive
  for _,u in ipairs(allies)do if #all(u)>0 then relevant=true end end
  if not relevant then
    ctx.active=false
    restoreInactive(ctx)
    return ctx
  end
  if saved.round==0 and not saved.groupBonuses then
    saved.groupBonuses=require('offline/TrumpGroups').calculate(allies,ctx.rules)
  end
  assert(type(saved.groupBonuses)=='table','本场缺少组合快照')
  for _,group in ipairs({allies,enemies})do for _,u in ipairs(group)do
    u.prof=unitProf(u);local k=key(ctx,u);local f=saved.units[k]
    if not f then
      -- A missing live-player state in a continued run cannot be recreated.
      assert(saved.round==0 or u.camp==1,'缺少参战实例的法宝状态，不能可靠续战')
      local b=u.camp==0 and assert(saved.groupBonuses[u.instID])or(saved.enemyGroupBonuses and assert(saved.enemyGroupBonuses[u.instID])or {hp=0,atk=0,stats={}})
      f={resid=u.resid,instID=u.instID,camp=u.camp,statuses={},uses={},deathCount=0,
        groupBonus=clone(b),baseMaxhp=u.maxhp,baseAtk=u.atk};saved.units[k]=f
    end
    assert(f.resid==u.resid and f.instID==u.instID and f.camp==u.camp and type(f.statuses)=='table'
      and type(f.uses)=='table'and uint(f.deathCount),'法宝状态与参战身份不匹配')
    u.fx=f;K.validateUnit(ctx,u);ctx.units[#ctx.units+1]=u
    assert(f.baseMaxhp==u.maxhp and f.baseAtk==u.atk,'法宝基础战斗快照发生变化')
    u.maxhp=u.maxhp+f.groupBonus.hp;u.atk=u.atk+f.groupBonus.atk
    if (ctx.teamGroups and ctx.options.first or not ctx.teamGroups and saved.round==0)and u.hp>0 then u.hp=u.hp+f.groupBonus.hp end
    F.extra(ctx,u,saved.round==0 or u.camp==1 and f.fofaExtra==nil)
    finishHealth(ctx,u)
    for name,b in pairs(f.statuses)do
      assert(K.buffID(ctx,name,b.options or {},buffs[name])==b.buffID and uint(b.expires)and type(b.stats)=='table','跨波状态快照无效')
      if B.enabled(ctx)then require('offline/StatusPolicy').validate(u,name,b)end
    end
    E.updateBuffs(u)
  end end
  K.prepare(ctx)
  require('offline/RuneCombat').open(ctx)
  return ctx
end
function E.updateBuffs(u)
  local list={};for _,s in pairs(u.fx and u.fx.statuses or {})do list[#list+1]=s.buffID end
  u.buffList=W.buffs(list)
end
function E.initial(units)
  local out={};for _,u in ipairs(units)do
    local a={resid=u.resid,arrayPos=u.pos,hp=u.hp,maxhp=u.maxhp,lefthp=u.hp}
    if u.buffList and #u.buffList>0 then a.buffList=clone(u.buffList)end
    out[#out+1]=a
  end;return out
end
function E.has(u,status)return u.fx and u.fx.statuses[status]~=nil end
function E.immune(u,name,negative)
  if require('offline/RuneCombat').immune(u,name,negative)or F.immune(u,name)then return true end
  for _,e in ipairs(effects(u,'immune'))do local p=e.params
    if (p.all and negative)or p.status==name or(p.status=='allBleed'and name=='bleed')
      or(p.status=='buddhistSound'and name=='pig')then return true end
  end;return false
end
function E.apply(ctx,source,target,name,values,duration,options,out)
  options=options or {};out=out or {};assert(target.fx,'状态目标没有实例状态')
  if not options.negative and AllyTargets.blocked(ctx,source,target)then return false end
  if not options.fofaExact then values,duration,options=F.status(ctx,E,source,target,name,values,duration,options)end
  local id=K.buffID(ctx,name,options,assert(buffs[name],'未知法宝状态'));assert(uint(duration)and duration>0,'状态时长尚未确认')
  if target.hp<=0 and name~='seal'and not(F.enabled(ctx)and options.keepDeath)then return false end
  if options.bossImmune and target.boss then return false end
  if E.immune(target,name,options.negative)then out[#out+1]=W.status(target,ctx.pb,'resist',id);return false end
  if options.chancePercent and not M.roll(options.chancePercent,ctx.rand,ctx.rules)then return false end
  local old=target.fx.statuses[name];local merged=clone(values or {})
  local policy=B.enabled(ctx)and require('offline/StatusPolicy')
  if policy and policy.blocked(old,name,options)then return false end
  -- An exclusive producer replaces the whole prior effect, never selected fields.
  if policy and options.exclusiveDouzhan then old=nil end
  if F.enabled(ctx)and name=='bleed'and old and old.options.fofaBleed and not options.fofaBleed then
    return true -- the original skill producer must not overwrite its Fofa upgrade
  end
  if F.enabled(ctx)and name=='bleed'and old and old.options.fofaBleed and options.fofaBleed then
    local function tick(o)return math.min(o.cap or math.huge,o.fixed or target.maxhp*(o.maxHpPercent or 0)/100)end
    if tick(old.options)>tick(options)then
      options=clone(old.options)
      for _,v in ipairs(ctx.units)do if key(ctx,v)==old.sourceKey then source=v;break end end
    end
  end
  if old then
    -- Explicit, testable no-stack policy; never add the same named modifier twice.
    for k,v in pairs(old.stats)do
      local n=merged[k]or 0;if math.abs(v)>math.abs(n)then merged[k]=v end
    end
    if F.enabled(ctx)then
      options=clone(options)
      if old.options.keepDeath then options.keepDeath=true end
      if not old.dispellable then options.dispellable=false end
    end
  end
  local expires=ctx.saved.round+duration-1
  if F.enabled(ctx)and old then expires=math.max(expires,old.expires)end
  if old and old.expires==expires and not F.enabled(ctx)then
    local same=true
    for k,v in pairs(old.stats)do if merged[k]~=v then same=false end end
    for k,v in pairs(merged)do if old.stats[k]~=v then same=false end end
    if same then return true end
  end
  local nextState={buffID=id,stats=merged,expires=expires,
    negative=options.negative==true,dispellable=options.dispellable~=false,
    sourceKey=source and key(ctx,source),sourceAtk=source and D.attack(source,ctx)or 0,
    options=clone(options)}
  if policy and old and policy.same(old,nextState)then
    -- A later legitimate cast may still choose a different extra Shenyou target.
    F.afterStatus(ctx,E,source,target,name,options,out);return true
  end
  target.fx.statuses[name]=nextState
  E.updateBuffs(target);out[#out+1]=W.status(target,ctx.pb,'add',id)
  F.afterStatus(ctx,E,source,target,name,options,out);return true
end
function E.remove(ctx,u,name,out)
  local b=u.fx.statuses[name];if not b then return end
  u.fx.statuses[name]=nil;E.updateBuffs(u);out[#out+1]=W.status(u,ctx.pb,'del',b.buffID)
end
function E.stats(ctx,u,other)
  local out=P.unitStats(u)
  stat(out,u.dreamStats)
  if ctx.options.realmRaid then stat(out,u.raidStats)end
  if ctx.options.journeyStats then stat(out,u.journeyStats) end
  require('offline/CardTalents').add(out,u)
  Practice.add(ctx,u,out)
  stat(out,u.fx and u.fx.groupBonus and u.fx.groupBonus.stats)
  stat(out,require('offline/PowerFieldCombat').stats(ctx,u))
  for _,b in pairs(u.fx and u.fx.statuses or {})do stat(out,b.stats)end
  for _,a in ipairs(ctx.auras)do local p=a.params
    if a.kind=='aura'and ((p.target=='allies'and u.camp==0)or(p.target=='enemies'and u.camp==1))
      and(not p.profs or contains(p.profs,u.prof))and(not p.firstRoundOnly or ctx.saved.round==1)then stat(out,p.stats)end
  end
  if other then
    for _,e in ipairs(effects(u,'damageCondition'))do local p=e.params;local yes=false
      if p.hpBelow then yes=other.hp*100<other.maxhp*p.hpBelow end
      if p.hpAbove then yes=other.hp*100>other.maxhp*p.hpAbove end
      if p.status then yes=E.has(other,p.status)end
      for _,n in ipairs(p.statuses or {})do if E.has(other,n)then yes=true end end
      if yes then add(out,'conditionalDamagePct',p.percent)end
    end
    for _,e in ipairs(effects(u,'elementReduction'))do local p=e.params
      if contains(p.profs,other.prof)then add(out,'elementReductionPct',p.percent or(ctx.options.pvp and p.pvpPercent or p.pvePercent))end
    end
    if D.enabled(ctx)then
      if E.has(u,'lightning')and other.prof==9 then
        local pct=ctx.basic and u.fx.statuses.lightning.options.lightningVulnerability or 100
        add(out,'elementReductionPct',-pct)
      end
      if E.has(u,'bleed')and other.prof==5 then
        local p=u.fx.statuses.bleed.options
        local n=ctx.basic and p.earthIncrease or nil
        add(out,'elementReductionPct',-(n or ctx.rules.status.bleedEarthDamagePercent))
      end
    end
  end
  F.stats(ctx,E,u,other,out)
  require('offline/RuneCombat').stats(ctx,u,other,out)
  return out
end
local function triggerMatch(e,name,ultimate,critical)
  return e.trigger==name or(e.trigger=='afterUltimate'and name=='afterAction'and ultimate)
    or(e.trigger=='afterNormal'and name=='afterAction'and not ultimate)
    or(e.trigger=='afterCritical'and name=='afterAction'and critical)
    or(e.trigger=='afterUltimateCritical'and name=='afterAction'and ultimate and critical)
end
function E.produces(u,name,ultimate,event)
  for _,e in ipairs(all(u))do
    if e.kind=='applyStatus'and e.params.status==name and triggerMatch(e,event or 'afterAction',ultimate,false)then return true end
  end;return false
end
function E.statusDuration(e,rules)
  local R=rules or R
  if e.durationRounds then return e.durationRounds end
  if not R.approvals.statusParameters then return nil end
  return R.status[e.params.status..'Duration']
end
function E.post(ctx,u,target,event,ultimate,critical,mode,out)
  if not D.enabled(ctx)then return end
  if event=='onTakenCritical'and(not critical or(mode~='physical'and mode~='magic')
    or not target or target.camp==u.camp or target==u)then return end
  for _,e in ipairs(all(u))do if triggerMatch(e,event,ultimate,critical)then local p=e.params
    local chosen=target
    if p.target=='self'then chosen=target==nil and u or nil end
    local allowed=p.target=='self'or(p.target=='healedTargets'and mode=='heal')
      or(p.target=='revivedTargets'and mode=='reborn')or(p.target=='attackTargets'and(mode=='magic'or mode=='physical'))
      or(p.target=='attacker'and event=='onTakenCritical')
    if chosen and allowed and e.kind=='applyStatus'then
      local duration=E.statusDuration(e,ctx.rules)
      if duration then
        local values=clone(p.stats)
        if p.status=='pig'then values={physicalResistPct=-35,magicResistPct=-35}end
        E.apply(ctx,u,chosen,p.status,values,duration,p,out)
      end
    elseif allowed and e.kind=='dispel'and chosen and chosen.fx then
      local names={};for name,b in pairs(chosen.fx.statuses)do
        if b.dispellable and b.negative==(p.negative==true)then names[#names+1]=name end
      end;table.sort(names);if F.enabled(ctx)or ctx.basic then F.dispel(ctx,E,u,chosen,p.negative==true,out)else for _,name in ipairs(names)do E.remove(ctx,chosen,name,out)end end
    end
  end end
end
function E.beginRound(ctx)
  local out={};if not ctx.active then return out end
  ctx.saved.round=ctx.saved.round+1;out=D.begin(ctx,E);F.begin(ctx,E,out)
  if ctx.options.realmRaid then require('offline/RealmRaidCombat').begin(ctx,E,out)end
  return out
end
function E.endRound(ctx)
  local out={};if not ctx.active then return out end
  out=D.finish(ctx,E);F.finish(ctx,E,out)
  for _,u in ipairs(ctx.units)do
    local names={};for n,b in pairs(u.fx.statuses)do if b.expires<=ctx.saved.round then names[#names+1]=n end end
    table.sort(names);for _,name in ipairs(names)do E.remove(ctx,u,name,out)end
  end
  return out
end
function E.idle(ctx)
  if not ctx.active then return nil end
  for _,u in ipairs(ctx.units)do if u.hp>0 then return W.idle(u,ctx.pb)end end
end
function E.perform(ctx,u,own,foe,round,skills)
  return require('offline/BattleSkills').perform(u,own,foe,round,skills,ctx.pb,ctx.rand,ctx.options.onKill,ctx)
end
function E.action(S,ctx,u,own,foe,round,skills,pb,rand,onKill)
  if u.hp<=0 or #S.alive(foe)==0 then return nil end
  if E.has(u,'lightning')or E.has(u,'pig')or E.has(u,'root')then return nil end
  local id,skill,ulti=S.skillFor(u,round,skills);if not skill then return nil end
  if (B.enabled(ctx)and require('offline/SkillTriggers').passive(ctx,id))
    or(not B.enabled(ctx)and D.enabled(ctx)and D.bypassSeal(id)and D.needs(ctx,'bleed'))then
    id,skill,ulti=u.skill,skills[u.skill],false
  end
  local limit
  for _,e in ipairs(effects(u,'skillLimit'))do
    if not e.params.afterReviveStatus or D.enabled(ctx)then limit=e;break end
  end
  limit=K.limit(ctx,u,id,limit)
  if ulti and limit and(u.fx.uses.reborn or 0)>=limit.params.maxUses then id,skill,ulti=u.skill,skills[u.skill],false end
  own=AllyTargets.pool(ctx,u,own)
  foe=F.visible(ctx,E,foe)
  local targets=S.selectTargets(skill,u,own,foe,rand,ctx.normalTargetVersion,ulti,id)
  for _,e in ipairs(effects(u,'targetOverride'))do local p=e.params
    if (ulti and p.skill=='ultimate')or(not ulti and p.skill=='normal')then
      if p.mode=='all'then targets=S.alive(p.target=='allies'and own or foe)
      elseif p.mode=='extraRandom'then
        local pool={};for _,v in ipairs(S.alive(foe))do if not contains(targets,v)then pool[#pool+1]=v end end
        if #pool>0 then targets[#targets+1]=pool[rand(#pool)]end
      end
    end
  end
  local raid=ctx.options.realmRaid and require('offline/RealmRaidCombat')
  if raid then targets=raid.targets(ctx,u,targets,foe,ulti)end
  targets=F.targets(ctx,E,S,u,targets,own,foe,ulti,S.mode(skill),rand,skill)
  targets=K.targets(ctx,E,u,own,id,targets)
  if S.mode(skill)=='reborn'then local t={};for _,v in ipairs(targets)do if not E.has(v,'seal')or D.bypassSeal(id)then t[#t+1]=v end end;targets=t end
  if #targets==0 and ulti then id,skill,ulti=u.skill,skills[u.skill],false;if not skill then return nil end;targets=S.selectTargets(skill,u,own,foe,rand,ctx.normalTargetVersion,ulti,id)end
  targets=AllyTargets.pool(ctx,u,targets)
  if #targets==0 then return nil end
  local mode=S.mode(skill);local actionHp,actionMaxhp=u.hp,u.maxhp
  local attack=D.attack(u,ctx)
  K.start(ctx,u,id,attack)
  local value=S.amountFor({atk=attack},ulti,rand);local out,extras={},{}
  local anyCrit=false;local revived=false;local damageTotal=0
  for _,target in ipairs(targets)do TrustWork.check('target',true)
    if not AllyTargets.blocked(ctx,u,target)then
    local sourceStats=E.stats(ctx,u,target);local targetStats=E.stats(ctx,target,u)
    require('offline/CardTalents').forMode(targetStats,target,mode)
    local amount,kind,critical,miss,converted,shown
    local hpBefore=target.hp;local directKilled=false
    if mode=='heal'then
      F.healStats(ctx,u,ulti,sourceStats)
      critical=M.roll(sourceStats.critPct or 0,require('offline/TeamGroups').random(ctx,require('offline/CardTalents').random(ctx,rand,u,target,mode),u,target,mode),ctx.rules)
      local base=value*(critical and require('offline/RuneCombat').criticalHeal(u,ctx.rules.criticalBasePercent)or 100)/100
      -- v90: shown = 未按"已损生命"截断的原始治疗量（只用于客户端飘字）；改血仍用截断后的 amount。
      --      目标已死时治疗不产生效果，显示值与改血值一致（0）。
      local raw=target.hp>0 and M.heal(base,sourceStats,targetStats,JS.healPercent(ctx,target))or 0
      amount=target.hp>0 and math.min(raw,math.max(0,target.maxhp-target.hp))or 0
      shown=target.hp>0 and raw or amount
      target.hp=target.hp+amount;kind=critical and pb.HEAL_CRIT or pb.HEAL
    elseif mode=='reborn'then
      amount=M.heal(value,sourceStats,targetStats)
      if limit and limit.params.healingPercent then amount=math.floor(amount*limit.params.healingPercent/100)end
      amount=F.reviveAmount(ctx,u,target,amount)
      amount=math.min(math.max(1,amount),target.maxhp);target.hp=amount;kind=pb.REBORN;revived=true
      shown=amount -- v90: 复活没有"溢出"概念，显示值与改血值一致
    else
      D.skillDamage(ctx,E,u,target,id,sourceStats)
      F.damageStats(ctx,E,u,target,ulti,mode,id,sourceStats,targetStats)
      if raid then raid.beforeDamage(u,target,ulti,sourceStats)end
      amount,critical,miss=M.damage(value,sourceStats,targetStats,mode,ulti,require('offline/TeamGroups').random(ctx,require('offline/CardTalents').random(ctx,rand,u,target,mode),u,target,mode),ctx.rules,JS.damagePermille(ctx,u))
      amount=Z.damage(ctx,u,target,id,amount,miss)
      amount=F.damage(ctx,E,u,target,amount,mode,ulti,critical,miss,sourceStats,targetStats,Z.appended(ctx,u,target,id,actionHp,actionMaxhp,miss))
      -- v90: preAdjust = 经过全部伤害加成/减伤后、"目标保护与生命截断"之前的应造成伤害。
      local preAdjust=amount
      if not miss then amount,converted=D.adjustDamage(ctx,E,u,target,amount,id)end
      if converted then
        -- v90: 水盾吸收转化属于派生机制，本次不改，显示值 = 改血值。
        target.hp=target.hp+amount;kind=pb.HEAL;shown=amount
      else
        -- v90: 只有"单纯因为目标剩余生命不足被截断"（保护后正好等于剩余生命）才显示未截断伤害；
        --      无敌/免死（留 1 血）/减伤/闪避等真正压低伤害的机制保持显示改血值。
        if target.hp>0 and preAdjust>target.hp and amount==target.hp then shown=preAdjust else shown=amount end
        amount=math.min(amount,target.hp);target.hp=target.hp-amount;damageTotal=damageTotal+amount
        directKilled=hpBefore>0 and target.hp==0 and amount>0
        kind=miss and pb.HURT_EVADE or(critical and pb.HURT_CRIT or pb.HURT)
      end
    end
    -- 协议 val 是 int32：极端数值下回落到改血值，绝不写出协议范围。
    if not(type(shown)=='number'and shown>=0 and shown<=2147483647)then shown=amount end
    local t={camp=target.camp,arrayPos=target.pos,effects={{type=kind,val=shown,valEx=0}}};out[#out+1]=t
    if mode=='reborn'then
      -- All 14 hero-reachable resurrection resources have exactly one hit;
      -- preserve their original animation's REBORN event. Buffs stay separate.
      D.afterReviveSkill(ctx,E,u,target,limit,extras)
      F.afterRevive(ctx,E,u,target,extras)
    end
    anyCrit=anyCrit or critical
    F.beforeDeath(ctx,E,u,target,mode,critical,miss,extras,converted)
    if amount>0 and not miss and not converted and(mode=='physical'or mode=='magic')then
      require('offline/RuneReflection').damage(ctx,E,u,target,amount,extras,onKill)
    end
    if directKilled then require('offline/RuneCombat').directKill(ctx,E,u,extras)end
    if target.hp==0 and(mode=='physical'or mode=='magic')and not miss then
      D.death(ctx,E,u,target,t,extras,onKill)
    elseif not miss then D.onLowHp(ctx,E,target,extras)end
    if amount and amount>0 and not converted and(mode=='physical'or mode=='magic')and target.hp>0 then
      D.reactiveHeal(ctx,E,target,extras)
    end
    F.afterTarget(ctx,E,u,target,ulti,mode,critical,miss,amount,converted,id,extras)
    K.afterTarget(ctx,E,u,target,id,mode,miss,extras)
    if raid and not miss and (mode=='physical'or mode=='magic')then raid.hit(ctx,E,u,target,ulti,extras)end
    if not miss then
      E.post(ctx,u,target,'afterAction',ulti,critical,mode,extras)
      if mode=='reborn'then E.post(ctx,u,target,'afterRevive',ulti,false,mode,extras)end
      if critical and not converted and(mode=='physical'or mode=='magic')and target.camp~=u.camp then
        E.post(ctx,target,u,'onTakenCritical',ulti,true,mode,extras)
      end
    end
  end
  end -- ally target may become hidden during an earlier hit
  D.skillStates(ctx,E,u,targets,id,mode,out,extras)
  D.afterAction(ctx,E,u,targets,ulti,anyCrit,mode,extras)
  if mode=='physical'or mode=='magic'then D.leech(ctx,E,u,damageTotal,id,extras)end
  F.afterAction(ctx,E,u,targets,ulti,mode,damageTotal,extras)
  if raid then raid.afterAction(ctx,u,damageTotal,extras)end
  K.afterAction(ctx,E,u,id,mode,out,extras)
  if revived and limit then u.fx.uses.reborn=(u.fx.uses.reborn or 0)+1 end
  return {type=skill.Type or(ulti and 1 or 0),ID=id,src={camp=u.camp,arrayPos=u.pos},targets=out},extras
end
function E.describe(state,trumpID,stage)
  local c=C.catalog().byTrumpID[trumpID];if not c or not c.stages[stage]then return '没有对应法宝效果配置' end
  return c.stages[stage].text
end
function E.supported(e)
  local k=e.kind
  if k=='finalDamage'or k=='finalHeal'or k=='ultimatePct'or k=='physicalAttackPct'or k=='magicAttackPct'
    or k=='physicalResistPct'or k=='magicResistPct'or k=='hitPct'or k=='dodgePct'or k=='tenacityPct'
    or k=='targetOverride'or k=='elementReduction'then return true end
  if k=='damageCondition'then return not(e.params.status or e.params.statuses)or D.enabled()end
  if k=='dispel'then return D.enabled()end
  if k=='applyStatus'then return R.approvals.statusParameters and (E.statusDuration(e)~=nil or e.params.status=='douzhanAndWaterShield')end
  if k=='skillLimit'then return not e.params.afterReviveStatus or D.enabled()end
  if k=='aura'then return true end
  if k=='combo'then return R.approvals.groupParameters end
  if k=='immuneDamage'then return false end -- Diamond-rune producer is outside this release.
  if k=='immune'then return D.enabled()end
  if k=='roundAttack'or k=='undying'or k=='revive'or k=='deathBlast'or k=='leech'then return D.enabled()end
  return false
end
local calculateStatic=E.open
function E.open(...)return require('offline/TrumpEffectCatalog').withStatic(calculateStatic,...)end
return E
