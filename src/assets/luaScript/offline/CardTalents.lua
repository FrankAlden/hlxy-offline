-- Intrinsic hero gifts, independent of player training. Only immutable source
-- rows are indexed. No per-hit table scan, profile rebuilding or save migration.
local T={version=1}
local R=require('offline/TalentRules')
local S=require('offline/TalentSupplements')
local bindings={PhyAtckGain='physicalDamagePct',MagicAtkGain='magicDamagePct',
  PhyDefendGain='physicalResistPct',MagicDefendGain='magicResistPct',HitRatio='hitPct',
  EvadeRatio='dodgePct',CritRatio='critPct',CritHurtHealGain='critDamagePct',HealGain='healingPct'}
local zeroOnly={HpAddition=true,CritHurtReduceGain=true}
local rows
local MOD=2147483647
local function clone(v)local out={};for k,n in pairs(v)do out[k]=n end;return out end
local function uint(v)return type(v)=='number'and v%1==0 and v>=0 and v<=4294967295 end
local function checksum(v)return require('offline/TrumpProfiles').checksum(v)end
-- Fixed-schema checksum: no recursive serializer, key sort, string-format of
-- every number or transient expected-stat table at either wave boundary.
-- It detects accidental edits, not authentication. v1 retains its exact codec.
local ordered={'PhyAtckGain','MagicAtkGain','PhyDefendGain','MagicDefendGain','HitRatio',
  'EvadeRatio','CritRatio','CritHurtHealGain','HealGain','HpAddition','CritHurtReduceGain'}
local supplementFields={receivedHealPct=true,tenacityPct=true}
local profileFields={version=true,revision=true,resID=true,identity=true,giftSkillID=true,
  divisor=true,raw=true,stats=true,supplementRevision=true,supplements=true,integrity=true}
