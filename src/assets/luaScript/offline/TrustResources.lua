-- Bounded preparation of the next normal mission using original resource refs.
-- Native loads are indivisible; never yield inside a CCB/texture call.
local R={budget=0.0035}
local job
function R.busy()return job~=nil end
local function finish(ok,err)
 local j=job;if not j then return end
 if j.timer then SchedulerCom:unscheduleScriptEntry(j.timer)end
 job=nil
 if j.done then j.done(ok,err)end
end
function R.cancel()
 if job then job.done=nil;finish(false,'已取消资源准备')end
end
function R.step()
 local j=job;if not j then return end
 local L=LoadingSys
 if L.bLoading then return end -- never run two loading loops concurrently
 local deadline=os.clock()+R.budget
 local ok,err=pcall(function()
  repeat
   if j.phase==1 then
    local id=j.add[j.index]
    if id then
     L:LoadSkillRes(id);L.vecMonsterSkillID[#L.vecMonsterSkillID+1]=id;j.index=j.index+1
    else j.phase=2;j.index=1 end
   elseif j.phase==2 then
    local id=j.remove[j.index]
    if id then
     L:RemoveSkillRes(id)
     for i=#L.vecMonsterSkillID,1,-1 do if L.vecMonsterSkillID[i]==id then table.remove(L.vecMonsterSkillID,i);break end end
     j.index=j.index+1
    else j.phase=3;j.index=1 end
   else
    local row=L.tblLoadRes[j.index]
    if not row then finish(true);return end
    if row.nRef>0 and not row.bLoad then L:LoadOneRes(row)end
    -- A CCB may require several instances. Stay on that entry until complete.
    if row.nRef<=0 or row.bLoad then j.index=j.index+1 end
   end
  until os.clock()>=deadline
 end)
 if not ok then finish(false,tostring(err))end
end
function R.start(id,done)
 R.cancel()
 if not LoadingSys then done(true);return end -- host without native renderer
 local new,old,order={},{},{}
 for _,round in ipairs(assert(card_pworld_desc[id]).Rounds)do
  for _,mid in ipairs(round.Monsters)do if mid~=0 then
   local m=assert(card_monster_desc[mid])
   for _,sid in ipairs({m.NormalSkillID,m.UltiSkillID})do if sid and sid>0 then
    if not new[sid]then order[#order+1]=sid end;new[sid]=(new[sid]or 0)+1
   end end
  end end
 end
 local L=LoadingSys
 for _,sid in ipairs(L.vecMonsterSkillID)do old[sid]=(old[sid]or 0)+1 end
 local add,remove={},{}
 for _,sid in ipairs(order)do for i=(old[sid]or 0)+1,new[sid]do add[#add+1]=sid end end
 -- Preserve the original old registration order (no hash-order dependent refs).
 for _,sid in ipairs(L.vecMonsterSkillID)do
  if old[sid]>(new[sid]or 0)then remove[#remove+1]=sid;old[sid]=old[sid]-1 end
 end
 job={add=add,remove=remove,index=1,phase=1,done=done}
 job.timer=SchedulerCom:scheduleScriptFunc(R.step,0,false)
end
-- Called after the old battlefield nodes have been cleaned, before their
-- replacement effects start. Only zero-reference entries can be released.
function R.releaseUnused()
 if not LoadingSys then return end
 R.cancel()
 local L=LoadingSys;local index=1;local released=false
 job={done=nil}
 local function clean()
  local deadline=os.clock()+R.budget
  repeat
   local row=L.tblLoadRes[index]
   if not row then
    finish(true)
    if released then CCTextureCache:sharedTextureCache():removeUnusedTextures()end
    return
   end
   index=index+1
   if row.nRef<=0 then
    local info=row.bCCBI and L.mapCCBIInfoTbl[row.fullPath]
    local inUse=false
    if info then for _,used in pairs(info.tblCCBIUse or {})do if used then inUse=true;break end end end
    if not inUse then
     if row.bLoad or info then released=true end
     -- A cancelled preload may contain retained CCB instances before bLoad.
     if info and not row.bLoad then row.bLoad=true end
     L:RemoveOneRes(row)
    end
   end
  until os.clock()>=deadline
 end
 job.timer=SchedulerCom:scheduleScriptFunc(function()
  local ok,err=pcall(clean)
  if not ok then finish(false,err);error(err)end
 end,0,false)
end
return R
