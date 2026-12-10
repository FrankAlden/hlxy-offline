-- Repair the two earlier experimental Bull formats. The real evolved card is
-- 21615100, exactly like the restored Shaseng/Yangjian forms. Presentation is
-- rendered through its own checked level-120 artwork on every client path.
local B={version=2,originalID=21614100,evolvedID=21615100}

function B.applyStats(card)
  local h=assert(card_hero_desc[B.evolvedID],'缺少牛魔120级配置')
  card.resID=B.evolvedID;card.level=120;card.xp=0
  card.hp=math.floor(h.InitHP+card.level*h.HPGrow/1000)
  card.atk=math.floor(h.InitAtk+card.level*h.AtkGrow/1000)
  return card
end

function B.migrate(state)
  local changed=false;local repaired=false
  local marked={}
  if state.bullEvolution and type(state.bullEvolution.evolved)=='table'then marked=state.bullEvolution.evolved end
  for _,card in ipairs(state.cards or{})do
    local legacy=card.bullEvolved==true or marked[tostring(card.instID)]==true
      or(card.resID==B.originalID and card.level>=120)
    if card.resID==B.evolvedID or legacy then
      local h=assert(card_hero_desc[B.evolvedID],'缺少牛魔120级配置')
      local hp=math.floor(h.InitHP+120*h.HPGrow/1000)
      local atk=math.floor(h.InitAtk+120*h.AtkGrow/1000)
      if card.resID~=B.evolvedID or card.level~=120 or card.xp~=0 or card.hp~=hp or card.atk~=atk then
        B.applyStats(card);changed=true;repaired=true
      end
      repaired=repaired or legacy
    end
    if card.bullEvolved~=nil then card.bullEvolved=nil;changed=true;repaired=true end
  end
  if state.bullEvolution~=nil then state.bullEvolution=nil;changed=true;repaired=true end
  -- A snapshot containing the removed synthetic identity cannot be resumed.
  -- Cleared missions and awarded inventory are independent and remain intact.
  if repaired and state.fight~=nil then state.fight=nil;changed=true end
  return changed
end

function B.validate(state)
  assert(state.bullEvolution==nil,'旧牛魔进化标记未清理')
  for _,card in ipairs(state.cards or{})do
    assert(card.bullEvolved==nil,'卡牌协议对象不能包含牛魔私有字段')
    assert(not(card.resID==B.originalID and card.level>card_hero_desc[B.originalID].MaxLevel),
      '105级牛魔不能承载120级数据')
  end
  return true
end

return B
