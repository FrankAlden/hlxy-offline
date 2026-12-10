-- Immutable generated policy. Called only by successful final-clear settlement.
local M={};local rules=require('offline/MissionExtraIndex');local E=require('offline/FeatureEconomy')
function M.preview(id)
  local e=rules.entries[id];if not e then return nil end
  return {scoreID=e.scoreID,quantity=e.quantity,text='通关额外：飞升石 ×'..e.quantity}
end
function M.grant(O,id)
  local e=rules.entries[id];if not e then return nil end
  E.score(O.state,e.scoreID,e.quantity)
  return {scoreID=e.scoreID,value=e.quantity},{scoreID=e.scoreID,scoreValue=O.state.scores[tostring(e.scoreID)]}
end
return M
