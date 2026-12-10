require('luaScript/skill/res/skill11220001')
local function copy(value)
  if type(value)~='table' then return value end
  local result={}
  for k,v in pairs(value) do result[k]=copy(v) end
  return result
end
local skill=copy(assert(skillResTable[11220001]))
skill['技能ID']='11740202'
skill['技能名称']='高级仙霖'
skillResTable[11740202]=skill
