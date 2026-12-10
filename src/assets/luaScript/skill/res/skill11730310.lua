-- Native HanDi normal-attack resource; keep its complete dynamic hit path.
require('luaScript/skill/res/skill11400033')
local function clone(v)
 if type(v)~='table'then return v end
 local out={};for k,x in pairs(v)do out[k]=clone(x)end;return out
end
local d=clone(assert(skillResTable[11400033]))
d['技能ID']='11730310';d['技能名称']='撼地';d['技能类别']='普通攻击'
skillResTable[11730310]=d