local function v2sum(p)
  local h=41
  local function number(n)h=(h*65599+n)%MOD end
  local function text(s)number(#s);for i=1,#s do number(s:byte(i))end end
  number(p.version);text(p.revision);text(p.supplementRevision)
  number(p.resID);number(p.giftSkillID);number(p.divisor)
  if type(p.identity)=='number'then number(1);number(p.identity)else number(2);text(p.identity)end
  for _,f in ipairs(ordered)do number(p.raw[f]or 0)end
  number(p.supplements.receivedHealPct or 0);number(p.supplements.tenacityPct or 0)
  return h
end
local function index()
  if rows then return rows end
  require('restable/card_gift_skill_desc')
  local out={}
  for id,g in pairs(card_gift_skill_desc)do
    assert(uint(id)and id>0 and g.ID==id,'天赋原配置编号无效')
    local row={raw={},stats={}}
    for field,name in pairs(bindings)do
      local n=g[field];assert(uint(n),'天赋数值字段缺失或无效：'..field)
      row.raw[field]=n;if n~=0 then row.stats[name]=n*100/R.ratioDivisor end
    end
    for field in pairs(zeroOnly)do
      assert(g[field]==0,'天赋字段出现尚未确认的新数值：'..field);row.raw[field]=0
    end
    for field in pairs(g)do
      assert(field=='ID'or field=='Name'or field=='Desc'or bindings[field]or zeroOnly[field],
        '天赋配置含未支持字段：'..field)
    end
    out[id]=row
  end
  rows=out;return rows
end
-- Configuration is immutable during an operation. Maintenance reloads happen
-- between operations; failed rebuilding keeps the prior validated index. Live
-- profiles use frozen raw values and never consult this index during an action.
function T.reload()
  local prior=rows;rows=nil
  local ok,err=pcall(index)
  if not ok then rows=prior;error(err,0)end
end
function T.snapshot(c,identity)
  assert(R.confirmed,'卡牌天赋单位和结算规则尚待确认')
  local h=assert(card_hero_desc[c.resID],'天赋卡牌配置不存在')
  local id=identity or c.instID
  assert((uint(id)and id>0)or(type(id)=='string'and #id>0),'天赋缺少可靠参战身份')
  local gid=h.GiftSkillID;assert(uint(gid),'天赋关联字段无效')
  local source=gid==0 and {raw={},stats={}}or assert(index()[gid],'卡牌关联的天赋不存在')
  assert(S.confirmed and S.revision=='v41-supplements-1','天赋补充规则尚待确认或不受支持')
  local extra=S.rows[gid]or{}
  local p={version=2,revision=R.revision,resID=c.resID,identity=id,giftSkillID=gid,
    divisor=R.ratioDivisor,raw=clone(source.raw),stats=clone(source.stats),
    supplementRevision=S.revision,supplements=clone(extra)}
  for k,v in pairs(extra)do
    assert(supplementFields[k]and uint(v)and v<=100,'不支持的天赋补充字段或数值')
    if v~=0 then p.stats[k]=v end
  end
  p.integrity=v2sum(p);return p
end
function T.validate(p,c,identity)
  assert(type(p)=='table'and(p.version==1 or p.version==2)and p.revision=='v40-talents-1'
    and p.divisor==1000 and p.resID==c.resID and p.identity==(identity or c.instID)
    and uint(p.resID)and uint(p.giftSkillID)and type(p.raw)=='table'and type(p.stats)=='table',
    '天赋快照版本、身份或完整性无效')
  if p.version==2 then
    assert(p.supplementRevision=='v41-supplements-1'and type(p.supplements)=='table',
      '天赋补充快照版本无效')
    for k in pairs(p)do assert(profileFields[k],'天赋快照含未知字段')end
    local count=0
    for _,field in ipairs(ordered)do
      local n=p.raw[field]
      if p.giftSkillID==0 then assert(n==nil,'无天赋快照含伪造数值')
      else
        assert(uint(n)and(not zeroOnly[field]or n==0),'天赋快照原数值无效')
        local name=bindings[field]
        if name then
          assert(p.stats[name]==(n~=0 and n*100/p.divisor or nil),'天赋快照映射无效')
          if n~=0 then count=count+1 end
        end
      end
    end
    for k in pairs(p.raw)do assert(bindings[k]or zeroOnly[k],'天赋快照含未知原字段')end
    for k,v in pairs(p.supplements)do
      assert(supplementFields[k]and uint(v)and v<=100 and p.giftSkillID~=0,'天赋补充快照字段无效')
      assert(p.stats[k]==(v~=0 and v or nil),'天赋补充快照映射无效')
      if v~=0 then count=count+1 end
    end
    local actual=0;for _ in pairs(p.stats)do actual=actual+1 end
    assert(actual==count and p.integrity==v2sum(p),'天赋快照完整性无效')
    return true
  end
  assert(p.integrity==checksum(p),'天赋快照完整性无效')
  local expected={}
  if p.giftSkillID~=0 then
    for field,name in pairs(bindings)do
      local n=p.raw[field];assert(uint(n),'天赋快照原数值无效')
      if n~=0 then expected[name]=n*100/p.divisor end
    end
    for field in pairs(zeroOnly)do assert(p.raw[field]==0,'天赋快照含不支持数值')end
    for field in pairs(p.raw)do assert(bindings[field]or zeroOnly[field],'天赋快照含未知字段')end
  else assert(next(p.raw)==nil,'无天赋快照含伪造数值')end
  assert(require('offline/TrumpProfiles').equal(expected,p.stats),'天赋快照映射无效')
end
function T.stats(u)return u.talents and u.talents.stats or {}end
function T.add(target,u)
  for k,v in pairs(T.stats(u))do target[k]=(target[k]or 0)+v end
  return target
end
function T.forMode(values,u,mode)
  -- The approved missing received-healing value is for normal active healing.
  -- Do not silently change resurrection percentages or periodic/self effects.
  local extra=u.talents and u.talents.supplements
  if mode=='reborn'and extra and extra.receivedHealPct then
    values.receivedHealPct=(values.receivedHealPct or 0)-extra.receivedHealPct
  end
  return values
end
local function validSeed(v)return uint(v)and v>0 and v<MOD end
function T.stream(state)
  assert(state and validSeed(state.seed),'本场天赋随机状态无效')
  return function(n)
    assert(uint(n)and n>0,'天赋随机范围无效')
    state.seed=state.seed*48271%MOD;return state.seed%n+1
  end
end
function T.newBattle(seed,serial)
  assert(validSeed(seed)and uint(serial),'新挑战天赋随机来源无效')
  return {version=T.version,combat={seed=seed},
    talent={seed=(seed+serial*7919+104729)%(MOD-1)+1}}
end
function T.battleRandom(run,legacy)
  if not run.talentBattle then return legacy end
  assert(run.talentBattle.version==T.version,'不支持此天赋战斗随机版本')
  return T.stream(run.talentBattle.combat)
end
function T.open(ctx)
  local battle=ctx.options.talentBattle
  if not battle then
    for _,group in ipairs({ctx.allies,ctx.enemies})do for _,u in ipairs(group)do
      assert(not u.talents,'天赋参战快照缺少本场版本或随机状态')
    end end
    return
  end
  assert(battle.version==T.version,'天赋战斗缓存版本无效')
  ctx.talentRand=T.stream(battle.talent);ctx.talents=true
  ctx.innateAmounts={} -- private to this engine invocation; never serialized
  for _,group in ipairs({ctx.allies,ctx.enemies})do for _,u in ipairs(group)do
    if u.camp==0 then assert(u.talents,'新挑战缺少参战卡牌天赋快照')end
    if u.talents then T.validate(u.talents,{resID=u.resid,instID=u.instID},u.identity or u.instID)end
    -- Preserve the legacy arithmetic order: aura, then talent. Only immutable
    -- modifiers are reused; target HP and all states remain live in settlement.
    local values=require('offline/PowerFieldCombat').stats(ctx,u)
    T.add(values,u);ctx.innateAmounts[u]=values
  end end
end
function T.random(ctx,fallback,source,target,mode)
  if not ctx.talentRand then return fallback end
  local a,t=T.stats(source),T.stats(target)
  -- Preserve established combat draws when gifts do not participate in this
  -- probability check. A target's dodge never changes a healing critical roll.
  local contributes=(a.critPct or 0)~=0
  if mode~='heal'and mode~='reborn'then
    contributes=contributes or(a.hitPct or 0)~=0 or(t.dodgePct or 0)~=0 or(t.tenacityPct or 0)~=0
  end
  return contributes and ctx.talentRand or fallback
end
return T
