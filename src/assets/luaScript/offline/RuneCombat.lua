-- v77 encounter-owned rune adapters. Event lookup is O(1), owner slots <=7;
-- no account, bag, full catalog, checksum, RNG source reset or static clones here.
local R={};local P=require('offline/FofaProfiles');local W=require('offline/BattleEffectWire')
local function facts(u)local r=P.rune(u);return r and r.version==1 and r end
local function effect(u)local r=facts(u);return r and r.effect end
local negativeStatus={bleed=true,lightning=true,swordCurse=true,root=true,pig=true,seal=true,
 rongjia=true,pojia=true,dongcha=true,weakness=true,buddhistSound=true}
local function negative(e)
 local p=e.params or {};return e.kind=='applyStatus'and(p.negative==true or negativeStatus[p.status])
end
function R.open(ctx)
 local needed=false;for _,u in ipairs(ctx.units)do local e=effect(u);if e and e.type==6 then needed=true;break end end
 if not needed then ctx.runeNegativeSkills=nil;return end
 local evidence={};local leechAura=false
 for id,row in pairs(ctx.skillTriggers or {})do for _,e in ipairs(row.effects or {})do
  if e.kind=='leech'or negative(e)then evidence[id]=true end
 end end
 for _,e in ipairs(ctx.auras or {})do if e.kind=='leech'and e.params.target=='allies'and(e.params.percent or 0)>0 then leechAura=true end end
 local byUnit={};local TP=require('offline/TrumpProfiles')
 for _,u in ipairs(ctx.units)do
  local normal=P.one(u,'normalLeech')or P.one(u,'normalSword')or P.one(u,'normalBleed')or P.one(u,'normalLightning')
  local ultimate=P.one(u,'ultimateStatus')~=nil
  for _,e in ipairs(TP.forUnit(u,'applyStatus'))do
   if negative(e)and e.params.target=='attackTargets'then
    local trigger=e.trigger
    if trigger=='afterAction'or trigger=='afterNormal'or trigger=='afterCritical'then normal=true end
    if trigger=='afterAction'or trigger=='afterUltimate'or trigger=='afterCritical'or trigger=='afterUltimateCritical'then ultimate=true end
   end
  end
  local aura=leechAura and u.camp==0 and not u.buddy
  local skills={};if u.skill then skills[u.skill]=not not(evidence[u.skill]or normal or aura)end
  if u.ulti then skills[u.ulti]=skills[u.ulti]or not not(evidence[u.ulti]or ultimate or aura)end
  byUnit[u]=skills
 end
 ctx.runeNegativeSkills=byUnit
end
function R.immune(u,name,negative)
 local e=effect(u);return e and e.type==4 and negative==true and name~='swordCurse'or false
end
function R.stats(ctx,u,other,out)
 local r=facts(u);if not r then return end
 for k,v in pairs(r.stats)do if k~='hpPct'and k~='atkPct'then out[k]=(out[k]or 0)+v end end
 local e=r.effect
 if e and e.type==5 and other and other.maxhp>u.maxhp then out.damagePct=(out.damagePct or 0)+e.damage end
 if e and e.type==8 and ctx.saved.round==1 then
  out.damagePct=(out.damagePct or 0)+e.damage;out.healingPct=(out.healingPct or 0)+e.damage
 end
end
function R.attack(ctx,u,value)
 local e=effect(u)
 if e and e.type==9 then return math.floor(value*(100+math.min(ctx.saved.round,e.cap)*e.growth)/100)end
 return value
end
function R.criticalHeal(u,base)
 local r=facts(u);return base+(r and r.stats.critDamagePct or 0)
end
function R.incoming(ctx,source,target,amount,kind,skillID)
 local e=effect(target);if not e then return amount end
 if e.type==4 then amount=math.floor(amount*(100+e.increase)/100)
 elseif e.type==8 and ctx.saved.round==1 then amount=math.floor(amount*(100-e.reduction)/100)
 elseif e.type==6 and kind=='skill'and ctx.runeNegativeSkills and ctx.runeNegativeSkills[source]and ctx.runeNegativeSkills[source][skillID]then amount=math.floor(amount*(100-e.reduction)/100)end
 return amount
end
function R.death(ctx,E,u,out)
 for _,a in ipairs(u.camp==0 and ctx.allies or ctx.enemies)do
  local e=effect(a)
  if a~=u and a.hp>0 and e and e.type==7 then
   E.apply(ctx,a,a,'douzhan',{damagePct=e.damage},e.duration,{negative=false,dispellable=true,runeDeath=true,fofaExact=true},out)
  end
 end
end
function R.directKill(ctx,E,u,out)
 local e=effect(u)
 if not e or e.type~=3 or u.hp<=0 or require('offline/FofaEffects').blocksSpecialHealing(ctx,u)then return end
 local amount=math.min(u.maxhp-u.hp,math.floor(u.maxhp*e.heal/100))
 if amount>0 then u.hp=u.hp+amount;out[#out+1]=W.life(u,ctx.pb,'heal',amount)end
end
return R
