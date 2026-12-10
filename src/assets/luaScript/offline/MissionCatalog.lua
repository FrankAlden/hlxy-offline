-- Chapter/type encoding is the original CommonFunc contract. Progression order
-- follows PrevMissionID links, never mission-ID subtraction or numeric sorting.
local C={}
require('restable/card_pworld_desc');require('restable/card_pworld_info_desc')
function C.parts(id)
  return math.floor(id/100000)%10,math.floor(id/100)%1000,id%100
end
function C.anchor(id)return math.floor(id/100)*100+1 end
function C.build()
  local out={ranks={},groups={},ordered={[1]={},[2]={}}}
  for id,d in pairs(card_pworld_desc)do
    local ty,chapter=C.parts(id);local root=C.anchor(id)
    if ty==1 or ty==2 then
      assert(card_pworld_info_desc[root],'章节配置缺失')
      local g=out.groups[root]or {id=root,type=ty,chapter=chapter,missions={}}
      out.groups[root]=g;g.missions[#g.missions+1]=id
    end
  end
  for ty=1,2 do
    local children={};local total=0
    for id,d in pairs(card_pworld_desc)do if C.parts(id)==ty then
      assert(not children[d.PrevMissionID],'关卡顺序存在分叉，不能推断经验顺序')
      children[d.PrevMissionID]=id;total=total+1
    end end
    local id=children[0];local n=0
    while id do
      assert(not out.ranks[id],'关卡顺序成环');n=n+1
      out.ranks[id]=n;out.ordered[ty][n]=id;id=children[id]
    end
    assert(n==total,'关卡顺序不完整，不能推断经验顺序')
  end
  for _,g in pairs(out.groups)do table.sort(g.missions,function(a,b)return out.ranks[a]<out.ranks[b]end)end
  return out
end
local cache
function C.get()if not cache then cache=C.build()end;return cache end
function C.rank(id)return C.get().ranks[id]end
function C.stars(state,id)
  local n=state.cleared[tostring(id)]
  -- Only a saved integral 0..3 is evidence; do not infer from progress IDs.
  if type(n)~='number'or n%1~=0 or n<0 or n>3 then return 0 end
  return n
end
function C.summary(state,root)
  local g=assert(C.get().groups[root],'章节或难度不存在')
  local total,least=0,3
  for _,id in ipairs(g.missions)do local star=C.stars(state,id);total=total+star;least=math.min(least,star)end
  return total,least
end
function C.finished(state,ty)
  if require('offline/BeginnerAccess').enabled(state)then
    local list=C.get().ordered[ty]or{};return list[#list]or 0
  end
  local last=0
  for _,id in ipairs(C.get().ordered[ty]or {})do if C.stars(state,id)>0 then last=id end end
  -- A valid old progress pointer proves an unlocked position, not its star
  -- ratings. Preserve that position without manufacturing per-stage stars.
  local saved=state.progress
  if type(saved)=='number'and C.parts(saved)==ty and C.rank(saved)
    and C.rank(saved)>(C.rank(last)or 0)then last=saved end
  return last
end
return C
