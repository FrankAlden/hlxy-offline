require('luaScript/skill/res/skill11100241')
local function copy(value)
  if type(value)~='table' then return value end
  local result={}
  for k,v in pairs(value) do result[k]=copy(v) end
  return result
end
local skill=copy(assert(skillResTable[11100241]))
skill['技能ID']='11740201'
skill['技能名称']='桂魄'
skillResTable[11740201]=skill
