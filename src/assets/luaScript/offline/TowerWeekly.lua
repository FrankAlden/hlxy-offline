-- Per-floor reward cooldown. Combat progress, attempts and stars are not reset.
local W={version=1}
function W.week(now)return math.floor((math.floor((now+28800)/86400)+3)/7)end
function W.init(s,now)
 local ledger=s.towerWeekly
 if ledger then
  assert(ledger.version==W.version and type(ledger.normal)=='table'and type(ledger.elite)=='table','千层塔周奖励记录无效')
  return false
 end
 ledger={version=W.version,normal={},elite={}};s.towerWeekly=ledger
 local old=s.tower or(s.cardPworldProgress and s.cardPworldProgress.tower)
 local normal=s.towerOffline and s.towerOffline.normal or(old and old.normalList)or{}
 local elite=s.eliteTower and s.eliteTower.missions or(old and old.eliteList)or{}
 for kind,rows in pairs({normal=normal,elite=elite})do for _,v in pairs(rows)do
  if (v.Award or 0)>0 then ledger[kind][tostring(v.MissionID)]=now end
 end end
 return true
end
function W.project(s,kind,v,now)
 local ledger=s.towerWeekly;local at=ledger and ledger[kind][tostring(v.MissionID)]
 if v.Award>0 and at and W.week(now)>W.week(at) then
  local copy=require('offline/Tasks').clone(v);copy.Award=0;return copy
 end
 return v
end
function W.claim(O,kind,id)
 local now=require('offline/Tasks').now(O);W.init(O.state,now)
 O.state.towerWeekly[kind][tostring(id)]=now
end
return W
