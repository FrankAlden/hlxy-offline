-- Protocol-only helpers. The caller has already resolved HP, duration, chance,
-- shields and resurrection eligibility; this module never mutates combat state.
local W={version=1,actionID=11500030}
require('restable/card_buff_desc')

local function uint(n,max)
  return type(n)=='number'and n==n and n%1==0 and n>=0 and n<=(max or 2147483647)
end
local function address(target)
  assert(type(target)=='table'and(target.camp==0 or target.camp==1),'状态目标阵营无效')
  local pos=target.pos or target.arrayPos
  assert(uint(pos,6)and pos>=1,'状态目标站位无效')
  return target.camp,pos
end
local function action(target,effects,id)
  local camp,pos=address(target)
  -- 11500030 is an original single-hit auxiliary resource with no launch/target
  -- animation. Only a REBORN effect starts resurrection. It is not 11500010,
  -- so PreprocessFightRounds cannot merge successive state transitions.
  return {type=0,ID=id or W.actionID,src={camp=2,arrayPos=1},
    targets={{camp=camp,arrayPos=pos,effects=effects}}}
end
local function buff(id)
  assert(uint(id)and card_buff_desc[id],'状态图标必须使用原Buff ID')
  return id
end
local function one(kind,value)
  return {{type=kind,val=value,valEx=0}}
end

function W.status(target,pb,kind,buffID)
  local kinds={add=pb.ADD_BUFF,del=pb.DEL_BUFF,resist=pb.RESIST_BUFF}
  local k=assert(kinds[kind],'状态回包类型无效')
  return action(target,one(k,buff(buffID)))
end

function W.life(target,pb,kind,amount,options)
  assert(uint(amount),'生命效果数值超出原int32范围')
  options=options or {}
  assert(type(options)=='table','生命效果选项无效')
  assert(options.critical==nil or type(options.critical)=='boolean','暴击标记必须为布尔值')
  local k,value
  if kind=='heal' then k=options.critical and pb.HEAL_CRIT or pb.HEAL;value=amount
  elseif kind=='hurt' then k=options.critical and pb.HURT_CRIT or pb.HURT;value=amount
  elseif kind=='reborn' then assert(amount>0,'复活生命必须大于零');k=pb.REBORN;value=amount
  elseif kind=='regen' then k=pb.AUTOHEAL;value=amount
  elseif kind=='bleed' then k=pb.AUTOHEAL;value=-amount
  elseif kind=='evade' then assert(amount==0,'闪避不携带伤害');k=pb.HURT_EVADE;value=0
  else error('生命回包类型无效')end
  -- Exactly one target/effect per action: no multi-hit division, no concurrent
  -- targets, and no REBORN+multiple-ADD_BUFF overwrite in SkillPhaseTarget.
  return action(target,one(k,value))
end

function W.idle(target,pb)
  assert(pb.BUFF_SKILL_ID==11500010,'原状态技能ID不匹配')
  -- A real target keeps SPBuilder's target phase valid; an empty effects list
  -- represents no HP/status change. Do not invent a zero-damage hit or skill ID.
  return action(target,{},pb.BUFF_SKILL_ID)
end

function W.buffs(ids)
  assert(ids==nil or type(ids)=='table','初始状态列表无效')
  local out,seen={},{}
  local count=0
  for k in pairs(ids or {})do
    assert(uint(k,#ids)and k>=1,'初始状态必须为连续ID数组');count=count+1
  end
  assert(not ids or count==#ids,'初始状态数组不能有空洞')
  for _,id in ipairs(ids or {})do
    buff(id)
    if not seen[id]then seen[id]=true;out[#out+1]=id end
  end
  table.sort(out)
  return out
end

function W.initial(units)
  assert(type(units)=='table','战斗阵容无效')
  local out,seen={},{};local groupCamp
  for _,unit in ipairs(units)do
    local camp,pos=address(unit)
    groupCamp=groupCamp or camp
    assert(groupCamp==camp and not seen[pos],'初始阵容必须同阵营且站位唯一')
    seen[pos]=true
    local id=unit.resid or unit.resID
    assert(uint(id,4294967295)and id>0,'初始卡牌资源ID无效')
    -- CardArrayUnit HP is uint64; Lua numbers are exact only up to 2^53-1.
    assert(uint(unit.hp,9007199254740991)and uint(unit.maxhp,9007199254740991)
      and unit.maxhp>0 and unit.hp<=unit.maxhp,
      '初始卡牌生命无效')
    out[#out+1]={resid=id,arrayPos=pos,hp=unit.hp,maxhp=unit.maxhp,lefthp=unit.hp,
      buffList=W.buffs(unit.buffList)}
  end
  table.sort(out,function(a,b)return a.arrayPos<b.arrayPos end)
  return out
end

return W
