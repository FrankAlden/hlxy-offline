-- Keep quality, character and odds; change newly awarded purple heroes to gold frames.
local P={}
function P.card(id)
 local h=assert(card_hero_desc[id],'卡牌奖励配置缺失')
 if h.Star==5 and(h.Type==1 or h.Type==2)and h.HasGoldenBox~=1 then
  if require('offline/GoldenDrops').enemyTemplate(id)then return require('offline/GoldenDrops').card(id)end
  local g=card_hero_desc[id+10000]
  assert(g and g.Star==5 and g.Type==h.Type and g.HasGoldenBox==1,'该紫卡缺少对应金边形态')
  return g.ID
 end
 return id
end
return P
