-- Access and account resources only. Never grants or trains a character.
local A={version=1}
function A.enabled(s)return s and s.beginnerAccessVersion==A.version end
function A.apply(s)
 if A.enabled(s)then return false end
 require('restable/card_level_desc')
 local before=assert(card_level_desc[s.role.level]);local after=assert(card_level_desc[250])
 for key,field in pairs({leaderShip='Leadership',bagLimit='BagLimit',frdLimit='FrdLimit'})do
  s.role[key]=(s.role[key]or before[field])+after[field]-before[field]
 end
 s.role.level=250;s.role.xp=0;s.role.tb=999999999;s.role.by=999999999
 local maps=require('offline/Havoc').maps;local count=0
 for id in pairs(maps)do count=math.max(count,id)end
 local h=s.havoc or {cur_map_id=0,cur_node_id=1,dieinsts={},counter=require('offline/Havoc').limit()}
 h.max_map_id=count+1;h.max_open_map_id=count;s.havoc=h
 s.beginnerAccessVersion=A.version
 return true
end
return A
