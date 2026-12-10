local U={}
function U.key(card)
 local h=card and card_hero_desc[card.resID]
 if not h then return nil end
 if h.Type==1 then return 'hero:'..(h.ID%1000)end
 if h.UniqueType and h.UniqueType~=0 then return 'type:'..h.UniqueType end
end
-- The user allows multiple copies of a character in the same formation.
-- Clear the original display/selector flag too, before client cards are created.
require('restable/card_hero_desc')
for _,h in pairs(card_hero_desc)do h.UniqueType=0 end
function U.validate(O,members)
 local seen={}
 for _,m in ipairs(members)do
  if m.instID~=card_cs_pb.FIGHT_BUDDY then
   assert(O.find(m.instID),'上阵卡牌不存在')
   assert(not seen[m.instID],'同一卡牌实例不能重复上阵')
   seen[m.instID]=true
  end
 end
 return true
end
return U
