-- One isolated trustee ENTER_FIGHT at a time. No persistent job/history table.
-- Lua 5.1 cannot yield through native pcall/xpcall: relay child coroutines only
-- during our resume. The original globals and static-read scope are restored
-- before returning to Cocos. No native C callback contains a checkpoint.
local W={budget=0.0035}
local nativePcall,nativeXpcall=pcall,xpcall
local resume,status,yield,create=coroutine.resume,coroutine.status,coroutine.yield,coroutine.create
local job,active
local fields={'state','pending','taskTransaction','sendRollback','lastError','recoveredFromBackup'}
local function pack(...)return {n=select('#',...),...}end
local function relay(fn,handler,...)
 -- Native functions (e.g. os.rename) cannot be coroutine entry functions.
 -- The Lua relay keeps their original pcall behavior without yielding in C.
 local co=create(function(...)return fn(...)end);local result=pack(resume(co,...))
 while result[1]and status(co)~='dead'do
  result=pack(resume(co,yield(unpack(result,2,result.n))))
 end
 if not result[1]then
  local err=debug.traceback(co,tostring(result[2]))
  if handler then local h=pack(nativePcall(handler,err));err=h[2]end
  return false,err
 end
 return true,unpack(result,2,result.n)
end
local function protected(fn,...)return relay(fn,nil,...)end
local function protectedTrace(fn,handler)return relay(fn,handler)end
function W.running()return active~=nil end
function W.busy()return job~=nil end
-- Explicit producer hand-off, still restored to the public scope by step().
function W.pause()
 if active then
  if active.cancelled then error('托管已取消',0)end
  yield('trust-work')
 end
end
function W.cancelled()return active and active.cancelled end
function W.check(label,force)
 local j=active;if not j then return end
 if j.cancelled then error('托管已取消',0)end
 j.checks=j.checks+1
 if W.probe then W.probe(label,j)end -- host fault/count hook; unset in production
 if force or j.checks%64==0 then
  if os.clock()>=j.deadline then yield('trust-work')end
  if j.cancelled then error('托管已取消',0)end
 end
end
local function capture(O)local t={};for _,k in ipairs(fields)do t[k]=O[k]end;return t end
local function apply(O,t)for _,k in ipairs(fields)do O[k]=t[k]end end
local function unschedule(j)
 if j.schedule then SchedulerCom:unscheduleScriptEntry(j.schedule);j.schedule=nil end
end
function W.step()
 local j=job;if not j then return end
 local O=j.O;local public=capture(O)
 local catalog=require('offline/TrumpEffectCatalog')
 local outside=catalog.swapReadScope(j.scope)
 apply(O,j.context);active=j;j.deadline=os.clock()+W.budget
 pcall,xpcall=protected,protectedTrace
 local result=pack(resume(j.co))
 pcall,xpcall=nativePcall,nativeXpcall
 active=nil;j.scope=catalog.swapReadScope(outside);j.context=capture(O);apply(O,public)
 if result[1]and status(j.co)~='dead'then
  assert(result[2]=='trust-work','未知托管调度状态')
  return
 end
 unschedule(j);job=nil
 local ok=result[1]and not j.context.lastError and not j.cancelled
 if ok then
  apply(O,j.context);O.sendRollback=nil;O.taskTransaction=nil
 else
  -- The public account was never mutated. Discard only the private candidate.
  require('offline/CardIndex').invalidate(j.context.state)
  require('offline/BattlePower').invalidate(j.context.state)
  require('offline/Assemble').invalidateTotals(j.context.state)
  O.lastError=j.cancelled and nil or(j.context.lastError or tostring(result[2]))
  require('offline/Challenges').release(j.req)
 end
 local callback,req,scene=j.done,j.req,j.scene;j.co=nil;j.context=nil;j.scope=nil;j.req=nil;j.O=nil
 local called,why=true
 if callback then called,why=nativePcall(callback,ok,O.lastError,j.cancelled,req,scene)end
 if ok then O.schedule()end
 if not called then error(why,0)end
end
function W.start(O,req,fn,done)
 assert(not job and not O.taskTransaction and not O.sendRollback,'战斗请求正在处理')
 assert(O.state,'托管需要已登录账号')
 if #O.pending>0 then return false end -- caller retries after the current delivery batch
 local ctx=capture(O);ctx.pending={};ctx.lastError=nil
 job={O=O,req=req,co=create(fn),context=ctx,done=done,checks=0,scope=nil,scene=Fightsystem and Fightsystem.fightScene}
 local j=job
 j.schedule=SchedulerCom:scheduleScriptFunc(W.step,0,false)
 assert(j.schedule,'托管调度创建失败')
 return true
end
function W.cancel()
 if job then job.cancelled=true end
end
return W
