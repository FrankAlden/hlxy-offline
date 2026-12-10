-- v92 user-requested six-slot preset and ordinary Pangu-seal wash caps.
local U={version=1,ids={69111016,69121016,69111056,69111046,69121046,69121056}}
local names={'hp','atk','finalHurt','finalHurtReduce'}
local function wash(v,d)
 if d.Feature==0 or d.CanLearn~=1 or d.Stage<3 then return end
 local p=card_cs_pb
 local caps={p.RUNE_LEARN_HP_MAX,p.RUNE_LEARN_ATK_MAX,p.RUNE_LEARN_HURT_MAX,p.RUNE_LEARN_HURT_REDUCE_MAX}
 for _,name in ipairs(names)do v[name]=0 end
 for _,kind in ipairs({d.LearnAttrA,d.LearnAttrB})do
  assert(names[kind]and caps[kind],'盘古印洗练上限缺失')
  v[names[kind]]=caps[kind]*2
 end
end
function U.migrate(s)
 if s.requestedRunePresetVersion==U.version then return false end
 local C=require('offline/RuneCatalog');local I=require('offline/RuneIndex')
 local r=s.rune
 if r then
  local index=I.validate(s);local high=index.high
  for _,owner in ipairs(r.characterList)do
   local pool={};for _,v in ipairs(owner.list)do pool[#pool+1]=v end
   local chosen={}
   for _,id in ipairs(U.ids)do
    local d=C.get(id);local v
    for i,old in ipairs(pool)do if C.get(old.resID).AttrType==d.AttrType then v=table.remove(pool,i);break end end
    if not v then high=high+1;v={instID=high}end
    v.resID=id;v.level=d.LevelMax;v.upgradeProb=0
    v.attrType=d.AttrType;v.attrValue=d.AttrGrow*v.level;wash(v,d)
    chosen[#chosen+1]=v
   end
   -- Preserve displaced equipment as bag instances, never silently discard it.
   for _,v in ipairs(pool)do r.runeList[#r.runeList+1]=v end
   owner.list=chosen;owner.bp=0
   for _,v in ipairs(chosen)do owner.bp=owner.bp+(C.get(v.resID).Bp or 0)end
   if owner.spec and(owner.spec.instID or 0)>0 then owner.bp=owner.bp+(C.get(owner.spec.resID).Bp or 0)end
  end
  for _,v in ipairs(r.runeList)do wash(v,C.get(v.resID))end
  s.runeNextInstID=high;s.runeRevision=(s.runeRevision or 0)+1
  I.invalidate(s);I.validate(s)
 end
 s.requestedRunePresetVersion=U.version
 return true
end
return U
