-- Original uilogic/common/team_object.lua: CS_CARD_TEAM_MAX_MEMBER_NUM = 5.
-- Six grid positions do not imply six real team members. Build checks source.
local C={maxTeamMembers=5}
function C.fullRoster(units,camp)
 local ids,positions={},{};local count=0
 for _,u in ipairs(units)do
  if not u.buddy and u.instID~=card_cs_pb.FIGHT_BUDDY then
   local identity=u.instID or u.identity
   if u.camp~=camp or u.hp<=0 or not identity or ids[identity]
    or type(u.pos)~='number'or u.pos%1~=0 or u.pos<1 or u.pos>6 or positions[u.pos]then return false end
   ids[identity]=true;positions[u.pos]=true;count=count+1
  end
 end
 return count==C.maxTeamMembers
end
return C
