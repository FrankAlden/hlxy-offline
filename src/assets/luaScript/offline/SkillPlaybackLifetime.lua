-- Own only skill playback timers. No global scheduler replacement.
local L={};local epoch=0;local timers={}
local maps={'InstSkillPhaseMTMap','InstSkillPhaseMBMap','InstSkillPhaseLRMap',
 'InstSkillPhaseLaunchMap','InstSkillPhaseTargetMap'}
function L.schedule(fn,interval,repeating)
 local generation=epoch;local id
 id=SchedulerCom:scheduleScriptFunc(function(dt)
  if generation~=epoch then return end
  if not repeating then
   SchedulerCom:unscheduleScriptEntry(id);timers[id]=nil
  end
  return fn(dt,id)
 end,interval,false)
 timers[id]=true;return id
end
function L.forget(id)timers[id]=nil end
function L.cancel(system)
 epoch=epoch+1
 for id in pairs(timers)do SchedulerCom:unscheduleScriptEntry(id);timers[id]=nil end
 -- Queued phase callbacks look up their owner here. Clear those lookups before
 -- releasing effects or destroying any card, so a late callback is a no-op.
 for _,name in ipairs(maps)do
  local owners=_G[name]
  for id in pairs(owners or {})do
   SchedulerCom:unscheduleScriptEntry(id);owners[id]=nil
  end
 end
 local combos=system.vecCombSkill or {};system.vecCombSkill={}
 system.dataRounds={};system.fnRoundsFinish=nil;system.fnOneSkillFinish=nil
 system.bAllComplete=true
 for _,info in ipairs(combos)do
  for _,phase in ipairs(info.vecPhase or {})do phase:Release()end
 end
end
return L
