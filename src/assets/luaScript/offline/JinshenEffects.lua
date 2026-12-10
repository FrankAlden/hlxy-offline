-- v94: 金身的战斗效果。原包把这块算在服务端，离线端此前完全没有实现（升级只涨战力）。
--   通用金身：按卡牌"系"（card_hero_desc[resID].Prof 1~9）
--     · HurtGain/1000  → 本卡主动出手的伤害提高（含普攻/普通技能与必杀技）
--     · HurtReduce/1000→ 受到的所有伤害降低
--   特殊金身：按 jinshen_spec_cond_desc[id].GainType，只作用于"技能伤害"（不含反弹/自爆/持续伤害）
--     · 1 → 前排(arrayPos<=3) 受到的技能伤害降低
--     · 2 → 全体卡牌被治疗效果提高（不含吸血/护盾转化/复活回血/状态回血）
--     · 3 → 后排(arrayPos>=4) 造成的技能伤害提高
--     · 4 → 2 号位受到的技能伤害降低
--     · 5 → 1 号位造成的技能伤害提高
--   只对我方(camp==0)生效；与符文同档加算（在各自路径的最终伤害/被治疗档里并入，不另开乘区）。
--   表里的 HurtGain/HurtReduce/Gain 都是千分比（400 = 40%），被治疗那项换算成百分点(Gain/10)。
-- 性能：快照 O(9+5) 只在新挑战开始时算一次；开战建表 O(参战单位<=12)；每次伤害/治疗只做常数次
--      查表与一次乘法，不分配表、不写存档、不挂定时器；登录路径零新增工作。
local J={version=1}
require('restable/jinshen_lvup_desc')
require('restable/jinshen_spec_lvup_desc')
require('restable/jinshen_spec_cond_desc')
require('restable/card_monster_desc')
require('restable/card_hero_desc')

-- 与 offline/TrumpEffects 的 unitProf 同一口径（怪物读 card_monster_desc，卡牌读 card_hero_desc）
local function prof(u)
  if u.prof then return u.prof end
  if u.camp==1 and card_monster_desc and card_monster_desc[u.resid]then return card_monster_desc[u.resid].Prof end
  local h=card_hero_desc[u.resid]
  return h and h.Prof or nil
end
-- 开战时把金身等级冻结进挑战快照：多波挑战期间升级不改变已经开打的这一场（与组合/气场快照同一哲学）
function J.snapshot(state)
  local s=state and state.jinshen
  if type(s)~='table'then return nil end
  local out={version=J.version,common={},spec={}}
  for _,v in ipairs(s.list or{})do
    local lv=v.level
    if type(v.prof)=='number'and v.prof>=1 and v.prof<=9 and type(lv)=='number'and lv%1==0 and lv>0 then
      out.common[tostring(v.prof)]=lv
    end
  end
  for _,v in ipairs(s.specList or{})do
    local lv=v.level
    if jinshen_spec_cond_desc[v.id]and type(lv)=='number'and lv%1==0 and lv>0 then
      out.spec[tostring(v.id)]=lv
    end
  end
  return out
end
local function levelOf(map,key)
  local v=map and map[tostring(key)]
  if type(v)=='number'and v>0 then return v end
  return 0
end
-- 开战建表：只为我方单位建 O(1) 查表；缺快照=旧战斗，保持原样（不加成）
function J.open(ctx)
  local snap=ctx and ctx.saved and ctx.saved.jinshen
  local enemy=ctx and ctx.options and ctx.options.enemyJinshen
  if type(snap)~='table'then
    if type(enemy)~='table'then ctx.jinshen=nil;return end
    snap={version=J.version,common={},spec={}}
  end
  assert(snap.version==J.version,'不支持的金身战斗规则版本')
  local enemySnap=ctx.options and ctx.options.enemyJinshen or snap
  if enemySnap then assert(enemySnap.version==J.version,'不支持的人机金身战斗规则版本')end
  local function healing(snapshot)
    local heal=0;for id,lv in pairs(snapshot and snapshot.spec or{})do
      local cd=jinshen_spec_cond_desc[tonumber(id)];local d=jinshen_spec_lvup_desc[lv]
      if cd and d and cd.GainType==2 then heal=heal+(d.Gain or 0)end
    end;return heal
  end
  local heals={[0]=healing(snap),[1]=healing(enemySnap)}
  local byUnit={}
  -- 注意：E.open 里 ctx.units 是稍后才填的，所以这里按参战名单(ctx.allies)建表
  local units={};for _,u in ipairs(ctx.allies or ctx.units or{})do units[#units+1]=u end
  if ctx.options and ctx.options.pvp then for _,u in ipairs(ctx.enemies or{})do if u.base then units[#units+1]=u end end end
  for _,u in ipairs(units)do
    if u.camp==0 or(ctx.options and ctx.options.pvp and u.base)then
      local unitSnap=u.camp==1 and enemySnap or snap
      local lv=levelOf(unitSnap.common,prof(u))
      local d=lv>0 and jinshen_lvup_desc[lv]or nil
      local m={gain=0,reduce=0,damage=0,reduction=0}
      if d then m.gain=d.HurtGain or 0;m.reduce=d.HurtReduce or 0 end
      local pos=u.pos
      for id,sl in pairs(unitSnap.spec)do
        local cd=jinshen_spec_cond_desc[tonumber(id)]
        local sd=jinshen_spec_lvup_desc[sl]
        if cd and sd then
          local g=sd.Gain or 0
          if cd.GainType==3 then
            if type(pos)=='number'and pos>=4 then m.damage=m.damage+g end
          elseif cd.GainType==5 then
            if pos==1 then m.damage=m.damage+g end
          elseif cd.GainType==1 then
            if type(pos)=='number'and pos<=3 then m.reduction=m.reduction+g end
          elseif cd.GainType==4 then
            if pos==2 then m.reduction=m.reduction+g end
          end
        end
      end
      byUnit[u]=m
    end
  end
  ctx.jinshen={byUnit=byUnit,heals=heals}
end
local function mod(ctx,u)
  local j=ctx and ctx.jinshen
  if not j then return nil end
  return j.byUnit and j.byUnit[u]or nil
end
-- 出手增伤（千分比）：通用（含普攻）+ 特殊里"本位置造成的技能伤害提高"
function J.damagePermille(ctx,u)
  local m=mod(ctx,u)
  if not m then return 0 end
  return m.gain+m.damage
end
-- 受伤减伤（千分比）：通用作用于所有伤害；特殊只作用于 kind=='skill'
function J.reducePermille(ctx,target,kind)
  local m=mod(ctx,target)
  if not m then return 0 end
  if kind=='skill'then return m.reduce+m.reduction end
  return m.reduce
end
-- 被治疗效果提高（百分点，已由千分比换算）：只给常规治疗用
function J.healPercent(ctx,target)
  local j=ctx and ctx.jinshen
  if not j or not j.byUnit or not j.byUnit[target]then return 0 end
  return math.floor(((j.heals and j.heals[target.camp])or 0)/10)
end
return J
