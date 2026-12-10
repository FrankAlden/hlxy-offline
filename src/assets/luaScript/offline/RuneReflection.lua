-- Exact original diamond-rune descriptions. No inferred loot/acquisition rules.
local R={version=1}
require('restable/rune_desc')
function R.config(id)
 local d=rune_desc[id];if not d or d.Name~='金刚符文'then return nil end
 local chance,cap=d.Desc:match('^受到任意伤害时有(%d+)%%概率将该伤害（上限(%d+)万）反弹给对方，必中且无视防御$')
 assert(chance and cap and d.Feature==0,'金刚符文原描述或类型发生变化，请先核对')
 return {version=1,resID=id,chance=tonumber(chance),cap=tonumber(cap)*10000}
end
function R.validate(rune)
 if not rune.reflection then return end -- Older battle snapshots stay unchanged.
 local expected=R.config(rune.special)
 assert(expected and require('offline/TrumpProfiles').equal(expected,rune.reflection),'金刚符文效果快照无效')
end
function R.damage(ctx,E,source,target,amount,out,onKill)
 local rune=require('offline/FofaProfiles').rune(target)
 local rule=rune and rune.reflection
 if not rule or not source or source==target or source.hp<=0 or amount<=0 then return end
 local P=require('offline/TrumpProfiles')
 -- Bound detached effect-kind index; don't compare/copy a complete public
 -- cultivation profile on every incoming hit. Legacy no-bound views retain
 -- the existing fallback implementation inside P.forUnit.
 for _,e in ipairs(source.trumpEffects and P.forUnit(source,'immuneDamage')or {})do
  for _,kind in ipairs(e.params.damageKinds)do if kind=='diamondRune'then return end end
 end
 local M=require('offline/TrumpMath');if not M.roll(rule.chance,ctx.rand,ctx.rules)then return end
 local D=require('offline/TrumpStatusEngine');local W=require('offline/BattleEffectWire')
 -- Reflection is an independent damage event, not a skill. The approved water
 -- shield rule only converts skill damage; do not expand it to reflected hits.
 local n=math.min(amount,rule.cap)
 local B=require('offline/BattleSettlement')
 if B.enabled(ctx)then n=B.protect(ctx,E,target,source,n,'reflection')else
  if E.has(source,'invincible')then n=0 end
  for _,status in ipairs({'shenyou','immortal'})do
   if E.has(source,status)then n=math.min(n,math.max(0,source.hp-1))end
  end
 end
  n=math.min(n,source.hp);source.hp=source.hp-n
  local action=W.life(source,ctx.pb,'hurt',n);out[#out+1]=action
  -- A reflected event is not an attack/critical event and cannot recursively
  -- reflect itself. This one-hop ordering is the documented offline policy.
  if source.hp<=0 then D.death(ctx,E,target,source,action.targets[1],out,onKill)
  else D.onLowHp(ctx,E,source,out)end
end
return R
