-- A screen preflight updates only its own small ledgers. It never refreshes
-- every feature or scans the card/rune inventories just to display a quote.
-- Real day/resource changes still use the existing atomic save hook.
local V={}
function V.run(O,keys,refresh)
 if not O.state then O.init()end
 local W=require('offline/TrustWork')
 if W.busy()and not W.running()then return false end
 local clone=require('offline/Tasks').clone;local before={}
 for _,key in ipairs(keys)do before[key]=clone(O.state[key])end
 local ok,changed=pcall(function()
  local dirty=refresh(O)
  if dirty then O.save()end
  return dirty
 end)
 if not ok then
  for _,key in ipairs(keys)do O.state[key]=before[key]end
  error(changed,0)
 end
 return changed
end
return V
