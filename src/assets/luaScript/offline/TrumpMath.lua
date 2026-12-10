-- Pure v33 arithmetic; caller owns identity, triggers, state and resource commit.
local M={};local R=require('offline/TrumpEffectsRules')
local function n(t,k)return t and t[k]or 0 end
function M.clamp(v,lo,hi)return math.max(lo,math.min(hi,v))end
function M.roll(percent,rand,rules)
  local R=rules or R
  percent=M.clamp(percent,0,100)
  if percent<=0 then return false end
  if percent>=100 then return true end
  return rand(R.probabilityScale)<=percent*R.probabilityScale/100
end
function M.damage(base,a,t,mode,ultimate,rand,rules,jinshenPermille)
  local R=rules or R
  assert(mode=='physical'or mode=='magic','法宝伤害类型须由原技能Effect决定')
  local dodge=M.clamp(n(t,'dodgePct')-n(a,'hitPct'),0,R.dodgeMax)
  if M.roll(dodge,rand,R)then return 0,false,true end
  local critical=M.roll(n(a,'critPct')-n(t,'tenacityPct'),rand,R)
  local attack=n(a,mode=='physical'and 'physicalAttackPct'or 'magicAttackPct')
  local percent=n(a,'damagePct')+n(a,'conditionalDamagePct')+(ultimate and n(a,'ultimatePct')or 0)
    +n(a,mode=='physical'and 'physicalDamagePct'or 'magicDamagePct')
  local value=base*math.max(0,100+attack)/100*math.max(0,100+percent)/100
  if critical then
    value=value*math.max(100,R.criticalBasePercent+n(a,'critDamagePct')-n(t,'critDamageReductionPct'))/100
  end
  -- v94: 金身增伤并入同一档加算（与符文的最终伤害同一步，按当前值折算，不另开乘区）
  local jinshen=0
  if jinshenPermille and jinshenPermille>0 then jinshen=math.floor(value*jinshenPermille/1000)end
  value=value+n(a,'finalDamage')+jinshen
  local resistance=M.clamp(n(t,mode=='physical'and 'physicalResistPct'or 'magicResistPct'),R.resistanceMin,R.resistanceMax)
  -- Ignore a proportion of positive resistance; never amplify negative resistance.
  if resistance>0 then resistance=resistance*(100-M.clamp(n(a,'ignoreResistancePct'),0,100))/100 end
  value=value*(100-resistance)/100*math.max(0,100-n(t,'elementReductionPct'))/100
  return math.max(1,math.floor(value)),critical,false
end
function M.heal(base,a,t,extraReceivedPct)
  -- v94: 金身"被治疗效果提高"并入同一档加算（千分比已由调用方换算成百分点）
  local value=(base*math.max(0,100+n(a,'healingPct'))/100+n(a,'finalHeal'))
    *math.max(0,100-n(a,'activeHealDownPct'))/100
    *math.max(0,100+n(t,'receivedHealPct')+(extraReceivedPct or 0))/100
  return math.max(0,math.floor(value))
end
return M
