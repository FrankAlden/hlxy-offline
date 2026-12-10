-- The existing offline manual-clear rules, shared by manual fights and sweeps.
-- These are user-confirmed offline rewards, not official server drop rates.
local R={playerXpMultiplier=2,xpPerMissionStep=5,experienceMultiplier=10}
function R.experience(id,stage)
  local rank=id and require('offline/MissionCatalog').rank(id)or 1
  return ((20+stage*5)*R.playerXpMultiplier+((rank or 1)-1)*R.xpPerMissionStep)*R.experienceMultiplier
end
function R.wave(O,stage,id)
  local xp,by=R.experience(id,stage),500+stage*100
  require('offline/RoleProgression').add(O.state.role,xp,O.state)
  require('offline/FeatureEconomy').money(O.state,'by',by)
  return xp,by
end
function R.finish(O,id,stars)
  local key=tostring(id);local first=not O.state.cleared[key]
  assert(stars%1==0 and stars>=0 and stars<=3,'无效通关星级')
  O.state.cleared[key]=math.max(stars,require('offline/MissionCatalog').stars(O.state,id))
  local tb=first and 50 or 0;O.state.role.tb=O.state.role.tb+tb
  -- Activity progress has its own per-mission record; never replace the old
  -- normal/hard progress pointer with a numerically larger activity ID.
  -- v93: 判据从"不是造化"收紧为"类型 1/2"：特殊金身挑战(41310001~05)、帮派BOSS 这类
  --      活动关 ID 更大，清关后绝不能顶掉主线指针（它们只记在自己的 cleared 里）。
  local ty=math.floor(id/100000)%10
  if ty==1 or ty==2 then O.state.progress=math.max(O.state.progress or 0,id)end
  return tb
end
function R.card(O,resID,reservedID)
  resID=require('offline/PurpleDrops').card(resID)
  local c=O.card(resID,require('offline/BattleDrops').cardLevel,
    reservedID or require('offline/CardInstances').allocate(O.state))
  O.state.cards[#O.state.cards+1]=c
  -- Reward acquisitions are not preset grants. Write an explicit false so
  -- neither orphaned save marks nor the old UI cache can lock a new drop.
  require('offline/MainCardProtection').set(O.state,c.instID,false)
  return c
end
function R.material(O,id)
  if require('offline/Fairyland').isMission(id)then return require('offline/Fairyland').material(O,id)end
  local scoreID=card_pworld_desc[id].LootScore or 0
  if scoreID==0 then return nil end
  require('restable/card_scoredesc')
  assert(card_scoredesc[scoreID],'缺少通关材料配置')
  local key=tostring(scoreID);local value=(O.state.scores[key] or 0)+1
  O.state.scores[key]=value
  return {scoreID=scoreID,value=1},{scoreID=scoreID,scoreValue=value}
end
-- Preserve the original material path and append explicitly configured per-clear
-- rewards. Both manual settlement and sweep consume this same ordered list.
function R.materials(O,id)
  local items,changes={},{}
  local function add(item,change)
    if item then
      for i,v in ipairs(items)do if v.scoreID==item.scoreID then v.value=v.value+item.value;changes[i]=change;return end end
      items[#items+1]=item;changes[#changes+1]=change
    end
  end
  local configured,notices=require('offline/ActivityRewards').grant(O,id)
  if configured then for i,item in ipairs(configured)do add(item,notices[i])end
  else add(R.material(O,id))end
  add(require('offline/MissionExtras').grant(O,id))
  return items,changes
end
return R
