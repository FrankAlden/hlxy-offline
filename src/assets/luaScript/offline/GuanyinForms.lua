-- Guanyin starts at purple. Keep instance IDs, cultivation and team references.
local G={}
function G.card(id)
 local h=card_hero_desc[id]
 if h and h.Type==1 and h.Star==4 and id%1000==130 then
  local nextID=id+100000;assert(card_hero_desc[nextID]and card_hero_desc[nextID].Star==5,'观音紫卡形态缺失');return nextID
 end
 return id
end
function G.migrate(s)
 local changed=false
 for _,where in ipairs({'cards','warehouse'})do for _,c in ipairs(s[where]or{})do
  local id=G.card(c.resID)
  if id~=c.resID then
   local h=card_hero_desc[id];assert(c.level<=h.MaxLevel,'观音等级超出对应紫卡形态')
   c.resID=id;c.hp=math.floor(h.InitHP+(c.level-1)*h.HPGrow/10000);c.atk=math.floor(h.InitAtk+(c.level-1)*h.AtkGrow/10000)
   changed=true
  end
 end end
 return changed
end
return G
