-- One bounded local-arena job. Compute on a detached account through the
-- existing Lua 5.1 yielding worker; persist and touch native UI only on finish.
local C={streaming=true};local W=require('offline/TrustWork');local request,waiting,owner
local stream,pump
local function stopPump()
 if pump then CCDirector:sharedDirector():getScheduler():unscheduleScriptEntry(pump);pump=nil end
end
local function unlock()
 if Fightsystem then Fightsystem.bSendFightMsg=false end
 if FightArrayLogic then FightArrayLogic.bClickFight=false end
 if ReconnectMgr then ReconnectMgr:RemoveReconnectingLayer()end
end
function C.cancel(page)
 if page and stream and stream.launching then return end
 if not request or(page and owner and page~=owner)then return end
 if waiting then SchedulerCom:unscheduleScriptEntry(waiting);waiting=nil;request=nil;owner=nil;unlock()
 else W.cancel()end
end
function C.start(O,req)
 if request or W.busy()then return false end
 request=req;owner=C.page
 local function done(ok,err,cancelled,proxy,record,base,encoded)
  local runningStream=stream;stream=nil;stopPump()
  request=nil;owner=nil;unlock()
  if not ok then
   if runningStream then require('offline/ArenaStream').abort(runningStream)end
   if not cancelled and messagebox then messagebox:create1('竞技场',tostring(err):match('^[^\n]+'))end
   return
  end
  if O.state~=base then
   if runningStream then require('offline/ArenaStream').abort(runningStream)end
   messagebox:create1('竞技场','存档已更新，请重新出战');return
  end
  O.state=proxy.state
  local pendingCount=#O.pending
  local saved,why=pcall(O.commitActivitySave,encoded)
  if not saved then
   O.state=base;while #O.pending>pendingCount do table.remove(O.pending)end
   if runningStream then require('offline/ArenaStream').abort(runningStream)end
   messagebox:create1('竞技场','保存失败，未结算：'..tostring(why):match('^[^\n]+'));return
  end
  if O.propertyMessages and O.emit then for _,m in ipairs(O.propertyMessages(O.state.role))do O.emit(m)end end
  O.schedule()
  if runningStream then
   require('offline/ArenaStream').commit(runningStream,record)
   require('offline/NativeArena').syncAfterStream()
  else require('offline/NativeArena').finishFight(record)end
 end
 local function launch()
  if W.busy()or O.scheduled or #O.pending>0 then return end
  if waiting then SchedulerCom:unscheduleScriptEntry(waiting);waiting=nil end
  local ok,why=pcall(function()
   require('offline/NativeArena').prepare(false)
   assert(not require('offline/LocalArenaUI').busy(),'战斗资源正在准备，请稍后')
   local pending=assert(O.state.localArena.pending,'请重新匹配人机')
   local array=FightArrayMgr:GetArray(TeamArrayType.PVP_ATK)
   local team={leader=array.leaderInstID,members={}}
   for pos=1,6 do local id=array.data[pos];if id and id~=INVALID_CARD_INST_ID then team.members[#team.members+1]={instID=id,arrayPos=pos}end end
   local base=O.state;local proxy={state=base,pending={},schedule=function()end,save=function()end}
   if C.streaming then
    stream=require('offline/ArenaStream').new();proxy.arenaStream=stream
    local s=stream;local scheduler=CCDirector:sharedDirector():getScheduler()
    local elapsed,stalled,progress=0,0,nil
    pump=scheduler:scheduleScriptFunc(function(dt)
     elapsed=elapsed+(dt or 1/60)
     local good,err=xpcall(function()
      if s.header and not s.launching then
       s.launching=true;owner=nil -- replacing the formation page is intentional
       local r={name=pending.name,ratingBefore=base.localArena.rating,battle=s.header,stream=s}
       require('offline/LocalArenaUI').play(r,function()return not s.aborted end)
      end
      require('offline/ArenaStream').prefetch(s)
      local witness=#s.rounds*100+(s.consumed or 0)
      if progress~=witness then progress=witness;stalled=0 else stalled=stalled+(dt or 1/60)end
      if stalled>60 then error('战斗准备超时，已取消本场，不结算奖励')end
      if elapsed>60 and not s.entered then error('战斗画面准备超时')end
     end,debug.traceback)
     if not good then s.error=err;require('offline/ArenaStream').abort(s);stopPump()end
    end,0,false)
   end
   function proxy.find(id)return require('offline/CardIndex').find(proxy.state,id)end
   local record,encoded
   assert(W.start(proxy,req,function()
    record=require('offline/LocalArena').challenge(proxy,pending.ticket,team)
    encoded=O.prepareActivitySave(proxy.state,base)
   end,function(success,errorText,cancelled)done(success,errorText,cancelled,proxy,record,base,encoded)end),'出战调度失败')
  end)
  if not ok then done(false,why,false)end
 end
 -- OTHER_TEAM acknowledgement must drain first. Launch on the next frame,
 -- leaving the original click callback free to finish its button animation.
 waiting=SchedulerCom:scheduleScriptFunc(launch,0,false)
 return true
end
return C
