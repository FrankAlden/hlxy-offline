-- In-place upgrade for the user-requested max preset.  Preserve the existing
-- card instance, team positions and all local progress; only replace Rulai's
-- old max form with the newly restored level-120 Fofa evolution.
local U={version=4,oldID=21614406,newID=21615406,targetVersion=8,roleLevel=250}

function U.migrate(s)
  if not s then return false end
  local bullChanged=require('offline/BullEvolution').migrate(s)
  if not s.maxPreset or s.maxPreset.version>=U.targetVersion then return bullChanged end
  assert(s.maxPreset.version==4 or s.maxPreset.version==5 or s.maxPreset.version==6
    or s.maxPreset.version==7,'满配存档版本不支持原地升级')
  if s.maxPreset.version==4 then
    local found=0
    for _,c in ipairs(s.cards or {})do if c.resID==U.oldID then
      found=found+1
      local h=assert(card_hero_desc[U.newID])
      c.resID=U.newID;c.level=h.MaxLevel;c.xp=0
      c.hp=math.floor(h.InitHP+h.MaxLevel*h.HPGrow/1000)
      c.atk=math.floor(h.InitAtk+h.MaxLevel*h.AtkGrow/1000)
      c.ultiSkillLv=math.max(1,h.MaxUltiSkillLevel or 1)
    end end
    assert(found==1,'满配存档缺少唯一如来卡牌')
    s.maxPreset.version=5
  end
  -- v71: keep the real 120-level identity and map only presentation resources.
  for _,c in ipairs(s.cards or{})do if c.resID==21615100 or c.resID==21614100 then
    require('offline/BullEvolution').applyStats(c)
    c.bullEvolved=nil
  end end
  -- Old unfinished formations contain snapshots from the removed identity and
  -- cannot be safely resumed. Cleared missions and all awarded loot remain.
  s.fight=nil
  require('restable/card_level_desc');local level=assert(card_level_desc[U.roleLevel],'缺少250级配置')
  s.role.level=U.roleLevel;s.role.xp=0;s.role.leaderShip=level.Leadership
  s.role.bagLimit=math.max(s.role.bagLimit or 0,level.BagLimit)
  s.role.frdLimit=math.max(s.role.frdLimit or 0,level.FrdLimit)
  local known={};for _,v in ipairs(s.fofa and s.fofa.list or{})do known[v.characterID]=v end
  s.fofa=s.fofa or{list={}}
  for id,d in pairs(fofa_desc)do if d.IsSeal==0 then
    local v=known[id]
    if v then v.level=16;v.consumeBook=0
    else s.fofa.list[#s.fofa.list+1]={characterID=id,level=16,consumeBook=0}end
  end end
  local bull
  for _,c in ipairs(s.cards or{})do if c.resID%1000==100 then bull=c.instID;break end end
  if bull and s.leader==bull then for _,m in ipairs(s.team or{})do if m.instID~=bull then s.leader=m.instID;break end end end
  s.maxPreset.version=U.targetVersion;s.maxPreset.roleLevel=U.roleLevel
  require('offline/BullEvolution').validate(s)
  return true
end

return U
