-- Default normal attacks only. The reviewed skill index is generated from the
-- original fields; never infer targeting from a skill's display name.
local N={version=1}
local rules=require('offline/NormalTargetRules')
function N.rule(saved)
  local v=saved and saved.normalTargetVersion
  if v==nil then v=0 end
  assert(v==0 or v==N.version,'普通攻击选人快照版本无效，不能可靠续战')
  return v
end
function N.applies(skill,unit,version,ultimate,id)
  if version~=N.version or ultimate~=false or id~=unit.skill then return false end
  local expected=rules.skills[id]
  if not expected then return false end
  for k,v in pairs(expected)do assert(skill[k]==v,'普通攻击选人配置已改变：'..id..'/'..k)end
  return true
end
local function pos(n)return type(n)=='number'and n%1==0 and n>=1 and n<=6 end
local function hp(n)return type(n)=='number'and n>=0 and n<math.huge end
function N.select(unit,candidates)
  assert(pos(unit.pos)and hp(unit.hp),'普通攻击施法者站位或生命无效')
  assert(unit.camp==0 or unit.camp==1,'普通攻击施法阵营无效')
  if unit.hp==0 then return {}end
  assert(#candidates<=6,'普通攻击目标阵型超过六个位置')
  local column=(unit.pos-1)%3;local best,rank;local seen={}
  -- One pass over at most six already-legal candidates. Rank is front/back
  -- first, then cyclic column distance. No sort, RNG, snapshot or account scan.
  -- Read current HP/position for each independent action, never cache either.
  for _,t in ipairs(candidates)do
    assert(pos(t.pos)and hp(t.hp)and(t.camp==0 or t.camp==1)and t.camp~=unit.camp,
      '普通攻击目标阵营、站位或生命无效')
    assert(not seen[t.pos],'普通攻击目标站位重复');seen[t.pos]=true
    if t.hp>0 then
      local n=(t.pos>3 and 3 or 0)+(t.pos-1-column)%3
      if not rank or n<rank then best,rank=t,n end
    end
  end
  return best and {best}or{}
end
return N
