-- v33: serializable, isolated battle profiles from exact original descriptions.
-- A profile is immutable by contract: callers receive copies, and validation
-- rebuilds every field from its frozen ownership, never the current player save.
-- The checksum detects accidental edits; source reconstruction, not the checksum
-- alone, validates effect completeness. It is not a save-file authentication MAC.
local P={version=1}
local C=require('offline/TrumpEffectCatalog')
local R=require('offline/TrumpEffectsRules')

local function copy(value)
  if type(value)~='table'then return value end
  local out={};for key,v in pairs(value)do out[key]=copy(v)end;return out
end
local function uint(v)return type(v)=='number'and v>=0 and v==math.floor(v)and v<math.huge end
local function equal(a,b)
  if type(a)~=type(b)then return false end
  if type(a)~='table'then return a==b end
  for key,v in pairs(a)do if not equal(v,b[key])then return false end end
  for key in pairs(b)do if a[key]==nil then return false end end
  return true
end
local function canonical(value,seen)
  local t=type(value)
  if t=='string'then return 's'..#value..':'..value end
  if t=='number'then
    assert(value==value and value~=math.huge and value~=-math.huge,'法宝快照包含无效数字')
    return 'n'..string.format('%.17g',value)..';'
  end
  if t=='boolean'then return value and 'b1'or'b0'end
  if t=='nil'then return 'z'end
  assert(t=='table','法宝快照包含不可序列化字段')
  seen=seen or {};assert(not seen[value],'法宝快照包含循环引用');seen[value]=true
  local keys={}
  for key in pairs(value)do
    assert(type(key)=='string'or type(key)=='number','法宝快照字段键无效')
    keys[#keys+1]=key
  end
  table.sort(keys,function(a,b)
    if type(a)~=type(b)then return type(a)<type(b)end;return a<b
  end)
  local parts={'t{'}
  for _,key in ipairs(keys)do
    parts[#parts+1]=canonical(key,seen);parts[#parts+1]=canonical(value[key],seen)
  end
  parts[#parts+1]='}';seen[value]=nil;return table.concat(parts)
end
local function checksum(profile)
  local raw={};for k,v in pairs(profile)do if k~='integrity'then raw[k]=v end end
  local text=canonical(raw);local a,b=1,0
  for i=1,#text do a=(a+text:byte(i))%65521;b=(b+a)%65521 end
  return string.format('v1-%08x-%d',b*65536+a,#text)
end

local function cardIdentity(card)
  local id=card and(card.resID or card.m_iResID)
  local hero=id and card_hero_desc[id]
  assert(uint(id)and hero and uint(hero.Prof),'法宝快照没有有效的原卡牌类型与属性')
  return id,hero
end
-- Shared snapshot utilities; exported without changing v33 profile semantics.
P.checksum=checksum
P.equal=equal
local function freezeOwnership(state)
  local source=state and state.Trump and state.Trump.list or {}
  assert(type(source)=='table','法宝持有列表无法建立战斗快照')
  local out={};local count=0
  for key in pairs(source)do
    assert(uint(key)and key>0,'法宝持有列表不是连续数组');count=count+1
  end
  assert(count==#source,'法宝持有列表不是连续数组')
  for _,v in ipairs(source)do
    assert(type(v)=='table'and uint(v.id)and uint(v.level),'法宝持有记录无法建立战斗快照')
    out[#out+1]={id=v.id,level=v.level}
  end
  table.sort(out,function(a,b)return a.id==b.id and a.level<b.level or a.id<b.id end)
  return out
end
local function isAura(effect)
  -- A targetOverride selecting all enemies is an action, not a passive aura.
  if effect.kind=='aura'then return true end
  if effect.kind=='leech'and effect.params.target=='allies'then return true end
  if effect.kind=='revive'and effect.params.target=='allFireOnField'then return true end
  return false
end
local function annotateAura(effect,owner)
  local out=copy(effect)
  out.sourceCharacterID=owner.characterID
  out.sourceHeroID=owner.heroID
  out.sourceTrumpID=owner.trumpID
  out.sourceLevel=owner.level
  out.requiresSourceInBattle=true
  return out
end
local function build(frozen,card)
  local id,hero=cardIdentity(card)
  local ownership=C.profileOwned(frozen)
  local out={version=1,resID=id,characterID=id%1000,heroType=hero.Type,prof=hero.Prof,
    trumpID=0,level=0,effects={},auras={},enabled=false,
    unsupported=copy(ownership.unsupported),frozenOwnership=copy(frozen)}
  for _,owned in ipairs(ownership.list)do
    if hero.Type==1 and owned.characterID==out.characterID then
      out.trumpID=owned.trumpID;out.level=owned.level;out.effects=copy(owned.effects)
    end
    for _,e in ipairs(owned.effects)do
      if isAura(e)then out.auras[#out.auras+1]=annotateAura(e,owned)end
    end
  end
  out.enabled=#out.effects>0 or #out.auras>0
  out.integrity=checksum(out)
  return out
end

-- Bounded cache of pure source-derived profiles, never unit/live state.
-- Keys include the complete normalized ownership and hero identity plus a
-- content-checked configuration epoch. Returned snapshots are detached copies.
-- Import validation still checks checksum, identity, every field and source.
local sourceProfiles,sourceCursor={},0
local function sourceProfile(frozen,card)
 local id,h=cardIdentity(card);local epoch=C.checkedRevision()
 for _,entry in pairs(sourceProfiles)do local p=entry.value
  if entry.epoch==epoch and p.resID==id and p.heroType==h.Type and p.prof==h.Prof
   and equal(p.frozenOwnership,frozen)then return p end
 end
 local p=build(frozen,card);sourceCursor=sourceCursor%32+1
 sourceProfiles[sourceCursor]={epoch=epoch,value=p};return p
end
local remember
function P.snapshot(state,card)
  local p=copy(sourceProfile(freezeOwnership(state),card))
  remember(p) -- freshly source-constructed; imported snapshots still validate
  return p
end

-- At most 32 detached validation witnesses; no HP, cooldown, status, trigger,
-- formation, RNG or player save is cached. Never trust table identity alone:
-- every hot query compares the entire public profile to the private witness.
-- A changed value (even with a recomputed checksum), new table, source epoch or
-- hero identity must pass full source reconstruction. Public validate remains
-- available at every import; ensure() reuses source-created witnesses, and
-- bind() makes private detached read-only per-unit views at the wave boundary.
local witnesses,slots,cursor={}, {},0
remember=function(snapshot)
  local old=witnesses[snapshot]
  if old then old.value=copy(snapshot);old.revision=C.revision();return end
  cursor=cursor%32+1
  local expired=slots[cursor]
  if expired then witnesses[expired]=nil end
  slots[cursor]=snapshot;witnesses[snapshot]={value=copy(snapshot),revision=C.revision()}
end

function P.validate(snapshot,card)
  assert(type(snapshot)=='table'and snapshot.version==1,'本场法宝效果快照版本无效')
  -- Canonicalization rejects cycles/non-finite values before recursive equality.
  assert(type(snapshot.integrity)=='string'and checksum(snapshot)==snapshot.integrity,
    '本场法宝效果快照校验失败')
  local id,hero=cardIdentity(card)
  assert(snapshot.resID==id and snapshot.characterID==id%1000 and snapshot.prof==hero.Prof
    and snapshot.heroType==hero.Type,'本场法宝效果快照角色归属无效')
  assert(type(snapshot.frozenOwnership)=='table','本场法宝效果快照缺少冻结持有记录')
  local frozen=freezeOwnership({Trump={list=snapshot.frozenOwnership}})
  assert(equal(frozen,snapshot.frozenOwnership),'本场法宝冻结持有记录顺序或字段无效')
  local expected=sourceProfile(frozen,card)
  assert(equal(snapshot,expected),'本场法宝效果快照来源或完整性无效')
  remember(snapshot)
  return true
end

local function validated(snapshot)
  assert(type(snapshot)=='table','本场法宝效果快照版本无效')
  local entry=witnesses[snapshot]
  local hero=card_hero_desc[snapshot.resID]
  if not entry or entry.revision~=C.revision()or not hero
    or snapshot.prof~=hero.Prof or snapshot.heroType~=hero.Type
    or not equal(snapshot,entry.value)then
    P.validate(snapshot,{resID=snapshot.resID})
    entry=witnesses[snapshot]
  end
  return entry.value
end

local mathFields={
  'finalDamage','finalHeal','physicalAttackPct','magicAttackPct',
  'physicalResistPct','magicResistPct','hitPct','dodgePct','tenacityPct','ultimatePct',
  -- These fields stay zero here. The engine may later populate approved status,
  -- condition and aura values on its own per-action copy, never in this profile.
  'critPct','critDamagePct','critDamageReductionPct','damagePct','conditionalDamagePct',
  'healingPct','activeHealDownPct','receivedHealPct','elementReductionPct'
}
local direct={finalDamage='value',finalHeal='value',physicalAttackPct='percent',
  magicAttackPct='percent',physicalResistPct='percent',magicResistPct='percent',
  hitPct='percent',dodgePct='percent',tenacityPct='percent',ultimatePct='percent'}

local function profileStats(snapshot)
  local out={};for _,field in ipairs(mathFields)do out[field]=0 end
  if not snapshot.enabled then return out end
  assert(R.approvals and R.approvals.math==true,'法宝战斗结算公式尚未确认')
  for _,effect in ipairs(snapshot.effects)do
    local field=direct[effect.kind]
    if field then
      local value=effect.params[field]
      assert(type(value)=='number','法宝确定性属性缺少原值')
      out[effect.kind]=out[effect.kind]+value
    end
  end
  return out
end

-- Fresh source-created witnesses already contain the complete source checks.
-- Imported/edited profiles still reconstruct fully through validated().
function P.ensure(snapshot,card)
 local id,h=cardIdentity(card)
 assert(snapshot.resID==id and snapshot.characterID==id%1000 and snapshot.prof==h.Prof and snapshot.heroType==h.Type,'本场法宝效果快照角色归属无效')
 validated(snapshot);return true
end
function P.stats(snapshot)return profileStats(validated(snapshot))end

function P.effects(snapshot,kind)
  snapshot=validated(snapshot)
  local out={}
  for _,effect in ipairs(snapshot.effects)do
    if kind==nil or effect.kind==kind then out[#out+1]=copy(effect)end
  end
  return out
end
-- Private detached data for one engine invocation, never HP/status/RNG.
-- Every wave checks public contents against the source-created witness or
-- fully reconstructs an imported snapshot. Public validate remains complete.
local bound=setmetatable({},{__mode='k'})
function P.bind(u)
  if not u.trumpEffects then return end
  local v=copy(validated(u.trumpEffects));local byKind={}
  for _,e in ipairs(v.effects)do local a=byKind[e.kind]or {};byKind[e.kind]=a;a[#a+1]=e end
  bound[u]={profile=v,byKind=byKind,stats=profileStats(v),revision=C.revision()}
end
local function binding(u)
  local b=bound[u]
  if b then assert(b.revision==C.revision(),'本场法宝配置已改变，请重新建立挑战')end
  return b
end
-- Internal read-only entries; status constructors clone on mutation.
function P.forUnit(u,kind)
  local b=binding(u)
  if not b then return u.trumpEffects and P.effects(u.trumpEffects,kind)or {}end
  return kind and(b.byKind[kind]or {})or b.profile.effects
end
function P.unitStats(u)
  local b=binding(u);return b and copy(b.stats)or(u.trumpEffects and P.stats(u.trumpEffects)or {})
end
return P
