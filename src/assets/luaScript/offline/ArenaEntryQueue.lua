-- Keep one entry intent while another isolated calculation finishes.
local Q={};local pending={}
function Q.cancel(key)
 local entry=pending[key]
 if not entry then return end
 pending[key]=nil
 if entry.id then SchedulerCom:unscheduleScriptEntry(entry.id)end
end
function Q.wait(key,scene,fn,cancelled)
 local waiting=pending[key]
 if waiting and waiting.scene==scene then return true end
 Q.cancel(key)
 local entry={scene=scene};pending[key]=entry
 entry.id=SchedulerCom:scheduleScriptFunc(function()
  if pending[key]~=entry then return end
  if g_runscenename~=scene then Q.cancel(key);if cancelled then cancelled()end;return end
  if require('offline/TrustWork').busy() or Offline.scheduled or #Offline.pending>0 then return end
  Q.cancel(key);fn()
 end,.1,false)
 if not entry.id then pending[key]=nil;return false end
 return true
end
return Q
