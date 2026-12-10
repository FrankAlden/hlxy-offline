-- One-time owned-roster grant. Count exact forms across bag and warehouse;
-- never delete extras, replace originals, or replenish manually sold copies.
local U={version=1,count=5}
function U.migrate(s)
 if s.fiveHeroCopiesVersion==U.version then return false end
 require('restable/card_hero_desc')
 local T=require('offline/Tasks');local I=require('offline/CardInstances')
 local counts,templates,keys={},{},{}
 for _,list in ipairs({s.cards or{},s.warehouse or{}})do for _,c in ipairs(list)do
  local h=card_hero_desc[c.resID]
  if h and(h.Type==1 or h.Type==2)then
   local maxLevel=math.max(1,h.MaxLevel or 1)
   c.level=maxLevel;c.xp=0;c.ultiSkillLv=math.max(1,h.MaxUltiSkillLevel or 1)
   c.hp=math.max(c.hp or 0,math.floor(h.InitHP+maxLevel*h.HPGrow/1000))
   c.atk=math.max(c.atk or 0,math.floor(h.InitAtk+maxLevel*h.AtkGrow/1000))
   if not counts[c.resID]then keys[#keys+1]=c.resID;counts[c.resID]=0 end
   counts[c.resID]=counts[c.resID]+1
   if not templates[c.resID]then templates[c.resID]=c end
  end
 end end
 table.sort(keys)
 s.cards=s.cards or{}
 for _,id in ipairs(keys)do
  for n=counts[id]+1,U.count do
   local c=T.clone(templates[id]);c.instID=I.allocate(s)
   s.cards[#s.cards+1]=c
   if card_hero_desc[id].Type==1 then require('offline/MainCardProtection').set(s,c.instID,true)end
  end
 end
 require('offline/Inventory').index(s)
 require('offline/CardIndex').invalidate(s)
 require('offline/Assemble').refresh(s)
 s.fiveHeroCopiesVersion=U.version
 return true
end
return U
