-- v77: immutable scalar index of original rune tables. No inventory or balances.
-- Reloading a source table or calling invalidate rebuilds the index. Original UI
-- may append display-only fields; battle indexes never retain those tables.
local C={version=1};local rows,source,roots,ids,characters,characterSource
local fields={'ID','Feature','Type','Stage','NextID','AttrType','AttrGrow','CanLvup','CanLearn','LevelMin','LevelMax','LearnAttrA','LearnAttrB','ActivePos','Bp','IsLevelBp','Name','Desc','PlaceDesc1'}
local function uint(n)return type(n)=='number'and n%1==0 and n>=0 and n<=4294967295 end
local function load()
 require('restable/rune_desc');require('restable/rune_lvup');require('restable/rune_upclass');require('restable/rune_decompose')
 require('restable/card_collections_desc')
 if rows and source==rune_desc and characterSource==card_collections_desc then return end
 local profile=package.loaded['offline/RuneProfile'];if profile then profile.clear()end
 rows={};roots={};ids={};source=rune_desc
 for id,d in pairs(source)do
  assert(uint(id)and id==d.ID,'符文配置ID无效')
  local v={};for _,k in ipairs(fields)do v[k]=k=='PlaceDesc1'and d.PlaceDesc and d.PlaceDesc[1]or d[k]end
  assert(v.Feature>=0 and v.Feature<=3 and v.Stage>=1 and v.Stage<=6 and uint(v.AttrGrow),'符文配置字段无效')
  assert(v.ActivePos==0,'尚未实现此符文位置限制')
  rows[id]=v;ids[#ids+1]=id
 end
 table.sort(ids)
 characterSource=card_collections_desc;characters={}
 for _,d in pairs(card_collections_desc)do characters[d.CollectionsID]=true end
 local previous={}
 for id,d in pairs(rows)do if d.NextID~=0 then
  local n=assert(rows[d.NextID],'符文进阶配置缺失')
  assert(not previous[n.ID]and n.Feature==d.Feature and n.Type==d.Type and n.AttrType==d.AttrType and n.Stage==d.Stage+1,'符文进阶链冲突')
  previous[n.ID]=id
 end end
 for _,id in ipairs(ids)do local n=id;local seen={}
  while previous[n]do assert(not seen[n],'符文进阶链循环');seen[n]=true;n=previous[n]end
  roots[id]=n
 end
end
function C.get(id)load();return assert(rows[id],'符文配置不存在：'..tostring(id))end
function C.root(id)C.get(id);return roots[id]end
function C.ids()load();return ids end
function C.character(id)load();return characters[id]==true end
function C.invalidate()rows=nil;source=nil end
function C.validate()
 load()
 for _,id in ipairs(ids)do for _,k in ipairs(fields)do assert(rows[id][k]==(k=='PlaceDesc1'and rune_desc[id].PlaceDesc and rune_desc[id].PlaceDesc[1]or rune_desc[id][k]),'符文原配置已变化，须重新建立索引')end end
 local found={};for _,d in pairs(card_collections_desc)do assert(characters[d.CollectionsID],'角色配置变化，须重新建立符文索引');found[d.CollectionsID]=true end
 for id in pairs(characters)do assert(found[id],'角色配置变化，须重新建立符文索引')end
 local n=0;for id in pairs(rune_desc)do assert(rows[id],'符文配置增加，须重新建立索引');n=n+1 end
 assert(n==#ids,'符文配置减少，须重新建立索引')
end
function C.decompose(id,level)
 local d=C.get(id);assert(level<40 and d.Stage<6,'仅40级以下、橙阶以下符文可分解')
 if d.Feature==0 then
  assert(d.Stage<=3,'仅灰、白、绿特殊符文可分解')
  -- Original rune_ability_decompose.lua: 狂暴/释厄 and other special families.
  local a=(C.root(id)==69200031 or C.root(id)==69200081)and{200,220,250}or{400,420,450}
  return 0,a[d.Stage]
 end
 local v=assert(rune_decompose[d.Stage],'分解收益缺少原配置')
 assert(v.RuneStoneMin==v.RuneStoneMax and v.RuneFairyMin==v.RuneFairyMax,'随机分解收益尚未恢复')
 return v.RuneStoneMin,v.RuneFairyMin
end
return C
