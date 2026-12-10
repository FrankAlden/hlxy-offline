-- Native animation resources are separate from server-side skill mechanics.
local N={}
local function copy(v)if type(v)~='table'then return v end;local out={};for k,x in pairs(v)do out[k]=copy(x)end;return out end
function N.install(id,source,name,logic)
 require('luaScript/skill/res/skill'..source)
 local d=copy(assert(skillResTable[source],'原技能动画资源不存在'))
 d['技能ID']=tostring(id);d['技能名称']=name;d['技能类别']='普通攻击'
 d['目标范围']=logic==6 and '全体攻击' or '单体攻击'
 d['测试目标个数']=assert(({[1]='前排',[2]='后排',[6]='全体',[7]='随机两个',[8]='随机三个'})[logic])
 skillResTable[id]=d
 return d
end
return N
