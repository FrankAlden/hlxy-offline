-- v77: one current index per account (weak keys). It holds no account backref.
-- Inventory is private to RuneEquipment. Mutators validate before/after, bump
-- revision and invalidate. Rollback/reload changes the root object. Full import
-- validation checks global uniqueness; snapshots recheck the selected <=7 slots.
local I={};local C=require('offline/RuneCatalog');local E=require('offline/FeatureEconomy')
local cache=setmetatable({},{__mode='k'})
local function array(t)
 assert(type(t)=='table','符文数组无效');local n=0
 for k in pairs(t)do n=n+1;assert(E.uint(k)and k>=1 and k<=#t,'符文数组索引无效')end
 assert(n==#t,'符文数组有空洞')
end
function I.inst(v,special)
 assert(type(v)=='table'and E.uint(v.instID)and v.instID>0,'符文实例编号无效')
 local d=C.get(v.resID)
 assert(E.uint(v.level)and v.level>=1 and(d.Feature==0 and v.level==1 or d.Feature~=0 and v.level<=d.LevelMax),'符文等级无效')
 if special~=nil then assert((d.Feature==0)==special,'符文槽位类型错误')end
 assert((v.attrType or 0)==d.AttrType and E.uint(v.attrValue or 0),'符文属性类型或数值无效')
 assert(E.uint(v.upgradeProb or 0)and(v.upgradeProb or 0)<=10000,'符文精炼概率无效')
 for _,k in ipairs({'hp','atk','finalHurt','finalHurtReduce'})do assert(E.uint(v[k]or 0),'符文洗练数值无效')end
 return d
end
function I.owner(c)
 assert(type(c)=='table'and C.character(c.characterID)and type(c.list)=='table'and #c.list<=6,'符文角色或槽位无效')
 assert(E.uint(c.bp or 0),'符文战力记录无效');array(c.list);local attrs,counts,seen={},{},{}
 for _,v in ipairs(c.list)do local d=I.inst(v,false)
  assert(not attrs[d.AttrType]and not seen[v.instID],'同属性符文或实例重复装备');attrs[d.AttrType]=true;seen[v.instID]=true
  counts[d.Feature]=(counts[d.Feature]or 0)+1;assert(counts[d.Feature]<=3,'同类符文超过原三个槽位限制')
 end
 if c.spec and(c.spec.instID or 0)>0 then I.inst(c.spec,true);assert(not seen[c.spec.instID],'符文实例重复')end
end
function I.validate(s,static)
 if static~=false then C.validate()end;local r=s.rune
 local x={r=r,revision=s.runeRevision or 0,bag={},characters={},high=s.runeNextInstID or 0}
 assert(E.uint(x.high)and E.uint(x.revision),'符文高水位或版本无效')
 if r then
  assert(type(r.runeList)=='table'and type(r.characterList)=='table'and E.uint(r.consumeTb),'符文记录无效')
  array(r.runeList);array(r.characterList)
  x.bagRef=r.runeList;x.charRef=r.characterList;x.n=#r.runeList;x.c=#r.characterList
  local all={}
  local function remember(v)assert(not all[v.instID],'符文全局实例重复');all[v.instID]=true;x.high=math.max(x.high,v.instID)end
  for i,v in ipairs(r.runeList)do I.inst(v);remember(v);x.bag[v.instID]={value=v,pos=i}end
  for _,v in ipairs(r.characterList)do I.owner(v);assert(not x.characters[v.characterID],'符文角色重复');x.characters[v.characterID]=v
   for _,a in ipairs(v.list)do remember(a)end;if v.spec and(v.spec.instID or 0)>0 then remember(v.spec)end
  end
 end
 cache[s]=x;return x
end
function I.get(s)
 local x=cache[s];local r=s.rune
 if not x or x.r~=r or x.revision~=(s.runeRevision or 0)or(r and(x.bagRef~=r.runeList or x.charRef~=r.characterList or x.n~=#r.runeList or x.c~=#r.characterList))then x=I.validate(s,false)end
 return x
end
function I.invalidate(s)cache[s]=nil end
return I
