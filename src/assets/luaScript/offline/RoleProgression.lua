-- Player XP is a balance within the current level, as used by the original UI.
local R = {version=1}

function R.calculate(level,xp)
  require('restable/card_level_desc')
  assert(type(level)=='number' and level>=1 and level==math.floor(level)
    and card_level_desc[level], '玩家等级无效')
  assert(type(xp)=='number' and xp>=0 and xp<1e15 and xp==math.floor(xp),
    '玩家经验无效')
  -- Never spend XP on a level for which the APK has no next-level row.
  while card_level_desc[level+1] do
    local cost=card_level_desc[level].XP
    assert(cost and cost>0, '玩家升级经验配置无效')
    if xp<cost then break end
    xp=xp-cost;level=level+1
  end
  return level,xp
end

function R.add(role,gain,state)
  assert(type(gain)=='number' and gain>=0 and gain==math.floor(gain), '获得经验无效')
  local previous=role.level
  role.level,role.xp=R.calculate(role.level,role.xp+gain)
  if state and role.level>previous then
    role.leaderShip=role.leaderShip+card_level_desc[role.level].Leadership-card_level_desc[previous].Leadership
  end
  if state and state.starterProfileVersion==1 and role.level>previous then
    local before,after=card_level_desc[previous],card_level_desc[role.level]
    -- Newbie base capacities grow with level; preserve later VIP/expansion bonuses.
    for key,field in pairs({bagLimit='BagLimit',frdLimit='FrdLimit'})do
      role[key]=role[key]+after[field]-before[field]
    end
  end
end

function R.migrate(state)
  if (state.roleProgressionVersion or 0)>=R.version then return false end
  local oldLevel=state.role.level
  R.add(state.role,0)
  -- Old cached waves contain unspent XP too. Convert their display snapshots
  -- without re-running a battle or touching its committed rewards/instance IDs.
  local run=state.fight
  if run and run.dropVersion==1 then
    run.startLevel,run.startXp=R.calculate(run.startLevel or oldLevel,run.startXp)
    for _,result in pairs(run.results) do
      local diff=result.levelupDiff
      local afterLevel,afterXp=R.calculate(diff.level.after,diff.xp.after)
      diff.level={before=run.startLevel,after=afterLevel}
      diff.xp={before=run.startXp,after=afterXp}
    end
  end
  -- The caller commits this marker together with the corrected role and cache.
  state.roleProgressionVersion=R.version
  return true
end

return R
