-- New rune facts attach to the existing per-instID Fofa carrier; no new account
-- reads in combat. Legacy carriers lack this version and keep their old rules.
local P={version=1};local C=require('offline/RuneCatalog');local I=require('offline/RuneIndex')
local T=require('offline/Tasks');local Equal=require('offline/TrumpProfiles').equal
local map={[1]='hpPct',[2]='atkPct',[3]='critDamagePct',[4]='critDamageReductionPct',[5]='physicalResistPct',[6]='magicResistPct',
 [7]='physicalAttackPct',[8]='magicAttackPct',[9]='hitPct',[10]='dodgePct',[11]='critPct',[12]='tenacityPct',[13]='healingPct',[14]='receivedHealPct'}
local specials={}
local function special(id)
 local old=specials[id];if old then return old end
 local d=C.get(id);assert(d.Feature==0,'特殊符文引用错误');local text=d.Desc;local x={type=d.Type}
 local function number(pattern)local v=tonumber(text:match(pattern));assert(v,'特殊符文原描述无法解析：'..id);return v end
 if d.Type==2 then x.chance=number('有([%d.]+)%%概率');x.cap=number('上限([%d.]+)万')*10000
 elseif d.Type==6 then x.reduction=number('降低([%d.]+)%%')
 elseif d.Type==4 then x.increase=number('伤害%+([%d.]+)%%')
 elseif d.Type==3 then x.heal=number('生命上限([%d.]+)%%')
 elseif d.Type==5 then x.damage=number('提高([%d.]+)%%')
 elseif d.Type==7 then x.damage=number('提高([%d.]+)%%');x.duration=number('持续([%d.]+)回合')
 elseif d.Type==8 then x.reduction=number('降低([%d.]+)%%');x.damage=number('增加([%d.]+)%%')
 elseif d.Type==9 then x.growth=number('递增([%d.]+)%%');x.cap=number('叠加([%d.]+)次')
 else error('未知特殊符文类型：'..d.Type)end
 specials[id]=x;return x
end
local function from(slots)
 local rules=require('offline/RuneRules');assert(rules.version==1 and rules.firstGrowthRound==1 and rules.stackCap==12,'尚未实现此符文回合策略')
 local r={version=1,hp=0,atk=0,finalDamage=0,finalReduction=0,stats={},slots=T.clone(slots)}
 local seen,attrs,counts={},{},{}
 for _,v in ipairs(slots)do local d=I.inst(v)
  assert(not seen[v.instID],'符文快照实例重复');seen[v.instID]=true
  r.hp=r.hp+(v.hp or 0);r.atk=r.atk+(v.atk or 0);r.finalDamage=r.finalDamage+(v.finalHurt or 0);r.finalReduction=r.finalReduction+(v.finalHurtReduce or 0)
  if d.Feature==0 then assert(not r.special,'特殊符文快照重复');r.special=v.resID;r.effect=T.clone(special(v.resID))
  else assert(not attrs[d.AttrType],'符文快照属性重复');attrs[d.AttrType]=true
   counts[d.Feature]=(counts[d.Feature]or 0)+1;assert(counts[d.Feature]<=3,'符文快照类型超过槽位限制')
   local k=assert(map[d.AttrType],'符文属性尚未映射');r.stats[k]=(r.stats[k]or 0)+(v.attrValue or 0)/100
  end
 end
 assert(#slots<=7 and (#slots-(r.special and 1 or 0))<=6,'符文快照槽位超限')
 if r.special then r.reflection=require('offline/RuneReflection').config(r.special)end
 return r
end
function P.snapshot(c)
 local slots={};for _,v in ipairs(c.list)do slots[#slots+1]=v end
 if c.spec and(c.spec.instID or 0)>0 then slots[#slots+1]=c.spec end
 return from(slots)
end
function P.validate(r)
 if r.version==nil then return end
 assert(r.version==1 and type(r.slots)=='table','符文效果版本无效')
 assert(Equal(r,from(r.slots)),'符文效果快照与装备事实不一致')
end
function P.active(r)return r.version==1 and #r.slots>0 end
function P.attackExtra(r,atk)
 return r.atk+(r.version==1 and math.floor((atk+r.atk)*(r.stats.atkPct or 0)/100)or 0)
end
function P.clear()specials={}end
return P
