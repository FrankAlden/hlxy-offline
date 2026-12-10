-- Tournament uniqueness is character-family based, including evolved forms.
-- This policy applies only to the isolated three-team tournament selector.
local C={}
local function family(id)local c=Offline.find(id);return c and c.resID%1000 end
function C.prune(system,ctx)
 local S=CardListItemState;local chosen={};local count=0
 if ctx.leaderMode then
  for _,m in ipairs(ctx.team.members)do
   if m.instID~=ctx.team.leader then local ch=family(m.instID);if ch then chosen[ch]=m.instID end end
  end
 else
  local ch=family(ctx.team.leader);if ch then chosen[ch]=ctx.team.leader end
 end
 for _,row in ipairs(system.showList)do
  local ch=family(row.instid)
  if row.state==S.Selected then
   if ch and ctx.other[ch]then row.state=S.Disable_InOtherTeam
   elseif ch and chosen[ch]and chosen[ch]~=row.instid then row.state=S.Disable_Unique
   else if ch and not ctx.leaderMode then chosen[ch]=row.instid end;count=count+1 end
  elseif row.state==S.Disable_Leader then count=count+1 end
 end
 system.iCurrSelectNum=ctx.leaderMode and math.min(count,1)or count
 return chosen
end
function C.apply(system,ctx,chosen)
 local S=CardListItemState
 for _,row in ipairs(system.showList)do
  if row.state~=S.Selected and row.state~=S.Disable_Leader then
   local ch=family(row.instid)
   if ch and ctx.other[ch]then row.state=S.Disable_InOtherTeam
   elseif ch and chosen[ch]and chosen[ch]~=row.instid then row.state=S.Disable_Unique end
  end
 end
end
return C
