-- v69 public settlement boundary. Marker belongs to the challenge, not account.
-- Missing marker is a frozen pre-v69 challenge: retain its original execution.
local B={version=1}
-- v74: 新开战斗的基础技能规则版本为 2（增加原技能【水盾】生产者）。
-- 已经开打的 v1 战斗仍由 BasicSkillEffects 受理并保持原行为，升级不会中断续战。
function B.mark(saved) saved.settlementVersion=B.version;saved.basicSkillsVersion=3;saved.fofaRuntimeVersion=1;require('offline/AllyTargetPolicy').mark(saved);require('offline/ZhenyuanEffects').mark(saved);return saved end
function B.enabled(ctx)
 local v=ctx and ctx.saved and ctx.saved.settlementVersion
 assert(v==nil or v==B.version,'不支持此战斗结算规则版本')
 return v==B.version
end
local function uint(n)return type(n)=='number'and n==n and n%1==0 and n>=0 and n<=9007199254740991 end
-- Caller computes the original amount/type/ignore-defence formula exactly once.
-- This boundary applies life protections only; it does not roll or recalculate.
function B.protect(ctx,E,source,target,amount,kind,skillID)
 assert(kind=='skill'or kind=='reflection'or kind=='deathBlast'or kind=='periodic','未知生命事件来源')
 assert(uint(amount)and uint(target.hp)and uint(target.maxhp)and target.hp<=target.maxhp,'伤害生命边界无效')
 if target.hp==0 or E.has(target,'invincible')then return 0,false end
 amount=require('offline/RuneCombat').incoming(ctx,source,target,amount,kind,skillID)
 -- v94: 金身减伤。与符文同档一次减法（不另开乘区）；特殊金身只作用于技能伤害
 local reduce=require('offline/JinshenEffects').reducePermille(ctx,target,kind)
 if reduce>0 then amount=amount-math.floor(amount*reduce/1000)end
 if kind=='skill'and E.has(target,'waterShield')then
  local shield=target.fx.statuses.waterShield
  local remaining=shield.options.absorbRemaining
  local blocked=remaining and math.min(amount,remaining) or amount
  if remaining then shield.options.absorbRemaining=remaining-blocked end
  local healed=0
  if not require('offline/FofaEffects').blocksSpecialHealing(ctx,target)then
   healed=math.min(math.floor(blocked*ctx.rules.status.waterShieldConversionPercent/100),target.maxhp-target.hp)
  end
  amount=amount-blocked-healed
  if amount<=0 then return -amount,true end
 end
 for _,name in ipairs({'shenyou','immortal'})do
  if E.has(target,name)and not(kind=='skill'and require('offline/SkillTriggers').pierces(ctx,skillID,name))then
   amount=math.min(amount,math.max(0,target.hp-1))
  end
 end
 amount=math.min(amount,target.hp)
 -- 普天同庆 counts effective opposing HP loss, after all protections and caps.
 if ctx.damageTotals then
  if not source and kind=='periodic'then
   local bleed=target.fx.statuses.bleed
   if bleed then for _,unit in ipairs(ctx.units)do
    if E.key(ctx,unit)==bleed.sourceKey then source=unit;break end
   end end
  end
  if source and source.camp~=target.camp then
   ctx.damageTotals[source.camp]=ctx.damageTotals[source.camp]+amount
  end
 end
 return amount,false
end
return B
