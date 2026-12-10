-- v93: 活动关的"进入波次"口径。
-- 背景：原包里有些活动关（特殊金身挑战 FeatureID=13、帮派 BOSS FeatureID=12 等）的
--       Rounds 第 1、2 波是空的，只有第 3 波有敌人；客户端进关时用的是**固定波次**
--       （原包 uilogic/common/fightarray_ui.lua:400 写死 CurrentRoundId=3）。
--       离线端原先一律把"起始波次"当成 1，于是 Challenges.attach 会认为"这不是第一波"，
--       去 state.fight 里找续战记录 → 断言"没有可继续的挑战"；BattleDrops.prepare 也一样。
-- 口径：Rounds 里**第一个有敌人的波次**（表里完全没有敌人则 nil，保持原有报错不变）。
-- 纯数据驱动、只读原包数据表、无缓存、无状态：每次进关 O(波数≤6)。
local A={version=1}
require('restable/card_pworld_desc')
function A.entryWave(id)
  local d=card_pworld_desc[id]
  if not d then return nil end
  local rounds=d.Rounds
  if type(rounds)~='table' then return nil end
  for i=1,#rounds do
    local r=rounds[i]
    if type(r)=='table' then
      local monsters=r.Monsters
      if type(monsters)=='table' then
        for j=1,#monsters do
          if monsters[j]~=0 then return i end
        end
      end
    end
  end
  return nil
end
-- 进入波次不是第 1 波（千层塔、造化、特殊金身挑战这类）——给需要"复位/放行"的地方用
function A.isDelayedEntry(id)
  local w=A.entryWave(id)
  return w~=nil and w~=1
end
return A
