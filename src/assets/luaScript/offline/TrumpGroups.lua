-- Temporary battle-group increments. Original collection bitmaps are untouched.
local G={};local P=require('offline/TrumpProfiles')
require('restable/card_group_desc');require('restable/card_hero_desc')
local function add(t,k,v)t[k]=(t[k]or 0)+v end
local fields={['生命']='hp',['攻击']='atk',['命中']='hitPct',['暴击']='critPct',
  ['闪避']='dodgePct',['韧性']='tenacityPct',['物抗']='physicalResistPct',['物防']='physicalResistPct',
  ['法抗']='magicResistPct',['法防']='magicResistPct',['被治疗']='receivedHealPct',
  ['暴击伤害']='critDamagePct'}
local function value(r,tier,field)
  for i,n in ipairs(r.group.tiers)do if n==tier then
    return (field=='hp'or field=='atk')and r.group.hpAttackPercent[i]or r.group.statPoints[i]
  end end
  error('没有对应组合定性档次：'..tostring(tier))
end
local function parse(r,desc)
  local out={}
  for _,text in ipairs(desc.Attrs)do if text~=''then
    local tier,sign,attribute=text:match('^【(.-)([+-])(.-)】$')
    local f=assert(fields[attribute],'未识别原组合属性：'..text)
    add(out,f,value(r,tier,f)*(sign=='-'and -1 or 1))
  end end
  return out
end
local function complete(d,units)
  local matched={};local minStar=100
  for _,id in ipairs(d.CardList)do if id~=0 then
    local need=assert(card_hero_desc[id]);local found=false
    for _,u in ipairs(units)do
      local h=card_hero_desc[u.resid]
      if not u.buddy and h and h.Type==1 and u.resid%1000==id%1000 and h.Star>=need.Star then
        matched[u.instID]=true;found=true
      end
    end
    if not found then return nil end
    minStar=math.min(minStar,need.Star)
  end end
  return matched,minStar
end
function G.calculate(units,r)
  local out={};for _,u in ipairs(units)do out[u.instID]={hp=0,atk=0,stats={},groups={}}end
  if not r.approvals.groupParameters then return out end
  local effects,seen={},{}
  for _,u in ipairs(units)do if u.trumpEffects and not u.buddy then
    for _,e in ipairs(P.forUnit(u,'combo'))do
      local key=e.source.trumpID..':'..e.source.effectIndex
      if not seen[key]then effects[#effects+1]=e;seen[key]=true end
    end
  end end
  table.sort(effects,function(a,b)return a.source.trumpID<b.source.trumpID end)
  for _,e in ipairs(effects)do
    local best,matched,rank
    for _,d in pairs(card_group_desc)do if d.Name==e.params.comboName then
      local m,n=complete(d,units)
      if m and(not rank or n>rank or(n==rank and d.ID<best.ID))then best,matched,rank=d,m,n end
    end end
    if best then
      local pct={}
      if e.params.percent then for f,n in pairs(parse(r,best))do pct[f]=n*e.params.percent/100 end end
      for attr,tier in pairs(e.params.vagueValues or {})do
        local f=assert(({hp='hp',attack='atk',critical='critPct'})[attr]);add(pct,f,value(r,tier,f))
      end
      for _,u in ipairs(units)do if matched[u.instID]then
        local b=out[u.instID];local base=assert(u.base,'组合缺少卡牌基础快照')
        b.hp=b.hp+math.floor(base.hp*(pct.hp or 0)/100)
        b.atk=b.atk+math.floor(base.atk*(pct.atk or 0)/100)
        for f,n in pairs(pct)do if f~='hp'and f~='atk'then add(b.stats,f,n)end end
        b.groups[#b.groups+1]={id=best.ID,name=best.Name,trump=e.source.trumpID,percent=pct}
      end end
    end
  end
  return out
end
-- New derived previews; calculate above intentionally retains v42 frozen rules.
function G.preview(state,roster)return require('offline/TeamGroups').preview(state,roster)end
function G.additional(state,id,field)return require('offline/TeamGroups').additional(state,id,field)end
return G
