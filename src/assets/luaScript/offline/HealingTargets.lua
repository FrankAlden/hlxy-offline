-- Only active healing target selection. Self-heals, leech, HOTs and resurrection
-- retain their separate v34 event/object rules. Never consumes battle RNG.
local H={version=1}
local function integer(v)return type(v)=='number'and v%1==0 and v>=0 and v<=4294967295 end
local function identity(u)return u.instID or u.resid or 0 end
function H.stable(a,b)
  if a.pos~=b.pos then return a.pos<b.pos end
  return identity(a)<identity(b)
end
-- Compare exact integer fractions without overflowing Lua 5.1's 53-bit integer
-- precision when valid uint32 effective HP is near the protocol ceiling.
local function fraction(a,b,c,d)
  local reverse=false
  while true do
    local x,y=math.floor(a/b),math.floor(c/d)
    if x~=y then if reverse then return x>y else return x<y end end
    a,c=a%b,c%d
    if a==0 or c==0 then
      if a==c then return nil end
      if reverse then return c==0 else return a==0 end
    end
    a,b,c,d=b,a,d,c;reverse=not reverse
  end
end
function H.less(a,b)
  local result=fraction(a.hp,a.maxhp,b.hp,b.maxhp)
  if result==nil then return H.stable(a,b)end
  return result -- lower remaining fraction = higher lost-life fraction
end
function H.pool(team,source,predicate)
  local out,positions,ids={},{},{}
  for _,u in ipairs(team)do
    assert(integer(u.maxhp)and u.maxhp>0 and integer(u.hp)and u.hp<=u.maxhp,
      '治疗目标生命快照无效；不能补血修复损坏快照')
    assert(integer(u.pos)and u.pos>=1 and u.pos<=6 and not positions[u.pos],
      '治疗阵型位置重复或越界')
    assert(u.camp==source.camp,'治疗阵营不匹配')
    if u.instID then
      assert(integer(u.instID)and u.instID>0 and not ids[u.instID],'治疗参战实例重复或无效')
      ids[u.instID]=true
    end
    positions[u.pos]=true
    if u.hp>0 and (not predicate or predicate(u))then out[#out+1]=u end
  end
  table.sort(out,H.stable);return out
end
function H.rank(pool,count)
  assert(integer(count)and count>=1 and count<=6,'治疗目标数量无效')
  local out={};for _,u in ipairs(pool)do out[#out+1]=u end
  table.sort(out,H.less)
  while #out>count do table.remove(out)end
  return out
end
local function maximum(pool)
  local out={};for _,u in ipairs(pool)do out[#out+1]=u end
  table.sort(out,function(a,b)return a.maxhp==b.maxhp and H.stable(a,b)or a.maxhp>b.maxhp end)
  return out[1]
end
local function combine(a,b)return a==b and {a}or {a,b}end
function H.select(skill,source,team,count)
  assert(skill.Target==1 and skill.Effect==9,'仅普通治疗可进入治疗排序')
  local logic=tonumber(skill.TargetLogic);local predicate
  if logic==1 then predicate=function(u)return u.pos<=3 end
  elseif logic==2 or logic==15 or logic==19 then predicate=function(u)return u.pos>3 end
  elseif logic==10 then predicate=function(u)return (u.pos-1)%3==(source.pos-1)%3 end end
  local pool=H.pool(team,source,predicate)
  if #pool==0 then return {}end
  if logic==6 then return pool end -- all legal living allies, same stable order
  -- Explicit original fixed-object rules take precedence over generic triage.
  if logic==12 then return {maximum(pool)}end
  if logic==17 then return combine(maximum(pool),H.rank(pool,1)[1])end
  if logic==21 then
    local low=pool[1];for _,u in ipairs(pool)do
      if u.maxhp<low.maxhp or u.maxhp==low.maxhp and H.stable(u,low)then low=u end
    end
    return combine(maximum(pool),low)
  end
  if logic==9 then
    local front={};for _,u in ipairs(pool)do if u.pos<=3 then front[#front+1]=u end end
    pool=#front>0 and front or pool
  end
  if not count then
    if logic==0 or logic==11 or logic==13 or logic==16 or logic==19 then count=1
    elseif logic==4 or logic==5 or logic==8 then count=3
    elseif logic==7 then count=2
    elseif logic==20 then
      -- The original generic code 20 has no count table. Keep the unchanged
      -- legacy one-target base; Fofa's confirmed two-target stage supplies count.
      count=1
      if skill.ID==11100251 then
        assert(skill.Type==0 and skill.Desc=='恢复两名队友生命，并附加【降龙】效果','叱令目标配置变更，须重新核对')
        count=2
      end
    elseif logic==1 or logic==2 or logic==9 or logic==10 or logic==15 then count=#pool
    else error('未核对的治疗目标规则：'..tostring(logic))end
  end
  return H.rank(pool,count)
end
return H
