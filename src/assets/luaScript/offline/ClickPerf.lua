-- Bounded, in-memory slow-call diagnostics. No files, protocol or account writes.
-- CPU time measures Lua/native callback execution, not input delivery or GPU work.
local P={enabled=true,threshold=.05,limit=40,events={}}
local function record(label,started)
 local elapsed=os.clock()-started
 if elapsed<P.threshold then return end
 local event={label=label,ms=elapsed*1000}
 if #P.events>=P.limit then table.remove(P.events,1)end
 P.events[#P.events+1]=event
 local log=CCLuaLog
 if type(log)=='function'then
  -- Diagnostics must never turn a successful operation into a failed one.
  pcall(log,string.format('[HLXY-PERF] %s %.1fms',label,event.ms))
 end
end
function P.wrap(fn,label)
 assert(type(fn)=='function','performance callback must be a function')
 local function finish(started,...)
  record(label,started)
  return ...
 end
 return function(...)
  if not P.enabled then return fn(...)end
  local started=os.clock()
  return finish(started,fn(...))
 end
end
return P
