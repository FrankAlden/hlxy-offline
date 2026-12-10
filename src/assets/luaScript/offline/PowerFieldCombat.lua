-- One captain aura per camp; learned teammate matches amplify it once each.
-- Frozen identities, not array iteration order. No player-state access in combat.
local C={version=1}
local Policy=require('offline/PowerFieldPolicy')
local names={[0]='physicalDamagePct',[1]='physicalResistPct',[2]='magicDamagePct',[3]='magicResistPct',
 [4]='critPct',[5]='dodgePct',[6]='hitPct',[9]='healingPct',[10]='receivedHealPct',[11]='tenacityPct'}
local function clone(t)return require('offline/Tasks').clone(t)end
local function key(camp,id)return tostring(camp)..':'..tostring(id)end
local function equal(a,b)return require('offline/TrumpProfiles').equal(a,b)end
local JS=require('offline/JinshenEffects')
function C.snapshot(cards,leader,camp)
 local A=require('offline/PowerField');local R=require('offline/PowerFieldRules');local out={version=1,units={},leader=leader,camp=camp}
 local captain,seen;seen={}
 for _,c in ipairs(cards)do assert(c.instID and not seen[c.instID],'气场参战身份重复或缺失');seen[c.instID]=true;if c.instID==leader then captain=c end end
 assert(captain,'气场队长不属于本场阵容')
 local view=A.cardView(captain)
 assert(view.consistent,'队长旧气场记录不一致，请在气场页面重新激活已学槽位；原记录保留')
 local id=view.leaderSkillID
 out.skillID=id;out.teammates=0;out.unresolved=not view.consistent or nil
 if id~=0 then for _,c in ipairs(cards)do if c.instID~=leader then
  local member=A.cardView(c);assert(member.consistent,'队员气场记录不一致，请重新激活已学气场；原记录保留')
  if Policy.matches(member,id)then out.teammates=out.teammates+1 end
 end end end
 local d=card_leader_skill_desc[id]
 if d then assert(R.confirmed,'气场战斗公式尚待确认');out.teammates=Policy.tier(out.teammates)end
 for _,c in ipairs(cards)do
  local h=assert(card_hero_desc[c.resID]);local v={instID=c.instID,resID=c.resID,camp=camp,stats={},hpPercent=0,atkPercent=0}
  if d and(d.TargetProf==0 or d.TargetProf==h.Prof)then
   if d.Effect==14 then
    assert(id==R.specialID,'特殊气场缺少明确规则')
    v.hpPercent=R.specialHpPercent;v.atkPercent=R.specialAttackPercent
   else v.stats[assert(names[d.Effect],'此气场效果尚未恢复')]=Policy.percent(d,out.teammates) end
  end
  out.units[key(camp,c.instID)]=v
 end
 out.integrity=require('offline/TrumpProfiles').checksum(out)
 return out
end
function C.validate(s)
 if not s then return end
 assert(s.version==1 and type(s.units)=='table'and s.integrity==require('offline/TrumpProfiles').checksum(s),'气场快照版本或完整性无效')
end
local function profile(ctx,u)
 local s=ctx.options and(u.camp==1 and ctx.options.enemyPowerField or ctx.options.powerField)
 if not s then return end
 local v=s.units[key(u.camp,u.instID or u.identity)]
 if u.camp==s.camp then assert(v and v.resID==u.resid,'气场快照与参战实例不匹配')end
 return v
end
function C.stats(ctx,u)local p=profile(ctx,u);return p and clone(p.stats)or {}end
function C.apply(ctx,u)
 local v=profile(ctx,u);if not v then return end
 local s=u.camp==1 and ctx.options.enemyPowerField or ctx.options.powerField
 local cache=u.camp==1 and ctx.options.enemyPowerFieldStatic or ctx.options.powerFieldStatic
 assert(type(cache)=='table','气场本场有效属性快照缺失')
 local k=key(u.camp,u.instID or u.identity);local p=cache[k]
 local expected={maxhp=u.maxhp,atk=u.atk,hpBonus=math.floor(u.maxhp*v.hpPercent/100),atkBonus=math.floor(u.atk*v.atkPercent/100)}
 if not p then assert(ctx.options.first,'旧战斗缺少气场有效属性，不能猜测续战');p=expected;cache[k]=p end
 assert(equal(p,expected),'气场有效属性快照发生变化')
 u.maxhp=u.maxhp+p.hpBonus;u.atk=u.atk+p.atkBonus
 if ctx.options.first and u.hp>0 then u.hp=u.hp+p.hpBonus end
 -- TrumpEffects.finishHealth owns the final HP check, including units without an aura.
end
function C.legacyAmount(ctx,u,target,value,mode,ultimate,pb,rand)
 local M=require('offline/TrumpMath')
 local talents=require('offline/CardTalents')
 local cache=ctx.innateAmounts
 local a,t
 if cache then a=assert(cache[u]);t=assert(cache[target])
 else a=C.stats(ctx,u);t=C.stats(ctx,target);talents.add(a,u);talents.add(t,target)end
 rand=require('offline/TeamGroups').random(ctx,talents.random(ctx,rand,u,target,mode),u,target,mode)
 if mode=='heal'then
  local crit=M.roll(a.critPct or 0,rand,ctx.rules)
  -- v90: 第 3 个返回值是"未截断的原始治疗量"，只用于客户端飘字；改血仍用截断后的 n。
  local raw=M.heal(value*(crit and ctx.rules.criticalBasePercent or 100)/100,a,t,JS.healPercent(ctx,target))
  local n=math.min(raw,math.max(0,target.maxhp-target.hp))
  return n,crit and pb.HEAL_CRIT or pb.HEAL,raw
 elseif mode=='reborn'then
  t=talents.forMode(clone(t),target,mode)
  -- v90: 复活没有溢出概念，显示值与改血一致。
  local n=math.min(M.heal(value,a,t),target.maxhp)
  return n,pb.REBORN,n end
 local n,crit,miss=M.damage(value,a,t,mode,ultimate,rand,ctx.rules,JS.damagePermille(ctx,u))
 -- v90: 第 3 个返回值是"未截断的原始伤害"，只用于飘字；命中/暴击/闪避类型判定不变。
 -- v94: 这条路径没有符文最终减伤，金身减伤就是这里唯一的最终减伤档（出手伤害都是技能伤害）
 local reduce=JS.reducePermille(ctx,target,'skill')
 if reduce>0 then n=n-math.floor(n*reduce/1000)end
 return math.min(n,target.hp),miss and pb.HURT_EVADE or(crit and pb.HURT_CRIT or pb.HURT),n
end
return C
