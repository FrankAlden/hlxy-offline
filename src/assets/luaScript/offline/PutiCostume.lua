-- Icon callers usually receive a resource ID rather than an instance ID.
-- Keep one choice per 120-level form; absent entries keep the evolved artwork.
local P={}
function P.eligible(id)
  local hero=card_hero_desc and card_hero_desc[id]
  return hero and hero.Star==6 and hero.StrenLevel==5
    and card_hero_desc[id-1000]~=nil or false
end
function P.classic(id)
  if not P.eligible(id) or not Offline or not Offline.state then return false end
  local selected=Offline.state.evolutionCostumes
  if selected and selected[tostring(id)]~=nil then return selected[tostring(id)]=='classic' end
  return id==21615309 and Offline.state.putiCostume=='classic' or false
end
function P.avatar(id)
  if P.classic(id) then return card_hero_desc[id-1000].AvatarID end
  return card_hero_desc[id].AvatarID
end
function P.setClassic(id,value)
  if not P.eligible(id) then return false end
  if not Offline or not Offline.state then return false end
  if P.classic(id)==(value and true or false) then return true end
  local selected=Offline.state.evolutionCostumes or {}
  Offline.state.evolutionCostumes=selected
  selected[tostring(id)]=value and 'classic' or 'custom'
  if id==21615309 then Offline.state.putiCostume=nil end
  Offline.save()
  return true
end
return P
