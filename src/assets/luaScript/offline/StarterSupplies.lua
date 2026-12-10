-- Restore the non-team peach and one of each original initialization scroll.
-- One persistent marker covers both new characters and upgraded local saves.
local S={version=1}
function S.apply(O,state)
 if state.starterSuppliesVersion==S.version then return false end
 require('restable/card_init')
 for _,entry in ipairs(card_init[0].Card)do
  if entry.ID~=0 and entry.IsInTeam~=1 then
   local id=require('offline/CardInstances').allocate(state)
   state.cards[#state.cards+1]=O.card(entry.ID,entry.Level,id)
  end
 end
 for _,id in ipairs(card_init[0].Score)do
  state.scores[tostring(id)]=(state.scores[tostring(id)]or 0)+1
 end
 state.starterSuppliesVersion=S.version
 return true
end
return S
