-- This client has no native ZhenWu animation. Use Yang Jian's own XuanBing
-- projectile presentation with all-target metadata, not the shared YiShan.
require('luaScript/skill/res/skill11730110')
local function clone(v)
 if type(v)~='table'then return v end
 local out={};for k,x in pairs(v)do out[k]=clone(x)end;return out
end
local d=clone(assert(skillResTable[11730110]))
d['技能ID']='11730112';d['技能名称']='真武';d['技能类别']='普通攻击'
d['目标范围']='全体攻击';d['测试目标个数']='全体'
skillResTable[11730112]=d
